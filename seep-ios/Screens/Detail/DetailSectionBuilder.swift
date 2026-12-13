import Foundation

/// 위시 상세 문서의 본문 섹션 (GH-59 R-10). case 순서가 화면 순서다.
enum DetailSection: CaseIterable, Equatable {
    case memo
    /// "이어지는 싶" — 메모 다음 (GH-84 R-4)
    case chain
    /// "누구랑" 함께할 사람 — 단계 앞 (GH-122 R-4)
    case companion
    case steps
    /// 일지 — 단계와 모은 돈 사이 (GH-95 R-3)
    case journal
    /// "예산 {합계}" — 가고·하고 싶은 것, 모은 돈 바로 위 (GH-181 R-4)
    case budget
    case savings
    case link
    case place
    /// "가는 김에" — 장소 바로 아래 (GH-134 R-1)
    case nearby
    case photo
    /// "담을 때 → 이룬 날" — 이룬 날 사진이 있으면 `photo` 자리를 대신한다 (GH-153 R-6)
    case finishPhoto
    /// "＋ 이룬 날 사진 남기기" — 이룬 싶에 이룬 날 사진이 없을 때 사진 자리 아래 (GH-153 R-8)
    case finishPhotoAdd
    /// "미래의 나에게" 편지 — 문서 맨 아래 (GH-61 R-2)
    case letter
}

/// 위시 → 보일 섹션 목록 (GH-59 R-10, R-12). 노출 조건은 섹션별 ViewModel 과 같다:
/// 단계 `WishStepsViewModel`(상세는 0개면 숨김) · 모은 돈 `WishSavingsViewModel` · 링크 `WishLinkViewModel(.detail)` · 장소 `WishPlaceViewModel`.
/// 사진·편지도 값이 있을 때만 보이고, 넣기·바꾸기는 작성/수정 문서에서 한다 (GH-61 R-9).
enum DetailSectionBuilder {
    /// - Parameters:
    ///   - hasPhoto: 사진 파일이 실제로 있는지. nil 이면 파일 이름으로 판단한다 (GH-36 R-7)
    ///   - isPhotoEditable: 수정 버튼이 없는 이룬 싶 탭 상세는 사진 빈 자리를 그대로 둔다 (GH-61 R-12)
    ///   - hasChain: 이어진 싶이 하나라도 있는지 (GH-84 R-4, R-6)
    ///   - isJournalEditable: 홈에서 연 상세는 일지가 없어도 "＋ 오늘 한 줄 남기기"를 보인다. 이룬 싶 상세는 일지가 있을 때만 (GH-95 R-3)
    ///   - hasNearby: 장소 1km 안에 다른 가고 싶은 곳이 하나라도 있는지 (GH-134 R-1, R-3)
    static func sections(
        for wish: Wish,
        hasPhoto: Bool? = nil,
        isPhotoEditable: Bool = false,
        hasChain: Bool = false,
        isJournalEditable: Bool = false,
        hasNearby: Bool = false
    ) -> [DetailSection] {
        let hasPhoto = hasPhoto ?? !wish.photoFileName.isEmpty
        // 이룬 날 사진은 이룬 싶에만. 완료를 취소하면 이름도 지워지지만, 동기화로 어긋난 값이 와도 보이지 않게 한 번 더 막는다.
        // 위시 사진과 달리 파일이 아니라 이름으로 본다 — 아직 안 받은 사진을 빈 자리로 보여 덮어쓰지 않게 (GH-153 R-10)
        let showsFinishPair = wish.isSuccess && !wish.finishPhotoFileName.isEmpty
        return DetailSection.allCases.filter { section in
            if section == .finishPhoto { return showsFinishPair }
            if section == .finishPhotoAdd { return wish.isSuccess && !showsFinishPair }
            if section == .photo { return !showsFinishPair && (hasPhoto || isPhotoEditable) }
            if section == .chain { return hasChain }
            if section == .journal { return isJournalEditable || !wish.journals.isEmpty }
            // 보내준 싶은 보기 전용이라 "가는 김에"·빈 장소 자리를 두지 않는다 (GH-132 R-7)
            if section == .nearby { return hasNearby && NearbyWishFinder.isEligible(wish) && !wish.isLetGo }
            if section == .place, wish.isLetGo { return wish.category == .wantToGo && wish.place != nil }
            return isVisible(section, wish: wish)
        }
    }

    private static func isVisible(_ section: DetailSection, wish: Wish) -> Bool {
        switch section {
        case .memo:
            return wish.memo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        case .companion:
            return wish.companions.isEmpty == false
        case .steps:
            return wish.steps.isEmpty == false
        case .budget:
            // 갖고 싶은 것은 항목을 숨기고 목표 금액만 모은 돈 섹션에 쓴다 (GH-181 R-6)
            return wish.usesBudget && (wish.targetAmount > 0 || !wish.budgetItems.isEmpty)
        case .savings:
            // 세 카테고리 모두 목표 금액이 있으면 모은 돈을 기록한다 (GH-181 R-4)
            return wish.targetAmount > 0
        case .link:
            return wish.category == .wantToGet && WishLinkInput(text: wish.link).link != nil
        case .place:
            return wish.category == .wantToGo
        case .photo, .chain, .journal, .finishPhoto, .finishPhotoAdd, .nearby:
            return false
        case .letter:
            return wish.hasFutureLetter
        }
    }
}
