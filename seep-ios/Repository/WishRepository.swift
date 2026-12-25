// swiftlint:disable file_length - 위시 저장소 프로토콜과 GRDB 구현(R3 DB 접근 지점)을 한 파일에 둔다. 조회·쓰기 메서드가 기능마다 하나씩 늘어난다
import Foundation

import GRDB

protocol WishRepository: WishLetGoRepository {
    func fetchWishes(category: Category, sort: HomeSortOrder, isOnlyFinished: Bool) -> [Wish]
    
    func fetchNotFinishCount(category: Category) -> Int

    /// 카테고리·완료 여부와 무관하게 살아 있고 보내지 않은 위시 전체. 싶 달력용 (GH-207 R-3)
    func fetchActiveWishes() -> [Wish]

    /// 카테고리와 상관없이 아직 못 이룬(보내준 싶 제외) 위시. 못 읽으면 "없음"과 구분하도록 nil (GH-211)
    func fetchUnfinishedWishes() -> [Wish]?
    
    /// 완료한다. 지난 완료가 남긴 이룬 날 사진 이름은 지운다(파일은 부르는 쪽이 지운다, GH-153)
    func finishWish(wish: Wish) -> Result<Wish, RepositoryError>
    
    func deleteWish(id: String)

    /// 여러 위시를 한 트랜잭션으로 삭제 표시한다. 하나라도 실패하면 아무것도 지우지 않는다 (GH-86 R-4)
    func deleteWishes(ids: [String]) -> Result<Void, RepositoryError>
    
    /// 단계의 완료 여부를 뒤집고, 갱신된 단계 목록(order 오름차순)을 돌려준다. 상세 화면 체크/해제용.
    func toggleStep(wishId: String, stepId: String) -> Result<[WishStep], RepositoryError>
    
    /// 모은 돈 기록을 추가하고, 갱신된 기록 목록(최신순)을 돌려준다 (GH-16 R-4).
    func addSaving(wishId: String, amount: Int) -> Result<[WishSaving], RepositoryError>
    
    /// 모은 돈 기록을 지우고, 갱신된 기록 목록(최신순)을 돌려준다 (GH-16 R-5).
    func deleteSaving(wishId: String, savingId: String) -> Result<[WishSaving], RepositoryError>
    
    /// 일지 한 줄을 남기고, 갱신된 일지 목록(최신순)을 돌려준다. 손댄 것으로 보고 잠든 위시 판정 기준도 갱신한다 (GH-95 R-2, R-6).
    func addJournal(wishId: String, text: String) -> Result<[WishJournal], RepositoryError>

    /// 일지 한 줄에 삭제 표시를 하고, 갱신된 일지 목록(최신순)을 돌려준다 (GH-95 R-2, R-7).
    func deleteJournal(wishId: String, journalId: String) -> Result<[WishJournal], RepositoryError>

    /// 완료 소감과 기대 비교를 함께 저장하고, 반영된 위시를 돌려준다 (GH-25 R-3, GH-139 R-3).
    /// `feeling`이 nil 이면 기대 비교 기록 없음으로 저장한다
    func updateFinishNote(wishId: String, note: String, feeling: FinishFeeling?) -> Result<Wish, RepositoryError>
    
    /// 세 카테고리 전체에서 제목·메모·해시태그에 검색어가 들어간 위시를 돌려준다. 정렬·묶음은 화면이 정한다 (GH-32 R-3).
    func searchWishes(keyword: String) -> [Wish]
    
    /// 살아 있는 위시에 붙은 직접 입력 태그(기본 태그 제외), 최근에 쓴 것부터. 태그 시트 추천용 (GH-136 R-2)
    func fetchRecentCustomTags() -> [String]

    /// 살아 있는 위시에 붙은 함께할 사람, 최근에 쓴 사람부터. "누구랑" 시트 "전에 적은 사람"용 (GH-122 R-3)
    func fetchRecentCompanions() -> [WishCompanion]

    /// 그 사람(`personId`, 같은 이름의 다른 id 포함)이 붙은 살아 있는 위시, 세 카테고리 전부. 사람별 모아보기용 (GH-122 R-5).
    /// `name`을 주면 그 id 의 줄이 모두 대표 id 로 합쳐진 뒤에도 이름으로 찾는다
    func fetchCompanionWishes(personId: String, name: String?) -> [Wish]

    /// 카테고리와 무관하게 `finishDate`가 [from, to) 안인 완료 위시를 돌려준다 (GH-34 R-3).
    func fetchFinishedWishes(from: Date, to: Date) -> [Wish]
    
    /// 카테고리와 무관하게 완료한 위시 전체. 배지 계산용 (GH-35 R-3)
    func fetchAllFinishedWishes() -> [Wish]

    /// 카테고리·완료 여부와 무관하게 `createdAt`이 [from, to) 안인 살아 있는 위시, 먼저 담은 순. 새해 챌린지 진행도용 (GH-166)
    func fetchWishesCreated(from: Date, to: Date) -> [Wish]

