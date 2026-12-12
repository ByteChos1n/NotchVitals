# NotchVitals

[简体中文](README.md) · English

NotchVitals displays system metrics on both sides of your MacBook’s camera notch. A panel below the notch shows four more readings. Choose each of the six metrics independently or start with a preset.

## Install

Download the **arm64 DMG** from [GitHub Releases](https://github.com/ByteChos1n/NotchVitals/releases/latest). Quit any previous version, open the disk image, and drag NotchVitals into Applications. Launch it from Applications. It runs without a Dock icon.

You need a MacBook with Apple silicon, a camera notch, and macOS 26 or later. The app is ad hoc signed and has not been notarized by Apple. macOS may block the first launch. Verify the download against the SHA-256 published with the release or build from source.

## Set up your display

**Right-click beside the notch** to open settings. You can also click Settings in the panel or reopen the running app from Applications.

- **语言 / Language** lets you choose English, Simplified Chinese, or System Default. Changes apply immediately. Your display preferences stay on this Mac.
- **Display** keeps the side readings visible or reveals the sides or panel on hover or click. In click mode, click again or click outside to dismiss.
- **Theme** offers Native with a glass panel and Blend with a black background and mint and blue text.
- **Presets** provides four layouts. Use Left, Right, and Panel 1–4 to customize individual readings.

**Star on GitHub** opens the repository in your browser. You decide whether to star it on GitHub.

## What the numbers mean

Choose average CPU temperature, CPU usage, the faster fan or either fan individually, RAM usage, RAM used, swap used, network speed, battery level, or battery temperature.

- Network speed combines upload ↑ and download ↓ in one slot. It measures byte counters on active en interfaces, including local traffic. K, M, and G mean KB/s, MB/s, and GB/s.
- RAM and swap sizes use GiB, abbreviated G. The estimate excludes purgeable pages and may differ from Activity Monitor.
- The panel footer shows NotchVitals’ own CPU usage and physical memory footprint. One fully busy CPU core counts as 100%. A dash appears while waiting for samples.
- Readings normally refresh every two seconds. Hidden metrics stop sampling, and all sampling pauses when the display sleeps.

The chip name comes from macOS. Temperature and fan sensor keys have been tested on an **M5 Max MacBook Pro running macOS 26.5**. Other chips may return missing or inaccurate values. The app reads sensors locally, does not change fan settings, and does not upload readings.

## Build

With an Xcode 26 toolchain and the macOS 26 SDK installed, run the following commands. No third-party dependencies are required.

```sh
git clone https://github.com/ByteChos1n/NotchVitals.git
cd NotchVitals
sh Tests/run.sh
sh build.sh
open "$HOME/Applications/NotchVitals.app"
```

The M5 sensor identifiers were checked against the [Stats sensor list](https://github.com/exelban/stats/blob/master/Modules/Sensors/values.swift) ([MIT](https://github.com/exelban/stats/blob/master/LICENSE), © 2019 Serhiy Mytrovtsiy).

[MIT License](LICENSE) © 2026 ByteChos1n
