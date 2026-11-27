"""Column contract and canonical types for the supplied HTAC V1-V4 schema."""
from datetime import date, datetime, timedelta, timezone
from decimal import Decimal
from hashlib import sha256
import json
from zoneinfo import ZoneInfo

VERSION = '1.0.0'
ZONE = ZoneInfo('Asia/Ho_Chi_Minh')
BASE = ('hospital_config','specialty','clinic_room','medicine','supplier',
        'user_account','doctor_profile','patient','medicine_batch')
TARGET = ('clinic_slot','appointment','medical_visit','prescription','prescription_item',
          'purchase_request','purchase_request_item','stock_document','stock_document_item')
AUDIT = ('created_at','updated_at','created_by','updated_by')
COLUMNS = {
    'clinic_slot': ('id','room_id','doctor_id','start_at','end_at','capacity','status')+AUDIT,
    'appointment': ('id','appointment_code','patient_id','slot_id','reason','status',
                    'confirmed_at','confirmed_by','closed_at','non_completion_reason')+AUDIT,
    'medical_visit': ('id','visit_code','patient_id','appointment_id','slot_id','room_id',
        'queue_date','queue_number','arrived_at','started_at','completed_at','status','reason',
        'clinical_notes','diagnosis_code','diagnosis','treatment_plan','follow_up_date','outcome_reason')+AUDIT,
    'prescription': ('id','prescription_code','visit_id','doctor_id','issued_at','status',
                      'note','dispensing_checked_at')+AUDIT,
    'prescription_item': ('id','prescription_id','medicine_id','quantity','usage_instruction',
                          'unfilled_quantity','unfilled_reason','unfilled_note')+AUDIT,
    'purchase_request': ('id','request_code','supplier_id','status','reviewed_by','reviewed_at',
        'ordered_at','expected_delivery_date','closed_at','note','review_note','close_note')+AUDIT,
    'purchase_request_item': ('id','request_id','medicine_id','quantity','note')+AUDIT,
    'stock_document': ('id','document_code','type','occurred_at','status','stock_location','stock_bucket',
        'destination_location','destination_bucket','supplier_id','prescription_id','purchase_request_id',
        'posted_at','posted_by','note')+AUDIT,
    'stock_document_item': ('id','document_id','batch_id','quantity','unit_cost','prescription_item_id',
        'source_item_id','book_quantity','counted_quantity','note')+AUDIT,
}
CODE = {'appointment':'appointment_code','medical_visit':'visit_code','prescription':'prescription_code',
        'purchase_request':'request_code','stock_document':'document_code'}
PREFIX = {'appointment':'A','medical_visit':'V','prescription':'RX','purchase_request':'PR','stock_document':'STK'}


class SeedError(RuntimeError):
    """Precondition or independent business check failed."""


def canonical(value):
    if isinstance(value,datetime):
        if value.tzinfo:value=value.astimezone(timezone.utc).replace(tzinfo=None)
        return value.strftime('%Y-%m-%d %H:%M:%S.%f')
    if isinstance(value,date):return value.isoformat()
    if isinstance(value,Decimal):return format(value,'f')
    if isinstance(value,dict):return {str(k):canonical(v) for k,v in value.items()}
    if isinstance(value,(list,tuple)):return [canonical(v) for v in value]
    return value


def digest(value):
    return sha256(json.dumps(canonical(value),sort_keys=True,separators=(',',':'),ensure_ascii=False).encode()).hexdigest()


def as_dt(value):
    if not isinstance(value,datetime):value=datetime.fromisoformat(value.replace('Z','+00:00'))
    return value.replace(tzinfo=timezone.utc) if value.tzinfo is None else value.astimezone(timezone.utc)


def local(day,hour=0,minute=0,second=0):
    if isinstance(day,str):day=date.fromisoformat(day)
    return datetime(day.year,day.month,day.day,hour,minute,second,tzinfo=ZONE).astimezone(timezone.utc)


def day_of(value):return as_dt(value).astimezone(ZONE).date()


def days(start,end):
    while start<end:
        yield start
        start+=timedelta(days=1)


def age_on(born,day):
    if isinstance(born,str):born=date.fromisoformat(born)
    return day.year-born.year-((day.month,day.day)<(born.month,born.day))


def audit(when,actor,updated=None,updater=None):
    return dict(created_at=canonical(when),updated_at=canonical(updated or when),
                created_by=actor,updated_by=actor if updater is None else updater)


def money_units(value):return format(Decimal(str(value)).quantize(Decimal('.001')),'f')


def indexed(rows,key='id'):return {r[key]:r for r in rows}
