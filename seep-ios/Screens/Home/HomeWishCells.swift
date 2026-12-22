import SwiftUI

/// 홈 리스트 셀. 흰 카드 높이 70·라운드 12, 이모지 36 → 제목(+핀) / D-day·해시태그·단계 진행도 → 체크.
/// 완료 흐름 중인 줄은 내용을 0.5로 흐리고 제목에 gray4 취소선 (디자인 시스템 WishListCell)
struct HomeWishRow: View {
    let item: HomeWishItem
    let onToggle: () -> Void
    /// 다음 단계 칩 (GH-142 R-3)
    let onCheckNextStep: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Text(verbatim: item.wish.emoji)
                .font(.system(size: 36))
                .opacity(contentOpacity)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 4) {
                    HomeWishTitle(title: item.wish.title, isFinished: item.wish.isSuccess, lineLimit: 1)
                    if item.isTogether {
                        HomeTogetherIcon()
                    }
                    if item.isPinned {
                        HomePinIcon()
                    }
                }
                badgeLine
            }
            .opacity(contentOpacity)
            // 뱃지 줄의 ViewThatFits 때문에 HStack 이 남는 폭을 Spacer 와 반씩 나눠, 자리가 있어도 제목이 잘리고
            // 태그가 빠졌다("Added 2 years ago", GH-133 TC-15). 글 칸이 먼저 폭을 받는다
            .layoutPriority(1)
            Spacer(minLength: 0)
            HomeCheckButton(isChecked: item.wish.isSuccess, size: nil, action: onToggle)
        }
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .frame(height: HomeLayout.listRowHeight)
        .background(Color.gray1, in: RoundedRectangle(cornerRadius: 12))
        .contentShape(RoundedRectangle(cornerRadius: 12))
    }

    private var contentOpacity: Double {
        item.wish.isSuccess ? 0.5 : 1
    }

    @ViewBuilder
    private var badgeLine: some View {
        if let finishNote = item.finishNote {
            // 소감이 있으면 뱃지 줄 대신 소감 한 줄 (GH-25 R-5)
            Text(verbatim: Strings.Home.FinishNote.cellFormat(finishNote))
                .font(.appleMedium(size: 12))
                .foregroundStyle(Color.gray4)
                .lineLimit(1)
        } else if let partnerName = item.finishedPartnerName {
            HomePartnerFinishedLine(partnerName: partnerName, action: onToggle)
        } else {
            if item.nextStep != nil {
                // 다음 단계 칩이 있으면 태그 뱃지를 빼고 칩 제목이 남은 폭에서 말줄임된다 (GH-142 R-7)
                badgeRow(showsTag: false, showsProgress: true)
            } else if item.inProgressDays == nil, item.waitingSince == nil {
                badgeRow(showsTag: true, showsProgress: true)
            } else {
                // 하는 중 싶은 "n일째"가, 날짜 없는 싶은 "담은 지 n개월"이 붙어 폭이 모자랄 수 있다.
                // 태그 뱃지가 먼저 빠진다 (GH-143 R-5, GH-133 R-1)
                ViewThatFits(in: .horizontal) {
                    badgeRow(showsTag: true, showsProgress: true).fixedSize(horizontal: true, vertical: false)
                    badgeRow(showsTag: false, showsProgress: true).fixedSize(horizontal: true, vertical: false)
                    badgeRow(showsTag: false, showsProgress: false).fixedSize(horizontal: true, vertical: false)
                }
            }
        }
    }

    private func badgeRow(showsTag: Bool, showsProgress: Bool) -> some View {
        HStack(spacing: 7) {
            HomeDdayBadge(endDate: item.wish.endDate, deadlineKind: item.wish.deadlineKind, waitingSince: item.waitingSince)
            if let days = item.inProgressDays {
                HomeInProgressDays(days: days)
            }
            if showsTag, let tag = item.tagText {
                TagBadges(text: tag, extraCount: item.extraTagCount)
            }
            if showsProgress, let progress = item.stepProgress {
                if let nextStep = item.nextStep {
                    HomeNextStepChip(step: nextStep, progress: progress, action: onCheckNextStep)
                } else {
                    HomeStepProgress(progress: progress)
                        .padding(.leading, 2)
                }
            }
        }
    }
}

