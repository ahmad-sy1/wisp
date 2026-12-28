import SwiftUI

/// The tabs in the expanded panel, in tab-bar order.
enum WispTab: String, CaseIterable, Identifiable {
    case home, mail, agenda, departure, github, whoop, docker, vercel, stripe, resend, calcom, n8n, focus, music, clipboard, notes, system,
        files

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .home: "house"
        case .mail: "envelope"
        case .agenda: "calendar"
        case .departure: "tram"
        case .github: WispGlyph.pullRequest
        case .whoop: "heart"
        case .docker: "cube"
        case .vercel: "icloud.and.arrow.up"
        case .stripe: "creditcard"
        case .resend: "paperplane"
        case .calcom: "calendar.badge.clock"
        case .n8n: "point.3.connected.trianglepath.dotted"
        case .focus: "timer"
        case .music: "music.note"
        case .clipboard: "clipboard"
        case .notes: "pencil.line"
        case .system: "display"
        case .files: "folder"
        }
    }

    /// An integration's tab shows its letters instead of a symbol (board 0.2).
    var letters: String? {
        switch self {
        case .github: "GH"
        case .whoop: "W"
        default: nil
        }
    }

    /// GitHub's badge counts reviews, which can wait; the others are red.
    var badgeColor: Color { self == .github ? Theme.info : Theme.badge }

    var title: String {
        switch self {
        case .home: String(localized: "Home")
        case .mail: String(localized: "Mail")
        case .agenda: String(localized: "Calendar")
        case .departure: String(localized: "Departure")
        case .github: "GitHub"
        case .whoop: "WHOOP"
        case .docker: "Docker"
        case .vercel: String(localized: "Deploys")
        case .stripe: "Stripe"
        case .resend: "Resend"
        case .calcom: "Cal.com"
        case .n8n: "n8n"
        case .focus: String(localized: "Focus")
        case .music: String(localized: "Music")
        case .clipboard: String(localized: "Clipboard")
        case .notes: String(localized: "Notes")
        case .system: String(localized: "System")
        case .files: String(localized: "Files")
        }
    }
}
