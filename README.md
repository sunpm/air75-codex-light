# Air75 Codex Light

让 NuPhy Air75 V2 的左侧灯条显示 Codex 任务状态。使用蓝牙和原厂固件，空闲时保留键盘原来的灯效。

## 使用

1. 从 [Releases](https://github.com/sunpm/air75-codex-light/releases/latest) 下载 `air75-macos-arm64.zip` 并解压。
2. 打开 **Air75 Codex Light.app**。在「系统设置 → 隐私与安全性 → 输入监控」中允许该应用访问键盘，按系统提示重新打开。
3. 为每个状态选择灯效。点击行尾的播放键在键盘上预览，选择自动保存。关闭窗口后，点击菜单栏的键盘图标可重新打开设置。

macOS 要求应用获得输入监控权限才能打开键盘设备。程序只操作指示灯，不注册按键监听。

| 状态 | 默认灯效 | 可选灯效 |
| --- | --- | --- |
| 工作中 | 慢闪 | 慢闪、快闪、常亮、不提示 |
| 等待回复 | 快闪 | 慢闪、快闪、常亮、不提示 |
| 已完成 | 闪 3 次 | 闪 1、3、5 次或不提示 |
| 失败或中断 | 闪 5 次 | 闪 1、3、5 次或不提示 |

有多个会话时，等待回复优先。最后一个任务结束后播放一次结束提示，然后恢复原灯效。大写锁定开启时保留大写提示。灯条颜色由键盘固件决定，详见[蓝牙灯光控制范围](Bluetooth.md)。

## 命令行

命令行工具可独立运行。使用它监听任务前先退出菜单栏应用，避免两边同时控制键盘。

| 命令 | 用途 |
| --- | --- |
| `./air75 watch` | 监听 Codex，按 Ctrl+C 停止 |
| `./air75 demo` | 闪三次 |
| `./air75 status` | 查看系统 Caps Lock 状态和指示灯值 |
| `./air75 on` | 显示大写提示色 |
| `./air75 off` | 恢复键盘原有灯效和大写提示 |

## 兼容性

- Apple 芯片 Mac，最低部署目标为 macOS 13。应用使用本地签名，未经 Apple 公证。
- 蓝牙键盘名称须为 `NuPhy Air75 V2-1`、`NuPhy Air75 V2-2` 或 `NuPhy Air75 V2-3`。
- 程序以只读方式打开 `$CODEX_HOME/state_5.sqlite` 和本地会话记录，默认目录为 `~/.codex`，不上传会话数据。启动时检查最近一分钟更新过的会话，其他会话在下一次更新后识别。
- 等待回复依据 Codex 提问工具和用户回复识别。失败或中断依据明确的任务失败或中断事件识别。未写入会话记录的权限弹窗或错误无法检测。Codex 本地存储格式变化可能影响识别。

## 打包

安装 Xcode 命令行工具后运行 `./package.sh`，产物位于 `dist/air75-macos-arm64.zip`。

[GitHub Actions](https://github.com/sunpm/air75-codex-light/actions/workflows/package.yml) 在拉取请求、推送到 main 和手动触发时打包。推送 `v*` 标签时自动发布到 Releases。

指示灯写入部分参考 [capslight](https://github.com/insolowetrust/capslight)，保留其 [MIT 许可](LICENSE-capslight)。