    /// 새해 챌린지에 담긴 살아 있는 위시, 먼저 담은 순 (GH-178 R-11). [from, to) 안에 만든 위시(뺀 것 제외) + 가져온 위시.
    /// 가져온 위시는 가져온 시각에 담은 것으로 센다
    func fetchChallengeWishes(challengeId: String, from: Date, to: Date) -> [Wish]

    /// 위시들을 새해 챌린지에 넣거나(`added`) 뺀다(`removed`). 한 트랜잭션, 하나라도 실패하면 아무것도 바꾸지 않는다 (GH-178 R-11, R-12)
    func updateChallengeMembership(wishIds: [String], challengeId: String, state: WishChallengeMembership.State) -> Result<Void, RepositoryError>
    
    /// [from, to) 안에 싶에 다가간 행동(담음·단계 체크·모은 돈·일지·이룸). 이룬 싶 탭 잔디용 (GH-146 R-2)
    func fetchActivities(from: Date, to: Date) -> [WishActivity]

    /// 홈 맨 위 고정/해제. 고정이면 지금 시각을 pinnedAt 에 넣고, 해제면 nil 로 비운다 (GH-33 R-8)
    func updatePin(wishId: String, isPinned: Bool) -> Result<Wish, RepositoryError>
    
    /// "여전히 하고 싶어요"로 점검 시각(lastCheckedAt)을 지금으로 저장하고, 반영된 위시를 돌려준다 (GH-30 R-7, R-10).
    func markChecked(wishId: String) -> Result<Wish, RepositoryError>

    /// '시작했어요'(지금 시각) / 되돌리기(nil). 단계·저금 등 다른 값은 건드리지 않는다 (GH-143 R-1)
    func updateStarted(wishId: String, isStarted: Bool) -> Result<Wish, RepositoryError>

    /// 적금 계획을 저장(nil 이면 지우기)하고, 반영된 위시를 돌려준다. 모은 돈 기록은 건드리지 않는다 (GH-121 R-2, R-8)
    func updateSavingPlan(wishId: String, plan: SavingPlan?) -> Result<Wish, RepositoryError>
    
    /// 장소를 저장(nil 이면 지우기)하고, 장소가 반영된 위시를 돌려준다 (GH-31 R-4).
    func updatePlace(wishId: String, place: WishPlace?) -> Result<Wish, RepositoryError>

    /// 역지오코딩으로 알아낸 지역 이름을 저장한다 (GH-170 R-6). 그사이 지워졌거나 장소가 빠지거나 바뀐 위시는 건너뛴다
    func updatePlaceRegions(_ updates: [PlaceRegionUpdate]) -> Result<Void, RepositoryError>

    /// 기한을 바꾸고 반영된 위시를 돌려준다. 상세의 "다음 기간으로 미루기"·"기한 없애기" (GH-118 R-6, R-7).
    /// 기한을 없애면(`endDate` nil) 알림도 같이 지운다 — 알림은 날짜가 있어야 한다(작성 문서와 같은 규칙)
    func updateDeadline(wishId: String, endDate: Date?, kind: DeadlineKind) -> Result<Wish, RepositoryError>
    /// "근처에 가면 알려줘요" 켬/끔 (GH-126 R-1)
    func updateNearbyAlert(wishId: String, isOn: Bool) -> Result<Wish, RepositoryError>

    /// 근처 알림을 켠 살아 있고 못 이룬 위시. 개수 제한·다시 걸기에 쓴다 (GH-126 R-5, R-6)
    func fetchNearbyAlertWishes() -> [Wish]
    
    /// 사진 파일 이름들을 순서대로 저장하고(맨 앞이 대표, 비면 사진 없음), 반영된 위시를 돌려준다 (GH-36 R-9, GH-206 R-3).
    func updatePhotos(wishId: String, fileNames: [String]) -> Result<Wish, RepositoryError>

    /// 이룬 날 사진 파일 이름을 저장하고(빈 값이면 없음), 반영된 위시를 돌려준다. 위시 사진은 건드리지 않는다 (GH-153 R-2)
    func updateFinishPhoto(wishId: String, fileName: String) -> Result<Wish, RepositoryError>
    
    /// id 로 위시 하나를 읽는다. 없으면(지워졌으면) nil. 잠금화면 위젯 링크로 상세를 열 때 쓴다 (GH-47 R-14)
    func fetchWish(id: String) -> Wish?

    /// 위시가 이어진 싶(앞·다음)을 읽는다. 지금 위시가 없으면(지워졌으면) nil (GH-84 R-4, R-6, R-7)
    func fetchWishChain(wishId: String) -> WishChain?

    /// 작성 폼에서 만든 위시를 저장하고, 저장된 위시를 돌려준다 (GH-64 P2)
    func addWish(_ wish: Wish) -> Result<Wish, RepositoryError>

    /// 여러 위시를 한 트랜잭션으로 저장하고, 저장된 위시를 넘긴 순서대로 돌려준다. 하나라도 실패하면 아무것도 저장하지 않는다.
    /// 카테고리마다 넘긴 순서대로 맨 위부터 놓이게 "내가 정한 순서" 값을 매긴다 (GH-183 R-5)
    func addWishes(_ wishes: [Wish]) -> Result<[Wish], RepositoryError>

