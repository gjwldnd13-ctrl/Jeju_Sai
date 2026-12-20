import UIKit

extension Place {
    /// 장소 사진을 불러오기 전이나 사진이 없을 때 표시할 분류별 이미지.
    var art: String {
        switch category {
        case "restaurant", "market": return "ArtFood"
        case "cafe": return "ArtCafe"
        case "museum": return "ArtGallery"
        case "beach": return "ArtCoast"
        case "park", "walkingTrail": return "ArtForest"
        default: return "ArtTerrain"
        }
    }

    var image: UIImage? {
        switch category {
        case "lodging": return HallaExtras.tile(for: "숙박")
        case "convenienceStore": return HallaExtras.tile(for: "편의점")
        default: return UIImage(named: art)
        }
    }
}

/// 사진은 URL 단위로 한 번만 받아 같은 이미지를 사용하는 카드끼리 공유한다.
enum PlacePhoto {
    private static let root = "https://firebasestorage.googleapis.com/v0/b/jeju-sai-dev-8a076.firebasestorage.app/o/placeImages%2F"
    // 이미지 필드가 없는 이전 번들용 실사진.
    private static let legacyIDs: Set<String> = [
        "jeju-visit-cont-000000000500349", "jeju-park-88fc8d18b2a4e917", "jeju-tourist-02a77e8b1325cb6b"
    ]

    static func actualURL(_ place: Place) -> String? {
        if let url = place.imageURL, url.hasPrefix(root) { return url }
        return legacyIDs.contains(place.id) ? root + place.id + ".jpg?alt=media" : nil
    }

    // 목록에 들어올 때만 seed를 바꿔 검색·좋아요·페이지 이동 중 같은 장소의 사진을 유지한다.
    static func themeURLs(_ place: Place, seed: Int) -> [String] {
        // 광범위한 문화·자연 테마가 세부 분류에 맞는 번들 이미지를 덮지 않게 한다.
        switch place.category {
        case "museum", "park", "walkingTrail", "beach", "cafe", "lodging", "convenienceStore":
            return []
        default: break
        }
        let urls = (place.categoryImageURLs ?? []).filter { $0.hasPrefix(root + "jeju-theme-") }
        guard urls.count > 1 else { return urls }
        var hash = Hasher()
        hash.combine(seed)
        hash.combine(place.id)
        let start = Int(hash.finalize().magnitude % UInt(urls.count))
        return Array(urls[start...] + urls[..<start])
    }

    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 24 * 1024 * 1024
        return cache
    }()
    private static var downloads: [String: Task<UIImage?, Never>] = [:]

    static func load(_ address: String) async -> UIImage? {
        guard address.hasPrefix(root), let url = URL(string: address) else { return nil }
        if let cached = cache.object(forKey: address as NSString) { return cached }
        if let download = downloads[address] { return await download.value }
        let download = Task<UIImage?, Never> {
            guard let (data, response) = try? await URLSession.shared.data(from: url),
                  (response as? HTTPURLResponse)?.statusCode == 200, response.mimeType == "image/jpeg",
                  let photo = UIImage(data: data) else { return nil }
            return await photo.byPreparingForDisplay() ?? photo
        }
        downloads[address] = download
        defer { downloads[address] = nil }
        guard let photo = await download.value else { return nil }
        cache.setObject(photo, forKey: address as NSString, cost: Int(photo.size.width * photo.size.height * 4))
        return photo
    }

    @discardableResult
    static func show(_ place: Place, in view: UIImageView, seed: Int = 0,
                     actualOnly: Bool = false, onActual: (() -> Void)? = nil) -> Task<Void, Never>? {
        let actual = actualURL(place)
        let candidates = [actual].compactMap { $0 } + (actualOnly ? [] : themeURLs(place, seed: seed))
        view.image = actualOnly ? nil : place.image
        view.accessibilityLabel = actualOnly ? place.name : "분류 예시 이미지"
        guard !candidates.isEmpty else { return nil }
        return Task { [weak view] in
            for address in candidates {
                guard !Task.isCancelled, view != nil else { return }
                guard let photo = await load(address) else { continue }
                guard !Task.isCancelled else { return }
                view?.image = photo
                if address == actual {
                    view?.accessibilityLabel = place.name
                    onActual?()
                }
                return
            }
        }
    }
}
