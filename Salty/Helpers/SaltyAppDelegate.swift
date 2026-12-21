//
//  SaltyAppDelegate.swift
//  Salty
//
//  The Mac app delegate, for the one thing SwiftUI's lifecycle can't do: hold a quit open while the
//  Chef View Live Activity leaves the menu bar (ChefLiveActivityCoordinator.endForQuit). Without it,
//  the activity's async end would be cut off by the exit and the step would linger after Salty quit.
//

#if os(macOS)
import AppKit

@MainActor
final class SaltyAppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard #available(macOS 27.3, *), ChefLiveActivityCoordinator.shared.hasActivity else {
            return .terminateNow
        }
        // Long enough for ActivityKit; short enough that a stuck call never holds up quitting.
        let waitLimit: Duration = .seconds(2)
        Task {
            await withTaskGroup(of: Void.self) { group in
                group.addTask { await ChefLiveActivityCoordinator.shared.endForQuit() }
                group.addTask { try? await Task.sleep(for: waitLimit) }
                await group.next()
                group.cancelAll()
            }
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
#endif
