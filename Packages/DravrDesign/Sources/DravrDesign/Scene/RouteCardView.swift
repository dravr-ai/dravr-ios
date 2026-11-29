// ABOUTME: A route in the thread: a static Apple Maps picture with the track and its climbs, the elevation line, a tap to open it.
// ABOUTME: Colours resolve through Boreal in either appearance; the card says who draws the map and what they receive.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

#if os(iOS)
    public import SwiftUI

    /// A route on a card: its caption, a static map of the area it is framed on with the track drawn
    /// over it and the climbs picked out, the elevation line under it, the climbs listed, and a line
    /// naming who draws the map. Tapping the map opens it full screen and interactive.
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
                if let profile = RouteProfile(route) {
                    RouteProfileView(profile: profile, words: words)
                }
                if !words.climbs.isEmpty {
                    climbs
                }
                Text(verbatim: words.privacy)
                    .borealText(.caption)
                    .foregroundStyle(BorealTokens.Colors.outline)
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

    /// The static map with the track over it, or the words that stand in while it loads or if it fails.
    struct RouteMapPicture: View {
        /// What the picture shows.
        private enum Phase {
            case loading
            case ready(RouteSnapshot)
            case failed
        }

        /// What a request is made for; a change of any asks again.
        private struct Request: Equatable {
            let width: Int
            let height: Int
            let scale: CGFloat
            let isDark: Bool
        }

        /// The picture's width over its height.
        static let aspect: CGFloat = 4 / 3

        @Environment(\.routeSnapshotter) private var snapshotter
        @Environment(\.colorScheme) private var colorScheme
        @Environment(\.displayScale) private var displayScale
        @State private var size = CGSize.zero
        @State private var phase = Phase.loading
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
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .imageScale(.small)
                    .padding(BorealTokens.Spacing.small)
                    .glassEffect(.regular, in: .circle)
                    .padding(BorealTokens.Spacing.small)
                    .accessibilityHidden(true)
            }
            .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
            .task(id: request) { await load() }
        }

        @ViewBuilder private var content: some View {
            switch phase {
            case .loading:
                Text(verbatim: words.loading)
                    .borealText(.caption)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                    .padding(BorealTokens.Spacing.small)
            case .ready(let snapshot):
                Image(uiImage: snapshot.image)
                    .resizable()
                    .scaledToFill()
                RouteTrackCanvas(route: route, track: snapshot.track, pictureSize: snapshot.image.size)
            case .failed:
                Text(verbatim: words.failed)
                    .borealText(.caption)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                    .padding(BorealTokens.Spacing.small)
            }
        }

        private var request: Request {
            Request(
                width: Int(size.width.rounded()), height: Int(size.height.rounded()), scale: displayScale,
                isDark: colorScheme == .dark)
        }

        /// Asks for the basemap at the picture's size; a picture already shown stays until the new one lands.
        private func load() async {
            let wanted = request
            guard wanted.width > 0, wanted.height > 0 else {
                return
            }
            do {
                let snapshot = try await snapshotter.snapshot(
                    of: route, size: CGSize(width: wanted.width, height: wanted.height), scale: wanted.scale,
                    isDark: wanted.isDark)
                phase = .ready(snapshot)
            } catch {
                if error != .cancelled {
                    phase = .failed
                }
            }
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
    /// colour, the lowest and highest altitude printed beside it.
    struct RouteProfileView: View {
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
                    .dynamicTypeSize(...SceneCanvas.largestDrawnSize)
                    .frame(minHeight: Self.height)
                    ProfileCanvas(profile: profile)
                        .frame(height: Self.height)
                }
            }
            .accessibilityHidden(true)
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
