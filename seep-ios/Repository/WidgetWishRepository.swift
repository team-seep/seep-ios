import Foundation

import GRDB

/// 위젯용 작은 사진이 필요한 대표 사진 파일 이름 (GH-216 R-12)
struct WidgetPhotoTargets: Equatable {
    /// 이루지 않은 싶의 대표 사진
    var unfinished: Set<String> = []
    /// 이룬 싶의 대표 사진. 싶 id → 파일 이름. 위젯에 골라 둔 것만 사본을 만든다
    var finished: [String: String] = [:]
}

/// 위젯 Provider(소형·중형·잠금화면·사진)가 읽는 저장소. 앱·위젯 두 타깃에 들어간다 (GH-79 R-15).
/// Provider 가 DB 를 직접 열지 않고 앱과 같은 규칙(삭제 표시·보내준 싶 제외, GH-132 R-2)으로 읽게 한다.
protocol WidgetWishRepository {
    /// 완료하지 않은 위시 전체 (카테고리 무관)
    func fetchUnfinishedWishes() -> [Wish]

    /// 카테고리의 완료하지 않은 위시 수
    func fetchUnfinishedCount(category: Category) -> Int

    /// 지우지 않은 위시 하나. 이룬 싶·보내준 싶도 돌려준다 (GH-216 R-9)
    func fetchWish(id: String) -> Wish?

    /// DB 를 읽지 못하면 nil. 빈 값과 구분해야 멀쩡한 사본을 지우지 않는다 (GH-216 TC-19)
    func fetchPhotoTargets() -> WidgetPhotoTargets?
}

final class WidgetWishRepositoryImpl: WidgetWishRepository {
    private let database: AppDatabase?

    init(database: AppDatabase? = AppDatabase.shared) {
        self.database = database
    }

    func fetchUnfinishedWishes() -> [Wish] {
        guard let database else { return [] }
        let request = WishRecordStore.activeWishes().filter(WishRecord.Columns.isSuccess == false)
        return (try? database.writer.read { try WishRecordStore.fetchWishes(request, in: $0) }) ?? []
    }

    func fetchUnfinishedCount(category: Category) -> Int {
        guard let database else { return 0 }
        let request = WishRecordStore.activeWishes()
            .filter(WishRecord.Columns.category == category.rawValue && WishRecord.Columns.isSuccess == false)
        return (try? database.writer.read { try request.fetchCount($0) }) ?? 0
    }

    func fetchWish(id: String) -> Wish? {
        guard let database else { return nil }
        return (try? database.writer.read { try WishRecordStore.fetchWish(id: id, in: $0) }) ?? nil
    }

    func fetchPhotoTargets() -> WidgetPhotoTargets? {
        guard let database else { return nil }
        let request = WishRecordStore.activeWishes()
        guard let records = try? database.writer.read({ try request.fetchAll($0) }) else { return nil }
        return records.filter { !$0.photoFileName.isEmpty }.reduce(into: WidgetPhotoTargets()) { targets, record in
            if record.isSuccess {
                targets.finished[record.id] = record.photoFileName
            } else {
                targets.unfinished.insert(record.photoFileName)
            }
        }
    }
}
