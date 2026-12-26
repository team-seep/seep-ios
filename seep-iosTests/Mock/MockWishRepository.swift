import struct Foundation.Date

@testable import seep_ios

final class MockWishRepository: WishRepository {
    var fetchWishesResult: [Wish] = []
    var fetchNotFinishCountResult: Int = 0
    var finishWishResult: Result<Wish, RepositoryError> = .success(Wish.mockData)
    var deleteWishCalledIds: [String] = []
    var toggleStepResult: Result<[WishStep], RepositoryError> = .success([])
    private(set) var finishWishCalls: [Wish] = []
    private(set) var toggleStepCalls: [(wishId: String, stepId: String)] = []
    var addSavingResult: Result<[WishSaving], RepositoryError> = .success([])
    var deleteSavingResult: Result<[WishSaving], RepositoryError> = .success([])
    private(set) var addSavingCalls: [(wishId: String, amount: Int)] = []
    private(set) var deleteSavingCalls: [(wishId: String, savingId: String)] = []
    var addJournalResult: Result<[WishJournal], RepositoryError> = .success([])
    var deleteJournalResult: Result<[WishJournal], RepositoryError> = .success([])
    private(set) var addJournalCalls: [(wishId: String, text: String)] = []
    private(set) var deleteJournalCalls: [(wishId: String, journalId: String)] = []
    /// nil 이면 호출된 위시 id·소감·기대 비교로 만든 위시를 성공으로 돌려준다
    var updateFinishNoteResult: Result<Wish, RepositoryError>?
    private(set) var updateFinishNoteCalls: [(wishId: String, note: String, feeling: FinishFeeling?)] = []
    var searchWishesResult: [Wish] = []
    private(set) var searchWishesCalls: [String] = []
    var recentCustomTagsResult: [String] = []
    var recentCompanionsResult: [WishCompanion] = []
    var companionWishesResult: [Wish] = []
    private(set) var companionWishesCalls: [String] = []
    /// 실제 구현처럼 [from, to) 안의 완료 위시만 골라 돌려준다
    var fetchFinishedWishesResult: [Wish] = []
    private(set) var fetchFinishedWishesCalls: [(from: Date, to: Date)] = []
    /// nil 이면 호출된 위시 id·고정 여부로 만든 위시를 성공으로 돌려준다
    var updatePinResult: Result<Wish, RepositoryError>?
    private(set) var updatePinCalls: [(wishId: String, isPinned: Bool)] = []
    /// nil 이면 호출된 위시 id 로 lastCheckedAt 이 지금인 위시를 성공으로 돌려준다
    var markCheckedResult: Result<Wish, RepositoryError>?
    private(set) var markCheckedCalledIds: [String] = []
    /// nil 이면 `fetchWishResult`의 같은 위시(없으면 새 위시)에 시작 시각을 바꿔 돌려주고, 이후 `fetchWish`에도 반영한다 (GH-143)
    var updateStartedResult: Result<Wish, RepositoryError>?
    private(set) var updateStartedCalls: [(wishId: String, isStarted: Bool)] = []
    /// '시작했어요' 시각
    var updateStartedNow = Date()
    /// nil 이면 `fetchWishResult`의 같은 위시(없으면 새 위시)에 계획을 바꿔 돌려주고, 이후 `fetchWish`에도 반영한다 (GH-121)
    var updateSavingPlanResult: Result<Wish, RepositoryError>?
    private(set) var updateSavingPlanCalls: [(wishId: String, plan: SavingPlan?)] = []
    /// nil 이면 호출된 위시 id·장소로 만든 위시를 성공으로 돌려준다
    var updatePlaceResult: Result<Wish, RepositoryError>?
    private(set) var updatePlaceCalls: [(wishId: String, place: WishPlace?)] = []
    /// nil 이면 fetchWishResult 의 위시(없으면 새 위시)에 켬 여부를 반영해 성공으로 돌려준다 (GH-126)
    var updateNearbyAlertResult: Result<Wish, RepositoryError>?
    private(set) var updateNearbyAlertCalls: [(wishId: String, isOn: Bool)] = []
    var fetchNearbyAlertWishesResult: [Wish] = []
    /// nil 이면 호출된 위시 id·파일 이름으로 만든 위시를 성공으로 돌려준다
    var updatePhotosResult: Result<Wish, RepositoryError>?
    /// nil 이면 저장된(fetchWishResult) 위시에 기한을 반영해 성공으로 돌려준다 (GH-118)
    var updateDeadlineResult: Result<Wish, RepositoryError>?
    private(set) var updateDeadlineCalls: [(wishId: String, endDate: Date?, kind: DeadlineKind)] = []
    private(set) var updatePhotosCalls: [(wishId: String, fileNames: [String])] = []
    /// nil 이면 `fetchWishResult`의 같은 위시(없으면 새 위시)에 이룬 날 사진 이름을 바꿔 돌려준다 (GH-153)
    var updateFinishPhotoResult: Result<Wish, RepositoryError>?
    private(set) var updateFinishPhotoCalls: [(wishId: String, fileName: String)] = []

