# 장소 모델

`Place`는 지도, 장소 추천, 여행 코스에서 공통으로 쓰는 장소 정보입니다. `Codable`로 JSON을 읽고 쓸 수 있으며, `Identifiable`의 `id`로 장소를 식별합니다. `Equatable`로 두 장소 데이터의 필드 값을 비교할 수 있습니다.

`PlaceExport`는 내보내기 파일을 읽을 때 사용합니다. 파일의 `places`는 문서 배열이고, 각 문서는 `documentId`와 장소 정보인 `fields`를 담습니다. 앱 화면에서 사용하는 `Place`는 이 `fields`에 해당합니다.

## 장소 필드

| 필드 | Swift 타입 | 의미 |
| --- | --- | --- |
| `id` | `String` | 장소의 고유 ID입니다. |
| `name`, `address` | `String` | 장소 이름과 주소입니다. |
| `phoneNumber` | `String?` | 원본에 기록된 연락처입니다. |
| `category`, `region` | `String` | 장소 분류와 권역 코드입니다. 예를 들어 `restaurant`, `seogwipoCity`입니다. |
| `latitude`, `longitude` | `Double` | 지도에 표시할 위도와 경도입니다. |
| `isIndoor` | `Bool?` | `true`는 실내, `false`는 실외, `nil`은 분류 정보가 없음을 뜻합니다. |
| `moodTags` | `[String]` | 추천에 참고하는 장소 태그입니다. 예를 들어 `localFood`입니다. |
| `expectedVisitMinutes` | `Int64?` | 장소에 머무는 예상 시간입니다. 단위는 분입니다. |
| `openingHours` | `Place.OpeningHours` | 운영시간의 확인 상태와 운영 구간, 메모입니다. |
| `recommendedTimeSlots` | `[String]` | 원본에 등록된 추천 시간대 코드입니다. 예를 들어 `morning`, `sunset`입니다. |
| `sourceURL`, `detailsSourceURL` | `String`, `String?` | 장소 정보의 출처 주소와 상세 정보의 출처 주소입니다. |
| `verifiedAt` | `String` | 자료를 확인한 날짜입니다. 원본의 `YYYY-MM-DD` 형식을 유지합니다. |

`?`가 붙은 옵셔널 필드는 원본에 값이 없으면 `nil`로 읽습니다. 예를 들어 `isIndoor`가 `nil`이면 실내·실외 분류가 확인되지 않은 장소입니다. `moodTags`나 `recommendedTimeSlots`가 빈 배열이면 원본에 등록된 항목이 없다는 뜻입니다.

## 한라산 경로선 검증

