"""Independent validation of relations, lifecycle state and temporal stock ledger."""
from collections import Counter,defaultdict
from datetime import date
from decimal import Decimal
from common import TARGET,COLUMNS,CODE,SeedError,as_dt,day_of,indexed


def validate(base,existing,generated,metadata,schema=None):
    errors=[];checks=Counter()
    def check(ok,rule,table='',id=None):
        checks[rule]+=1
        if not ok and len(errors)<50:errors.append(dict(rule=rule,table=table,id=id))
    def dt(v):return as_dt(v) if v is not None else None
    def qty(v):return Decimal(v) if v is not None else None
    all_rows={t:existing.get(t,[])+generated[t] for t in TARGET}
    idx={t:indexed(rows) for t,rows in all_rows.items()}
    accounts=indexed(base['user_account']);patients=indexed(base['patient'])
    profiles=indexed(base['doctor_profile'],'user_id');rooms=indexed(base['clinic_room'])
    specs=indexed(base['specialty']);meds=indexed(base['medicine']);batches=indexed(base['medicine_batch'])
    suppliers=indexed(base['supplier']);now=as_dt(metadata['as_of_utc'])
    old_batches={r['batch_id'] for r in existing.get('stock_document_item',[])}
    new_ids={t:{r['id'] for r in generated[t]} for t in TARGET}
    def role(id,expected):return id in accounts and accounts[id]['role']==expected and accounts[id]['is_active']
    refs={
      'clinic_slot':{'room_id':rooms,'doctor_id':profiles},
      'appointment':{'patient_id':patients,'slot_id':idx['clinic_slot'],'confirmed_by':accounts},
      'medical_visit':{'patient_id':patients,'slot_id':idx['clinic_slot'],'room_id':rooms,'appointment_id':idx['appointment']},
      'prescription':{'visit_id':idx['medical_visit'],'doctor_id':profiles},
      'prescription_item':{'prescription_id':idx['prescription'],'medicine_id':meds},
      'purchase_request':{'supplier_id':suppliers,'reviewed_by':accounts},
      'purchase_request_item':{'request_id':idx['purchase_request'],'medicine_id':meds},
      'stock_document':{'supplier_id':suppliers,'prescription_id':idx['prescription'],'purchase_request_id':idx['purchase_request'],'posted_by':accounts},
      'stock_document_item':{'document_id':idx['stock_document'],'batch_id':batches,'prescription_item_id':idx['prescription_item'],'source_item_id':idx['stock_document_item']}}
    for table in TARGET:
        check(len(idx[table])==len(all_rows[table]),'primary_key_unique',table)
        if table in CODE:
            codes=[r[CODE[table]].casefold() for r in all_rows[table]]
            check(len(codes)==len(set(codes)),'business_code_unique',table)
        for row in generated[table]:
            rid=row['id'];check(rid>0,'positive_id',table,rid)
            check(set(row)==set(COLUMNS[table]),'column_shape',table,rid)
            check(dt(row['created_at'])<=dt(row['updated_at'])<=now,'audit_order',table,rid)
            for field in ('created_by','updated_by'):
                check(row[field] is None or row[field] in accounts,'audit_fk',table,rid)
                if row[field] in accounts and accounts[row[field]]['role']!='DOCTOR':
                    event=row['created_at'] if field=='created_by' else row['updated_at']
                    check(dt(accounts[row[field]]['created_at'])<=dt(event),'actor_existed_at_event',table,rid)
            for field,target in refs[table].items():check(row[field] is None or row[field] in target,'foreign_key',table,rid)
            if schema:
                for column in schema[table]:
                    name=column['COLUMN_NAME']
                    if name not in row:continue
                    v=row[name]
                    if column['IS_NULLABLE']=='NO':check(v is not None,'not_null',table,rid)
                    length=column.get('CHARACTER_MAXIMUM_LENGTH')
                    if v is not None and length:check(len(str(v))<=length,'text_length',table,rid)
                    if v is not None and column['DATA_TYPE']=='decimal':
                        n=Decimal(str(v));scale=-n.as_tuple().exponent
                        check(scale<=column['NUMERIC_SCALE'] and len(n.as_tuple().digits)-scale<=column['NUMERIC_PRECISION']-column['NUMERIC_SCALE'],'decimal_precision',table,rid)
    if errors:raise SeedError('Lỗi cấu trúc/khóa: '+str(errors))

    ranges=defaultdict(list)
    for s in all_rows['clinic_slot']:
        for kind,field in [('room','room_id'),('doctor','doctor_id')]:ranges[(kind,s[field])].append(s)
    for group in ranges.values():
        group.sort(key=lambda s:(s['start_at'],s['end_at'],s['id']));previous=None
        for s in group:
            if previous and (s['id'] in new_ids['clinic_slot'] or previous['id'] in new_ids['clinic_slot']):
                check(dt(previous['end_at'])<=dt(s['start_at']),'slot_no_overlap','clinic_slot',s['id'])
            if previous is None or s['end_at']>previous['end_at']:previous=s
    for s in generated['clinic_slot']:
        d=profiles[s['doctor_id']];room=rooms[s['room_id']]
        check(d['specialty_id']==room['specialty_id'] and room['is_active'] and specs[room['specialty_id']]['is_active'] and role(s['doctor_id'],'DOCTOR'),'slot_assignment','clinic_slot',s['id'])
        check(dt(s['end_at'])>dt(s['start_at']) and 0<(dt(s['end_at'])-dt(s['start_at'])).total_seconds()<=240*60 and s['capacity']>0 and s['status'] in ('OPEN','CLOSED'),'slot_shape','clinic_slot',s['id'])
        check(d['practice_start_year'] is None or d['practice_start_year']<=day_of(s['start_at']).year,'doctor_practice_year','clinic_slot',s['id'])

    by_ap=defaultdict(list);by_slot=defaultdict(list);queues=set();queue_groups=defaultdict(list)
    for v in all_rows['medical_visit']:
        by_slot[v['slot_id']].append(v)
        if v['appointment_id']:by_ap[v['appointment_id']].append(v)
        key=(v['room_id'],v['queue_date'],v['queue_number'])
        check(key not in queues,'queue_unique','medical_visit',v['id']);queues.add(key)
        queue_groups[(v['room_id'],v['queue_date'])].append(v)
    for visits in queue_groups.values():
        if any(v['id'] in new_ids['medical_visit'] for v in visits):
            ordered=sorted(visits,key=lambda v:(v['arrived_at'],v['id']))
            nums=[v['queue_number'] for v in ordered]
            check(nums==sorted(nums),'queue_arrival_order','medical_visit',ordered[0]['id'])
    ap_keys=set();ap_by_slot=defaultdict(list)
    for a in all_rows['appointment']:
        key=(a['patient_id'],a['slot_id'])
        if a['id'] in new_ids['appointment']:check(key not in ap_keys,'appointment_patient_slot_unique','appointment',a['id'])
        ap_keys.add(key);ap_by_slot[a['slot_id']].append(a)
    for a in generated['appointment']:
        s=idx['clinic_slot'][a['slot_id']];p=patients[a['patient_id']];visits=by_ap[a['id']]
        check(p['user_id'] is not None and role(p['user_id'],'PATIENT') and profiles[s['doctor_id']]['is_public'],'online_identity','appointment',a['id'])
        check(dt(p['created_at'])<=dt(a['created_at']) and dt(accounts[p['user_id']]['created_at'])<=dt(a['created_at'])<dt(s['start_at']),'appointment_creation_order','appointment',a['id'])
        gap=(day_of(s['start_at'])-day_of(a['created_at'])).days
        check(0<=gap<=int(base['hospital_config'][0]['advance_booking_days']),'booking_window','appointment',a['id'])
        check(bool(a['reason']) and len(a['reason'])<=3000,'appointment_reason','appointment',a['id'])
        check((a['confirmed_by'] is None)==(a['confirmed_at'] is None),'confirmation_pair','appointment',a['id'])
        if a['confirmed_by']:check(role(a['confirmed_by'],'RECEPTIONIST') and dt(a['created_at'])<=dt(a['confirmed_at'])<=now,'confirmation_actor_time','appointment',a['id'])
        if a['status'] in ('COMPLETED','NOT_COMPLETED'):
            check(a['closed_at'] is not None and dt(a['created_at'])<=dt(a['closed_at'])<=now,'appointment_closed','appointment',a['id'])
        else:check(a['status'] in ('PENDING','CONFIRMED') and a['closed_at'] is None,'appointment_pending','appointment',a['id'])
        if a['status']=='COMPLETED':check(len(visits)==1 and visits[0]['status']=='COMPLETED','appointment_completion','appointment',a['id'])
        if a['status']=='NOT_COMPLETED':check(bool(a['non_completion_reason']) and all(v['status'] in ('NOT_COMPLETED','VOIDED') for v in visits),'appointment_non_completion','appointment',a['id'])
        check(len(visits)<=1,'one_visit_per_appointment','appointment',a['id'])
    for v in generated['medical_visit']:
        s=idx['clinic_slot'][v['slot_id']];p=patients[v['patient_id']]
        check(v['room_id']==s['room_id'] and str(day_of(v['arrived_at']))==v['queue_date']==str(day_of(s['start_at'])),'visit_slot_date_room','medical_visit',v['id'])
        check(date.fromisoformat(p['date_of_birth'])<=date.fromisoformat(v['queue_date']) and dt(p['created_at'])<=dt(v['arrived_at'])<=now,'visit_patient_time','medical_visit',v['id'])
        check(v['queue_number']>0 and role(v['created_by'],'RECEPTIONIST'),'reception_actor','medical_visit',v['id'])
        check(v['status'] in ('WAITING','IN_PROGRESS','COMPLETED','NOT_COMPLETED','VOIDED'),'visit_status','medical_visit',v['id'])
        if v['appointment_id']:
            a=idx['appointment'][v['appointment_id']]
            check(a['patient_id']==v['patient_id'] and a['slot_id']==v['slot_id'],'visit_booking_match','medical_visit',v['id'])
        if v['started_at']:check(dt(v['arrived_at'])<=dt(v['started_at'])<=now,'visit_started','medical_visit',v['id'])
        if v['status']=='COMPLETED':check(bool(v['diagnosis']) and v['started_at'] is not None and v['completed_at'] is not None and dt(v['started_at'])<=dt(v['completed_at'])<=now,'visit_completed','medical_visit',v['id'])
        else:check(v['completed_at'] is None,'visit_incomplete_timestamp','medical_visit',v['id'])
        if v['status'] in ('NOT_COMPLETED','VOIDED'):check(bool(v['outcome_reason']),'visit_outcome_reason','medical_visit',v['id'])
        if v['status']=='WAITING':check(v['started_at'] is None and v['diagnosis'] is None,'visit_waiting','medical_visit',v['id'])
        if v['follow_up_date']:check(v['follow_up_date']>=v['queue_date'],'follow_up_date','medical_visit',v['id'])
    for s in generated['clinic_slot']:
        visits=by_slot[s['id']];received={v['appointment_id'] for v in visits if v['status']!='VOIDED'}
        occupied=sum(v['status']!='VOIDED' for v in visits)+sum(a['status'] in ('PENDING','CONFIRMED') and a['id'] not in received for a in ap_by_slot[s['id']])
        check(occupied<=s['capacity'],'slot_capacity','clinic_slot',s['id'])

    rxitems=defaultdict(list);rx_med=set();stockitems=defaultdict(list);doc_by_rx=defaultdict(list)
    for pi in all_rows['prescription_item']:
        key=(pi['prescription_id'],pi['medicine_id'])
        check(key not in rx_med,'rx_medicine_unique','prescription_item',pi['id']);rx_med.add(key);rxitems[pi['prescription_id']].append(pi)
    for i in all_rows['stock_document_item']:stockitems[i['document_id']].append(i)
    for d in all_rows['stock_document']:
        if d['prescription_id']:doc_by_rx[d['prescription_id']].append(d)
    for rx in generated['prescription']:
        v=idx['medical_visit'][rx['visit_id']];s=idx['clinic_slot'][v['slot_id']]
        check(rx['doctor_id']==s['doctor_id'] and v['status'] in ('IN_PROGRESS','COMPLETED'),'rx_doctor_visit','prescription',rx['id'])
        check(1<=len(rxitems[rx['id']])<=100,'rx_line_count','prescription',rx['id'])
        if rx['status']=='ISSUED':check(rx['issued_at'] is not None and dt(v['started_at'])<=dt(rx['issued_at'])<=now,'rx_issued','prescription',rx['id'])
        else:
            check(rx['status'] in ('DRAFT','CANCELLED') and not doc_by_rx[rx['id']],'rx_non_issued_no_stock','prescription',rx['id'])
            if rx['status']=='CANCELLED':check(bool(rx['note']),'rx_cancel_reason','prescription',rx['id'])
        if rx['dispensing_checked_at']:check(rx['issued_at'] and dt(rx['issued_at'])<=dt(rx['dispensing_checked_at'])<=now,'rx_review_time','prescription',rx['id'])

    received=Counter();dispensed=Counter();returned=Counter();balances=defaultdict(Decimal)
    pritems=defaultdict(dict);prunique=set()
    for i in all_rows['purchase_request_item']:
        key=(i['request_id'],i['medicine_id'])
        check(key not in prunique,'request_medicine_unique','purchase_request_item',i['id']);prunique.add(key)
        pritems[i['request_id']][i['medicine_id']]=qty(i['quantity'])
    docs=sorted(generated['stock_document'],key=lambda d:(d['occurred_at'],d['id']));type_counts=Counter()
    for d in docs:
        did=d['id'];kind=d['type'];lines=stockitems[did];when=dt(d['occurred_at']);type_counts[kind]+=1
        check(kind in ('OPENING','RECEIPT','TRANSFER','DISPENSE','PATIENT_RETURN','SUPPLIER_RETURN','DISPOSAL','ADJUSTMENT'),'stock_type','stock_document',did)
        check(1<=len(lines)<=100 and when<=now,'stock_lines_time','stock_document',did)
        check(d['stock_location'] in ('MAIN','COUNTER') and d['stock_bucket'] in ('AVAILABLE','QUARANTINE'),'stock_position','stock_document',did)
        check((d['supplier_id'] is not None)==(kind in ('RECEIPT','SUPPLIER_RETURN')),'stock_supplier_shape','stock_document',did)
        check((d['prescription_id'] is not None)==(kind in ('DISPENSE','PATIENT_RETURN')),'stock_rx_shape','stock_document',did)
        check(d['purchase_request_id'] is None or kind=='RECEIPT','stock_request_shape','stock_document',did)
        if kind in ('PATIENT_RETURN','SUPPLIER_RETURN','DISPOSAL','ADJUSTMENT'):check(bool(d['note']),'stock_reason','stock_document',did)
        if kind=='TRANSFER':
            check(d['destination_location'] in ('MAIN','COUNTER') and d['destination_bucket'] in ('AVAILABLE','QUARANTINE') and (d['stock_location'],d['stock_bucket'])!=(d['destination_location'],d['destination_bucket']),'transfer_destination','stock_document',did)
            if d['stock_bucket']=='AVAILABLE' and d['destination_bucket']=='QUARANTINE':check(bool(d['note']),'quarantine_reason','stock_document',did)
            if d['stock_bucket']=='QUARANTINE' and d['destination_bucket']=='AVAILABLE':check(d['note'] and d['note'].startswith('Đã xác nhận xử lý cách ly: '),'release_confirmation','stock_document',did)
        else:check(d['destination_location'] is None and d['destination_bucket'] is None,'no_destination','stock_document',did)
        if d['status']=='POSTED':check(role(d['posted_by'],'PHARMACIST') and when<=dt(d['posted_at'])<=now,'stock_posted','stock_document',did)
        else:check(d['status'] in ('DRAFT','CANCELLED') and d['posted_at'] is None and d['posted_by'] is None,'stock_unposted','stock_document',did)
        duplicates=set();deltas=Counter()
        for i in lines:
            iid=i['id'];b=batches[i['batch_id']];mid=b['medicine_id'];q=qty(i['quantity']);key=(i['batch_id'],d['stock_location'],d['stock_bucket'])
            check(i['batch_id'] not in old_batches,'stock_batch_isolation','stock_document_item',iid)
            check(dt(b['created_at'])<=when,'batch_exists_before_movement','stock_document_item',iid)
            lk=(i['batch_id'],i['prescription_item_id'],i['source_item_id'])
            check(lk not in duplicates,'stock_line_unique','stock_document_item',iid);duplicates.add(lk)
            check(q>0 or kind=='ADJUSTMENT','stock_quantity','stock_document_item',iid)
            check(i['unit_cost'] is None or (kind=='RECEIPT' and qty(i['unit_cost'])>=0),'stock_cost','stock_document_item',iid)
            check((i['prescription_item_id'] is not None)==(kind in ('DISPENSE','PATIENT_RETURN')),'stock_line_rx_shape','stock_document_item',iid)
            check((i['source_item_id'] is not None)==(kind=='PATIENT_RETURN'),'stock_source_shape','stock_document_item',iid)
            if kind=='ADJUSTMENT':check(i['book_quantity'] is not None and i['counted_quantity'] is not None and q==qty(i['counted_quantity'])-qty(i['book_quantity']) and qty(i['counted_quantity'])>=0,'adjustment_equation','stock_document_item',iid)
            else:check(i['book_quantity'] is None and i['counted_quantity'] is None,'not_adjustment','stock_document_item',iid)
            if kind=='DISPENSE':
                pi=idx['prescription_item'][i['prescription_item_id']];rx=idx['prescription'][d['prescription_id']]
                check(d['stock_location']=='COUNTER' and d['stock_bucket']=='AVAILABLE' and rx['status']=='ISSUED' and pi['prescription_id']==rx['id'] and pi['medicine_id']==mid,'dispense_match','stock_document_item',iid)
                check(b['status']=='ACTIVE' and meds[mid]['is_active'] and b['expiry_date']>str(day_of(when)),'dispense_batch_eligible','stock_document_item',iid)
                check(when>=dt(rx['issued_at']),'dispense_after_issue','stock_document_item',iid)
            if kind=='PATIENT_RETURN':
                source=idx['stock_document_item'][i['source_item_id']];sd=idx['stock_document'][source['document_id']]
                check(sd['type']=='DISPENSE' and sd['status']=='POSTED' and sd['prescription_id']==d['prescription_id'] and source['batch_id']==i['batch_id'] and source['prescription_item_id']==i['prescription_item_id'] and when>=dt(sd['occurred_at']),'return_source_match','stock_document_item',iid)
                check(d['stock_location']=='COUNTER' and d['stock_bucket']=='QUARANTINE' and bool(i['note']) and any(i['note'].startswith('Tình trạng: '+v) for v in ('SEALED','OPENED','DAMAGED','UNKNOWN')),'return_quarantine_condition','stock_document_item',iid)
            if kind=='RECEIPT' and d['purchase_request_id']:
                req=idx['purchase_request'][d['purchase_request_id']]
                check(req['status']=='APPROVED' and req['supplier_id']==d['supplier_id'] and mid in pritems[req['id']],'receipt_approval_match','stock_document_item',iid)
                check(when>=dt(req['reviewed_at']) and (req['closed_at'] is None or when<=dt(req['closed_at'])),'receipt_request_time','stock_document_item',iid)
            if d['status']!='POSTED':continue
            if kind=='DISPENSE':dispensed[i['prescription_item_id']]+=q
            if kind=='PATIENT_RETURN':
                returned[i['source_item_id']]+=q
                check(returned[i['source_item_id']]<=qty(source['quantity']),'return_limit','stock_document_item',iid)
            if kind=='RECEIPT' and d['purchase_request_id']:
                received[(d['purchase_request_id'],mid)]+=q
                check(received[(d['purchase_request_id'],mid)]<=pritems[d['purchase_request_id']][mid],'receipt_approved_limit','stock_document_item',iid)
            if kind=='ADJUSTMENT':check(balances[key]==qty(i['book_quantity']),'adjustment_book_snapshot','stock_document_item',iid)
            if kind=='TRANSFER':deltas[key]-=q;deltas[(i['batch_id'],d['destination_location'],d['destination_bucket'])]+=q
            else:deltas[key]+=(-q if kind in ('DISPENSE','SUPPLIER_RETURN','DISPOSAL') else q)
        for key,delta in deltas.items():
            balances[key]+=delta
            check(balances[key]>=0,'ledger_non_negative_every_prefix','stock_document',did)
    for pi in generated['prescription_item']:
        rx=idx['prescription'][pi['prescription_id']];q=qty(pi['quantity']);used=dispensed[pi['id']];unfilled=qty(pi['unfilled_quantity'])
        check(q>0 and 0<=used<=q and 0<=unfilled<=q-used,'prescribed_dispensed_unfilled_limit','prescription_item',pi['id'])
        check(bool(pi['usage_instruction']) and len(pi['usage_instruction'])<=3000,'rx_instruction','prescription_item',pi['id'])
        if unfilled:
            check(rx['dispensing_checked_at'] is not None and pi['unfilled_reason'] in ('STOCKOUT','DECLINED','EXTERNAL','OTHER'),'unfilled_review_reason','prescription_item',pi['id'])
            if pi['unfilled_reason']=='OTHER':check(bool(pi['unfilled_note']),'unfilled_other_note','prescription_item',pi['id'])
        else:check(pi['unfilled_reason'] is None and pi['unfilled_note'] is None,'zero_unfilled_no_reason','prescription_item',pi['id'])
    draft_receipts={d['purchase_request_id'] for d in docs if d['status']=='DRAFT'}
    for req in generated['purchase_request']:
        rid=req['id']
        check(role(req['created_by'],'PHARMACIST') and 1<=len(pritems[rid])<=100,'request_creator_lines','purchase_request',rid)
        check(all(q>0 for q in pritems[rid].values()),'request_positive_quantities','purchase_request',rid)
        if req['status'] in ('APPROVED','REJECTED'):check(role(req['reviewed_by'],'ADMIN') and dt(req['created_at'])<=dt(req['reviewed_at'])<=now,'request_review','purchase_request',rid)
        else:check(req['status'] in ('DRAFT','PENDING','CANCELLED') and req['reviewed_at'] is None and req['reviewed_by'] is None,'request_unreviewed','purchase_request',rid)
        if req['status'] in ('PENDING','APPROVED','REJECTED'):check(req['supplier_id'] is not None and bool(req['note']),'request_submission','purchase_request',rid)
        if req['status']=='REJECTED':check(bool(req['review_note']),'request_rejection_reason','purchase_request',rid)
        if req['ordered_at']:check(req['status']=='APPROVED' and dt(req['reviewed_at'])<=dt(req['ordered_at'])<=now and req['expected_delivery_date']>=str(day_of(req['ordered_at'])),'request_order','purchase_request',rid)
        if req['closed_at']:
            incomplete=any(received[(rid,mid)]<q for mid,q in pritems[rid].items())
            check(req['status']=='APPROVED' and dt(req['closed_at'])<=now and (not incomplete or bool(req['close_note'])),'request_closed','purchase_request',rid)
            check(rid not in draft_receipts,'closed_no_draft_receipt','purchase_request',rid)
    if errors:raise SeedError('Kiểm tra nghiệp vụ thất bại: '+str(errors))
    return dict(passed=True,checks=dict(checks),check_evaluations=sum(checks.values()),rows={t:len(generated[t]) for t in TARGET},
        stock_types=dict(type_counts),final_positions=[dict(batch_id=k[0],location=k[1],bucket=k[2],quantity=str(q)) for k,q in sorted(balances.items()) if q],
        full_history_annual_cycles=False)
