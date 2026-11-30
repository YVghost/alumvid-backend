"""Validate production topology without real secrets or creating resources."""
from pathlib import Path
import json, os, subprocess, tempfile
ROOT=Path(__file__).resolve().parents[2]
env=os.environ.copy()
env.update(DB_NAME="test",DB_USER="test",DB_PASSWORD="test-only-password",JWT_SECRET="test-only-key-with-more-than-32-characters",MASTER_IDENTIFICATION="1710034065",MASTER_NAME="QA",MASTER_PASSWORD="test-only-master-password",GOOGLE_MAPS_API_KEY="test-only",CORS_ALLOWED_ORIGINS="https://app.mateovghost.com",IMAGE_TAG="sha-test",POSTGRES_VOLUME="qa-only-volume",COOLIFY_NETWORK="qa-only-network",API_BASE_URL="https://api.mateovghost.com",WEB_BASE_URL="https://app.mateovghost.com",WS_BASE_URL="wss://api.mateovghost.com")
with tempfile.NamedTemporaryFile(mode="w",suffix=".env",delete=False) as f:
    empty=f.name
try:
    base=["docker","compose","--env-file",empty,"-f",str(ROOT/"compose.prod.yaml")]
    for extra in [[],["-f",str(ROOT/"compose.prod.build.yaml")]]:
        data=json.loads(subprocess.check_output(base+extra+["config","--format","json"],env=env,cwd=ROOT))
        assert len(data["services"])==9
        for name,service in data["services"].items():
            assert not service.get("ports"),f"Published port: {name}"
            assert "container_name" not in service
            assert service.get("healthcheck"),name
            assert service.get("logging"),name
            if name not in ["gateway-service","admin-web"]:
                assert "edge" not in service.get("networks",{}),name
        assert data["networks"]["private"]["internal"]
        assert data["volumes"]["pg_data"]["external"]
    env.pop("DB_PASSWORD")
    result=subprocess.run(base+["config","--quiet"],env=env,cwd=ROOT,capture_output=True)
    assert result.returncode!=0,"Missing secret must fail"
    print("Production Compose: both modes valid, private ports and mandatory secrets verified.")
finally: Path(empty).unlink(missing_ok=True)
