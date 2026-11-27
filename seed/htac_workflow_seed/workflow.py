"""Chronological outpatient/pharmacy simulation. This module never writes a DB."""
from collections import Counter, defaultdict, deque
from datetime import date, timedelta
from decimal import Decimal
import math
import random

from common import (TARGET,COLUMNS,CODE,PREFIX,SeedError,canonical,digest,as_dt,
                    local,day_of,days,age_on,audit,money_units,indexed)


class Workflow:
    def __init__(self,snapshot,config,scenarios,asof):
        self.base,self.old=snapshot['base'],snapshot['operational']
        self.cfg,self.scenarios,self.now=config,scenarios,as_dt(asof)
        self.today=day_of(self.now)
        self.start=self.today-timedelta(days=int(config['history_days']))
        advance=int(self.base['hospital_config'][0]['advance_booking_days'])
        self.end=self.today+timedelta(days=min(int(config['future_days']),advance)+1)
        self.r=random.Random(int(config['random_seed']))
        self.run_key=digest(dict(seed=config['random_seed'],start=str(self.start),
                                 today=str(self.today),future=str(self.end)))[:8]
        self.rows={t:[] for t in TARGET}
        self.next_id={t:max((r['id'] for r in self.old[t]),default=0)+1 for t in TARGET}
        self.serial=Counter()
        self.accounts=indexed(self.base['user_account'])
        self.specs=indexed(self.base['specialty'])
        self.patients=indexed(self.base['patient'])
        self.meds=indexed(self.base['medicine'])
        self.medcode={m['code']:m for m in self.meds.values() if m['is_active']}
        self.batches=indexed(self.base['medicine_batch'])
        self.profiles=indexed(self.base['doctor_profile'],'user_id')
        self.suppliers=[s for s in self.base['supplier'] if s['is_active']]
        cutoff=local(self.start-timedelta(days=max(21,max((int(m['lead_time_days'])+2
                        for m in self.meds.values()),default=2))))
        self.roles={role:[a['id'] for a in self.accounts.values() if a['role']==role
                        and a['is_active'] and as_dt(a['created_at'])<=cutoff]
                    for role in ('ADMIN','RECEPTIONIST','PHARMACIST')}
        for role,actors in self.roles.items():
            if not actors:raise SeedError(f'Thiếu {role} hoạt động đã tồn tại trước {day_of(cutoff)}; giảm history_days hoặc đối chiếu dữ liệu nền.')
        required={code for cases in scenarios.values() for case in cases
                  for group in case.get('medicines',[]) for code in group['codes']}
        missing=sorted(required-set(self.medcode))
        if missing:raise SeedError('Thiếu/khóa mã thuốc trong scenarios.json: '+', '.join(missing))
        self.doctors=defaultdict(list)
        for d in self.profiles.values():
            a=self.accounts.get(d['user_id'])
            if a and a['role']=='DOCTOR' and a['is_active'] and self.specs[d['specialty_id']]['is_active']:
                self.doctors[d['specialty_id']].append(d)
        self.rooms=[r for r in self.base['clinic_room'] if r['is_active'] and self.specs[r['specialty_id']]['is_active']]
        if not self.rooms or not self.suppliers:raise SeedError('Thiếu phòng khám/nhà cung cấp hoạt động.')
        for room in self.rooms:
            code=self.specs[room['specialty_id']]['code']
            if code not in scenarios or not self.doctors[room['specialty_id']]:raise SeedError(f'Chuyên khoa {code} thiếu kịch bản hoặc bác sĩ.')
        self.admin=self.roles['ADMIN'][0]
        self.pharmacist=self.roles['PHARMACIST'][0]
        self.busy=defaultdict(list)
        self.existing_queue_days=set()
        self.seen=defaultdict(set)
        old_slots=indexed(self.old['clinic_slot'])
        for s in old_slots.values():
            for key in [('room',s['room_id']),('doctor',s['doctor_id'])]:
                self.busy[key].append((as_dt(s['start_at']),as_dt(s['end_at'])))
        for v in self.old['medical_visit']:
            self.existing_queue_days.add((v['room_id'],v['queue_date']))
            if v['status']!='VOIDED':self.seen[v['queue_date']].add(v['patient_id'])
        for a in self.old['appointment']:
            if a['slot_id'] in old_slots and a['status'] in ('PENDING','CONFIRMED'):
                self.seen[str(day_of(old_slots[a['slot_id']]['start_at']))].add(a['patient_id'])
        used={i['batch_id'] for i in self.old['stock_document_item']}
        self.available_batches=[b for b in self.batches.values() if b['id'] not in used and self.meds[b['medicine_id']]['is_active']]
        self.by_med=defaultdict(list)
        for b in self.available_batches:self.by_med[b['medicine_id']].append(b)
        for arr in self.by_med.values():arr.sort(key=lambda b:(b['expiry_date'],b['id']))
        if not any(self.valid_batch(b,self.now) for b in self.available_batches):
            raise SeedError('Không còn lô chưa dùng đủ điều kiện cấp thuốc; đối chiếu database demo/lô nền trước khi sinh lịch sử kho.')
        self.stock=defaultdict(int)
        self.pending_orders=[]
        self.open_order_meds=set()
        self.pending_returns=[]
        self.return_sources=set()
        self.demand=defaultdict(lambda:deque(maxlen=28))
        self.day_demand=Counter()
        self.first_eligible={}
        self.activated=set()
        self.quarantine_activated=set()
        self.rx_lines=defaultdict(list)
        self.case_cache={}
        self.cohorts=defaultdict(list)
        self.followups=defaultdict(deque)
        self.last_visit={}
        for p in self.patients.values():
            for code,cases in scenarios.items():
                if any(self.case_eligible(c,p,self.today) for c in cases):self.cohorts[code].append(p)
        for room in self.rooms:
            code=self.specs[room['specialty_id']]['code']
            if not self.cohorts[code]:raise SeedError(f'Không có bệnh nhân phù hợp chuyên khoa {code}.')

    def add(self,table,**fields):
        row={c:None for c in COLUMNS[table]}
        row['id']=self.next_id[table]
        self.next_id[table]+=1
        row.update(canonical(fields))
        if table in CODE:
            self.serial[table]+=1
            row[CODE[table]]=PREFIX[table]+self.run_key+f'{self.serial[table]:016x}'
        self.rows[table].append(row)
        return row

    def actor(self,role,n=0):return self.roles[role][n%len(self.roles[role])]

    def touch(self,row,when,actor):row.update(updated_at=canonical(when),updated_by=actor)

    def valid_batch(self,b,when):
        return b['status']=='ACTIVE' and self.meds[b['medicine_id']]['is_active'] and b['expiry_date']>str(day_of(when)) and as_dt(b['created_at'])<=when

    def eligible_lots(self,mid,when):return [b for b in self.by_med.get(mid,()) if self.valid_batch(b,when)]

    def balance(self,mid,when,where=('MAIN','COUNTER')):
        return sum(self.stock[(b['id'],loc,'AVAILABLE')] for b in self.eligible_lots(mid,when) for loc in where)

    def supplier(self,mid):return self.suppliers[mid%len(self.suppliers)]['id']

    def stock_doc(self,kind,when,lines,location='MAIN',bucket='AVAILABLE',destination=None,
                  supplier=None,prescription=None,request=None,note=None,status='POSTED'):
        if not lines or len(lines)>100 or when>self.now:raise SeedError('Phiếu kho sai số dòng/thời điểm.')
        changes=Counter()
        for line in lines:
            q=int(line['quantity']);key=(line['batch_id'],location,bucket)
            if kind=='TRANSFER':
                changes[key]-=q;changes[(line['batch_id'],*destination)]+=q
            else:changes[key]+=(-q if kind in ('DISPENSE','SUPPLIER_RETURN','DISPOSAL') else q)
        if status=='POSTED':
            if any(self.stock[k]+v<0 for k,v in changes.items()):raise SeedError('Mô phỏng sinh tồn kho âm.')
            for k,v in changes.items():self.stock[k]+=v
        doc=self.add('stock_document',type=kind,occurred_at=when,status=status,stock_location=location,
            stock_bucket=bucket,destination_location=destination[0] if destination else None,
            destination_bucket=destination[1] if destination else None,supplier_id=supplier,
            prescription_id=prescription,purchase_request_id=request,posted_at=when if status=='POSTED' else None,
            posted_by=self.pharmacist if status=='POSTED' else None,note=note,**audit(when,self.pharmacist))
        result=[]
        for line in lines:
            data=dict(line)
            for field in ('quantity','book_quantity','counted_quantity'):
                if data.get(field) is not None:data[field]=money_units(data[field])
            result.append(self.add('stock_document_item',document_id=doc['id'],**data,**audit(when,self.pharmacist)))
        return doc,result

    def split_docs(self,kind,when,lines,**kwargs):
        for offset in range(0,len(lines),100):self.stock_doc(kind,when,lines[offset:offset+100],**kwargs)

    def request(self,day,mid,quantity,status='APPROVED',due=None,created=None):
        at=created or local(day,6,5)
        reviewed=at+timedelta(minutes=20);ordered=reviewed+timedelta(minutes=10)
        if ordered>self.now:
            at=self.now-timedelta(minutes=40);reviewed=at+timedelta(minutes=20);ordered=reviewed+timedelta(minutes=10)
        who=self.pharmacist
        row=self.add('purchase_request',supplier_id=self.supplier(mid),status=status,
            reviewed_by=self.admin if status in ('APPROVED','REJECTED') else None,
            reviewed_at=reviewed if status in ('APPROVED','REJECTED') else None,
            ordered_at=ordered if status=='APPROVED' else None,
            expected_delivery_date=str(due) if status=='APPROVED' else None,
            note=f'Bổ sung {self.meds[mid]["name"]} theo nhu cầu ngoại trú và mức tồn khả dụng.',
            review_note='Đã đối chiếu nhu cầu và kế hoạch cấp thuốc.' if status=='APPROVED' else
                        'Rà soát lại lượng tồn trước khi đặt hàng.' if status=='REJECTED' else None,
            **audit(at,who,updated=ordered if status=='APPROVED' else reviewed if status=='REJECTED' else at,
                    updater=self.admin if status=='REJECTED' else who))
        self.add('purchase_request_item',request_id=row['id'],medicine_id=mid,quantity=money_units(quantity),note=None,**audit(at,who))
        return row

    def receive(self,request,mid,quantity,batch,when,close=True):
        self.stock_doc('RECEIPT',when,[dict(batch_id=batch['id'],quantity=quantity)],supplier=request['supplier_id'],
            request=request['id'],note='Nhận thuốc theo đề nghị mua đã được phê duyệt.')
        if close:
            closed=min(when+timedelta(seconds=1),self.now)
            request.update(closed_at=canonical(closed),close_note=None)
            self.touch(request,closed,self.pharmacist)

    def activate(self,day):
        when=local(day,7)
        if when>self.now:return
        for mid,arr in self.by_med.items():
            eligible=[b for b in arr if self.valid_batch(b,when)]
            if eligible and mid not in self.activated:
                self.activated.add(mid);self.first_eligible[mid]=str(day)
                med=self.meds[mid]
                qty=max(int(Decimal(med['minimum_stock']))*3,300 if med['base_unit']=='Viên' else 25)
                batch=eligible[0]
                if day==self.start and as_dt(batch['created_at'])<=local(day):
                    self.stock_doc('OPENING',local(day),[dict(batch_id=batch['id'],quantity=qty)],note='Số dư đầu kỳ theo lô tại kho chính.')
                else:
                    req=self.request(day-timedelta(days=max(1,int(med['lead_time_days']))),mid,qty,due=day)
                    self.receive(req,mid,qty,batch,when)
        for b in self.available_batches:
            if b['status']=='BLOCKED' and b['id'] not in self.quarantine_activated and as_dt(b['created_at'])<=when:
                self.quarantine_activated.add(b['id'])
                if day==self.start and as_dt(b['created_at'])<=local(day):continue
                req=self.request(day-timedelta(days=1),b['medicine_id'],3,due=day)
                self.stock_doc('RECEIPT',when,[dict(batch_id=b['id'],quantity=3)],bucket='QUARANTINE',
                    supplier=req['supplier_id'],request=req['id'],note='Tiếp nhận vào cách ly chờ đối chiếu hồ sơ chất lượng.')
                closed=min(when+timedelta(seconds=1),self.now)
                req['closed_at']=canonical(closed);self.touch(req,closed,self.pharmacist)
        if day==self.start:
            lines=[dict(batch_id=b['id'],quantity=3) for b in self.available_batches
                   if as_dt(b['created_at'])<=local(day) and (b['status']=='BLOCKED' or b['expiry_date']<=str(day))]
            if lines:self.split_docs('OPENING',local(day),lines,bucket='QUARANTINE',note='Số dư đầu kỳ theo dõi cách ly.')

    def process_orders(self,day):
        when=local(day,7,10)
        if when>self.now:return
        keep=[]
        for due,req,mid,qty,partial in self.pending_orders:
            lots=self.eligible_lots(mid,when)
            if due<=day and lots:
                incoming=lots[-1]  # Later-expiry incoming lots; dispensing remains FEFO.
                if partial and qty>=10 and self.r.random()<.12:
                    first=max(1,qty*4//5)
                    self.receive(req,mid,first,incoming,when,close=False)
                    keep.append((day+timedelta(days=2),req,mid,qty-first,False))
                else:
                    self.receive(req,mid,qty,incoming,when);self.open_order_meds.discard(mid)
            else:keep.append((due,req,mid,qty,partial))
        self.pending_orders=keep

    def transfer_to_counter(self,mid,need,when):
        lines=[]
        for b in self.eligible_lots(mid,when):
            q=min(need,self.stock[(b['id'],'MAIN','AVAILABLE')])
            if q>0:lines.append(dict(batch_id=b['id'],quantity=q));need-=q
            if need<=0:break
        if lines:self.split_docs('TRANSFER',when,lines,destination=('COUNTER','AVAILABLE'),note='Bổ sung thuốc từ kho chính cho quầy cấp phát.')

    def replenish_counters(self,day):
        when=local(day,7,25)
        if when>self.now:return
        for mid in sorted(self.activated):
            med=self.meds[mid];mean=sum(self.demand[mid])/max(1,len(self.demand[mid]))
            goal=max(int(Decimal(med['minimum_stock'])),math.ceil(mean*3),50 if med['base_unit']=='Viên' else 5)
            need=goal-self.balance(mid,when,('COUNTER',))
            if need>0:self.transfer_to_counter(mid,need,when)

    def expire_positions(self,day):
        when=local(day,6,40)
        if when>self.now:return
        for loc in ('MAIN','COUNTER'):
            lines=[dict(batch_id=b['id'],quantity=self.stock[(b['id'],loc,'AVAILABLE')])
                   for b in self.available_batches if b['expiry_date']<=str(day) and self.stock[(b['id'],loc,'AVAILABLE')]>0]
            if lines:self.split_docs('TRANSFER',when,lines,location=loc,destination=(loc,'QUARANTINE'),note='Chuyển cách ly lô đến hạn dùng để xử lý.')

    def process_returns(self,day):
        when=local(day,9)
        if when>self.now:return
        keep=[]
        for due,rxid,line in self.pending_returns:
            if due<=day:
                self.stock_doc('PATIENT_RETURN',when,[dict(batch_id=line['batch_id'],quantity=1,
                    prescription_item_id=line['prescription_item_id'],source_item_id=line['id'],
                    note='Tình trạng: SEALED; Bao bì còn nguyên khi tiếp nhận.')],location='COUNTER',bucket='QUARANTINE',
                    prescription=rxid,note='Người bệnh mang trả phần thuốc chưa sử dụng.')
            else:keep.append((due,rxid,line))
        self.pending_returns=keep

    def routine_orders(self,day):
        when=local(day,18,15)
        if when+timedelta(hours=1)>self.now:return
        for mid in sorted(self.activated):
            self.demand[mid].append(self.day_demand[mid])
            if mid in self.open_order_meds:continue
            med=self.meds[mid];mean=sum(self.demand[mid])/len(self.demand[mid]);lead=max(1,int(med['lead_time_days']))
            minimum=int(Decimal(med['minimum_stock']))
            if self.balance(mid,when)<max(minimum,math.ceil(mean*(lead+2))) and self.eligible_lots(mid,when):
                pack=100 if med['base_unit']=='Viên' else 10
                qty=math.ceil(max(minimum*3,math.ceil(mean*(lead+12)),pack)/pack)*pack
                due=day+timedelta(days=lead)
                req=self.request(day,mid,qty,due=due,created=when)
                self.pending_orders.append((due,req,mid,qty,True));self.open_order_meds.add(mid)
        self.day_demand.clear()

    def monthly_corrections(self,day):
        when=local(day,18)
        if when>self.now or day.day!=min(25,self.today.day) or day==self.start:return
        keys=[k for k,q in self.stock.items() if q>=3 and k[1:]==('MAIN','AVAILABLE')]
        self.r.shuffle(keys)
        for k in keys[:2]:
            book=self.stock[k];delta=self.r.choice([-1,0,1])
            self.stock_doc('ADJUSTMENT',when,[dict(batch_id=k[0],quantity=delta,book_quantity=book,counted_quantity=book+delta)],note='Đối chiếu số dư sổ với kết quả kiểm đếm định kỳ.')
        qkeys=[k for k,q in self.stock.items() if q>1 and k[2]=='QUARANTINE']
        for blocked in (True,False):
            choices=[k for k in qkeys if (self.batches[k[0]]['status']=='BLOCKED')==blocked]
            if not choices:continue
            k=choices[0];kind='SUPPLIER_RETURN' if blocked else 'DISPOSAL'
            self.stock_doc(kind,when+timedelta(minutes=5),[dict(batch_id=k[0],quantity=self.stock[k]-1)],
                location=k[1],bucket='QUARANTINE',supplier=self.supplier(self.batches[k[0]]['medicine_id']) if blocked else None,
                note='Xử lý thuốc cách ly theo hồ sơ lô và biên bản kiểm tra.')

    def case_eligible(self,case,p,day):
        return case.get('min_age',0)<=age_on(p['date_of_birth'],day)<=case.get('max_age',120) and (not case.get('sex') or p['gender']==case['sex'])

    def choose_case(self,code,p,day):
        cases=[c for c in self.scenarios[code] if self.case_eligible(c,p,day)]
        if not cases:return None
        key=(code,p['id'])
        if key not in self.case_cache or not self.case_cache[key].get('chronic'):self.case_cache[key]=self.r.choice(cases)
        return self.case_cache[key]

    def choose_patient(self,code,day):
        follow=self.followups[code];candidate=None
        if follow and follow[0][0]<=day and self.r.random()<.60:
            _,pid=follow.popleft();candidate=self.patients[pid]
        for _ in range(300):
            p=candidate or self.r.choice(self.cohorts[code]);candidate=None
            if p['id'] in self.seen[str(day)] or day_of(p['created_at'])>=day or date.fromisoformat(p['date_of_birth'])>day:continue
            if self.last_visit.get(p['id'],self.start-timedelta(days=300))>day-timedelta(days=3):continue
            case=self.choose_case(code,p,day)
            if case:
                self.seen[str(day)].add(p['id']);self.last_visit[p['id']]=day
                return p,case
        return None,None

    def overlaps(self,kind,id,start,end):return any(a<end and b>start for a,b in self.busy[(kind,id)])

    def make_slots(self,day):
        if day.weekday() not in self.cfg['working_weekdays'] or self.cfg.get('day_multipliers',{}).get(str(day),1)<=0:return []
        result=[]
        for h,m,endh,endm in [(8,0,11,30),(13,30,17,0)]:
            used=set()
            for room in self.rooms:
                if (room['id'],str(day)) in self.existing_queue_days:continue
                start,end=local(day,h,m),local(day,endh,endm)
                if self.overlaps('room',room['id'],start,end):continue
                doctors=[d for d in self.doctors[room['specialty_id']] if d['user_id'] not in used
                    and (d['practice_start_year'] is None or d['practice_start_year']<=day.year)
                    and not self.overlaps('doctor',d['user_id'],start,end)]
                if not doctors:continue
                doctor=self.r.choice(doctors);used.add(doctor['user_id'])
                made=min(local(day-timedelta(days=21),12),self.now-timedelta(minutes=1))
                slot=self.add('clinic_slot',room_id=room['id'],doctor_id=doctor['user_id'],start_at=start,end_at=end,
                    capacity=self.r.randint(14,18),status='CLOSED' if day<self.today else 'OPEN',
                    **audit(made,self.admin,updated=end if day<self.today else made))
                for key in [('room',room['id']),('doctor',doctor['user_id'])]:self.busy[key].append((start,end))
                result.append(slot)
        return result

    def appointment(self,p,slot,case,arrival=None,force=False):
        if not self.profiles[slot['doctor_id']]['is_public']:return None
        account=self.accounts.get(p['user_id'])
        if not account or account['role']!='PATIENT' or not account['is_active']:return None
        if not force and self.r.random()>.70:return None
        advance=int(self.base['hospital_config'][0]['advance_booking_days']);start=as_dt(slot['start_at'])
        when=start-timedelta(days=self.r.randint(1,min(7,advance)),hours=self.r.randint(0,2))
        if when>self.now:when=self.now-timedelta(minutes=self.r.randint(1,180))
        when=max(when,local(day_of(start)-timedelta(days=advance)),as_dt(slot['created_at']),
                 as_dt(account['created_at'])+timedelta(minutes=2),as_dt(p['created_at'])+timedelta(minutes=2))
        if when>=start or when>self.now:return None
        confirmed=min(when+timedelta(hours=self.r.randint(1,12)),start-timedelta(minutes=30),self.now,
                      arrival-timedelta(seconds=1) if arrival else self.now)
        yes=self.r.random()<.82 and confirmed>=when
        actor=self.actor('RECEPTIONIST',slot['room_id'])
        return self.add('appointment',patient_id=p['id'],slot_id=slot['id'],reason=self.r.choice(case['reasons']),
            status='CONFIRMED' if yes else 'PENDING',confirmed_at=confirmed if yes else None,confirmed_by=actor if yes else None,
            **audit(when,p['user_id'],updated=confirmed if yes else when,updater=actor if yes else p['user_id']))

    def instruction(self,med):
        if med['base_unit']=='Tuýp':return 'Dùng ngoài da theo hướng dẫn; tránh để thuốc tiếp xúc mắt.'
        if med['base_unit']=='Lọ':return 'Sử dụng đúng đường dùng trên nhãn và hướng dẫn đã được bác sĩ giải thích.'
        if med['base_unit']=='Gói':return 'Sử dụng theo hướng dẫn đã được bác sĩ giải thích; pha đúng hướng dẫn trên bao bì nếu cần.'
        return 'Dùng thuốc theo lịch đã được bác sĩ hướng dẫn; tái khám để đánh giá đáp ứng điều trị.'

    def prescribe(self,visit,slot,case,issued,status='ISSUED'):
        if not case.get('medicines') or self.r.random()>case.get('rx_probability',.9):return None
        chosen=[]
        for group in case['medicines']:
            options=[self.medcode[c] for c in group['codes'] if c in self.medcode]
            if options and self.r.random()<=group.get('probability',1):
                med=self.r.choice(options)
                if not any(m['id']==med['id'] for m,q in chosen):chosen.append((med,self.r.choice(group['quantities'])))
        if not chosen:return None
        made=issued-timedelta(minutes=1);doctor=slot['doctor_id']
        rx=self.add('prescription',visit_id=visit['id'],doctor_id=doctor,status=status,
            issued_at=issued if status=='ISSUED' else None,
            note='Lý do hủy: Điều chỉnh phương án kê đơn sau khi đối chiếu.' if status=='CANCELLED' else None,
            **audit(made,doctor,updated=issued))
        for med,qty in chosen:
            line=self.add('prescription_item',prescription_id=rx['id'],medicine_id=med['id'],quantity=money_units(qty),
                usage_instruction=self.instruction(med),unfilled_quantity='0.000',**audit(made,doctor))
            self.rx_lines[rx['id']].append(line)
        return rx

    def dispense(self,rx,when):
        if not rx or rx['status']!='ISSUED' or when>self.now:return
        lines=[];review=self.r.random()<.93
        for pi in self.rx_lines[rx['id']]:
            mid=pi['medicine_id'];requested=int(Decimal(pi['quantity']));original=requested
            self.day_demand[mid]+=requested;reason=None
            if self.r.random()<.025:reason=self.r.choice(['DECLINED','EXTERNAL']);requested=0
            elif self.r.random()<.025:requested=max(1,requested//2)
            counter=self.balance(mid,when,('COUNTER',))
            if requested>counter:self.transfer_to_counter(mid,requested-counter,when-timedelta(seconds=1))
            remaining=requested
            for b in self.eligible_lots(mid,when):
                q=min(remaining,self.stock[(b['id'],'COUNTER','AVAILABLE')])
                if q>0:lines.append(dict(batch_id=b['id'],quantity=q,prescription_item_id=pi['id']));remaining-=q
                if remaining<=0:break
            unfilled=original-(requested-remaining)
            if unfilled and reason is None:reason='STOCKOUT' if remaining else 'DECLINED'
            if review:
                pi.update(unfilled_quantity=money_units(unfilled),unfilled_reason=reason if unfilled else None,unfilled_note=None)
                self.touch(pi,when,self.pharmacist)
        if lines:
            _,items=self.stock_doc('DISPENSE',when,lines,location='COUNTER',prescription=rx['id'])
            if self.r.random()<.012:
                source=self.r.choice(items)
                if source['id'] not in self.return_sources:
                    self.pending_returns.append((day_of(when)+timedelta(days=self.r.randint(1,5)),rx['id'],source))
                    self.return_sources.add(source['id'])
        if review:rx['dispensing_checked_at']=canonical(when);self.touch(rx,when,self.pharmacist)

    def daily_clinic(self,day,slots):
        events=[];weekday_factors=[1.23,1.08,1.02,1,.95,.73,.65]
        roommap=indexed(self.rooms)
        for slot in slots:
            start,end=as_dt(slot['start_at']),as_dt(slot['end_at'])
            code=self.specs[roommap[slot['room_id']]['specialty_id']]['code']
            base=self.cfg['average_daily_visits']/(len(self.rooms)*2)
            amplitude=.24 if code in ('NHI','TAI_MUI_HONG') else .12
            season=1+amplitude*math.cos(2*math.pi*(day.timetuple().tm_yday-15)/365.25)
            growth=1+.08*((day-self.start).days/max(1,self.cfg['history_days']))
            holiday=self.cfg.get('day_multipliers',{}).get(str(day),1)
            count=max(0,round(self.r.gauss(base*weekday_factors[day.weekday()]*season*growth*holiday,1.5)))
            count=min(count,slot['capacity']-1,14)
            if day>self.today:
                for _ in range(max(0,round(count*.5))):
                    p,case=self.choose_patient(code,day)
                    if p:self.appointment(p,slot,case,force=True)
                continue
            active=start<=self.now<end;before=start>self.now
            if day==self.today:
                if before:
                    if start-self.now<timedelta(hours=1):count=2
                    else:continue
                else:
                    fraction=min(1,max(0,(self.now-start).total_seconds()/(end-start).total_seconds()))
                    count=max(2 if active else 0,round(count*fraction))
            segment=(end-start).total_seconds()/max(count+1,1)
            for j in range(count):
                p,case=self.choose_patient(code,day)
                if not p:continue
                service=start+timedelta(seconds=int((j+.25)*segment))
                arrival=max(local(day,7,15),service-timedelta(minutes=self.r.randint(10,35)))
                outcome='COMPLETED'
                if day==self.today and (active or before) and j>=count-2:
                    outcome='IN_PROGRESS' if active and j==count-2 else 'WAITING'
                    arrival=self.now-timedelta(minutes=8 if outcome=='IN_PROGRESS' else 3)
                    service=self.now-timedelta(minutes=4) if outcome=='IN_PROGRESS' else None
                elif day==self.today:
                    if service>self.now-timedelta(minutes=15):continue
                elif self.r.random()<.013:outcome='NOT_COMPLETED'
                elif self.r.random()<.002:outcome='VOIDED'
                ap=self.appointment(p,slot,case,arrival=arrival)
                if ap and self.r.random()<.055 and day<self.today:
                    closed=end+timedelta(minutes=10)
                    ap.update(status='NOT_COMPLETED',closed_at=canonical(closed),non_completion_reason='Người bệnh không đến theo lịch đã đặt.')
                    self.touch(ap,closed,self.actor('RECEPTIONIST',slot['room_id']));continue
                finish=service+timedelta(minutes=self.r.randint(7,13)) if service else None
                if outcome=='COMPLETED' and (finish>end or finish>self.now):continue
                actor=self.actor('RECEPTIONIST',slot['room_id']);clinical=outcome in ('IN_PROGRESS','COMPLETED')
                visit=self.add('medical_visit',patient_id=p['id'],appointment_id=ap['id'] if ap else None,
                    slot_id=slot['id'],room_id=slot['room_id'],queue_date=str(day),queue_number=1,arrived_at=arrival,
                    started_at=service if clinical else None,completed_at=finish if outcome=='COMPLETED' else None,
                    status=outcome,reason=self.r.choice(case['reasons']),
                    clinical_notes='Đã khai thác diễn tiến triệu chứng, tiền sử và thuốc đang sử dụng.' if clinical else None,
                    diagnosis_code=case.get('code') if clinical else None,diagnosis=case['diagnosis'] if clinical else None,
                    treatment_plan='Theo dõi đáp ứng điều trị, hướng dẫn chăm sóc và tái khám khi có thay đổi triệu chứng.' if clinical else None,
                    follow_up_date=str(day+timedelta(days=case.get('followup_days',14))) if outcome=='COMPLETED' else None,
                    outcome_reason='Người bệnh xin dừng chờ và hẹn lại ngày khám.' if outcome=='NOT_COMPLETED' else
                                   'Hủy tiếp nhận do chọn nhầm hồ sơ khi đối chiếu.' if outcome=='VOIDED' else None,
                    **audit(arrival,actor,updated=finish if outcome=='COMPLETED' else self.now if day==self.today else arrival+timedelta(minutes=20),
                            updater=slot['doctor_id'] if clinical else actor))
                if ap and outcome in ('COMPLETED','NOT_COMPLETED','VOIDED'):
                    closed=finish if outcome=='COMPLETED' else arrival+timedelta(minutes=20)
                    ap.update(status='COMPLETED' if outcome=='COMPLETED' else 'NOT_COMPLETED',closed_at=canonical(closed),non_completion_reason=visit['outcome_reason'])
                    self.touch(ap,closed,slot['doctor_id'] if clinical else actor)
                if outcome=='COMPLETED':
                    status='CANCELLED' if self.r.random()<.008 else 'ISSUED'
                    rx=self.prescribe(visit,slot,case,finish-timedelta(minutes=1),status)
                    if rx and status=='ISSUED':events.append((finish+timedelta(minutes=self.r.randint(4,15)),rx))
                    if case.get('chronic'):self.followups[code].append((day+timedelta(days=case.get('followup_days',28)),p['id']))
                elif outcome=='IN_PROGRESS':self.prescribe(visit,slot,case,self.now-timedelta(seconds=30),'DRAFT')
        for when,rx in sorted(events,key=lambda x:(x[0],x[1]['id'])):
            if when<=self.now:self.dispense(rx,when)

    def demo_procurement(self):
        mids=sorted(self.activated)
        if not mids:return
        for n,status in enumerate(('DRAFT','PENDING','REJECTED','CANCELLED')):
            mid=mids[n%len(mids)]
            self.request(self.today,mid,50 if self.meds[mid]['base_unit']=='Viên' else 5,status=status,
                         created=self.now-timedelta(hours=2,minutes=n*10))
        mid=mids[0];lots=self.eligible_lots(mid,self.now)
        if lots:
            req=self.request(self.today,mid,50,due=self.today,created=self.now-timedelta(hours=1))
            self.stock_doc('RECEIPT',self.now-timedelta(minutes=5),[dict(batch_id=lots[0]['id'],quantity=50)],
                supplier=req['supplier_id'],request=req['id'],status='DRAFT',note='Chờ đối chiếu chứng từ giao nhận trước khi ghi sổ.')
            self.stock_doc('TRANSFER',self.now-timedelta(minutes=3),[dict(batch_id=lots[0]['id'],quantity=1)],
                destination=('COUNTER','AVAILABLE'),status='CANCELLED',note='Hủy phiếu nháp điều chuyển sau khi đối chiếu nhu cầu tại quầy.')

    def generate(self):
        for day in days(self.start,self.end):
            self.pharmacist=self.actor('PHARMACIST',day.toordinal())
            if day<=self.today:
                self.activate(day);self.expire_positions(day);self.process_orders(day)
                self.replenish_counters(day);self.process_returns(day)
            self.daily_clinic(day,self.make_slots(day))
            if day<=self.today:self.monthly_corrections(day);self.routine_orders(day)
            if (day-self.start).days%30==0:print(f'  {day}: {len(self.rows["medical_visit"]):,} lượt khám',flush=True)
        self.demo_procurement()
        groups=defaultdict(list)
        for v in self.rows['medical_visit']:groups[(v['room_id'],v['queue_date'])].append(v)
        for visits in groups.values():
            for n,v in enumerate(sorted(visits,key=lambda v:(v['arrived_at'],v['id'])),1):v['queue_number']=n
        return self.rows,dict(run_key=self.run_key,history_start=str(self.start),history_end=str(self.today),
            future_end=str(self.end),first_eligible_batch_day=self.first_eligible,unused_batches=len(self.available_batches),
            rows={t:len(rows) for t,rows in self.rows.items()},synthetic=True,annual_seasonality_validated=False)