    /// 수정 폼에서 바꾼 값을 저장한다. 바꾸는 필드는 예전 작성 서비스(GH-64 P2에서 삭제)와 같다
    /// (모은 돈 기록·장소·완료 상태는 건드리지 않는다) (GH-64 P2). 사진·편지는 수정 문서 블록 값으로 저장한다 (GH-61 R-11)
    func updateWish(_ wish: Wish) -> Result<Wish, RepositoryError>

    /// 수정 문서를 저장한다. `original`은 문서를 열 때의 위시다. 같이 이루는 싶이면 그사이 상대가 고친 것을 옛 값으로 덮지 않는다 (GH-201)
    func updateWish(_ wish: Wish, original: Wish) -> Result<Wish, RepositoryError>

    /// 가고·하고 위시의 목표 금액을 예산 항목 합계로 맞추고 반영된 위시를 돌려준다. 맞출 게 없으면 그대로 돌려준다 (GH-181 R-11)
    func alignBudgetTarget(wishId: String) -> Result<Wish, RepositoryError>
    
    /// 완료를 취소하고(완료일·소감·기대 비교·이룬 날 사진 이름도 지운다 GH-139, GH-153 R-9), 반영된 위시를 돌려준다. 사진 파일은 부르는 쪽이 지운다. 상세 ⋯ "완료 취소하기" (GH-64 TC-605, GH-25 R-6)
    func cancelFinish(wishId: String) -> Result<Wish, RepositoryError>

    /// "내가 정한 순서"에서 위시를 옮긴다. `orderedIds`는 옮긴 뒤 화면의 순서(고정 위시 제외).
    /// 보통은 앞뒤 값의 중간값으로 옮긴 위시 1건만 바꾸고, 간격이 너무 좁으면 그 목록을 1, 2, 3 … 으로 다시 매긴다 (GH-73 R-7)
    func moveWish(wishId: String, orderedIds: [String]) -> Result<Void, RepositoryError>

    /// DB 가 바뀔 때마다(어느 화면이 썼든) 메인 스레드에서 알린다. 돌려받은 값을 버리거나 `cancel()`하면 멈춘다.
    /// 아이패드에서 목록과 상세가 함께 보일 때 상세에서 바꾼 내용을 목록에 반영한다 (GH-99 TC-4)
    func observeChanges(_ onChange: @escaping () -> Void) -> WishChangeObservation?

    /// 로그아웃·계정 삭제에서 "이 기기에서 싶 지우기" (GH-93 R-28, R-29).
    /// 삭제 표시가 아니라 줄을 지운다(동기화로 서버에 지움이 퍼지지 않게). 지우기 전 살아 있던 위시를 돌려줘 알림·사진을 정리하게 한다
    func eraseAllLocalWishes() -> Result<[Wish], RepositoryError>
}

extension WishRepository {
    func fetchCompanionWishes(personId: String) -> [Wish] {
        fetchCompanionWishes(personId: personId, name: nil)
    }
}

/// `observeChanges` 구독. GRDB 타입을 화면 쪽에 드러내지 않으려고 감싼다
protocol WishChangeObservation: AnyObject {
    func cancel()
}

extension AnyDatabaseCancellable: WishChangeObservation {}

final class WishRepositoryImpl: WishRepository {
    private let database: AppDatabase?
    private let now: () -> Date

    init(database: AppDatabase? = AppDatabase.shared, now: @escaping () -> Date = Date.init) {
        self.database = database
        self.now = now
    }

    func fetchActivities(from: Date, to: Date) -> [WishActivity] {
        read { try WishActivityQuery.fetch(from: from, to: to, in: $0) } ?? []
    }

    func observeChanges(_ onChange: @escaping () -> Void) -> WishChangeObservation? {
        guard let database else { return nil }
        let observation = DatabaseRegionObservation(tracking: .fullDatabase)
        return observation.start(
            in: database.writer,
            onError: { _ in },
            onChange: { _ in DispatchQueue.main.async(execute: onChange) }
        )
    }

    func fetchWishes(category: Category, sort: HomeSortOrder, isOnlyFinished: Bool) -> [Wish] {
        var request = WishRecordStore.activeWishes().filter(WishRecord.Columns.category == category.rawValue)
        if isOnlyFinished {
            request = request.filter(WishRecord.Columns.isSuccess == true)
        }
        return sort.sorted(read { try WishRecordStore.fetchWishes(request, in: $0) } ?? [])
    }

    func fetchNotFinishCount(category: Category) -> Int {
        let request = WishRecordStore.activeWishes()
            .filter(WishRecord.Columns.category == category.rawValue && WishRecord.Columns.isSuccess == false)
        return read { try request.fetchCount($0) } ?? 0
    }