`trailGeometryURL`과 `trailGeometryStatus`는 선택 필드(`String?`)입니다. 공용 [GeoJSON](https://storage.googleapis.com/jeju-sai-dev-8a076-public-catalog/hallasan/routes-v1-d8a99829239e.geojson)에서 `Place.id`와 `feature.id` 및 `properties.placeId`가 모두 일치하는 경로를 찾습니다. 좌표 순서는 [경도, 위도]입니다.

- 상태가 `previewOnly`이고 해당 경로의 `reviewRequired`가 명시적으로 `false`일 때만 개요 표시에 사용할 수 있습니다. 값이 없거나 서로 다르면 대표 위치만 사용합니다.
- 경로선은 길찾기나 입산·하산 시각 계산에 사용하지 않습니다. 화면 표시 시 [© OpenStreetMap contributors](https://www.openstreetmap.org/copyright) 출처를 표시합니다.

### 2026-12-18 재검증

| 탐방로 | 공식 편도 | 공개 경로선 대조 결과 | 판정 |
| --- | --- | --- | --- |
| [어승생악](https://visithalla.jeju.go.kr/contents/contents.do?id=64) | 1,300m | [길 497160309 v4](https://www.openstreetmap.org/way/497160309/history/4) 74점 일치. 선 길이 약 973m, 끝점과 [정상 표지점](https://www.openstreetmap.org/node/3740780541) 간 약 15m | 거리 차이 약 327m의 원인 미확인. `reviewRequired` 유지 |
| [석굴암](https://www.jeju.go.kr/hallasan/info/info/realtime/course05.htm) | 1,500m | [길 1120713329 v2](https://www.openstreetmap.org/way/1120713329/history/2) 36점 일치. 선 길이 약 1,391m, 끝점에서 약 66m 떨어진 [종교시설](https://www.openstreetmap.org/node/5819461355)에 석굴암 명칭 없음 | 암자 종점 미확인. `reviewRequired` 유지 |

위 거리는 각 선의 연속된 좌표 간 구면거리를 합산해 반올림했습니다. 두 코스 모두 별도의 공식 경로 자료나 현장 기록으로 확인하기 전까지 표시를 보류합니다.

## 산책로·등산로 이용 시간

화면에 표시할 노트 문구는 기존 필드 `openingHours.note`에서 읽습니다. 예를 들어 제주 올레길 1코스는 “편도 약 4~5시간”, 성판악은 “올라갈 때 약 4시간 30분, 왕복 약 9시간”으로 안내합니다. 출입 가능 시각은 `openingHours`, 코스를 걷는 데 걸리는 시간은 다음 필드에서 읽습니다.

| 선택 속성 | 주요 필드와 사용 기준 |
| --- | --- |
| `usageTime: UsageTime?` | 산책로의 `minimumMinutes`·`maximumMinutes`는 공시 소요 시간의 범위입니다. `direction`은 편도(`oneWay`) 또는 순환 한 바퀴(`loop`)입니다. 등산로의 `ascentMinutes`는 정상까지, `minutesToCheckpoint`는 입구에서 대피소까지의 시간입니다. 대피소까지 걸리는 시간은 정상까지의 시간에 포함됩니다. 출처는 `sourceURL`에 있습니다. |
| `summitRoute: SummitRoute?` | `oneWayDistanceMeters`는 정상까지 거리(m), `oneWayMinutes`와 `roundTripMinutes`는 오르는 시간과 왕복 시간(분)입니다. `latestSummitDeparture`는 계절별 적용 월과 정상 하산 시작 마감 시각, 시간대를 담습니다. |
| `summitCheckpoint: SummitCheckpoint?` | 대피소 이름(`name`), 계절별 적용 월(`winterMonths`, `summerMonths`), 정상 방향 통과 마감(`winterCutoff`, `summerCutoff`), 시간대와 출처를 담습니다. |
| `reservationPolicy: ReservationPolicy?` | `url`은 공식 예약 링크이고 `requiredSection`은 예약 대상 구간입니다. `sections`에서 구간별 출발지·도착지(`from`, `to`), 예약 필요 여부(`requiresReservation`), 거리(`distanceMeters`, 선택)를 읽습니다. |

네 속성은 해당 정보가 있는 장소에서만 채워집니다. 하산 소요 시간은 따로 추정하지 않습니다. 예를 들어 동절기 성판악의 대피소 통과 마감은 11:30이고 정상 하산 시작 마감은 13:30입니다.

## 운영시간

| 필드 | Swift 타입 | 의미 |
| --- | --- | --- |
| `status` | `String` | 운영시간의 확인 상태입니다. `weekly`는 요일별 일정, `alwaysOpen`은 출처에서 확인한 상시 개방, `unknown`은 미확인입니다. |
| `intervals` | `[Place.OpeningHours.Interval]` | 요일별 운영 구간 목록입니다. |
| `note` | `String?` | 정기 휴무와 이용 안내, 탐방 소요 시간 등 원본의 표시용 메모입니다. |

운영시간의 선택 필드 `sourceURL: String?`에는 공식 안내 출처가 들어갑니다.

각 운영 구간은 `weekdays`(`String` 배열), `opensAt`, `closesAt`을 가집니다. 요일은 `mon`, `tue` 같은 코드이며, 시작과 마감 시각은 `09:00`, `18:00`과 같은 문자열입니다. `intervals`가 비어 있으면 `status`를 확인합니다. `unknown`이면 운영 여부를 판단할 수 없습니다.

## 파일 읽기

```swift
import Foundation

func loadPlaces(from fileURL: URL) throws -> [Place] {
    let data = try Data(contentsOf: fileURL)
    let export = try JSONDecoder().decode(PlaceExport.self, from: data)
    return export.places.map(\.fields)
}
```

`documentCount`는 원본에 기록된 문서 수입니다. 확인에 사용한 내보내기 파일에서는 2,286건 모두 읽혔고, 각 문서의 `documentId`는 `fields.id`와 일치했습니다. `facilityType`, `petPolicy`처럼 `Place`에 정의되지 않은 필드는 읽을 때 건너뜁니다. `Place`를 다시 JSON으로 만들면 모델에 정의된 필드가 기록됩니다.
