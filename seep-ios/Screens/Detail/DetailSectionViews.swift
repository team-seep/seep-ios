import SwiftUI

/// 단계 체크 행 목록 (GH-5, GH-59 R-6). 체크 24pt + 제목 Regular 16, 완료면 `gray4` 취소선. 행 사이 구분선 없음
struct DetailStepsBody: View {
    let steps: [WishStep]
    let onTap: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                Button {
                    onTap(index)
                } label: {
                    HStack(spacing: 10) {
                        (step.isDone ? Assets.Icons.icCheckOn : Assets.Icons.icCheckOff).swiftUIImage
                            .resizable()
                            .foregroundStyle(Color.gray3)
                            .frame(width: 24, height: 24)
                        Text(verbatim: step.title)
                            .font(.appleRegular(size: 16))
                            .foregroundStyle(step.isDone ? Color.gray4 : Color.gray5)
                            .strikethrough(step.isDone, color: .gray4)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        if let checkerName = checkerName(step) {
                            Text(verbatim: checkerName)
                                .font(.appleSemiBold(size: 12))
                                .foregroundStyle(Color.gray4)
                                .lineLimit(1)
                                .fixedSize()
                        }
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(step.isDone ? [.isButton, .isSelected] : .isButton)
            }
        }
    }
}

extension DetailStepsBody {
    /// 같이 하는 단계를 체크한 사람 (GH-201). 혼자 싶이면 nil
    private func checkerName(_ step: WishStep) -> String? {
        guard step.isDone else { return nil }
        switch step.checker {
        case .me: return Strings.Together.Detail.checkedByMe
        case .partner(let name): return TogetherName.display(name)
        case nil: return nil
        }
    }
}

/// 예산 항목 목록 (GH-181 R-4): 이름 Regular 16 `gray5` 왼쪽, 금액 Regular 16 `gray4` 오른쪽. 항목이 없으면(합계만) 그리지 않는다
struct DetailBudgetBody: View {
    let items: [WishBudgetItem]
    let currency: String

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(items) { item in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(verbatim: item.title)
                            .font(.appleRegular(size: 16))
                            .foregroundStyle(Color.gray5)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Text(verbatim: AmountFormatter.money(item.amount, currency: currency))
                            .font(.appleRegular(size: 16))
                            .foregroundStyle(Color.gray4)
                    }
                    .frame(minHeight: 36)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

/// 모은 돈 본문 (GH-16, GH-59 R-6): 큰 금액 ExtraBold 22 + "/ 목표" · 진행 바 · 남은 금액 문구 · 적금 계획 줄(GH-121) · 기록 목록
struct DetailSavingsBody: View {
    let progress: WishSavingProgress
    /// 다 모았을 때 문구. 카테고리마다 다르다 (GH-181 R-5)
    let completedMessage: String
    let savings: [WishSaving]
    private var currency: String { progress.currency }
    /// 적금 계획 줄. nil 이면 그리지 않는다 (GH-121 R-1)
    var planRow: SavingPlanText.Row?
    var onPlan: () -> Void = {}
    /// nil 이면 기록 지우기 버튼을 그리지 않는다(보내준 싶 보기 전용, GH-132 R-7)
    let onDelete: ((String) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            (Text(AmountFormatter.money(progress.savedAmount, currency: progress.currency))
                .font(.appleExtraBold(size: 22))
                .foregroundStyle(Color.gray5)
             + Text(verbatim: " " + Strings.Detail.Saving.targetFormat(AmountFormatter.money(progress.targetAmount, currency: progress.currency)))
                .font(.appleRegular(size: 14))
                .foregroundStyle(Color.gray4))
            ThinProgressBar(ratio: progress.ratio)
                .padding(.top, 10)
            message
                .padding(.top, 8)
            if let planRow {
                DetailSavingPlanRow(row: planRow, onTap: onPlan)
                    .padding(.top, 20)
            }
            if !savings.isEmpty {
                VStack(spacing: 0) {
                    ForEach(savings, id: \.id) { saving in
                        recordRow(saving)
                    }
                }
                .padding(.top, planRow == nil ? 12 : 16)
            }
        }
    }