/// 홈 그리드 셀. 높이 = 폭 × 1.09. 사진이 있으면 위에 사진(92), 이모지는 사진 아래 모서리의 흰 원 (GH-36 R-6)
struct HomeWishTile: View {
    let item: HomeWishItem
    let thumbnail: CGImage?
    let onToggle: () -> Void
    /// 다음 단계 칩 (GH-142 R-6)
    let onCheckNextStep: () -> Void
    let onNeedThumbnail: (Int) -> Void

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                Color.gray1
                if hasPhoto {
                    photoLayout(width: proxy.size.width)
                } else {
                    defaultLayout
                }
                if item.isPinned || item.isTogether {
                    HStack(spacing: 6) {
                        if item.isTogether { HomeTogetherIcon() }
                        if item.isPinned { HomePinIcon() }
                    }
                        .padding(.top, hasPhoto ? HomeGridLayout.Photo.height + 8 : 24)
                        .padding(.trailing, 14)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                HomeCheckButton(isChecked: item.wish.isSuccess, size: 30, action: onToggle)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(.trailing, 7)
                    .padding(.bottom, 7)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .onAppear {
                guard item.photoFileName != nil, thumbnail == nil else { return }
                let width = proxy.size.width > 0 ? proxy.size.width : HomeGridLayout.columnWidthUnit
                onNeedThumbnail(Int((width * displayScale * HomeGridLayout.Photo.thumbnailScale).rounded(.up)))
            }
        }
        .aspectRatio(1 / HomeGridLayout.heightRatio, contentMode: .fit)
        .contentShape(RoundedRectangle(cornerRadius: 12))
    }

    /// 사진 이름이 있어도 썸네일을 못 읽으면(파일 없음) 사진 없는 셀로 그린다 (GH-36 R-7)
    private var hasPhoto: Bool {
        item.photoFileName != nil && thumbnail != nil
    }

    private var contentOpacity: Double {
        item.wish.isSuccess ? 0.5 : 1
    }

    private var defaultLayout: some View {
        HomeGridTileContent(emoji: item.wish.emoji) {
            HomeWishTitle(title: item.wish.title, isFinished: item.wish.isSuccess, lineLimit: 2)
        } bottom: {
            bottomBadges
        }
        .opacity(contentOpacity)
    }

    private func photoLayout(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                if let thumbnail {
                    Image(decorative: thumbnail, scale: displayScale)
                        .resizable()
                        .scaledToFill()
                        .frame(width: width, height: HomeGridLayout.Photo.height)
                        .clipped()
                        .accessibilityIgnoresInvertColors()
                }
                Text(verbatim: item.wish.emoji)
                    .font(.system(size: HomeGridLayout.Photo.emojiFontSize))
                    .frame(width: HomeGridLayout.Photo.emojiCircleSize, height: HomeGridLayout.Photo.emojiCircleSize)
                    .background(Color.gray1, in: Circle())
                    .padding(.leading, 10)
                    .offset(y: HomeGridLayout.Photo.emojiCircleSize - HomeGridLayout.Photo.emojiCircleOverlap)
            }
            .frame(height: HomeGridLayout.Photo.height)
            HomeWishTitle(title: item.wish.title, isFinished: item.wish.isSuccess, lineLimit: 2)
                .padding(.top, 20)
                .padding(.horizontal, 14)
            Spacer(minLength: 0)
            bottomBadges
                .padding(.horizontal, 14)
                .padding(.bottom, 14)
        }
        .opacity(contentOpacity)
    }

    @ViewBuilder
    private var bottomBadges: some View {
        if let partnerName = item.finishedPartnerName {
            HomePartnerFinishedLine(partnerName: partnerName, isStacked: true, action: onToggle)
                .padding(.trailing, 36)
        } else if let nextStep = item.nextStep, let progress = item.stepProgress {
            nextStepBadges(nextStep: nextStep, progress: progress)
        } else if item.inProgressDays == nil {
            VStack(alignment: .leading, spacing: 6) {
                // 경과 뱃지("담은 지 11개월")는 '일정없음'보다 길다. 칸이 좁으면 진행도를 아래 줄로 내린다 (GH-133 R-1)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 9) {
                        HomeDdayBadge(endDate: item.wish.endDate, deadlineKind: item.wish.deadlineKind, waitingSince: item.waitingSince)
                        progressBadge
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 6) {
                        HomeDdayBadge(endDate: item.wish.endDate, deadlineKind: item.wish.deadlineKind, waitingSince: item.waitingSince)
                        progressBadge
                    }
                }
                if let tag = item.tagText {
                    TagBadges(text: tag, extraCount: item.extraTagCount)
                }
            }
            .padding(.trailing, 36)
        } else {
            inProgressBadges
        }
    }

    /// 칸이 좁아 D-day 옆에 두면 단계 제목이 거의 안 보인다. 칩에 한 줄을 주고 태그는 D-day 줄로 올린다(모자라면 빠진다) (GH-142 R-6)
    private func nextStepBadges(nextStep: WishStep, progress: WishStepProgress) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 9) {
                    ddayAndDays
                    tagBadges
                }
                ddayAndDays
            }
            HomeNextStepChip(step: nextStep, progress: progress, action: onCheckNextStep)
        }
        .padding(.trailing, 36)
    }

    /// D-day + "n일째" · 단계 진행도 / 태그. 칸이 좁으면 진행도를 둘째 줄로 내리고, 그래도 모자라면 태그가 빠진다 (GH-143 R-5)
    private var inProgressBadges: some View {
        ViewThatFits(in: .horizontal) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 9) {
                    ddayAndDays
                    progressBadge
                }
                tagBadges
            }
            VStack(alignment: .leading, spacing: 6) {
                ddayAndDays
                HStack(spacing: 9) {
                    progressBadge
                    tagBadges
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                ddayAndDays
                progressBadge
            }
        }
        .padding(.trailing, 36)
    }

    /// D-day + "n일째". 경과 뱃지("Added 2 years ago")와 같이 한 줄에 못 들어가면 두 줄로 쌓는다 (GH-133 R-1)
    private var ddayAndDays: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 9) {
                HomeDdayBadge(endDate: item.wish.endDate, deadlineKind: item.wish.deadlineKind, waitingSince: item.waitingSince)
                if let days = item.inProgressDays {
                    HomeInProgressDays(days: days)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 6) {
                HomeDdayBadge(endDate: item.wish.endDate, deadlineKind: item.wish.deadlineKind, waitingSince: item.waitingSince)
                if let days = item.inProgressDays {
                    HomeInProgressDays(days: days)
                }
            }
        }
    }

    @ViewBuilder
    private var progressBadge: some View {
        if let progress = item.stepProgress {
            HomeStepProgress(progress: progress)
                .fixedSize(horizontal: true, vertical: false)
        }
    }

    @ViewBuilder
    private var tagBadges: some View {
        if let tag = item.tagText {
            TagBadges(text: tag, extraCount: item.extraTagCount)
                .fixedSize(horizontal: true, vertical: false)
        }
    }
}

