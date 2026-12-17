import Foundation

/// 번들 또는 마지막으로 검증된 서버 목록. 화면에서는 항상 현재 목록의 ID를 사용한다.
nonisolated struct PlaceCatalog: Sendable {
    @MainActor static private(set) var shared = initial()
    static let didChange = Notification.Name("JejuPlaceCatalogDidChange")
    static let cacheURL = URL.applicationSupportDirectory.appendingPathComponent("public-places-v1.json")
    let revision = UUID()

    static let bundled: PlaceCatalog = {
        guard let url = Bundle.main.url(forResource: "places", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? PlaceCatalog(data: data) else { return PlaceCatalog() }
        return catalog
    }()

    private static func initial() -> PlaceCatalog {
        if let data = try? Data(contentsOf: cacheURL), let cached = try? PlaceCatalog(data: data, fromServer: true) {
            return cached
        }
        return bundled
    }

    @MainActor static func refresh() async {
        do {
            if let catalog = try await CatalogSync.shared.download() {
                shared = catalog
                NotificationCenter.default.post(name: didChange, object: nil)
            }
        } catch {
            print("장소 갱신 실패. 기존 목록 유지", error.localizedDescription)
        }
    }

    let places: [Place]
    let byID: [String: Place]

    private init() {
        places = []
        byID = [:]
    }

    init(data: Data, fromServer: Bool = false) throws {
        let export = try JSONDecoder().decode(PlaceExport.self, from: data)
        guard !fromServer || (export.projectId == "jeju-sai-dev-8a076" && export.collection == "places"),
              export.documentCount == export.places.count, !export.places.isEmpty else {
            throw CocoaError(.fileReadCorruptFile)
        }
        var index: [String: Place] = [:]
        for document in export.places {
            let place = document.fields
            guard document.documentId == place.id, !place.id.isEmpty, index[place.id] == nil,
                  !place.name.isEmpty, !place.address.isEmpty,
                  (32...35).contains(place.latitude), (125...128).contains(place.longitude) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            index[place.id] = place
        }
        byID = index
        places = export.places.map(\.fields).sorted { $0.displayOrder < $1.displayOrder }
    }

    func resolve(_ ids: [String]) -> [Place] {
        ids.compactMap { byID[$0] }
    }
}

nonisolated extension Place {
    fileprivate var displayOrder: Int {
        if moodTags.contains("지역 맛집") { return 0 }
        if !moodTags.isEmpty { return 1 }
        return ["parking", "gasStation", "publicFacility", "convenienceStore"].contains(category) ? 3 : 2
    }

    var categoryName: String {
        switch category {
        case "convenienceStore": return "편의점"
        case "restaurant": return additionalCategories?.contains("convenienceStore") == true ? "음식점·편의점" : "음식점"
        case "market": return "시장"
        case "cafe": return "카페"
        case "walkingTrail": return "산책로"
        case "park": return "공원"
        case "beach": return "해수욕장"
        case "touristAttraction": return "관광지"
        case "sportsFacility": return "체육시설"
        case "museum": return "박물관·미술관"
        case "lodging": return "숙소"
        case "parking": return "주차장"
        case "gasStation": return "주유소"
        default: return "공공시설"
        }
    }

    var filter: String {
        if area == "central" { return "한라산" }
        switch category {
        case "restaurant", "cafe": return "맛집·카페"
        case "park", "touristAttraction", "beach": return "자연·관광"
        case "market", "museum": return "문화·시장"
        case "walkingTrail", "sportsFacility": return "산책·액티비티"
        case "lodging": return "숙박"
        case "parking", "gasStation": return "교통·주차"
        default: return "편의시설"
        }
    }

    var locality: String {
        [region == "jejuCity" ? "제주시" : "서귀포시", district, village].compactMap { $0 }.joined(separator: " ")
    }

    var indoorLabel: String {
        guard let isIndoor else { return "실내외 미확인" }
        return isIndoor ? "실내" : "야외"
    }

    var visitLabel: String {
        guard let minutes = expectedVisitMinutes else { return "체류시간 미확인" }
        return "체류 약 \(minutes)분"
    }

    var displayTags: [String] {
        let labels = ["localFood": "향토 음식", "ocean": "바다", "culture": "문화", "market": "시장",
                      "quiet": "조용한 곳", "walk": "산책", "sunset": "노을", "coffee": "커피"]
        return moodTags.map { labels[$0] ?? $0 }
    }

    var recommendedTimeLabel: String? {
        let names = ["morning": "오전", "afternoon": "오후", "evening": "저녁", "sunset": "해 질 녘"]
        let slots = recommendedTimeSlots.compactMap { names[$0] }
        return slots.isEmpty ? nil : "추천 방문 시간 · " + slots.joined(separator: " · ")
    }

    var details: String {
        var lines = [locality]
        if let phoneNumber, !phoneNumber.isEmpty { lines.append(phoneNumber) }
        for interval in openingHours.intervals {
            lines.append("\(interval.weekdays.joined(separator: ", ")) \(interval.opensAt)–\(interval.closesAt)")
        }
        if let note = openingHours.note, !note.isEmpty { lines.append(note) }
        if let recommendedTimeLabel { lines.append(recommendedTimeLabel) }
        if !moodTags.isEmpty { lines.append(displayTags.joined(separator: " · ")) }
        return lines.joined(separator: "\n")
    }

    func matches(_ query: String) -> Bool {
        if query.isEmpty { return true }
        let values = [name, address, locality, categoryName, filter] + moodTags + displayTags
        return values.contains { $0.localizedCaseInsensitiveContains(query) }
    }
}
