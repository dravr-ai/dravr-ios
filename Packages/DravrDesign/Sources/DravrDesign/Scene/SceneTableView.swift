// ABOUTME: Draws a resolved table on a card: a header row and the cells exactly as the server formatted them.
// ABOUTME: Scrolls sideways when the columns are wider than the card; at the accessibility sizes each row restacks.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// A table the server resolved, on a card, with its caption and attribution above.
///
/// Every cell is a string the server formatted, set in the number face and aligned on the side the
/// server derived from the data. At the ordinary text sizes the columns line up in a grid that
/// scrolls sideways when it is wider than the card. At the accessibility sizes a grid cannot hold
/// the text, so each row becomes a short list of its columns, headers before values. VoiceOver
/// reads each row as one sentence, headers included, and skips the header row.
///
/// ```swift
/// SceneTableView(table)
/// ```
public struct SceneTableView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let table: SceneTable

    /// Creates the card.
    public init(_ table: SceneTable) {
        self.table = table
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
            SceneCaption(title: table.title, attribution: table.attribution)
            if dynamicTypeSize.isAccessibilitySize {
                restacked
            } else {
                grid
            }
        }
        .padding(BorealTokens.Spacing.smPlus)
        .frame(maxWidth: .infinity, alignment: .leading)
        .borealCard()
        .accessibilityElement(children: .contain)
    }

    /// The grid at its own width when the card holds it, else the same grid in a sideways scroll.
    private var grid: some View {
        ViewThatFits(in: .horizontal) {
            cells
            ScrollView(.horizontal) { cells }
                .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var cells: some View {
        Grid(alignment: .topLeading, horizontalSpacing: BorealTokens.Spacing.medium, verticalSpacing: 0) {
            GridRow {
                ForEach(Array(table.columns.enumerated()), id: \.offset) { index, column in
                    Text(verbatim: column)
                        .borealText(.caption)
                        .fontWeight(BorealTokens.Weight.medium)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                        .gridColumnAlignment(table.alignment(of: index) == .right ? .trailing : .leading)
                }
            }
            .accessibilityHidden(true)
            ForEach(Array(table.rows.enumerated()), id: \.offset) { rowIndex, row in
                Hairline()
                    .gridCellUnsizedAxes(.horizontal)
                    .padding(.vertical, BorealTokens.Spacing.extraSmall)
                GridRow {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                        Text(verbatim: cell)
                            .borealNumber(.footnote)
                            .foregroundStyle(BorealTokens.Colors.onSurface)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: table.spokenRow(rowIndex)))
            }
        }
    }

    private var restacked: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
            ForEach(Array(table.rows.enumerated()), id: \.offset) { rowIndex, row in
                if rowIndex > 0 {
                    Hairline()
                }
                VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                    ForEach(Array(row.enumerated()), id: \.offset) { column, cell in
                        VStack(alignment: .leading, spacing: 0) {
                            if table.columns.indices.contains(column) {
                                Text(verbatim: table.columns[column])
                                    .borealText(.caption)
                                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                            }
                            Text(verbatim: cell)
                                .borealNumber(.callout)
                                .foregroundStyle(BorealTokens.Colors.onSurface)
                        }
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: table.spokenRow(rowIndex)))
            }
        }
    }
}
