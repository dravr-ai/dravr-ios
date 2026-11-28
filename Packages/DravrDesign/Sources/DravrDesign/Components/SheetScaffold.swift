// ABOUTME: The frame of a sheet such as Today / Week: system bar buttons, a title or a view switcher, a scrolling body, a pinned foot.
// ABOUTME: All of its chrome is the system's (navigation bar, segmented picker, close and confirm roles), so it is glass for free.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

// The watch shows only what is done in one gesture and has no principal bar item or segmented
// picker, so the sheet scaffold exists on the phone and the Mac alone.
#if !os(watchOS)
    public import SwiftUI

    /// The scaffold of a sheet. Present it with `.sheet`; the system draws the floating glass panel.
    ///
    /// The body always scrolls, so the sheet holds at the largest text sizes. The bar's buttons are the
    /// system's close and confirm buttons, which bring their own symbols, labels and glass.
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
        private let principal: Principal
        private let content: Content
        private let footer: Footer

        /// Creates a sheet scaffold.
        ///
        /// - Parameters:
        ///   - title: The sheet's title: shown in the bar unless `principal` replaces it, and always what VoiceOver
        ///     calls the sheet.
        ///   - onClose: Shows the system close button at the leading edge.
        ///   - onConfirm: Shows the system confirm button at the trailing edge.
        ///   - principal: What replaces the title in the bar, usually a `ViewSwitcher`.
        ///   - content: The scrolling body.
        ///   - footer: What stays pinned under the body, usually the sheet's one filled button.
        public init(
            title: String, onClose: (() -> Void)? = nil, onConfirm: (() -> Void)? = nil,
            @ViewBuilder principal: () -> Principal, @ViewBuilder content: () -> Content,
            @ViewBuilder footer: () -> Footer
        ) {
            self.title = title
            self.onClose = onClose
            self.onConfirm = onConfirm
            self.principal = principal()
            self.content = content()
            self.footer = footer()
        }

        /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
        public var body: some View {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: BorealTokens.Spacing.large) {
                        content
                    }
                    .padding(.horizontal, BorealTokens.Spacing.medium)
                    .padding(.vertical, BorealTokens.Spacing.small)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .safeAreaBar(edge: .bottom) {
                    footer
                        .buttonStyle(BorealPillButtonStyle(.filled))
                        .padding(.horizontal, BorealTokens.Spacing.medium)
                        .padding(.bottom, BorealTokens.Spacing.small)
                }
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
            }
            .tint(BorealTokens.Colors.primary)
        }
    }

    extension SheetScaffold where Principal == EmptyView, Footer == EmptyView {
        /// Creates a sheet scaffold that shows its title in the bar and has no pinned foot.
        public init(
            title: String, onClose: (() -> Void)? = nil, onConfirm: (() -> Void)? = nil,
            @ViewBuilder content: () -> Content
        ) {
            self.init(
                title: title, onClose: onClose, onConfirm: onConfirm, principal: { EmptyView() }, content: content,
                footer: { EmptyView() })
        }
    }

    extension SheetScaffold where Footer == EmptyView {
        /// Creates a sheet scaffold with no pinned foot.
        public init(
            title: String, onClose: (() -> Void)? = nil, onConfirm: (() -> Void)? = nil,
            @ViewBuilder principal: () -> Principal, @ViewBuilder content: () -> Content
        ) {
            self.init(
                title: title, onClose: onClose, onConfirm: onConfirm, principal: principal, content: content,
                footer: { EmptyView() })
        }
    }

    extension View {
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
            Picker(selection: $selection) {
                ForEach(options, id: \.value) { option in
                    Text(verbatim: option.title).tag(option.value)
                }
            } label: {
                Text(verbatim: label)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }

    #if DEBUG
        #Preview("Sheet") {
            SheetSampleHost()
        }
    #endif
#endif
