//
//  ChefWidgetStore.swift
//  Salty
//
//  Where the Now Cooking widget's snapshot (ChefWidgetSnapshot) lives: a JSON file in the App Group
//  container, which both the app and SaltyLiveActivity can reach. iOS only, like the widget; on macOS
//  the app has no group entitlement, and touching another app's group there would bring up a privacy
//  prompt.
//
//  A file rather than App Group defaults, so every timeline load reads what the app last wrote, with
//  no cross-process defaults caching to reason about.
//

#if os(iOS)
import Foundation
import OSLog

enum ChefWidgetStore {
    /// The App Group, read from each bundle's Info.plist (`SaltyAppGroup`, set from the `SALTY_APP_GROUP`
    /// build setting, so Debug and Release builds keep separate widgets). As ImportInbox reads it.
    static var appGroupID: String? {
        Bundle.main.object(forInfoDictionaryKey: "SaltyAppGroup") as? String
    }

    private static let logger = Logger(subsystem: "Salty", category: "Widget")

    private static var fileURL: URL? {
        appGroupID
            .flatMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }?
            .appending(path: "ChefWidgetSnapshot.json")
    }

    /// The last snapshot the app saved; empty when there's none or it can't be read.
    static func load() -> ChefWidgetSnapshot {
        guard let fileURL, FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)) else {
            return ChefWidgetSnapshot()
        }
        do {
            return try JSONDecoder().decode(ChefWidgetSnapshot.self, from: Data(contentsOf: fileURL))
        } catch {
            logger.error("Couldn't read the Now Cooking widget's snapshot: \(error)")
            return ChefWidgetSnapshot()
        }
    }

    static func save(_ snapshot: ChefWidgetSnapshot) {
        guard let fileURL else {
            logger.error("No App Group container; the Now Cooking widget won't update")
            return
        }
        do {
            try JSONEncoder().encode(snapshot).write(to: fileURL, options: .atomic)
        } catch {
            logger.error("Couldn't save the Now Cooking widget's snapshot: \(error)")
        }
    }
}
#endif
