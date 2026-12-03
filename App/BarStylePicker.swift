import SwiftUI

/// 설정 창의 줄 디자인 고르기: 작은 바탕화면 위에 디자인별 줄 모양을 그린 썸네일 5개.
struct BarStylePicker: View {
    typealias Style = TraySettings.BarStyle

    @Binding var selection: Style

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Style.allCases, id: \.self) { style in
                Button { selection = style } label: {
                    VStack(spacing: 5) {
                        preview(style)
                            .overlay {
                                RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(selection == style ? Color.accentColor : .clear, lineWidth: 2)
                            }
                        Text(title(style)).font(.caption)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func title(_ style: Style) -> LocalizedStringKey {
        switch style {
        case .menuBar: "Menu Bar"
        case .solid: "Solid"
        case .notch: "Notch"
        case .capsule: "Capsule"
        case .glass: "Glass"
        }
    }

    private func preview(_ style: Style) -> some View {
        let gap = style.gap / 2
        return ZStack(alignment: .topTrailing) {
            LinearGradient(colors: [.indigo, .purple, .pink], startPoint: .topLeading, endPoint: .bottomTrailing)
            Rectangle().fill(.black.opacity(0.35)).frame(height: 7)
            miniBar(style)
                .padding(.top, 7 + gap)
                .padding(.trailing, gap)
        }
        .frame(height: 44)
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private func miniBar(_ style: Style) -> some View {
        let dots = HStack(spacing: 3) {
            ForEach(0..<3, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 1).frame(width: 4, height: 4)
            }
        }
        .foregroundStyle(style == .notch ? Color.white : Color.primary)
        .frame(width: 34, height: 9)
        let tab = UnevenRoundedRectangle(bottomLeadingRadius: 4)
        return Group {
            switch style {
            case .menuBar: dots.background(.regularMaterial, in: tab)
            case .solid: dots.background(Color(nsColor: .windowBackgroundColor), in: tab)
            case .notch: dots.background(.black, in: UnevenRoundedRectangle(bottomLeadingRadius: 5))
            case .capsule: dots.background(.regularMaterial, in: Capsule()).overlay(Capsule().stroke(.separator))
            case .glass:
                dots.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 3))
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(.white.opacity(0.5)))
            }
        }
    }
}
