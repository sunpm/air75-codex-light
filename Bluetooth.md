# Air75 V2 蓝牙灯光控制范围

使用原厂固件时，Mac 可以开关左侧的大写提示。要让不同任务状态分别对应蓝、黄、绿、红四种颜色，现有蓝牙接口和公开固件没有提供相应的控制命令。

## 设置双色提示

1. 按 `Fn + M + ←` 循环切换到常亮。
2. 按 `Fn + M + →` 选一种与大写提示色反差明显的底色，例如紫色。
3. 关闭大写锁定，运行 `./air75 demo` 观察左侧灯条。运行 `./air75 watch` 开始监听。

空闲时保留底色，工作时左侧在底色和固定提示色之间切换。底色由键盘设置，程序无法单独指定左右灯条颜色。连接和电量提示仍由键盘控制。

## 原厂接口

- Air75 V2 的蓝牙 HID 输出报告 1 提供五个标准键盘指示位。实机描述符未列出 QMK Raw HID 接口，也未标明用于设置侧灯 RGB 的功能报告。
- [无线状态接收](https://github.com/nuphy-src/qmk_firmware/blob/f1856912d603800eaca227ae2e1c5c8548fdf261/keyboards/nuphy/air75_v2/ansi/rf.c#L250-L265)只接受高五位为零的灯状态字节。[大写提示](https://github.com/nuphy-src/qmk_firmware/blob/f1856912d603800eaca227ae2e1c5c8548fdf261/keyboards/nuphy/air75_v2/ansi/side.c#L297-L309)只检查其中的 `0x02`，公开版本将左侧颜色设为 `(0, 128, 128)`。Num Lock 和 Scroll Lock 没有对应的侧灯选色逻辑。
- [侧灯换色](https://github.com/nuphy-src/qmk_firmware/blob/f1856912d603800eaca227ae2e1c5c8548fdf261/keyboards/nuphy/air75_v2/ansi/ansi.c#L621-L646)由键盘本机处理按键时触发。Mac 上模拟快捷键不会触发键盘固件的按键处理函数。
- [状态灯叠加顺序](https://github.com/nuphy-src/qmk_firmware/blob/f1856912d603800eaca227ae2e1c5c8548fdf261/keyboards/nuphy/air75_v2/ansi/side.c#L839-L875)决定大写提示可以盖住底色。[连接提示色](https://github.com/nuphy-src/qmk_firmware/blob/f1856912d603800eaca227ae2e1c5c8548fdf261/keyboards/nuphy/air75_v2/ansi/side.c#L508-L550)随连接方式和连接状态切换。

实机验证了蓝牙下的大写提示开关。颜色数值来自公开源码，实际色调取决于键盘固件和灯条。