/// 사진 없는 그리드 셀 내용: 이모지 36 → 제목 → 아래 뱃지, 안쪽 14.
/// 홈 위시 타일과 새해 챌린지 예시 타일(GH-166 검수 피드백)이 같이 쓴다
struct HomeGridTileContent<Title: View, Bottom: View>: View {
    let emoji: String
    @ViewBuilder let title: Title
    @ViewBuilder let bottom: Bottom

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: emoji)
                .font(.system(size: 36))
            title
            Spacer(minLength: 0)
            bottom
        }
        .padding(14)
    }
}

extension View {
    /// 홈 그리드 셀 틀: 높이 = 폭 × 1.09, 흰 카드 라운드 12 (`HomeWishTile`과 같은 크기)
    func homeGridTileFrame() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.gray1)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .aspectRatio(1 / HomeGridLayout.heightRatio, contentMode: .fit)
            .contentShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// 위시 제목. 완료 흐름 중이면 gray4 취소선.
/// `Wish`를 통째로 받지 않는다 — `Wish ==`는 id 만 비교해 상대가 제목을 고쳐도 다시 그리지 않는다 (GH-201)
struct HomeWishTitle: View {
    let title: String
    let isFinished: Bool
    let lineLimit: Int

    var body: some View {
        Text(verbatim: title)
            .font(.appleSemiBold(size: 16))
            .foregroundStyle(Color.gray5)
            .strikethrough(isFinished, color: .gray4)
            .lineLimit(lineLimit)
            .multilineTextAlignment(.leading)
    }
}

