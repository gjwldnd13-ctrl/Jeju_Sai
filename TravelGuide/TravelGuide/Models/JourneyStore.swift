import CoreData
import Foundation

/// 번들의 장소 원본은 복제하지 않고, 사용자가 고른 순서와 장소 ID만 기기에 저장한다.
final class JourneyStore {
    static let shared = JourneyStore()
    enum Kind: String { case favorite, itinerary, course, rainyLiked, rainyDisliked }

    private let container = NSPersistentContainer(name: "Journey")
    private var context: NSManagedObjectContext { container.viewContext }
    private(set) var errorMessage: String?
    private var items: [Kind: [NSManagedObject]] = [:]

    private init() {
        container.persistentStoreDescriptions.first?.shouldAddStoreAsynchronously = false
        container.loadPersistentStores { _, error in
            if let error { self.handle(error) }
        }
        guard errorMessage == nil else { return }
        do {
            let request = NSFetchRequest<NSManagedObject>(entityName: "SavedItem")
            request.sortDescriptors = [NSSortDescriptor(key: "position", ascending: true)]
            for item in try context.fetch(request) {
                if let raw = item.value(forKey: "kind") as? String, let kind = Kind(rawValue: raw) {
                    items[kind, default: []].append(item)
                }
            }
            try migrateSelections()
        } catch {
            items.removeAll()
            handle(error)
        }
    }

    private func handle(_ error: Error) {
        context.rollback()
        errorMessage = "저장 데이터를 처리하지 못했어요. 앱을 다시 열어 주세요."
        print("JourneyStore:", error)
    }

    func ids(_ kind: Kind) -> [String] {
        items[kind, default: []].compactMap { $0.value(forKey: "itemID") as? String }
            .filter { PlaceCatalog.shared.byID[$0] != nil }
    }

    private func rainyVoteItem(_ kind: Kind, id: String) -> NSManagedObject? {
        items[kind]?.first { $0.value(forKey: "itemID") as? String == id }
    }

    func rainyVote(for id: String) -> Bool? {
        if rainyVoteItem(.rainyLiked, id: id) != nil { return true }
        if rainyVoteItem(.rainyDisliked, id: id) != nil { return false }
        return nil
    }

    func recordRainyVote(_ liked: Bool, for id: String) {
        guard errorMessage == nil, rainyVote(for: id) != liked else { return }
        let kind: Kind = liked ? .rainyLiked : .rainyDisliked
        let previous: Kind = liked ? .rainyDisliked : .rainyLiked
        let oldItem = rainyVoteItem(previous, id: id)
        do {
            if let oldItem { context.delete(oldItem) }
            let item = try insert(kind, id: id)
            try context.save()
            if let oldItem { items[previous]?.removeAll { $0 === oldItem } }
            items[kind, default: []].append(item)
        } catch { handle(error) }
    }

    private func isAvailable(_ course: SavedCourse) -> Bool {
        if let halla = course.halla {
            return CatalogHallaData().course(halla.courseID) != nil
        }
        return !course.ids.isEmpty && course.ids.allSatisfy { PlaceCatalog.shared.byID[$0] != nil }
    }

    var courses: [SavedCourse] {
        items[.course, default: []].compactMap { item in
            guard let data = item.value(forKey: "course") as? Data,
                  let course = try? JSONDecoder().decode(SavedCourse.self, from: data),
                  course.halla != nil || !course.ids.isEmpty else { return nil }
            return course
        }
    }

    private func insert(_ kind: Kind, id: String, course: SavedCourse? = nil) throws -> NSManagedObject {
        let item = NSEntityDescription.insertNewObject(forEntityName: "SavedItem", into: context)
        let last = items[kind]?.last?.value(forKey: "position") as? Int64 ?? 0
        item.setValue(last + 1, forKey: "position")
        item.setValue(kind.rawValue, forKey: "kind")
        item.setValue(id, forKey: "itemID")
        if let course { item.setValue(try JSONEncoder().encode(course), forKey: "course") }
        return item
    }

