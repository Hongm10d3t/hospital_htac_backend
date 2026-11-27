#!/usr/bin/env python3
"""HTAC V1-V4 workflow fixture generator. Read README.md before apply."""
import argparse
from collections import Counter,defaultdict
from datetime import date
from decimal import Decimal
import csv
import getpass
import gzip
import hashlib
import json
import os
from pathlib import Path
import re
import sys

from common import BASE,TARGET,COLUMNS,CODE,PREFIX,VERSION,SeedError,canonical,digest,as_dt,day_of,days,indexed
from workflow import Workflow
from validation import validate


def select(conn,sql,args=None):
    with conn.cursor() as cur:
        cur.execute(sql,args)
        return cur.fetchall()


def connect(settings):
    try:import pymysql
    except ImportError as exc:raise SeedError('Chạy python -m pip install -r requirements.txt trước.') from exc
    key=settings.get('password_env','HTAC_DB_PASSWORD')
    password=os.environ.get(key)
    if password is None:password=getpass.getpass(f'Mật khẩu MySQL ({settings["user"]}): ')
    args=dict(host=settings.get('host','127.0.0.1'),port=int(settings.get('port',3306)),user=settings['user'],
        password=password,database=settings['database'],charset='utf8mb4',autocommit=True,
        connect_timeout=10,read_timeout=600,write_timeout=600,cursorclass=pymysql.cursors.DictCursor)
    if settings.get('ssl_ca'):args['ssl']=dict(ca=settings['ssl_ca'],check_hostname=True)
    conn=pymysql.connect(**args)
    select(conn,"SET SESSION time_zone='+00:00'")
    server=select(conn,'SELECT VERSION() AS version,UTC_TIMESTAMP(6) AS server_now')[0]
    version=server['version'];match=re.match(r'(\d+)\.(\d+)\.(\d+)',version)
    if 'MariaDB' in version or not match or tuple(map(int,match.groups()))<(8,0,16):
        conn.close();raise SeedError('Gói hỗ trợ MySQL 8.0.16+ như schema đã cung cấp.')
    if select(conn,'SELECT @@SESSION.foreign_key_checks AS enabled')[0]['enabled']!=1:
        conn.close();raise SeedError('Connection phải bật foreign_key_checks; không nạp khi FK bị tắt.')
    return conn,server


def snapshot(conn):
    schema={t:[] for t in BASE+TARGET}
    engines={r['TABLE_NAME']:r['ENGINE'] for r in select(conn,
        'SELECT TABLE_NAME,ENGINE FROM information_schema.TABLES WHERE TABLE_SCHEMA=DATABASE()')}
    bad=[t for t in BASE+TARGET if t in engines and engines[t]!='InnoDB']
    if bad:raise SeedError('Cần InnoDB để bảo đảm transaction/rollback: '+', '.join(bad))
    columns=select(conn,"""SELECT TABLE_NAME,COLUMN_NAME,DATA_TYPE,COLUMN_TYPE,IS_NULLABLE,COLUMN_DEFAULT,
        EXTRA,CHARACTER_MAXIMUM_LENGTH,NUMERIC_PRECISION,NUMERIC_SCALE FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA=DATABASE() ORDER BY TABLE_NAME,ORDINAL_POSITION""")
    for c in columns:
        if c['TABLE_NAME'] in schema:schema[c['TABLE_NAME']].append(c)
    missing=[t for t,v in schema.items() if not v]
    if missing:raise SeedError('Thiếu bảng; chạy đúng migrations V1-V4: '+', '.join(missing))
    for t in TARGET:
        absent=set(COLUMNS[t])-{c['COLUMN_NAME'] for c in schema[t]}
        if absent:raise SeedError(f'{t} thiếu cột {sorted(absent)}; đối chiếu migrations V1-V4.')
        extras=[c['COLUMN_NAME'] for c in schema[t] if c['COLUMN_NAME'] not in COLUMNS[t]
                and c['IS_NULLABLE']=='NO' and c['COLUMN_DEFAULT'] is None and not c['EXTRA']]
        if extras:raise SeedError(f'{t} có cột bắt buộc ngoài phiên bản hỗ trợ: {extras}')
    base={};operational={};fingerprints={}
    for t in BASE+TARGET:
        key='user_id' if t=='doctor_profile' else 'id'
        rows=canonical(select(conn,f'SELECT * FROM `{t}` ORDER BY `{key}`'))
        fingerprints[t]=digest(rows)
        if t in BASE:
            if t=='user_account':
                for row in rows:row.pop('password_hash',None)
            base[t]=rows
        else:operational[t]=rows
    if len(base['hospital_config'])!=1 or base['hospital_config'][0]['id']!=1:
        raise SeedError('hospital_config phải có đúng singleton id=1.')
    return dict(base=base,operational=operational,fingerprints=fingerprints,schema=canonical(schema))


