import Foundation

@testable import seep_ios

/// ShareWishRepository 스파이. 기본은 받은 위시를 그대로 저장 성공으로 돌려준다
final class MockShareWishRepository: ShareWishRepository {
    var addWishResult: Result<Wish, RepositoryError>?
    private(set) var addedWishes: [Wish] = []

    func addWish(_ wish: Wish) -> Result<Wish, RepositoryError> {
        addedWishes.append(wish)
        return addWishResult ?? .success(wish)
    }
}

/// MapPlaceResolving 스파이. 기본은 바로(동기) 응답하고, `holdsCompletion`이면 응답하지 않는다(찾는 중)
final class MockMapPlaceResolver: MapPlaceResolving {
    var result: WishPlace?
    var holdsCompletion = false
    private(set) var queries: [MapPlaceQuery] = []

    func resolve(_ query: MapPlaceQuery, completion: @escaping (WishPlace?) -> Void) {
        queries.append(query)
        guard !holdsCompletion else { return }
        completion(result)
    }
}

/// 메타데이터 시간 초과 예약을 붙잡아 두고 테스트가 원할 때 부른다
final class ManualScheduler {
    private(set) var delays: [TimeInterval] = []
    private var works: [() -> Void] = []

    func schedule(_ delay: TimeInterval, _ work: @escaping () -> Void) {
        delays.append(delay)
        works.append(work)
    }

    func fireAll() {
        let pending = works
        works = []
        pending.forEach { $0() }
    }
}
