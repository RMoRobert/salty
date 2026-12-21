//
//  ChefNowCookingWidget.swift
//  SaltyLiveActivity
//
//  The Now Cooking widget, for the Home Screen and (small size, from a connected iPhone) Apple HomeView,
//  which shows widgets but not Live Activities. While a recipe is cooking it shows what the Live
//  Activity shows, buttons included; otherwise the recipes last opened in Chef View. The app writes
//  its content (ChefWidgetFeed) and asks for a redraw when it changes.
//

#if os(iOS)
import SwiftUI
import WidgetKit

struct ChefNowCookingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: ChefWidgetSnapshot.widgetKind, provider: ChefNowCookingProvider()) { entry in
            ChefNowCookingView(entry: entry)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Now Cooking")
        .description("Shows the current step if recipe is open in Chef View or recently prepared recipes from your library")
        .supportedFamilies(Self.families)
    }

    /// Small for HomeView and StandBy, medium and large for the Home Screen, and on iOS 27 the
    /// full-page portrait size, which suits a widget you swipe to with busy hands.
    private static var families: [WidgetFamily] {
        var families: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge]
        if #available(iOS 27.0, *) {
            families.append(.systemExtraLargePortrait)
        }
        return families
    }
}
#endif
