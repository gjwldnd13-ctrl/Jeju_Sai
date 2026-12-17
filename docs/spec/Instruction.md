# 공통 데이터와 Swift 명명 규칙

장소 필드와 Swift 타입은 [장소 모델](place-model.md)을 기준으로 한다. 아래 코스 설계는 화면 구현 시 참고할 기획 초안이다.

## 명명

| 대상 | 규칙 | 예시 |
| --- | --- | --- |
| 모델·열거형 | UpperCamelCase | `Place`, `MoodTheme`, `TransportMode`, `CourseDraft` |
| 변수·프로퍼티·함수·열거형 값 | lowerCamelCase | `selectedPlaceIDs`, `travelDurationSeconds`, `addPlace(id:)`, `.halfDay` |
| JSON 키 | 대응하는 Swift 프로퍼티명과 일치 | `expectedVisitMinutes`, `recommendedTimeSlots` |
| 장소 ID | 한 번 정하면 표시 이름이 바뀌어도 유지 | `jeju-001` |
| 화면 표시 이름 | 한국어 문구 사용 | `walking` → ‘도보’, `bus` → ‘버스’ |

`id`는 단독 프로퍼티, `placeID`와 `selectedPlaceIDs`는 다른 단어와 결합한 이름에 쓴다. 시간과 거리의 숫자에는 `Minutes`, `Seconds`, `Meters`로 단위를 표시한다.

## 공통 JSON 구조

팀 배포 JSON의 장소 목록은 `places`에 있다. 각 항목의 `documentId`는 `fields.id`와 일치한다. 앱은 `PlaceExport`로 파일을 읽고 `fields`에서 장소를 가져온다. 등록 건수는 `documentCount`로 확인한다.

- 탐색 테마는 테마 태그와 장소 태그가 하나라도 겹치는 곳을 후보로 고른다. 현재 위치와의 거리, 관심사 태그, 현재 시간대, 날씨를 추천 순서에 반영한다. 예를 들어 비가 오면 실내 장소를 우선 노출한다. ‘영업 중’ 필터는 영업이 확인된 후보에 적용한다.

## 코스에서 공유할 값

| 모델 | 필수 값 |
| --- | --- |
| `CourseDraft` | `selectedPlaceIDs: [String]`, `transportMode: TransportMode`, `courseDuration: CourseDuration`, `customDurationMinutes: Int?` |
| `TransportMode` | `walking`, `driving`, `bus` |
| `CourseDuration` | `halfDay`, `fullDay`, `custom`. 초안 기준 반일 240분, 하루 480분, 맞춤은 입력한 양의 정수 |
| `CourseRoute` | `orderedPlaceIDs: [String]`, `legs: [RouteLeg]`, `totalTravelDurationSeconds: Int` |
| `RouteLeg` | `fromPlaceID: String?`, `toPlaceID: String`, `distanceMeters: Double`, `travelDurationSeconds: Int`, `estimatedArrivalAt: Date`. 첫 구간의 `fromPlaceID`는 현재 위치를 뜻하는 `nil` |

- 초안에 서로 다른 장소 ID를 최대 10개 담는다. 0개일 때는 코스 생성을 비활성화하고 1개부터 생성할 수 있다. 같은 장소를 다시 담아도 개수는 그대로이며, 11번째 장소를 추가할 때는 제한을 안내한다.
- 탐색 테마를 바꿔도 `selectedPlaceIDs`를 유지한다. 생성 시점의 현재 위치에서 출발하며, 각 단계에서 아직 방문하지 않은 장소 중 선택한 이동수단으로 가장 빨리 도착하는 곳을 다음 방문지로 고른다. 예상 도착 시각이 같으면 먼저 담은 장소를 우선한다. 경로의 방문 순서와 사용자가 담은 순서는 별도 값으로 관리한다.
- 예시 일정에서 이동에 쓰는 시간과 장소 체류 시간을 따로 계산한다. 이동과 체류를 합친 시간이 예산을 넘으면 먼저 안내하고 장소나 시간을 편집할 수 있게 한다.
- 이동수단을 바꾸면 순서와 예상 시각을 새로 계산한다. 위치 권한이 없으면 위치 사용 필요 상태를 표시한다. 버스 경로가 없거나 조회에 실패하면 담은 장소를 보존하고 다시 시도하거나 이동수단을 바꿀 수 있게 한다. 버스 예상 시간은 실제 연동이 확보될 때까지 공통 샘플과 별도의 테스트 값으로 검증한다.
- 기기에 유지할 사용자 데이터는 저장한 코스와 즐겨찾기다. 현재 위치, 실시간 날씨, 조회한 경로는 실행 시점에 쓰고 공통 JSON에는 넣지 않는다. POI·코스·기록은 Core Data, 설정은 UserDefaults에 저장한다. 세부 기준은 [팀 공통 설정](team-setup.md)을 따른다.

## 팀 개발 확인 시나리오

1. `sunsetCoast` 테마에서 해안 산책로와 노을 쉼터가 표시되고, 해당 장소가 같은 ID로 지도와 코스에 연결되는지 확인한다.
2. 담은 장소 0개, 1개, 10개에서 각 버튼 상태를 확인한다. 다른 테마에서도 기존 선택이 유지되고, 같은 ID 재선택과 11번째 추가가 새 항목을 만들지 않는지 확인한다.
3. 같은 장소 목록에서 도보·자동차·버스를 바꿀 때 구간별 이동 시간과 도착 시각이 바뀌는지 확인한다. 경로를 조회할 수 없는 경우의 문구와 재시도 흐름도 확인한다.
4. 샘플 할인은 연결된 기념품점에서 보이는지 확인한다. 영업시간 미확인 장소는 ‘영업 중’으로 표시되지 않는지 확인한다.
5. 동네 국수집의 영업 구간 사이인 16시는 휴식 시간으로, 골목 밥집이 영업하는 요일의 다음 날 00:15는 전날부터 이어지는 영업시간으로 처리하는지 확인한다.
