import AppKit
import SwiftUI
import ServiceManagement

// Explicitly use the property wrapper available with Command Line Tools.
typealias ViewState<Value> = SwiftUI.State<Value>

enum Links {
    static let repository = "https://github.com/wesley0628/virtual-hidpi-ui"
    static let upstream = "https://github.com/lawrencehui/virtual-hidpi"

    static func settings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
    static func project() {
        NSWorkspace.shared.open(URL(string: repository)!)
    }
    static func upstreamProject() {
        NSWorkspace.shared.open(URL(string: upstream)!)
    }
}

struct ActionStyle: ButtonStyle {
    var stop = false
    var secondary = false
    var height: CGFloat = 46
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let tint = stop ? Color.red : Color.action
        return configuration.label
            .font(.system(size: height < 40 ? 13 : 15, weight: .semibold))
            .foregroundStyle(secondary ? Color.primary : (stop ? tint : .white))
            .frame(maxWidth: .infinity).frame(height: height)
            .background {
                let shape = RoundedRectangle(cornerRadius: height < 40 ? 9 : 12, style: .continuous)
                if stop || secondary {
                    shape.fill((secondary ? Color.primary : tint).opacity(secondary ? 0.065 : 0.10))
                } else {
                    shape.fill(LinearGradient(colors: [Color(hex: 0x1c8aff),Color(hex: 0x0876f4)],
                                              startPoint: .top, endPoint: .bottom))
                        .shadow(color: Color.action.opacity(0.16), radius: 3, y: 2)
                }
                if configuration.isPressed { shape.fill(.black.opacity(0.12)) }
            }
            .contentShape(Rectangle()).opacity(enabled ? 1 : 0.48)
    }
}

private struct TileIconButton: View {
    let symbol: String
    let tint: Color
    let help: String
    let action: () -> Void
    @ViewState private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(hovering ? tint : Color.secondary)
                .frame(width: 21, height: 21)
                .background(
                    Circle().fill(hovering ? tint.opacity(0.14) : Color.primary.opacity(0.06))
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

private struct Tile: View {
    let title: String
    var subtitle: String? = nil
    let selected: Bool
    var custom = false
    var helpText: String? = nil
    var onEdit: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil
    let action: () -> Void
    @ViewState private var hovering = false
    @Environment(\.colorScheme) private var scheme

    private var hasActions: Bool { onEdit != nil || onDelete != nil }
    private var showActions: Bool { hasActions && hovering }

    var body: some View {
        let blue = scheme == .dark ? Color(hex: 0x55aaff) : Color(hex: 0x0673e8)
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let leadingPad: CGFloat = showActions ? 10 : (selected ? 29 : 9)
        let trailingPad: CGFloat = showActions ? 52 : (selected ? 29 : 9)
        return ZStack(alignment: .trailing) {
            Button(action: action) {
                Group {
                    if let subtitle {
                        VStack(spacing: 1.5) {
                            Text(title)
                                .font(.system(size: 13, weight: selected ? .semibold : .medium))
                                .lineLimit(1).minimumScaleFactor(0.7)
                            Text(subtitle)
                                .font(.system(size: 11.5, weight: .regular))
                                .monospacedDigit()
                                .foregroundStyle(selected ? blue.opacity(0.84) : Color.secondary)
                                .lineLimit(1).minimumScaleFactor(0.75)
                        }
                    } else {
                        HStack(spacing: 7) {
                            if custom && !selected {
                                Image(systemName: "plus").font(.system(size: 13, weight: .medium))
                            }
                            Text(title).font(.system(size: 15, weight: selected ? .semibold : .medium))
                                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.57)
                        }
                    }
                }
                .padding(.leading, leadingPad)
                .padding(.trailing, trailingPad)
                .frame(maxWidth: .infinity).frame(height: 44)
                .foregroundStyle(selected ? blue : Color.primary.opacity(custom ? 0.70 : 0.86))
                .background(shape.fill(selected ? Color.action.opacity(scheme == .dark ? 0.17 : 0.073) :
                                       Color.primary.opacity(hovering ? 0.048 : 0.012)))
                .overlay(shape.strokeBorder(selected ? Color.action : Color.primary.opacity(hovering ? 0.27 : 0.14),
                                            lineWidth: selected ? 1.65 : 1))
                .contentShape(shape)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .help(helpText ?? (custom ? "输入自定义宽度和高度" : "选择 \(title)"))

            if showActions {
                HStack(spacing: 2) {
                    if let onEdit {
                        TileIconButton(symbol: "pencil", tint: blue, help: "编辑自定义分辨率", action: onEdit)
                    }
                    if let onDelete {
                        TileIconButton(symbol: "xmark", tint: .red, help: "删除自定义分辨率", action: onDelete)
                    }
                }
                .padding(.trailing, 6)
            } else if selected {
                Image(systemName: custom ? "pencil" : "checkmark.circle.fill")
                    .font(.system(size: 15, weight: .medium)).foregroundStyle(blue)
                    .padding(.trailing, 10)
                    .allowsHitTesting(false)
            }
        }
        .onHover { hovering = $0 }
    }
}

struct InfoButton: View {
    let text: String
    @ViewState private var show = false
    var body: some View {
        Button { show.toggle() } label: {
            Image(systemName: "info.circle").foregroundStyle(.secondary).font(.system(size: 13))
                .frame(width: 19, height: 22).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(text).accessibilityLabel("说明")
        .popover(isPresented: $show) {
            Text(text).lineSpacing(3).fixedSize(horizontal: false, vertical: true).frame(width: 232, alignment: .leading).padding(15)
        }
    }
}

private struct SettingRow<Content: View>: View {
    let icon: String
    let title: String
    let tip: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: icon).font(.system(size: 15, weight: .regular))
                .foregroundStyle(.secondary).frame(width: 21).padding(.trailing, 10)
            Text(title).font(.system(size: 14, weight: .medium))
            InfoButton(text: tip).padding(.leading, 4)
            Spacer()
            content()
        }
        .frame(height: 44)
    }
}