    @ViewBuilder
    private var message: some View {
        if progress.isCompleted {
            Text(verbatim: completedMessage)
                .font(.appleBold(size: 14))
                .foregroundStyle(Color.seepBlue)
        } else {
            let remainingText = AmountFormatter.money(progress.remainingAmount, currency: progress.currency)
            let message = Strings.Detail.Saving.remainingFormat(remainingText)
            if let range = message.range(of: remainingText) {
                (Text(verbatim: String(message[..<range.lowerBound])).foregroundStyle(Color.gray5)
                 + Text(verbatim: remainingText).font(.appleBold(size: 14)).foregroundStyle(Color.seepBlue)
                 + Text(verbatim: String(message[range.upperBound...])).foregroundStyle(Color.gray5))
                    .font(.appleRegular(size: 14))
            } else {
                Text(verbatim: message)
                    .font(.appleRegular(size: 14))
                    .foregroundStyle(Color.gray5)
            }
        }
    }

    private func recordRow(_ saving: WishSaving) -> some View {
        HStack(spacing: 0) {
            Text(verbatim: DisplayDate.fixed(saving.createdAt, pattern: "MM.dd"))
                .font(.appleRegular(size: 14))
                .foregroundStyle(Color.gray4)
                .frame(width: 56, alignment: .leading)
            Text(Strings.Detail.Saving.recordFormat(AmountFormatter.money(saving.amount, currency: currency)))
                .font(.appleRegular(size: 14))
                .foregroundStyle(Color.gray5)
            Spacer(minLength: 0)
            if let onDelete {
                Button {
                    onDelete(saving.id)
                } label: {
                    Assets.Icons.icClose.swiftUIImage
                        .renderingMode(.template)
                        .foregroundStyle(Color.gray3)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, -10)
                .accessibilityLabel(Text(Strings.Detail.Saving.delete))
            }
        }
        .frame(height: 36)
    }
}

/// 상세 링크 줄 (GH-59 R-6): 36pt 썸네일 + 제목 SemiBold 16/24 + 도메인 14/20 `gray4`.
/// 상태 규칙은 GH-29 — 불러오는 중 스켈레톤, 이미지 없음 photo 심볼, 실패 link 심볼 + 안내 문구
struct DetailLinkBody: View {
    let preview: WishLinkPreviewState
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                LinkThumbnail(imageData: thumbnailData, placeholderSymbol: placeholderSymbol)
                if isLoading {
                    VStack(alignment: .leading, spacing: 8) {
                        skeletonBar(widthRatio: 0.8)
                        skeletonBar(widthRatio: 0.45)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: titleText)
                            .font(.appleSemiBold(size: 16))
                            .foregroundStyle(Color.gray5)
                            .lineLimit(1)
                            .frame(height: 24)
                        Text(verbatim: subtitleText)
                            .font(.appleRegular(size: 14))
                            .foregroundStyle(Color.gray4)
                            .lineLimit(1)
                            .frame(height: 20)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isLink)
        .accessibilityHint(Text(Strings.Detail.Link.openAccessibility))
    }

    private var isLoading: Bool {
        if case .loading = preview { return true }
        return false
    }

    private var thumbnailData: Data? {
        if case .loaded(let linkPreview) = preview { return linkPreview.imageData }
        return nil
    }

    private var placeholderSymbol: String? {
        switch preview {
        case .loaded: return "photo"
        case .failed: return "link"
        case .loading, .hidden: return nil
        }
    }

    private var titleText: String {
        switch preview {
        case .loaded(let linkPreview):
            let title = linkPreview.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return title.isEmpty ? linkPreview.domain : title
        case .failed(let domain), .loading(let domain):
            return domain
        case .hidden:
            return ""
        }
    }

    private var subtitleText: String {
        switch preview {
        case .loaded(let linkPreview): return linkPreview.domain
        case .failed: return Strings.Detail.Link.previewFailed
        case .loading, .hidden: return ""
        }
    }

    private func skeletonBar(widthRatio: CGFloat) -> some View {
        GeometryReader { proxy in
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.gray2)
                .frame(width: proxy.size.width * widthRatio, height: 10)
        }
        .frame(height: 10)
    }
}

