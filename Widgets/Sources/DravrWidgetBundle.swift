// ABOUTME: Entry point of the widget extension: declares the widgets Dravr offers.
// ABOUTME: Stays thin on purpose; timelines built from server data belong to the packages under Packages/.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import SwiftUI
import WidgetKit

@main
struct DravrWidgetBundle: WidgetBundle {
    var body: some Widget {
        BrandWidget()
    }
}
