# Virtual HiDPI

在 macOS 上创建 2× HiDPI 虚拟显示器，支持自定义分辨率、横竖屏和 60 / 120 Hz。比如，选择 **1920 × 1080** 的桌面尺寸时，系统会以 **3840 × 2160** 像素渲染。

这是基于 [lawrencehui/virtual-hidpi](https://github.com/lawrencehui/virtual-hidpi) 独立开发和维护的中文图形界面。应用内置显示器引擎，无需另外安装上游工具。

<p align="center">
  <img src="Preview.png" width="800" alt="Virtual HiDPI 控制面板，桌面尺寸为 1920 × 1080，渲染像素为 3840 × 2160，已选择 120 Hz">
</p>

## 上游项目

[Lawrence Hui](https://github.com/lawrencehui) 编写的 [virtual-hidpi](https://github.com/lawrencehui/virtual-hidpi) 是一个采用 MIT 许可的 Swift 命令行工具，主要解决没有接显示器的 Mac 在远程桌面中显示模糊的问题。它通过 macOS 的 `CGVirtualDisplay` 接口创建虚拟屏幕，让远程桌面获得 2× 渲染，无需 HDMI 虚拟显示器插头。当远程客户端将屏幕切回 1× 时，它会尝试恢复 HiDPI。

本项目保留了上游的虚拟屏创建和 HiDPI 恢复逻辑，并用 SwiftUI 和 AppKit 增加了以下功能。

- 在控制面板预览桌面尺寸和渲染像素，从 5 组常用宽高比、MacBook 预设（Air 13"/15"、Pro 14"/16" 的 2× HiDPI 逻辑分辨率）中选择，或输入自定义尺寸。
- 为每个分辨率提供 60 Hz 和 120 Hz 选项，应用后读取 macOS 报告的实际刷新率。
- 选择扩展或镜像模式，从菜单栏切换分辨率、刷新率，或关闭虚拟屏。
- 保存配置，支持登录时自动启动。切换失败时尝试恢复上次可用的配置。
- 支持保存、命名、编辑和删除多个自定义分辨率，随时在控制面板「自定义」分类或菜单栏快速切换。

本仓库参考的上游版本为 [`dbf32cb`](https://github.com/lawrencehui/virtual-hidpi/commit/dbf32cbdcee92e470dcdcc2cd6491e565c98a100)。显示器引擎由上游 [main.swift](https://github.com/lawrencehui/virtual-hidpi/blob/dbf32cbdcee92e470dcdcc2cd6491e565c98a100/main.swift) 改写为 [Sources/VirtualDisplay.swift](Sources/VirtualDisplay.swift)。[接口头文件](Sources/CGVirtualDisplay.h) 沿用了上游的 [CGVirtualDisplay.h](https://github.com/lawrencehui/virtual-hidpi/blob/dbf32cbdcee92e470dcdcc2cd6491e565c98a100/CGVirtualDisplay.h)，并增加了弱链接声明。

## 从源码构建

目标系统为 macOS 13 或更高版本。需要 Apple 命令行开发工具提供的 Swift 编译器和 macOS SDK。尚未安装时，可先运行 `xcode-select --install`。

```bash
git clone https://github.com/wesley0628/virtual-hidpi-ui.git
cd virtual-hidpi-ui
./build.sh
open "dist/Virtual HiDPI.app"
```

构建脚本默认编译本机架构。在支持交叉编译的环境中，可运行 `ARCHS="arm64 x86_64" ./build.sh` 生成通用版本。脚本在本地绘制图标和壁纸，并为应用做临时签名。构建产物未经 Apple 公证。

需要 DMG 安装包时运行 `ARCHS="arm64 x86_64" ./package-dmg.sh`，产物会写入 `dist/VirtualHiDPI-1.3.dmg`。

## 使用

1. 如果已经运行上游命令行服务，请先停止该服务。应用不会自动修改或卸载上游服务。
2. 选择桌面分辨率和刷新率。点旋转按钮或按 ⌘R 交换宽高，点「自定义」输入其他尺寸。
3. 选择显示模式，点「开启虚拟显示器」。远程客户端可能需要手动切换到 **Virtual HiDPI**。
4. 运行中可在面板上预览更改，点「应用更改」后生效。也可以从菜单栏直接切换。更换宽高比或使用新尺寸可能会重建虚拟屏，使连接短暂中断。
5. 关闭窗口后，虚拟显示器仍在运行。点菜单栏中的显示器图标可重新打开控制面板。按 ⌘Q 退出应用会释放虚拟屏。

| 选项 | 作用 |
| --- | --- |
| 扩展显示器 | 默认增加一块独立桌面。若 macOS 恢复了镜像组，面板会显示「系统镜像」，可在「系统设置 → 显示器」中调整。未连接实体屏时，虚拟屏可能成为唯一主屏。 |
| 镜像到主屏幕 | 将虚拟屏设为主屏，把虚拟桌面同步到原主屏。切换时画面可能短暂闪烁。 |
| 保持 HiDPI | 默认开启。当远程客户端切换至 1× 时，优先恢复同尺寸的 2× 模式。 |
| 登录时自动开启 | 默认关闭。启用后，应用会在登录或手动启动时创建虚拟屏。建议先将应用移到「应用程序」文件夹。 |

### 分辨率与刷新率

应用没有付费功能，也没有人为设定的分辨率上限。实际可用的模式取决于 macOS、图形硬件、内存和镜像组。2× 模式每帧的像素数是 1× 的四倍，远程桌面的实际帧率还受采集、网络、客户端和接收端屏幕影响。

从旧版升至 1.3 时，已有设置会保留。1.2 中记住的自定义分辨率会自动迁移到自定义列表；如果旧版将 MacBook 尺寸保存为自定义分辨率，升级后会自动识别为内置 MacBook 预设。先从菜单栏退出旧版，再打开新版即可使用新功能。

### 1.3 更新

- 支持保存多个自定义分辨率，支持可选命名、编辑与删除，并立即持久化。
- 新增「自定义」分类视图，并在菜单栏「切换分辨率」中展示已保存的自定义分辨率。
- 新增 MacBook 预设分组，内置 MacBook Air 13"（`1280 × 832`）、MacBook Air 15"（`1440 × 932`）、MacBook Pro 14"（`1512 × 982`）和 MacBook Pro 16"（`1728 × 1117`）的 2× HiDPI 逻辑分辨率。

### 1.2 更新

- 修复自定义分辨率在切换预设后丢失的问题。
- 自定义宽高会保存到应用配置，编辑器下次打开时自动填回。
- 菜单栏的「切换分辨率」会保留已保存的自定义尺寸。
- 应用帮助页的 GitHub 入口改为本项目，菜单栏继续提供上游项目链接。

`CGVirtualDisplay` 是非公开接口，macOS 更新可能改变其行为。

## 测试与贡献

- `./test.sh` 使用模拟显示器检查输入、预设、配置迁移、刷新率、HiDPI 恢复及错误回退。
- `./test.sh --snapshots` 短暂显示测试窗口，渲染浅色、深色和自定义面板，并检查菜单栏操作。
- `./test.sh --extended-screen` 会短暂创建真实的虚拟屏，可能触发主屏切换。若系统将它设为主屏或加入镜像组，测试会跳过后续刷新率切换，并在结束时检查原有显示器状态。

欢迎提交 Issue 或 Pull Request。报告显示问题时，请附上 macOS 版本、Mac 型号、显示模式、桌面尺寸、渲染像素和刷新率。分享系统报告或截图前，请遮挡设备序列号等个人信息。

## 许可

本项目采用 [MIT 许可](LICENSE)，保留上游作者 Lawrence Hui 的版权声明和许可全文。感谢 Lawrence Hui 开源 [virtual-hidpi](https://github.com/lawrencehui/virtual-hidpi)。