/// 고정 핀 (GH-33 R-7)
struct HomePinIcon: View {
    var body: some View {
        Image(systemName: "pin.fill")
            .font(.system(size: 14))
            .foregroundStyle(Color.gray4)
            .accessibilityLabel(Text(Strings.Home.Pin.pin))
    }
}

/// 상대와 같이 이루는 싶 (GH-201). 고정 핀과 같은 크기·색
struct HomeTogetherIcon: View {
    var body: some View {
        Image(systemName: "person.2.fill")
            .font(.system(size: 12))
            .foregroundStyle(Color.gray4)
            .accessibilityLabel(Text(Strings.Together.Home.accessibility))
    }
}

/// "지은님이 이뤘다고 했어요 · 나도 이뤘어요" (GH-201). 뱃지 줄 자리에 그린다. 버튼은 체크 버튼과 같은 이루기 흐름을 연다
struct HomePartnerFinishedLine: View {
    let partnerName: String
    /// 그리드는 칸이 좁아 두 줄로 쌓는다
    var isStacked = false
    let action: () -> Void

    var body: some View {
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 6))
        layout {
            Text(verbatim: Strings.Together.Finished.lineFormat(TogetherName.display(partnerName)))
                .font(.appleMedium(size: 12))
                .foregroundStyle(Color.gray4)
                .lineLimit(isStacked ? 2 : 1)
            Button(action: action) {
                Text(Strings.Together.Finished.meToo)
                    .font(.appleBold(size: 12))
                    .foregroundStyle(Color.seepBlue)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(height: 20)
                    // 보이는 글보다 아래로 넓혀 누르기 쉽게 한다 (다음 단계 칩과 같은 규칙)
                    .contentShape(HitArea(bottom: 23))
            }
            .buttonStyle(.plain)
        }
    }
}

/// D-day 뱃지(앱 문구). 기간 기한이면 기간 이름 (GH-118 R-4), 날짜 없는 진행 중 싶이면 "담은 지 2년" (GH-133 R-1).
/// `Wish`를 통째로 받지 않는다 — `Wish ==`는 id 만 비교해 기한을 바꿔도 SwiftUI 가 뱃지를 다시 그리지 않는다
struct HomeDdayBadge: View {
    let endDate: Date?
    let deadlineKind: DeadlineKind
    var waitingSince: WaitingSince?

    var body: some View {
        DdayBadge(
            style: DdayBadgeStyle(endDate: endDate, deadlineKind: deadlineKind),
            farFutureText: Strings.homeInFarFurture,
            noDateText: waitingSince?.badgeText ?? Strings.homeNoDeanline
        )
        // "Added 11 months ago"처럼 긴 번역이 좁은 그리드 칸(작은 기기)에서 두 줄로 꺾이지 않게 한 줄로 줄인다 (GH-133 R-5)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
}

/// 하는 중 싶의 "● n일째". 뱃지 배경 없이 점 + Bold 11 `gray4` (GH-143 R-5)
struct HomeInProgressDays: View {
    let days: Int