    var fetchAllFinishedWishesResult: [Wish] = []
    /// id 가 같은 위시를 돌려준다. 없으면 nil (지워진 위시)
    var fetchWishResult: [Wish] = []
    private(set) var fetchWishCalledIds: [String] = []
    /// nil 이면 호출된 위시 id 로 완료가 풀린 위시를 성공으로 돌려준다
    var cancelFinishResult: Result<Wish, RepositoryError>?
    private(set) var cancelFinishCalledIds: [String] = []

    func fetchWishes(category: Category, sort: HomeSortOrder, isOnlyFinished: Bool) -> [Wish] {
        return fetchWishesResult
    }

    /// 싶 달력 (GH-207)
    var activeWishesResult: [Wish] = []

    func fetchActiveWishes() -> [Wish] {
        return activeWishesResult
    }

    var fetchUnfinishedWishesResult: [Wish]? = []

    func fetchUnfinishedWishes() -> [Wish]? {
        fetchUnfinishedWishesResult
    }

    func fetchNotFinishCount(category: Category) -> Int {
        return fetchNotFinishCountResult
    }

    func finishWish(wish: Wish) -> Result<Wish, RepositoryError> {
        finishWishCalls.append(wish)
        return finishWishResult
    }

    func deleteWish(id: String) {
        deleteWishCalledIds.append(id)
        // 보내준 싶을 완전히 지우면 보내준 목록에서도 빠진다 (GH-132)
        fetchLetGoWishesResult.removeAll { $0.id == id }
    }

    func toggleStep(wishId: String, stepId: String) -> Result<[WishStep], RepositoryError> {
        toggleStepCalls.append((wishId, stepId))
        return toggleStepResult
    }

    func addSaving(wishId: String, amount: Int) -> Result<[WishSaving], RepositoryError> {
        addSavingCalls.append((wishId, amount))
        return addSavingResult
    }

    func deleteSaving(wishId: String, savingId: String) -> Result<[WishSaving], RepositoryError> {
        deleteSavingCalls.append((wishId, savingId))
        return deleteSavingResult
    }

    func addJournal(wishId: String, text: String) -> Result<[WishJournal], RepositoryError> {
        addJournalCalls.append((wishId, text))
        return addJournalResult
    }

    func deleteJournal(wishId: String, journalId: String) -> Result<[WishJournal], RepositoryError> {
        deleteJournalCalls.append((wishId, journalId))
        return deleteJournalResult
    }

    func updateFinishNote(wishId: String, note: String, feeling: FinishFeeling?) -> Result<Wish, RepositoryError> {
        updateFinishNoteCalls.append((wishId, note, feeling))
        return updateFinishNoteResult ?? .success(Wish(id: wishId, isSuccess: true, finishNote: note, finishFeeling: feeling))
    }

    func searchWishes(keyword: String) -> [Wish] {
        searchWishesCalls.append(keyword)
        return searchWishesResult
    }

    func fetchRecentCustomTags() -> [String] {
        recentCustomTagsResult
    }