    func toggle(_ kind: Kind, id: String, course: SavedCourse? = nil) {
        guard errorMessage == nil else { return }
        do {
            if let index = items[kind]?.firstIndex(where: { $0.value(forKey: "itemID") as? String == id }),
               let item = items[kind]?[index] {
                context.delete(item)
                try context.save()
                items[kind]?.remove(at: index)
            } else {
                if kind == .course {
                    guard let course, course.key == id else { return }
                    saveCourse(course)
                    return
                }
                let item = try insert(kind, id: id, course: course)
                try context.save()
                items[kind, default: []].append(item)
            }
        } catch { handle(error) }
    }

    static let courseLimit = 30

    // 코스 ID와 경유지 구성을 분리해 순서 변경 및 복제 후에도 원본을 식별한다.
    @discardableResult
    func saveCourse(_ course: SavedCourse, replacing oldest: SavedCourse? = nil, restoring: Bool = false) -> Bool {
        guard errorMessage == nil else { return false }
        // 한라산은 산행 전과 하산 후를 합쳐 한 코스 안에서만 중복을 검사한다.
        let stopIDs = course.halla.map { $0.before + $0.after } ?? course.ids
        guard Set(stopIDs).count == stopIDs.count else { return false }
        // 삭제 복원과 이름 변경은 카탈로그에서 사라진 장소의 ID까지 보존한다.
        if !isAvailable(course) {
            guard !course.ids.isEmpty, course.halla == nil,
                  restoring || courses.contains(where: { $0.key == course.key && $0.matchesRoute(course) }) else { return false }
        }
        var list = items[.course, default: []]
        do {
            let payload = try JSONEncoder().encode(course)
            if let item = list.first(where: { $0.value(forKey: "itemID") as? String == course.key }) {
                item.setValue(payload, forKey: "course")
            } else {
                if list.count >= Self.courseLimit {
                    guard let oldest, let index = list.firstIndex(where: {
                        $0.value(forKey: "itemID") as? String == oldest.key
                    }) else { return false }
                    context.delete(list.remove(at: index))
                }
                list.append(try insert(.course, id: course.key, course: course))
            }
            try context.save()
            items[.course] = list
            return true
        } catch {
            handle(error)
            return false
        }
    }

    func removeCourse(_ course: SavedCourse) {
        guard courses.contains(where: { $0.key == course.key }) else { return }
        toggle(.course, id: course.key, course: course)
    }

    func clear() {
        guard errorMessage == nil else { return }
        for list in items.values { list.forEach(context.delete) }
        do {
            try context.save()
            items.removeAll()
        } catch { handle(error) }
    }

    /// 이전 시연 ID를 무관한 실제 장소로 바꾸지 않는다. 실제 ID와 일치하는 기록만 가져온다.
    private func migrateSelections() throws {
        let defaults = UserDefaults.standard
        let flag = "journey.didImportSelections"
        guard !defaults.bool(forKey: flag), !PlaceCatalog.shared.places.isEmpty else { return }
        for (kind, key) in [(Kind.favorite, "jejusai-favorite-places"), (.itinerary, "jejusai-itinerary")] {
            var seen = Set(ids(kind))
            for place in PlaceCatalog.shared.resolve(defaults.stringArray(forKey: key) ?? []) where seen.insert(place.id).inserted {
                let item = try insert(kind, id: place.id)
                items[kind, default: []].append(item)
            }
        }
        if let data = defaults.data(forKey: "jejusai-saved-courses"),
           let previous = try? JSONDecoder().decode([SavedCourse].self, from: data) {
            var seen = Set(courses.map(\.key))
            for course in previous
                where isAvailable(course) && seen.insert(course.key).inserted {
                let item = try insert(.course, id: course.key, course: course)
                items[.course, default: []].append(item)
            }
        }
        try context.save()
        defaults.set(true, forKey: flag)
    }
}
