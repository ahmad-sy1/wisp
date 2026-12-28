import SwiftUI

/// Notion's tab (board 20): the pages edited today, each one click from opening.
struct NotionTab: View {
    @ObservedObject var store: NotionStore
    var openSettings: () -> Void = {}

    var body: some View {
        Group {
            switch store.status {
            case .notConnected, .rejected:
                KeyedStateCard(service: "Notion", status: store.status, openSettings: openNotionSettings)
            case .connecting, .connected:
                if store.pages == nil {
                    Card { ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity) }
                } else {
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        content(store.editedToday(now: context.date))
                    }
                }
            }
        }
        .onAppear { store.setVisible(true, by: "tab") }
        .onDisappear { store.setVisible(false, by: "tab") }
    }

    private func content(_ pages: [NotionDocument]) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                if pages.isEmpty {
                    Text("Nothing edited today")
                        .font(.system(size: 15, weight: .semibold))
                        .padding(.top, 4)
                        .frame(height: 50, alignment: .leading)
                } else {
                    ForEach(Array(pages.prefix(2).enumerated()), id: \.element.id) { index, page in
                        if index > 0 { Rectangle().fill(Theme.cardBorder).frame(height: 1) }
                        PageRow(page: page, editor: page.editedBy.flatMap { store.names[$0] }) { store.open(page) }
                    }
                }
                if pages.count <= 1 {
                    Rectangle().fill(Theme.cardBorder).frame(height: 1).padding(.top, 9)
                    Spacer(minLength: 0)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Only pages shared with the wisp integration show here.")
                        Text("In Notion: ••• → Connections → wisp")
                    }
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func openNotionSettings() {
        SettingsNavigation.shared.page = store.hasKey ? .notion : .integrations
        if !store.hasKey { SettingsNavigation.shared.openSetup(of: .notion) }
        openSettings()
    }
}

/// On the right of the tab bar: *Edited today · 1 page* (board 20).
struct NotionToolbar: View {
    @ObservedObject var store: NotionStore

    var body: some View {
        if store.status == .connected, store.pages != nil {
            let count = store.editedToday().count
            Text(
                count == 1
                    ? String(localized: "Edited today · 1 page")
                    : String(localized: "Edited today · \(store.isCut ? "\(count)+" : "\(count)") pages")
            )
            .font(.system(size: 13))
            .foregroundStyle(Theme.textSecondary)
            .lineLimit(1)
        }
    }
}

private struct PageRow: View {
    let page: NotionDocument
    let editor: String?
    let open: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: Theme.buttonCorner, style: .continuous)
                .fill(Theme.control)
                .frame(width: 32, height: 32)
                .overlay(Image(systemName: "doc.text").font(.system(size: 14)).foregroundStyle(Theme.textSecondary))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: page.title.isEmpty ? String(localized: "Untitled") : page.title)
                    .font(.system(size: 14.5, weight: .bold))
                    .lineLimit(1)
                Text(verbatim: detail)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if page.url != nil {
                Button("Open", action: open)
                    .buttonStyle(OutlinedButtonStyle())
                    .focusable(false)
            }
        }
        .frame(height: 50)
    }

    private var detail: String {
        let edited =
            editor.map { String(localized: "Edited \(page.edited.clockTime) by \($0)") }
            ?? String(localized: "Edited \(page.edited.clockTime)")
        let parent: String? =
            switch page.parent {
            case .workspace: String(localized: "Workspace")
            case .page: String(localized: "In a page")
            case .database: String(localized: "In a database")
            case .other: nil
            }
        return [edited, parent].compactMap { $0 }.joined(separator: " · ")
    }
}

/// Notion on Home (board 16): how many pages were edited today.
struct NotionHomeItem: View {
    let place: HomePlace
    @ObservedObject private var store = NotionStore.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            tile(store.editedToday(now: context.date))
        }
        .onAppear { store.setVisible(true, by: "home") }
        .onDisappear { store.setVisible(false, by: "home") }
    }

    private func tile(_ pages: [NotionDocument]) -> HomeServiceTile {
        let label = String(localized: "Notion · edited today")
        guard store.hasKey else {
            return HomeServiceTile(label: label, value: "–", detail: String(localized: "Not connected"), place: place)
        }
        // The tab has the details; the tile only says something is wrong.
        if case .rejected = store.status {
            return HomeServiceTile(
                label: label, value: "–", detail: String(localized: "Key refused"), detailColor: Theme.redText, place: place)
        }
        return HomeServiceTile(
            label: label, value: store.pages == nil ? "–" : store.isCut ? "\(pages.count)+" : "\(pages.count)",
            detail: pages.count == 1 ? String(localized: "page") : String(localized: "pages"), place: place,
            lines: pages.prefix(3).map { $0.title.isEmpty ? String(localized: "Untitled") : $0.title })
    }
}
