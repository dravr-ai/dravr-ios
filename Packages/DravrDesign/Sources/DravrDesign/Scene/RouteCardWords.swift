// ABOUTME: Every sentence a route card shows or speaks, already resolved by the caller from the catalogue.
// ABOUTME: DravrDesign holds no strings of its own; the app fills this from its words and the route's figures.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// The words of a route card and of the full-screen map it opens.
public struct RouteCardWords: Equatable, Sendable {
    /// One climb as a row names it.
    public struct Climb: Equatable, Sendable {
        /// What the climb is called: "Climb 1".
        public let name: String
        /// What earned it a place: its grade and its average gradient, as the row prints them.
        public let detail: String
        /// The row as VoiceOver reads it.
        public let spoken: String

        /// Creates a climb's words.
        public init(name: String, detail: String, spoken: String) {
            self.name = name
            self.detail = detail
            self.spoken = spoken
        }
    }

    /// What VoiceOver calls the map: the route, its distance, its altitude and its climbs.
    public let spokenLabel: String
    /// What activating the map does.
    public let openHint: String
    /// Who draws the map and what they receive: the full-screen map's caption, and what the
    /// card's info button shows.
    public let privacy: String
    /// What VoiceOver calls the card's info button, which shows ``privacy``.
    public let about: String
    /// Shown while the basemap is on its way.
    public let loading: String
    /// Shown when the basemap did not come.
    public let failed: String
    /// The heading over the climbs.
    public let climbsHeading: String
    /// What the elevation line is called.
    public let profile: String
    /// The lowest altitude as printed, beside the elevation line.
    public let elevationLow: String?
    /// The highest altitude as printed, beside the elevation line.
    public let elevationHigh: String?
    /// One entry per climb of the route, in the route's order.
    public let climbs: [Climb]

    /// Creates the words of a card.
    public init(
        spokenLabel: String, openHint: String, privacy: String, about: String, loading: String, failed: String,
        climbsHeading: String, profile: String, elevationLow: String?, elevationHigh: String?, climbs: [Climb]
    ) {
        self.spokenLabel = spokenLabel
        self.openHint = openHint
        self.privacy = privacy
        self.about = about
        self.loading = loading
        self.failed = failed
        self.climbsHeading = climbsHeading
        self.profile = profile
        self.elevationLow = elevationLow
        self.elevationHigh = elevationHigh
        self.climbs = climbs
    }
}