    func finishWish(wish: Wish) -> Result<Wish, RepositoryError> {
        let finishDate = DateUtils.now()
        return write { db, now in
            try WishRecordStore.updateWish(id: wish.id, now: now, in: db) { record in
                record.isSuccess = true
                record.finishDate = finishDate
                // 완료하면 고정을 푼다. 완료를 취소해도 돌아오지 않는다 (GH-33 R-6)
                record.pinnedAt = nil
                // 기대 비교는 이번 완료에 대한 답이다. v13 전 앱이 완료를 취소하면 merge 쓰기가 이 필드를 남겨
                // 옛 답이 돌아올 수 있어 완료할 때마다 비운다 (GH-139 R-9)
                record.finishFeeling = ""
                // 이룬 곳 근처 알림은 끈다. 완료를 취소해도 돌아오지 않는다 (GH-126 R-7)
                record.nearbyAlertOn = false
                // 안 이룬 싶의 이룬 날 사진 이름은 지난 완료의 것이다(구버전 기기의 완료 취소가 남긴 값). 새 완료에 이어 붙이지 않는다 (GH-153 R-9)
                record.finishPhotoFileName = ""
            }
            try SharedWishStore.markFinished(wishId: wish.id, now: now, in: db)
            var finishedWish = wish
            finishedWish.isSuccess = true
            finishedWish.finishDate = finishDate
            finishedWish.pinnedAt = nil
            finishedWish.finishFeeling = nil
            finishedWish.nearbyAlertOn = false
            finishedWish.finishPhotoFileName = ""
            return finishedWish
        }
    }

    func deleteWish(id: String) {
        // 줄을 지우지 않고 삭제 표시만 남긴다. 프로토콜이 결과를 돌려주지 않아 실패하면 위시가 목록에 남는다 (GH-79 R-5)
        _ = write { db, now in
            try WishRecordStore.softDeleteWish(id: id, now: now, in: db)
        }
    }

    func deleteWishes(ids: [String]) -> Result<Void, RepositoryError> {
        return write { db, now in
            for id in ids {
                try WishRecordStore.softDeleteWish(id: id, now: now, in: db)
            }
        }
    }

    func eraseAllLocalWishes() -> Result<[Wish], RepositoryError> {
        return write { db, _ in
            let wishes = try WishRecordStore.fetchWishes(WishRecordStore.aliveWishes(), in: db)
            // 일지·태그·함께할 사람·예산 항목은 외래키가 없어 따로 지운다. 단계·저금·알림은 CASCADE
            try WishJournalRecord.deleteAll(db)
            try WishTagRecord.deleteAll(db)
            try WishCompanionRecord.deleteAll(db)
            try WishBudgetItemRecord.deleteAll(db)
            try SharedWishStore.eraseAll(in: db)
            try WishRecord.deleteAll(db)
            return wishes
        }
    }

    func toggleStep(wishId: String, stepId: String) -> Result<[WishStep], RepositoryError> {
        return write { db, now in
            try WishRecordStore.updateStepDone(wishId: wishId, stepId: stepId, now: now, in: db) { !$0 }
            return try Self.fetchExisting(id: wishId, in: db).steps
        }
    }

    func addSaving(wishId: String, amount: Int) -> Result<[WishSaving], RepositoryError> {
        return write { db, now in
            try WishRecordStore.updateWish(id: wishId, now: now, in: db) { _ in }
            let saving = WishSaving(amount: amount, createdAt: DateUtils.now())
            try WishSavingRecord(saving: saving, wishId: wishId, updatedAt: now).insert(db)
            return try Self.savings(wishId: wishId, in: db)
        }
    }

    func deleteSaving(wishId: String, savingId: String) -> Result<[WishSaving], RepositoryError> {
        return write { db, now in
            try WishRecordStore.updateWish(id: wishId, now: now, in: db) { _ in }
            if var saving = try WishRecordStore.aliveSavings(wishId: wishId, in: db).first(where: { $0.id == savingId }) {
                saving.deletedAt = now
                saving.updatedAt = now
                try saving.update(db)
            }
            return try Self.savings(wishId: wishId, in: db)
        }
    }

    func addJournal(wishId: String, text: String) -> Result<[WishJournal], RepositoryError> {
        return write { db, now in
            try WishRecordStore.updateWish(id: wishId, now: now, in: db) { $0.lastCheckedAt = now }
            let journal = WishJournal(text: text, createdAt: now)
            try WishJournalRecord(journal: journal, wishId: wishId, updatedAt: now).insert(db)
            return try Self.journals(wishId: wishId, in: db)
        }
    }

    func deleteJournal(wishId: String, journalId: String) -> Result<[WishJournal], RepositoryError> {
        return write { db, now in
            try WishRecordStore.updateWish(id: wishId, now: now, in: db) { _ in }
            if var journal = try WishRecordStore.aliveJournals(wishId: wishId, in: db).first(where: { $0.id == journalId }) {
                journal.deletedAt = now
                journal.updatedAt = now
                try journal.update(db)
            }
            return try Self.journals(wishId: wishId, in: db)
        }
    }

    func updateFinishNote(wishId: String, note: String, feeling: FinishFeeling?) -> Result<Wish, RepositoryError> {
        return updateAndFetch(wishId: wishId) { record in
            record.finishNote = note
            record.finishFeeling = feeling?.rawValue ?? ""
        }
    }

