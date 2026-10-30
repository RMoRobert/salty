//
//  ImportInboxWatcher.swift
//  Salty
//
//  Tells the main window that the share extension has just left a page in `ImportInbox`, by way of the
//  Darwin notification `ImportInbox.append` posts. The window reads the inbox when its scene becomes
//  active; this covers a scene that already is -- in iPad Split View or Stage Manager, Salty stays
//  `.active` while Safari's share sheet runs beside it, so without this the page waited until the app
//  had been put away and brought back.
//

#if os(iOS)
import Foundation
import Observation

@MainActor
@Observable
final class ImportInboxWatcher {
    static let shared = ImportInboxWatcher()

    /// Bumped once per notification; `MainView` watches it and takes the next page from the inbox.
    private(set) var appendCount = 0

    private init() {
        guard let name = ImportInbox.didAppendNotificationName else { return }
        // Unretained: the one instance lives as long as the app, and the callback can carry no closure
        // context, only this pointer.
        let observer = Unmanaged.passUnretained(self).toOpaque()
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(), observer,
            { _, observer, _, _, _ in
                guard let observer else { return }
                let watcher = Unmanaged<ImportInboxWatcher>.fromOpaque(observer).takeUnretainedValue()
                Task { @MainActor in watcher.appendCount += 1 }
            },
            name as CFString, nil, .deliverImmediately
        )
    }
}
#endif
