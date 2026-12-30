import SwiftUI
import UIKit

/// The panel PraiseLineup opens over a chord page in the share sheet (PLS-649). It reads the page, shows the song it found and the Add to list,
/// and on Save hands the song to the app through the app group; the app adds it the next time it opens or comes to the front.
final class ShareViewController: UIViewController {
    private var model: SharePanelModel?

    override func viewDidLoad() {
        super.viewDidLoad()
        let model = SharePanelModel(close: { [weak self] in self?.extensionContext?.completeRequest(returningItems: nil) })
        self.model = model
        let host = UIHostingController(rootView: SharePanelView(model: model))
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: view.topAnchor), host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor), host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        host.didMove(toParent: self)
        SharedPageWebView.forgetEarlierPages(in: .standard)
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        Task { @MainActor in await model.start(items: items) }
    }
}