/// 장소 본문 (GH-31, GH-59 R-6): 장소 이름 SemiBold 16 · 주소 14 `gray4`. 없으면 파란 글자 "＋ 장소 붙이기". 길게 눌러 지우기.
/// 장소가 있고 `nearbyAlert`가 있으면 아래에 "근처에 가면 알려줘요" 토글 한 줄 (GH-126 R-2)
struct DetailPlaceBody: View {
    /// 근처 알림 토글 값과 바꾸기. nil 이면 토글을 그리지 않는다(완료한 위시 등)
    struct NearbyAlert {
        let isOn: Bool
        let onChange: (Bool) -> Void
    }

    let place: WishPlace?
    var nearbyAlert: NearbyAlert?
    let onAdd: () -> Void
    /// nil 이면 길게 눌러 지우기를 두지 않는다(보내준 싶 보기 전용, GH-132 R-7)
    let onDelete: (() -> Void)?

    var body: some View {
        if let place {
            VStack(alignment: .leading, spacing: 20) {
                placeInfo(place)
                if let nearbyAlert {
                    NearbyAlertToggleRow(nearbyAlert: nearbyAlert)
                }
            }
        } else {
            TextActionButton(title: Strings.Detail.Section.placeAdd, action: onAdd)
        }
    }

    private func placeInfo(_ place: WishPlace) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: place.name)
                .font(.appleSemiBold(size: 16))
                .foregroundStyle(Color.gray5)
            if !place.address.isEmpty {
                Text(verbatim: place.address)
                    .font(.appleRegular(size: 14))
                    .foregroundStyle(Color.gray4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .contextMenu {
            if let onDelete {
                Button(role: .destructive, action: onDelete) {
                    Label {
                        Text(Strings.Detail.Place.delete)
                    } icon: {
                        Image(systemName: "trash")
                    }
                }
            }
        }
    }
}

/// "근처에 가면 알려줘요" + 보조 문구(Medium 12 `gray4`) + 시스템 토글(tint `tennis-green`) (GH-126 R-2).
/// 토글 값은 ViewModel 이 정한다 — 권한 거부·한도면 켜지지 않고 꺼진 채로 돌아온다
private struct NearbyAlertToggleRow: View {
    let nearbyAlert: DetailPlaceBody.NearbyAlert

    var body: some View {
        Toggle(isOn: Binding(get: { nearbyAlert.isOn }, set: { nearbyAlert.onChange($0) })) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Strings.Detail.Place.NearbyAlert.title)
                    .font(.appleRegular(size: 16))
                    .foregroundStyle(Color.gray5)
                Text(Strings.Detail.Place.NearbyAlert.caption)
                    .font(.appleMedium(size: 12))
                    .foregroundStyle(Color.gray4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(Color.tennisGreen)
    }
}

/// 사진 본문 (GH-36, GH-59 R-6): 16:9 사진(라운드 12). 없으면 파란 글자 "＋ 사진 붙이기" 한 줄.
/// 빈 자리는 이룬 싶 탭 상세에만 있다 — 나머지는 작성/수정 문서에서 붙인다 (GH-61 R-9, R-12)
struct DetailPhotoBody: View {
    let photoURL: URL?
    var onAdd: (() -> Void)?

    var body: some View {
        if let image = photoURL.flatMap({ DetailImageDecoder.cgImage(url: $0) }) {
            PhotoFrame(image: image)
        } else if let onAdd {
            // 파일이 없거나 읽지 못하면 빈 상태로 보여준다 (GH-36 R-7)
            TextActionButton(title: Strings.Detail.Photo.add, action: onAdd)
        }
    }
}

/// 16:9로 잘라 보여주는 사진 (상세 사진 섹션·문서 사진 블록)
struct PhotoFrame: View {
    let image: CGImage

    var body: some View {
        Color.gray2
            .aspectRatio(16 / 9, contentMode: .fit)
            .overlay {
                // scaledToFill 로 넘친 부분은 clipShape 로 안 보일 뿐 터치는 받는다.
                // 세로로 긴 사진이 위 섹션(일지·링크 등)의 버튼을 덮어 눌리지 않게 막는다 (GH-95)
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFill()
                    .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .accessibilityElement()
            .accessibilityLabel(Text(Strings.Detail.Photo.title))
    }
}
