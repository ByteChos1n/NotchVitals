# NotchVitals

[简体中文](README.md) · English

**An open-source system monitor built for the MacBook notch.**

NotchVitals displays system metrics on both sides of your MacBook’s camera notch. A panel below the notch shows four more readings. Choose each of the six metrics independently or start with a preset.

If you find it useful, share [NotchVitals](https://github.com/ByteChos1n/NotchVitals) with a friend who uses a MacBook or give it a star. Feedback about your model in [Issues](https://github.com/ByteChos1n/NotchVitals/issues) helps us support more Macs.

## Install

Download the **arm64 DMG** from [GitHub Releases](https://github.com/ByteChos1n/NotchVitals/releases/latest). Quit any previous version, open the disk image, and drag NotchVitals into Applications. Launch it from Applications. It runs without a Dock icon.

You need a Mac with Apple silicon and macOS 26 or later. The app is ad hoc signed and has not been notarized by Apple. macOS may block the first launch. Verify the download against the SHA-256 published with the release or build from source.

## Set up your display

**With a notch**, right-click the center of the notch or a visible reading beside it to open settings. You can also click Settings in the panel or reopen the running app from Applications.

- **语言 / Language** lets you choose English, Simplified Chinese, or System Default. Changes apply immediately. Your display preferences stay on this Mac.
- **Display** keeps the side readings visible or reveals the sides or panel when you hover or click at the center of the notch. In click mode, click again or click outside to dismiss. When folded away, the readings leave the areas beside and below the notch available to other apps.
- **Theme** offers Native with a glass panel and Blend with a black background and mint and blue text.
- **Presets** provides four layouts. Use Left, Right, and Panel 1–4 to customize individual readings.

**Support NotchVitals** lets you copy the project link or open GitHub to star the repository.

### Investigate CPU use and heat

<img src="docs/diagnosis-en.png" width="504" alt="Performance Check with three CPU samples and a temperature trend">

*The process list and readings in this example are simulated.*

1. While the Mac is hot or slow, click a reading in the expanded panel or choose **Settings → Performance Check…**. Keep working normally for about six seconds. Close the window to stop early.
2. Compare three intervals of about two seconds each. System CPU uses 100% for the whole machine. Process CPU uses 100% for one core and can exceed 100%. The table groups matching process names and ranks the top five by average CPU over the scan. Hover over a name to see the busiest PID in the group if that process was still visible in the final sample. You can check it in Activity Monitor.
3. Choose **Preview Text**. Select **Hide process names** if you prefer. Drag **Drag to AI Chat** into an input that accepts plain text, or use **Copy for AI** and paste. The report includes an analysis prompt. Add what you were doing when the issue occurred.
4. Change one thing, such as pausing a video, then **Rescan**. The window and report include the previous system CPU average and final CPU temperature for comparison.

The app flags a group for review when it uses at least half a core in all three intervals. Normal builds or exports can do this. **Temperature alone cannot identify which process caused heat.** Consider the macOS thermal state and repeat measurements. System names can be truncated or shared across applications. Only matching processes in consecutive samples count. Short-lived and restricted processes can be missed. A dash means unavailable. If either temperature endpoint is missing, the summary shows the peak of the available readings.

When all three system CPU readings are available, the check compares the combined CPU use of all matched processes with total system CPU use. A shortfall of at least 10 percentage points and at least one third of the system reading triggers a **Partial CPU coverage** note. The gap alone cannot identify its source.

Process sampling runs only on request. Reports include process names by default, chip model and OS version. They exclude PIDs, command lines and file paths. The app does not save reports, contact AI services or stop processes. Closing the window or sleeping the display clears the results. Copied or dropped text remains subject to the clipboard or receiving app.

### Compact layout

NotchVitals aims to leave eight points between readings and nearby status items. When one side is crowded, both readings move to the side with enough room or below the notch. The readings split again when space opens up.

The layout check uses nearby window numbers without capturing the screen or reading window titles or menu text. If Accessibility access is already available, it also checks the roles of UI elements at a few nearby points. NotchVitals never asks for that access. Without it, the left menu boundary is uncertain, so the app avoids moving both readings to the left.

If a black menu bar hides the outline of the notch, choose **Display → Compact Menu Bar** to group both readings together. If the menu bar is full, reopen the app to return to settings.

**Without a notch**, including on Mac mini or a MacBook running with its lid closed and an external display, two readings appear in the system menu bar. The defaults are CPU and RAM usage. Click to toggle details and right-click for settings. The menu bar follows the system appearance and the theme applies to the panel. Your custom metrics carry over when switching displays. Reconnecting a display with a notch restores your notch display mode.

## What the numbers mean

Choose average CPU temperature, CPU usage, the faster fan or either fan individually, RAM usage, RAM used, swap used, network speed, battery level, or battery temperature.

- Network speed combines upload ↑ and download ↓ in one slot. It measures byte counters on active en interfaces, including local traffic. K, M, and G mean KB/s, MB/s, and GB/s.
- RAM and swap sizes use GiB, abbreviated G. The estimate excludes purgeable pages and may differ from Activity Monitor.
- The panel footer shows NotchVitals’ own CPU usage and physical memory footprint. One fully busy CPU core counts as 100%. A dash appears while waiting for samples.
- Readings normally refresh every two seconds. Hidden metrics stop sampling, and all sampling pauses when the display sleeps.

The chip name comes from macOS. Temperature and fan sensor keys have been tested on an **M5 Max MacBook Pro running macOS 26.5**. Other chips may return missing or inaccurate values. A missing or unsupported sensor is checked again the next time it is needed after at least one minute. Working sensors keep their normal refresh rate. The app reads sensors locally, does not change fan settings, and does not upload readings.

## Build

With an Xcode 26 toolchain and the macOS 26 SDK installed, run the following commands. No third-party dependencies are required.

```sh
git clone https://github.com/ByteChos1n/NotchVitals.git
cd NotchVitals
sh Tests/run.sh
sh build.sh
open "$HOME/Applications/NotchVitals.app"
```

For optional UI checks, run `sh Tests/run.sh --ui`. This opens temporary panels and runs two local scans. Export checks use a private pasteboard.

The M5 sensor identifiers were checked against the [Stats sensor list](https://github.com/exelban/stats/blob/master/Modules/Sensors/values.swift) ([MIT](https://github.com/exelban/stats/blob/master/LICENSE), © 2019 Serhiy Mytrovtsiy).

[MIT License](LICENSE) © 2026 ByteChos1n
