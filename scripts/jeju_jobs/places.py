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

import csv,io,re,collections,hashlib,subprocess
sources={'general_restaurants':'restaurant','lodgings':'lodging','rest_cafes':'cafe','museums_and_art_galleries':'museum','performance_halls':'publicFacility','swimming_pools':'sportsFacility','general_campgrounds':'lodging','auto_campgrounds':'lodging'}
today=dt.datetime.now(dt.timezone(dt.timedelta(hours=9))).date().isoformat()
def norm(s):return re.sub('[^a-z0-9가-힣]','',s.lower())
def road(a):return norm(re.split('[,(]',a)[0].replace('제주특별자치도',''))
def field(x):
    if isinstance(x,str):return {'stringValue':x}
    if isinstance(x,int):return {'integerValue':str(x)}
    if isinstance(x,float):return {'doubleValue':x}
    if isinstance(x,list):return {'arrayValue':{'values':[field(v) for v in x]}}
    if isinstance(x,dict):return {'mapValue':{'fields':{k:field(v) for k,v in x.items()}}}
    raise TypeError()
def cafe_business(name, kind):
    # 일반음식점 인허가는 유지하고 명시적인 카페 상호만 앱에서 우선 분류한다.
    n=norm(name)
    if re.search('주점|포차|주막|맥주|와인|앤바|빠앤|라운지|펍|라이브|노래|호프|소주|술집|식당|주방|키친|고기|장어|국수|라면|돈까스|레스토랑|펜션|호텔|리조트|편의점|게임|키즈|만화|스터디|피시|족욕|상담|박물관|애견|pc카페',n):
        return False
    if kind not in ('기타','까페','카페','커피숍','전통찻집'):
        return False
    return bool(re.search('커피|coffee|카페|까페|cafe',n))

def cafe_keys(p):
    return {(norm(p['name']),road(p[k])) for k in ('address','parcelAddress') if p.get(k)}

def source(typ,code,history=False):
    home='https://file.localdata.go.kr/file/'
    url=home+'download/'+typ+'/info?orgCode='+code
    with http.open(Request(url,headers={'Referer':home+typ+'/info'}),timeout=45) as res:
        data=res.read(60000000)
    if len(data)>=60000000:raise ValueError('size')
    rows=csv.DictReader(io.StringIO(data.decode('cp949','replace')))
    if not {'관리번호','인허가일자','영업상태명','폐업일자','사업장명','좌표정보(X)','좌표정보(Y)'}.issubset(rows.fieldnames or []):raise ValueError('format')
    for r in rows:
        if None in r or None in r.values():raise ValueError('incomplete CSV row')
        date=r['인허가일자'].strip()[:10]
        if not (date<=today and re.fullmatch(r'\d{4}-\d{2}-\d{2}',date)):continue
        if r['영업상태명'].strip()!='영업/정상' or r['폐업일자'].strip() or (r.get('상세영업상태명') or '').strip() not in ('','영업','정상','영업중'):continue
        cat=sources[typ];kind=(r.get('업태구분명') or '').strip()
        if typ=='rest_cafes':
            if kind=='편의점':cat='convenienceStore'
            elif kind not in ('커피숍','카페'):continue
        if not history and date<'2026-12-14' and cat!='cafe':continue
        city,region,area=('제주시','jejuCity','north') if code=='6510000' else ('서귀포시','seogwipoCity','south')
        sid=r['관리번호'].strip();name=r['사업장명'].strip();b=r['지번주소'].strip();a=r['도로명주소'].strip() or b
        if not re.fullmatch('[0-9a-zA-Z-]{5,80}',sid) or not norm(name) or city not in a or '�' in name+a+b+kind:continue
        m=re.search(city+r'\s+([^\s]+[읍면동])(?=\s|$)',b or a) or re.search(r'\(([가-힣0-9]+동)[,)]',a)
        if not m:continue
        d=m[1]
        if d in '구좌읍 성산읍 우도면 표선면'.split():area='east'
        if d in '애월읍 한림읍 한경면 대정읍 안덕면'.split():area='west'
        try:x,y=transform(float(r['좌표정보(X)']),float(r['좌표정보(Y)']))
        except (ValueError,TypeError):continue
        if not(126.08<x<126.99 and 33.08<y<33.99):continue
        pid='jeju-'+('convenience' if cat=='convenienceStore' else cat.lower())+'-'+sid
        p=dict(id=pid,category=cat,name=name,address=a,parcelAddress=b,region=region,area=area,district=d,latitude=round(y,8),longitude=round(x,8),coordinateType='licenseEPSG5174',sourceRecordId=sid,sourceURL=url,verifiedAt=today,licenseDate=date,businessStatus='영업/정상',facilityType=kind or typ,openingHours={'status':'unknown','intervals':[]},moodTags=[],recommendedTimeSlots=[])
        if typ=='general_restaurants' and cafe_business(name,kind):
            p.update(category='cafe',additionalCategories=['restaurant'])
        v=re.search(r'[읍면]\s+([가-힣0-9]+리)\s',b)
        if v:p['village']=v[1]
        phone=re.sub('[^0-9]','',r.get('전화번호') or '')
        if re.fullmatch('064[0-9]{7}',phone):p['phoneNumber']='064-'+phone[3:6]+'-'+phone[6:]
        if cat=='lodging' and all((r.get(k) or '').strip().isdigit() for k in ['한실수','양실수']):
            rooms=int(r['한실수'])+int(r['양실수'])
            if rooms:p['roomCount']=rooms
        yield p

