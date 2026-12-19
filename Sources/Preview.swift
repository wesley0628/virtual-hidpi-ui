import SwiftUI

extension Color {
    init(hex: Int) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255,
                  blue: Double(hex & 255) / 255, opacity: 1)
    }
    static let action = Color(hex: 0x087afb)
}

private struct Foot: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var p = Path()
        p.move(to: .init(x: w * 0.14, y: 0))
        p.addLine(to: .init(x: w * 0.86, y: 0))
        p.addLine(to: .init(x: w * 0.86, y: h * 0.74))
        p.addCurve(to: .init(x: w * 0.99, y: h * 0.95),
                   control1: .init(x: w * 0.86, y: h * 0.84), control2: .init(x: w, y: h * 0.89))
        p.addQuadCurve(to: .init(x: w * 0.96, y: h), control: .init(x: w * 1.01, y: h))
        p.addLine(to: .init(x: w * 0.04, y: h))
        p.addQuadCurve(to: .init(x: w * 0.01, y: h * 0.95), control: .init(x: -w * 0.01, y: h))
        p.addCurve(to: .init(x: w * 0.14, y: h * 0.74),
                   control1: .init(x: 0, y: h * 0.89), control2: .init(x: w * 0.14, y: h * 0.84))
        p.closeSubpath()
        return p
    }
}

struct Monitor: View {
    let size: Resolution
    @Environment(\.colorScheme) private var scheme
    private static let wallpaper = NSImage(named: "Alpine") ?? NSImage(size: NSSize(width: 1, height: 1))

    private var stand: some View {
        ZStack(alignment: .bottom) {
            Circle().fill(RadialGradient(colors: [.black.opacity(0.29), .clear], center: .center,
                                        startRadius: 20, endRadius: 77))
                .frame(width: 154, height: 154).scaleEffect(x: 1, y: 0.095).offset(y: 77)
            Ellipse().fill(.black.opacity(0.20)).frame(width: 79, height: 4).blur(radius: 1).offset(y: 1)
            Foot()
                .fill(LinearGradient(stops: [
                    .init(color: Color(hex: 0x56545c), location: 0.05),
                    .init(color: Color(hex: 0x9999a1), location: 0.29),
                    .init(color: Color(hex: 0xc3c4cb), location: 0.62),
                    .init(color: Color(hex: 0xbabbc3), location: 0.75),
                    .init(color: Color(hex: 0xe0e1e7), location: 0.88),
                    .init(color: Color(hex: 0xf5f5f8), location: 0.94),
                    .init(color: Color(hex: 0xa5a5af), location: 0.96),
                    .init(color: Color(hex: 0x87868e), location: 1)
                ], startPoint: .top, endPoint: .bottom))
                .overlay(Foot().fill(LinearGradient(colors: [.white.opacity(0.2), .clear, .black.opacity(0.07)],
                                                   startPoint: .leading, endPoint: .trailing)))
                .overlay(Foot().stroke(Color.black.opacity(0.10), lineWidth: 0.6))
                .frame(width: 78, height: 46)
        }
    }

    var body: some View {
        let ratio = CGFloat(size.width) / CGFloat(size.height)
        let w = max(2, min(277, 156 * ratio))
        let h = max(2, min(156, 277 / ratio))
        ZStack(alignment: .bottom) {
            Circle().fill(RadialGradient(colors: [.black.opacity(scheme == .dark ? 0.36 : 0.12), .clear],
                                        center: .center, startRadius: 18, endRadius: 145))
                .frame(width: 290, height: 290).scaleEffect(x: 1, y: 0.115)
                .frame(height: 26).offset(y: 14)
            stand
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0xb8b9c2), Color(hex: 0x696873), Color(hex: 0xd5d5da)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                RoundedRectangle(cornerRadius: 8.1, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0x242429), Color(hex: 0x0c0c10), .black],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .padding(0.95)
                Image(nsImage: Self.wallpaper).resizable().interpolation(.high).scaledToFill()
                    .frame(width: w, height: h)
                    .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
                    .padding(7)
                Circle().fill(Color(hex: 0x06070c))
                    .overlay(Circle().fill(Color(hex: 0x364062)).frame(width: 1, height: 1))
                    .frame(width: 3.5, height: 3.5).offset(y: 2.2)
            }
            .frame(width: w+14, height: h+14)
            .shadow(color: .black.opacity(0.14), radius: 3, y: 2)
            .shadow(color: Color(hex: 0x342953).opacity(0.16), radius: 13, y: 9)
            .padding(.bottom, 40)
        }
        .frame(width: 304, height: 216)
        .accessibilityHidden(true)
    }
}

