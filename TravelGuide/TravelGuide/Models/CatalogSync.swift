import Foundation
import CryptoKit

/// 서버 공개 목록만 내려받는다. 사용자의 저장 기록은 JourneyStore에 남는다.
actor CatalogSync {
    static let shared = CatalogSync()
    private var fetching = false
    private var lastSuccess = Date.distantPast
    private let versionKey = "publicCatalogVersion.v1"

    func download() async throws -> PlaceCatalog? {
        guard !fetching, Date().timeIntervalSince(lastSuccess) >= 900 else { return nil }
        fetching = true
        defer { fetching = false }

        let url = URL(string: "https://storage.googleapis.com/jeju-sai-dev-8a076-public-catalog/places.json")!
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 45)
        let cache = PlaceCatalog.cacheURL
        // 캐시 파일이 손상되거나 사라졌으면 같은 버전도 다시 받는다.
        if let version = UserDefaults.standard.dictionary(forKey: versionKey) as? [String: String],
           let local = try? Data(contentsOf: cache), version["sha256"] == digest(local) {
            request.setValue(version["etag"], forHTTPHeaderField: "If-None-Match")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if http.statusCode == 304, request.value(forHTTPHeaderField: "If-None-Match") != nil {
            lastSuccess = Date()
            return nil
        }
        guard http.statusCode == 200, let etag = http.value(forHTTPHeaderField: "ETag"),
              let hash = http.value(forHTTPHeaderField: "x-goog-meta-sha256"),
              hash == digest(data) else { throw URLError(.cannotDecodeContentData) }

        let catalog = try PlaceCatalog(data: data, fromServer: true)
        try FileManager.default.createDirectory(at: cache.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: cache, options: .atomic)
        UserDefaults.standard.set(["etag": etag, "sha256": hash], forKey: versionKey)
        lastSuccess = Date()
        return catalog
    }

    private func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