    func fetchRecentCompanions() -> [WishCompanion] {
        recentCompanionsResult
    }

    func fetchCompanionWishes(personId: String, name: String?) -> [Wish] {
        companionWishesCalls.append(personId)
        return companionWishesResult
    }

    func fetchFinishedWishes(from: Date, to: Date) -> [Wish] {
        fetchFinishedWishesCalls.append((from, to))
        return fetchFinishedWishesResult.filter { wish in
            guard wish.isSuccess, let finishDate = wish.finishDate else { return false }
            return from <= finishDate && finishDate < to
        }
    }

    func fetchAllFinishedWishes() -> [Wish] {
        return fetchAllFinishedWishesResult
    }

    var updatePlaceRegionsResult: Result<Void, RepositoryError> = .success(())
    private(set) var updatePlaceRegionsCalls: [[PlaceRegionUpdate]] = []

    /// 성공하면 `fetchAllFinishedWishesResult`의 같은 위시 지역도 바꾼다 (GH-170)
    func updatePlaceRegions(_ updates: [PlaceRegionUpdate]) -> Result<Void, RepositoryError> {
        updatePlaceRegionsCalls.append(updates)
        guard case .success = updatePlaceRegionsResult else { return updatePlaceRegionsResult }
        for index in fetchAllFinishedWishesResult.indices {
            if let update = updates.first(where: { $0.wishId == fetchAllFinishedWishesResult[index].id }) {
                fetchAllFinishedWishesResult[index].place?.region = update.region
            }
        }
        return updatePlaceRegionsResult
    }

    /// 실제 구현처럼 [from, to) 안에 만든 위시만 먼저 담은 순으로 돌려준다. `addWish`가 성공하면 여기에도 더한다 (GH-166)
    var createdWishes: [Wish] = []

    func fetchWishesCreated(from: Date, to: Date) -> [Wish] {
        createdWishes
            .filter { $0.createdAt >= from && $0.createdAt < to }
            .sorted { $0.createdAt < $1.createdAt }
    }

    /// `createdWishes`를 실제 구현과 같은 소속 규칙으로 거른다 (GH-178)
    func fetchChallengeWishes(challengeId: String, from: Date, to: Date) -> [Wish] {
        createdWishes
            .compactMap { wish in wish.challengeJoinedAt(challengeId: challengeId, from: from, to: to).map { (wish, $0) } }
            // 같은 때 가져온 위시끼리는 만든 순으로 가른다(정렬이 안정적이지 않아 순서가 흔들리지 않게)
            .sorted { ($0.1, $0.0.createdAt, $0.0.id) < ($1.1, $1.0.createdAt, $1.0.id) }
            .map(\.0)
    }

    var updateChallengeMembershipResult: Result<Void, RepositoryError> = .success(())
    private(set) var updateChallengeMembershipCalls: [(wishIds: [String], challengeId: String, state: WishChallengeMembership.State)] = []
    /// 넣거나 뺀 시각. 테스트가 정한다
    var challengeMembershipNow = Date()

    /// 성공하면 `createdWishes`의 소속 기록을 바꾼다
    func updateChallengeMembership(wishIds: [String], challengeId: String, state: WishChallengeMembership.State) -> Result<Void, RepositoryError> {
        updateChallengeMembershipCalls.append((wishIds, challengeId, state))
        guard case .success = updateChallengeMembershipResult else { return updateChallengeMembershipResult }
        for index in createdWishes.indices where wishIds.contains(createdWishes[index].id) {
            createdWishes[index].challengeMembership = WishChallengeMembership(
                challengeId: challengeId,
                state: state,
                changedAt: challengeMembershipNow
            )
        }
        return updateChallengeMembershipResult
    }

    /// 기간 필터만 흉내 낸다 (GH-146)
    var fetchActivitiesResult: [WishActivity] = []
    private(set) var fetchActivitiesCalls: [(from: Date, to: Date)] = []