def load_readonly(conn):
    select(conn,'START TRANSACTION WITH CONSISTENT SNAPSHOT, READ ONLY')
    try:
        result=snapshot(conn);conn.commit();return result
    except BaseException:conn.rollback();raise


def write_json(path,value):
    path=Path(path);temp=path.with_name(path.name+'.tmp')
    temp.write_text(json.dumps(canonical(value),ensure_ascii=False,indent=2),encoding='utf-8')
    temp.replace(path)


def plan_path(out):return Path(out)/'plan.json.gz'


def save_plan(out,payload):
    out=Path(out);out.mkdir(parents=True,exist_ok=True);path=plan_path(out);temp=path.with_name(path.name+'.tmp')
    with gzip.open(temp,'wt',encoding='utf-8',compresslevel=6) as stream:json.dump(payload,stream,ensure_ascii=False,separators=(',',':'))
    temp.replace(path)
    (out/'plan.sha256').write_text(hashlib.sha256(path.read_bytes()).hexdigest()+'\n',encoding='ascii')


def load_plan(out):
    out=Path(out);path=plan_path(out)
    if hashlib.sha256(path.read_bytes()).hexdigest()!=(out/'plan.sha256').read_text(encoding='ascii').strip():
        raise SeedError('Checksum plan không khớp; không ghi database.')
    with gzip.open(path,'rt',encoding='utf-8') as stream:return json.load(stream)


def write_demo_manifest(out,payload,base):
    rows=payload['tables'];accounts=indexed(base['user_account']);slots=indexed(rows['clinic_slot'])
    examples=[]
    for v in rows['medical_visit']:
        if v['status'] in ('WAITING','IN_PROGRESS'):
            s=slots[v['slot_id']]
            examples.append(dict(visit_id=v['id'],status=v['status'],slot_id=s['id'],room_id=s['room_id'],
                doctor_id=s['doctor_id'],doctor_username=accounts[s['doctor_id']]['username'],patient_id=v['patient_id']))
    staff=[dict(id=a['id'],username=a['username'],role=a['role']) for a in accounts.values()
           if a['is_active'] and a['role'] in ('ADMIN','RECEPTIONIST','PHARMACIST')]
    patients=[]
    for p in base['patient']:
        if p['user_id'] in accounts and accounts[p['user_id']]['is_active']:
            patients.append(dict(patient_id=p['id'],username=accounts[p['user_id']]['username']))
            if len(patients)==10:break
    write_json(out/'demo_manifest.json',dict(as_of_utc=payload['metadata']['as_of_utc'],active_visits=examples,
        staff_accounts=staff,patient_accounts=patients,
        draft_requests=[r['id'] for r in rows['purchase_request'] if r['status']=='DRAFT'],
        pending_requests=[r['id'] for r in rows['purchase_request'] if r['status']=='PENDING'],
        sample_issued_prescriptions=[r['id'] for r in rows['prescription'] if r['status']=='ISSUED'][-15:],
        sample_stock_documents=[r['id'] for r in rows['stock_document']][-15:]))


