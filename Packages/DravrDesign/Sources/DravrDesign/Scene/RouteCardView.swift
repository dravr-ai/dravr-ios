// ABOUTME: A route in the thread: a static Apple Maps picture with the track and its climbs, the elevation line, a tap to open it.
// ABOUTME: Colours resolve through Boreal in either appearance; an info button on the map says who draws it and what they receive.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

#if os(iOS)
    public import SwiftUI

    /// A route on a card: its caption, a static map of the area it is framed on with the track drawn
    /// over it and the climbs picked out, the elevation line under it and the climbs listed.
    /// Tapping the map opens it full screen and interactive.
    ///
    /// Who draws the map and what they receive is said once per map, not under every card of a
    /// thread: in full under the full-screen map, and on the card behind an info button in the
    /// map's top corner, above the expand mark and clear of the Apple Maps logo the picture
    /// carries at its foot.
    ///
    /// The basemap comes from ``RouteSnapshotting`` (Apple Maps), sized to the card and drawn in the
    /// appearance it is shown in; the track is drawn over it here, from the snapshot's points, so
    /// the colours are Boreal's in either theme. VoiceOver reads the map as one element, with the
    /// words the caller gives; the card keeps its text in the system's text styles, which stack at
    /// the accessibility sizes.
    ///
    /// ```swift
    /// RouteCardView(route: route, words: words)
    /// ```
    public struct RouteCardView: View {
        @Environment(\.dynamicTypeSize) private var dynamicTypeSize
        private let route: RouteScene
        private let words: RouteCardWords
        @State private var isOpen = false

        /// Creates the card.
        public init(route: RouteScene, words: RouteCardWords) {
            self.route = route
            self.words = words
        }

        /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
        public var body: some View {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
                SceneCaption(title: route.title, attribution: nil)
                Button {
                    isOpen = true
                } label: {
                    RouteMapPicture(route: route, words: words)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: words.spokenLabel))
                .accessibilityHint(Text(verbatim: words.openHint))
                .overlay(alignment: .topTrailing) {
                    RouteMapAbout(words: words)
                }
                if let profile = RouteProfile(route) {
                    RouteProfileView(profile: profile, words: words)
                }
                if !words.climbs.isEmpty {
                    climbs
                }
            }
            .padding(BorealTokens.Spacing.smPlus)
            .frame(maxWidth: .infinity, alignment: .leading)
            .borealCard()
            .accessibilityElement(children: .contain)
            .fullScreenCover(isPresented: $isOpen) {
                RouteFullScreenView(route: route, words: words)
            }
        }

        private var climbs: some View {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                Text(verbatim: words.climbsHeading)
                    .borealText(.caption)
                    .fontWeight(BorealTokens.Weight.medium)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                    .accessibilityAddTraits(.isHeader)
                ForEach(Array(words.climbs.enumerated()), id: \.offset) { _, climb in
                    HStack(alignment: .firstTextBaseline, spacing: BorealTokens.Spacing.xsPlus) {
                        RoundedRectangle(cornerRadius: BorealTokens.Radius.small)
                            .fill(BorealTokens.Colors.recovery)
                            .frame(width: BorealTokens.Spacing.smMd, height: BorealTokens.Radius.medium)
                            .accessibilityHidden(true)
                        if dynamicTypeSize.isAccessibilitySize {
                            VStack(alignment: .leading) { climbText(climb) }
                        } else {
                            climbText(climb)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: climb.spoken))
                    .accessibilityAddTraits(.isStaticText)
                }
            }
        }

        @ViewBuilder private func climbText(_ climb: RouteCardWords.Climb) -> some View {
            Text(verbatim: climb.name)
                .borealText(.footnote)
                .foregroundStyle(BorealTokens.Colors.onSurface)
            Text(verbatim: climb.detail)
                .borealNumber(.footnote)
                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
        }
    }

    /// A symbol on a glass disc in a corner of the map, centred in a touch target's square so the
    /// two corners' discs match in size and in their distance from the edges. The symbol says
    /// nothing to VoiceOver: a corner that acts is a button that names its action.
    struct RouteMapCorner: View {
        @ScaledMetric(relativeTo: .body) private var side = BorealTokens.Spacing.medium
        let symbol: String
        let isInteractive: Bool

        var body: some View {
            Image(systemName: symbol)
                .imageScale(.small)
                .fontWeight(BorealTokens.Weight.semibold)
                .accessibilityHidden(true)
                .frame(width: side, height: side)
                .padding(BorealTokens.Spacing.small)
                .glassEffect(isInteractive ? .regular.interactive() : .regular, in: .circle)
                .frame(minWidth: ComponentMetrics.minimumHitTarget, minHeight: ComponentMetrics.minimumHitTarget)
                .contentShape(.rect)
                .padding(BorealTokens.Spacing.extraSmall)
        }
    }

    /// The info button in the map's top corner, above the expand mark: a tap shows who draws the
    /// map and what they receive, in a popover over the card.
    struct RouteMapAbout: View {
        /// The widest the popover's text runs, so it reads as a note rather than a line.
        private static let noteWidth: CGFloat = 300

        @State private var isShown = false
        let words: RouteCardWords

        var body: some View {
            Button {
                isShown = true
            } label: {
                RouteMapCorner(symbol: "info", isInteractive: true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: words.about))
            .popover(isPresented: $isShown) {
                // Scrolls when the note outgrows the screen at the largest text sizes.
                ScrollView {
                    Text(verbatim: words.privacy)
                        .borealText(.footnote)
                        .foregroundStyle(BorealTokens.Colors.onSurface)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(BorealTokens.Spacing.medium)
                }
                .frame(idealWidth: Self.noteWidth)
                .scrollBounceBehavior(.basedOnSize)
                .presentationCompactAdaptation(.popover)
            }
        }
    }

    /// The static map with the track over it, or the words that stand in while it loads or if it fails.
    ///
    /// A map that failed asks again by itself (``RouteMapLoader``): when the device's network comes
    /// back, which the card follows only while it has no map, and when the app returns to the
    /// foreground.
    struct RouteMapPicture: View {
        /// The picture's width over its height.
        static let aspect: CGFloat = 4 / 3

        @Environment(\.routeSnapshotter) private var snapshotter
        @Environment(\.networkPathWatcher) private var pathWatcher
        @Environment(\.colorScheme) private var colorScheme
        @Environment(\.displayScale) private var displayScale
        @Environment(\.scenePhase) private var scenePhase
        @State private var size = CGSize.zero
        @State private var loader = RouteMapLoader()
        let route: RouteScene
        let words: RouteCardWords

        var body: some View {
            ZStack {
                BorealTokens.Colors.surfaceContainer
                content
            }
            .aspectRatio(Self.aspect, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: BorealTokens.Radius.large))
            .overlay(alignment: .bottomTrailing) {
                RouteMapCorner(symbol: "arrow.up.left.and.arrow.down.right", isInteractive: false)
            }
            .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
            .task(id: request) { await loader.load(request, of: route, from: snapshotter) }
            .task(id: loader.isReady) {
                if !loader.isReady {
                    await loader.followNetwork(pathWatcher.statuses())
                }
            }
            .onChange(of: scenePhase) { old, new in loader.sceneChanged(from: old, to: new) }
        }

        @ViewBuilder private var content: some View {
            switch loader.phase {
            case .loading:
                Text(verbatim: words.loading)
                    .borealText(.caption)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                    .padding(BorealTokens.Spacing.small)
            case .ready(let snapshot):
                Image(uiImage: snapshot.image)
                    .resizable()
                    .scaledToFill()
                    .accessibilityHidden(true)
                RouteTrackCanvas(route: route, track: snapshot.track, pictureSize: snapshot.image.size)
            case .failed:
                Text(verbatim: words.failed)
                    .borealText(.caption)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                    .padding(BorealTokens.Spacing.small)
            }
        }

        private var request: RouteMapRequest {
            RouteMapRequest(
                width: Int(size.width.rounded()), height: Int(size.height.rounded()), scale: displayScale,
                isDark: colorScheme == .dark, attempt: loader.attempt)
        }
    }

    /// The track drawn over a snapshot: a casing under the line, the climbs wider over it, the start and the finish.
    struct RouteTrackCanvas: View {
        let route: RouteScene
        let track: [CGPoint]
        /// The size, in points, the snapshot was drawn at; the canvas scales its points to the view.
        let pictureSize: CGSize

        private static let casingWidth: CGFloat = 6
        private static let trackWidth: CGFloat = 3
        private static let climbWidth: CGFloat = 5
        private static let markerRadius: CGFloat = 5

        var body: some View {
            Canvas { context, size in
                guard track.count >= 2, pictureSize.width > 0, pictureSize.height > 0 else {
                    return
                }
                context.scaleBy(x: size.width / pictureSize.width, y: size.height / pictureSize.height)
                let line = Path { $0.addLines(track) }
                let round = { (width: CGFloat) in StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round) }
                let casing = GraphicsContext.Shading.color(BorealTokens.Colors.surface)
                context.stroke(line, with: casing, style: round(Self.casingWidth))
                context.stroke(line, with: .color(BorealTokens.Colors.activity), style: round(Self.trackWidth))
                for climb in route.drawnClimbs {
                    let run = Path { $0.addLines(Array(track[climb.startIndex...climb.endIndex])) }
                    context.stroke(run, with: casing, style: round(Self.climbWidth + 2))
                    context.stroke(run, with: .color(BorealTokens.Colors.recovery), style: round(Self.climbWidth))
                }
                if let start = track.first, let finish = track.last {
                    marker(at: finish, fill: BorealTokens.Colors.onSurface, in: &context)
                    marker(at: start, fill: BorealTokens.Colors.activity, in: &context)
                }
            }
            .accessibilityHidden(true)
        }

        private func marker(at point: CGPoint, fill: Color, in context: inout GraphicsContext) {
            let dot = Path(
                ellipseIn: CGRect(
                    x: point.x - Self.markerRadius, y: point.y - Self.markerRadius, width: 2 * Self.markerRadius,
                    height: 2 * Self.markerRadius))
            context.fill(dot, with: .color(fill))
            context.stroke(dot, with: .color(BorealTokens.Colors.surface), lineWidth: 2)
        }
    }

    /// The elevation line: the altitude along the track as an area under a line, the climbs in their
    /// colour, the highest and lowest altitude printed with it.
    ///
    /// The figures scale with the text like every other word on the card. Beside the drawing they
    /// stand at its top and its foot; at the accessibility sizes they no longer fit its height, so
    /// they go on their own line above it, the highest first, and the drawing keeps its height.
    struct RouteProfileView: View {
        @Environment(\.dynamicTypeSize) private var dynamicTypeSize
        let profile: RouteProfile
        let words: RouteCardWords

        private static let height: CGFloat = 56

        var body: some View {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                Text(verbatim: words.profile)
                    .borealText(.caption)
                    .fontWeight(BorealTokens.Weight.medium)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                    .accessibilityHidden(true)
                if Self.stacksFigures(at: dynamicTypeSize) {
                    if let figures = Self.figuresLine(high: words.elevationHigh, low: words.elevationLow) {
                        Text(verbatim: figures)
                            .borealNumber(.caption)
                            .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    ProfileCanvas(profile: profile)
                        .frame(height: Self.height)
                } else {
                    HStack(alignment: .center, spacing: BorealTokens.Spacing.small) {
                        VStack(alignment: .trailing) {
                            if let high = words.elevationHigh {
                                Text(verbatim: high)
                            }
                            Spacer(minLength: 0)
                            if let low = words.elevationLow {
                                Text(verbatim: low)
                            }
                        }
                        .borealNumber(.caption)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                        .frame(minHeight: Self.height)
                        ProfileCanvas(profile: profile)
                            .frame(height: Self.height)
                    }
                }
            }
            .accessibilityHidden(true)
        }

        /// Whether the figures go on their own line above the drawing rather than beside it.
        static func stacksFigures(at size: DynamicTypeSize) -> Bool {
            size.isAccessibilitySize
        }

        /// The highest and lowest altitude on one line, the highest first; `nil` when neither is known.
        static func figuresLine(high: String?, low: String?) -> String? {
            let figures = [high, low].compactMap { $0 }
            return figures.isEmpty ? nil : figures.joined(separator: ComponentMetrics.inlineSeparator)
        }
    }

    /// The area and the line of a profile, drawn in its unit square scaled to the view.
    private struct ProfileCanvas: View {
        let profile: RouteProfile

        private static let lineWidth: CGFloat = 2
        private static let climbWidth: CGFloat = 3

        var body: some View {
            Canvas { context, size in
                let inset = Self.climbWidth
                let box = CGRect(origin: .zero, size: size).insetBy(dx: 0, dy: inset)
                let points = profile.points.map {
                    CGPoint(x: box.minX + $0.x * box.width, y: box.maxY - $0.y * box.height)
                }
                guard let first = points.first, let last = points.last else {
                    return
                }
                var area = Path { $0.addLines(points) }
                area.addLine(to: CGPoint(x: last.x, y: box.maxY))
                area.addLine(to: CGPoint(x: first.x, y: box.maxY))
                area.closeSubpath()
                context.fill(area, with: .color(BorealTokens.Colors.activity.opacity(0.15)))
                context.stroke(
                    Path { $0.addLines(points) }, with: .color(BorealTokens.Colors.activity),
                    style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round, lineJoin: .round))
                for climb in profile.climbs where climb.lowerBound < climb.upperBound && climb.upperBound < points.count
                {
                    context.stroke(
                        Path { $0.addLines(Array(points[climb])) }, with: .color(BorealTokens.Colors.recovery),
                        style: StrokeStyle(lineWidth: Self.climbWidth, lineCap: .round, lineJoin: .round))
                }
                context.stroke(
                    Path { $0.addLines([CGPoint(x: box.minX, y: box.maxY), CGPoint(x: box.maxX, y: box.maxY)]) },
                    with: .color(BorealTokens.Colors.outlineVariant), lineWidth: 1)
            }
        }
    }
#endif
