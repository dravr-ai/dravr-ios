// ABOUTME: Hears the platform's /sign-in-check page tell the app how a provider's robot check ended.
// ABOUTME: Registers the handler the page posts to and hands each message, with the origin that posted it, to the sheet.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import WebKit

/// One message a page in the sign-in's web view posted to the app.
struct SignInCheckMessage {
    /// The message, as the page posted it.
    let body: String
    /// The scheme, host and port of the page that posted it, which the sign-in checks against
    /// the check it opened.
    let origin: URL
}

/// The handler the `/sign-in-check` page posts its last word to.
///
/// The page tells the app that loaded it how the check ended by posting JSON to the
/// `dravrSignInCheck` script message handler itself
/// (`window.webkit.messageHandlers.dravrSignInCheck.postMessage`; the shape is
/// `SignInCheckAppMessage` in dravr-platform `@pierre/shared-types`), also when its link carries no
/// token. ``AccountSignInModel/takeoverEnded(_:from:)`` reads the message and hears only the page
/// of the check it opened.
final class SignInCheckBridge: NSObject, WKScriptMessageHandler {
    /// The name the page posts under.
    private static let handlerName = "dravrSignInCheck"
    /// The port `WKSecurityOrigin` reports for an origin on its scheme's default port.
    private static let defaultPort = 0

    /// The messages main-frame pages posted, in order.
    let messages: AsyncStream<SignInCheckMessage>
    private let continuation: AsyncStream<SignInCheckMessage>.Continuation

    override init() {
        (messages, continuation) = AsyncStream.makeStream()
        super.init()
    }

    deinit {
        continuation.finish()
    }

    /// A content controller that hands every post to `dravrSignInCheck` here.
    func contentController() -> WKUserContentController {
        let controller = WKUserContentController()
        controller.add(self, name: Self.handlerName)
        return controller
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, let body = message.body as? String,
            let origin = Self.url(of: message.frameInfo.securityOrigin)
        else {
            return
        }
        continuation.yield(SignInCheckMessage(body: body, origin: origin))
    }

    /// `origin` as a URL with no path: its scheme, host and, when it names one, its port.
    private static func url(of origin: WKSecurityOrigin) -> URL? {
        var components = URLComponents()
        components.scheme = origin.protocol
        components.host = origin.host
        if origin.port != defaultPort {
            components.port = origin.port
        }
        return components.url
    }
}
