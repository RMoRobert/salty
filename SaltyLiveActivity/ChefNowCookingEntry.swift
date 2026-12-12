//
//  ChefNowCookingEntry.swift
//  SaltyLiveActivity
//
//  One moment of the Now Cooking widget: the app's snapshot as it stood, drawn as of `date`.
//

import WidgetKit

struct ChefNowCookingEntry: TimelineEntry {
    let date: Date
    let snapshot: ChefWidgetSnapshot

    /// The step to show, or nil once it has gone stale (see ChefWidgetSnapshot).
    var cooking: ChefWidgetSnapshot.Cooking? {
        snapshot.cooking(at: date)
    }
}