private struct EditorSession: Identifiable {
    let id = UUID()
    let initial: Resolution
    let editing: SavedResolution?
}

private enum CustomTileItem: Identifiable {
    case saved(SavedResolution)
    case unsaved(Resolution)
    case add

    var id: String {
        switch self {
        case .saved(let entry): return "saved-\(entry.id.uuidString)"
        case .unsaved(let size): return "unsaved-\(size.width)x\(size.height)"
        case .add: return "add"
        }
    }
}

private struct CustomTileRow: Identifiable {
    let id: String
    let items: [CustomTileItem]

    init(_ items: [CustomTileItem]) {
        self.items = items
        self.id = items.map(\.id).joined(separator: "|")
    }
}

struct MainView: View {
    @ObservedObject var controller: DisplayController
    @Environment(\.colorScheme) private var scheme
    @ViewState private var viewingCustom: Bool
    @ViewState private var editorSession: EditorSession?
    @ViewState private var aboutOpen = false
    static let size = NSSize(width: 800, height: 550)

    init(controller: DisplayController) {
        _controller = ObservedObject(wrappedValue: controller)
        _viewingCustom = ViewState(initialValue: controller.draft.custom)
    }

    private var categoryTitle: String {
        if viewingCustom || controller.draft.custom { return "自定义" }
        return controller.draft.aspect.label(portrait: controller.draft.size.portrait)
    }

    private var activeUnsavedCustom: Resolution? {
        let size = controller.draft.size
        guard controller.draft.custom, controller.savedResolution(for: size) == nil else { return nil }
        return size
    }

