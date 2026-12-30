# 安装与常见问题

## 下载与安装

需要搭载 Apple 芯片的 Mac、macOS 13 或更高版本，以及通过蓝牙连接的 NuPhy Air75 V2。

下载 [air75-macos-arm64.zip](https://github.com/sunpm/air75-codex-light/releases/latest/download/air75-macos-arm64.zip)，解压后将 **Air75 Codex Light.app** 拖入「应用程序」，再从那里双击打开。启动后，点击菜单栏的键帽图标即可进入「设置…」。

## 首次打开时，Mac 提示「Apple 无法验证」

当前版本尚未经过 Apple 公证。如果你确认安装包来自[本项目发布页](https://github.com/sunpm/air75-codex-light/releases)且未被修改，可以按以下步骤打开。

1. 在弹窗中点 **「完成」**，不要点「移到废纸篓」。
2. 打开 **系统设置 → 隐私与安全性**，向下滚动到「安全性」。
3. 找到 Air75 Codex Light，点 **「仍要打开」**，按提示确认。

[查看 Apple 的弹窗和设置示例](https://support.apple.com/zh-cn/102445)

<details>
<summary>没有「仍要打开」按钮？</summary>

这个按钮只在尝试打开应用后的一小时内显示。先回到「应用程序」，再双击一次 Air75 Codex Light，关闭弹窗后重新进入「隐私与安全性」。

</details>

<details>
<summary>已经点了「移到废纸篓」？</summary>

打开废纸篓，右键点按 Air75 Codex Light，选择「放回」。如果废纸篓已清空，请重新下载安装。

</details>

## 屏幕上的键盘会闪，实体键盘不亮

1. 在「设备」页确认键盘显示「已连接」。支持的蓝牙名称为 `NuPhy Air75 V2-1`、`NuPhy Air75 V2-2` 或 `NuPhy Air75 V2-3`。
2. 在「系统设置 → 隐私与安全性 → 输入监控」中打开 **Air75 Codex Light** 的开关，按提示重新启动应用。如果列表里没有它，点列表下方的「+」，从「应用程序」中添加。
3. 关闭大写锁定。在「灯效」页将「已完成」设为「闪 3 次」，点右侧的播放键。键盘左侧灯条应闪三次。

如果提示色和键盘原来的灯效颜色接近，闪烁可能不明显。[了解灯条颜色和固件限制](Bluetooth.md)

## 如何更新

- **0.3.0 及更早版本**　从菜单栏退出旧版，再将新版拖入「应用程序」并选择「替换」。
- **0.4.0 起**　点击菜单栏的键帽图标，选择「检查更新…」。应用默认每天自动检查一次，可在「设备」页关闭。安装前会请你确认。

命令行工具需要从新版压缩包中单独替换。

如果仍有问题，请在 [Issues](https://github.com/sunpm/air75-codex-light/issues) 中附上 macOS 版本、应用版本和提示原文。
