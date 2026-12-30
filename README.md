# Air75 Codex Light

在 Mac 上用 NuPhy Air75 V2 的左侧灯条显示 Codex 任务状态。通过蓝牙连接，保留原厂固件。

有任务运行时，左侧灯条每 1.4 秒在大写提示色和原有灯效之间切换。最后一个任务完成或中断后恢复原灯效。开启 Caps Lock 时，大写提示优先。程序只写指示灯，不切换系统大小写。

## 使用

从 [Releases](https://github.com/sunpm/air75-codex-light/releases/latest) 下载 Apple 芯片版，解压后在终端进入解压目录。

```sh
./air75 demo
./air75 watch
```

`demo` 闪三次。运行 `watch` 后保持终端开启，按 `Ctrl+C` 停止。直接运行 `./air75` 也会开始监听。

| 命令 | 用途 |
| --- | --- |
| `./air75 status` | 查看系统 Caps Lock 状态和键盘指示灯值 |
| `./air75 on` | 显示大写提示色 |
| `./air75 off` | 交还给原有灯效和大写状态 |

如果闪烁不明显，用 `Fn + M + ←` 切到常亮，再用 `Fn + M + →` 选择与大写提示色反差较大的底色。详见[蓝牙灯光控制范围](Bluetooth.md)。

## 兼容性

- 适用于蓝牙名称为 `NuPhy Air75 V2-1`、`-2` 或 `-3` 的键盘。预编译版面向 Apple 芯片 Mac，最低部署目标为 macOS 13。
- 程序以只读方式打开 `$CODEX_HOME/state_5.sqlite`，默认目录为 `~/.codex`。它从本地会话文件匹配 `task_started`、`task_complete` 和 `turn_aborted`，不上传会话数据。
- 启动时检查最近一分钟更新过的会话，此后跟踪有更新的会话。更早开始的任务要等会话再次更新才会显示。等待输入时也可能被计为运行中。Codex 本地存储格式变化可能影响识别。

## 从源码编译

安装 Xcode 命令行工具后执行以下命令。

```sh
swiftc -O Air75.swift -o air75
./air75 status
```

指示灯写入部分参考 [capslight](https://github.com/insolowetrust/capslight)，保留其 [MIT 许可](LICENSE-capslight)。
