# NotchVitals

简体中文 · [English](README.en.md)

A lightweight macOS monitor for the space beside your MacBook’s camera notch. Built with Swift, AppKit and C. Tested on an M5 Max MacBook Pro running macOS 26.5. The interface supports English and Simplified Chinese.

NotchVitals 在 MacBook 刘海两侧显示实时数据，下浮面板再提供四个位置。六个位置都可以独立配置。比如左侧看 CPU 温度，右侧看网速，下方看内存、CPU 使用率和两只风扇的转速。

常驻两侧时，收起详情面板会暂停仅供面板使用的采样。悬停和单击模式完全收起后，定时采样也会暂停。[查看 v1.0.1 的实测 CPU 占用和测试条件](https://github.com/ByteChos1n/NotchVitals/releases/tag/v1.0.1)。

## 下载安装

[下载最新版本](https://github.com/ByteChos1n/NotchVitals/releases/latest) · [查看所有版本](https://github.com/ByteChos1n/NotchVitals/releases)

下载 `arm64.dmg` 结尾的文件，打开后将 NotchVitals 拖到 Applications 文件夹，再从「应用程序」启动。升级前请先退出旧版。需要带刘海的 Apple 芯片 MacBook 和 macOS 26 或更高版本。安装包采用本地签名，未经 Apple 公证，系统可能阻止首次打开。请核对发布页的 SHA-256，也可以按下方步骤从源码构建。

## 构建与运行

需要带刘海的 Apple 芯片 MacBook、macOS 26 或更高版本，以及带 macOS 26 SDK 的 Xcode 26 工具链。无需安装第三方依赖。

```sh
git clone https://github.com/ByteChos1n/NotchVitals.git
cd NotchVitals
sh Tests/run.sh
sh build.sh
open "$HOME/Applications/NotchVitals.app"
```

脚本在当前用户的 Applications 目录生成本地签名的应用。重新构建前请先退出正在运行的版本。应用没有 Dock 图标，也不会自动添加登录项。

## 使用

**右键点击刘海两侧**打开设置。也可以在下浮面板点击「设置」，或在应用运行时再次打开 NotchVitals。

| 菜单 | 可选内容 |
| --- | --- |
| 显示方式 | 常驻两侧、悬停显示两侧、悬停显示下方、单击显示两侧、单击显示下方 |
| 语言 / Language | 跟随系统、简体中文或 English，切换后立即生效 |
| 配色方案 | 原生使用透明菜单栏和系统玻璃面板，融入使用黑底与绿蓝文字 |
| 快速布局 | 默认指标、内存与网速、温度与网速、电池与温度 |
| 自定义显示 | 刘海左侧、右侧和下方 1–4，各自选择指标 |

单击模式下，点击刘海两侧展开，再点一次或点击外部收起。配置保存在本机。选择「在 GitHub 上点个 Star」只会打开项目主页，不会自动操作你的账号。菜单底部可以查看详情或退出。

## 读数说明

- **CPU** 可显示有效核心温度的均值或整机使用率。
- **风扇** 可显示两只风扇中较高的转速，或分别显示风扇 1 和 2 的 RPM。
- **内存** 可显示估算占用率、已用内存和已用交换空间。容量按 GiB 计算，界面简写为 G。内存估算扣除可清除页，数值可能与活动监视器不同。
- **网络速度** 在同一格显示 ↑ 上传和 ↓ 下载，按 en 系列网卡的字节计数差计算。包含局域网流量，不单独叠加 VPN 隧道流量。紧凑模式下 K、M、G 分别代表 KB/s、MB/s、GB/s。
- **电池** 可显示电量百分比或温度。

面板底部「本应用」显示 NotchVitals 进程自身的 CPU 使用率（单个核心满载为 100%）和物理内存占用（MB）。只在展开时读取，首次计算 CPU 使用率需要两次采样。

正常刷新周期为 2 秒。首次采样或网卡切换时，等待读数期间显示「—」。面板收起后停止采集仅在面板中显示的指标，屏幕休眠时暂停采样。

## 兼容性与隐私

从 v1.0.1 起，面板显示运行设备的芯片名称，读取失败时显示「Mac」。如果仍在使用 v1.0.0，请下载新版替换旧应用。

当前的温度和风扇传感器键针对 **M5 Max**。其他芯片可能缺少传感器或返回不同含义的读数。没有刘海的屏幕不显示监控条。传感器访问仅用于读取，应用不调节风扇，不上传监控数据。

M5 系列传感器键参考了 [Stats 的传感器列表](https://github.com/exelban/stats/blob/master/Modules/Sensors/values.swift)（[MIT](https://github.com/exelban/stats/blob/master/LICENSE)，© 2019 Serhiy Mytrovtsiy）。修改其他机型的支持时，请同时检查 `Sensors.c` 的键表和 `Metrics.swift` 的索引。

## 许可证

[MIT](LICENSE) © 2026 ByteChos1n
