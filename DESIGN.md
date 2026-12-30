---
name: WinMac
description: Pitch-black Spectral Darkroom native macOS launcher with a 50% translucent smoked sidebar and wavelength hairline telemetry.
colors:
  void-ground: "#050507"
  obsidian-plate: "#0A0A0D"
  obsidian-elevated: "#111115"
  recessed-well: "#030305"
  inspector-ground: "#07070A"
  bone-ink: "#EEECE6"
  ash-ink: "#ADA9A1"
  muted-ink: "#928F87"
  ivory-action: "#F3F1EB"
  sodium-589: "#F2C94C"
  teal-546: "#4DD0B8"
  ember-615: "#E8744F"
  indigo-436: "#7E8BEA"
  violet-405: "#9371DB"
typography:
  display:
    fontFamily: "SF Pro, -apple-system, BlinkMacSystemFont, sans-serif"
    fontSize: "36pt"
    fontWeight: 600
    lineHeight: 1.1
    letterSpacing: "-0.3pt"
    fontVariation: "'wdth' 75"
  readout:
    fontFamily: "SF Pro, -apple-system, BlinkMacSystemFont, sans-serif"
    fontSize: "18pt"
    fontWeight: 600
    lineHeight: 1.15
    fontFeature: "'tnum' 1"
    fontVariation: "'wdth' 75"
  heading:
    fontFamily: "SF Pro, -apple-system, BlinkMacSystemFont, sans-serif"
    fontSize: "15pt"
    fontWeight: 600
    lineHeight: 1.25
  title:
    fontFamily: "SF Pro, -apple-system, BlinkMacSystemFont, sans-serif"
    fontSize: "14pt"
    fontWeight: 600
    lineHeight: 1.3
  body:
    fontFamily: "SF Pro, -apple-system, BlinkMacSystemFont, sans-serif"
    fontSize: "13pt"
    fontWeight: 400
    lineHeight: 1.4
  label:
    fontFamily: "SF Pro, -apple-system, BlinkMacSystemFont, sans-serif"
    fontSize: "11pt"
    fontWeight: 600
    lineHeight: 1.2
    letterSpacing: "0.8pt"
  mono:
    fontFamily: "SF Mono, ui-monospace, monospace"
    fontSize: "11.5pt"
    fontWeight: 500
    lineHeight: 1.35
rounded:
  xs: "2px"
  sm: "4px"
  md: "6px"
  lg: "8px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "14px"
  lg: "18px"
  xl: "26px"
components:
  button-primary:
    backgroundColor: "{colors.ivory-action}"
    textColor: "{colors.void-ground}"
    rounded: "{rounded.md}"
    padding: "0px 20px"
    height: "36px"
  button-hairline:
    backgroundColor: "{colors.obsidian-plate}"
    textColor: "{colors.bone-ink}"
    rounded: "{rounded.md}"
    padding: "0px 12px"
    height: "30px"
  plate:
    backgroundColor: "{colors.obsidian-plate}"
    rounded: "{rounded.lg}"
    padding: "18px"
  plate-selected:
    backgroundColor: "{colors.obsidian-elevated}"
    rounded: "{rounded.lg}"
    padding: "15px"
  tag:
    textColor: "{colors.ash-ink}"
    rounded: "{rounded.sm}"
    padding: "3px 7px"
---

# Design System: WinMac

## Overview

**Creative North Star: "Spectral Darkroom"**

WinMac's launcher is designed as a pitch-black macOS optical bench where Apple Silicon hardware readiness, render-to-output pixel scaling, and performance telemetry register along razor-thin spectral emission lines. Every working screen preserves standard native macOS controls, pickers, toggles, keyboard shortcuts, and split-pane ergonomics while refusing generic gamer-launcher chrome: no glowing neon-mint washes, no cyan-to-indigo cartoon mountain banners, and no grey zebra-striped lists.

A 50% translucent smoked-obsidian sidebar runs the full height of the window with a continuous off-centre calibrated vertical rail; active destinations lock onto the rail via a doubled 589 nm sodium-gold horizontal registration tick. On the deep pitch-black detail canvas, color survives strictly as high-signal wavelength hairlines and tabular state markers, leaving maximum calm for fast launches and deep GPU/Wine tuning.

**Key Characteristics:**
- Deeper obsidian blacks (`#050507` void ground, `#0A0A0D` resting plates, `#030305` recessed schematic/log wells) paired with a 50% translucent smoked-glass sidebar (`#020203` at 50% over native `.underWindowBackground` macOS behind-window vibrancy).
- Color strictly disciplined to calibrated 405–656 nm spectral hairlines (`#F2C94C` sodium active/boosted, `#4DD0B8` teal ready/verified, `#E8744F` ember warning/F10 override, `#7E8BEA` indigo secondary series) — never filled neon cards.
- Crisp inverted ivory primary action (`#F3F1EB` with `#050507` text) and bone-tinted 1px hairlines (`rgba(236, 234, 228, 0.085)`).
- Condensed SF Pro architectural lettering (`.fontWidth(.condensed)`) reserved for the Play stage title and `FramePath` scaling readouts, with regular SF Pro and tabular SF Mono carrying all Operate controls and telemetry.

