// ABOUTME: Settings' legal documents: the privacy policy and the terms, each a row that opens its page on dravr.ai.
// ABOUTME: The rows open the page through the system's openURL, as the app opens every web page it links to.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import DravrStrings
import SwiftUI

/// A legal document the app links to, and the page on dravr.ai that holds it.
enum LegalDocument: CaseIterable {
    /// The privacy policy: what Dravr collects, who receives it, and why.
    case privacy
    /// The terms of use.
    case terms

    /// The page's address without its scheme, as VoiceOver reads it after the row's title.
    var address: String {
        switch self {
        case .privacy:
            "dravr.ai/privacy"
        case .terms:
            "dravr.ai/terms"
        }
    }

    /// The page that holds the document, over HTTPS.
    var url: URL? {
        URL(string: "https://\(address)")
    }

    /// The row's title.
    var title: LocalizedStringResource {
        switch self {
        case .privacy:
            L10n.Oauth.Consent.privacyPolicy
        case .terms:
            L10n.Oauth.Consent.terms
        }
    }

    /// The SF Symbol before the title.
    var symbol: String {
        switch self {
        case .privacy:
            "hand.raised"
        case .terms:
            "doc.text"
        }
    }
}

/// The legal documents section of Settings: one row per document, each opening its page.
struct LegalSection: View {
    var body: some View {
        Section {
            ForEach(LegalDocument.allCases, id: \.self) { document in
                if let url = document.url {
                    Link(destination: url) {
                        SymbolRowLabel(String(localized: document.title), symbol: document.symbol)
                    }
                    .accessibilityValue(Text(verbatim: document.address))
                }
            }
        } header: {
            SectionHeader(String(localized: L10n.About.legalDocuments))
        }
    }
}

#if DEBUG
    #Preview("Legal documents") {
        Form {
            LegalSection()
        }
        .settingsForm()
    }
#endif
