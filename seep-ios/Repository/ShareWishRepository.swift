import Foundation

import GRDB

/// 공유 확장 "싶에 담기"(GH-130)가 쓰는 저장소. 앱·공유 확장 두 타깃에 들어간다.
/// `WishRepository`는 앱 화면 타입(정렬·활동·챌린지 등)에 묶여 확장에 넣지 않고, 위젯처럼 필요한 쓰기만 따로 둔다 (R-9, R3).
/// App Group DB 에 쓰면 `wish` 아웃박스 트리거가 잡아, 로그인 사용자는 앱의 다음 동기화 때 서버에 올라간다
protocol ShareWishRepository {
    /// 새 위시를 그 카테고리 맨 위에 저장하고, 저장된 위시를 돌려준다. 앱 작성 저장(`WishRepository.addWish`)과 같은 규칙
    func addWish(_ wish: Wish) -> Result<Wish, RepositoryError>
}

final class ShareWishRepositoryImpl: ShareWishRepository {
    private let database: AppDatabase?
    private let store: WidgetCheckStore
    private let now: () -> Date

    init(
        database: AppDatabase? = AppDatabase.shared,
        store: WidgetCheckStore = .shared,
        now: @escaping () -> Date = Date.init
    ) {
        self.database = database
        self.store = store
        self.now = now
    }

    func addWish(_ wish: Wish) -> Result<Wish, RepositoryError> {
        guard let database else { return .failure(.noDatabase) }
        let now = now()
        do {
            let saved = try database.writer.write { db in
                var wish = wish
                wish.manualOrder = try WishRecordStore.topManualOrder(category: wish.category.rawValue, in: db)
                try WishRecordStore.insert(wish, now: now, in: db)
                guard let saved = try WishRecordStore.fetchWish(id: wish.id, in: db) else {
                    throw WishRecordStore.StoreError.targetNotFound
                }
                return saved
            }
            // 앱이 켜져 있던 채로 돌아와도 홈이 새 위시를 다시 읽게 표시한다 (R-7)
            store.recordShareExtensionWrite(at: now)
            return .success(saved)
        } catch {
            return .failure(RepositoryError(error))
        }
    }
}
