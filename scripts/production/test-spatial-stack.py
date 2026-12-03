"""Local QA of both PostGIS layouts; requires Docker and PyYAML. Never uses pg_data.
Run after building production images locally; no database DROP or volume removal.
"""
import argparse, copy, json, os, secrets, subprocess, tempfile, urllib.request
from pathlib import Path
import yaml
ROOT=Path(__file__).resolve().parents[2]
parser=argparse.ArgumentParser()
parser.add_argument('--image-tag',default='production-qa')
parser.add_argument('--logistics-tag',default='spatial-qa')
args=parser.parse_args()
context=json.loads(subprocess.check_output(['docker','context','inspect']))[0]
endpoint=os.environ.get('DOCKER_HOST') or context['Endpoints']['docker']['Host']
if not endpoint.startswith(('npipe:','unix:')): raise SystemExit('Refusing remote Docker endpoint')
(ROOT/'.cache').mkdir(exist_ok=True)
results=[]
for scenario in ['fresh','legacy']:
    project='alumvid-spatial-qa-'+scenario+'-'+secrets.token_hex(3)
    with tempfile.TemporaryDirectory(prefix=project+'-',dir=ROOT/'.cache') as temp:
        temp=Path(temp);model=yaml.safe_load((ROOT/'compose.prod.yaml').read_text())
        model.pop('volumes',None);model['networks']['edge']={}
        pg=model['services']['postgres-postgis']
        pg['volumes']=[];pg['tmpfs']=['/var/lib/postgresql/data'];pg['environment']['POSTGRES_DB']='spatial_harness'
        model['services']['logistica-service']['image']='ghcr.io/yvghost/alumvid-backend/logistica-service:'+args.logistics_tag
        for name in ['gateway-service','admin-web']:
            model['services'][name]['ports']=[{'target':8080,'published':'0','host_ip':'127.0.0.1'}]
        compose=temp/'compose.yaml';compose.write_text(yaml.safe_dump(model,sort_keys=False))
        values=dict(DB_NAME='spatial_qa',DB_USER='spatial_qa',DB_PASSWORD=secrets.token_urlsafe(24),JWT_SECRET=secrets.token_urlsafe(48),MASTER_IDENTIFICATION='1710034065',MASTER_NAME='Spatial QA',MASTER_PASSWORD=secrets.token_urlsafe(24),GOOGLE_MAPS_API_KEY='test-only-unused',CORS_ALLOWED_ORIGINS='https://app.mateovghost.com',IMAGE_REGISTRY='ghcr.io/yvghost/alumvid-backend',IMAGE_TAG=args.image_tag,COOLIFY_NETWORK='unused')
        envfile=temp/'qa.env';envfile.write_text('\n'.join(k+'='+v for k,v in values.items())+'\n')
        env=os.environ.copy();env.update(values)
        command=['docker','compose','-p',project,'--env-file',str(envfile),'-f',str(compose)]
        def run(extra,**kw):return subprocess.run(command+extra,env=env,check=True,**kw)
        def sql(statement):
            return subprocess.check_output(command+['exec','-T','postgres-postgis','psql','-U',values['DB_USER'],'-d',values['DB_NAME'],'-v','ON_ERROR_STOP=1','-tAc',statement],env=env,text=True).strip()
        try:
            with (ROOT/('.cache/spatial-stack-'+scenario+'.log')).open('w') as log:
                run(['up','-d','--no-build','--wait','--wait-timeout','180','postgres-postgis'],stdout=log,stderr=subprocess.STDOUT)
                run(['exec','-T','postgres-postgis','createdb','-U',values['DB_USER'],'--template','template0',values['DB_NAME']],stdout=log,stderr=subprocess.STDOUT)
                if scenario=='fresh':
                    run(['exec','-T','postgres-postgis','psql','-U',values['DB_USER'],'-d',values['DB_NAME'],'-v','ON_ERROR_STOP=1'],input=(ROOT/'init.sql').read_bytes(),stdout=log,stderr=subprocess.STDOUT)
                    expected_schema='public'
                else:
                    sql('CREATE SCHEMA logistica; SET search_path=logistica,public; CREATE EXTENSION postgis;')
                    historical=ROOT/'services/logistica-service/src/main/resources/db/migration'
                    for name in ['V1__baseline_logistica.sql','V2__commercial_manifest.sql']:
                        run(['exec','-T','postgres-postgis','psql','-U',values['DB_USER'],'-d',values['DB_NAME'],'-v','ON_ERROR_STOP=1'],input=b'SET search_path=logistica,public;\n'+(historical/name).read_bytes(),stdout=log,stderr=subprocess.STDOUT)
                    expected_schema='logistica'
                before_oid=sql("SELECT oid FROM pg_extension WHERE extname='postgis'")
                run(['up','-d','--no-build','--wait','--wait-timeout','300'],stdout=log,stderr=subprocess.STDOUT)
            raw=subprocess.check_output(command+['ps','--format','json'],env=env,text=True).strip()
            status=json.loads(raw) if raw.startswith('[') else [json.loads(line) for line in raw.splitlines()]
            assert len(status)==9 and all(x.get('Health')=='healthy' for x in status),status
            origin='http://'+subprocess.check_output(command+['port','gateway-service','8080'],env=env,text=True).strip()
            with urllib.request.urlopen(origin+'/actuator/health',timeout=10) as response:assert response.status==200
            login=urllib.request.Request(origin+'/api/v1/auth/login',data=json.dumps({'identification':values['MASTER_IDENTIFICATION'],'password':values['MASTER_PASSWORD']}).encode(),headers={'Content-Type':'application/json'})
            with urllib.request.urlopen(login,timeout=10) as response:token=json.load(response)['token']
            for path in ['/api/products','/api/retazos/products','/api/pedidos/orders','/api/ubicaciones/spaces','/api/v1/logistica/rutas']:
                with urllib.request.urlopen(urllib.request.Request(origin+path,headers={'Authorization':'Bearer '+token}),timeout=10) as response:assert response.status==200
            schema=sql("SELECT n.nspname FROM pg_extension e JOIN pg_namespace n ON n.oid=e.extnamespace WHERE e.extname='postgis'")
            assert schema==expected_schema and before_oid==sql("SELECT oid FROM pg_extension WHERE extname='postgis'")
            assert sql("SELECT version FROM logistica.flyway_schema_history WHERE type='SQL' AND success ORDER BY installed_rank DESC LIMIT 1")=='3'
            with (ROOT/('.cache/spatial-sql-'+scenario+'.log')).open('w') as log:
                run(['exec','-T','postgres-postgis','psql','-U',values['DB_USER'],'-d',values['DB_NAME'],'-v','ON_ERROR_STOP=1'],input=(ROOT/'scripts/production/verify-spatial.sql').read_bytes(),stdout=log,stderr=subprocess.STDOUT)
            ids=subprocess.check_output(command+['ps','-q'],env=env,text=True).split()
            inspect=json.loads(subprocess.check_output(['docker','inspect']+ids))
            assert all(not c['State']['OOMKilled'] and c['RestartCount']==0 for c in inspect)
            assert all(not any(m['Destination']=='/var/lib/postgresql/data' and m['Type']=='volume' for m in c['Mounts']) for c in inspect)
            memory=subprocess.check_output(['docker','stats','--no-stream','--format','{{json .}}']+ids,text=True)
            (ROOT/('.cache/spatial-memory-'+scenario+'.jsonl')).write_text(memory)
            results.append({'scenario':scenario,'healthy_services':9,'extension_schema':schema,'extension_oid_preserved':True,'flyway_version':'3','restarts':0,'oom':False})
            (ROOT/'.cache/spatial-stack-results.json').write_text(json.dumps(results,indent=2))
            print('PASS',scenario,': 9 healthy, extension preserved, Flyway 3 and APIs operational',flush=True)
        finally:
            with (ROOT/('.cache/spatial-containers-'+scenario+'.log')).open('w') as log:
                subprocess.run(command+['logs','--no-color','--tail','100'],env=env,stdout=log,stderr=subprocess.STDOUT)
            # This uniquely named QA project has only tmpfs data. No -v or pg_data volume.
            subprocess.run(command+['down'],env=env,capture_output=True)
