# Air75 的 macOS 设计规则

本仓库所有面向用户的改动和原型都遵循 Apple [Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines/) 和 [Designing for macOS](https://developer.apple.com/design/human-interface-guidelines/designing-for-macos)。先查对应组件的 macOS 章节和 [AppKit 文档](https://developer.apple.com/documentation/appkit)，再按本机 SDK 核对 API 可用性。平台专项指导优先于通用建议。区分 Apple 要求、建议与项目约定。有冲突时在改动前说明取舍，不把其他平台的样式或数值直接套到 Mac 上。

## 主要参考

同类 macOS 工具优先参考 [Mos](https://github.com/Caldis/Mos) 的交互和文档分工。README 用 Air75 自己的图标和界面展示用途与下载入口。[发布页](https://github.com/Caldis/Mos/releases)用一句话链接排查指南，正文按版本说明用户能感知的变化。首次打开、权限与故障处理集中在 `UPDATING.md`，按用户看到的现象组织。具体权限、按钮和操作步骤以 Air75 实现及 Apple 当前指南为准。

发布使用与应用版本一致的附注标签。标签正文按新功能、优化、修复分组，只保留本次适用的部分。工作流自动添加排查链接，无需在标签中重复。

## 交互与结构

- [菜单栏](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar)和[菜单](https://developer.apple.com/design/human-interface-guidelines/menus)使用原生菜单、模板图标、标准命令名称和快捷键。正式应用保留单个状态项，只有「设置…」命令打开设置窗口。设置窗口关闭后保留后台功能，退出时结束进程。
- [设置](https://developer.apple.com/design/human-interface-guidelines/settings)按任务分组，修改即时生效。工具栏常驻、不可定制，明确当前页，窗口标题随页面更新。恢复上次查看的页面，按内容调整窗口大小，避免无意义的横向跳动。
- [布局](https://developer.apple.com/design/human-interface-guidelines/layout)使用 Auto Layout、系统间距、控件固有尺寸和对齐矩形。区分可见边界、焦点环和阴影。表单、日期、菜单、分段选择和按钮优先使用对应的原生控件，使用公开 API，保留 macOS 13 回退路径。
- [文案](https://developer.apple.com/design/human-interface-guidelines/writing)沿用系统术语，用操作结果命名命令，省略号表示继续操作。状态用可读文本呈现。不可撤销的清除操作使用[系统提醒](https://developer.apple.com/design/human-interface-guidelines/alerts)，明确对象、范围和取消途径。
- [隐私](https://developer.apple.com/design/human-interface-guidelines/privacy)遵循按需授权。说明用途，由用户触发系统请求。未授权时保留可用功能，区分未授权、未连接、等待批准和执行失败。后台统计与登录项由用户控制。

## 外观与可访问性

- [材质](https://developer.apple.com/design/human-interface-guidelines/materials)和[工具栏](https://developer.apple.com/design/human-interface-guidelines/toolbars)遵循系统层级。让系统提供导航与控件的 Liquid Glass。内容、表单和窗口背景使用标准材质，避免玻璃叠玻璃、整窗玻璃和手绘仿制。强调色用于有明确优先级的操作。
- [字体](https://developer.apple.com/design/human-interface-guidelines/typography)、[颜色](https://developer.apple.com/design/human-interface-guidelines/color)和[图标](https://developer.apple.com/design/human-interface-guidelines/icons)优先采用系统文本样式、语义色和 SF Symbols。自绘键盘保留设备外观，保证关键信息也有清晰的文字表达。
- [辅助功能](https://developer.apple.com/design/human-interface-guidelines/accessibility)覆盖鼠标、键盘和 VoiceOver。图标按钮有可访问名称和工具提示，焦点顺序可预测且焦点可见。[热力图](https://developer.apple.com/design/human-interface-guidelines/charts)提供单键名称和数值，不只靠颜色或悬停。尊重浅深色、增强对比度、降低透明度、减少动态效果等系统选择。

## 验收

按改动范围核对对应 HIG 条目。用实际 AppKit 窗口检查正常、选中、禁用、键盘焦点和直接受影响的异常状态。涉及自绘或材质时检查浅深色、活动与非活动窗口和辅助功能。记录实测结果与未验项，不把编译通过当作交互验收。

新增界面或文案先展示原型，获得同意后再合并。独立预览使用单独的应用标识和数据目录，不额外创建菜单栏状态项，不写入正式统计，不更改系统权限或登录项。使用现有 `package.sh` 在独立目录打包，避免覆盖运行中的应用。

## 已知问题：菜单栏启动时的 AppKit 布局警告

启动时若仅出现一次 `layoutSubtreeIfNeeded` 递归布局警告，且菜单栏图标和菜单正常，保留现有 `NSStatusItem` 实现，不重复排查。若同一进程反复出现警告、应用卡顿、菜单异常，或调用栈指向应用自身的布局代码，再重新定位。

- 在 macOS 27.3 上分别测试了 Air75 Signal 0.4.10 原版、异步绑定菜单版和延迟 1 秒创建状态项版。每版冷启动 3 次，9 次均出现警告且菜单绑定成功。
- LLDB 在 `_NSDetectedLayoutRecursion` 断点处确认，AppKit 为显示器创建菜单栏窗口时，经 `-[NSSceneStatusItem _connectVariantViewScene:]` 和 `-[NSStatusItem _setDisplayIdentifier:]` 触发嵌套布局。仅保留原生状态项和系统图标也能复现，移除状态项后警告消失。
