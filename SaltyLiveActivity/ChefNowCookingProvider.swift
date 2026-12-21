//
//  ChefNowCookingProvider.swift
//  SaltyLiveActivity
//
//  Reads the app's snapshot for the Now Cooking widget. The timeline is the snapshot now, plus a second
//  entry when its step goes stale; anything else that changes, the app asks WidgetKit to reload for.
//

#if os(iOS)
import WidgetKit

struct ChefNowCookingProvider: TimelineProvider {
    func placeholder(in context: Context) -> ChefNowCookingEntry {
        ChefNowCookingEntry(date: .now, snapshot: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (ChefNowCookingEntry) -> Void) {
        let saved = ChefWidgetStore.load()
        // The widget gallery shows a step even when nothing's cooking, so people can see what it does.
        let snapshot = context.isPreview && saved.cooking(at: .now) == nil ? .sample : saved
        completion(ChefNowCookingEntry(date: .now, snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ChefNowCookingEntry>) -> Void) {
        let now = Date.now
        let snapshot = ChefWidgetStore.load()
        var entries = [ChefNowCookingEntry(date: now, snapshot: snapshot)]
        if let refresh = snapshot.nextRefresh(after: now) {
            entries.append(ChefNowCookingEntry(date: refresh, snapshot: snapshot))
        }
        completion(Timeline(entries: entries, policy: .never))
    }
}
#endif
