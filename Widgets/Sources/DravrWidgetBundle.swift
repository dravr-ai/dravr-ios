// ABOUTME: Entry point of the widget extension: declares the widgets Dravr offers.
// ABOUTME: Stays thin on purpose; timelines built from server data belong to the packages under Packages/.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import DravrFoundation
import SwiftUI
import WidgetKit

@main
struct DravrWidgetBundle: WidgetBundle {
    /// The extension is its own process: the faces the app registered are not registered here.
    init() {
        BorealFonts.registerAtLaunch(reportingTo: Log.logger(.design))
    }

    var body: some Widget {
        BrandWidget()
    }
}
