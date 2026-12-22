# 제주사이 Core Data ERD

[Journey 모델 정의](../../TravelGuide/TravelGuide/Models/Journey.xcdatamodeld/Journey.xcdatamodel/contents)에 등록된 엔티티는 `SavedItem` 하나입니다. 모델에 정의된 관계는 없습니다.

![SavedItem의 속성 4개와 고유성 제약](jeju-sai-erd.svg)

[원본 크기로 보기](jeju-sai-erd.svg)

## SavedItem

| 속성 | Core Data 타입 | 필수 여부 | 기본값 | 앱에서의 용도 |
| --- | --- | --- | --- | --- |
| `kind` | String | 필수 | 미지정 | 저장 항목의 종류 |
| `itemID` | String | 필수 | 미지정 | 장소 ID 또는 저장 코스의 고유 키 |
| `position` | Integer 64 | 필수 | 0 | 같은 종류 안에서의 저장 순서 |
| `course` | Binary | 선택 | 미지정 | 코스를 JSON으로 변환한 바이너리 데이터 |

**고유성 제약**은 `kind`와 `itemID`의 조합에 적용됩니다. 같은 장소를 좋아요와 일정에 각각 담을 수 있지만, 같은 장소의 좋아요를 두 건 저장할 수는 없습니다.

저장과 조회 방식은 [JourneyStore.swift](../../TravelGuide/TravelGuide/Models/JourneyStore.swift)에서 확인할 수 있습니다.
