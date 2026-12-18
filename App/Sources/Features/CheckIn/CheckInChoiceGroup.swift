// ABOUTME: One question of the check-in form: three choices side by side, or a list of rows at the accessibility sizes.
// ABOUTME: Nothing is preselected unless the caller selects it; the selection may be empty, as the pain question's starts.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import SwiftUI

/// The check-in form's own sizes. Every other control keeps the system's 44 pt target,
/// `ComponentMetrics.minimumHitTarget`.
enum CheckInMetrics {
    /// The smallest a row of the form may be in the large-type list: the 60 pt row of the design.
    static let listRow: CGFloat = 60
    /// The fewest lines the note's field shows, empty: enough to read as room for a sentence.
    static let noteLines = 2
}

/// A titled single choice. At regular sizes the system's segmented control; at the accessibility
/// sizes, whose segments would no longer hold their words, a list of rows with a check.
struct CheckInChoiceGroup<Value: Hashable>: View {
    struct Option {
        let value: Value
        let title: String
    }

    let title: String
    let options: [Option]
    @Binding var selection: Value?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
            Text(verbatim: title)
                .borealText(.subheadline)
                .fontWeight(BorealTokens.Weight.semibold)
                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                .accessibilityAddTraits(.isHeader)
            if dynamicTypeSize.isAccessibilitySize {
                list
            } else {
                segmented
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var segmented: some View {
        Picker(selection: $selection) {
            ForEach(options, id: \.value) { option in
                Text(verbatim: option.title).tag(Optional(option.value))
            }
        } label: {
            Text(verbatim: title)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(options, id: \.value) { option in
                let isSelected = option.value == selection
                Button {
                    selection = option.value
                } label: {
                    HStack {
                        Text(verbatim: option.title)
                            .borealText(.title3)
                            .fontWeight(isSelected ? BorealTokens.Weight.semibold : BorealTokens.Weight.normal)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: BorealTokens.Spacing.small)
                        if isSelected {
                            Image(systemName: "checkmark").accessibilityHidden(true)
                        }
                    }
                    .foregroundStyle(isSelected ? BorealTokens.Colors.primary : BorealTokens.Colors.onSurface)
                    .frame(maxWidth: .infinity, minHeight: CheckInMetrics.listRow, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                if option.value != options.last?.value {
                    Divider()
                }
            }
        }
    }
}