    func searchWishes(keyword: String) -> [Wish] {
        guard let keyword = WishSearchMatcher.normalize(keyword) else { return [] }
        // 해시태그 표시 이름(예: trip → 여행)까지 봐야 해서 SQL 대신 도메인 모델에서 거른다
        return (read { try WishRecordStore.fetchWishes(WishRecordStore.activeWishes(), in: $0) } ?? [])
            .filter { WishSearchMatcher.matches(wish: $0, keyword: keyword) }
    }

    func fetchRecentCustomTags() -> [String] {
        let names = read { db in try WishRecordStore.recentTagNames(in: db) } ?? []
        return names.filter { HashtagType(rawValue: $0) == nil }
    }

    func fetchRecentCompanions() -> [WishCompanion] {
        read { try WishRecordStore.recentCompanions(in: $0) } ?? []
    }

    func fetchCompanionWishes(personId: String, name: String?) -> [Wish] {
        read { db in
            let ids = try WishRecordStore.wishIds(personId: personId, name: name, in: db)
            return try WishRecordStore.fetchWishes(WishRecordStore.activeWishes().filter(ids.contains(WishRecord.Columns.id)), in: db)
        } ?? []
    }

    func fetchFinishedWishes(from: Date, to: Date) -> [Wish] {
        return fetchAllFinishedWishes().filter { wish in
            guard let finishDate = wish.finishDate else { return false }
            return finishDate >= from && finishDate < to
        }
    }

    func fetchWishesCreated(from: Date, to: Date) -> [Wish] {
        let wishes = read { try WishRecordStore.fetchWishes(WishRecordStore.activeWishes(), in: $0) } ?? []
        return wishes
            .filter { $0.createdAt >= from && $0.createdAt < to }
            .sorted { $0.createdAt < $1.createdAt }
    }

    func fetchChallengeWishes(challengeId: String, from: Date, to: Date) -> [Wish] {
        let wishes = read { try WishRecordStore.fetchWishes(WishRecordStore.activeWishes(), in: $0) } ?? []
        return wishes
            .compactMap { wish in wish.challengeJoinedAt(challengeId: challengeId, from: from, to: to).map { (wish, $0) } }
            // 같은 때 가져온 위시끼리는 만든 순으로 가른다(정렬이 안정적이지 않아 순서가 흔들리지 않게)
            .sorted { ($0.1, $0.0.createdAt, $0.0.id) < ($1.1, $1.0.createdAt, $1.0.id) }
            .map(\.0)
    }

    func updateChallengeMembership(wishIds: [String], challengeId: String, state: WishChallengeMembership.State) -> Result<Void, RepositoryError> {
        return write { db, now in
            for id in wishIds {
                // updatedAt 이 바뀌어 wish 아웃박스 트리거가 로그인 사용자의 Firestore 위시 문서에도 올린다
                try WishRecordStore.updateWish(id: id, now: now, in: db) { record in
                    record.challengeId = challengeId
                    record.challengeState = state.rawValue
                    record.challengeChangedAt = now
                }
            }
        }
    }

    func fetchAllFinishedWishes() -> [Wish] {
        let request = WishRecordStore.activeWishes().filter(WishRecord.Columns.isSuccess == true)
        return read { try WishRecordStore.fetchWishes(request, in: $0) } ?? []
    }

    func updatePin(wishId: String, isPinned: Bool) -> Result<Wish, RepositoryError> {
        // 고정끼리 순서를 가르므로 시각까지 남긴다 (DateUtils.now()는 자정으로 잘라 쓰지 않는다)
        let pinnedAt = isPinned ? now() : nil
        return updateAndFetch(wishId: wishId) { $0.pinnedAt = pinnedAt }
    }

    func markChecked(wishId: String) -> Result<Wish, RepositoryError> {
        let checkedAt = now()
        return updateAndFetch(wishId: wishId) { $0.lastCheckedAt = checkedAt }
    }

    func updateStarted(wishId: String, isStarted: Bool) -> Result<Wish, RepositoryError> {
        // "n일째"는 달력 날짜로 세지만, 시작한 순간을 남겨 둔다 (DateUtils.now()는 자정으로 잘라 쓰지 않는다)
        let now = now()
        return updateAndFetch(wishId: wishId) { record in
            if isStarted {
                // 화면이 들고 있던 값이 오래돼(다른 기기에서 먼저 시작해 동기화됨) 다시 불려도 처음 시작한 날을 지킨다
                if record.startedAt == nil { record.startedAt = now }
            } else {
                record.startedAt = nil
            }
        }
    }

    func updateSavingPlan(wishId: String, plan: SavingPlan?) -> Result<Wish, RepositoryError> {
        return updateAndFetch(wishId: wishId) { record in
            record.savingPlanCycle = plan?.cycle.rawValue ?? ""
            record.savingPlanDay = plan?.day ?? 0
            record.savingPlanAmount = plan?.amount ?? 0
        }
    }

