# 한라산 작업 현황과 ChatOnboarding 오류 공유

기준 브랜치는 `develop_halla`이고, 기준 커밋은 `05d5998`이다.

## 1. 확인된 오류: ChatOnboarding 첫 실행 크래시

### 증상
- 앱을 새로 설치한 뒤 처음 켜면(챗 온보딩이 처음 뜰 때) 앱이 강제 종료된다.
- 크래시 리포트는 `SIGABRT`이고, 호출 순서는 다음과 같다.

```
-[NSLayoutConstraint _setActive:mutuallyExclusiveConstraints:]   ← 예외 발생
ChatOnboardingViewController.makeBubble(text:mine:lead:)   ChatOnboarding.swift:258
ChatOnboardingViewController.say(_:lead:)                  ChatOnboarding.swift:219
ChatOnboardingViewController.start()                       ChatOnboarding.swift:123
closure in ChatOnboardingViewController.viewDidAppear(_:)  ChatOnboarding.swift:99
```

### 재현
1. 시뮬레이터에서 앱을 지우고 새로 설치한다.
2. 앱을 켠다. 온보딩 화면의 인사말을 띄우는 순간 종료된다.
- 온보딩을 마친 상태로 시작해서 챗 온보딩이 뜨지 않을 때는 발생하지 않았다(재현 확인).

### 원인
`makeBubble` 안에서 말풍선 너비를 `chatStack`과 비교하는 제약을 켠다.

```swift
bubble.widthAnchor.constraint(lessThanOrEqualTo: chatStack.widthAnchor, multiplier: 0.82).isActive = true
```

이 시점에는 말풍선이 아직 `chatStack`에 붙기 전이다. 두 뷰가 같은 부모를 공유하지 않아서 제약을 켤 수 없다는 예외가 난다. 호출하는 곳은 두 군데이다.
- `say`의 입력 중 표시(`···`): `makeBubble`로 만든 뒤에 붙인다.
- `append`: `addArrangedSubview(makeBubble(...))`에서 `makeBubble`이 먼저 실행된다.

### 수정 제안 (아직 적용하지 않음)
`makeBubble`에서는 제약을 켜지 않고, 스택에 붙인 뒤에 켠다.

```swift
// makeBubble: 마지막 두 줄을 지우고 row 대신 (row, bubble)을 돌려준다.
private func makeBubble(text: String, mine: Bool, lead: Bool) -> (row: UIView, bubble: UIView) { ... }

// 호출하는 쪽: 붙인 다음에 너비 제한을 켠다.
private func append(text: String, mine: Bool, lead: Bool = false) {
    let made = makeBubble(text: text, mine: mine, lead: lead)
    chatStack.addArrangedSubview(made.row)
    made.bubble.widthAnchor.constraint(lessThanOrEqualTo: chatStack.widthAnchor, multiplier: 0.82).isActive = true
    ...
}
// say의 입력 중 말풍선도 같은 순서로 처리한다.
```

- 담당 파일은 `ChatOnboarding.swift`이고, 마지막 작성 커밋은 `5af634c`(Zarin)이다.
- 한라산 작업자는 이 파일을 고치지 않았다. 작성자가 확인하고 고치는 것이 좋다.

## 2. 한라산 작업 현황

### 만든 화면과 기능
| 항목 | 내용 |
| --- | --- |
| 한라산 정보(`hdiscover`) | 목표·출발 시각, 추천 코스, 입산 경고, 등반 예약(날짜별 잔여 인원), 주차장, 숙박·식당·편의점, 로컬 발견 |
| 한라산 코스(`hcourse`) | MapKit 시연 경로, 출발 시각 변경, 4단계 일정, 다른 코스 고르기와 미리보기, 저장과 해제 |
| 장소 추가 | 저장한 장소와 숙박·식당·편의점을 산행 전·하산 후에 추가하고 뺀다. 안내 창(PO-04)에서 선택한다. |
| 홈 연결 | 한라산 권역에서 코스 버튼을 누르면 한라산 정보로 이동 |

### 최근 커밋 (`develop_halla`)
- `9550b0e` `fix(hallasan): use design colors for entry warnings`
  - 입산 마감 임박은 옅은 빨강, 입산 시작 전과 마감 후는 진한 빨강(흰 글자), 여유는 초록.
- `05d5998` `feat(hallasan): add toast, parking bars and drag to move extra places`
  - 화면 아래 안내(`Toast.swift`)를 만들고 한라산 저장, 장소 추가와 빼기에 연결했다.
  - 주차장을 `주차 자리 N대 남음`과 막대로 표시하고, 예약 잔여 막대는 파랑(15% 미만은 빨강)으로 맞췄다.
  - 추가한 장소를 ≡ 손잡이로 끌어 산행 전과 하산 후로 옮기는 기능을 넣었다(`CourseStopReorder` 재사용).

### 직접 확인한 것
- 위 변경은 시뮬레이터에서 화면으로 확인했고, 새 크래시는 없었다.
- 확인 방법: 앱이 한라산 화면부터 열리도록 임시 복사본에서 확인했다(저장소에는 없음). 챗 온보딩의 위 크래시를 피하려고 그렇게 했다.

### 확인하지 못한 것
- 손가락으로 직접 끌어 보는 동작(시뮬레이터에서 손가락 조작을 못 해서 이동 동작만 코드로 확인했다).
- 주차 자리가 15% 미만일 때의 빨강 막대와 `만차` 표시(그런 값이 나오는 조건을 만들지 못했다).
- 실제 기기, 접근성 읽기, 계절이 바뀌는 날짜.

## 3. 알아 둘 점과 남은 일
- 예약 잔여, 주차 빈자리, 숙박·식당 이름은 시연용 값이다. 화면에 `(예시)` 표시가 있다.
- 지도 경로는 탐방안내소에서 백록담 쪽으로 그린 직선 위의 시연용 점이다. 실제 탐방로가 아니다.
- 장소 데이터(`places`)가 갱신되면 한라산 코스 데이터를 교체해야 한다. 현재 데이터에는 성판악과 관음사만 있고, 계절은 두 가지(10~3월, 4~9월)이다. 화면은 시안 기준 세 계절이다.
- WeatherKit은 팀과 상의한 뒤 처리한다. 지금은 시안의 고정 안내 문구만 있다.
- 시안과 아직 다른 점
  - 큰 코스명이 GPS 기준 가장 가까운 탐방안내소가 아니라 추천 코스이다.
  - 상단 하트는 저장 화면으로 이동한다. 시안은 저장 토글이었다.
  - 시트 손잡이(회색 막대)가 접힌 상태에서도 보인다.
  - 숙박·호텔·편의점 그림은 SVG 대신 아이콘 타일이다.
- 이번 작업 중 시뮬레이터 연결이 한 번 끊겼다가 복구됐다. 코드와는 관계없다.