    var body: some View {
        HStack(spacing: 4) {
            InProgressDot()
            Text(verbatim: Strings.Home.InProgress.daysFormat(days))
                .font(.appleBold(size: 11))
                .foregroundStyle(Color.gray4)
                .lineLimit(1)
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Strings.Home.InProgress.daysAccessibilityFormat(days)))
    }
}

/// 단계 진행도: 32×4 바 + "n/m" (GH-5)
struct HomeStepProgress: View {
    let progress: WishStepProgress

    var body: some View {
        HStack(spacing: 4) {
            Capsule()
                .fill(Color.gray2_5)
                .frame(width: 32, height: 4)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(Color.tennisGreen)
                        .frame(width: 32 * min(max(progress.ratio, 0), 1), height: 4)
                }
            Text(verbatim: Strings.Home.stepProgressFormat(progress.doneCount, progress.totalCount))
                .font(.appleBold(size: 11))
                .foregroundStyle(Color.gray4)
        }
    }
}

/// 다음 단계 칩: 체크 원 + 단계 제목(한 줄 말줄임) + "n/m". 누르면 그 단계만 체크한다 (GH-142 R-1, R-3)
/// 보이는 칩은 높이 20이고, 터치 영역은 위아래로 넓혀 44를 맞춘다
struct HomeNextStepChip: View {
    let step: WishStep
    let progress: WishStepProgress
    let action: () -> Void

    private static let height: CGFloat = 20
    /// 바로 위가 제목 줄이라 위로는 넓히지 않는다(제목 탭은 상세로, R-3). 아래로만 넓혀 약 44를 맞춘다.
    /// 리스트 셀(70) 아래 간격(10)을 넘어 다음 셀까지 닿지 않게 23에서 멈춘다
    private static let touchBottomExtension: CGFloat = 23

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Circle()
                    .strokeBorder(Color.gray3, lineWidth: 1.5)
                    .frame(width: 12, height: 12)
                Text(verbatim: step.title)
                    .font(.appleSemiBold(size: 12))
                    .foregroundStyle(Color.gray5)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(verbatim: Strings.Home.stepProgressFormat(progress.doneCount, progress.totalCount))
                    .font(.appleBold(size: 11))
                    .foregroundStyle(Color.gray4)
                    .fixedSize()
            }
            .padding(.leading, 4)
            .padding(.trailing, 8)
            .frame(height: Self.height)
            .background(Color.gray2, in: Capsule())
            .contentShape(HitArea(bottom: Self.touchBottomExtension))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Strings.Home.NextStep.accessibilityFormat(
            step.title,
            progress.doneCount,
            progress.totalCount
        )))
        .accessibilityAddTraits(.isButton)
        // 폭이 모자라면 D-day·n일째 뱃지보다 칩 제목이 먼저 줄어든다 (R-7)
        .layoutPriority(-1)
    }
}

/// 보이는 칩보다 아래로 넓힌 터치 영역
private struct HitArea: Shape {
    let bottom: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height + bottom))
    }
}

/// 체크 버튼. 터치 영역 44, 아이콘은 `ic_check_off`/`ic_check_on`
struct HomeCheckButton: View {
    let isChecked: Bool
    /// nil 이면 아이콘 원래 크기
    let size: CGFloat?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            icon
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(isChecked ? Strings.Home.finishedAccessibility : Strings.Home.finishAccessibility))
    }

    @ViewBuilder
    private var icon: some View {
        let image = (isChecked ? Assets.Icons.icCheckOn : Assets.Icons.icCheckOff).swiftUIImage
        if let size {
            image.resizable().foregroundStyle(Color.gray3).frame(width: size, height: size)
        } else {
            image.foregroundStyle(Color.gray3)
        }
    }
}