    func fetchActivities(from: Date, to: Date) -> [WishActivity] {
        fetchActivitiesCalls.append((from, to))
        return fetchActivitiesResult.filter { from <= $0.date && $0.date < to }
    }

    func updatePin(wishId: String, isPinned: Bool) -> Result<Wish, RepositoryError> {
        updatePinCalls.append((wishId, isPinned))
        return updatePinResult ?? .success(Wish(id: wishId, pinnedAt: isPinned ? DateUtils.now() : nil))
    }

    func markChecked(wishId: String) -> Result<Wish, RepositoryError> {
        markCheckedCalledIds.append(wishId)
        return markCheckedResult ?? .success(Wish(id: wishId, lastCheckedAt: Date()))
    }

    func updateStarted(wishId: String, isStarted: Bool) -> Result<Wish, RepositoryError> {
        updateStartedCalls.append((wishId, isStarted))
        if let updateStartedResult { return updateStartedResult }
        var wish = fetchWishResult.first(where: { $0.id == wishId }) ?? Wish(id: wishId)
        wish.startedAt = isStarted ? updateStartedNow : nil
        if let index = fetchWishResult.firstIndex(where: { $0.id == wishId }) {
            fetchWishResult[index] = wish
        }
        return .success(wish)
    }

    func updateSavingPlan(wishId: String, plan: SavingPlan?) -> Result<Wish, RepositoryError> {
        updateSavingPlanCalls.append((wishId, plan))
        if let updateSavingPlanResult { return updateSavingPlanResult }
        var wish = fetchWishResult.first(where: { $0.id == wishId }) ?? Wish(id: wishId)
        wish.savingPlan = plan
        if let index = fetchWishResult.firstIndex(where: { $0.id == wishId }) {
            fetchWishResult[index] = wish
        }
        return .success(wish)
    }

    func updatePlace(wishId: String, place: WishPlace?) -> Result<Wish, RepositoryError> {
        updatePlaceCalls.append((wishId, place))
        if let updatePlaceResult { return updatePlaceResult }
        // 실제 구현처럼 장소를 지우면 근처 알림이 꺼진다 (GH-126 R-7)
        let base = fetchWishResult.first(where: { $0.id == wishId })
        var wish = base ?? Wish(id: wishId, category: .wantToGo)
        wish.place = place
        wish.nearbyAlertOn = place != nil && (base?.nearbyAlertOn ?? false)
        return .success(wish)
    }

    func updateNearbyAlert(wishId: String, isOn: Bool) -> Result<Wish, RepositoryError> {
        updateNearbyAlertCalls.append((wishId, isOn))
        if let updateNearbyAlertResult { return updateNearbyAlertResult }
        var wish = fetchWishResult.first(where: { $0.id == wishId }) ?? Wish(id: wishId, category: .wantToGo)
        wish.nearbyAlertOn = isOn
        if let index = fetchWishResult.firstIndex(where: { $0.id == wishId }) {
            fetchWishResult[index] = wish
        }
        return .success(wish)
    }

    func fetchNearbyAlertWishes() -> [Wish] {
        return fetchNearbyAlertWishesResult
    }

    func updateDeadline(wishId: String, endDate: Date?, kind: DeadlineKind) -> Result<Wish, RepositoryError> {
        updateDeadlineCalls.append((wishId, endDate, kind))
        if let updateDeadlineResult { return updateDeadlineResult }
        var wish = fetchWishResult.first(where: { $0.id == wishId }) ?? Wish(id: wishId)
        wish.endDate = endDate
        wish.deadlineKind = endDate == nil ? .date : kind
        if endDate == nil { wish.notifications = [] }
        if let index = fetchWishResult.firstIndex(where: { $0.id == wishId }) {
            fetchWishResult[index] = wish
        }
        return .success(wish)
    }

    func updatePhotos(wishId: String, fileNames: [String]) -> Result<Wish, RepositoryError> {
        updatePhotosCalls.append((wishId, fileNames))
        return updatePhotosResult ?? .success(Wish(
            id: wishId, photoFileName: fileNames.first ?? "", morePhotoFileNames: Array(fileNames.dropFirst())
        ))
    }

