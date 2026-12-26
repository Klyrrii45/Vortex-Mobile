import UIKit
import WebKit

struct PageState: Decodable, Equatable {
    struct Control: Decodable, Equatable {
        let key: Int, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat
        let title: String, symbol: String, kind: String
        let disabled: Bool, pressed: Bool
    }
    let tab: String, bar: Bool, badge: Int, width: CGFloat, controls: [Control]
}

final class MainController: UITabBarController, UITabBarControllerDelegate {
    private let web = WebScreen()
    private let pages = [("contacts", "Контакты", "person.crop.circle.fill"),
                         ("calls", "Звонки", "phone.fill"),
                         ("chats", "Чаты", "bubble.left.and.bubble.right.fill"),
                         ("settings", "Настройки", "gearshape.fill")]
    private var state: PageState?
    private var elements = [Int:UIButton]()
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    override func viewDidLoad() {
        super.viewDidLoad()
        delegate = self
        view.backgroundColor = .black
        viewControllers = pages.enumerated().map { index, item in
            let page = UIViewController()
            page.view.backgroundColor = .black
            page.tabBarItem = UITabBarItem(title:item.1, image:UIImage(systemName:item.2), tag:index)
            return page
        }
        selectedIndex = 2
        tabBar.tintColor = .white
        web.presenter = self
        web.onState = { [weak self] in self?.apply($0) }
        attachWeb()
        showBar(false)
    }
    private func attachWeb() {
        guard let page = selectedViewController?.view, web.view.superview !== page else { return }
        web.view.frame = page.bounds
        web.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        page.addSubview(web.view)
    }
    func tabBarController(_ controller: UITabBarController, didSelect viewController: UIViewController) {
        attachWeb()
        web.send("tab",pages[selectedIndex].0)
    }
    private func apply(_ next: PageState) {
        guard next != state else { return }
        state = next
        if let idx = pages.firstIndex(where:{$0.0 == next.tab}), idx != selectedIndex {
            selectedIndex = idx
            attachWeb()
        }
        viewControllers?[2].tabBarItem.badgeValue = next.badge > 0 ? String(min(999,next.badge)) : nil
        showBar(next.bar)
        if #available(iOS 26.0, *) { render(next) }
    }
    // The original HTML buttons keep focus, form submission and VoiceOver.
    @available(iOS 26.0, *)
    private func render(_ next: PageState) {
        guard next.width > 0 else { return }
        let scale = web.view.bounds.width / next.width
        let live = Set(next.controls.map { $0.key })
        for key in Array(elements.keys) where !live.contains(key) {
            elements.removeValue(forKey:key)?.removeFromSuperview()
        }
        for item in next.controls.prefix(60) {
            let b = elements[item.key] ?? UIButton(type:.system)
            if b.superview == nil {
                b.isUserInteractionEnabled = false
                b.isAccessibilityElement = false
                b.accessibilityElementsHidden = true
                web.view.addSubview(b)
                elements[item.key] = b
            }
            b.frame = CGRect(x:item.x*scale,y:item.y*scale,width:item.w*scale,height:item.h*scale)
            var cfg: UIButton.Configuration = item.kind == "plain" ? .glass() : .prominentGlass()
            cfg.baseBackgroundColor = item.kind == "danger" ? .systemRed : item.kind == "accept" ? .systemGreen : item.kind == "primary" ? .systemIndigo : nil
            cfg.baseForegroundColor = .white
            cfg.contentInsets = .zero
            cfg.cornerStyle = .capsule
            if !item.symbol.isEmpty { cfg.image = UIImage(systemName:item.symbol) }
            else { cfg.title = item.title }
            b.configuration = cfg
            b.titleLabel?.adjustsFontSizeToFitWidth = true
            b.titleLabel?.minimumScaleFactor = 0.7
            b.isEnabled = !item.disabled
            b.isHighlighted = item.pressed
        }
    }
    private func showBar(_ visible: Bool) {
        if #available(iOS 18.0, *) {
            if isTabBarHidden == visible { setTabBarHidden(!visible,animated:false) }
        } else { tabBar.isHidden = !visible }
    }
}