## Colors

A darkroom monochrome obsidian continuum anchored by warm bone typography and four functional spectral emission signals.

### Primary & Signal Wavelengths
- **Sodium 589 nm** (`#F2C94C`): Active sidebar registration tick, selected goal plate border and doubled top rule, active tab underline, modified option dot, Benchmark Run A series, and keycap shortcuts (`F10`, `F6`).
- **Teal 546 nm** (`#4DD0B8`): Ready engine, verified maintainer configs, measured frame rates, healthy prerequisite dashes, `FramePath` upscaled frame, and Benchmark Run B series.
- **Ember 615 nm** (`#E8744F`): Missing setup prerequisites, F10 override alerts, experimental switches, disabled dependency warnings, and insufficient RAM tags.
- **Indigo 436 nm** (`#7E8BEA`) & **Violet 405 nm** (`#9371DB`): User-owned config badges (`Yours`) and subtle background spectral continuum lines.

### Neutral Surfaces & Inks
- **Void Ground** (`#050507`): Primary window detail canvas and top 52pt page header bar.
- **Obsidian Plate** (`#0A0A0D`): Resting cards, goal tiles, option list containers, and scene plates.
- **Obsidian Elevated** (`#111115`): Selected rows, active goal plates, hovered hairline controls, and alert plates.
- **Recessed Well** (`#030305`): Monospaced log viewer, launch command boxes, search inputs, `FramePath` optical schematic box, and `BenchmarkChart` canvas.
- **Inspector Ground** (`#07070A`): Right-hand `SidePanel` column (`Explanation`, `Details`, `Comparison`).
- **Bone Ink** (`#EEECE6`), **Ash Ink** (`#ADA9A1`), **Muted Ink** (`#928F87`): Warm neutral typography inks calibrated for ≥4.5:1 WCAG AA contrast across both the obsidian canvas and the 50% translucent sidebar.
- **Ivory Action** (`#F3F1EB`): High-contrast inverted surface for primary buttons (`Play`, `Use these settings`, `Save`, `Done`).

### Named Rules
**The Hairline-Only Signal Rule.** Never fill whole cards or banners with tinted neon washes. Express state through a 1.5pt–4pt `SpectralTopRule`, a 14px `SpectralDash`, a 1px hairline border, or a 5px modified indicator dot.

**The Smoked 50% Sidebar Rule.** Keep the left navigation column at 50% translucent deep obsidian (`#020203` at 0.50 alpha over AppKit `NSVisualEffectView` `.underWindowBackground`, `.behindWindow`, `.darkAqua`) separated from the `#050507` main canvas by a single 1px bone hairline.

## Typography

**Display & Readout Fonts:** Native SF Pro Condensed (`.fontWidth(.condensed)`) for the Play hero title and `FramePath` resolution readouts, bringing optical-instrument precision without leaving the macOS system family.
**UI & Telemetry Fonts:** Native SF Pro for all headings, controls, lists, and descriptions, paired with SF Mono + `.monospacedDigit()` for switch keys (`WINMAC_*`), pixel dimensions, frame rates, GPU milliseconds, and shell commands.

### Hierarchy
- **Display** (600, 36pt condensed, -0.3pt tracking): Play stage active game title.
- **Readout** (600, 18pt condensed tabular): `FramePath` render, upscaled, and display pixel dimensions.
- **Heading** (600, 15pt): Page header titles (`Play`, `Settings`, etc.) and section headings (`How should it run?`, `Results`).
- **Title** (600, 14pt): Goal plate titles, inspector headers, and panel titles.
- **Body** (400/500, 12.5–13pt): Option names, descriptions, and help copy.
- **Label** (600, 11pt uppercase, +0.6 to +1.0pt tracking): Pipeline cell headers, sidebar section heads, inspector group headers, and tags. Enforces the Apple native 11pt legibility floor.
- **Mono** (500, 11.5–12pt): `WINMAC_*` switch keys, launch command lines, terminal copy blocks, and log output.

## Layout

