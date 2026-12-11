"""Validate production topology without real secrets or creating resources."""
from pathlib import Path
import json, os, subprocess, tempfile
ROOT=Path(__file__).resolve().parents[2]
env=os.environ.copy()
env.update(DB_NAME="test",DB_USER="test",DB_PASSWORD="test-only-password",JWT_SECRET="test-only-key-with-more-than-32-characters",MASTER_IDENTIFICATION="1710034065",MASTER_NAME="QA",MASTER_PASSWORD="test-only-master-password",GOOGLE_MAPS_API_KEY="test-only",CORS_ALLOWED_ORIGINS="https://app.mateovghost.com",IMAGE_TAG="sha-test",COOLIFY_NETWORK="qa-only-network",API_BASE_URL="https://api.mateovghost.com",WEB_BASE_URL="https://app.mateovghost.com",WS_BASE_URL="wss://api.mateovghost.com")
with tempfile.NamedTemporaryFile(mode="w",suffix=".env",delete=False) as f:
    empty=f.name
try:
    base=["docker","compose","--env-file",empty,"-f",str(ROOT/"compose.prod.yaml")]
    for extra in [[],["-f",str(ROOT/"compose.prod.build.yaml")]]:
        subprocess.run(base+extra+["config","--quiet"],env=env,cwd=ROOT,check=True)
        data=json.loads(subprocess.check_output(base+extra+["config","--format","json"],env=env,cwd=ROOT))
        import xml.etree.ElementTree as ET
        pom=ET.parse(ROOT/"pom.xml")
        expected={m.text.split("/")[-1] for m in pom.findall(".//{http://maven.apache.org/POM/4.0.0}module")}|{"admin-web","postgres-postgis"}
        assert set(data["services"])==expected, "Compose/Maven module mismatch"
        for name,service in data["services"].items():
            assert not service.get("ports"),f"Published port: {name}"
            assert "container_name" not in service
            assert service.get("healthcheck"),name
            assert service.get("logging"),name
            if name not in ["gateway-service","admin-web"]:
                assert "edge" not in service.get("networks",{}),name
        assert data["networks"]["private"]["internal"]
        volume=data["volumes"]["pg_data"]
        assert not volume.get("external",False),"pg_data must be managed by Compose/Coolify"
        assert data["services"]["postgres-postgis"]["image"]=="postgis/postgis:16-3.4"
        mounts=data["services"]["postgres-postgis"]["volumes"]
        assert any(v["type"]=="volume" and v["source"]=="pg_data" and v["target"]=="/var/lib/postgresql/data" for v in mounts)
        assert any(v["type"]=="bind" and v["source"].replace("\\","/").endswith("/init.sql") and v.get("read_only") for v in mounts)
        # Coolify external resource names allow literals, ${NAME}, ${NAME:-default};
        # required-secret expressions remain valid in service environment values.
        import re
        resource_name=re.compile(r"(?:[A-Za-z0-9_.-]|\$\{[A-Za-z_][A-Za-z0-9_]*(?::-[A-Za-z0-9_.-]+)?\})+")
        raw=json.loads(subprocess.check_output(base+extra+["config","--no-interpolate","--format","json"],env=env,cwd=ROOT))
        for collection in [raw.get("volumes",{}),raw.get("networks",{})]:
            for key,item in collection.items():
                if item.get("external"):
                    assert resource_name.fullmatch(item.get("name",key)),"Unsafe external resource name: "+key
    # Exercise every mandatory secret independently, retaining all other values.
    for key in ["DB_PASSWORD","JWT_SECRET","MASTER_PASSWORD","MASTER_IDENTIFICATION","GOOGLE_MAPS_API_KEY"]:
        invalid=env.copy();invalid.pop(key)
        result=subprocess.run(base+["config","--quiet"],env=invalid,cwd=ROOT,capture_output=True)
        assert result.returncode!=0,"Missing required value must fail: "+key
    print("Production Compose: both modes valid, private ports and mandatory secrets verified.")
finally: Path(empty).unlink(missing_ok=True)