    func updatePlace(wishId: String, place: WishPlace?) -> Result<Wish, RepositoryError> {
        return updateAndFetch(wishId: wishId) { record in
            record.placeName = place?.name ?? ""
            record.placeAddress = place?.address ?? ""
            record.latitude = place?.latitude ?? 0
            record.longitude = place?.longitude ?? 0
            // 장소를 바꾸면 새 장소의 지역, 지우면 빈 값 (GH-170 R-2)
            record.placeRegion = place?.region ?? ""
            // 장소를 지우면 근처 알림도 끈다 (GH-126 R-7)
            if place == nil { record.nearbyAlertOn = false }
        }
    }

    func updatePlaceRegions(_ updates: [PlaceRegionUpdate]) -> Result<Void, RepositoryError> {
        return write { db, now in
            for update in updates {
                // 역지오코딩을 기다리는 사이 지워졌거나, 장소가 빠지거나 다른 곳으로 바뀌었거나, 지역이 생겼으면(새 장소·다른 기기) 건너뛴다
                guard let record = try WishRecordStore.aliveWishes().filter(WishRecord.Columns.id == update.wishId).fetchOne(db),
                      !record.placeName.isEmpty, record.placeRegion.isEmpty,
                      record.latitude == update.latitude, record.longitude == update.longitude else { continue }
                // updatedAt 이 바뀌어 wish 아웃박스 트리거가 로그인 사용자의 Firestore 위시 문서에도 올린다 (TC-11)
                try WishRecordStore.updateWish(id: update.wishId, now: now, in: db) { $0.placeRegion = update.region }
            }
        }
    }

    func updateDeadline(wishId: String, endDate: Date?, kind: DeadlineKind) -> Result<Wish, RepositoryError> {
        return write { db, now in
            try WishRecordStore.updateWish(id: wishId, now: now, in: db) { record in
                record.date = endDate
                record.deadlineKind = endDate == nil ? DeadlineKind.date.rawValue : kind.rawValue
            }
            try SharedWishStore.copyContent(fromWish: wishId, now: now, in: db)
            if endDate == nil {
                try WishRecordStore.replaceNotifications(wishId: wishId, with: [], now: now, in: db)
            }
            return try Self.fetchExisting(id: wishId, in: db)
        }
    }

    func updateNearbyAlert(wishId: String, isOn: Bool) -> Result<Wish, RepositoryError> {
        return updateAndFetch(wishId: wishId) { record in
            // 권한 팝업을 기다리는 사이 위젯·동기화로 이뤘거나 장소가 빠졌으면 켜지 않는다 (R-2, R-7). 끄기는 언제나 된다
            let canTurnOn = !record.isSuccess && record.category == Category.wantToGo.rawValue && !record.placeName.isEmpty
            record.nearbyAlertOn = isOn && canTurnOn
        }
    }

    func fetchNearbyAlertWishes() -> [Wish] {
        let request = WishRecordStore.activeWishes()
            .filter(WishRecord.Columns.nearbyAlertOn == true && WishRecord.Columns.isSuccess == false)
        return read { try WishRecordStore.fetchWishes(request, in: $0) } ?? []
    }

    func updatePhotos(wishId: String, fileNames: [String]) -> Result<Wish, RepositoryError> {
        return updateAndFetch(wishId: wishId) { record in
            record.photoFileName = fileNames.first ?? ""
            record.morePhotoFileNames = WishPhotoNames.stored(Array(fileNames.dropFirst()))
        }
    }

    func updateFinishPhoto(wishId: String, fileName: String) -> Result<Wish, RepositoryError> {
        return updateAndFetch(wishId: wishId) { $0.finishPhotoFileName = fileName }
    }

    func fetchWish(id: String) -> Wish? {
        return read { try WishRecordStore.fetchWish(id: id, in: $0) } ?? nil
    }

    func fetchWishChain(wishId: String) -> WishChain? {
        // 삭제한 위시를 건너뛰어 잇기 위해 지운 줄까지 읽는다. id·앞 위시 id 만 쓰므로 표가 커도 가볍다
        return read { db in
            WishChain(records: try WishRecord.fetchAll(db), currentId: wishId)
        } ?? nil
    }

    func cancelFinish(wishId: String) -> Result<Wish, RepositoryError> {
        return write { db, now in
            try WishRecordStore.updateWish(id: wishId, now: now, in: db) { record in
                record.isSuccess = false
                record.finishDate = nil
                // 다시 완료하면 소감·기대 비교를 새로 묻는다 (GH-25 R-6, GH-139 R-9)
                record.finishNote = ""
                record.finishFeeling = ""
                // 근처 알림은 꺼진 채로 돌아온다. 완료 때 껐지만 다른 기기·구버전이 쓴 값도 맞춘다 (GH-126 R-7)
                record.nearbyAlertOn = false
                // 이룬 날 사진도 그 완료의 기록이라 같이 지운다 (GH-153 R-9)
                record.finishPhotoFileName = ""
                record.clearLetGo() // 동기화로 겹쳐 남은 보낸 기록. 안 비우면 홈 대신 보내준 싶으로 간다 (GH-132 R-9)
            }
            try SharedWishStore.unmarkFinished(wishId: wishId, now: now, in: db)
            return try Self.fetchExisting(id: wishId, in: db)
        }
    }

