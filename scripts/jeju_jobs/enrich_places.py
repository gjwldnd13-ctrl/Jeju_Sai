"""Backfill missing public facts only. Dry run by default. No image fields."""
import json
import re
from collections import Counter
from pathlib import Path

DAYS = 'mon tue wed thu fri sat sun'.split()
SLOTS = {'아침에 좋음':'morning', '낮에 좋음':'afternoon', '노을 감상에 좋음':'sunset',
         '저녁에 좋음':'evening', '밤에 좋음':'night'}
# Seogwipo E-Ticket, adult individual admission, KRW. Recheck on tariff changes.
SITES = {
    'jeju-tourist-4ed5d9c2ea97a9c3': ('정방폭포','jeongbang',2000,'17:50','17:30'),
    'jeju-tourist-503c4e88e25fd74d': ('천제연폭포','cheonjeyeon',2500,'17:50','17:10'),
    'jeju-tourist-7f5295e35b7c3b5d': ('천지연폭포','cheonjiyeon',2000,'22:00','21:20'),
    'jeju-citrus-museum': ('감귤박물관','tangerines',1500,'18:00','17:30'),
}
PARK_NOTE = '평일 00:00–23:59 / 토요일 00:00–23:59 / 공휴일 00:00–23:59 / 운영요일 평일+토요일+공휴일 / 요금 '


def interval(days, start, end):
    return dict(weekdays=days, opensAt=start, closesAt=end)


def schedule(category, note):
    if category == 'parking' and note.startswith(PARK_NOTE):
        return [interval(DAYS,'00:00','23:59')]
    if category not in ('publicFacility','sportsFacility'):
        return []
    time = r'((?:[01]\d|2[0-3]):[0-5]\d)'
    match = re.fullmatch(f'평일 {time}–{time}(?: / 주말 {time}–{time})? / 휴관 정보 (.+)', note)
    if not match:
        return []
    start,end,sat,close,exceptions = match.groups()
    closed = set()
    for item in exceptions.split('+'):
        item = item.replace(' ','')
        if item in ('1월1일','설연휴','설날연휴','추석연휴','연중무휴','국가공휴일','설날','추석','국경일'):
            continue  # Retain date-specific exceptions verbatim in openingHours.note.
        weekday = re.fullmatch('(?:매주)?([월화수목금토일])(?:요일)?',item)
        if not weekday:
            return []
        closed.add(DAYS['월화수목금토일'.index(weekday[1])])
    if not sat and not set(DAYS[5:]) <= closed:
        return []
    return [interval([d for d in days if d not in closed],a,b)
            for days,a,b in [(DAYS[:5],start,end),(DAYS[5:],sat,close)]
            if a and a < b and set(days)-closed]


def additions(p):
    out = {}
    key, category = p['id'], p['category']
    kind = p.get('facilityType')
    hours = p['openingHours']
    slots = schedule(category, hours.get('note') or '')
    tags = list(p['moodTags'])
    if p.get('isIndoor') is None:
        if (category == 'parking' and kind == '공영 / 노상') or category in ('walkingTrail','beach'):
            out['isIndoor'] = False
        elif category == 'park' and kind in ('어린이공원','근린공원','소공원','수변공원'):
            out['isIndoor'] = False
        elif category in ('sportsFacility','publicFacility') and kind in ('강당','회의실','전시실','다목적실','강의실','체육관'):
            out['isIndoor'] = True
    if category == 'walkingTrail' and 'walk' not in tags:
        tags.append('walk')
    if category == 'beach' and 'ocean' not in tags:
        tags.append('ocean')
    if tags != p['moodTags']:
        out['moodTags'] = tags
    if not p['recommendedTimeSlots']:
        times = [v for k,v in SLOTS.items() if k in tags]
        if times:
            out['recommendedTimeSlots'] = times
    if key in SITES:
        name,code,fee,end,deadline = SITES[key]
        if p['name'] != name:
            raise ValueError(key)
        url = 'https://eticket.seogwipo.go.kr/contents?bmcode=' + code
        out.update(admissionFeeAdultWon=fee, admissionSourceURL=url, lastAdmissionTime=deadline,
                   preparationNote='감면·무료 대상자는 신분증 또는 해당 증빙서류 지참')
        if category == 'touristAttraction':
            out.update(isIndoor=False)
            slots = [interval(DAYS,'09:00',end)]
            out['openingHours.sourceURL'] = url
            if not hours.get('note'):
                out['openingHours.note'] = '입장 마감 ' + deadline + ('. 일몰·기상에 따라 변경 또는 통제 가능' if end=='17:50' else '')
    if slots and hours.get('status') == 'unknown' and not hours.get('intervals'):
        out['openingHours.status'] = 'weekly'
        out['openingHours.intervals'] = slots
    return {k:v for k,v in out.items() if k.startswith('openingHours.') and hours.get(k.split('.')[1]) != v
            and (k in ('openingHours.status','openingHours.intervals') or not hours.get(k.split('.')[1]))
            or '.' not in k and (p.get(k) is None or k in ('recommendedTimeSlots','moodTags'))}


