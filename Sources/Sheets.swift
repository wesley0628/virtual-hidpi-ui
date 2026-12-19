import SwiftUI

struct ResolutionEditor: View {
    @Environment(\.dismiss) private var dismiss
    @ViewState private var width: String
    @ViewState private var height: String
    @FocusState private var focus: Int?
    let accept: (Resolution) -> Void

    init(initial: Resolution, accept: @escaping (Resolution) -> Void) {
        _width = State(initialValue: String(initial.width))
        _height = State(initialValue: String(initial.height))
        self.accept = accept
    }

    private var size: Resolution? { Resolution.parse(width, height) }
    private var error: String? {
        guard let size else { return "宽和高都需要是正整数。" }
        return size.problem()
    }

    private func field(_ name: String, value: Binding<String>, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(name).font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
            TextField(name, text: value)
                .focused($focus, equals: index)
                .font(.system(size: 17, weight: .medium)).monospacedDigit()
                .textFieldStyle(.plain)
                .padding(.horizontal, 12).frame(height: 39)
                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(focus == index ? Color.action :
                                                                        Color.primary.opacity(0.13),
                                                                        lineWidth: focus == index ? 1.5 : 1))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("自定义分辨率").font(.system(size: 19, weight: .semibold))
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
            .font(.system(size: 13)).foregroundStyle(.secondary).frame(minHeight: 22)
            HStack(spacing: 10) {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                    .buttonStyle(ActionStyle(secondary: true, height: 35)).frame(width: 80)
                Button("确定") {
                    guard let size, error == nil else { return }
                    accept(size)
                    dismiss()
                }
                .buttonStyle(ActionStyle(height: 35)).frame(width: 90)
                .keyboardShortcut(.defaultAction).disabled(error != nil)
            }
        }
        .padding(26).frame(width: 388)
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
                    Text("1.1  ·  基于 Lawrence Hui 的 virtual-hidpi").foregroundStyle(.secondary)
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
