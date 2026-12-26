import UIKit

final class MainController: UIViewController {
    private let web = WebScreen()
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func loadView() {
        web.presenter = self
        view = web.view
    }
}
