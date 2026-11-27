"""Optional read-only API checks through the backend's session/CSRF login."""
from collections import Counter
from datetime import date,timedelta
from decimal import Decimal
import http.cookiejar
import json
import os
from pathlib import Path
import urllib.request
from common import SeedError
from seed import write_json


class Session:
    def __init__(self,base,username,password):
        self.base=base.rstrip('/')
        self.client=urllib.request.build_opener(urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar()))
        csrf=self.get('/api/v1/public/csrf')
        request=urllib.request.Request(self.base+'/api/v1/public/auth/login',method='POST',
            data=json.dumps(dict(username=username,password=password)).encode(),
            headers={'Content-Type':'application/json',csrf['headerName']:csrf['token']})
        with self.client.open(request,timeout=60) as response:self.me=json.load(response)
        self.get('/api/v1/public/csrf')

    def get(self,path):
        with self.client.open(self.base+path,timeout=60) as response:return json.load(response)


def smoke(config,payload,out):
    api=config.get('api',{});base=api.get('base_url','http://localhost:8080')
    manifest=json.loads((Path(out)/'demo_manifest.json').read_text(encoding='utf-8'))
    settings=api.get('accounts',{});results=[]
    def login(role):
        item=settings.get(role,{})
        username=item.get('username')
        if not username:
            if role=='DOCTOR':username=manifest['active_visits'][0]['doctor_username']
            elif role=='PATIENT':username=manifest['patient_accounts'][0]['username']
            else:
                choices=[a for a in manifest['staff_accounts'] if a['role']==role]
                choices.sort(key=lambda a:(not a['username'].startswith(('qt.','td.','ds.')),a['id']))
                username=choices[0]['username']
        key=item.get('password_env',api.get('password_env','HTAC_DEMO_PASSWORD'))
        password=os.environ.get(key)
        if password is None:raise SeedError(f'Đặt biến môi trường {key}; script không đổi mật khẩu tài khoản.')
        return Session(base,username,password)
    end=date.fromisoformat(payload['metadata']['history_end'])
    start=max(date.fromisoformat(payload['metadata']['history_start']),end-timedelta(days=30))
    admin=login('ADMIN')
    admin.get(f'/api/v1/reports/visits?from={start}&to={end}&size=1')
    admin.get('/api/v1/reports/stock-balances?size=1');results.append('ADMIN reports')
    reception=login('RECEPTIONIST');reception.get('/api/v1/reception/visits/waiting?size=1')
    results.append('RECEPTIONIST waiting list')
    pharmacy=login('PHARMACIST');pharmacy.get('/api/v1/pharmacy/inventory?size=1')
    docs={d['id']:d for d in payload['tables']['stock_document']};expected=Counter()
    for i in payload['tables']['stock_document_item']:
        d=docs[i['document_id']]
        if d['type']=='DISPENSE' and d['status']=='POSTED':expected[i['prescription_item_id']]+=Decimal(i['quantity'])
    for id in manifest['sample_issued_prescriptions'][-5:]:
        response=pharmacy.get(f'/api/v1/pharmacy/prescriptions/{id}/dispensing')
        for item in response['items']:
            if Decimal(str(item['dispensedQuantity']))!=expected[item['prescriptionItemId']]:raise SeedError('Lượng cấp từ API không khớp plan.')
    results.append('PHARMACIST inventory and dispensing totals')
    patient=login('PATIENT');patient.get('/api/v1/patients/me');patient.get('/api/v1/patients/me/visits?size=1')
    results.append('PATIENT own profile and history')
    if manifest['active_visits'] or settings.get('DOCTOR'):
        doctor=login('DOCTOR');doctor.get('/api/v1/doctor/slots?size=1')
        for v in manifest['active_visits']:
            if v['doctor_id']==doctor.me['id']:
                doctor.get(f'/api/v1/doctor/visits/{v["visit_id"]}')
                doctor.get(f'/api/v1/doctor/slots/{v["slot_id"]}/waiting?size=1');break
        results.append('DOCTOR assigned worklist')
    write_json(Path(out)/'api_smoke_report.json',dict(passed=True,checks=results,business_writes=False))
    print('THANH_CONG: kiểm thử API đọc dữ liệu qua session/CSRF đạt.')
