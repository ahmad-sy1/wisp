import SwiftUI

/// What an alert peek shows (boards *Peek · container gecrasht*, *Peek · deploy mislukt*):
/// a tile, a title with context, one line from the log, and up to three keys.
struct PeekAlert {
    struct Action {
        let title: String
        var primary = false
        let run: @MainActor () -> Void
    }

    let symbol: String
    let color: Color
    /// Bold: "api crashed".
    let title: String
    /// Grey after the title: "rihlah · exit 1".
    let context: String
    /// Monospaced, one line: the error.
    let detail: String?
    /// The first is the white key. *Later* is added at the end.
    let actions: [Action]
}

struct AlertPeek: View {
    let alert: PeekAlert
    @ObservedObject var model: NotchModel

    var body: some View {
        VStack(spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                RoundedRectangle(cornerRadius: Theme.buttonCorner, style: .continuous)
                    .fill(Theme.control)
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.buttonCorner, style: .continuous)
                            .strokeBorder(Theme.lineStrong, lineWidth: 1)
                    )
                    .frame(width: 32, height: 32)
                    .overlay(
                        Image.wisp(alert.symbol)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(alert.color)
                    )
                VStack(alignment: .leading, spacing: 2) {
                    (Text(verbatim: alert.title).font(.system(size: 15, weight: .semibold))
                        + Text(verbatim: alert.context.isEmpty ? "" : " · \(alert.context)")
                        .font(.system(size: 15))
                        .foregroundColor(Theme.textSecondary))
                        .lineLimit(1)
                    if let detail = alert.detail {
                        Text(verbatim: detail)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 6) {
                ForEach(Array(alert.actions.prefix(2).enumerated()), id: \.offset) { _, action in
                    Button(action.title) {
                        model.onCollapse()
                        action.run()
                    }
                    .buttonStyle(PeekButtonStyle(primary: action.primary))
                }
                Button("Later") { model.onCollapse() }
                    .buttonStyle(PeekButtonStyle(primary: false))
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 38)
        .padding(.bottom, 14)
        .foregroundStyle(Theme.textPrimary)
    }
}