    func moveWish(wishId: String, orderedIds: [String]) -> Result<Void, RepositoryError> {
        return write { db, now in
            guard let index = orderedIds.firstIndex(of: wishId) else {
                throw WishRecordStore.StoreError.targetNotFound
            }
            let records = try WishRecordStore.aliveWishes()
                .filter(orderedIds.contains(WishRecord.Columns.id))
                .fetchAll(db)
            let orders = Dictionary(records.map { ($0.id, $0.manualOrder) }, uniquingKeysWith: { first, _ in first })
            let previous = index > 0 ? orders[orderedIds[index - 1]] : nil
            let next = index + 1 < orderedIds.count ? orders[orderedIds[index + 1]] : nil

            if let order = Self.manualOrder(between: previous, and: next) {
                try WishRecordStore.updateWish(id: wishId, now: now, in: db) { $0.manualOrder = order }
                return
            }
            // 간격이 좁거나 순서가 꼬였으면 화면 순서대로 다시 매긴다. 값이 바뀐 줄만 갱신한다
            for (position, id) in orderedIds.enumerated() where orders[id] != Double(position + 1) {
                try WishRecordStore.updateWish(id: id, now: now, in: db) { $0.manualOrder = Double(position + 1) }
            }
        }
    }

    func addWish(_ wish: Wish) -> Result<Wish, RepositoryError> {
        return write { db, now in
            var wish = wish
            // 새 위시는 정렬과 상관없이 그 카테고리의 맨 위 순서 값을 받는다 (GH-73 R-8)
            wish.manualOrder = try WishRecordStore.topManualOrder(category: wish.category.rawValue, in: db)
            try WishRecordStore.insert(wish, now: now, in: db)
            return try Self.fetchExisting(id: wish.id, in: db)
        }
    }

    /// `original`이 있으면 같이 이루는 싶에서 그사이 상대가 고친 것을 남긴다
    fileprivate func saveForm(_ wish: Wish, original: Wish?) -> Result<Wish, RepositoryError> {
        let checkedAt = now()
        return write { db, now in
            let wish = try original.map { try SharedWishMerge.merged(form: wish, original: $0, in: db) } ?? wish
            let newCategoryTop = try WishRecordStore.topManualOrder(category: wish.category.rawValue, in: db)
            // 예산 항목을 위시보다 먼저 쓴다. 아웃박스가 항목을 먼저 올려, 올리기가 중간에 끊겨도 "목표 금액 0 + 살아 있는 항목"(구버전 덮어쓰기로 오인해 되살림)이 서버에 남지 않는다 (GH-181 R-11)
            try WishRecordStore.replaceBudgetItems(wishId: wish.id, with: wish.budgetItems, now: now, in: db)
            try WishRecordStore.updateWish(id: wish.id, now: now, in: db) { record in
                // 카테고리를 바꾸면 새 카테고리의 맨 위로 간다 (GH-73 R-8)
                if record.category != wish.category.rawValue {
                    record.manualOrder = newCategoryTop
                }
                // 장소는 가고 싶어요에서만 보인다. 다른 카테고리로 옮기면 근처 알림을 끈다 (GH-126 R-10)
                if wish.category != .wantToGo {
                    record.nearbyAlertOn = false
                }
                record.emoji = wish.emoji
                record.category = wish.category.rawValue
                record.title = wish.title
                record.date = wish.endDate
                record.deadlineKind = wish.deadlineKind.rawValue
                record.memo = wish.memo
                record.hashtag = wish.hashtag
                // 목표 금액만 바꾸고 모은 돈 기록(savings)은 건드리지 않는다 (GH-16 R-7)
                record.targetAmount = wish.targetAmount
                // 문서에서 고른 통화도 같이 저장한다. 모은 돈 기록이 있으면 문서가 통화를 잠근다 (GH-103 R-18)
                record.currency = wish.currency
                // 수정 폼이 고정 여부를 정해 넘긴다. 카테고리를 바꾸면 nil 이다 (GH-33 R-9)
                record.pinnedAt = wish.pinnedAt
                // 링크는 문자열만 저장한다 (GH-29 R-7)
                record.link = wish.link
                // 수정 문서가 사진·편지 블록도 같이 저장한다 (GH-61 R-11)
                record.photoFileName = wish.photoFileName
                record.morePhotoFileNames = WishPhotoNames.stored(wish.morePhotoFileNames)
                record.futureLetter = wish.futureLetter
                record.futureLetterSealedAt = wish.futureLetterSealedAt
                // 수정해 저장하면 손댄 것으로 보고 잠든 위시 판정 기준을 갱신한다 (GH-30 R-2)
                record.lastCheckedAt = wish.lastCheckedAt ?? checkedAt
            }
            // 같이 이루는 싶이면 제목·이모지·D-day 가 상대에게도 간다 (GH-201)
            try SharedWishStore.copyContent(fromWish: wish.id, now: now, in: db)
            try WishRecordStore.replaceNotifications(wishId: wish.id, with: wish.notifications, now: now, in: db)
            try WishRecordStore.replaceSteps(wishId: wish.id, with: wish.steps, now: now, in: db)
            try WishRecordStore.replaceTags(wishId: wish.id, with: wish.tags, now: now, in: db)
            try WishRecordStore.replaceCompanions(wishId: wish.id, with: wish.companions, now: now, in: db)
            return try Self.fetchExisting(id: wish.id, in: db)
        }
    }

