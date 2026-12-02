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

    /// Scrolls `container` until `target` lies wholly in the clear area (inside the on-screen part
    /// of `container`, below the navigation bars over it, and above the tab bars and toolbars over
    /// its foot and `footer`), giving up after `attempts` gestures.
    ///
    /// `isHittable` alone is not enough: an element half under the top bar, or with a sliver of
    /// itself above the bottom edge, counts as hittable while a tap at its centre lands on the bar
    /// or nowhere, and its pixels hold no text to read (on an iPhone Air at the largest text size
    /// "Notifications" stopped at y 886 to 1050 on a 912 pt screen). The bottom edge is the
    /// container's, not the screen's: on an iPad, Settings is a sheet that ends well above the
    /// screen's bottom, and a row past the sheet's edge is clipped while it is still on screen. A
    /// `footer` pinned over the bottom of the container (a sheet's Send button, whose bar the
    /// content scrolls under) ends the clear area at its top edge, since a tap on a row under it
    /// lands on the footer (the check-in sheet at the largest text size once stopped with "Strong"
    /// at y 41, under a bar ending at 132, and a tap there picked nothing).
    ///
    /// A target that is not drawn yet is swiped towards in `absent`'s direction: there is nothing
    /// to overshoot, and a swipe covers a screen where a drag covers half of one. A drawn target is
    /// placed with drags held before they lift, so the content moves by the drag alone and never
    /// flings the target past the clear area. A target inside the clear area that something still
    /// covers (a composer or a dock pinned over the content) brings later content up, so the target
    /// rises away from the cover pinned at the foot.
    ///
    /// `band` is the stretch of `container`, as shares of its height, every gesture runs in: a
    /// transcript under the keyboard is dragged in its upper part only, so no gesture reaches the
    /// keyboard. Without one, a swipe is the system's and a drag runs from 0.8 to 0.3. A screen
    /// with nothing to scroll (sign-in) has no container: its clear area is the screen, and the
    /// gestures run on the app.
    func scroll(
        _ container: XCUIElement, to target: XCUIElement, whenAbsent absent: ScrollDirection = .towardsEnd,
        above footer: XCUIElement? = nil, band: ClosedRange<CGFloat>? = nil, attempts: Int = 12
    ) {
        let surface = container.exists ? container : self
        for _ in 0..<attempts {
            guard target.exists else {
                swipe(surface, absent, band: band)
                continue
            }
            let window = windows.firstMatch.frame
            let clear = container.exists ? container.frame.intersection(window) : window
            // The bars over this container: a screen under a sheet keeps its own bar, outside it.
            let bars = navigationBars.allElementsBoundByIndex.map(\.frame).filter { $0.intersects(clear) }
            let top = bars.map(\.maxY).reduce(clear.minY, max)
            let feet = (tabBars.allElementsBoundByIndex + toolbars.allElementsBoundByIndex).map(\.frame)
                .filter { $0.intersects(clear) && $0.minY > clear.midY }
            let footerTop = footer.flatMap { $0.exists ? $0.frame.minY : nil }
            let bottom = (feet.map(\.minY) + [footerTop].compactMap { $0 }).reduce(clear.maxY, min)
            let frame = target.frame
            if frame.minY < top {
                drag(surface, .towardsStart, band: band)
            } else if frame.maxY > bottom {
                drag(surface, .towardsEnd, band: band)
            } else if target.isHittable {
                return
            } else {
                drag(surface, .towardsEnd, band: band)
            }
        }
    }

    private func swipe(_ surface: XCUIElement, _ direction: ScrollDirection, band: ClosedRange<CGFloat>?) {
        guard let band else {
            switch direction {
            case .towardsEnd: surface.swipeUp()
            case .towardsStart: surface.swipeDown()
            }
            return
        }
        let (start, end) = Self.ends(of: band, direction)
        surface.coordinate(withNormalizedOffset: start).press(
            forDuration: 0.05, thenDragTo: surface.coordinate(withNormalizedOffset: end), withVelocity: .fast,
            thenHoldForDuration: 0)
    }

    private func drag(_ surface: XCUIElement, _ direction: ScrollDirection, band: ClosedRange<CGFloat>?) {
        let (start, end) = Self.ends(of: band ?? Self.dragBand, direction)
        surface.coordinate(withNormalizedOffset: start).press(
            forDuration: 0.05, thenDragTo: surface.coordinate(withNormalizedOffset: end), withVelocity: .slow,
            thenHoldForDuration: 0.2)
    }

    /// Where a gesture in `band` starts and ends: from its foot to its head to bring later content
    /// up, the other way to go back.
    private static func ends(
        of band: ClosedRange<CGFloat>, _ direction: ScrollDirection
    ) -> (start: CGVector, end: CGVector) {
        let foot = CGVector(dx: 0.5, dy: band.upperBound), head = CGVector(dx: 0.5, dy: band.lowerBound)
        return direction == .towardsEnd ? (foot, head) : (head, foot)
    }

    /// The stretch a drag runs in when the caller names none.
    private static let dragBand: ClosedRange<CGFloat> = 0.3...0.8
}
