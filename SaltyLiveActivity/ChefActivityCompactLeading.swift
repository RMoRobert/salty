//
//  ChefActivityCompactLeading.swift
//  SaltyLiveActivity
//
//  The compact presentation's leading side: the salt shaker. Where the system has room for only one
//  side (the Mac menu bar's pill, the Dynamic Island with iPhone in landscape), the shaker inside its
//  ring of steps done instead, the minimal view, which fits the HIG's 28pt circle and keeps both the
//  Salty mark and the live progress. The trailing side steps aside there (ChefActivityCompactTrailing).
//

import SwiftUI
import WidgetKit

struct ChefActivityCompactLeading: View {
    let state: ChefActivityAttributes.ContentState

    /// Read whole, because `isDynamicIslandLimitedInWidth` is newer than the iOS deployment target.
    @Environment(\.self) private var environment

    var body: some View {
        if environment.isLimitedInWidth {
            ChefActivityMinimalView(state: state)
        } else {
            ChefActivityIcon()
        }
    }
}

extension EnvironmentValues {
    /// Whether the compact presentation must fit the HIG's 28pt circle, with only one side shown;
    /// false where the system can't say (before iOS 27).
    ///
    /// Always true on the Mac: the compact presentation appears there only in the menu bar's pill,
    /// which shows one side (the trailing one if it has content), yet macOS 27.3 reports
    /// `isDynamicIslandLimitedInWidth` as false for it.
    var isLimitedInWidth: Bool {
        #if os(macOS)
        return true
        #else
        if #available(iOS 27.0, *) {
            return isDynamicIslandLimitedInWidth
        }
        return false
        #endif
    }
}