def main():
    global transform
    subprocess.run([sys.executable,'-m','pip','install','--disable-pip-version-check','--no-cache-dir','--only-binary=:all:','--require-hashes','-q','-r','/dev/stdin'],input="pyproj==3.7.2 --hash=sha256:1edc34266c0c23ced85f95a1ee8b47c9035eae6aca5b6b340327250e8e281630\ncertifi==2025.11.12 --hash=sha256:97de8790030bbd5c2d96b7ec782fc2f7820ef8dba6db909ccf95449f2d062d4b\n",text=True,check=True)
    from pyproj import Transformer
    transform=Transformer.from_crs(5174,4326,always_xy=True).transform
    pending=[];errors=[]
    for typ in sources:
        for code in ('6510000','6520000'):
            for attempt in range(2):
                try:
                    batch=list(source(typ,code));pending.extend(batch);break
                except Exception as e:
                    if attempt:errors.append([typ,code,type(e).__name__,getattr(e,'code','')])
    print('SOURCES',16-len(errors),'CANDIDATES',len(pending),'ERRORS',errors,flush=True)
    token=fetch('http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/token',{'Metadata-Flavor':'Google'})['access_token']
    headers={'Authorization':'Bearer '+token,'Content-Type':'application/json'}
    fields=['sourceRecordId','sourceRecordIds','name','address','parcelAddress']
    pairs=set();ids=set();names=set();addresses=set()
    if pending:
        q={'from':[{'collectionId':'places'}],'select':{'fields':[{'fieldPath':k} for k in fields]}}
        for item in fetch(base+':runQuery',headers,{'structuredQuery':q}):
            if 'document' not in item:continue
            data=item['document'].get('fields',{})
            def val(k):return data.get(k,{}).get('stringValue','')
            pairs.update(cafe_keys({k:val(k) for k in ('name','address','parcelAddress')}))
            ids.add(val('sourceRecordId'));names.add(norm(val('name')))
            for v in data.get('sourceRecordIds',{}).get('arrayValue',{}).get('values',[]):ids.add(v.get('stringValue',''))
            addresses.update(road(val(k)) for k in ['address','parcelAddress'] if val(k))
    def keys(p):return [p['sourceRecordId'],norm(p['name']),road(p['address'])]
    freq=collections.Counter((i,k) for p in pending for i,k in enumerate(keys(p)))
    pair_counts=collections.Counter(key for p in pending for key in cafe_keys(p))
    added=held=existing=0
    for p in pending:
        sid,n,a=keys(p)
        if sid in ids:existing+=1;continue
        if p['category']=='cafe':
            keys_for_place=cafe_keys(p)
            if freq[0,sid]>1 or keys_for_place & pairs or any(pair_counts[key]>1 for key in keys_for_place):
                held+=1;continue
        elif n in names or a in addresses or (p['parcelAddress'] and road(p['parcelAddress']) in addresses) or any(freq[i,k]>1 for i,k in enumerate(keys(p))):held+=1;continue
        payload={'fields':field(p)['mapValue']['fields']}
        try:fetch(base+'/places?documentId='+p['id'],headers,payload,'POST')
        except HTTPError as e:
            if e.code==409:existing+=1;continue
            raise
        saved=fetch(base+'/places/'+p['id'],headers)['fields']
        if saved['id']['stringValue']!=p['id'] or saved['sourceRecordId']['stringValue']!=sid:raise ValueError('verify')
        added+=1;pairs.update(cafe_keys(p));ids.add(sid);names.add(n);addresses.add(a)
    print('RESULT added',added,'existing',existing,'held',held,flush=True)
    if errors:sys.exit(1)
if __name__=='__main__':main()
