//
//  ChefWidgetLargeStepText.swift
//  SaltyLiveActivity
//
//  The step in the Now Cooking widget's large sizes: its section heading on a line of its own (the
//  Lock Screen runs it into the step to save a line; these sizes have lines to spare), then the step
//  in large type, from the widget's longer copy of it. Shrinks a little before it truncates.
//

import SwiftUI

struct ChefWidgetLargeStepText: View {
    let cooking: ChefWidgetSnapshot.Cooking
    let isFullPage: Bool

    var body: some View {
        VStack(alignment: .leading) {
            if cooking.state.isFinished {
                Text("All steps done. Open Salty to finish up.")
                    .font(isFullPage ? .title2 : .title3)
            } else if let step = cooking.stepText ?? cooking.state.stepText {
                if let heading = cooking.state.sectionHeading {
                    Text(heading)
                        .font(.subheadline)
                        .bold()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Text(step)
                    .font(isFullPage ? .title2 : .title3)
                    .lineLimit(isFullPage ? 16 : 8)
                    .minimumScaleFactor(0.75)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