def generate_plan(conn,config,scenarios,out,asof):
    if plan_path(out).exists():
        old=load_plan(out)
        if old['metadata']['generation']!=config:raise SeedError('Thư mục đã có plan với cấu hình khác; chọn --out mới.')
        print('Đã có plan; giữ nguyên file. Dùng apply/verify để tiếp tục.');return old
    snap=load_readonly(conn);workflow=Workflow(snap,config,scenarios,asof)
    for table,field in CODE.items():
        if any(r[field].startswith(PREFIX[table]+workflow.run_key) for r in snap['operational'][table]):
            raise SeedError('Database đã có mã của lần sinh này; dùng apply/verify với thư mục plan gốc, không đổi seed để chèn trùng.')
    rows,meta=workflow.generate()
    meta.update(version=VERSION,as_of_utc=canonical(asof),generation=config,before_fingerprints=snap['fingerprints'],
        before_counts={t:len(snap['operational'][t]) for t in TARGET},
        before_max_id={t:max((r['id'] for r in snap['operational'][t]),default=0) for t in TARGET},
        base_counts={t:len(v) for t,v in snap['base'].items()},schema_fingerprint=digest(snap['schema']))
    result=validate(snap['base'],snap['operational'],rows,meta,snap['schema'])
    payload=dict(metadata=meta,tables=rows);save_plan(out,payload)
    brief={k:v for k,v in result.items() if k!='final_positions'}
    brief.update(history_start=meta['history_start'],history_end_exclusive=meta['history_end'],as_of_utc=meta['as_of_utc'],
        base_counts=meta['base_counts'],first_eligible_batch_day=meta['first_eligible_batch_day'],synthetic=True,
        notes=['Không thay đổi chín bảng nền; ID lấy trực tiếp từ database.',
               'Chỉ dùng lô chưa có dòng chứng từ để bảo toàn sổ kho cũ.',
               'Độ phủ lịch sử thuốc phụ thuộc mốc tạo/hạn dùng/trạng thái lô.',
               'Dữ liệu tổng hợp để thử pipeline, chưa đủ đánh giá mùa vụ năm.'])
    write_json(Path(out)/'generation_report.json',brief)
    write_json(Path(out)/'inventory_expected.json',result['final_positions'])
    write_demo_manifest(Path(out),payload,snap['base'])
    print('Đã tạo plan và kiểm tra nghiệp vụ; database chưa được ghi.')
    print(json.dumps(meta['rows'],ensure_ascii=False));return payload


def compare_rows(expected,actual,table):
    fields=COLUMNS[table]
    return digest(sorted([{k:r[k] for k in fields} for r in expected],key=lambda r:r['id']))==digest(sorted([{k:r[k] for k in fields} for r in actual],key=lambda r:r['id']))


def split_existing(snap,payload):
    old={};new={};complete=True;present=False
    for t in TARGET:
        ids={r['id'] for r in payload['tables'][t]}
        new[t]=[r for r in snap['operational'][t] if r['id'] in ids]
        old[t]=[r for r in snap['operational'][t] if r['id'] not in ids]
        present=present or bool(new[t]);complete=complete and compare_rows(payload['tables'][t],new[t],t)
    return old,new,complete,present


def check_base(snap,payload):
    for t in BASE:
        if snap['fingerprints'][t]!=payload['metadata']['before_fingerprints'][t]:raise SeedError(f'Bảng nền {t} đã đổi sau plan; không ghi theo plan cũ.')
    if digest(snap['schema'])!=payload['metadata']['schema_fingerprint']:raise SeedError('Schema thay đổi sau plan; đối chiếu migration mới.')


def verify(conn,payload,out=None):
    snap=load_readonly(conn);old,new,complete,present=split_existing(snap,payload)
    if not complete:raise SeedError('Dữ liệu database chưa đủ hoặc đã đổi so với plan; không tự ghi đè.')
    result=validate(snap['base'],old,new,payload['metadata'],snap['schema'])
    result['mode']='database_verification'
    result['base_unchanged_since_plan']=all(snap['fingerprints'][t]==payload['metadata']['before_fingerprints'][t] for t in BASE)
    if out:write_json(Path(out)/'verification_report.json',{k:v for k,v in result.items() if k!='final_positions'})
    return result


