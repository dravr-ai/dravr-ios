// ABOUTME: Notification content extension: hosts the SwiftUI view shown when a notification is expanded.
// ABOUTME: Copies the notification's own title and body into an observable model; it adds no content of its own.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import SwiftUI
import UIKit
import UserNotifications
import UserNotificationsUI

/// The text of the notification being shown.
@Observable
final class NotificationContentModel {
    var title = ""
    var body = ""
}

final class NotificationViewController: UIViewController, UNNotificationContentExtension {
    private let model = NotificationContentModel()

    override func viewDidLoad() {
        super.viewDidLoad()
        let host = UIHostingController(rootView: NotificationContentView(model: model))
        host.sizingOptions = .preferredContentSize
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        host.didMove(toParent: self)
    }

    override func preferredContentSizeDidChange(forChildContentContainer container: any UIContentContainer) {
        super.preferredContentSizeDidChange(forChildContentContainer: container)
        preferredContentSize = container.preferredContentSize
    }

    func didReceive(_ notification: UNNotification) {
        let content = notification.request.content
        model.title = content.title
        model.body = content.body
    }
}

struct NotificationContentView: View {
    let model: NotificationContentModel

    var body: some View {
        VStack(alignment: .leading) {
            Text(verbatim: model.title)
                .borealText(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: model.body)
                .borealText(.body)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
    }
}

#Preview {
    // The title and body a notification would carry come from the server; a preview has none, so
    // it shows the view's own layout around the product name from the system.
    let model = NotificationContentModel()
    model.title = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? ""
    return NotificationContentView(model: model)
}
