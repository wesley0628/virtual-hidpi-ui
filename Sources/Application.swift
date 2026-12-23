import SwiftUI
import AppKit

@MainActor
enum AppWindow {
    static func make(_ controller: DisplayController) -> NSWindow {
        let rect = NSRect(origin: .zero, size: MainView.size)
        let window = NSWindow(contentRect: rect, styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = "Virtual HiDPI"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        let host = NSHostingView(rootView: MainView(controller: controller))
        host.sizingOptions = []
        host.frame = rect
        window.contentView = host
        window.center()
        return window
    }
}

#if !TESTING
@main
#endif
@MainActor
final class Application: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private let controller: DisplayController
    private(set) var window: NSWindow!
    private(set) var status: NSStatusItem!
    private var startedAsLoginItem = false

    init(controller: DisplayController) {
        self.controller = controller
        super.init()
    }

    static func main() {
        let app = NSApplication.shared
        let delegate = Application(controller: DisplayController(backend: VirtualDisplay()))
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        let event = NSAppleEventManager.shared().currentAppleEvent
        startedAsLoginItem = event?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue ==
            OSType(keyAELaunchedAsLogInItem)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        controller.refreshLogin()
        installPanel()
        if !startedAsLoginItem || !controller.login { showWindow() }
        if controller.login { controller.begin() }
    }

    func installPanel() {
        installMainMenu()
        window = AppWindow.make(controller)
        window.delegate = self
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu
        controller.stateChanged = { [weak self] in self?.refreshStatus() }
        refreshStatus()
    }

    func applicationDidBecomeActive(_ notification: Notification) { controller.refreshLogin() }
    func applicationDidChangeScreenParameters(_ notification: Notification) { controller.scheduleCheck() }
    func applicationWillTerminate(_ notification: Notification) {
        controller.stateChanged = nil
        controller.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWindow()
        return true
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }

    @objc func showWindow() {
        NSApp.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func refreshStatus() {
        let symbol = controller.running ? "display.2" : "display"
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Virtual HiDPI") ??
            NSImage(systemSymbolName: "display", accessibilityDescription: "Virtual HiDPI")
        image?.isTemplate = true
        status.button?.image = image
        let resolution = controller.live.map { "  \($0.size.text) · \($0.rateText)" } ?? ""
        status.button?.toolTip = "Virtual HiDPI · \(controller.status)\(resolution)"
        if let menu = status.menu { menuNeedsUpdate(menu) }
        if controller.notice != nil && !window.isVisible && !controller.busy { showWindow() }
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let result = NSMenuItem(title: title, action: action, keyEquivalent: key)
        result.target = self
        return result
    }

    private func modeMenuTitle(for size: Resolution) -> String {
        if let saved = controller.savedResolution(for: size), let name = saved.displayName {
            return "\(size.text)  ·  \(name)"
        }
        if let preset = Aspect.presetTitle(for: size) {
            return "\(size.text)  ·  \(preset)"
        }
        return size.text
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let live = controller.live.map { "  ·  \($0.size.text)  \($0.hidpi ? "2×" : "1×")  ·  \($0.rateText)" } ?? ""
        menu.addItem(withTitle: "Virtual HiDPI  ·  \(controller.status)\(live)", action: nil, keyEquivalent: "")
        menu.addItem(item("打开控制面板", #selector(showWindow)))
        menu.addItem(.separator())
        if !controller.busy {
            menu.addItem(item(controller.running ? "关闭虚拟显示器" : "开启虚拟显示器", #selector(toggleScreen)))
            if let current = controller.applied {
                let sizes = NSMenu(title: "切换分辨率")
                let baseModes = current.modes.sorted { ($0.width, $0.height) < ($1.width, $1.height) }
                for value in baseModes {
                    let entry = item(modeMenuTitle(for: value), #selector(switchMode(_:)))
                    entry.representedObject = value
                    entry.state = value == current.size ? .on : .off
                    sizes.addItem(entry)
                }
                let extraSaved = controller.savedResolutions.filter { !baseModes.contains($0.size) }
                if !extraSaved.isEmpty {
                    sizes.addItem(.separator())
                    for saved in extraSaved {
                        let entry = item(saved.menuTitle, #selector(switchMode(_:)))
                        entry.representedObject = saved.size
                        entry.state = saved.size == current.size ? .on : .off
                        sizes.addItem(entry)
                    }
                }
                menu.addItem(withTitle: "切换分辨率", action: nil, keyEquivalent: "").submenu = sizes
                let rates = NSMenu(title: "刷新率")
                for rate in RefreshRate.allCases {
                    let entry = item(rate.label, #selector(switchRefreshRate(_:)))
                    entry.representedObject = rate
                    entry.state = rate == controller.live?.nominalRate ? .on : .off
                    rates.addItem(entry)
                }
                menu.addItem(withTitle: "刷新率", action: nil, keyEquivalent: "").submenu = rates
            }
        }
        menu.addItem(item("系统显示器设置…", #selector(openSettings)))
        menu.addItem(.separator())
        menu.addItem(item("退出 Virtual HiDPI", #selector(quit), key: "q"))
    }

    @objc private func switchMode(_ sender: NSMenuItem) {
        guard let size = sender.representedObject as? Resolution, var current = controller.applied,
              current.size != size, !controller.busy else { return }
        current.choose(size)
        controller.draft = current
        controller.begin()
    }

    @objc private func switchRefreshRate(_ sender: NSMenuItem) {
        guard let rate = sender.representedObject as? RefreshRate, var current = controller.applied,
              rate != controller.live?.nominalRate, !controller.busy else { return }
        current.refreshRate = rate
        controller.draft = current
        controller.begin()
    }

    @objc private func toggleScreen() {
        if controller.running { controller.stop() } else { controller.begin() }
    }
    @objc private func openSettings() { Links.settings() }
    @objc private func openProject() { Links.project() }
    @objc private func quit() { NSApp.terminate(nil) }

    private func installMainMenu() {
        let main = NSMenu()
        let app = NSMenu(title: "Virtual HiDPI")
        app.addItem(item("打开控制面板", #selector(showWindow), key: "0"))
        app.addItem(item("系统显示器设置…", #selector(openSettings)))
        app.addItem(.separator())
        app.addItem(withTitle: "隐藏 Virtual HiDPI", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(item("退出 Virtual HiDPI", #selector(quit), key: "q"))
        let edit = NSMenu(title: "编辑")
        edit.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "复制", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let panel = NSMenu(title: "窗口")
        panel.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        panel.addItem(withTitle: "关闭", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        panel.addItem(item("显示控制面板", #selector(showWindow)))
        let help = NSMenu(title: "帮助")
        help.addItem(item("上游开源项目", #selector(openProject)))
        for submenu in [app, edit, panel, help] {
            main.addItem(withTitle: submenu.title, action: nil, keyEquivalent: "").submenu = submenu
        }
        NSApp.mainMenu = main
    }
}