def apply(conn,payload,out,inject_failure=False):
    lock=('htac_workflow_seed:'+str(select(conn,'SELECT DATABASE() AS db')[0]['db']))[:64]
    if select(conn,'SELECT GET_LOCK(%s,10) AS acquired',(lock,))[0]['acquired']!=1:raise SeedError('Một lần nạp khác đang giữ khóa; thử lại sau.')
    try:
        select(conn,'SET TRANSACTION ISOLATION LEVEL READ COMMITTED');conn.begin()
        for t in BASE+TARGET:
            key='user_id' if t=='doctor_profile' else 'id'
            select(conn,f'SELECT `{key}` FROM `{t}` '+('FOR SHARE' if t in BASE else 'FOR UPDATE'))
        snap=snapshot(conn);check_base(snap,payload)
        old,new,complete,present=split_existing(snap,payload)
        if complete:
            conn.rollback();result=verify(conn,payload,out)
            print('Dữ liệu đã có và khớp plan; không chèn thêm dòng nào.');return result
        if present:raise SeedError('ID trong plan đã được sử dụng hoặc bộ dữ liệu chỉ tồn tại một phần; không tự sửa.')
        for t in TARGET:
            if snap['fingerprints'][t]!=payload['metadata']['before_fingerprints'][t]:raise SeedError(f'{t} đã đổi sau plan; dừng để tránh xung đột ID/lịch/tồn.')
        validate(snap['base'],snap['operational'],payload['tables'],payload['metadata'],snap['schema'])
        with conn.cursor() as cur:
            for t in TARGET:
                cols=COLUMNS[t]
                statement=f'INSERT INTO `{t}` ('+','.join(f'`{c}`' for c in cols)+') VALUES ('+','.join(['%s']*len(cols))+')'
                rows=payload['tables'][t]
                for offset in range(0,len(rows),500):cur.executemany(statement,[tuple(r[c] for c in cols) for r in rows[offset:offset+500]])
                print(f'  {t}: +{len(rows):,}',flush=True)
        if inject_failure:raise SeedError('Injected failure for rollback integration test.')
        after=snapshot(conn);check_base(after,payload)
        old,actual,complete,present=split_existing(after,payload)
        if not complete:raise SeedError('Đối chiếu dữ liệu vừa ghi không khớp plan.')
        for t in TARGET:
            if digest(old[t])!=payload['metadata']['before_fingerprints'][t]:raise SeedError(f'Dữ liệu khác trong {t} đã đổi trong lúc nạp.')
        result=validate(after['base'],old,actual,payload['metadata'],after['schema'])
        conn.commit();result['committed']=True
        print('THANH_CONG: đã COMMIT và đối chiếu chín bảng nghiệp vụ.')
        try:write_json(Path(out)/'apply_report.json',{k:v for k,v in result.items() if k!='final_positions'})
        except OSError as exc:raise SeedError('Đã COMMIT nhưng không ghi được báo cáo; giữ plan và chạy verify, không sinh lại dữ liệu.') from exc
        return result
    except BaseException:conn.rollback();raise
    finally:select(conn,'SELECT RELEASE_LOCK(%s) AS released',(lock,))


def export_daily(conn,payload,out):
    snap=load_readonly(conn);base=snap['base'];rows=snap['operational'];meta=payload['metadata']
    start=date.fromisoformat(meta['history_start']);end=date.fromisoformat(meta['history_end'])
    out=Path(out);out.mkdir(parents=True,exist_ok=True)
    visits=defaultdict(Counter)
    for v in rows['medical_visit']:
        if v['status']!='VOIDED':visits[str(day_of(v['arrived_at']))][v['status']]+=1
    with (out/'visits_daily.csv').open('w',encoding='utf-8-sig',newline='') as f:
        writer=csv.writer(f);writer.writerow(['date','weekday','configured_workday','visits','completed','not_completed'])
        for day in days(start,end):
            c=visits[str(day)]
            writer.writerow([day,day.weekday(),int(day.weekday() in meta['generation']['working_weekdays']),sum(c.values()),c['COMPLETED'],c['NOT_COMPLETED']])
    prescribed=Counter();dispensed=Counter();first={};docs=indexed(rows['stock_document'])
    batches=indexed(base['medicine_batch']);rx=indexed(rows['prescription'])
    for pi in rows['prescription_item']:
        p=rx[pi['prescription_id']]
        if p['status']=='ISSUED':prescribed[(str(day_of(p['issued_at'])),pi['medicine_id'])]+=Decimal(pi['quantity'])
    for i in rows['stock_document_item']:
        d=docs[i['document_id']]
        if d['status']!='POSTED':continue
        day=str(day_of(d['occurred_at']));b=batches[i['batch_id']];mid=b['medicine_id']
        if d['type']=='DISPENSE':
            dispensed[(day,mid)]+=Decimal(i['quantity'])
            first[mid]=min(day,first.get(mid,day))
        if d['type'] in ('OPENING','RECEIPT') and d['stock_bucket']=='AVAILABLE' and b['status']=='ACTIVE' and b['expiry_date']>day and Decimal(i['quantity'])>0:
            first[mid]=min(day,first.get(mid,day))
    coverage=[]
    with (out/'medicines_daily.csv').open('w',encoding='utf-8-sig',newline='') as f:
        writer=csv.writer(f);writer.writerow(['date','medicine_id','medicine_code','base_unit','has_stock_history','prescribed_quantity','dispensed_quantity'])
        for m in base['medicine']:
            mid=m['id'];observed=positive=0
            for day in days(start,end):
                key=str(day);known=mid in first and key>=first[mid];used=dispensed[(key,mid)]
                observed+=int(known);positive+=int(known and used>0)
                writer.writerow([key,mid,m['code'],m['base_unit'],int(known),str(prescribed[(key,mid)]),str(used) if known else ''])
            coverage.append(dict(medicine_id=mid,code=m['code'],first_stock_day=first.get(mid),observed_days=observed,
                positive_dispensing_days=positive,enough_for_initial_experiment=observed>=90 and positive>=14))
    write_json(out/'coverage_report.json',dict(synthetic=True,calendar_days=(end-start).days,annual_seasonality_validated=False,
        medicine_coverage=coverage,note='Ô trống trước lịch sử nhập/cấp đã quan sát là chưa có độ phủ, không tự điền 0. Phần chưa nhận hiện tại không phải lịch sử thiếu thuốc theo ngày.'))
    print('Đã xuất chuỗi ngày theo tiêu chí M08; chưa huấn luyện mô hình.')