    private func openNewCustomEditor() {
        let initial = controller.draft.custom ? controller.draft.size : (controller.draft.customSize ?? controller.draft.size)
        editorSession = EditorSession(initial: initial, editing: nil)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("分辨率").font(.system(size: 21, weight: .semibold))
            Spacer()
            Menu {
                ForEach(Aspect.standardCases, id: \.self) { aspect in
                    Button {
                        viewingCustom = false
                        controller.draft.setAspect(aspect)
                    } label: {
                        let name = aspect.label(portrait: controller.draft.size.portrait)
                        if !viewingCustom && !controller.draft.custom && controller.draft.aspect == aspect {
                            Label(name, systemImage: "checkmark")
                        } else { Text(name) }
                    }
                }
                Divider()
                Button {
                    viewingCustom = false
                    controller.draft.setAspect(.macbook)
                } label: {
                    let name = Aspect.macbook.label(portrait: controller.draft.size.portrait)
                    if !viewingCustom && !controller.draft.custom && controller.draft.aspect == .macbook {
                        Label(name, systemImage: "checkmark")
                    } else { Text(name) }
                }
                Divider()
                Button {
                    viewingCustom = true
                } label: {
                    let count = controller.savedResolutions.count
                    let name = count > 0 ? "自定义（\(count)）" : "自定义"
                    if viewingCustom || controller.draft.custom {
                        Label(name, systemImage: "checkmark")
                    } else { Text(name) }
                }
                Button("添加自定义分辨率…") { openNewCustomEditor() }
            } label: {
                HStack(spacing: 8) {
                    Text(categoryTitle).font(.system(size: 13, weight: .medium))
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
                }
                .padding(.horizontal, 11).frame(height: 29)
                .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .help("选择分辨率预设或已保存的自定义分辨率")
            .accessibilityLabel("分辨率预设")
            Button {
                controller.draft.rotate()
            } label: {
                Image(systemName: "rotate.right").font(.system(size: 16, weight: .medium))
                    .frame(width: 29, height: 29).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help("交换宽高，切换横屏或竖屏").accessibilityLabel("交换宽高")
            .keyboardShortcut("r", modifiers: .command)
            Menu {
                Button("打开系统显示器设置…") { Links.settings() }
                Button("使用帮助…") { aboutOpen = true }
                Button("上游开源项目 ↗") { Links.upstreamProject() }
                Divider()
                Button("退出 Virtual HiDPI") { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "ellipsis.circle").font(.system(size: 17, weight: .medium))
                    .frame(width: 26, height: 29).contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().help("显示器设置与帮助")
            .accessibilityLabel("更多选项")
        }.frame(height: 32)
    }

    private func presetTile(_ preset: ResolutionPreset, selected: Bool) -> some View {
        if let label = preset.title {
            return Tile(
                title: label,
                subtitle: preset.size.text,
                selected: selected,
                helpText: "选择 \(label)（\(preset.size.text)，2× 渲染像素 \(preset.size.pixels.text)）"
            ) {
                controller.draft.choose(preset.size)
            }
        }
        return Tile(
            title: preset.size.text,
            selected: selected,
            helpText: "选择 \(preset.size.text)（2× 渲染像素 \(preset.size.pixels.text)）"
        ) {
            controller.draft.choose(preset.size)
        }
    }

    private func addOrActiveCustomTile(draft: DisplayPlan) -> some View {
        Tile(
            title: draft.custom ? draft.size.text : "自定义",
            selected: draft.custom,
            custom: true,
            helpText: draft.custom ? "编辑或保存当前自定义分辨率" : "添加自定义分辨率"
        ) {
            if draft.custom, let saved = controller.savedResolution(for: draft.size) {
                editorSession = EditorSession(initial: saved.size, editing: saved)
            } else {
                openNewCustomEditor()
            }
        }
    }

    private var presetTiles: some View {
        let draft = controller.draft
        let presets = draft.presetChoices
        let rows: [[ResolutionPreset]] = stride(from: 0, to: presets.count, by: 2).map { index in
            Array(presets[index..<min(index + 2, presets.count)])
        }
        let needsOwnCustomRow = presets.count % 2 == 0
        return VStack(spacing: 10) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 10) {
                    ForEach(row, id: \.size) { preset in
                        presetTile(preset, selected: preset.size == draft.size)
                    }
                    if row.count == 1 {
                        addOrActiveCustomTile(draft: draft)
                    }
                }
            }
            if needsOwnCustomRow {
                addOrActiveCustomTile(draft: draft)
            }
        }
    }

    @ViewBuilder
    private func customTile(_ item: CustomTileItem) -> some View {
        switch item {
        case .saved(let entry):
            let selected = entry.size == controller.draft.size
            let editAction: () -> Void = {
                editorSession = EditorSession(initial: entry.size, editing: entry)
            }
            let deleteAction: () -> Void = {
                controller.deleteCustomResolution(entry.id)
            }
            Tile(
                title: entry.displayName ?? entry.size.text,
                subtitle: entry.displayName == nil ? nil : entry.size.text,
                selected: selected,
                helpText: entry.displayName.map {
                    "选择 \($0)（\(entry.size.text)，2× 渲染像素 \(entry.size.pixels.text)）"
                } ?? "选择 \(entry.size.text)（2× 渲染像素 \(entry.size.pixels.text)）",
                onEdit: editAction,
                onDelete: deleteAction
            ) {
                controller.draft.choose(entry.size)
            }
            .contextMenu {
                Button("编辑…", action: editAction)
                Button("删除", role: .destructive, action: deleteAction)
            }
        case .unsaved(let size):
            Tile(
                title: size.text,
                subtitle: "未保存 · 点击保存",
                selected: true,
                custom: true,
                helpText: "当前使用未保存的自定义分辨率，点击可保存或修改"
            ) {
                editorSession = EditorSession(initial: size, editing: nil)
            }
        case .add:
            Tile(
                title: "自定义",
                selected: false,
                custom: true,
                helpText: "添加并保存新的自定义分辨率"
            ) {
                openNewCustomEditor()
            }
        }
    }

    private var customTiles: some View {
        let saved = controller.savedResolutions
        let unsaved = activeUnsavedCustom
        return Group {
            if saved.isEmpty && unsaved == nil {
                VStack(spacing: 10) {
                    Text("还没有保存的自定义分辨率")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                    Tile(title: "添加自定义分辨率", selected: false, custom: true,
                         helpText: "添加并保存自定义宽度和高度") {
                        openNewCustomEditor()
                    }
                    .frame(width: 220)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 152)
            } else {
                let items: [CustomTileItem] =
                    (unsaved.map { [CustomTileItem.unsaved($0)] } ?? []) +
                    saved.map(CustomTileItem.saved) +
                    [.add]
                let rows: [CustomTileRow] = stride(from: 0, to: items.count, by: 2).map { index in
                    CustomTileRow(Array(items[index..<min(index + 2, items.count)]))
                }
                ScrollView(.vertical, showsIndicators: rows.count > 3) {
                    VStack(spacing: 10) {
                        ForEach(rows) { row in
                            HStack(spacing: 10) {
                                ForEach(row.items) { item in
                                    customTile(item)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 1)
                }
                .frame(height: 152)
            }
        }
    }

    @ViewBuilder
    private var tiles: some View {
        if viewingCustom {
            customTiles
        } else {
            presetTiles
        }
    }

    private func roleTitle(_ role: DisplayRole) -> String {
        controller.systemMirroring && role == .extend ? "系统镜像" : role.rawValue
    }

    private var preferences: some View {
        VStack(spacing: 1) {
            SettingRow(icon: "speedometer", title: "刷新率",
                       tip: "设置虚拟屏幕的刷新率。120 Hz 可用于高帧率画面，远程桌面的实际帧率还取决于客户端、网络和接收端屏幕。") {
                Picker("刷新率", selection: $controller.draft.refreshRate) {
                    ForEach(RefreshRate.allCases, id: \.self) { rate in
                        Text(rate.label).tag(rate)
                    }
                }
                .labelsHidden().pickerStyle(.segmented).frame(width: 156)
                .accessibilityLabel("刷新率")
            }
            SettingRow(icon: "display", title: "显示模式",
                       tip: "扩展模式通常增加一块桌面。若 macOS 恢复了镜像组，这里显示「系统镜像」，可在系统设置中解除。镜像到主屏幕会将虚拟桌面同步到原主屏。") {
                Menu {
                    if controller.systemMirroring {
                        Button("调整系统镜像或扩展…") { Links.settings() }
                        Divider()
                    }
                    ForEach(DisplayRole.allCases, id: \.self) { role in
                        Button { controller.draft.role = role } label: {
                            if role == controller.draft.role { Label(roleTitle(role), systemImage: "checkmark") }
                            else { Text(roleTitle(role)) }
                        }
                    }
                } label: {
                    HStack(spacing: 7) {
                        Text(roleTitle(controller.draft.role)).font(.system(size: 14))
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                    }
                    .frame(height: 28).contentShape(Rectangle())
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("选择显示模式")
            }
            SettingRow(icon: "shield.lefthalf.filled", title: "保持 HiDPI",
                       tip: "如果远程桌面把虚拟屏切回 1×，自动恢复到 2×。关闭后仍会以 HiDPI 模式启动。") {
                Toggle("保持 HiDPI", isOn: $controller.keepHiDPI)
                    .labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
            SettingRow(icon: "power", title: "登录时自动开启",
                       tip: "将应用添加到 macOS 登录项。登录或手动启动应用时，会自动按已保存的设置开启虚拟显示器。") {
                Toggle("登录时自动开启", isOn: Binding(get: { controller.login }, set: controller.changeLogin))
                    .labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 10) {
            if controller.busy {
                ProgressView().controlSize(.small)
                Text("\(controller.status)…").foregroundStyle(.secondary)
            } else if controller.running {
                Button { controller.stop() } label: {
                    Label(controller.dirty ? "关闭" : "关闭虚拟显示器", systemImage: "power")
                }
                .buttonStyle(ActionStyle(stop: true))
                .frame(maxWidth: controller.dirty ? 98 : .infinity)
                if controller.dirty {
                    Button("还原") { if let current = controller.applied { controller.draft = current } }
                        .buttonStyle(ActionStyle(secondary: true)).frame(width: 72)
                    Button("应用更改") { controller.begin() }.buttonStyle(ActionStyle())
                        .keyboardShortcut(.defaultAction)
                }
            } else {
                Button { controller.begin() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "power").font(.system(size: 15, weight: .semibold))
                        Text("开启虚拟显示器")
                    }
                }
                .buttonStyle(ActionStyle())
                .keyboardShortcut(.defaultAction)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 46)
    }

    var body: some View {
        HStack(spacing: 0) {
            DisplayPreview(controller: controller)
            VStack(spacing: 0) {
                header
                tiles.padding(.top, 18)
                Divider().padding(.top, 24).padding(.bottom, 12)
                preferences
                Spacer(minLength: 16)
                actions
            }
            .disabled(controller.busy)
            .padding(.horizontal, 32).padding(.vertical, 32)
            .background(scheme == .dark ? Color(hex: 0x252529) : .white)
        }
        .tint(.action)
        .frame(width: Self.size.width, height: Self.size.height)
        .ignoresSafeArea()
        .onChange(of: controller.draft.size) { newSize in
            if controller.draft.custom {
                if controller.savedResolution(for: newSize) != nil {
                    viewingCustom = true
                }
            } else if controller.savedResolution(for: newSize) == nil {
                viewingCustom = false
            }
        }
        .sheet(item: $editorSession) { session in
            ResolutionEditor(
                initial: session.initial,
                editing: session.editing,
                existingSaved: controller.savedResolutions
            ) { size, name, save in
                if let editing = session.editing {
                    controller.saveCustomResolution(size, name: name, editing: editing.id)
                    viewingCustom = true
                } else if save {
                    controller.saveCustomResolution(size, name: name)
                    controller.draft.choose(size)
                    viewingCustom = true
                } else {
                    controller.draft.choose(size)
                    if !controller.draft.custom {
                        viewingCustom = false
                    }
                }
            }
        }
        .sheet(isPresented: $aboutOpen) { HelpView() }
        .alert(item: $controller.notice) { notice in
            if notice.loginSettings {
                return Alert(title: Text(notice.title), message: Text(notice.detail),
                             primaryButton: .default(Text("打开登录项")) { SMAppService.openSystemSettingsLoginItems() },
                             secondaryButton: .cancel(Text("关闭")))
            }
            return Alert(title: Text(notice.title), message: Text(notice.detail),
                         dismissButton: .default(Text("知道了")))
        }
    }
}
