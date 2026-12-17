# 팀 공통 설정

팀원은 저장소를 받은 뒤 아래 기준을 Xcode 프로젝트와 작업 PR에 적용합니다. 프로젝트가 생기면 공통 빌드 설정을 프로젝트 파일 또는 공유 `.xcconfig`에 커밋하고, 실행·시연에 함께 쓰는 Scheme은 Xcode에서 Shared로 저장합니다. 개인 Xcode 설정인 `xcuserdata/`는 각자 로컬에서 관리합니다.

## 앱과 개발 환경

| 항목 | 공통 기준 |
| --- | --- |
| UI | UIKit, Storyboard, Auto Layout |
| 기기 및 방향 | iPhone은 세로 전용, iPad는 가로 전용(왼쪽·오른쪽). 온보딩부터 모든 화면에 동일하게 적용합니다. |
| 테마 | 라이트·다크 모드 모두 지원. 컬러·이미지 에셋, 지도, 컨트롤의 가독성 확인 |
| 위치·지도 | CoreLocation, MapKit |
| 영속 데이터 | POI, 코스, 기록 엔티티는 Core Data. SwiftData 사용 금지 |
| 사용자 설정 | 환경 설정과 필터 상태는 UserDefaults |
| 캐시 | 파일 저장이 적합한 캐시나 커스텀 데이터에 바이너리 파일 사용 |
| Xcode와 iOS | 공통 Xcode 버전, iOS 배포 대상, 시연용 시뮬레이터는 팀에서 결정 후 여기에 기록 |
| 서명 | 팀 식별자와 번들 ID는 팀에서 결정 후 여기에 기록 |

### 화면 방향 확인

- `TravelGuide/TravelGuide.xcodeproj/project.xcproj`에서 기기 대상은 `1,2`로 유지합니다. iPhone은 Portrait만, iPad는 Landscape Left와 Landscape Right를 선택합니다.
- iPad에서 창 모드로 열릴 때도 가로 방향을 요청할 수 있도록 `TravelGuide/TravelGuide/Info.plist`의 `UIRequiresFullScreen~ipad`를 사용합니다. 이 호환 설정은 [Apple의 지원 중단 안내](https://developer.apple.com/documentation/technotes/tn3192-migrating-your-app-from-the-deprecated-uirequiresfullscreen-key)에 따라 SDK를 바꿀 때 다시 확인합니다.
- 첫 실행, 마이에서 온보딩 다시 열기, 지도·코스 전환 시 iPhone은 세로를 유지하고 iPad는 양쪽 가로에서 버튼과 텍스트가 잘리지 않는지 확인합니다.

## 협업과 파일 위치

- GitHub Project로 이슈와 상태를 관리하고, 기능별 브랜치에서 작업한 뒤 PR 리뷰를 받습니다.
- 이미지 시안, 목업, 시연용 인터랙티브 프로토타입은 `docs/design/`에 저장합니다.
- 화면별 동작, 데이터 구조, 개발 환경과 협업 기준은 `docs/spec/`에 저장합니다.

## 담당자

담당자가 정해지면 아래 표에 담당 경로와 GitHub 아이디를 추가합니다. 폴더 또는 파일의 저장소 기준 경로를 적으면 검토 보고서에 표시됩니다. 여러 경로가 해당되면 가장 구체적인 경로의 담당자를 표시합니다.

| 담당 경로 | GitHub 담당자 |
| --- | --- |

### 기능별 담당

| 역할 | 담당 | 메뉴 | 맡는 기능 | 주로 다루는 화면 |
| --- | --- | --- | --- | --- |
| A | 장사아린 | 온보딩 · 마이 · 브랜치 통합 검증 | 취향·언어·테마·초기화, PR 통합 전후 빌드와 전체 시나리오 검증, 통합 오류 담당 지정과 수정 재확인 | 온보딩, `#my`, `develop` |
| B | 임사랑 | 메인 지도 · 위치 | 일러스트 지도, 제주전역·서부·북부·동부·남부·한라산 버튼, GPS 위치와 지명, 위치 권한 거부 처리 | 홈(`#home`) |
| C | 장주진 | 로컬 무드 | 컨디션·남은 시간에 따른 추천, 코스 생성, 이동수단별 ETA, 장소 추가·삭제·끌어서 순서 변경, 운영시간 경고 | `#mood`, `#route-mood` |
| D | 허지웅 | 날씨 지도 · 피하기 | 날씨 API, 플랜 A/B 코스, 비 오는 날 목록·상세, 날씨별 지도 효과 | `#weather`, `#route-weather`, `#avoid`, `#places`, `#place` |
| E | 안창범 | 한라산 | 코스 추천·선택, 입산 마감 계산, 탐방 예약·주차·숙박/식당/편의점, 하산 후 장소 추가, 코스 저장 | `#hdiscover`, `#hcourse` |
| F | 정연규 | 발견 · 저장 · 공통 데이터와 시드 | 발견·저장, 일정 담기, POI·코스·저장 항목의 데이터 형식과 ID, 시연용 시드 등록·검증 | `#discover`, `#saved`, 공용 데이터와 시드 |

## 팀 변경 가져오기와 검토

저장소 루트에서 `./scripts/team-pull`을 실행합니다. 평소 `git pull`에 넘기던 옵션과 원격·브랜치를 같은 방식으로 전달할 수 있습니다. Python 3와 Git이 필요합니다.

성공한 pull은 직전과 직후 커밋을 비교합니다. 보고서는 터미널과 `git rev-parse --git-path team-pull-report.md`가 가리키는 파일에 남습니다. 변경이 없는 pull이라면 보고서에 그 사실을 기록합니다. 이미 일반 `git pull`을 했다면 `git reflog`에서 그 pull 전후의 커밋을 찾아 다음과 같이 비교합니다.

```sh
./scripts/team-pull --check <직전-커밋> <직후-커밋>
```

자동 비교는 새로 나타난 SwiftData 사용 흔적, 기기 대상(1,2) 및 iPhone 세로·iPad 가로 설정의 누락과 충돌을 찾습니다. 변경 파일과 작성자도 표시하므로, Storyboard 연결, Auto Layout, 다크 모드, 저장소 분리, 문서 위치 등은 해당 파일과 시뮬레이터에서 확인할 수 있습니다. 보고서 생성은 pull을 차단하거나 작업 파일을 고치지 않습니다.
