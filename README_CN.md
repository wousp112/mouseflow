# MouseFlow

让任意鼠标在 macOS 上像触控板一样平滑滚动，并给按键绑定动作。

**永久免费，永久开源（100% Free & Open Source Forever）。** MIT 许可证。不用注册，没有试用期，不收集数据，没有第三方依赖。

[English](README.md)

![滚动设置与平滑曲线](docs/screenshots/settings-scroll.png)

## 功能

- **平滑滚动**：平滑度和速度各三档，支持反向、触控板模拟和精准滚动。按住 ⌃ 快速，⌥ 精准，⇧ 水平，⌘ 缩放。
- **跟随屏幕刷新率**：动画按指针所在屏幕的刷新率运行，60、100、120 Hz 各用各的帧率。
- **应用规则**：可以给某个应用单独设置平滑度、速度和方向，也可以让它完全直通。直通适合游戏、远程桌面和 CAD。
- **按键映射**：单击、双击、长按、按住拖拽、按住滚动。动作包括调度中心、切换空间、缩放和任意自定义快捷键。没有设置双击的按键，单击不会延迟。
- **权限引导**：悬浮卡片贴靠在系统设置旁边，跟着窗口移动，授权完成后自动关闭。
- **空闲时不空转**：滚动定时器只在滚动时存在。使用系统指针加速时，除了按住带拖拽动作的按键，MouseFlow 不拦截指针移动。
- **原生实现**：SwiftUI 和 AppKit，底层是 `CGEventTap`。支持亮暗模式和登录时启动。

![应用规则与按键映射](docs/screenshots/settings-apps-or-buttons.png)

## 安装

需要 macOS 14.4 或更高版本，以及 Xcode。目前没有现成的安装包，需要从源码编译：

```bash
git clone https://github.com/wousp112/mouseflow.git
cd mouseflow
./scripts/build-install.sh
```

脚本会编译、签名、安装到 `/Applications/MouseFlow.app` 并启动。MouseFlow 默认登录时启动，可以在设置里关闭。

然后授予辅助功能权限。macOS 要求所有修改鼠标事件的应用都有这项权限：

1. 在 MouseFlow 窗口点“打开系统设置”。
2. 把悬浮卡片里的 MouseFlow 图标拖进列表，或者直接打开它的开关。

![贴靠在系统设置旁的权限引导](docs/screenshots/permission-guide.png)

### 签名

macOS 按签名识别应用的辅助功能权限。脚本依次使用：

1. 环境变量 `SIGN_IDENTITY` 指定的证书
2. 钥匙串里的 Apple Development 证书（在 Xcode 登录免费的 Apple ID 即可获得）
3. ad-hoc 签名，这种情况下每次重新编译后都要重新授权

## 菜单栏

可以开关平滑滚动和按键映射，查看当前应用命中的规则，一键让它直通。

<img src="docs/screenshots/menubar.png" width="480" alt="MouseFlow 菜单">

## 常见问题

**会影响触控板或 Magic Mouse 吗？** 不会。它们本来就发送连续滚动事件，MouseFlow 直接放行。

**能和 Mac Mouse Fix 一起用吗？** 同时只运行一个，否则两边都会拦截滚轮。MouseFlow 可以导入 Mac Mouse Fix 的滚动和按键设置。

**重新编译后滚动不平滑了？** 多半是签名变了。在辅助功能列表里删掉 MouseFlow，再重新添加。

**系统设置里找不到“辅助功能”？** 新版 macOS 可能改了名称，例如 macOS 27 中文版里叫“设备控制和数据访问”。点 MouseFlow 里的按钮会直接打开。

**切换空间或调度中心没有反应？** 这些动作会触发对应的系统快捷键。请确认它在 系统设置 → 键盘 → 键盘快捷键 中已启用。

**怎么卸载？** 关闭登录时启动，退出 MouseFlow，再删除 `/Applications/MouseFlow.app` 和 `~/Library/Application Support/MouseFlow`。

## 开发

```bash
swift test              # 单元测试
./scripts/verify.sh     # 检查已安装的应用：签名、CPU、登录项、真实滚动拦截
```

`verify.sh` 会在指针所在窗口上下各滚一行，并要求“登录时启动”和“使用系统指针加速”处于默认的打开状态。设置 `MOUSEFLOW_CONFIG_DIR` 可以让开发版使用单独的配置目录。

## 致谢

灵感来自 [Mac Mouse Fix](https://github.com/noah-nuebling/mac-mouse-fix)。MouseFlow 是独立实现，与它没有关联。

## 许可证

[MIT](LICENSE)