    func updateFinishPhoto(wishId: String, fileName: String) -> Result<Wish, RepositoryError> {
        updateFinishPhotoCalls.append((wishId, fileName))
        if let updateFinishPhotoResult { return updateFinishPhotoResult }
        var wish = fetchWishResult.first { $0.id == wishId } ?? Wish(id: wishId, isSuccess: true)
        wish.finishPhotoFileName = fileName
        return .success(wish)
    }

    func fetchWish(id: String) -> Wish? {
        fetchWishCalledIds.append(id)
        return fetchWishResult.first { $0.id == id }
    }

    /// nil 이면 체인 없음(지금 위시만) (GH-84)
    var fetchWishChainResult: WishChain?

    func fetchWishChain(wishId: String) -> WishChain? {
        if let fetchWishChainResult { return fetchWishChainResult }
        return fetchWishResult.first { $0.id == wishId }.map { WishChain(previous: [], current: $0, next: []) }
    }

    // MARK: 작성·수정 폼 (GH-64 P2)

    private(set) var addedWishes: [Wish] = []
    private(set) var updatedWishes: [Wish] = []
    /// nil 이면 넘긴 위시를 그대로 성공으로 돌려준다
    var addWishResult: Result<Wish, RepositoryError>?
    var updateWishResult: Result<Wish, RepositoryError>?

    func addWish(_ wish: Wish) -> Result<Wish, RepositoryError> {
        addedWishes.append(wish)
        let result = addWishResult ?? .success(wish)
        if case .success(let saved) = result { createdWishes.append(saved) }
        return result
    }

    /// 한 번에 저장한 위시 묶음 (GH-183). nil 이면 넘긴 위시를 그대로 성공으로 돌려준다
    private(set) var addWishesCalls: [[Wish]] = []
    var addWishesResult: Result<[Wish], RepositoryError>?

    func addWishes(_ wishes: [Wish]) -> Result<[Wish], RepositoryError> {
        addWishesCalls.append(wishes)
        let result = addWishesResult ?? .success(wishes)
        if case .success(let saved) = result { createdWishes.append(contentsOf: saved) }
        return result
    }

    func updateWish(_ wish: Wish) -> Result<Wish, RepositoryError> {
        updatedWishes.append(wish)
        return updateWishResult ?? .success(wish)
    }

    private(set) var updateWishOriginals: [Wish] = []

    func updateWish(_ wish: Wish, original: Wish) -> Result<Wish, RepositoryError> {
        updateWishOriginals.append(original)
        return updateWish(wish)
    }

    private(set) var alignBudgetTargetCalls: [String] = []

    /// 실제 저장소처럼 가고·하고 위시면 목표 금액을 항목 합계로 맞춘 위시를 돌려준다 (GH-181)
    func alignBudgetTarget(wishId: String) -> Result<Wish, RepositoryError> {
        alignBudgetTargetCalls.append(wishId)
        var wish = fetchWishResult.first { $0.id == wishId } ?? Wish(id: wishId)
        if wish.needsBudgetTargetAlignment {
            wish.targetAmount = wish.budgetTotal
        }
        return .success(wish)
    }

    func cancelFinish(wishId: String) -> Result<Wish, RepositoryError> {
        cancelFinishCalledIds.append(wishId)
        if let cancelFinishResult { return cancelFinishResult }
        var wish = fetchWishResult.first { $0.id == wishId } ?? Wish(id: wishId)
        wish.isSuccess = false
        wish.finishDate = nil
        wish.finishNote = ""
        wish.finishFeeling = nil
        wish.finishPhotoFileName = ""
        return .success(wish)
    }

    var moveWishResult: Result<Void, RepositoryError> = .success(())
    private(set) var moveWishCalls: [(wishId: String, orderedIds: [String])] = []

    func moveWish(wishId: String, orderedIds: [String]) -> Result<Void, RepositoryError> {
        moveWishCalls.append((wishId, orderedIds))
        return moveWishResult
    }

