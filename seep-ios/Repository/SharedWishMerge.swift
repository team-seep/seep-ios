import Foundation

import GRDB

/// 수정 문서를 열어 둔 사이 상대가 고친 값과 내가 고친 값을 합친다 (GH-201).
/// 문서를 열 때 값(`original`)과 견줘 내가 바꾼 것만 쓰고, 나머지는 지금 값(`current`)을 둔다
enum SharedWishMerge {
    /// 혼자 싶이면 문서 그대로 저장한다
    static func merged(form: Wish, original: Wish, in db: Database) throws -> Wish {
        guard let current = try WishRecordStore.fetchWish(id: form.id, in: db), current.together != nil else { return form }
        return merged(form: form, original: original, current: current)
    }

    static func merged(form: Wish, original: Wish, current: Wish) -> Wish {
        var wish = form
        if form.title == original.title { wish.title = current.title }
        if form.emoji == original.emoji { wish.emoji = current.emoji }
        if form.endDate == original.endDate, form.deadlineKind == original.deadlineKind {
            wish.endDate = current.endDate
            wish.deadlineKind = current.deadlineKind
            // 상대가 D-day 를 지웠으면 알림을 걸 날짜가 없다
            if current.endDate == nil { wish.notifications = [] }
        }
        wish.steps = steps(form: form.steps, original: original.steps, current: current.steps)
        return wish
    }

    static func steps(form: [WishStep], original: [WishStep], current: [WishStep]) -> [WishStep] {
        let originalById = byId(original)
        let currentById = byId(current)
        let kept = form.compactMap { step -> WishStep? in
            // 내가 새로 적은 단계
            guard let before = originalById[step.id] else { return step }
            // 그사이 상대가 지웠다. 삭제가 이긴다(설계 §6.2)
            guard let now = currentById[step.id] else { return nil }
            return WishStep(
                id: step.id,
                title: step.title == before.title ? now.title : step.title,
                isDone: step.isDone == before.isDone ? now.isDone : step.isDone,
                order: step.order == before.order ? now.order : step.order
            )
        }
        // 폼에 없는 단계는 내가 지웠거나(열 때 있었다), 상대가 그사이 더한 것이다
        let formIds = Set(form.map(\.id))
        let addedByPartner = current.filter { !formIds.contains($0.id) && originalById[$0.id] == nil }
        return kept + addedByPartner
    }

    private static func byId(_ steps: [WishStep]) -> [String: WishStep] {
        Dictionary(steps.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }
}
