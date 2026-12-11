"""Small fictitious catalog. Production replacement requires the explicit scoped flag.
Preserves the complete usuarios schema. Never operates on Asset Management.
Run on the VPS from the package root containing docs/demo.
"""
import base64
import json
import os
from pathlib import Path
import subprocess
import sys
import time
import uuid
from datetime import datetime, timezone

RESOURCE = '8dxctljetbiy04uvo78rycfj'
if '--replace-production' not in sys.argv or os.environ.get('ALUMVID_DEMO_RESET_RESOURCE') != RESOURCE:
    raise SystemExit('Production reset is opt-in: --replace-production and ALUMVID_DEMO_RESET_RESOURCE must match AlumVid.')
ROOT = Path.cwd()
DATA = ROOT/'docs/demo'
STATE = ROOT/'seed-progress.private.json'
state = json.loads(STATE.read_text()) if STATE.exists() else {'namespace':str(uuid.uuid4()),'steps':{}}
def save():
    STATE.write_text(json.dumps(state)); STATE.chmod(0o600)
def once(key, action):
    if key not in state['steps']:
        state['steps'][key] = action(); save()
    return state['steps'][key]
def command(key): return str(uuid.uuid5(uuid.UUID(state['namespace']),key))
def run(args, **kwargs): return subprocess.run(args,check=True,capture_output=True,**kwargs)
def containers():
    ids=run(['docker','ps','-aq','--filter','label=com.docker.compose.project='+RESOURCE],text=True).stdout.split()
    return json.loads(run(['docker','inspect']+ids,text=True).stdout)
def service(cs,name): return next(c for c in cs if c['Config']['Labels']['com.docker.compose.service']==name)
cs=containers();pg=service(cs,'postgres-postgis');auth=service(cs,'usuarios-service');noti=service(cs,'notificaciones-service')
env=dict(x.split('=',1) for x in auth['Config']['Env'])
BASE=os.environ.get('DEMO_API_URL','https://api.mateovghost.com')
if not any(m.get('Name')==RESOURCE+'_pg-data' for m in pg['Mounts']): raise SystemExit('Unexpected database volume')
def sql(query):
    r=run(['docker','exec',pg['Id'],'sh','-c','exec psql -X -U "$POSTGRES_USER" -d "$POSTGRES_DB" -At -v ON_ERROR_STOP=1 -c "$1"','sh',query],text=True)
    return r.stdout.strip()
def users(): return sql("SELECT coalesce(json_agg(to_jsonb(u) ORDER BY id),'[]'::json)::text FROM usuarios.app_user u")
def reset():
    before=users()
    backup=ROOT/'before-demo.dump'
    with backup.open('wb') as f:
        r=subprocess.run(['docker','exec',pg['Id'],'sh','-c','exec pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Fc'],stdout=f,stderr=subprocess.PIPE)
    backup.chmod(0o600)
    if r.returncode or backup.stat().st_size < 1000: raise RuntimeError('Backup failed; no data changed')
    with backup.open('rb') as f: subprocess.run(['docker','exec','-i',pg['Id'],'pg_restore','-l'],stdin=f,stdout=subprocess.DEVNULL,stderr=subprocess.PIPE,check=True)
    (ROOT/'users-before.private.json').write_text(before);(ROOT/'users-before.private.json').chmod(0o600)
    # NO CASCADE: an unexpected foreign key aborts instead of reaching another schema.
    sql("DO $$ DECLARE names text; BEGIN SELECT string_agg(format('%I.%I',schemaname,tablename),',') INTO names FROM pg_tables WHERE schemaname IN ('inventario','retazos','pedidos','ubicaciones','logistica','proveedores','compras','ajustes','flota','notificaciones','reportes') AND tablename <> 'flyway_schema_history' AND NOT (schemaname='notificaciones' AND tablename='device') AND NOT (schemaname='ubicaciones' AND tablename='warehouse_settings') AND NOT EXISTS(SELECT 1 FROM pg_depend dep JOIN pg_class cls ON cls.oid=dep.objid JOIN pg_namespace ns ON ns.oid=cls.relnamespace WHERE dep.classid='pg_class'::regclass AND dep.refclassid='pg_extension'::regclass AND dep.deptype='e' AND ns.nspname=schemaname AND cls.relname=tablename); IF names IS NULL THEN RAISE EXCEPTION 'No business tables'; END IF; EXECUTE 'TRUNCATE TABLE '||names||' RESTART IDENTITY'; INSERT INTO notificaciones.source_cursor(source) VALUES ('operaciones'); INSERT INTO ubicaciones.warehouse_settings(id) VALUES (1) ON CONFLICT(id) DO NOTHING; END $$;")
    if users()!=before: raise RuntimeError('Unexpected user change')
    return True

def call(path, method='GET', body=None, token=None, raw=False):
    config=['url = '+json.dumps(BASE+path),'request = '+json.dumps(method),'header = "Content-Type: application/json"']
    if body is not None: config.append('data = '+json.dumps(json.dumps(body)))
    if token: config.append('header = '+json.dumps('Authorization: Bearer '+token))
    r=run(['curl','-sS','--max-time','60','--config','-','-w','\n%{http_code}'],input='\n'.join(config)+'\n',text=True)
    payload,status=r.stdout.rsplit('\n',1)
    if status not in ('200','201','204'): raise RuntimeError(method+' '+path+' HTTP '+status)
    return json.loads(payload) if payload else {}

def ruc(seed):
    for i in range(100):
        base='179'+str(seed+i).zfill(6)
        remainder=sum(int(c)*w for c,w in zip(base,[4,3,2,7,6,5,4,3,2]))%11
        digit=0 if remainder==0 else 11-remainder
        if digit<10: return base+str(digit)+'001'
    raise RuntimeError('RUC fixture')

