<p align="center">
  <img src="Assets/AppIcon.png" width="112" alt="Air75 Signal">
</p>

<h1 align="center">Air75 Signal</h1>

<p align="center">看一眼 NuPhy Air75 V2 的左侧灯条，就知道 Codex 在工作、等你确认，还是已经完成。</p>

<p align="center">
  <a href="https://github.com/sunpm/air75-signal/releases/latest/download/air75-macos-arm64.zip"><strong>下载 Mac 版</strong></a> ·
  <a href="UPDATING.md">安装与常见问题</a> ·
  <a href="https://github.com/sunpm/air75-signal/releases">更新记录</a> ·
  <a href="https://github.com/sunpm/air75-signal/issues">反馈问题</a>
</p>

<p align="center">
  <img src="Assets/readme/keyboard.png" width="640" alt="NuPhy Air75 V2 的提示灯位于 Esc 键左侧">
</p>

## 灯条怎么看？

| 状态 | 默认灯效 | 可选灯效 |
| --- | --- | --- |
| 工作中 | 常亮 | 慢闪、快闪、常亮、不提示 |
| 等待确认 | 快闪 | 慢闪、快闪、常亮、不提示 |
| 已完成 | 闪 3 次 | 闪 1、3、5 次或不提示 |
| 失败或中断 | 闪 5 次 | 闪 1、3、5 次或不提示 |

在「灯效」页可为每种状态单独选择灯效。多个会话同时运行时，优先提示「等待确认」。空闲时恢复原有灯效，大写锁定期间保留大写提示。

## 下载与安装

支持 Apple 芯片的 Mac，需 macOS 13 或更高版本。键盘通过蓝牙连接，无需更换原厂固件。

Homebrew 会同时安装应用和 `air75` 命令行工具。如果之前用 ZIP 包安装过，先从菜单栏退出 Air75 Signal，将原来的应用移出「应用程序」，再运行下方命令。

```sh
brew install --cask sunpm/tap/air75-signal
```

也可以下载 [air75-macos-arm64.zip](https://github.com/sunpm/air75-signal/releases/latest/download/air75-macos-arm64.zip)，解压后将 **Air75 Signal.app** 拖入「应用程序」。

1. 从「应用程序」打开 **Air75 Signal**。

   > 如果 Mac 提示无法验证开发者，点 **「完成」**，不要点「移到废纸篓」。[查看首次打开和权限设置方法](UPDATING.md)

2. 点击菜单栏的键盘图标，选择「设置…」。在「灯效」页点「开启输入监控…」，按系统提示授权并重新打开应用。应用需要这项权限来控制指示灯和统计按键次数。
3. 回到「设置…」的「灯效」页，关闭大写锁定，点「已完成」右侧的播放键。按默认设置，键盘左侧灯条会闪三次。

关闭设置窗口后，应用仍在菜单栏运行。要随 Mac 登录自动启动，在「设备」页打开「登录时启动」。

## 灯效设置与按键热力图

<p align="center">
  <img src="Assets/readme/lighting.png" width="49%" alt="灯效页，每种任务状态都可以单独设置和预览">
  <img src="Assets/readme/statistics.png" width="49%" alt="按键统计页，当日热力图示例">
</p>

在「按键统计」页选择「实时按键」查看当前按住的键，或切到「热力图」查看使用频率。采集新按键需要输入监控权限，查看已有记录无需授权。

| 想查看的内容 | 操作 |
| --- | --- |
| 一段时间内的按键次数 | 选「日」「周」「月」或「全部」。每周从周一开始，每月从 1 日开始。 |
| 过去某天的记录 | 在「日」视图选日期，或用左右箭头切换。点「今天」返回。 |
| 单个键的次数 | 将指针停在键帽上，或点选后用方向键移动。按 Esc 返回总次数。 |

按住一个键只计一次，组合键分别计数。Fn 由键盘固件处理，无法单独识别。查看历史时，新按键仍计入今天。「清零…」只清除所选日期的记录，确认后无法撤销。

「后台统计」默认开启，关闭窗口后继续计数。关闭这个开关后，仅在「按键统计」页可见时计数。退出应用后停止统计，重新打开会接续当天的次数。

## 数据与隐私

按键统计只在本机保存每天每个键的累计次数，不保存输入文本、按键顺序或按键时间。会话记录在本机只读处理，不上传会话内容。

<details>
<summary>数据保存在哪里？</summary>

- 每日统计位于 `~/Library/Application Support/Air75 Codex Light/Heatmaps/`。有变化时每 15 秒保存一次，跨天和正常退出时也会保存。
- 任务状态来自 `$CODEX_HOME/state_5.sqlite` 和本地会话记录，默认目录为 `~/.codex`。启动时检查最近一分钟更新过的会话，之后跟踪新变化。
- 「等待确认」依据 Codex 提问工具和用户回复识别。没有写入会话记录的权限弹窗或错误无法检测。Codex 本地存储格式变化可能影响识别。

</details>

## 更新

点击菜单栏的键盘图标，选择「检查更新…」。如果你还在使用 0.3.0 或更早版本，需要[手动更新一次](UPDATING.md#如何更新)。

## 命令行

监听任务前先退出菜单栏应用，避免两边同时控制键盘。使用 ZIP 包时，请在解压目录中运行命令，并将开头的 `air75` 换成 `./air75`。

| 命令 | 用途 |
| --- | --- |
| `air75 watch` | 监听 Codex，按 Ctrl+C 停止 |
| `air75 demo` | 闪三次 |
| `air75 status` | 查看系统 Caps Lock 状态和指示灯值 |
| `air75 on` | 显示大写提示色 |
| `air75 off` | 恢复键盘原有灯效和大写提示 |

## 从源码构建

安装 Xcode 命令行工具后运行 `./package.sh`，产物位于 `dist/air75-macos-arm64.zip`。本地构建默认使用临时签名。首次打包会下载并校验 [Sparkle](https://sparkle-project.org/) 的官方发行包。

正式版使用固定的自签名证书，未经 Apple 公证。发布时，仓库的 Actions Secrets 需要配置同一份证书及私钥（`MACOS_SIGNING_P12`，Base64 编码的 PKCS#12 文件）和密码（`MACOS_SIGNING_PASSWORD`）。更换证书会影响已有的输入监控授权。

[GitHub Actions](https://github.com/sunpm/air75-signal/actions/workflows/package.yml) 在拉取请求、推送到 main 和手动触发时只打包。正式发布时，在附注标签（例如 `v0.4.0`）中写明本版变化。推送标签后，GitHub 会自动签名、验签，并将安装包和更新清单发布到 [Releases](https://github.com/sunpm/air75-signal/releases)。

正式版发布成功后，`homebrew` 任务使用 Actions Secret `HOMEBREW_TAP_KEY` 中的专用部署密钥，将 ZIP 的版本号和 SHA256 同步到 [Homebrew Tap](https://github.com/sunpm/homebrew-tap)。同步失败时，重跑失败的任务即可。

## 鸣谢

[capslight](https://github.com/insolowetrust/capslight) · [Mos](https://github.com/Caldis/Mos)
