/// 지도, 추천, 코스 화면에서 공통으로 사용하는 장소 정보입니다.
/// JSON 키는 내보내기 문서의 `fields`에 있는 이름과 일치합니다.
nonisolated struct Place: Codable, Equatable, Identifiable {
    /// 장소를 식별하는 원본 데이터의 고유 ID입니다.
    let id: String
    let name: String
    let address: String
    let phoneNumber: String?
    var aliases: [String]?
    var aliasSourceURL: String?
    var petPolicy: PetPolicy?
    var lastAdmissionTime: String?
    var recommendedWeatherConditions: [String]?
    var weatherNote: String?
    var weatherSourceURL: String?
    /// 일반 성인 개인 입장료. 주차 요금과 구분하며 미확인은 nil입니다.
    var admissionFeeAdultWon: Int?
    var admissionSourceURL: String?
    var preparationNote: String?

    struct PetPolicy: Codable, Equatable {
        let status: String
        var allowedAnimals: [String]?
        var conditions: String?
        var sourceURL: String?
        var verifiedAt: String?
    }

    /// 장소 실사진과 대분류 예시 이미지. 이전 배포 파일에는 없을 수 있다.
    var imageURL: String?
    var categoryImageURLs: [String]?
    let category: String
    /// 기존 업종과 함께 확인된 부가 업종입니다. 동일 매장의 문서 ID를 유지합니다.
    var additionalCategories: [String]?
    let region: String
    /// 여행 권역 east, west, south, north, central. 전역은 필터를 해제해 조회합니다.
    var area: String?
    /// 주소 또는 좌표로 확인한 읍·면·법정동입니다.
    var district: String?
    /// 읍·면에 속한 리 이름입니다. 확인되지 않으면 nil입니다.
    var village: String?
    let latitude: Double
    let longitude: Double
    /// `true`는 실내, `false`는 실외, `nil`은 분류 정보가 없음을 뜻합니다.
    let isIndoor: Bool?

    let moodTags: [String]
    /// 장소에 머무는 예상 시간(분)입니다. 원본에 값이 없으면 `nil`입니다.
    let expectedVisitMinutes: Int64?
    let openingHours: OpeningHours
    /// 전체 주차면수입니다. 실시간 빈자리 수는 별도 정보입니다.
    var parkingCapacity: Int?
    var parkingCapacitySourceURL: String?
    var parkingCheckedAt: String?
    /// 운영기관 면수와 다른 경우 보존한 표준자료의 원래 면수입니다.
    var parkingCapacityStandard: Int?
    /// primaryRecord이면 대표 관리번호의 면수이며, 개별 기록을 합산하지 않습니다.
    var parkingCapacityBasis: String?
    var parkingCapacityRecords: [ParkingCapacityRecord]?
    var parkingCapacityNeedsReview: Bool?
    /// 주차장 공시 요금. 미확인 항목은 nil, 무료 기본요금은 0원입니다.
    var parkingFee: ParkingFee?
    /// 등록 객실 수이며 실시간 예약 가능 수와 구분합니다.
    var roomCount: Int?
    var roomCountSourceURL: String?
    var roomCountAsOfDate: String?

    struct ParkingCapacityRecord: Codable, Equatable {
        let sourceRecordId: String
        let capacity: Int
        /// 노상 또는 노외
        let type: String
    }

    struct ParkingFee: Codable, Equatable {
        /// free(무료), paid(유료), mixed(혼합), unknown(확인 필요)
        let type: String
        /// 운영기관과 표준자료가 다를 때 원본의 요금 구분을 보존합니다.
        var standardType: String?
        var freeMinutes: Int?
        let basicMinutes: Int?
        let basicFeeWon: Int?
        /// 입차 후 추가 요금이 시작되는 기준 시점(분)입니다.
        var additionalAfterMinutes: Int?
        let additionalMinutes: Int?
        let additionalFeeWon: Int?
        let dayPassWon: Int?
        let monthlyPassWon: Int?
        /// 일일 상한액은 일일권 가격(dayPassWon)과 구분합니다.
        var dailyMaxWon: Int?
        var paidHoursNote: String?
        var paidHoursSourceURL: String?
        var sourceURL: String?
        var needsReview: Bool?
    }

    /// 정규 입산 기준. 통제 시각을 영업 종료 시각으로 사용하지 않습니다.
    var trailAccess: TrailAccess?
    /// 공용 GeoJSON에서 장소 ID로 경로를 찾는다. 검토 중인 경로는 표시하지 않는다.
    var trailGeometryURL: String?
    var trailGeometryStatus: String?
    var trailPlaceId: String?
    var coordinateSourceURL: String?
    var coordinateCredit: String?

    struct TrailAccess: Codable, Equatable {
        let timeZone: String
        let opensAt: String
        let winterMonths: [Int]
        let summerMonths: [Int]
        let winterCutoff: String
        let summerCutoff: String
        let descentPoints: [Checkpoint]
        let southWallCutoff: Checkpoint?
        let sourceURL: String
        /// 정상 예약 정원입니다. 날짜별 잔여 인원은 공식 현황에서 확인합니다.
        let dailyQuota: Int?
        let quotaSourceURL: String?
        let statusURL: String?
        let parkingPlaceId: String?

        /// 공식 편도 구간. 출발점은 지도에 표시된 관리사무소와 다를 수 있습니다.
        let from: String?
        let to: String?
        let oneWayDistanceMeters: Int?
        let sections: [TrailSection]?

        struct TrailSection: Codable, Equatable {
            let from: String
            let to: String
            /// 공식 구간 등급 A(어려움), B(보통), C(쉬움)
            let difficulty: String

            enum CodingKeys: String, CodingKey {
                case from, to
                case difficulty = "type"
            }
        }

        struct Checkpoint: Codable, Equatable {
            let name: String
            let winterTime: String
            let summerTime: String
        }
    }

    var usageTime: UsageTime?
    var summitCheckpoint: SummitCheckpoint?
    var summitRoute: SummitRoute?
    var reservationPolicy: ReservationPolicy?
    /// 원본의 추천 시간대 코드입니다. 예를 들어 `morning`이나 `sunset`입니다.
    let recommendedTimeSlots: [String]

    /// 복수 관리번호가 있는 주차장의 대표 기록을 식별합니다.
    var sourceRecordId: String?
    var sourceRecordIds: [String]?
    let sourceURL: String
    let detailsSourceURL: String?
    /// 자료를 확인한 날짜를 `YYYY-MM-DD` 문자열로 보관합니다.
    let verifiedAt: String

    /// 산책로는 원자료의 시간 범위와 이동 방향, 등산로는 오르는 시간을 기록합니다.
    struct UsageTime: Codable, Equatable {
        /// 공식 출발점에서 도착점까지의 편도 시간(분)
        let oneWayMinutes: Int?
        let minimumMinutes: Int?
        let maximumMinutes: Int?
        let direction: String?
        let minutesToCheckpoint: Int?
        let ascentMinutes: Int?
        let sourceURL: String
    }

    struct SummitRoute: Codable, Equatable {
        let oneWayMinutes: Int
        let roundTripMinutes: Int
        let oneWayDistanceMeters: Int
        let latestSummitDeparture: SeasonalDeparture
        let sourceURL: String

        struct SeasonalDeparture: Codable, Equatable {
            let winterMonths: [Int]
            let summerMonths: [Int]
            let winterTime: String
            let summerTime: String
            let timeZone: String
        }
    }

    struct SummitCheckpoint: Codable, Equatable {
        let name: String
        let winterMonths: [Int]
        let summerMonths: [Int]
        let winterCutoff: String
        let summerCutoff: String
        let timeZone: String
        let sourceURL: String
    }

    struct ReservationPolicy: Codable, Equatable {
        let requiredSection: String
        let url: String
        let sections: [Section]

        struct Section: Codable, Equatable {
            let from: String
            let to: String
            let requiresReservation: Bool
            let distanceMeters: Int?
        }
    }

    /// 운영시간의 확인 상태와 주간 일정, 확인 시 참고할 메모입니다.
    struct OpeningHours: Codable, Equatable {
        let status: String
        /// 일정이 비어 있으면 원본에 등록된 운영 구간이 없습니다.
        let intervals: [Interval]
        let note: String?
        var sourceURL: String?

        /// 지정된 요일에 적용되는 한 구간입니다. 시각은 원본의 `HH:mm` 문자열입니다.
        struct Interval: Codable, Equatable {
            let weekdays: [String]
            let opensAt: String
            let closesAt: String
        }
    }
}
