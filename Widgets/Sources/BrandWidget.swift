// ABOUTME: A static widget that renders the Dravr name, with a timeline that never needs a refresh.
// ABOUTME: The minimal valid widget of the extension; it reads no data.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import SwiftUI
import WidgetKit

struct BrandWidget: Widget {
    /// The identifier WidgetKit uses to reload this widget's timelines.
    static let kind = "ai.dravr.app.widgets.brand"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: BrandTimelineProvider()) { _ in
            BrandWidgetView()
        }
        .configurationDisplayName("brand.name")
        .description("widget.brand.description")
        .supportedFamilies([.systemSmall])
    }
}

struct BrandEntry: TimelineEntry {
    let date: Date
}

/// Supplies one entry that stays valid forever: the widget shows no data that can go stale.
///
/// `TimelineProvider` is a system protocol whose only form is completion handlers.
struct BrandTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> BrandEntry {
        BrandEntry(date: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (BrandEntry) -> Void) {
        completion(BrandEntry(date: .now))
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<BrandEntry>) -> Void) {
        completion(Timeline(entries: [BrandEntry(date: .now)], policy: .never))
    }
}

struct BrandWidgetView: View {
    var body: some View {
        Text("brand.name")
            .borealWordmark(.title2)
            .widgetAccentable()
            .tint(BorealTokens.Colors.primary)
            .accessibilityAddTraits(.isHeader)
            .containerBackground(.background, for: .widget)
    }
}

#Preview(as: .systemSmall) {
    BrandWidget()
} timeline: {
    BrandEntry(date: .now)
}
