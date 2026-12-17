/// 장소 JSON 내보내기 파일의 최상위 구조입니다.
/// 앱의 장소 목록은 `places.map{ $0.fields }`로 가져옵니다.
nonisolated struct PlaceExport: Decodable {
    let projectId: String?
    let collection: String?

    /// 파일에 기록된 전체 문서 수입니다.
    let documentCount: Int
    let places: [Document]

    /// 내보낸 문서의 식별자와 실제 장소 정보를 묶습니다.
    struct Document: Decodable {
        let documentId: String
        let fields: Place
    }
}
