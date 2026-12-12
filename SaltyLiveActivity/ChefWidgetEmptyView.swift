//
//  ChefWidgetEmptyView.swift
//  SaltyLiveActivity
//
//  The Now Cooking widget before anything has been opened in Chef View. A tap opens Salty.
//

import SwiftUI
import WidgetKit

struct ChefWidgetEmptyView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        VStack(alignment: .leading) {
            ChefActivityIcon(height: 18)
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            Text("Recipes you open in Chef View will appear here.")
                .font(family == .systemSmall || family == .systemMedium ? .footnote : .title3)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