- **Window Shell:** Minimum `1000 × 640`, default `1280 × 820`, transparent full-size titlebar (`WindowChromeConfigurator`) with native macOS traffic lights integrated into the top-left of the `228pt` collapsible sidebar (`⌘⌃S`).
- **Aligned 52pt Top Band:** Both the sidebar brand bar (`WINMAC`) and every page's `PageHeader` lock to `52pt` height over a continuous 1px bone bottom hairline, automatically shifting header titles right to `86pt` leading padding when the sidebar is hidden so traffic lights never overlap titles.
- **Scrolling Work Area:** `PageBody` caps prose/card measure at `1120pt` with `28pt` horizontal / `24pt` vertical padding and `18pt` vertical section rhythm.
- **Right Inspector (`SidePanel`):** `300–330pt` fixed column on `#07070A` separated by a 1px vertical hairline (retained over SwiftUI `.inspector` to avoid macOS 27 ScrollView hit-test offset issues).

## Elevation & Depth

WinMac uses **flat tonal layering and 1px bone hairlines** rather than drop shadows or glow halos.
- Depth progresses cleanly in four darkroom steps: `#030305` (recessed well) → `#050507` (void ground) → `#0A0A0D` (resting plate) → `#111115` (elevated/selected plate).
- Hover and selection transitions settle in `140–180ms` ease-out, conveying interactive state without decorative animation.

## Shapes

- **Structural Plates & Cards:** Crisp architectural `8pt` corner radius with `1px` bone hairline border (`rgba(236, 234, 228, 0.085)` resting, `rgba(242, 201, 76, 0.75)` selected).
- **Buttons, Search Fields & Recessed Wells:** Tighter `6pt` corner radius (`36pt` height on Play stage CTAs, `30pt` height on secondary toolbar/inline actions).
- **Tags & Step Indices:** Precision `4–5pt` corner radius with `1px` tinted hairline border.
- **Schematic Frames (`FramePath`):** Sharp `2pt` optical corners.

## Components

- **Calibrated Sidebar Rail (`App.swift`):** Full-height 50% translucent smoked obsidian column with a continuous `1px` vertical rail at `x = 22pt`; each destination carries a horizontal `RailNode` tick (`6px` subtle bone inactive, doubled `11px` sodium active).
- **Spectral Pipeline Stage (`PlayPage.swift`):** Replaces decorative banners with `SpectralContinuumBackdrop` (procedurally drawn 405–656 nm hairlines reflecting live engine, frame-gen, and ray-tracing state) directly above a 5-cell hairline telemetry strip (`Engine · Upscaler · Render → Output · Frame Gen · Lighting`) with constant `4pt` `SpectralTopRule` bars so all baselines lock horizontally.
- **Primary Button (`Primary`):** Inverted ivory (`#F3F1EB`) with void text (`#050507`), `6pt` radius, `36pt` height, `92%` hover / `78%` press / `32%` disabled states.
- **Hairline Button (`HairlineButtonStyle`):** Obsidian plate fill with `1px` bone hairline border (sodium border/ink when `emphasized: true`), configurable `30pt` or `36pt` height.
- **Spectral Tab Bar (`SpectralTabBar`):** Left-aligned horizontal tabs hugging label width with a `2px` sodium bottom rule on active selection over a full-width 1px hairline.
- **Quarantined Technical Plates (`FramePath`, `BenchmarkChart`):** Diagnostic schematics and A/B frame-time charts isolated inside `#030305` recessed wells with hairline borders and tabular numeric legends.
- **Darkroom Sheets (`darkSheet()`):** `BindingEditor`, `DualSenseSettings`, `OpenAppsSheet`, `ShareConfigSheet`, and `importSheet` inherit `#050507` ground, bone/ash typography, sodium tint, and hairline dividers.

## Do's and Don'ts

### Do:
- **Do** keep all primary surfaces on the obsidian scale (`#050507` void, `#0A0A0D` plate, `#111115` elevated, `#030305` well) and preserve the 50% translucent smoked sidebar.
- **Do** enforce the `11pt` minimum font size and ≥4.5:1 text contrast (`#EEECE6` bone, `#ADA9A1` ash, `#928F87` muted) across every screen and inspector.
- **Do** keep `SpectralTopRule` fixed at `4pt` height (`alignment: .top`) so multi-column cards and pipeline cells maintain identical text baselines across states.
- **Do** keep native macOS controls (`Picker`, `Toggle`, `TextField`, `SidePanel`) and standard shortcuts (`⌘↩`, `⌘⌃S`) intact across all 9 pages.

### Don't:
- **Don't** introduce neon-mint card washes, glowing shadows, gradient text, or decorative illustrations on working screens.
- **Don't** use `.listStyle(.inset(alternatesRowBackgrounds: true))` on dark obsidian tables; use hairline-divided `LazyVStack` rows so alternating system grey bands never break the darkroom ground.
- **Don't** stack a dashed `SpectralTopRule` directly over a solid rounded card border or add redundant selection dots beside an active sodium border + doubled top rule.
- **Don't** wrap `OptionRow` lists inside padded `Panel` containers; use `VStack(spacing: 0).card().clipShape(RoundedRectangle(cornerRadius: 8))` for consistent edge rhythm.
