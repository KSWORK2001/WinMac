---
version: 1
slug: "tools-macos-launcher-app-swift"
primary_target: "tools/macos/launcher/App.swift"
related_targets: ["tools/macos/launcher/Style.swift","tools/macos/launcher/PlayPage.swift","tools/macos/launcher/SettingsPage.swift","tools/macos/launcher/SwitchesPage.swift","tools/macos/launcher/BenchmarksPage.swift","tools/macos/launcher/Community.swift","tools/macos/launcher/Controls.swift","tools/macos/launcher/DualSense.swift","tools/macos/launcher/SetupSteps.swift","tools/macos/launcher/SetupGuide.swift"]
---

# Surface Brief — WinMac.app Launcher GUI

- **Scope:** Full WinMac.app native macOS SwiftUI launcher (`tools/macos/launcher/`: App shell, 50% translucent sidebar, Play, Settings, Controls, Configs, Benchmarks, Setup, All switches, Log, Help, and all sheets).
- **Mode:** Operate
- **Audience:** Apple Silicon Mac owners launching and tuning an owned Xbox Series title via WinMac.
- **Job:** Fast launch and immediate at-a-glance status clarity (game readiness, active preset/goal, Mac hardware & engine state) alongside full settings/switch/benchmark/config management.
- **Constraints:** GUI-only changes; preserve every existing setting, switch key, F10 override flow, `SidePanel` hit-test architecture, keyboard shortcuts (`⌘↩`), and honest copy. Deeper blacks and 50% translucent sidebar.

## Direction contract

- **THESIS:** WinMac.app owns a pitch-black optical darkroom where hardware readiness, render scaling, and performance telemetry read via razor-thin spectral hairlines on deep obsidian, refusing the generic neon-mint gamer-launcher slop and cyan-mountain hero banners.
- **OWN-WORLD:** Deep obsidian ground (`#060608`), quiet ash-obsidian plates (`#0B0B0E`), 50% translucent smoked-glass sidebar (`#050507` at 50% over macOS vibrancy), warm bone typography (`#ECEAE4` / `#949188`), crisp ivory primary buttons, and hairline-only spectral state ticks (sodium gold `#F2C94C` active, teal `#4DD0B8` verified/ready, ember `#E8744F` warning/override, indigo `#7B88E8` secondary series) with zero filled neon washes.
- **STORY:** On opening WinMac, the player immediately verifies game, engine, upscaler, render-to-output scale, frame generation, and lighting on one calibrated pipeline strip, confirms or switches their performance goal in one click, and hits Play (`⌘↩`) — or drops into Settings, Switches, Controls, Configs, Benchmarks, Setup, or Log in the same quiet darkroom system.
- **FIRST VIEWPORT:** Left 228pt 50% translucent smoked sidebar with a calibrated vertical rail, doubled sodium-gold active tick, and bottom Mac hardware summary; right deep obsidian Play stage opening with a subtle spectral continuum header (game title, status, ivory Play button, Change game) directly above a 5-cell hairline Spectral Pipeline Rail, followed by four hairline goal plates and two-column Before-you-play / In-the-game plates.
- **FORM:** Spectral Darkroom (`operate-c-emission-line-rail`, challenger #6, chosen over assigned candidate #3); `seed:96a6a7a7104e5711`.
- **FINISH:** "unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance"
