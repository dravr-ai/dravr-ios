// ABOUTME: A button that opens a new email to Dravr support about one subject, and says where to write when none opens.
// ABOUTME: The standing screens and Settings share it, so every way to reach support starts the same email.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import DravrFoundation
import DravrStrings
import SwiftUI

/// Opens the person's mail app on a new email to ``SupportContact/address`` with `subject` filled
/// in. When nothing opens it, which happens on an iPhone with no mail app, an alert gives the
/// address to write to from anywhere else.
///
/// The caller draws the label and picks the button style, as for any button:
///
/// ```swift
/// SupportMailButton(subject: L10n.Companion.Support.subjectSuspended) {
///     Text(L10n.Companion.Support.email)
/// }
/// .buttonStyle(BorealPillButtonStyle(.filled))
/// ```
struct SupportMailButton<Label: View>: View {
    let subject: LocalizedStringResource
    @ViewBuilder let label: Label
    @Environment(\.openURL) private var openURL
    @State private var isUnopened = false

    var body: some View {
        Button(action: write, label: { label })
            .accessibilityHint(Text(L10n.Companion.Support.emailHint))
            // No action of its own: the system adds its OK, which is all an answer to "write here" needs.
            .alert(Text(L10n.Companion.Support.mailUnavailableTitle), isPresented: $isUnopened) {
            } message: {
                // Resolved to a plain string first: as a resource, Text reads it as Markdown and
                // turns the address into a mail link, the very thing that just failed.
                Text(
                    verbatim: String(
                        localized: L10n.Companion.Support.mailUnavailableBody(address: SupportContact.address)))
            }
    }

    private func write() {
        guard let mail = SupportContact.mail(subject: String(localized: subject)) else {
            isUnopened = true
            return
        }
        openURL(mail) { accepted in
            if !accepted {
                isUnopened = true
            }
        }
    }
}

#Preview("Support mail") {
    SupportMailButton(subject: L10n.Companion.Support.subjectHelp) {
        Text(L10n.Companion.Support.email)
            .frame(maxWidth: .infinity)
    }
    .buttonStyle(BorealPillButtonStyle(.filled))
    .padding()
}