def apply_fields(fields, patch):
    for key,value in patch.items():
        if key.startswith('openingHours.'):
            fields['openingHours'][key.split('.')[1]] = value
        else:
            fields[key] = value


def preview(path):
    data = json.loads(Path(path).read_bytes())
    counts = Counter()
    for row in data['places']:
        fields = row['fields']
        patch = additions(fields)
        counts.update(patch.keys())
        apply_fields(fields,patch)
        assert not additions(fields)
    print(counts)
    return data


def encode(value):
    if isinstance(value, bool):
        return {'booleanValue':value}
    if isinstance(value, int):
        return {'integerValue':str(value)}
    if isinstance(value, str):
        return {'stringValue':value}
    if isinstance(value, list):
        return {'arrayValue':{'values':[encode(v) for v in value]}}
    if isinstance(value, dict):
        return {'mapValue':{'fields':{k:encode(v) for k,v in value.items()}}}
    raise ValueError(type(value))


def sync(live):
    import subprocess
    from publish_catalog import PROJECT, decode, request
    token = subprocess.check_output(['gcloud','auth','print-access-token'],text=True).strip()
    headers = {'Authorization':'Bearer '+token,'Content-Type':'application/json'}
    db = f'projects/{PROJECT}/databases/(default)/documents'
    root = 'https://firestore.googleapis.com/v1/'+db
    keys = 'id name category facilityType openingHours moodTags recommendedTimeSlots isIndoor lastAdmissionTime admissionFeeAdultWon preparationNote admissionSourceURL aliases petPolicy'.split()
    query = {'structuredQuery':{'from':[{'collectionId':'places'}],
             'select':{'fields':[{'fieldPath':k} for k in keys]}}}
    writes = []
    counts = Counter()
    rows = request(root+':runQuery', headers, json.dumps(query).encode())
    matched = set()
    for row in rows:
        if 'document' not in row:
            continue
        doc = row['document']
        p = {k:decode(v) for k,v in doc['fields'].items()}
        key = p['id']
        if doc['name'] != db+'/places/'+key or key in matched:
            raise ValueError(key)
        matched.add(key)
        patch = additions(p)
        if not patch:
            continue
        counts.update(patch.keys())
        fields = {'openingHours':{}} if any('.' in k for k in patch) else {}
        apply_fields(fields,patch)
        writes.append({'update':{'name':doc['name'],'fields':{k:encode(v) for k,v in fields.items()}},
                       'updateMask':{'fieldPaths':list(patch)},'currentDocument':{'updateTime':doc['updateTime']}})
    print('PLAN',len(matched),len(writes),dict(counts),flush=True)
    if len(matched)<20866 or not SITES.keys() <= matched or len(writes)>2600:
        raise ValueError('Review source counts')
    if live:
        for i in range(0,len(writes),200):
            batch = writes[i:i+200]
            result = request(root+':commit',headers,json.dumps({'writes':batch}).encode())
            assert len(result['writeResults'])==len(batch)
            print('COMMITTED',i+len(batch),flush=True)


if __name__ == '__main__':
    import argparse
    parser = argparse.ArgumentParser()
    parser.add_argument('--apply',action='store_true')
    sync(parser.parse_args().apply)