    var deleteWishesResult: Result<Void, RepositoryError> = .success(())
    private(set) var deleteWishesCalls: [[String]] = []

    func deleteWishes(ids: [String]) -> Result<Void, RepositoryError> {
        deleteWishesCalls.append(ids)
        // 지운 위시는 챌린지 진행도에서도 빠진다 (GH-178)
        if case .success = deleteWishesResult {
            createdWishes.removeAll { ids.contains($0.id) }
        }
        return deleteWishesResult
    }

    // MARK: 보내주기 (GH-132)

    /// nil 이면 `fetchWishResult`의 같은 위시(없으면 새 위시)에 보낸 기록을 넣어 돌려주고, 이후 `fetchWish`·`fetchLetGoWishes`에도 반영한다
    var letGoWishResult: Result<Wish, RepositoryError>?
    private(set) var letGoWishCalls: [(wishId: String, reason: LetGoReason?, note: String)] = []
    var letGoNow = Date()
    /// nil 이면 `fetchWishResult`의 같은 위시에서 보낸 기록을 비우고 점검 시각을 `letGoNow`로 바꿔 돌려준다
    var restoreLetGoWishResult: Result<Wish, RepositoryError>?
    private(set) var restoreLetGoWishCalledIds: [String] = []
    var fetchLetGoWishesResult: [Wish] = []

    func letGoWish(wishId: String, reason: LetGoReason?, note: String) -> Result<Wish, RepositoryError> {
        letGoWishCalls.append((wishId, reason, note))
        if let letGoWishResult { return letGoWishResult }
        var wish = fetchWishResult.first { $0.id == wishId } ?? Wish(id: wishId)
        wish.letGo = WishLetGo(at: letGoNow, reason: reason, note: note)
        wish.pinnedAt = nil
        replaceStored(wish)
        fetchLetGoWishesResult.removeAll { $0.id == wishId }
        fetchLetGoWishesResult.insert(wish, at: 0)
        return .success(wish)
    }

    func restoreLetGoWish(wishId: String) -> Result<Wish, RepositoryError> {
        restoreLetGoWishCalledIds.append(wishId)
        if let restoreLetGoWishResult { return restoreLetGoWishResult }
        var wish = fetchWishResult.first { $0.id == wishId } ?? Wish(id: wishId)
        wish.letGo = nil
        wish.lastCheckedAt = letGoNow
        replaceStored(wish)
        fetchLetGoWishesResult.removeAll { $0.id == wishId }
        return .success(wish)
    }

    func fetchLetGoWishes() -> [Wish] {
        fetchLetGoWishesResult
    }

    private func replaceStored(_ wish: Wish) {
        if let index = fetchWishResult.firstIndex(where: { $0.id == wish.id }) {
            fetchWishResult[index] = wish
        } else {
            fetchWishResult.append(wish)
        }
    }

    // MARK: eraseAllLocalWishes (GH-93)

    var eraseAllLocalWishesResult: Result<[Wish], RepositoryError> = .success([])
    private(set) var eraseAllLocalWishesCallCount = 0

    func eraseAllLocalWishes() -> Result<[Wish], RepositoryError> {
        eraseAllLocalWishesCallCount += 1
        return eraseAllLocalWishesResult
    }

    // MARK: observeChanges (GH-99)

    private(set) var changeHandlers: [() -> Void] = []
    private(set) var observeChangesCallCount = 0

    func observeChanges(_ onChange: @escaping () -> Void) -> WishChangeObservation? {
        observeChangesCallCount += 1
        changeHandlers.append(onChange)
        return MockWishChangeObservation { [weak self] in self?.changeHandlers.removeAll() }
    }

    /// DB 가 바뀐 것처럼 구독자에게 알린다
    func simulateChange() {
        changeHandlers.forEach { $0() }
    }

}

final class MockWishChangeObservation: WishChangeObservation {
    private let onCancel: () -> Void
    private(set) var isCancelled = false

    init(onCancel: @escaping () -> Void) {
        self.onCancel = onCancel
    }

    func cancel() {
        isCancelled = true
        onCancel()
    }
}
