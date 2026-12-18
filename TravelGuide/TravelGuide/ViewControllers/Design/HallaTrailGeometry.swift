import Foundation
import CoreLocation

nonisolated enum HallaMapCaption {
    static func join(_ parts: [String]) -> String {
        var seen = Set<String>()
        return parts.flatMap { $0.components(separatedBy: .newlines) }.compactMap { line in
            let text = line.trimmingCharacters(in: .whitespacesAndNewlines)
            return !text.isEmpty && seen.insert(text).inserted ? text : nil
        }.joined(separator: "\n")
    }
}

/// 팀에서 검증한 탐방로 개요. 개요 선형은 길찾기나 산행 소요 시간 계산에 사용하지 않는다.
nonisolated struct HallaTrailGeometry: Sendable {
    struct Location: Decodable, Sendable {
        let index: Int
        let label: String
        let kind: String
        let longitude: Double
        let latitude: Double

        var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
        var title: String { kind == "lineFraction" ? "경로 \(label) 지점" : label }
    }

    let placeID: String
    let coordinates: [CLLocationCoordinate2D]
    let locations: [Location]
    let attribution: String

    var caption: String { "주황 점선: 탐방로 개요(참고용)\n\(attribution) (ODbL)" }

    static func permitsDisplay(for place: Place, reviewRequired: Bool? = false) -> Bool {
        guard let reviewRequired, ["previewOnly", "reviewRequired"].contains(place.trailGeometryStatus ?? "") else { return false }
        if place.trailGeometryStatus == "previewOnly", !reviewRequired { return true }
        // 2026-12-18 사용자 확인: 두 코스도 아래 버전의 좌표·경로선을 표시하기로 확정.
        // 공용 DB의 검토 상태는 수정하지 않으며, 다른 버전이나 다른 코스에는 확대 적용하지 않는다.
        return ["jeju-hallasan-eoseungsaengak", "jeju-hallasan-seokguram"].contains(place.id)
            && place.trailGeometryURL == "https://storage.googleapis.com/jeju-sai-dev-8a076-public-catalog/hallasan/routes-v1-d8a99829239e.geojson"
    }
}

nonisolated struct HallaTrailDocument: Decodable, Sendable {
    private struct Feature: Decodable, Sendable {
        struct Properties: Decodable, Sendable {
            let placeId: String
            let displayOnly: Bool?
            let reviewRequired: Bool?
            let trailhead: HallaTrailGeometry.Location?
            let destination: HallaTrailGeometry.Location?
            let waypoints: [HallaTrailGeometry.Location]?
        }

        struct Geometry: Decodable, Sendable {
            let type: String
            let coordinates: [[Double]]
        }

        let type: String
        let id: String
        let properties: Properties
        let geometry: Geometry
    }

    private let type: String
    private let schemaVersion: Int
    private let attribution: String
    private let license: String
    private let features: [Feature]

    func geometry(for place: Place) -> HallaTrailGeometry? {
        guard HallaTrailGeometry.permitsDisplay(for: place), type == "FeatureCollection", schemaVersion == 1,
              license == "ODbL-1.0", !attribution.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let matches = features.filter { $0.id == place.id || $0.properties.placeId == place.id }
        guard matches.count == 1, let feature = matches.first,
              feature.type == "Feature", feature.id == place.id, feature.properties.placeId == place.id,
              HallaTrailGeometry.permitsDisplay(for: place, reviewRequired: feature.properties.reviewRequired),
              feature.properties.displayOnly == true,
              feature.geometry.type == "LineString", feature.geometry.coordinates.count >= 2 else { return nil }
        var coordinates: [CLLocationCoordinate2D] = []
        for pair in feature.geometry.coordinates {
            guard pair.count >= 2, (125...128).contains(pair[0]), (32...35).contains(pair[1]) else { return nil }
            coordinates.append(.init(latitude: pair[1], longitude: pair[0]))
        }
        guard let start = feature.properties.trailhead, let end = feature.properties.destination,
              start.index == 0, start.kind == "lineStart",
              end.index == coordinates.count - 1, end.kind == "lineEnd" else { return nil }
        let middle = feature.properties.waypoints ?? []
        guard middle.allSatisfy({
            $0.index > 0 && $0.index < coordinates.count - 1 && ["lineFraction", "nearLandmark"].contains($0.kind)
        }) else { return nil }
        let locations = ([start] + middle + [end]).sorted { $0.index < $1.index }
        guard Set(locations.map(\.index)).count == locations.count, locations.allSatisfy({ point in
            guard coordinates.indices.contains(point.index), !point.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
            let coordinate = coordinates[point.index]
            return abs(coordinate.latitude - point.latitude) < 0.0000001
                && abs(coordinate.longitude - point.longitude) < 0.0000001
        }) else { return nil }
        return HallaTrailGeometry(placeID: place.id, coordinates: coordinates, locations: locations, attribution: attribution)
    }
}

/// 같은 버전 URL의 조회를 공유한다. 실패하거나 표시 조건이 맞지 않으면 대표 위치를 유지한다.
@MainActor
final class HallaTrailGeometryStore {
    static let shared = HallaTrailGeometryStore()
    private var documents: [URL: HallaTrailDocument] = [:]
    private var requests: [URL: Task<HallaTrailDocument?, Never>] = [:]

    func geometry(for place: Place) async -> HallaTrailGeometry? {
        guard HallaTrailGeometry.permitsDisplay(for: place), let address = place.trailGeometryURL,
              let url = URL(string: address), url.scheme == "https", url.host == "storage.googleapis.com",
              url.path.hasPrefix("/jeju-sai-dev-8a076-public-catalog/hallasan/"), url.pathExtension == "geojson" else { return nil }
        if let document = documents[url] { return document.geometry(for: place) }
        let task: Task<HallaTrailDocument?, Never>
        if let existing = requests[url] {
            task = existing
        } else {
            task = Task {
                let request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 15)
                guard let (data, response) = try? await URLSession.shared.data(for: request),
                      (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
                return try? JSONDecoder().decode(HallaTrailDocument.self, from: data)
            }
            requests[url] = task
        }
        let document = await task.value
        documents[url] = document
        requests[url] = nil
        return document?.geometry(for: place)
    }
}
