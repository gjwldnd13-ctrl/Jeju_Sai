import os,json,math,datetime as dt,sys
from urllib.request import build_opener,HTTPRedirectHandler,Request
from urllib.parse import urlencode
from urllib.error import HTTPError
class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self,*args): return None
http=build_opener(NoRedirect())
base='https://firestore.googleapis.com/v1/projects/jeju-sai-dev-8a076/databases/(default)/documents'
def fetch(url,headers={},data=None,method=None):
    body=None if data is None else json.dumps(data).encode()
    with http.open(Request(url,body,headers,method=method),timeout=25) as response:
        return json.load(response)
def rows(kind):
    page=1
    n=100 if kind=='PrkRealtimeInfo' else 1000
    count=0
    while page<=600:
        params=dict(serviceKey=os.environ['PARKING_KEY'],pageNo=page,numOfRows=n,format=2,sidoCd='50')
        r=fetch('https://apis.data.go.kr/B553881/Parking_v1/'+kind+'_v1?'+urlencode(params))
        if str(r.get('resultCode'))=='10' and n>100 and page==1:
            n=100
            continue
        if str(r.get('resultCode'))!='0' or not isinstance(r.get(kind),list):
            raise ValueError('provider')
        count+=len(r[kind])
        yield from r[kind]
        if count==int(r['totalCount']): return
        if not r[kind] or count>int(r['totalCount']): break
        page+=1
    raise ValueError('incomplete')
def match(f,places):
    if f.get('prk_plce_adres_sido')!='제주특별자치도' or f.get('prk_manage_agent_nm')!='공영':return
    def norm(s):return ''.join(s.split()).replace('공영주차장','').removesuffix('주차장')
    name=norm(f.get('prk_plce_nm') or '')
    try:lat,lon=float(f['prk_plce_entrc_la']),float(f['prk_plce_entrc_lo'])
    except (KeyError,ValueError,TypeError):return
    ids=[p['id'] for p in places if name and name==norm(p['name']) and math.hypot((lat-p['latitude'])*111000,(lon-p['longitude'])*93000)<=50]
    if len(ids)==1:return ids[0]
def available(r):
    free=str(r.get('pkfc_Available_ParkingLots_total',''))
    total=str(r.get('pkfc_ParkingLots_total',''))
    if free.isdecimal() and total.isdecimal() and int(total)>0 and int(free)<=int(total):return int(free)
def main():
    now=dt.datetime.now(dt.timezone.utc)
    live=list(rows('PrkRealtimeInfo'))
    print('JEJU_ROWS',len(live),flush=True)
    valid={}
    for row in live:
        k=row['prk_center_id']
        if not k or k in valid:raise ValueError('duplicate')
        valid[k]=available(row)
    token=fetch('http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/token',{'Metadata-Flavor':'Google'})['access_token']
    headers={'Authorization':'Bearer '+token,'Content-Type':'application/json'}
    items={}
    if valid:
        query={'from':[{'collectionId':'places'}],'select':{'fields':[{'fieldPath':k} for k in ['name','latitude','longitude']]},'where':{'fieldFilter':{'field':{'fieldPath':'category'},'op':'EQUAL','value':{'stringValue':'parking'}}}}
        places=[]
        for entry in fetch(base+':runQuery',headers,{'structuredQuery':query}):
            if 'document' not in entry:continue
            doc=entry['document']
            places.append(dict(id=doc['name'].split('/')[-1],**{k:next(iter(v.values())) for k,v in doc['fields'].items()}))
        seen=set()
        for f in rows('PrkSttusInfo'):
            k=f['prk_center_id']
            if valid.get(k) is None:continue
            pid=match(f,places)
            if pid in seen:items.pop(pid,None)
            elif pid:
                seen.add(pid)
                items[pid]={'integerValue':str(valid[k])}
    fields={'checkedAt':{'timestampValue':now.isoformat()},'sourceCount':{'integerValue':str(len(live))},'matchedCount':{'integerValue':str(len(items))},'byPlaceId':{'mapValue':{'fields':items}},'status':{'stringValue':'snapshot' if items else 'unmatched' if live else 'noData'}}
    path=base+'/parkingAvailability/jeju'
    fetch(path,headers,{'fields':fields},'PATCH')
    saved=fetch(path,headers)['fields']
    assert saved['byPlaceId']['mapValue'].get('fields',{})==items and saved['status']==fields['status']
    print('VERIFIED',len(live),len(items),saved['status']['stringValue'],saved['checkedAt']['timestampValue'])
if __name__=='__main__':
    try:main()
    except Exception as e:
        print('FAILED',type(e).__name__,getattr(e,'code',''),getattr(e,'lineno',''),flush=True)
        sys.exit(1)
