// ABOUTME: Sample arrangements of every component, for the Xcode previews and for the tests that draw them.
// ABOUTME: DEBUG-only; the words are copied from captured server replies and the vendored string catalogue.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

#if DEBUG
    import SwiftUI

    /// One sample per component, and one thread that puts them together as the app does.
    @MainActor
    enum ComponentSamples {
        /// Every sample with its name, in the order a gallery shows them.
        static var all: [(name: String, view: AnyView)] {
            [
                ("avatars", AnyView(avatars)), ("bubbles", AnyView(bubbles)), ("agentTurns", AnyView(agentTurns)),
                ("notes", AnyView(notes)), ("cards", AnyView(cards)), ("buttons", AnyView(buttons)),
                ("composers", AnyView(composers)), ("strips", AnyView(strips)), ("planDay", AnyView(planDay)),
                ("structure", AnyView(structure)),
                ("rooms", AnyView(rooms)),
                ("loading", AnyView(loading)), ("empty", AnyView(empty)), ("failure", AnyView(failure)),
                ("replyCards", AnyView(replyCards)), ("scenes", AnyView(scenes)),
            ]
        }

        // What the server sent, copied from captures of a local server's seeded demo data: a
        // personal thread's turn, a group's transcript, the rooms list and an activity week.
        static let agentName = "Ultra-Trail Agent"
        static let agentRole = "agent"
        static let productName = "Dravr"
        static let coach = MessageBubble.Sender.other(name: "Félix Morin", role: "coach", initials: "FM")
        static let groupCoach = MessageBubble.Sender.other(name: "Coach Home", role: "coach", initials: "CH")
        static let own = MessageBubble.Sender.own(spokenName: you)
        static let coachText = "Ton seuil est à 285 W : vise 240 W pour les blocs de samedi."
        static let groupQuestion = "@dravr one line: what should the group focus on this week?"
        static let groupAnswer =
            "Let's focus on maintaining that great consistency for everyone, and gently nudge Inès and Adam to get "
            + "back in the saddle!"
        static let question = "How was my last run? One sentence."
        static let reply =
            "Hello! I'm Dravr's Ultra-Trail Agent, here to help you analyze your training and plan your next big "
            + "adventure.\n\nYour last run, \"Interval Session #30\" on Wednesday, was a solid 21.91 km in about an "
            + "hour and five minutes, with 249 meters of climbing and an average heart rate of 141 bpm."
        static let roomPreview =
            "Available commands: Account - /deleteaccount email — Permanently delete your account and all its "
            + "data - /language fr|en|"
        static let activity = "Sortie vélo"
        static let activityLine = "Sortie vélo · 1 h 40"
        static let groupName = "Route — Gran Fondo"
        // The interface's own words, from the vendored string catalogue (design/strings/en.json).
        static let you = "You"
        static let send = "Send"
        static let stop = "Stop this reply"
        static let groupPrompt = "Message the group"
        static let groupField = "Message to the group"
        static let replying = "Dravr is replying…"
        static let answeredBy = SpecialistReveal(sentence: "Answered by Ultra-Trail Agent", actionName: "Who answered")
        static let queued = "Not sent yet · it will go on its own as soon as you're back online"
        static let notSent = "Message not sent"
        static let offline = "Offline · your plan stays readable"

        static var avatars: some View {
            HStack(spacing: BorealTokens.Spacing.medium) {
                ForEach(BorealAvatar.Size.allCases, id: \.self) { size in
                    VStack(spacing: BorealTokens.Spacing.small) {
                        BorealAvatar(.initials("FM"), size: size)
                        BorealAvatar(.mark, size: size)
                        BorealAvatar(.symbol("person.2"), shape: .roundedSquare, size: size)
                        BorealAvatar(.initials("RG"), shape: .roundedSquare, size: size)
                    }
                }
            }
        }

        static var bubbles: some View {
            VStack(spacing: BorealTokens.Spacing.mdMinus) {
                MessageBubble(coachText, sender: coach, time: "08:55")
                MessageBubble(question, sender: own, footnote: "via mobile · 09:54")
                MessageBubble(groupQuestion, sender: own, time: "09:57")
                MessageBubble(groupAnswer, sender: groupCoach, time: "09:57")
                MessageBubble("Say hello in five words.", sender: own, footnote: queued, delivery: .pending)
                MessageBubble("And my long run?", sender: own, footnote: notSent, delivery: .failed)
            }
        }

        static var agentTurns: some View {
            VStack(spacing: BorealTokens.Spacing.mdMinus) {
                AgentMessage(AttributedString(reply), name: productName, time: "09:54", reveal: answeredBy)
                AgentMessage(
                    AttributedString("Hello! Dravr's Ultra-Trail Agent here."), name: productName, time: "09:55",
                    phase: .streaming(spokenStatus: replying)
                ) {
                    ProgressNote("dispatch", state: .running)
                }
                AgentMessage(AttributedString(), name: productName, phase: .streaming(spokenStatus: replying))
                AgentMessage(AttributedString(groupAnswer), name: agentName, role: agentRole, time: "09:57")
            }
        }

        static var notes: some View {
            VStack(spacing: BorealTokens.Spacing.mdMinus) {
                DayPill("Today")
                ProgressNote("prompt_assembly", state: .finished)
                ProgressNote("dispatch", state: .running)
                SystemNote(lines: ["The resource is temporarily unavailable"], symbol: "exclamationmark.triangle")
            }
        }

        static var cards: some View {
            VStack(spacing: BorealTokens.Spacing.mdMinus) {
                SessionCard(title: activityLine, overline: "Today", detail: "ride", status: ("done", .success))
                SessionCard(title: "This week · 23–28 Nov", detail: "6 sessions") {
                    MetricRow(activity, value: "50 km", detail: "Mon 23 Nov")
                    MetricRow(activity, value: "50 km", detail: "Tue 24 Nov")
                    MetricRow(activity, value: "50 km", detail: "Sat 28 Nov", isEmphasised: true)
                }
                SessionCard(title: "Rest", overline: "Tomorrow · Sunday")
                StatusLine(offline, tone: .warning)
            }
        }

        static var buttons: some View {
            VStack(spacing: BorealTokens.Spacing.smMd) {
                ForEach(BorealPillButtonStyle.Kind.allCases, id: \.self) { kind in
                    Button {
                    } label: {
                        Text(verbatim: "Retry")
                    }
                    .buttonStyle(BorealPillButtonStyle(kind))
                }
                HStack(spacing: BorealTokens.Spacing.smMd) {
                    GlassCircleButton(symbol: "arrow.up", accessibilityLabel: send, isProminent: true) {}
                    GlassCircleButton(symbol: "stop.fill", accessibilityLabel: stop) {}
                }
            }
        }

        static var composers: some View {
            VStack(spacing: BorealTokens.Spacing.medium) {
                ComposerBar(
                    text: .constant(""), prompt: groupPrompt, fieldLabel: groupField, primary: .send(label: send) {})
                ComposerBar(
                    text: .constant(question), prompt: groupPrompt, fieldLabel: groupField,
                    primary: .send(label: send) {})
                ComposerBar(
                    text: .constant(""), prompt: groupPrompt, fieldLabel: groupField, primary: .stop(label: stop) {})
            }
        }

        static var strips: some View {
            VStack(spacing: BorealTokens.Spacing.medium) {
                TodayStrip(
                    overline: "Today", title: activityLine, suffix: "done",
                    accessibilityLabel: "Today: \(activityLine). Open Today."
                ) {}
                TodayStrip(
                    overline: offline, title: activityLine, tone: .warning,
                    accessibilityLabel: "Today: \(activityLine). Open Today."
                ) {}
                TodayStrip(
                    overline: "Today · on Garmin Connect", title: "Threshold · 3 × 8 min", suffix: "57 min",
                    bars: structureBars, accessibilityLabel: "Today: Threshold · 3 × 8 min, 57 min. Open Today."
                ) {}
                TodayStrip(
                    overline: "Tomorrow · Sunday", title: "Rest",
                    accessibilityLabel: "Tomorrow, Sunday: Rest. Open the plan.")
            }
        }

        /// 15 min warm-up, three sets of 8 min on and 4 min off, 10 min cool-down.
        static let structureBars: [StructureChart.Bar] = [
            .init(seconds: 900, isWork: false),
            .init(seconds: 480, isWork: true), .init(seconds: 240, isWork: false),
            .init(seconds: 480, isWork: true), .init(seconds: 240, isWork: false),
            .init(seconds: 480, isWork: true), .init(seconds: 240, isWork: false),
            .init(seconds: 600, isWork: false),
        ]

        static var structure: some View {
            StructureChart(
                bars: structureBars,
                accessibilityLabel: "Structure: warm-up, 3 × 8 min on, 4 min off, cool-down")
        }

        static var timeline: some View {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.smMd) {
                TimelineRow(
                    "Answer today's check-in", time: "08:00", state: .upcoming,
                    accessibilityLabel: "Answer today's check-in"
                ) {}
                TimelineRow(
                    "Marc updated your plan", time: "08:41", state: .noted, accessibilityLabel: "Marc updated your plan"
                )
                TimelineRow(
                    "Threshold · 3 × 8 min", time: nil, state: .upcoming,
                    accessibilityLabel: "Coming up: Threshold · 3 × 8 min")
                TimelineRow(activityLine, time: "07:12", accessibilityLabel: "Done: \(activityLine)")
                TimelineRow(
                    "Check-in answered", time: "08:12", accessibilityLabel: "Check-in answered",
                    accessibilityHint: "Edit your check-in answer"
                ) {}
            }
        }

        static var planDay: some View {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.large) {
                timeline
                SessionSection(title: "Threshold · 3 × 8 min", detail: "57 min · Z4") {
                    MetricRow("Warm-up", value: "15 min · Z2")
                    MetricRow(
                        "3 × Interval", value: "8 min · Threshold", detail: "Recovery · 4 min · Z1", isEmphasised: true)
                    MetricRow("Cool-down", value: "10 min · Z1")
                }
                SessionSection(title: "Rest", symbol: "sofa.fill", detail: "A planned day off training.")
                VStack(spacing: 0) {
                    WeekDayRow(
                        weekday: "Fri", day: "27", spokenDate: "Friday, November 27",
                        lines: [.init("Nothing planned", isMuted: true)], details: [activityLine], status: "done")
                    WeekDayRow(
                        weekday: "Sat", day: "28", spokenDate: "Saturday, November 28", todayLabel: "Today",
                        lines: [.init(title: "Long run", suffix: "1h 30m")])
                    WeekDayRow(
                        weekday: "Sun", day: "29", spokenDate: "Sunday, November 29",
                        lines: [.init("Rest", isMuted: true)])
                }
            }
        }

        static var rooms: some View {
            VStack(spacing: BorealTokens.Spacing.small) {
                RoomTitle(
                    name: groupName, subtitle: "Félix Morin, coach · Laurence Caron, coach",
                    avatar: .symbol("person.2"), shape: .roundedSquare)
                SectionHeader("Threads", trailing: "3")
                RoomRow(name: productName, avatar: .mark, preview: roomPreview, time: "09:55")
                RoomRow(name: groupName, avatar: .initials("RG"), shape: .roundedSquare, time: "09:57")
                RoomRow(
                    name: "Adam Thibault", avatar: .initials("AT"), preview: groupName, hasUnread: true,
                    unreadLabel: "Unread messages")
            }
        }

        #if !os(watchOS)
            static var pagesControl: some View {
                VStack(spacing: BorealTokens.Spacing.medium) {
                    ForEach([0, 0.5, 1], id: \.self) { position in
                        PagesControl(
                            [.init(0, title: "Athletes", mark: "Something is waiting for you"), .init(1, title: "Me")],
                            selection: position < 1 ? 0 : 1, position: position
                        ) { _ in }
                    }
                }
            }
        #endif

        // A status command's controls and a reconnect prompt, from captures of the send route.
        static let choicesTitle = "Your profile"
        static let reconnectBefore = "Your Whoop connection has expired. Reconnect here:"
        static let reconnectAfter = "Once reconnected, ask me again."

        static var replyCards: some View {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.mdMinus) {
                ReplyChoices(
                    title: choicesTitle,
                    choices: [
                        .init(id: 0, label: "Tell me more about me", opensLink: false) {},
                        .init(id: 1, label: "Help", opensLink: false) {},
                        .init(id: 2, label: "Open on the web", opensLink: true) {},
                    ])
                ReconnectCard(before: reconnectBefore, actionLabel: "Reconnect Whoop", after: reconnectAfter) {}
                ClaimChips([
                    .init(claim: "21.91 km on Wednesday", status: "unsupported", isContradicted: false),
                    .init(claim: "VO2max 72", status: "contradicted", isContradicted: true),
                ])
                PreformattedCard(activityLine)
                TopicRule("Today")
            }
        }

        static var loading: some View { LoadingState("Loading...") }

        static var empty: some View {
            ContentState(
                .empty, symbol: "bubble.left", title: "No threads yet.",
                message: "Nothing here yet. Write the first message.")
        }

        static var failure: some View {
            ContentState(
                .failure, symbol: "wifi.slash", title: "Your threads couldn't be loaded.",
                message: "You're offline. Check your connection and try again."
            ) {
                Button {
                } label: {
                    Text(verbatim: "Retry")
                }
            }
        }

        static var thread: some View {
            ScrollView {
                VStack(spacing: BorealTokens.Spacing.mdMinus) {
                    DayPill("Today")
                    MessageBubble(coachText, sender: coach, time: "08:55")
                    MessageBubble(question, sender: own, footnote: "via mobile · 09:54")
                    ProgressNote("prompt_assembly", state: .finished)
                    ProgressNote("dispatch", state: .finished)
                    AgentMessage(AttributedString(reply), name: productName, time: "09:54", reveal: answeredBy)
                }
                .padding(.horizontal, BorealTokens.Spacing.medium)
            }
            .background(BorealTokens.Colors.surface)
            .safeAreaInset(edge: .bottom) {
                ThreadDock {
                    TodayStrip(
                        overline: "Today", title: activityLine, suffix: "done",
                        accessibilityLabel: "Today: \(activityLine). Open Today."
                    ) {}
                } composer: {
                    ComposerBar(
                        text: .constant(""), prompt: groupPrompt, fieldLabel: groupField,
                        primary: .send(label: send) {})
                }
            }
        }

        #if !os(watchOS)
            @ViewBuilder
            static func sheetBody(_ pane: SheetSampleHost.Pane) -> some View {
                switch pane {
                case .today:
                    SectionHeader("Today")
                    SessionCard(title: activityLine, detail: "ride", status: ("done", .success)) {
                        MetricRow(activity, value: "50 km", detail: "strava")
                    }
                case .week:
                    SectionHeader("This week · 23–28 Nov", trailing: "6 sessions")
                    SessionCard(title: activityLine, overline: "Mon 23 Nov", status: ("done", .success))
                    SessionCard(title: activityLine, overline: "Tue 24 Nov", status: ("done", .success))
                    SessionCard(title: activityLine, overline: "Wed 25 Nov", status: ("done", .success))
                    SessionCard(title: activityLine, overline: "Sat 28 Nov · Today", status: ("done", .success))
                    SessionCard(title: "Rest", overline: "Tomorrow · Sunday")
                }
            }
        #endif
    }

    #if !os(watchOS)
        /// A page that presents the sheet scaffold as the app would, over the sample thread.
        struct SheetSampleHost: View {
            enum Pane: Hashable { case today, week }

            @State private var isPresented = true
            @State private var pane: Pane

            init(pane: Pane = .today) {
                _pane = State(initialValue: pane)
            }

            var body: some View {
                ComponentSamples.thread.sheet(isPresented: $isPresented) {
                    SheetScaffold(title: "Today", onClose: close) {
                        ViewSwitcher(
                            "View", selection: $pane, options: [.init(.today, "Today"), .init(.week, "Week")])
                    } content: {
                        ComponentSamples.sheetBody(pane)
                    } footer: {
                        Button {
                        } label: {
                            Text(verbatim: "Ask for a change to this session").frame(maxWidth: .infinity)
                        }
                    }
                }
            }

            private func close() {
                isPresented = false
            }
        }
    #endif
#endif
