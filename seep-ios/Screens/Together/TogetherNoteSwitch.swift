import SwiftUI

/// 소감 시트의 "민준님과 바꿔 보기" 카드 (GH-223 R-1~R-4). `category-track` 바탕 + 시스템 토글(tint `tennis-green`)
struct TogetherNoteSwitch: View {
    let exchange: FinishNoteViewModel.Exchange
    let onChange: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: Binding(get: { exchange.isOn }, set: onChange)) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: Strings.Together.Note.switchTitleFormat(TogetherName.display(exchange.partnerName)))
                        .font(.appleBold(size: 15))
                        .foregroundStyle(Color.gray5)
                    Text(verbatim: hint)
                        .font(.appleRegular(size: 13))
                        .lineSpacing(3)
                        .foregroundStyle(Color.gray4)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .tint(Color.tennisGreen)
            .disabled(!exchange.canTurnOn)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(Color.categoryTrack, in: RoundedRectangle(cornerRadius: 12))
            if exchange.hasForbiddenWord {
                Text(Strings.Together.Note.switchForbidden)
                    .font(.appleMedium(size: 12))
                    .foregroundStyle(Color.optionRed)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var hint: String {
        exchange.hasPartnerLeft
            ? Strings.Together.Note.switchLeftFormat(TogetherName.display(exchange.partnerName))
            : Strings.Together.Note.switchHint
    }
}
