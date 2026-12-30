# Product

<!-- impeccable:product-schema 1 -->

## Platform

ios

## Users

Apple Silicon Mac owners running an owned Xbox Series console title locally on macOS via WinMac's CrossOver Wine, Rosetta 2 / Native ARM64 Wine, and native Metal translation stack. Their day-to-day job in WinMac.app is opening the launcher, verifying at a glance that the game, engine, hardware, and active preset/goal are ready, optionally tuning graphics/upscaling/controller settings or comparing benchmark runs, and launching immediately.

## Product Purpose

WinMac.app is the native macOS SwiftUI desktop launcher and configuration studio for WinMac. It replaces raw terminal environment variables (`WINMAC_*`) and manual file checks with a guided, transparent interface across nine sections: Play, Settings, Controls, Configs, Benchmarks, Setup, All switches, Log, and Help. Success means fast launch and immediate at-a-glance status clarity (game readiness, active goal/preset, Mac chip/RAM/engine state) with zero guesswork and zero visual slop.

## Positioning

A native Apple Silicon macOS game compatibility launcher that exposes real hardware-aware defaults (by Apple GPU family and unified memory), live render-to-output pixel math (`FramePath`), signed community configs with hardware match scoring, A/B benchmark telemetry charts, and full per-switch transparency — all built in pure SwiftUI without Electron bloat.

## Operating Context

Used on macOS 15–27 on Apple Silicon Macs (M1–M5, 16 GB+ unified memory), frequently in dim or dark desk setups right before launching a full-screen 3D game, and switched back to between play sessions to inspect shader compilation logs, adjust upscaler/ray-tracing switches, or review A/B frame-time benchmarks.

## Capabilities and Constraints

- Native macOS SwiftUI app compiled via `Build Launcher.command` (`swiftc -target arm64-apple-macosx15.0`) with zero external Swift packages beyond system frameworks (`SwiftUI`, `AppKit`, `Charts`, `GameController`, `UniformTypeIdentifiers`).
- GUI-only scope for this iteration: every existing setting, switch key, F10 override handling, preset goal (`Goal`), sheet (`BindingEditor`, `DualSenseSettings`, `ShareConfigSheet`, `OpenAppsSheet`, `importSheet`), inspector panel (`SidePanel` kept instead of SwiftUI `.inspector` due to macOS 27 ScrollView hit-test offset bug), keyboard shortcut (`⌘↩`), and engine/runtime behavior must remain 100% functional and intact.
- Keep `main` clean for upstream syncing; all GUI redesign work lives on the `optimizations` branch.
- Repository policy constraints: never include game executable hashes, retail build numbers, or names/links to unrelated GitHub repositories in code, docs, or comments.

## Brand Commitments

- Name: **WinMac** (keep all existing plain-spoken, honest copy and feature labels).
- Binding brief constraints: deeper/darker blacks across the app surface, a translucent 50% sidebar (`NSVisualEffectView` / native macOS vibrancy tuned to dark obsidian translucency), same settings and controls, and complete removal of generic AI-slop visuals (such as the bright cyan/indigo wave-mountain canvas and loud neon-mint card washes).

## Evidence on Hand

- Existing launcher SwiftUI source across `tools/macos/launcher/*.swift` (21 Swift files) and data catalogs `tools/macos/launcher/data/switches.json` and `chips.json`.
- Real hardware introspection (`MacHardware`), real live session/log state (`Session`), real benchmark charts (`BenchmarkChart`), and real render/output pixel math (`FramePath`).

## Product Principles

1. **Launch-first clarity:** Game readiness, active performance goal, and Mac hardware/engine state must read in under two seconds on arrival.
2. **Honest native macOS craft:** Respect macOS desktop ergonomics, keyboard shortcuts, and native SwiftUI controls while replacing stock blandness with disciplined, obsidian-dark visual precision.
3. **Zero behavioral drift:** Visual redesign changes presentation, hierarchy, materials, and typography without breaking or hiding any existing switch, explanation, or workflow.
4. **Low-noise density:** Technical telemetry (pixel counts, fps, GPU ms, switch keys, tested Apple Silicon families) uses crisp tabular numerals and quiet tonal hierarchy instead of loud badges and borders.

## Accessibility & Inclusion

- Standard macOS keyboard navigation, VoiceOver labels/hints already present in SwiftUI views must be preserved or improved.
- Maintain WCAG AA contrast (≥4.5:1 body text, ≥3:1 large text/controls) across the dark obsidian surfaces and translucent 50% sidebar.