    func alignBudgetTarget(wishId: String) -> Result<Wish, RepositoryError> {
        return write { db, _ in
            let startSeq = try Int64.fetchOne(db, sql: "SELECT COALESCE(MAX(seq), 0) FROM syncOutbox") ?? 0
            if try WishRecordStore.alignBudgetTarget(wishId: wishId, in: db) {
                // 이 기기에서만 맞춘다. 로컬 위시가 서버보다 오래됐을 수 있어, 트리거가 쌓은 줄을 올리면 더 새 위시를 옛 값으로 덮는다.
                // 서버 값은 위시 문서를 받은 기기가 맞춰 올린다(`SyncStore.apply`)
                try db.execute(sql: "DELETE FROM syncOutbox WHERE seq > ?", arguments: [startSeq])
            }
            return try Self.fetchExisting(id: wishId, in: db)
        }
    }

    // MARK: - Private

    // 읽기·쓰기 틀은 보내주기 확장(`WishRepositoryImpl+LetGo.swift`, GH-132)도 같이 쓴다
    func read<T>(_ block: (Database) throws -> T) -> T? {
        guard let database else { return nil }
        return try? database.writer.read(block)
    }

    func write<T>(_ block: (Database, Date) throws -> T) -> Result<T, RepositoryError> {
        guard let database else { return .failure(.noDatabase) }
        let now = now()
        do {
            return .success(try database.writer.write { try block($0, now) })
        } catch {
            return .failure(RepositoryError(error))
        }
    }

    private func updateAndFetch(wishId: String, _ change: @escaping (inout WishRecord) -> Void) -> Result<Wish, RepositoryError> {
        return write { db, now in
            try WishRecordStore.updateWish(id: wishId, now: now, in: db, change)
            return try Self.fetchExisting(id: wishId, in: db)
        }
    }

    static func fetchExisting(id: String, in db: Database) throws -> Wish {
        guard let wish = try WishRecordStore.fetchWish(id: id, in: db) else {
            throw WishRecordStore.StoreError.targetNotFound
        }
        return wish
    }

    /// 앞뒤 값 사이의 새 값. 사이가 너무 좁거나 순서가 꼬였으면 nil (다시 매겨야 한다)
    private static func manualOrder(between previous: Double?, and next: Double?) -> Double? {
        switch (previous, next) {
        case let (previous?, next?):
            return next - previous > 1e-6 ? (previous + next) / 2 : nil
        case let (previous?, nil):
            return previous + 1
        case let (nil, next?):
            return next - 1
        case (nil, nil):
            return 0
        }
    }

    private static func savings(wishId: String, in db: Database) throws -> [WishSaving] {
        WishSaving.latestFirst(
            try WishRecordStore.aliveSavings(wishId: wishId, in: db)
                .map { WishSaving(id: $0.id, amount: $0.amount, createdAt: $0.createdAt) }
        )
    }

    private static func journals(wishId: String, in db: Database) throws -> [WishJournal] {
        WishJournal.latestFirst(
            try WishRecordStore.aliveJournals(wishId: wishId, in: db)
                .map { WishJournal(id: $0.id, text: $0.text, createdAt: $0.createdAt) }
        )
    }
}

// 캡처 여러 장 담기(GH-183)·싶 달력(GH-207). 본체가 400줄을 넘지 않게 따로 둔다(R7)
extension WishRepositoryImpl {
    func fetchActiveWishes() -> [Wish] {
        read { try WishRecordStore.fetchWishes(WishRecordStore.activeWishes(), in: $0) } ?? []
    }

    func addWishes(_ wishes: [Wish]) -> Result<[Wish], RepositoryError> {
        return write { db, now in
            // 뒤에서부터 넣어 각자 그때의 맨 위 값을 받게 한다 — 넘긴 순서의 첫 위시가 카테고리 맨 위다
            for wish in wishes.reversed() {
                var wish = wish
                wish.manualOrder = try WishRecordStore.topManualOrder(category: wish.category.rawValue, in: db)
                try WishRecordStore.insert(wish, now: now, in: db)
            }
            return try wishes.map { try Self.fetchExisting(id: $0.id, in: db) }
        }
    }
}

// MARK: 수정 문서 저장
extension WishRepositoryImpl {
    func updateWish(_ wish: Wish) -> Result<Wish, RepositoryError> {
        saveForm(wish, original: nil)
    }

    func updateWish(_ wish: Wish, original: Wish) -> Result<Wish, RepositoryError> {
        saveForm(wish, original: original)
    }
}

// 잘못 예약된 알림 고치기(GH-211)
extension WishRepositoryImpl {
    func fetchUnfinishedWishes() -> [Wish]? {
        let request = WishRecordStore.activeWishes().filter(WishRecord.Columns.isSuccess == false)
        return read { try WishRecordStore.fetchWishes(request, in: $0) }
    }
}
