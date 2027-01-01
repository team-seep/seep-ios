import Foundation

/// 상세 ⋯ 메뉴(액션 시트) 구성 (GH-59 R-9). "수정하기"는 없다 — 수정은 상단 바 "수정" 버튼으로만 (사용자 결정).
/// 홈에서 연 상세: 캘린더에 추가(날짜 있을 때) · 공유하기 · 삭제하기 · 취소하기 — 사진·편지 지우기는 수정 문서에서 (GH-61 R-9)
/// 완료 목록에서 연 상세: 완료 취소하기 · 이어서 적기(GH-84) · 사진 편집(사진 섹션이 숨었을 때, GH-206) · 사진 지우기(사진 있을 때) · 공유하기 · 취소하기 (GH-61 R-12)
/// 공유하기 다음에 응원 받기 / 응원 그만 받기 (GH-196).
/// 홈에서 연 미완료 위시는 삭제 앞에 보내주기, 보내준 싶은 어디서 열든 다시 꺼내기 · 완전히 지우기만 (GH-132 R-3, R-7)
enum DetailMoreMenu {
    enum Item: Equatable {
        /// 이미 추가했으면 "캘린더에 추가됨" — 누르면 기존(GH-28) 확인 알림 흐름
        case addCalendar(isAdded: Bool)
        case share
        /// 이룬 날 사진이 나란히 보이면 사진 섹션과 그 "편집"이 없어 메뉴에서 연다 (GH-206 R-7)
        case editPhotos
        case deletePhoto
        /// 이룬 위시에 이어서 적기 (GH-84 R-3)
        case chainNext
        case delete
        case cancelFinish
        /// 지우지 않고 보내주기 시트 (GH-132 R-3)
        case letGo
        /// 보내준 싶 다시 꺼내기 (GH-132 R-7)
        case restoreLetGo
        /// 보내준 싶 완전히 지우기 — 확인 뒤 기존 삭제 (GH-132 R-7)
        case deleteForever
        /// 같이 이루는 싶에서만 (GH-201)
        case leaveTogether
        case reportTogether
        /// 응원 링크 시트 열기 (GH-196)
        case startCheer
        /// 응원 링크 끄기. 확인 없이 바로 끄고 토스트로 알린다 (GH-196)
        case stopCheer

        var title: String {
            switch self {
            case .addCalendar(let isAdded):
                return isAdded ? Strings.Detail.Calendar.added : Strings.Detail.Calendar.add
            case .share:
                return Strings.detailActionSheetShare
            case .editPhotos:
                return Strings.PhotoAlbum.editTitle
            case .deletePhoto:
                return Strings.Detail.Photo.delete
            case .chainNext:
                return Strings.Detail.Chain.next
            case .delete:
                return Strings.detailActionSheetDelete
            case .cancelFinish:
                return Strings.detailActionSheetCancelFinish
            case .letGo:
                return Strings.LetGo.Menu.letGo
            case .restoreLetGo:
                return Strings.LetGo.Menu.restore
            case .deleteForever:
                return Strings.LetGo.Menu.deleteForever
            case .leaveTogether:
                return Strings.Together.Menu.leave
            case .reportTogether:
                return Strings.Together.Menu.report
            case .startCheer:
                return Strings.Cheer.Menu.start
            case .stopCheer:
                return Strings.Cheer.Menu.stop
            }
        }

        var isDestructive: Bool {
            return self == .delete || self == .deleteForever
        }
    }

    struct Context: Equatable {
        let mode: DetailMode
        /// `WishCalendarViewModel.output.isVisible` — 홈에서 연 미완료 위시 + 날짜 있음
        let isCalendarVisible: Bool
        let isCalendarAdded: Bool
        let hasPhoto: Bool
        var isPhotoEditVisible = false
        /// 이룬 위시인지. 이룬 위시는 보내줄 수 없다 (GH-132 R-9)
        var isFinished = false
        /// 보내준 싶인지 (GH-132 R-7)
        var isLetGo = false
        /// 상대와 같이 이루는 중인지 (GH-201)
        var isTogether = false
        /// 응원 링크 항목(`startCheer`·`stopCheer`). nil 이면 없음 (GH-196)
        var cheer: Item?
    }

    /// 취소하기는 액션 시트의 cancel 항목이라 목록에 넣지 않는다
    static func items(context: Context) -> [Item] {
        if context.isLetGo {
            return [.restoreLetGo, .deleteForever]
        }
        var items: [Item] = []
        switch context.mode {
        case .fromHome:
            if context.isCalendarVisible {
                items.append(.addCalendar(isAdded: context.isCalendarAdded))
            }
            items.append(.share)
            if let cheer = context.cheer { items.append(cheer) }
            if context.isTogether {
                items.append(.leaveTogether)
                items.append(.reportTogether)
            }
            if !context.isFinished {
                items.append(.letGo)
            }
            items.append(.delete)
        case .fromFinish:
            items.append(.cancelFinish)
            items.append(.chainNext)
            if context.isPhotoEditVisible {
                items.append(.editPhotos)
            }
            if context.hasPhoto {
                items.append(.deletePhoto)
            }
            items.append(.share)
            if let cheer = context.cheer { items.append(cheer) }
        }
        return items
    }
}
