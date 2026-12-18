"""Publish only the public Place fields. No app credentials are needed."""
import datetime
import gzip
import hashlib
import json
import os
import urllib.request
from urllib.error import HTTPError

PROJECT = 'jeju-sai-dev-8a076'
BUCKET = PROJECT + '-public-catalog'
OBJECT = 'places.json'
FIELDS = '''id aliases aliasSourceURL petPolicy lastAdmissionTime recommendedWeatherConditions weatherNote weatherSourceURL admissionFeeAdultWon admissionSourceURL preparationNote imageURL categoryImageURLs name address phoneNumber category additionalCategories region area district village latitude longitude isIndoor moodTags expectedVisitMinutes openingHours parkingCapacity parkingCapacitySourceURL parkingCheckedAt parkingCapacityStandard parkingCapacityBasis parkingCapacityRecords parkingCapacityNeedsReview parkingFee roomCount roomCountSourceURL roomCountAsOfDate usageTime summitCheckpoint summitRoute reservationPolicy recommendedTimeSlots sourceRecordId sourceRecordIds sourceURL detailsSourceURL verifiedAt'''.split()
NESTED = set('''status verifiedAt conditions allowedAnimals intervals note sourceURL weekdays opensAt closesAt sourceRecordId capacity type standardType freeMinutes basicMinutes basicFeeWon additionalAfterMinutes additionalMinutes additionalFeeWon dayPassWon monthlyPassWon dailyMaxWon paidHoursNote paidHoursSourceURL needsReview minimumMinutes maximumMinutes direction minutesToCheckpoint ascentMinutes oneWayMinutes roundTripMinutes oneWayDistanceMeters latestSummitDeparture winterMonths summerMonths winterTime summerTime timeZone name winterCutoff summerCutoff requiredSection url sections from to requiresReservation distanceMeters'''.split())
FIELDS += 'trailAccess trailPlaceId trailGeometryURL trailGeometryStatus coordinateSourceURL coordinateCredit'.split()
NESTED.update('descentPoints dailyQuota statusURL quotaSourceURL parkingPlaceId southWallCutoff'.split())

GROUPS = {
    'food': ('restaurant', 'cafe'),
    'nature': ('park', 'touristAttraction', 'beach'),
    'culture': ('market', 'museum'),
    'activity': ('walkingTrail', 'sportsFacility'),
    'lodging': ('lodging',),
    'facility': ('convenienceStore', 'publicFacility'),
    'transport': ('parking', 'gasStation'),
}
GROUP_BY_CATEGORY = {kind: group for group, kinds in GROUPS.items() for kind in kinds}
PHOTO_IDS = {'jeju-visit-cont-000000000500349', 'jeju-park-88fc8d18b2a4e917', 'jeju-tourist-02a77e8b1325cb6b'}
IMAGE_ROOT = f'https://firebasestorage.googleapis.com/v0/b/{PROJECT}.firebasestorage.app/o/placeImages%2Fjeju-theme-'


def images_for(key, category):
    group = GROUP_BY_CATEGORY.get(category)
    fields = {}
    if group:
        fields['categoryImageURLs'] = [f'{IMAGE_ROOT}{group}-{i}.jpg?alt=media' for i in (1, 2)]
    if key in PHOTO_IDS:
        fields['imageURL'] = f'https://firebasestorage.googleapis.com/v0/b/{PROJECT}.firebasestorage.app/o/placeImages%2F{key}.jpg?alt=media'
    return fields


def decode(value):
    kind, raw = next(iter(value.items()))
    if kind == 'integerValue':
        return int(raw)
    if kind == 'mapValue':
        return {k: decode(v) for k, v in raw.get('fields', {}).items() if k in NESTED}
    if kind == 'arrayValue':
        return [decode(v) for v in raw.get('values', [])]
    if kind in ('stringValue', 'doubleValue', 'booleanValue', 'nullValue'):
        return raw
    raise ValueError(kind)


def request(url, headers, body=None):
    req = urllib.request.Request(url, data=body, headers=headers)
    with urllib.request.urlopen(req, timeout=180) as response:
        return json.load(response)


def publish():
    identity = 'http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/token'
    token = request(identity, {'Metadata-Flavor': 'Google'})['access_token']
    headers = {'Authorization': 'Bearer ' + token, 'Content-Type': 'application/json'}
    object_url = f'https://storage.googleapis.com/storage/v1/b/{BUCKET}/o/{OBJECT}'
    try:
        old = request(object_url, headers)
    except HTTPError as error:
        if error.code != 404:
            raise
        old = {}
    query = {'structuredQuery': {'from': [{'collectionId': 'places'}],
             'select': {'fields': [{'fieldPath': k} for k in FIELDS]}}}
    url = f'https://firestore.googleapis.com/v1/projects/{PROJECT}/databases/(default)/documents:runQuery'
    results = request(url, headers, json.dumps(query).encode())
    places = []
    seen = set()
    for result in results:
        if 'document' not in result:
            continue
        doc = result['document']
        key = doc['name'].split('/')[-1]
        fields = {k: decode(v) for k, v in doc['fields'].items() if k in FIELDS}
        if not fields.get('coordinateCredit'):
            fields.pop('coordinateSourceURL', None)
        if key in seen or fields['id'] != key or not key.startswith('jeju-'):
            raise ValueError('Invalid ID')
        if not all(fields.get(k) for k in ('name','category','region','sourceURL','verifiedAt')):
            raise ValueError('Missing fields '+key)
        if not isinstance(fields['moodTags'],list) or not isinstance(fields['recommendedTimeSlots'],list):
            raise ValueError('Missing tag array')
        if not (32 < fields['latitude'] < 35 and 125 < fields['longitude'] < 128):
            raise ValueError('Coordinates '+key)
        # 신규 장소는 이미지 주소가 아직 없어도 대분류 대표 이미지를 제공한다.
        for field, value in images_for(key, fields['category']).items():
            if not fields.get(field):
                fields[field] = value
        seen.add(key)
        places.append({'documentId': key, 'fields': fields})
    if len(places) < 20866 or len(places) < int(old.get('metadata', {}).get('count', 0)):
        raise ValueError('Unexpected decrease in catalog size')
    places.sort(key=lambda p: p['documentId'])
    data = json.dumps(dict(projectId=PROJECT, collection='places', documentCount=len(places), places=places), ensure_ascii=False, sort_keys=True, separators=(',', ':'), allow_nan=False).encode()
    digest = hashlib.sha256(data).hexdigest()
    print('CATALOG', len(places), len(data), digest, flush=True)
    if old.get('metadata', {}).get('sha256') == digest:
        print('UNCHANGED')
        return
    meta = dict(name=OBJECT, contentType='application/json', contentEncoding='gzip', cacheControl='public,max-age=300', metadata=dict(sha256=digest, count=str(len(places))))
    boundary = 'catalog_' + digest
    headers['Content-Type'] = 'multipart/related; boundary=' + boundary
    part = ('--'+boundary).encode()
    body = b'\r\n'.join([part, b'Content-Type: application/json; charset=UTF-8', b'', json.dumps(meta).encode(), part, b'Content-Type: application/json', b'', gzip.compress(data,mtime=0), part+b'--', b''])
    upload = f'https://storage.googleapis.com/upload/storage/v1/b/{BUCKET}/o?uploadType=multipart&predefinedAcl=publicRead&ifGenerationMatch=' + old.get('generation','0')
    obj = request(upload, headers, body)
    print('PUBLISHED',obj['generation'],obj['size'])


if __name__ == '__main__':
    publish()
