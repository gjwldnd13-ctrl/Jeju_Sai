# 장소 사진 등록

Firebase Storage의 `jeju-sai-dev-8a076.firebasestorage.app` 버킷에서 공개할 사진만 관리한다.
사진은 장소명 대신 배포 JSON의 `documentId`와 `fields.id`가 같은지 대조하고 연결한다.

1. 실제 장소와 재배포 조건을 확인하고 아래에 출처를 기록한다.
2. 긴 변 1,200px JPEG를 `placeImages/<id>.jpg`에 등록한다. 공개 범위는 해당 폴더의 `jeju-`로 시작하는 영문 소문자·숫자·하이픈 이름의 JPEG 단건 조회다. 앱에서 목록 조회와 쓰기는 허용하지 않는다.
3. 실제 사진은 Firestore `places/{id}.imageURL`에 HTTPS 주소를 저장한다. 분류별 생성 이미지는 `categoryImageURLs` 문자열 배열로 저장한다. 두 필드는 선택 사항이다. 콘솔 주소나 출처 PDF를 이미지 주소로 쓰지 않는다.
4. 매일 09시(한국 시간) 공개 JSON의 `places[].fields`로 반영된다. 신규 장소에 배열이 없을 때는 발행기가 아래 대분류를 기준으로 JSON에만 주소를 보완한다.
5. 발견 목록은 실제 사진을 우선하고 실패하면 같은 분류의 예시 이미지, 앱 기본 이미지 순으로 표시한다. 화면 진입과 분류 변경 시 무작위 값을 새로 정하고 장소 ID와 조합한다. 좋아요와 검색으로 목록을 다시 그릴 때는 값을 유지한다.

## 대분류 대표 이미지

AI로 생성한 사례 이미지이며 개별 업체의 실제 모습과 다를 수 있다. 관리자만 같은 경로에 1200 × 800 JPEG를 덮어쓴다. 교체 후 네트워크 캐시와 앱 메모리 캐시가 갱신될 때까지 이전 이미지가 보일 수 있다.

| 대분류 | A | B |
|---|---|---|
| 맛집·카페 | [고기국수](https://firebasestorage.googleapis.com/v0/b/jeju-sai-dev-8a076.firebasestorage.app/o/placeImages%2Fjeju-theme-food-1.jpg?alt=media) | [감귤 타르트](https://firebasestorage.googleapis.com/v0/b/jeju-sai-dev-8a076.firebasestorage.app/o/placeImages%2Fjeju-theme-food-2.jpg?alt=media) |
| 자연·관광 | [해변](https://firebasestorage.googleapis.com/v0/b/jeju-sai-dev-8a076.firebasestorage.app/o/placeImages%2Fjeju-theme-nature-1.jpg?alt=media) | [폭포](https://firebasestorage.googleapis.com/v0/b/jeju-sai-dev-8a076.firebasestorage.app/o/placeImages%2Fjeju-theme-nature-2.jpg?alt=media) |
| 문화·시장 | [감귤 가판대](https://firebasestorage.googleapis.com/v0/b/jeju-sai-dev-8a076.firebasestorage.app/o/placeImages%2Fjeju-theme-culture-1.jpg?alt=media) | [돌하르방](https://firebasestorage.googleapis.com/v0/b/jeju-sai-dev-8a076.firebasestorage.app/o/placeImages%2Fjeju-theme-culture-2.jpg?alt=media) |
| 산책·액티비티 | [오름](https://firebasestorage.googleapis.com/v0/b/jeju-sai-dev-8a076.firebasestorage.app/o/placeImages%2Fjeju-theme-activity-1.jpg?alt=media) | [해안 자전거길](https://firebasestorage.googleapis.com/v0/b/jeju-sai-dev-8a076.firebasestorage.app/o/placeImages%2Fjeju-theme-activity-2.jpg?alt=media) |
| 숙박 | [객실](https://firebasestorage.googleapis.com/v0/b/jeju-sai-dev-8a076.firebasestorage.app/o/placeImages%2Fjeju-theme-lodging-1.jpg?alt=media) | [돌집 숙소](https://firebasestorage.googleapis.com/v0/b/jeju-sai-dev-8a076.firebasestorage.app/o/placeImages%2Fjeju-theme-lodging-2.jpg?alt=media) |
| 편의시설 | [편의점](https://firebasestorage.googleapis.com/v0/b/jeju-sai-dev-8a076.firebasestorage.app/o/placeImages%2Fjeju-theme-facility-1.jpg?alt=media) | [야외 쉼터](https://firebasestorage.googleapis.com/v0/b/jeju-sai-dev-8a076.firebasestorage.app/o/placeImages%2Fjeju-theme-facility-2.jpg?alt=media) |
| 교통·주차 | [주차장](https://firebasestorage.googleapis.com/v0/b/jeju-sai-dev-8a076.firebasestorage.app/o/placeImages%2Fjeju-theme-transport-1.jpg?alt=media) | [주유소](https://firebasestorage.googleapis.com/v0/b/jeju-sai-dev-8a076.firebasestorage.app/o/placeImages%2Fjeju-theme-transport-2.jpg?alt=media) |

## 첫 등록분

Bernard Gagnon 촬영, Wikimedia Commons, [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). 긴 변을 축소했다.

|장소|ID|원본|
|---|---|---|
|성산일출봉|jeju-visit-cont-000000000500349|[Seongsan Ilchulbong 01](https://commons.wikimedia.org/wiki/File:Seongsan_Ilchulbong_01.jpg)|
|제주돌문화공원|jeju-park-88fc8d18b2a4e917|[Jeju Stone Park 03](https://commons.wikimedia.org/wiki/File:Jeju_Stone_Park_03.jpg)|
|주상절리대|jeju-tourist-02a77e8b1325cb6b|[Daepo Jusangjeolli Cliff 01](https://commons.wikimedia.org/wiki/File:Daepo_Jusangjeolli_Cliff_01.jpg)|

## 팝업 뒤 배경 이미지

[배경 목록 v2](https://storage.googleapis.com/jeju-sai-dev-8a076-public-catalog/backgroundImages/v2/backgroundImages.json)는 분류별로 바로 열 수 있는 JPEG 주소를 제공한다. v1 목록을 사용하는 기존 앱도 계속 동작한다. v2 주소에 포함된 v1은 이미지가 저장된 폴더다.

- 장소 8종은 food, nature, culture, activity, lodging, facility, transport, hallasan
- 날씨 5종은 clear, rain, cloud, wind, snow
- 시간대 4종은 morning, day, sunset, night

```swift
let backgrounds = try JSONDecoder().decode([String: [URL]].self, from: data)
if let url = backgrounds["rain"]?.randomElement() {
    let (jpeg, response) = try await URLSession.shared.data(from: url)
    if (response as? HTTPURLResponse)?.statusCode == 200 {
        imageView.image = UIImage(data: jpeg)
    }
}
```

앱에서는 `TravelBackground.show("rain", in: imageView)`로 호출한다. 목록 요청이 실패하면 앱에 포함된 주소 목록을 사용한다. 사진을 받지 못하면 다른 후보를 시도하며 오프라인에서는 기본 이미지를 유지한다. 이 배경은 분위기 예시로만 사용하고 실제 장소 사진은 `Place.imageURL`에서 읽는다.
