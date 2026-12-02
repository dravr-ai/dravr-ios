// ABOUTME: Scrolling the UI tests share: a held drag until the target lies wholly clear of the bars.
// ABOUTME: Its own file because the app's UI tests and the live tests both build it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

/// Which way a scroll moves the reader through the content.
enum ScrollDirection {
    /// Down the list, to what is below: the content moves up.
    case towardsEnd
    /// Back up the list, to what is above: the content moves down.
    case towardsStart
}

@MainActor
extension XCUIApplication {
    /// The list on top: the last one drawn, since a drag on the first could land on the screen under it.
    var topList: XCUIElement {
        collectionViews.element(boundBy: max(collectionViews.count - 1, 0))
    }

    /// Scrolls `container` until `target` lies wholly in the clear area: inside the part of
    /// `container` that is on screen, below the bar on top, or gives up after `attempts` gestures.
    /// `isHittable` alone is not enough: an element half under the top bar, or with a sliver of
    /// itself above the bottom edge, counts as hittable while a tap at its centre lands on the bar
    /// or nowhere, and its pixels hold no text to read (on an iPhone Air at the largest text size
    /// "Notifications" stopped at y 886 to 1050 on a 912 pt screen). The bottom edge is the
    /// container's, not the screen's: on an iPad, Settings is a sheet that ends well above the
    /// screen's bottom, and a row past the sheet's edge is clipped while it is still on screen. A
    /// `footer` pinned over the bottom of the container (a sheet's Send button, whose bar the content
    /// scrolls under) ends the clear area at its top edge, since a tap on a row under it lands on
    /// the footer (the check-in sheet at the largest text size once stopped with "Strong" at y 41,
    /// under a bar ending at 132, and a tap there picked nothing). A target that is not drawn yet is swiped towards in `absent`'s direction: there
    /// is nothing to overshoot, and a swipe covers a screen where a drag covers half of one. A drawn
    /// target is placed with drags held before they lift, so the content moves by the drag alone
    /// and never flings the target past the clear area.
    func scroll(
        _ container: XCUIElement, to target: XCUIElement, whenAbsent absent: ScrollDirection = .towardsEnd,
        above footer: XCUIElement? = nil, attempts: Int = 12
    ) {
        for _ in 0..<attempts {
            guard target.exists else {
                swipe(container, absent)
                continue
            }
            // A screen with nothing to scroll (sign-in) has no container: its clear area is the screen.
            let window = windows.firstMatch.frame
            let clear = container.exists ? container.frame.intersection(window) : window
            // The bars over this container: a screen under a sheet keeps its own bar, outside it.
            let bars = navigationBars.allElementsBoundByIndex.map(\.frame).filter { $0.intersects(clear) }
            let top = bars.map(\.maxY).reduce(clear.minY, max)
            let bottom = footer.flatMap { $0.exists ? min($0.frame.minY, clear.maxY) : nil } ?? clear.maxY
            let frame = target.frame
            if frame.minY < top {
                drag(container, .towardsStart)
            } else if frame.maxY > bottom {
                drag(container, .towardsEnd)
            } else if target.isHittable {
                return
            } else {
                drag(container, absent)
            }
        }
    }

    private func swipe(_ container: XCUIElement, _ direction: ScrollDirection) {
        switch direction {
        case .towardsEnd: container.swipeUp()
        case .towardsStart: container.swipeDown()
        }
    }

    private func drag(_ container: XCUIElement, _ direction: ScrollDirection) {
        let far = CGVector(dx: 0.5, dy: 0.8), near = CGVector(dx: 0.5, dy: 0.3)
        let (start, end) = direction == .towardsEnd ? (far, near) : (near, far)
        container.coordinate(withNormalizedOffset: start).press(
            forDuration: 0.05, thenDragTo: container.coordinate(withNormalizedOffset: end), withVelocity: .slow,
            thenHoldForDuration: 0.2)
    }
}
