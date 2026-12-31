import Foundation

/// 홈 리스트·그리드 한 칸이 그리는 값 (기존 `HomeWishCellViewModel` 출력)
struct HomeWishItem: Equatable, Identifiable {
    let wish: Wish
    /// 단계가 없으면 nil — 셀에서 진행도를 숨긴다 (GH-5)
    let stepProgress: WishStepProgress?
    /// 홈에서 바로 체크할 다음 단계. 단계가 없거나 다 했거나 이룬 싶이면 nil — 셀이 진행도를 그린다 (GH-142 R-1, R-2)
    let nextStep: WishStep?
    /// 완료됐고 소감이 있을 때만 값이 있다 (GH-25 R-5)
    let finishNote: String?
    /// 셀에 핀 아이콘을 보여줄지 (GH-33 R-7)
    let isPinned: Bool
    /// 완료된 위시는 고정 메뉴를 띄우지 않는다 (GH-33 R-2)
    let canShowPinMenu: Bool
    /// 사진 파일이 실제로 있을 때만 값이 있다 — 그리드 셀이 사진 레이아웃을 쓴다 (GH-36 R-6, R-7)
    let photoFileName: String?
    /// 하는 중 싶의 "n일째". 시작 전·이룬 싶은 nil (GH-143 R-5)
    let inProgressDays: Int?
    /// 날짜 없는 진행 중 싶이 담긴 지 얼마나 됐는지 — D-day 뱃지가 '일정없음' 대신 "담은 지 2년"을 쓴다 (GH-133 R-1)
    let waitingSince: WaitingSince?

    /// 상대와 같이 이루는 중 (GH-201)
    let isTogether: Bool
    /// 상대가 먼저 이뤘다고 한 싶이면 그 이름. 내가 이루면 nil (GH-201)
    let finishedPartnerName: String?
    /// `Wish ==`는 id 만 비교한다. 동기화로 바뀌는 글을 따로 둬야 셀이 다시 그려진다 (GH-201)
    private let content: [AnyHashable]

    var id: String { wish.id }

    init(wish: Wish, photoStorage: WishPhotoStorage, now: Date = Date(), calendar: Calendar = .current) {
        self.wish = wish
        self.stepProgress = WishStepProgress(steps: wish.steps)
        self.nextStep = wish.isSuccess ? nil : WishStep.next(in: wish.steps)
        self.finishNote = (wish.isSuccess && !wish.finishNote.isEmpty) ? wish.finishNote : nil
        self.isPinned = wish.isPinned
        self.canShowPinMenu = !wish.isSuccess
        self.photoFileName = photoStorage.photoURL(fileName: wish.photoFileName) != nil ? wish.photoFileName : nil
        self.inProgressDays = WishStartStatus.inProgressDays(of: wish, now: now, calendar: calendar)
        self.waitingSince = WaitingSince(wish: wish, now: now, calendar: calendar)
        self.isTogether = wish.together?.isWithPartner == true
        self.finishedPartnerName = !wish.isSuccess && wish.together?.isFinishedByPartner == true ? wish.together?.partnerName : nil
        self.content = [wish.title, wish.emoji, wish.endDate, wish.deadlineKind]
    }

    /// 첫 태그 뱃지 문구. 기본 해시태그면 설명 문구, 직접 입력이면 그대로
    var tagText: String? {
        guard !wish.hashtag.isEmpty else { return nil }
        return HashtagType.displayName(for: wish.hashtag)
    }

    /// 첫 태그 말고 더 붙은 태그 수 — 셀에 "+N" 으로 보인다 (GH-136 R-5)
    var extraTagCount: Int {
        max(wish.tags.count - 1, 0)
    }
}

/// 홈 칩 줄에서 고른 것 (GH-136 R-3, GH-143 R-4)
enum HomeListFilter: Equatable {
    case all
    /// 시작했고 안 이룬 싶만
    case inProgress
    case tag(String)
}

/// 오래 손대지 않은 위시에 "아직 하고 싶어요?"를 묻는 카드 (GH-30 R-6)
struct SleepingWishCard: Equatable {
    let wish: Wish
    /// "{n}일째 그대로예요"
    let caption: String
    /// "아직 {하고/갖고/가고} 싶어요?"
    let question: String
    /// "여전히 {하고/갖고/가고} 싶어요"
    let keepTitle: String
    let releaseTitle: String = Strings.Home.SleepingWish.release

    init(wish: Wish, daysSinceTouched: Int) {
        self.wish = wish
        self.caption = Strings.Home.SleepingWish.captionFormat(daysSinceTouched)
        switch wish.category {
        case .wantToDo:
            question = Strings.Home.SleepingWish.Question.wantToDo
            keepTitle = Strings.Home.SleepingWish.Keep.wantToDo
        case .wantToGet:
            question = Strings.Home.SleepingWish.Question.wantToGet
            keepTitle = Strings.Home.SleepingWish.Keep.wantToGet
        case .wantToGo:
            question = Strings.Home.SleepingWish.Question.wantToGo
            keepTitle = Strings.Home.SleepingWish.Keep.wantToGo
        }
    }
}

/// ViewModel 이 View 에 한 번 띄워 달라고 넘기는 토스트. 같은 문구가 연달아 와도 다시 띄우도록 id 를 둔다
struct HomeToast: Equatable {
    let id: Int
    let message: String
    /// 있으면 "되돌리기" 버튼을 붙이고, 누르면 이 위시를 다시 꺼낸다 (GH-132 R-8)
    var undoLetGoWishId: String?
    /// 있으면 "보기" 버튼을 붙이고, 누르면 이 위시의 엔딩 크레딧을 연다 (GH-212 R-2)
    var endingCreditsWishId: String?
    /// 버튼 토스트가 끝나면 이어서 보일 글
    var followUp: String?
}
