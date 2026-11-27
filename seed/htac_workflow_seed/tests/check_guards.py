#!/usr/bin/env python3
"""Mutation tests against a plan. SELECT only; corrupt copies stay in RAM."""
import argparse,copy,json,sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
import seed
from common import SeedError,indexed
from validation import validate


def run_mutations(base,old,tables,meta,schema):
    rooms=indexed(base['clinic_room']);slot=tables['clinic_slot'][0]
    other_doctor=next(d['user_id'] for d in base['doctor_profile'] if d['specialty_id']!=rooms[slot['room_id']]['specialty_id'])
    docs=indexed(tables['stock_document'])
    first_dispense=next(i['id'] for i in tables['stock_document_item'] if docs[i['document_id']]['type']=='DISPENSE')
    receipt=next(d for d in docs.values() if d['type']=='RECEIPT' and d['purchase_request_id'])
    other_supplier=next(s['id'] for s in base['supplier'] if s['id']!=receipt['supplier_id'])
    def assignment(r):r['clinic_slot'][0]['doctor_id']=other_doctor
    def overdispense(r):next(i for i in r['stock_document_item'] if i['id']==first_dispense)['quantity']='99999999.000'
    def day(r):r['medical_visit'][0]['queue_date']='2020-01-01'
    def supplier(r):next(d for d in r['stock_document'] if d['id']==receipt['id'])['supplier_id']=other_supplier
    result=[]
    for name,mutate in [('wrong_specialty',assignment),('over_dispensing',overdispense),('wrong_business_day',day),('wrong_receipt_supplier',supplier)]:
        changed=copy.deepcopy(tables);mutate(changed)
        try:validate(base,old,changed,meta,schema)
        except SeedError:result.append(dict(case=name,rejected=True));print('PASS:',name,flush=True)
        else:raise AssertionError('Validator did not reject '+name)
    return result


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--config',default='config.json');parser.add_argument('--out')
    a=parser.parse_args();path=Path(a.config).resolve();cfg=json.loads(path.read_text(encoding='utf-8-sig'))
    out=Path(a.out or cfg.get('output_directory','generated'))
    if not out.is_absolute():out=path.parent/out
    plan=seed.load_plan(out);conn,_=seed.connect(cfg['database'])
    try:
        snap=seed.load_readonly(conn);old,new,complete,present=seed.split_existing(snap,plan)
        if present and not complete:raise SeedError('Database đã đổi/plan chỉ tồn tại một phần; không chạy bộ thử trên snapshot không khớp.')
        existing=old if complete else snap['operational']
        validate(snap['base'],existing,plan['tables'],plan['metadata'],snap['schema'])
        result=run_mutations(snap['base'],existing,plan['tables'],plan['metadata'],snap['schema'])
        seed.write_json(out/'guard_test_report.json',dict(passed=True,business_writes=False,cases=result))
    finally:conn.close()


if __name__=='__main__':main()