struct DisplayPreview: View {
    @ObservedObject var controller: DisplayController
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var dark: Bool { scheme == .dark }
    private var preview: LiveMode {
        let size = controller.draft.size
        if let live = controller.live, !controller.dirty { return live }
        return LiveMode(size: size, pixels: size.pixels, rate: controller.draft.refreshRate.hertz)
    }

    private var backdrop: some View {
        ZStack {
            LinearGradient(colors: dark ? [Color(hex: 0x22232d), Color(hex: 0x282735), Color(hex: 0x1e1f28)]
                                       : [Color(hex: 0xecf1fc), Color(hex: 0xf4f2fe), Color(hex: 0xf6f7fc)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [Color(hex: 0xb5adfc).opacity(dark ? 0.20 : 0.49), .clear],
                           center: .init(x: 0.32, y: 0.38), startRadius: 0, endRadius: 247)
            RadialGradient(colors: [Color(hex: 0xffc6bc).opacity(dark ? 0.13 : 0.45), .clear],
                           center: .init(x: 0.90, y: 0.36), startRadius: 0, endRadius: 183)
        }
    }

    private var indicator: some View {
        let alert = controller.warning != nil
        let dot: Color = alert ? .orange : (controller.busy ? .action : (controller.running ? Color(hex: 0x20bd71) : .secondary))
        return HStack(spacing: 6) {
            Circle().fill(dot).frame(width: 7, height: 7)
            Text(controller.status).font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary.opacity(0.72))
        }
        .padding(.horizontal, 10).frame(height: 24)
        .background(Color.white.opacity(dark ? 0.09 : 0.62), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.05), lineWidth: 0.6))
        .help(controller.warning ?? (controller.running ? "关闭窗口后仍会在菜单栏运行" : "点击开启按钮创建虚拟屏幕"))
        .onTapGesture {
            if let warning = controller.warning { controller.notice = Notice(title: "显示状态异常", detail: warning) }
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(spacing: 6) {
            Text(label).font(.system(size: 12)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 16, weight: .medium)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack { Spacer(); indicator }.padding(.trailing, 20).frame(height: 56)
            Spacer(minLength: 4)
            Monitor(size: preview.size).animation(reduced ? nil : .easeInOut(duration: 0.24), value: preview.size)
            Spacer().frame(height: 24)
            Text("Virtual HiDPI").font(.system(size: 24, weight: .semibold))
            HStack(spacing: 9) {
                Text(preview.hidpi ? "2× HiDPI" : "1×")
                Circle().frame(width: 3.2, height: 3.2).opacity(0.6)
                if let current = controller.live, controller.dirty,
                   current.nominalRate != controller.draft.refreshRate {
                    Text("\(current.rateText) → \(preview.rateText)")
                } else {
                    Text(preview.rateText)
                }
            }
            .font(.system(size: 14, weight: .medium)).foregroundStyle(.secondary).padding(.top, 6)
            Spacer(minLength: 12)
            HStack(spacing: 0) {
                stat(controller.dirty ? "待应用的桌面尺寸" : "桌面尺寸", preview.size.text)
                Rectangle().fill(.primary.opacity(0.12)).frame(width: 1, height: 34)
                stat(controller.dirty ? "预计渲染像素" : "渲染像素", preview.pixels.text)
            }
            .padding(.horizontal, 21).padding(.bottom, 40)
        }
        .frame(width: 354)
        .background(backdrop)
        .overlay(alignment: .trailing) { Rectangle().fill(Color.primary.opacity(0.06)).frame(width: 1) }
    }
}
