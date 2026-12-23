import SwiftUI

struct ResolutionEditor: View {
    @Environment(\.dismiss) private var dismiss
    @ViewState private var name: String
    @ViewState private var width: String
    @ViewState private var height: String
    @ViewState private var saveToList: Bool
    @FocusState private var focus: Int?
    let editing: SavedResolution?
    let existingSaved: [SavedResolution]
    let accept: (Resolution, String, Bool) -> Void

    init(initial: Resolution,
         editing: SavedResolution? = nil,
         existingSaved: [SavedResolution] = [],
         accept: @escaping (Resolution, String, Bool) -> Void) {
        _name = ViewState(initialValue: editing?.name ?? "")
        _width = ViewState(initialValue: String(initial.width))
        _height = ViewState(initialValue: String(initial.height))
        _saveToList = ViewState(initialValue: true)
        self.editing = editing
        self.existingSaved = existingSaved
        self.accept = accept
    }

    private var size: Resolution? { Resolution.parse(width, height) }
    private var error: String? {
        guard let size else { return "宽和高都需要是正整数。" }
        return size.problem()
    }

    private var hint: String? {
        guard error == nil, let size else { return nil }
        if let title = Aspect.presetTitle(for: size) {
            return "与内置预设「\(title)」尺寸相同"
        }
        if let aspect = Aspect.matching(size) {
            return "与内置 \(aspect.label(portrait: size.portrait)) 预设尺寸相同"
        }
        if (editing != nil || saveToList),
           existingSaved.contains(where: { $0.size == size && $0.id != editing?.id }) {
            return editing == nil ? "该尺寸已在自定义列表中，保存将更新该项" : "与另一条已保存项尺寸相同，保存后将合并"
        }
        return nil
    }

    private func field(_ label: String, placeholder: String? = nil, value: Binding<String>,
                       index: Int, fontSize: CGFloat = 17) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(label).font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
            TextField(placeholder ?? label, text: value)
                .focused($focus, equals: index)
                .font(.system(size: fontSize, weight: .medium)).monospacedDigit()
                .textFieldStyle(.plain)
                .padding(.horizontal, 12).frame(height: 39)
                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(focus == index ? Color.action :
                                                                        Color.primary.opacity(0.13),
                                                                        lineWidth: focus == index ? 1.5 : 1))
        }
    }

    var body: some View {
        let shouldSave = editing != nil || saveToList
        let primaryTitle = editing != nil ? "保存" : (saveToList ? "保存并使用" : "确定")
        let primaryWidth: CGFloat = (editing == nil && saveToList) ? 106 : 90
        return VStack(alignment: .leading, spacing: 18) {
            Text(editing == nil ? "自定义分辨率" : "编辑自定义分辨率")
                .font(.system(size: 19, weight: .semibold))
            HStack(alignment: .bottom, spacing: 10) {
                field("桌面宽度", value: $width, index: 1)
                Button {
                    let old = width
                    width = height
                    height = old
                } label: {
                    Image(systemName: "arrow.left.arrow.right").frame(width: 29, height: 39)
                }
                .buttonStyle(.plain).help("交换宽高").accessibilityLabel("交换宽高")
                field("桌面高度", value: $height, index: 2)
            }
            if shouldSave {
                field("名称（可选）", placeholder: "例如：带鱼屏、外接副屏", value: $name, index: 3, fontSize: 14)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    if let error {
                        Image(systemName: "exclamationmark.circle").foregroundStyle(.orange)
                        Text(error)
                    } else if let size {
                        Image(systemName: "display").foregroundStyle(Color.action)
                        Text("2× 渲染像素")
                        Text(size.pixels.text).monospacedDigit().fontWeight(.medium).foregroundStyle(.primary)
                    }
                }
                .font(.system(size: 13)).foregroundStyle(.secondary).frame(minHeight: 20)
                if let hint {
                    Text(hint)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if editing == nil {
                Toggle("保存到自定义列表", isOn: $saveToList)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 13))
            }
            HStack(spacing: 10) {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                    .buttonStyle(ActionStyle(secondary: true, height: 35)).frame(width: 80)
                Button(primaryTitle) {
                    guard let size, error == nil else { return }
                    accept(size, shouldSave ? name : "", shouldSave)
                    dismiss()
                }
                .buttonStyle(ActionStyle(height: 35)).frame(width: primaryWidth)
                .keyboardShortcut(.defaultAction).disabled(error != nil)
            }
        }
        .padding(26).frame(width: 404)
        .onAppear { focus = 1 }
    }
}

struct HelpView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 50, height: 50)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Virtual HiDPI").font(.system(size: 19, weight: .semibold))
                    Text("1.3  ·  基于 Lawrence Hui 的 virtual-hidpi").foregroundStyle(.secondary)
                }
            }
            Group {
                Text("选择想看到的桌面尺寸。比如 1920 × 1080 会以 3840 × 2160 像素渲染，远程连接可能需要更多带宽。")
                Text("在面板或菜单栏选择 60 Hz 或 120 Hz。运行时，面板显示系统报告的刷新率。远程画面的实际帧率还受客户端、网络和接收端屏幕影响。")
                Text("扩展模式会增加一块桌面，镜像模式会将虚拟桌面同步到原来的主屏。没有接入实体显示器时，系统可能直接将虚拟屏用作主屏。")
                Text("关闭窗口后，虚拟屏会继续运行。点菜单栏中的显示器图标可重新打开窗口。退出应用会关闭虚拟屏。")
                Text("应用使用 macOS 的非公开接口。可用的分辨率取决于系统和硬件。").foregroundStyle(.secondary)
            }
            .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("GitHub 项目 ↗") { Links.project() }.buttonStyle(.link)
                Button("MIT 许可") {
                    if let url = Bundle.main.url(forResource: "LICENSE", withExtension: "txt") { NSWorkspace.shared.open(url) }
                }.buttonStyle(.link).padding(.leading, 8)
                Spacer()
                Button("完成") { dismiss() }.keyboardShortcut(.defaultAction)
                    .buttonStyle(ActionStyle(height: 34)).frame(width: 76)
            }
        }
        .padding(26).frame(width: 428)
    }
}
