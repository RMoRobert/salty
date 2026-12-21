//
//  ChefViewHeaderBar.swift
//  Salty
//
//  Chef View's top chrome on iPhone and iPad: leave, recipe name, and the controls that change how the
//  recipe is presented (text size and display mode). Deliberately outside the Dynamic Type override
//  the content carries — the controls should stay a normal, predictable size no matter how large the
//  recipe text is dialled up. The Mac puts the same controls in the window toolbar instead
//  (ChefViewToolbar), beside the recipe name in the title bar.
//

#if !os(macOS)

import SwiftUI
import SaltyCore

struct ChefViewHeaderBar: View {
    let viewModel: ChefViewModel
    @Binding var displayStyle: ChefViewDisplayStyle
    @Binding var textSizeLevel: Int
    @Binding var isVoiceCommandsEnabled: Bool
    /// iPhone-width layout. The bar has no room to spare there: with every control showing it was
    /// wider than a 390 pt screen and pushed the whole of Chef View off both edges. So at compact
    /// width the display-style button goes (More ▸ Display offers the same choice), the recipe name
    /// goes (it never had room — it only ever showed as a stray "B…"), and the gaps tighten, which
    /// leaves room down to a 375 pt iPhone.
    let isCompact: Bool
    /// True at compact width, where the ingredients live behind a drawer rather than a pane.
    let showsIngredientsButton: Bool
    /// True on OS 26+ hardware that can listen, for a recipe with steps (see ChefVoiceSupport).
    let showsVoiceCommandsButton: Bool
    let onDone: () -> Void

    var body: some View {
        HStack(spacing: isCompact ? 8 : 12) {
            Button("Done", action: onDone)
                .lineLimit(1)
                .fixedSize()

            if showsIngredientsButton {
                Button {
                    viewModel.isIngredientsDrawerShowing = true
                } label: {
                    Label("Ingredients", systemImage: "list.bullet.clipboard")
                        .chefControlIcon(isSquare: true)
                }
            }

            Spacer(minLength: 8)

            if !isCompact {
                Text(viewModel.recipeName)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 8)
            }

            if showsVoiceCommandsButton {
                ChefVoiceCommandsToggle(isOn: $isVoiceCommandsEnabled)
            }

            ChefViewTextSizeButton(textSizeLevel: $textSizeLevel)

            if !isCompact {
                ChefViewDisplayStyleButton(displayStyle: $displayStyle)
            }

            // Bordered like every other control in this bar. As a bare glyph it was the smallest
            // target here *and* the one nearest the screen edge, which is the worst combination — the
            // border gives it the same padded hit area its neighbours already had.
            ChefViewMoreMenu(
                viewModel: viewModel,
                displayStyle: $displayStyle,
                showsVoiceDiagnosticsItem: showsVoiceCommandsButton
            )
        }
        .buttonStyle(.bordered)
        .padding(.horizontal)
        .padding(.vertical, 8)
        // The recipe name is the only thing here that should give when the bar is tight; the
        // controls keep their intrinsic width rather than compressing until their titles wrap.
        .fixedSize(horizontal: false, vertical: true)
        // The content below can be dialled up to accessibility sizes; the chrome shouldn't follow
        // it there, or the bar alone would fill the screen.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

#endif
