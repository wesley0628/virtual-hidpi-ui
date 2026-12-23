import AppKit
import SwiftUI

// Render the app's views using simulated display readings and check menu actions.
@main
@MainActor
final class Preview: NSObject, NSApplicationDelegate {
    let controller = DisplayController(backend: FakeDisplay(), defaults: nil)
    lazy var application = Application(controller: controller)
    var window: NSWindow!
    static func main() {
        let app = NSApplication.shared
        let delegate = Preview()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func capture(_ name: String) async {
        try? await Task.sleep(nanoseconds: 450_000_000)
        let view = window.contentView!.superview!
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        let data = rep.representation(using: .png, properties: [:])!
        let path = CommandLine.arguments[1] + "/" + name + ".png"
        try! data.write(to: URL(fileURLWithPath: path))
        print("Rendered", name, view.bounds, window.frame)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        application.installPanel()
        window = application.window
        window.appearance = NSAppearance(named: .aqua)
        application.showWindow()
        Task {
            controller.draft.refreshRate = .hz120
            await capture("Light")
            controller.draft.choose(Resolution(1440, 2560))
            await controller.apply()
            window.appearance = NSAppearance(named: .darkAqua)
            await capture("Dark")
            controller.draft.choose(Resolution(1512, 982))
            controller.draft.refreshRate = .hz120
            window.appearance = NSAppearance(named: .aqua)
            await capture("MacBook")
            controller.draft.choose(Resolution(2456, 1228))
            controller.draft.refreshRate = .hz60
            window.appearance = NSAppearance(named: .aqua)
            await capture("Custom")
            window.performClose(nil)
            try? await Task.sleep(nanoseconds: 300_000_000)
            precondition(!window.isVisible && controller.running)
            let menu = application.status.menu!
            menu.update()
            let reopen = menu.indexOfItem(withTitle: "打开控制面板")
            guard reopen >= 0 && menu.item(withTitle: "切换分辨率")?.submenu?.numberOfItems == 5 else {
                print("Menu check failed", menu.items.map { ($0.title, $0.submenu?.numberOfItems) })
                exit(1)
            }
            controller.saveCustomResolution(Resolution(2456, 1228), name: "自定义测试")
            menu.update()
            let modesMenu = menu.item(withTitle: "切换分辨率")?.submenu
            precondition(modesMenu?.numberOfItems == 7 &&
                         modesMenu?.item(withTitle: "2456 × 1228  ·  自定义测试") != nil)
            menu.performActionForItem(at: reopen)
            precondition(window.isVisible && controller.running)
            let rates = menu.item(withTitle: "刷新率")!.submenu!
            precondition(rates.numberOfItems == 2 && rates.item(withTitle: "120 Hz")?.state == .on)
            rates.performActionForItem(at: rates.indexOfItem(withTitle: "60 Hz"))
            try? await Task.sleep(nanoseconds: 100_000_000)
            precondition(controller.live?.rate == 60 && controller.applied?.size == Resolution(1440, 2560))
            let updated = menu.item(withTitle: "刷新率")!.submenu!
            precondition(updated.item(withTitle: "60 Hz")?.state == .on)
            updated.performActionForItem(at: updated.indexOfItem(withTitle: "120 Hz"))
            try? await Task.sleep(nanoseconds: 100_000_000)
            precondition(controller.live?.rate == 120 && controller.applied?.size == Resolution(1440, 2560))
            menu.performActionForItem(at: menu.indexOfItem(withTitle: "关闭虚拟显示器"))
            precondition(!controller.running)
            print("PASS — window close, menu restore, mode list, saved custom, 120 → 60 → 120 Hz and stop")
            NSApp.terminate(nil)
        }
    }
}
