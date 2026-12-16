// ABOUTME: Test helper that lays a view out with SwiftUI's renderer and returns the size it takes.
// ABOUTME: Shared by the type-rule and the component render suites, so both measure the same way.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import SwiftUI
import Testing

/// What a view measures when SwiftUI lays it out at its ideal size, or at `width` when one is given.
@MainActor
func measure(_ view: some View, width: CGFloat? = nil) throws -> CGSize {
    var measured: CGSize?
    let renderer: ImageRenderer<AnyView> =
        if let width {
            ImageRenderer(content: AnyView(view.frame(width: width).fixedSize(horizontal: false, vertical: true)))
        } else {
            ImageRenderer(content: AnyView(view.fixedSize()))
        }
    renderer.render { size, _ in
        measured = size
    }
    let size = try #require(measured)
    try #require(size.width > 0 && size.height > 0)
    return size
}

/// What a view measures when SwiftUI offers it `width`, and `height` when one is given, and lets it
/// choose its own: a view that cannot fit the offer comes back larger than it.
@MainActor
func measure(_ view: some View, offering width: CGFloat, height: CGFloat? = nil) throws -> CGSize {
    var measured: CGSize?
    let renderer = ImageRenderer(content: view)
    renderer.proposedSize = ProposedViewSize(width: width, height: height)
    renderer.render { size, _ in
        measured = size
    }
    let size = try #require(measured)
    try #require(size.width > 0 && size.height > 0)
    return size
}
