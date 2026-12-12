//
//  SaltyLinkInbox.swift
//  Salty
//
//  `salty://` requests made inside the app itself -- by an App Intent's perform() (Open Recipe,
//  Import Recipe from Web) -- waiting for the frontmost main window to act on them exactly as it
//  acts on a link it was opened with (`MainView.open(_:)`), so both routes share one handler and one
//  "isn't in this library" alert. iOS only, in effect: see `open(_:)` for what macOS does instead.
//
//  Why intents don't simply return `OpenURLIntent` on the link: Shortcuts refuses to launch a custom
//  scheme from an intent's result ("The provided URL scheme `salty` is unsupported; launch is
//  prohibited", seen on the iOS 27 simulator, 2026-10-17). An intent that opens the app runs its
//  perform() in the app's own process anyway, so it hands the request over here instead.
//

import Observation
#if os(macOS)
import AppKit
#endif

@MainActor
@Observable
final class SaltyLinkInbox {
    static let shared = SaltyLinkInbox()

    /// What an intent's perform() does with the link it was asked for. On iOS it is left here for the
    /// main window, which always exists. On macOS it is opened as any `salty://` link is -- an in-process
    /// open, not the `OpenURLIntent` result Shortcuts refuses -- so that when no main window is open
    /// (only a shopping list or a library editor, say) the scene makes one; a request left here would
    /// wait for a window nothing creates.
    static func open(_ link: SaltyURL) {
        #if os(macOS)
        shared.openedThroughWorkspace = link
        NSWorkspace.shared.open(link.url)
        #else
        shared.request(link)
        #endif
    }

    /// The request waiting for a window, if any. A newer request replaces an unopened one: only the
    /// last thing asked for is still wanted.
    private(set) var pending: SaltyURL?

    /// Leaves `link` for the frontmost main window.
    func request(_ link: SaltyURL) {
        pending = link
    }

    /// Removes and returns the waiting request, so exactly one window acts on it.
    func take() -> SaltyURL? {
        guard let link = pending else { return nil }
        pending = nil
        return link
    }

    /// macOS: the link an intent last opened through the workspace, until a window claims it.
    @ObservationIgnored private var openedThroughWorkspace: SaltyURL?

    /// Whether `link`, arriving at a window as an opened URL, is the one an intent just opened (on macOS
    /// intents go through a URL; see `open(_:)`), so the window treats it as asked for in Shortcuts
    /// rather than handed over from outside -- Web Import opens without asking first. True once: the
    /// claim is used up. Kept in memory rather than marked in the URL, because a marker in the URL
    /// would let any page or app that opens a `salty://import` link skip the question too.
    func claimIntentLink(_ link: SaltyURL) -> Bool {
        guard openedThroughWorkspace == link else { return false }
        openedThroughWorkspace = nil
        return true
    }
}