def main(argv=None):
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('command',choices=['inspect','plan','apply','verify','export','smoke-api'])
    parser.add_argument('--config',default='config.json');parser.add_argument('--out')
    parser.add_argument('--history-days',type=int);parser.add_argument('--daily-visits',type=int)
    parser.add_argument('--future-days',type=int);parser.add_argument('--seed',type=int)
    parser.add_argument('--as-of',help='ISO UTC không ở tương lai; dùng cho kiểm thử tái lập.')
    args=parser.parse_args(argv);cfgpath=Path(args.config).resolve()
    cfg=json.loads(cfgpath.read_text(encoding='utf-8-sig'));gen=cfg['generation']
    for field,value in [('history_days',args.history_days),('average_daily_visits',args.daily_visits),('future_days',args.future_days),('random_seed',args.seed)]:
        if value is not None:gen[field]=value
    if not 1<=gen['history_days']<=1826 or not 1<=gen['average_daily_visits']<=1000 or not 0<=gen['future_days']<=60:raise SeedError('history_days: 1-1826; daily_visits: 1-1000; future_days: 0-60.')
    if not gen['working_weekdays'] or any(x not in range(7) for x in gen['working_weekdays']):raise SeedError('working_weekdays dùng 0=Thứ Hai đến 6=Chủ Nhật.')
    if any(not isinstance(v,(int,float)) or v<0 for v in gen.get('day_multipliers',{}).values()):raise SeedError('day_multipliers phải là hệ số không âm.')
    out=Path(args.out or cfg.get('output_directory','generated'))
    if not out.is_absolute():out=cfgpath.parent/out
    if args.command=='smoke-api':
        from smoke_api import smoke
        smoke(cfg,load_plan(out),out);return 0
    conn,server=connect(cfg['database'])
    try:
        asof=as_dt(args.as_of) if args.as_of else as_dt(server['server_now'])
        if asof>as_dt(server['server_now']):raise SeedError('Thời điểm tham chiếu nằm sau đồng hồ MySQL.')
        if args.command=='inspect':
            snap=load_readonly(conn)
            print(json.dumps(dict(mysql_version=server['version'],server_utc=canonical(server['server_now']),
                base_counts={t:len(v) for t,v in snap['base'].items()},operational_counts={t:len(v) for t,v in snap['operational'].items()},
                earliest_batch_utc=min((b['created_at'] for b in snap['base']['medicine_batch']),default=None)),ensure_ascii=False,indent=2))
        elif args.command=='plan':generate_plan(conn,gen,json.loads((Path(__file__).parent/'scenarios.json').read_text(encoding='utf-8')),out,asof)
        else:
            payload=load_plan(out)
            if args.command=='apply':apply(conn,payload,out)
            elif args.command=='verify':
                result=verify(conn,payload,out);print(f'THANH_CONG: {result["check_evaluations"]:,} phép kiểm tra đạt.')
            elif args.command=='export':verify(conn,payload);export_daily(conn,payload,out)
        return 0
    finally:conn.close()


if __name__=='__main__':
    try:raise SystemExit(main())
    except (SeedError,FileNotFoundError,ValueError,KeyError) as exc:
        print('DỪNG:',exc,file=sys.stderr);raise SystemExit(2)
    except Exception as exc:
        print(f'LỖI {type(exc).__name__}: {exc}',file=sys.stderr);raise SystemExit(3)
