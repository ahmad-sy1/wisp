import SwiftUI

/// Filled keys of the Docker and Vercel tabs: white for the one next step, red when that step
/// fixes something broken, grey for the rest.
struct FillButtonStyle: ButtonStyle {
    enum Kind { case primary, danger, secondary }

    var kind: Kind = .secondary
    var height: CGFloat = 26

    func makeBody(configuration: Configuration) -> some View {
        FillLabel(configuration: configuration, kind: kind, height: height)
    }

    private struct FillLabel: View {
        let configuration: ButtonStyleConfiguration
        let kind: Kind
        let height: CGFloat
        @Environment(\.isEnabled) private var isEnabled
        @State private var hovered = false

        var body: some View {
            configuration.label
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .foregroundStyle(text)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(
                    RoundedRectangle(cornerRadius: Theme.buttonCorner, style: .continuous).fill(fill)
                )
                .opacity(configuration.isPressed ? 0.8 : 1)
                .contentShape(Rectangle())
                .onHover { hovered = $0 }
        }

        private var text: Color {
            guard isEnabled else { return Theme.textDisabled }
            switch kind {
            case .primary: return .black
            case .danger, .secondary: return Theme.textPrimary
            }
        }

        private var fill: Color {
            guard isEnabled else { return Theme.control }
            switch kind {
            case .primary: return hovered ? Theme.textLabel : .white
            case .danger: return hovered ? Theme.redText : Theme.badge
            case .secondary: return hovered ? Theme.activeTab : Theme.controlHover
            }
        }
    }
}

/// The square key next to a wide one (stop).
struct SquareButton: View {
    let symbol: String
    let label: String
    var height: CGFloat = 26
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .frame(width: height + 2, height: height)
                .background(
                    RoundedRectangle(cornerRadius: Theme.buttonCorner, style: .continuous)
                        .fill(hovered ? Theme.activeTab : Theme.controlHover)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
        .onHover { hovered = $0 }
    }
}

/// The bar that takes the tab bar's place in a detail view: back, then where you are.
struct DetailBar: View {
    let parent: String
    let title: String
    var trailing: String?
    let back: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: back) {
                Image(systemName: "chevron.left").font(.system(size: 12, weight: .semibold))
            }
            .buttonStyle(IconButtonStyle())
            .accessibilityLabel(Text("Back"))
            HStack(spacing: 8) {
                if !parent.isEmpty {
                    Text(verbatim: parent)
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.textSecondary)
                }
                if let trailing {
                    // Vercel: "website  Production · main".
                    Text(verbatim: title).font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(verbatim: trailing).font(.system(size: 14)).foregroundStyle(Theme.textSecondary)
                } else {
                    Text(verbatim: "/").font(.system(size: 15)).foregroundStyle(Theme.textFaint)
                    Text(verbatim: title).font(.system(size: 15, weight: .semibold))
                }
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
    }
}

/// A coloured dot and a state in words ("Exited · code 1", "Build failed").
struct StateLine: View {
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 7) {
            Circle().fill(color == Theme.redText ? Theme.badge : color).frame(width: 8, height: 8)
            Text(text)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(color)
                .lineLimit(1)
        }
    }
}

/// Label and value rows under the state line.
struct FactRows: View {
    let facts: [(String, String)]

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 3) {
            ForEach(Array(facts.enumerated()), id: \.offset) { _, fact in
                GridRow {
                    Text(fact.0).foregroundStyle(Theme.textSecondary)
                    Text(verbatim: fact.1).foregroundStyle(Theme.textPrimary).lineLimit(1).truncationMode(.middle)
                }
            }
        }
        .font(.system(size: 12.5))
    }
}

/// The last lines of a log in a card, newest at the bottom, coloured by what they say.
struct LogCard: View {
    struct Line: Identifiable {
        let id: Int
        let text: String
        let tone: LogText.Tone
    }

    let title: String
    var trailing: String?
    let lines: [Line]
    var empty: String = String(localized: "Nothing logged yet")

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.textSecondary)
                    Spacer(minLength: 8)
                    if let trailing {
                        Text(verbatim: trailing).font(.system(size: 12.5)).foregroundStyle(Theme.textSecondary)
                            .monospacedDigit()
                    }
                }
                if lines.isEmpty {
                    Text(empty)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textFaint)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        Spacer(minLength: 0)
                        ForEach(lines) { line in
                            Text(verbatim: line.text)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(color(line.tone))
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .clipped()
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func color(_ tone: LogText.Tone) -> Color {
        switch tone {
        case .normal: Theme.textSecondary
        case .warning: Theme.warning
        case .error: Theme.redText
        }
    }
}

/// A big centred message in a card, with keys under it (*Docker isn't running*).
struct CenteredStateCard<Actions: View>: View {
    let symbol: String
    let title: String
    let message: String
    @ViewBuilder var actions: Actions

    var body: some View {
        Card {
            VStack(spacing: 0) {
                Image.wisp(symbol)
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .padding(.top, 9)
                Text(message)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.top, 4)
                HStack(spacing: 6) { actions }
                    .fixedSize()
                    .padding(.top, 12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

enum Elapsed {
    /// "just now", "4 min ago", "2 h ago", "3 d ago".
    static func ago(_ date: Date, now: Date = Date()) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        switch seconds {
        case ..<60: return String(localized: "just now")
        case ..<3600: return String(localized: "\(seconds / 60) min ago")
        case ..<86_400: return String(localized: "\(seconds / 3600) h ago")
        default: return String(localized: "\(seconds / 86_400) d ago")
        }
    }

    /// "42 s", "12 min", "2 h", "3 d".
    static func span(_ date: Date, now: Date = Date()) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        switch seconds {
        case ..<60: return String(localized: "\(seconds) s")
        case ..<3600: return String(localized: "\(seconds / 60) min")
        case ..<86_400: return String(localized: "\(seconds / 3600) h")
        default: return String(localized: "\(seconds / 86_400) d")
        }
    }

    /// "0:42", "12:05": a timer.
    static func clock(_ seconds: Int) -> String {
        let seconds = max(0, seconds)
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
