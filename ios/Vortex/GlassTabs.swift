import UIKit

/// The system tab bar of iOS 26, drawn by iOS itself in Liquid Glass, laid over the Vortex page.
/// A tap only tells the page which screen to show; the page reports back which tab is open.
@available(iOS 26.0, *)
final class GlassTabs: NSObject, UITabBarDelegate {
    private let bar = UITabBar()
    private let search = UIButton(configuration: .glass())
    private weak var chat: ChatController?
    private let keys = ["contacts", "profile", "chats", "settings"]

    init(in chat: ChatController) {
        self.chat = chat
        super.init()
        let titles = ["Контакты", "Профиль", "Чаты", "Настройки"]
        let symbols = ["person.crop.circle", "person.fill", "bubble.left.and.bubble.right.fill", "gearshape.fill"]
        bar.items = keys.indices.map { i in
            UITabBarItem(title: titles[i], image: UIImage(systemName: symbols[i]), tag: i)
        }
        bar.selectedItem = bar.items?[2]
        bar.delegate = self
        search.configuration?.image = UIImage(systemName: "magnifyingglass")
        search.accessibilityLabel = "Поиск"
        search.addAction(UIAction { [weak chat] _ in chat?.choose("search") }, for: .touchUpInside)

        let view = chat.view!
        for item: UIView in [bar, search] {
            item.translatesAutoresizingMaskIntoConstraints = false
            item.isHidden = true
            item.alpha = 0
            view.addSubview(item)
        }
        let area = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: area.leadingAnchor, constant: 12),
            bar.trailingAnchor.constraint(equalTo: search.leadingAnchor, constant: -10),
            bar.bottomAnchor.constraint(equalTo: area.bottomAnchor),
            search.trailingAnchor.constraint(equalTo: area.trailingAnchor, constant: -12),
            search.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            search.widthAnchor.constraint(equalToConstant: 56),
            search.heightAnchor.constraint(equalToConstant: 56)
        ])
    }

    func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
        chat?.choose(keys[item.tag])
    }

    func apply(_ state: TabState) {
        if let i = keys.firstIndex(of: state.tab), bar.selectedItem !== bar.items?[i] {
            bar.selectedItem = bar.items?[i]
        }
        bar.items?[2].badgeValue = state.count > 0 ? (state.count > 99 ? "99+" : String(state.count)) : nil
        chat?.view.window?.overrideUserInterfaceStyle = state.dark ? .dark : .light
        let show = state.shown
        guard bar.isHidden == show else { return }
        if show { bar.isHidden = false; search.isHidden = false }
        UIView.animate(withDuration: 0.25, animations: {
            self.bar.alpha = show ? 1 : 0
            self.search.alpha = show ? 1 : 0
        }, completion: { _ in
            if !show { self.bar.isHidden = true; self.search.isHidden = true }
        })
    }
}