run(['docker','stop',noti['Id']])
token=None
try:
    once('reset',reset)
    token=call('/api/v1/auth/login','POST',{'identification':env['MASTER_IDENTIFICATION'],'password':env['MASTER_PASSWORD']})['accessToken']
    catalog=json.loads((DATA/'catalogo-ficticio.json').read_text())
    credits={r['file']:r for r in json.loads((DATA/'fotos-creditos.json').read_text())}
    for row in catalog['spaces']:
        once('space:'+row['code'],lambda row=row:call('/api/ubicaciones/spaces','POST',{**row,'active':True,'capacityValue':500 if row['code']=='E1' else 200,'capacityUnit':'PIEZAS'},token))
    suppliers=[]
    for i,name in enumerate(['Vidrios de Muestra','Perfiles y Accesorios Demo']):
        suppliers.append(once('supplier:'+str(i),lambda i=i,name=name:call('/api/proveedores/suppliers','POST',{'name':name,'ruc':ruc(123400+i*100),'phone':'0990000000','email':'proveedor'+str(i)+'@example.test','contact':'Contacto ficticio','address':'Direccion de demostracion, Quito','active':True},token)))
    for row in catalog['products']:
        code=row['code'];supplier=suppliers[0 if row['category']=='VIDRIO' else 1];credit=credits[row['photo']]
        description='Producto ficticio para pruebas. Foto general de muestra: '+credit['author']+'; '+credit['license']+'. '+credit['source']
        product=once('product:'+code,lambda row=row,description=description:call('/api/products','POST',{'code':code,'name':row['name'],'category':row['category'],'unit':'UNIDAD','description':description[:500],'supplier':supplier['name'],'externalCode':'','location':row.get('location',''),'minStock':str(row['minimum']),'active':True},token))
        if 'format' in row: once('format:'+code,lambda row=row:call('/api/retazos/products/'+product['id']+'/format','PUT',row['format'],token))
        once('supplier-product:'+code,lambda:call('/api/proveedores/suppliers/'+supplier['id']+'/products','POST',{'productId':product['id'],'externalCode':code,'active':True},token))
        entries=row.get('entries',[{'quantity':row.get('stock',0),'location':row.get('location','E1')}])
        purchase=once('purchase:'+code,lambda:call('/api/compras','POST',{'requestId':command('purchase:'+code),'supplierId':supplier['id'],'reference':'DEMO-'+code,'notes':'Carga ficticia inicial con recepciones parciales por medida','lines':[{'productId':product['id'],'quantity':sum(e['quantity'] for e in entries)}]},token))
        line=purchase['lines'][0]
        for index,entry in enumerate(entries):
            key=code+':'+str(index)
            receipt=once('receipt:'+key,lambda entry=entry,key=key:call('/api/compras/'+purchase['id']+'/receipts','POST',{'requestId':command('receipt:'+key),'lines':[{'lineId':line['id'],**entry}]},token))
            applied=once('apply:'+key,lambda:call('/api/compras/receipts/'+receipt['id']+'/apply','POST',{},token))
            if applied.get('state')!='APLICADO':
                state['steps'].pop('apply:'+key,None);save()
                raise RuntimeError('Receipt pending; resume after investigating '+key)
        if not state['steps'].get('photo:'+code):
            boundary='AlumVidPhoto'+uuid.uuid4().hex
            body=('--'+boundary+'\r\nContent-Disposition: form-data; name="file"; filename="sample.png"\r\nContent-Type: image/png\r\n\r\n').encode()+(DATA/row['photo']).read_bytes()+('\r\n--'+boundary+'--\r\n').encode()
            # Header is passed through stdin configuration; no token in process arguments.
            config='url = '+json.dumps(BASE+'/api/inventario/masters/'+product['id']+'/photo')+'\nheader = '+json.dumps('Authorization: Bearer '+token)+'\nheader = '+json.dumps('Content-Type: multipart/form-data; boundary='+boundary)+'\n'
            photo=ROOT/'photo-upload.private.bin';photo.write_bytes(body);photo.chmod(0o600)
            try:
                r=run(['curl','-sS','--fail','--max-time','60','--config','-','--data-binary','@'+str(photo)],input=config,text=True)
            finally: photo.unlink(missing_ok=True)
            state['steps']['photo:'+code]=True;save()
    for plate,model in [('PAA1234','Camioneta de reparto DEMO'),('PBB2345','Furgon de reparto DEMO'),('PCC3456','Camioneta de apoyo DEMO')]:
        once('fleet:'+plate,lambda plate=plate,model=model:call('/api/flota/vehicles','POST',{'plate':plate,'model':model,'active':True,'state':'DISPONIBLE'},token))
    if users()!=(ROOT/'users-before.private.json').read_text(): raise RuntimeError('Users changed during loading')
    sql("TRUNCATE notificaciones.delivery,notificaciones.inbox,notificaciones.projected_event,notificaciones.stock_alert; UPDATE notificaciones.source_cursor SET started_at=CURRENT_TIMESTAMP WHERE source='operaciones'")
    state['complete']=True;save()
    print(json.dumps({'products':len(catalog['products']),'spaces':len(catalog['spaces']),'suppliers':2,'vehicles':3,'usersPreserved':True,'backup':'before-demo.dump','photos':15,'ordersCreated':0}))
finally:
    if token:
        try: call('/api/v1/auth/logout','POST',token=token)
        except Exception: pass
    run(['docker','start',noti['Id']])
