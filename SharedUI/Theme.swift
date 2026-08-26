import SwiftUI

enum GrokTheme {
    /// Cool xAI cyan, intentionally distinct from Claude clay and Codex green.
    static let accent = Color(red: 0.22, green: 0.82, blue: 0.86)
    static let mark = Color(red: 0.07, green: 0.09, blue: 0.11)
}

extension Severity {
    var color: Color {
        switch self {
        case .normal: return GrokTheme.accent
        case .warning: return Color(red: 0.88, green: 0.66, blue: 0.16)
        case .high: return Color(red: 0.93, green: 0.42, blue: 0.12)
        case .critical: return Color(red: 0.88, green: 0.20, blue: 0.22)
        }
    }

    var showsWarningGlyph: Bool { self != .normal }
}

struct GrokMark: View {
    var size: CGFloat = 20

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(GrokTheme.mark)
            .overlay {
                Text("G")
                    .font(.system(size: size * 0.52, weight: .heavy, design: .rounded))
                    .foregroundStyle(GrokTheme.accent)
            }
            .frame(width: size, height: size)
    }
}
