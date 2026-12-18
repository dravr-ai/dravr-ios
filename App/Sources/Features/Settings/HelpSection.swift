// ABOUTME: Settings' help section: the help centre on dravr.ai, and a new email to Dravr support with its address shown.
// ABOUTME: Both come from SupportContact, the one place the app keeps where support is reached.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import DravrFoundation
import DravrStrings
import SwiftUI

/// The help section of Settings: the help centre, which opens its page in the browser as the legal
/// documents do, and support by email, whose address stays in view as the row's value, for a
/// person who would rather write from another account.
struct HelpSection: View {
    var body: some View {
        Section {
            if let helpCenter = SupportContact.helpCenter {
                Link(destination: helpCenter) {
                    SymbolRowLabel(String(localized: L10n.About.helpCenter), symbol: "questionmark.circle")
                }
                .accessibilityValue(Text(verbatim: SupportContact.helpCenterAddress))
                .accessibilityHint(Text(L10n.Companion.Support.helpCenterHint))
            }
            SupportMailButton(subject: L10n.Companion.Support.subjectHelp) {
                SymbolRowLabel(
                    String(localized: L10n.Companion.Support.email), symbol: "envelope",
                    value: SupportContact.address)
            }
            .accessibilityLabel(Text(L10n.Companion.Support.email))
            .accessibilityValue(Text(verbatim: SupportContact.address))
        } header: {
            SectionHeader(String(localized: L10n.Common.help))
        }
    }
}

#if DEBUG
    #Preview("Help") {
        Form {
            HelpSection()
        }
        .settingsForm()
    }
#endif
