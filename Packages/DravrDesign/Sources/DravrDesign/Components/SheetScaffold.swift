// ABOUTME: The frame of a sheet such as Today / Week: system bar buttons, a title or a view switcher, a scrolling body, a pinned foot.
// ABOUTME: All of its chrome is the system's (navigation bar, segmented picker, close and confirm roles), so it is glass for free.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

// The watch shows only what is done in one gesture and has no principal bar item or segmented
// picker, so the sheet scaffold exists on the phone and the Mac alone.
#if !os(watchOS)
    public import SwiftUI

    /// The scaffold of a sheet. Present it with `.sheet`; the panel is the Boreal surface in both
    /// appearances, and its bar and buttons stay the system's glass.
    ///
    /// The body always scrolls, so the sheet holds at the largest text sizes. The bar's buttons are the
    /// system's close and confirm buttons, which bring their own symbols, labels and glass. The foot
    /// is pinned under the body at the standard sizes and ends the body at the accessibility sizes,
    /// where a pinned button wrapping to several lines would cover a third of the sheet.
    ///
    /// ```swift
    /// .sheet(isPresented: $isPresented) {
    ///     SheetScaffold(title: todayTitle, onConfirm: { isPresented = false }) {
    ///         ViewSwitcher(viewLabel, selection: $view, options: [.init(.today, todayTitle), .init(.week, weekTitle)])
    ///     } content: {
    ///         SessionCard(title: day.workout) { rows }
    ///     }
    /// }
    /// ```
    public struct SheetScaffold<Principal: View, Content: View, Footer: View>: View {
        private let title: String
        private let onClose: (() -> Void)?
        private let onConfirm: (() -> Void)?
        private let refresh: (@Sendable () async -> Void)?
        private let principal: Principal
        private let content: Content
        private let footer: Footer
        @Environment(\.dynamicTypeSize) private var dynamicTypeSize

        /// Creates a sheet scaffold.
        ///
        /// - Parameters:
        ///   - title: The sheet's title: shown in the bar unless `principal` replaces it, and always what VoiceOver
        ///     calls the sheet.
        ///   - onClose: Shows the system close button at the leading edge.
        ///   - onConfirm: Shows the system confirm button at the trailing edge.
        ///   - refresh: What a pull on the body reads again; without one the body has no pull to refresh.
        ///   - principal: What replaces the title in the bar, usually a `ViewSwitcher`.
        ///   - content: The scrolling body.
        ///   - footer: What stays pinned under the body, usually the sheet's one filled button; at the
        ///     accessibility sizes it scrolls in as the body's last element.
        public init(
            title: String, onClose: (() -> Void)? = nil, onConfirm: (() -> Void)? = nil,
            refresh: (@Sendable () async -> Void)? = nil,
            @ViewBuilder principal: () -> Principal, @ViewBuilder content: () -> Content,
            @ViewBuilder footer: () -> Footer
        ) {
            self.title = title
            self.onClose = onClose
            self.onConfirm = onConfirm
            self.refresh = refresh
            self.principal = principal()
            self.content = content()
            self.footer = footer()
        }

        /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
        public var body: some View {
            NavigationStack {
                scrolling
                    .navigationTitle(Text(verbatim: title))
                    .inlineNavigationTitle()
                    .toolbar {
                        if let onClose {
                            ToolbarItem(placement: .cancellationAction) {
                                Button(role: .close, action: onClose)
                            }
                        }
                        if Principal.self != EmptyView.self {
                            ToolbarItem(placement: .principal) { principal }
                        }
                        if let onConfirm {
                            ToolbarItem(placement: .confirmationAction) {
                                Button(role: .confirm, action: onConfirm)
                            }
                        }
                    }
                    .navigationBackground(Self.background)
            }
            .tint(BorealTokens.Colors.primary)
            .presentationBackground(Self.background)
        }

        /// What the sheet is drawn on, in both appearances: the Boreal surface every screen sits
        /// on, so a card or a row reads the same in a sheet as behind it. Its bar stays the system's.
        static var background: Color {
            BorealTokens.Colors.surface
        }

        /// The body, with the pinned foot under it only when there is one and the text is at a
        /// standard size. An empty bar is not harmless: with one, a flick on a body shorter than the
        /// sheet left the body scrolled past its end and the sheet blank (`TodayUITests` flicks and
        /// checks the first row is still on screen). The bounce is kept, so a short body can still
        /// be pulled to refresh. At the accessibility sizes the foot is the body's last element
        /// instead (``scrollsFooter``).
        @ViewBuilder private var scrolling: some View {
            if Footer.self == EmptyView.self || scrollsFooter {
                scrollView
            } else {
                scrollView.safeAreaBar(edge: .bottom) {
                    styledFooter
                        .padding(.horizontal, BorealTokens.Spacing.medium)
                        .padding(.bottom, BorealTokens.Spacing.small)
                }
            }
        }

        /// Whether the foot scrolls with the body rather than staying pinned under it. At the
        /// accessibility sizes a one-line button grows to several lines, and pinned it covered the
        /// bottom third of the sheet and the answer under it (the check-in's send, four lines at
        /// Accessibility XXXL): there it is the body's last element, reached by scrolling.
        private var scrollsFooter: Bool {
            Footer.self != EmptyView.self && dynamicTypeSize.isAccessibilitySize
        }

        /// The foot in the sheet's one filled pill.
        private var styledFooter: some View {
            footer.buttonStyle(BorealPillButtonStyle(.filled))
        }

        /// The scroll view itself, which carries the pull to refresh so the refresh reaches the
        /// scroll view it belongs to, inside the sheet's navigation stack.
        @ViewBuilder private var scrollView: some View {
            let view = ScrollView {
                VStack(alignment: .leading, spacing: BorealTokens.Spacing.large) {
                    content
                    if scrollsFooter {
                        styledFooter
                    }
                }
                .padding(.horizontal, BorealTokens.Spacing.medium)
                .padding(.vertical, BorealTokens.Spacing.small)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let refresh {
                view.refreshable { await refresh() }
            } else {
                view
            }
        }
    }

    extension SheetScaffold where Principal == EmptyView, Footer == EmptyView {
        /// Creates a sheet scaffold that shows its title in the bar and has no pinned foot.
        public init(
            title: String, onClose: (() -> Void)? = nil, onConfirm: (() -> Void)? = nil,
            refresh: (@Sendable () async -> Void)? = nil, @ViewBuilder content: () -> Content
        ) {
            self.init(
                title: title, onClose: onClose, onConfirm: onConfirm, refresh: refresh, principal: { EmptyView() },
                content: content, footer: { EmptyView() })
        }
    }

    extension SheetScaffold where Footer == EmptyView {
        /// Creates a sheet scaffold with no pinned foot.
        public init(
            title: String, onClose: (() -> Void)? = nil, onConfirm: (() -> Void)? = nil,
            refresh: (@Sendable () async -> Void)? = nil, @ViewBuilder principal: () -> Principal,
            @ViewBuilder content: () -> Content
        ) {
            self.init(
                title: title, onClose: onClose, onConfirm: onConfirm, refresh: refresh, principal: principal,
                content: content, footer: { EmptyView() })
        }
    }

    extension View {
        /// Sets what a navigation stack draws its screen on, where the platform has one to set.
        fileprivate func navigationBackground(_ color: Color) -> some View {
            #if os(macOS)
                background(color)
            #else
                containerBackground(color, for: .navigation)
            #endif
        }

        /// Keeps a sheet's title in the bar, where the platform has a bar to keep it in.
        fileprivate func inlineNavigationTitle() -> some View {
            #if os(macOS)
                self
            #else
                navigationBarTitleDisplayMode(.inline)
            #endif
        }
    }

    /// The switch between the views of one sheet, such as Today and Week: the system's segmented picker.
    ///
    /// The segmented picker keeps its own small type at the accessibility text sizes, so there the
    /// options become side-by-side pill buttons that grow with the text (the large-type board's
    /// 52 pt segments), the selected one filled. VoiceOver hears each as a button and which is selected.
    ///
    /// ```swift
    /// ViewSwitcher(viewLabel, selection: $view, options: [.init(.today, todayTitle), .init(.week, weekTitle)])
    /// ```
    public struct ViewSwitcher<Value: Hashable>: View {
        /// One view the switcher offers.
        public struct Option {
            let value: Value
            let title: String

            /// Creates an option: the value it selects and the title it shows.
            public init(_ value: Value, _ title: String) {
                self.value = value
                self.title = title
            }
        }

        @Environment(\.dynamicTypeSize) private var dynamicTypeSize
        @Binding private var selection: Value
        private let label: String
        private let options: [Option]

        /// Creates a switcher. `label` is what VoiceOver calls the group of options.
        public init(_ label: String, selection: Binding<Value>, options: [Option]) {
            _selection = selection
            self.label = label
            self.options = options
        }

        /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
        public var body: some View {
            if dynamicTypeSize.isAccessibilitySize {
                pills
            } else {
                segmented
            }
        }

        private var pills: some View {
            HStack(spacing: BorealTokens.Spacing.small) {
                ForEach(options, id: \.value) { option in
                    let isSelected = option.value == selection
                    Button {
                        selection = option.value
                    } label: {
                        Text(verbatim: option.title).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(BorealPillButtonStyle(isSelected ? .filled : .neutral))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: label))
        }

        private var segmented: some View {
            Picker(selection: $selection) {
                ForEach(options, id: \.value) { option in
                    Text(verbatim: option.title).tag(option.value)
                }
            } label: {
                Text(verbatim: label)
            }
            .pickerStyle(.segmented)
            // The large control is the tallest the bar gives a segment, the closest it comes to the
            // 44 pt touch target.
            .controlSize(.large)
            .labelsHidden()
        }
    }

    #if DEBUG
        #Preview("Sheet") {
            SheetSampleHost()
        }
    #endif
#endif
