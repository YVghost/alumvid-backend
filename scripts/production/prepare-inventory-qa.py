"""Prepare an offline, transactional QA reset; never connects to a server.
Requires xlrd==2.0.1. Generated business data stays in ignored entrega-pruebas.
"""
import argparse, collections, hashlib, json, re, uuid
from decimal import Decimal, ROUND_DOWN
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
NS = uuid.UUID('6800795d-ef88-45b9-83ea-cf6ce2297987')
def uid(value): return str(uuid.uuid5(NS, value))
def lit(value): return "'" + str(value).replace("'", "''") + "'"
def num(value): return format(Decimal(str(value)), 'f')
def main():
    import xlrd
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('excel', type=Path)
    ap.add_argument('--output', type=Path, default=ROOT/'entrega-pruebas/inventario-vps.local.sql')
    args = ap.parse_args()
    sheet = xlrd.open_workbook(str(args.excel)).sheet_by_index(0)
    rows = [(i+1, sheet.row_values(i)) for i in range(sheet.nrows)
            if sheet.cell_value(i,6) and sheet.cell_value(i,7) and isinstance(sheet.cell_value(i,11),(float,int))]
    if not rows: raise ValueError('No product rows found')
    if len({str(r[6]) for _,r in rows}) != len(rows): raise ValueError('Duplicate codes')
    spaces = {'ALUMINIO':('A1','Estante A1 - Perfiles de aluminio'),
              'VIDRIO':('V1','Caballete V1 - Planchas de vidrio'),
              'ACCESORIOS':('B1','Estante B1 - Accesorios y herrajes'),
              'VYNIL':('C1','Estante C1 - Viniles y empaques'),
              'ACRILICO':('D1','Caballete D1 - Planchas de acrilico'),
              'ACERO INOXIDABLE':('E1','Estante E1 - Acero inoxidable'),
              'ARTICULOS SIN MOVIMIENTO':('F1','Estante F1 - Material de baja rotacion'),
              'SERVICIOS':('S1','Referencia administrativa - Servicios')}
    sql = [r'\set ON_ERROR_STOP on', 'BEGIN;', "SET LOCAL lock_timeout='15s';",
           'LOCK TABLE usuarios.app_user,usuarios.auth_session,usuarios.audit_event IN SHARE MODE;',
           'CREATE TEMP TABLE qa_users_snapshot AS SELECT * FROM usuarios.app_user;',
           'CREATE TEMP TABLE qa_sessions_snapshot AS SELECT * FROM usuarios.auth_session;',
           'CREATE TEMP TABLE qa_audit_snapshot AS SELECT * FROM usuarios.audit_event;']
    # Explicit scope, no CASCADE, no Flyway/usuarios/public operations.
    tables = set()
    for f in (ROOT/'services').glob('*/src/main/resources/db/migration/*.sql'):
        for schema, table in re.findall(r'CREATE TABLE\s+(?:IF NOT EXISTS\s+)?(\w+)\.(\w+)',f.read_text(encoding='utf-8'),re.I):
            if schema in ('inventario','retazos','pedidos','ubicaciones','logistica'): tables.add((schema,table))
    allow = ','.join(lit(s+'.'+t) for s,t in sorted(tables))
    sql += ["DO $$ BEGIN IF EXISTS (SELECT 1 FROM pg_tables WHERE schemaname IN ('inventario','retazos','pedidos','ubicaciones','logistica') AND tablename <> 'flyway_schema_history' AND NOT EXISTS (SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace JOIN pg_depend d ON d.classid='pg_class'::regclass AND d.objid=c.oid AND d.deptype='e' JOIN pg_extension e ON d.refclassid='pg_extension'::regclass AND d.refobjid=e.oid WHERE n.nspname=schemaname AND c.relname=tablename AND e.extname='postgis') AND schemaname||'.'||tablename NOT IN ("+allow+")) THEN RAISE EXCEPTION 'Unexpected application table: review reset scope'; END IF; END $$;",
            'TRUNCATE TABLE '+','.join(s+'.'+t for s,t in sorted(tables))+';',
            "DO $$ BEGIN IF NOT EXISTS(SELECT 1 FROM usuarios.app_user WHERE master AND active) THEN RAISE EXCEPTION 'No active master'; END IF; END $$;",
            'CREATE TEMP TABLE qa_actor AS SELECT id,full_name FROM usuarios.app_user WHERE master AND active;']
    for code,desc in spaces.values():
        sql += ['INSERT INTO ubicaciones.space(id,code,description) VALUES ('+','.join(map(lit,[uid('space:'+code),code,'SIMULADO QA: '+desc]))+');']
    report={'sourceSha256':hashlib.sha256(args.excel.read_bytes()).hexdigest(),'products':len(rows),'categories':dict(collections.Counter(r[1] for _,r in rows)), 'pieces':0,'dimensionsSimulated':[], 'aggregateOnly':[], 'pendingColumnsNotImported':{'delivery':0,'receipt':0}}
    for row,r in rows:
        code=str(r[6]).strip();name=str(r[7]).strip();category=str(r[1]).strip();unit=str(r[8]).strip();stock=Decimal(str(r[11]));pid=uid('product:'+code)
        if stock<0 or unit not in ('UNIDAD','ROLLO','METRO'): raise ValueError('Invalid stock/unit at '+str(row))
        if len(code)>40 or len(name)>150 or len(category)>60 or len(str(r[4]))>150 or len(str(r[5]))>60: raise ValueError('Field exceeds schema at '+str(row))
        space=spaces[category][0]
        # Historical pending figures do not become fresh reservations or future receipts.
        report['pendingColumnsNotImported']['delivery']+=int(Decimal(str(r[12] or 0))!=0)
        report['pendingColumnsNotImported']['receipt']+=int(Decimal(str(r[14] or 0))!=0)
        fmt=None
        if category=='ALUMINIO' and unit=='UNIDAD': fmt=('ALUMINIO',Decimal('6.4'),None,None)
        if category=='VIDRIO' and unit=='UNIDAD':
            match=re.search(r'(\d{2,3}(?:[.,]\d+)?)\s*[Xx*]\s*(\d{2,3}(?:[.,]\d+)?)\s*$',name)
            if match: fmt=('VIDRIO',None,Decimal(match[1].replace(',','.')),Decimal(match[2].replace(',','.')))
        desc='QA basado en Excel, fila '+str(row)+'. Bodega original: '+str(r[9])+'. Ubicacion simulada.'
        if fmt: desc+=' Desglose fisico SIMULADO; no medido. Aluminio 6.40 m supuesto QA.'
        elif category in ('ALUMINIO','VIDRIO'): report['aggregateOnly'].append(code)
        vals=[lit(pid),lit(code),lit(name),lit(category),lit(unit),lit(desc),lit(r[4]),lit(r[5]),lit(space),'0',num(stock),'TRUE','TRUE' if fmt else 'FALSE']
        sql += ['INSERT INTO inventario.product(id,code,name,category,unit,description,supplier,external_code,location,min_stock,stock,active,pieces_managed) VALUES ('+','.join(vals)+');']
        sql += ["INSERT INTO inventario.catalog_event(id,product_id,actor_id,actor_name,action,detail) SELECT "+lit(uid('catalog:'+code))+','+lit(pid)+",id,full_name,'CREADO',"+lit(desc)+' FROM qa_actor;']
        sql += ["INSERT INTO inventario.movement(id,request_id,product_id,type,quantity,delta,stock_before,stock_after,reason,reference,actor_id,actor_name) SELECT "+','.join([lit(uid('movement:'+code)),lit(uid('request:'+code)),lit(pid),"'INGRESO'",num(stock),num(stock),'0',num(stock),lit('Carga QA desde Excel; no compra ni ingreso real'),lit('XLS fila '+str(row))])+',id,full_name FROM qa_actor;']
        if not fmt:
            sql += ['INSERT INTO ubicaciones.placement(product_id,space_id,quantity) VALUES ('+lit(pid)+','+lit(uid('space:'+space))+','+num(stock)+');'];continue
        kind,length,width,height=fmt
        full=length if length else width*height
        fraction=stock%1
        # Round physical precision down and retain residual as explicitly unallocated measure.
        partial=((length or height)*fraction).quantize(Decimal('.0001'),rounding=ROUND_DOWN)
        residual=fraction*full-(partial if length else width*partial)
        sql += ['INSERT INTO retazos.material_format(product_id,kind,full_length_m,full_width_cm,full_height_cm,unallocated_measure,created_by) SELECT '+','.join([lit(pid),lit(kind),num(length) if length else 'NULL',num(width) if width else 'NULL',num(height) if height else 'NULL',num(residual)])+',id FROM qa_actor;']
        for i in range(int(stock)+(1 if partial>0 else 0)):
            is_partial=i==int(stock)
            l=partial if is_partial and length else length
            h=partial if is_partial and height else height
            loc='RA1' if length and is_partial else 'RV1' if is_partial else space
            sql += ['INSERT INTO retazos.piece(id,product_id,length_m,width_cm,height_cm,location) VALUES ('+','.join([lit(uid('piece:'+code+':'+str(i))),lit(pid),num(l) if l else 'NULL',num(width) if width else 'NULL',num(h) if h else 'NULL',lit(loc)])+');'];report['pieces']+=1
        report['dimensionsSimulated'].append(code)
    for code,desc in [('RA1','Estante RA1 - Retazos de aluminio'),('RV1','Caballete RV1 - Retazos de vidrio')]:
        sql += ['INSERT INTO ubicaciones.space(id,code,description) VALUES ('+','.join(map(lit,[uid('space:'+code),code,'SIMULADO QA: '+desc]))+') ON CONFLICT DO NOTHING;', 'UPDATE ubicaciones.space SET description='+lit('SIMULADO QA: '+desc)+' WHERE code='+lit(code)+';']
    for name,table in [('users','app_user'),('sessions','auth_session'),('audit','audit_event')]:
        sql += ['DO $$ BEGIN IF EXISTS ((SELECT * FROM usuarios.'+table+' EXCEPT SELECT * FROM qa_'+name+'_snapshot) UNION ALL (SELECT * FROM qa_'+name+'_snapshot EXCEPT SELECT * FROM usuarios.'+table+")) THEN RAISE EXCEPTION 'Protected users data changed'; END IF; END $$;"]
    sql += ['DO $$ BEGIN IF (SELECT count(*) FROM inventario.product)<>'+str(len(rows))+" THEN RAISE EXCEPTION 'Product count mismatch'; END IF; END $$;",'COMMIT;']
    args.output.parent.mkdir(parents=True,exist_ok=True);args.output.write_text('\n'.join(sql)+'\n',encoding='utf-8')
    report['sqlSha256']=hashlib.sha256(args.output.read_bytes()).hexdigest()
    args.output.with_suffix('.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
    print(json.dumps({k:v for k,v in report.items() if k not in ('dimensionsSimulated','aggregateOnly')},ensure_ascii=False,indent=2))
    print('Aggregate-only products:',len(report['aggregateOnly']));print('Prepared:',args.output)
if __name__=='__main__': main()
