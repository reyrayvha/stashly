<!-- Salinan dari file asli + koreksi (lihat design-review.md §Token). -->
---
name: "Stashly — Bauhaus Design System"
description: "Authentic Bauhaus and De Stijl inspired mobile design system for Stashly, a personal saving, subscription radar, and co-saving app for Indonesian students and young professionals."
---

## Overview

Stashly brings architectural clarity and disciplined financial control to university students and young professionals in Indonesia. Inspired by classic **Bauhaus** posters and **De Stijl** modular grids, the interface rejects soft gradients, glassmorphism, and blurry shadows in favor of **flat color-blocking**, **crisp 2px ink-black structural borders**, and **purposeful primary accents**.

Every screen feels like a tactile, well-printed Swiss/Bauhaus ledger on warm cream paper—making savings targets, auto-debit countdowns, and group contributions unmistakable at a glance.

## Colors

The palette anchors on a warm off-white paper canvas (`#F4F1EA`) and deep ink black (`#111111`) for typography and 2px structural grid lines, punctuated by the three Bauhaus primaries:

- **Cobalt Blue (`primary` `#1D4ED8`):** Primary actions, active navigation states, total spend headers, and settled/paid ("LUNAS") indicators.
- **Signal Red (`signal-red` `#E63946`):** Urgent renewal alerts, quick-add `+` action, unpaid ("BELUM") warnings, and high-priority accents.
- **Cadmium Yellow (`cadmium-yellow` `#F4D356`):** H-3 renewal radar banners, simulation highlights, and geometric progress accents.
- **Success Green (`success` `#157F3D`):** Optional positive settlement confirmation alongside Cobalt Blue.

Never use soft gradients or translucent tints. Pair every colored surface with its designated `on-*` foreground token to guarantee WCAG AA contrast.

```yaml
colors:
  cobalt-blue: "#1D4ED8"
  on-cobalt-blue: "#FFFFFF"
  signal-red: "#E63946"
  on-signal-red: "#111111"
  cadmium-yellow: "#F4D356"
  on-cadmium-yellow: "#111111"
  ink-black: "#111111"
  on-ink-black: "#F4F1EA"
  cream-paper: "#F4F1EA"
  success: "#157F3D"
  on-success: "#FFFFFF"
  light:
    primary: "#1D4ED8"
    on-primary: "#FFFFFF"
    primary-container: "#DCE1FF"
    on-primary-container: "#001551"
    secondary: "#E63946"
    on-secondary: "#111111"
    secondary-container: "#FFDAD8"
    on-secondary-container: "#410007"
    tertiary: "#F4D356"
    on-tertiary: "#111111"
    tertiary-container: "#FFF0C5"
    on-tertiary-container: "#221B00"
    surface: "#F4F1EA"
    on-surface: "#111111"
    on-surface-variant: "#474742"
    surface-container-low: "#FEFCF9"
    surface-container: "#E5E2DB"
    surface-container-high: "#D8D4CB"
    outline: "#111111"
    outline-variant: "#C9C6C0"
    error: "#BB152C"
    on-error: "#FFFFFF"
```

## Typography

**Space Grotesk** drives display figures, bold uppercase section headers, and geometric brand wordmarks. **Instrument Sans** handles body copy, ledger rows, and helper labels for crisp legibility at small mobile sizes. **Space Mono** is reserved for compact codes and tabular countdown tags (`H-3`, invite codes) — applied per element, not via the `label-sm` token.

All currency values (`Rp 1.250.000`), percentages, dates, and `H-3` countdowns must use `tabular-nums`. All icons are rendered as custom geometric inline `<svg>` elements with 2px strokes (`#111111`) and solid geometric fills—do not load or use Material Symbols or other icon fonts.

```yaml
typography:
  display-lg:
    fontFamily: "Space Grotesk"
    fontSize: 40px
    fontWeight: 700
    lineHeight: 44px
    letterSpacing: -1px
  display-lg-mobile:
    fontFamily: "Space Grotesk"
    fontSize: 32px
    fontWeight: 700
    lineHeight: 36px
    letterSpacing: -0.75px
  headline-lg:
    fontFamily: "Space Grotesk"
    fontSize: 28px
    fontWeight: 700
    lineHeight: 32px
    letterSpacing: -0.5px
  headline-md:
    fontFamily: "Space Grotesk"
    fontSize: 22px
    fontWeight: 700
    lineHeight: 26px
    letterSpacing: -0.25px
  title-md:
    fontFamily: "Space Grotesk"
    fontSize: 16px
    fontWeight: 700
    lineHeight: 22px
    letterSpacing: 0px
  label-lg:
    fontFamily: "Space Grotesk"
    fontSize: 13px
    fontWeight: 700
    lineHeight: 16px
    letterSpacing: 0.8px
  label-sm:
    fontFamily: "Space Grotesk"
    fontSize: 12px
    fontWeight: 700
    lineHeight: 16px
    letterSpacing: 0.5px
  body-md:
    fontFamily: "Instrument Sans"
    fontSize: 14px
    fontWeight: 500
    lineHeight: 20px
    letterSpacing: 0px
  body-sm:
    fontFamily: "Instrument Sans"
    fontSize: 12px
    fontWeight: 500
    lineHeight: 16px
    letterSpacing: 0px
```

## Layout & Spacing

Mobile-first `390px` modular grid inspired by De Stijl compositions. Cards and modules snap cleanly to an `8px` base unit (`4px` half-step for micro-alignments) with `16px` page gutters and `12px`–`16px` module gaps. The fixed bottom navigation bar (`72px` height + safe padding) sits above the content with matching bottom scroll clearance (`pb-24`).

```yaml
spacing:
  gutter-xs: 4px
  gutter-sm: 8px
  gutter-md: 12px
  gutter-lg: 16px
  gutter-xl: 24px
  section: 24px
  page-margin: 16px
```

## Elevation & Depth

**Zero blurry shadows, zero glassmorphism, zero gradients.** Hierarchy is constructed exclusively through:
1. **2px solid `#111111` borders** separating every modular block.
2. **Flat color-blocking** (`#FEFCF9` crisp paper cards vs `#F4F1EA` canvas vs `#1D4ED8` / `#F4D356` / `#E63946` / `#111111` feature blocks).
3. **Hard-edge 0px-blur offset shadows** (`4px 4px 0px #111111` or `2px 2px 0px #111111`) reserved for primary interactive cards, alert banners, and the quick-add `+` button.

## Shapes

Strict Bauhaus geometry: cards, buttons, inputs, and segmented progress bars use sharp `0px` (`none`) or `2px` (`sm`) corners. Pure circles (`full`) and geometric primitives (triangles, half-circles, quarter-circle badges) are used intentionally as structural accents, avatar frames, and status indicators—never as generic pill-shaped cards.

```yaml
rounded:
  none: 0px
  sm: 2px
  DEFAULT: 0px
  full: 9999px
```

## Motion & Micro-interaction

Interactions feel mechanical and decisive, like a physical printing press or mechanical counter. Interactive buttons translate cleanly into their hard-edge offset shadow on press.

```yaml
motion:
  state-change:
    duration: 100ms
    delay: 0ms
    timingFunction: ease-out
  surface-enter:
    duration: 200ms
    delay: 0ms
    timingFunction: cubic-bezier(0.2, 0, 0, 1)
  surface-exit:
    duration: 120ms
    delay: 0ms
    timingFunction: cubic-bezier(0.3, 0, 1, 1)
```

## Voice & Content Strategy

- **Tone:** Direct, encouraging, and financially disciplined—tailored to Indonesian students and young professionals. Mix clear English structural labels with natural Indonesian financial terms (`Tabungan Bareng`, `Dana Darurat`, `Sisihkan`, `LUNAS`, `BELUM`, `H-3`).
- **Currency & Numbers:** Always format Indonesian Rupiah as `Rp 1.250.000` (period thousand separators, space after `Rp`, no decimals) with `tabular-nums`.
- **Actions:** Crisp verb phrases (`+ Tambah`, `Simulasikan`, `Bayar`, `Cek Radar`).

## Components

> Catatan Stashly: folder `components/` (sticker sheet) tidak ikut diserahkan. Acuan komponen sekarang adalah
> mockup di `mockups/*.html` dan, setelah scaffolding, widget Flutter di `mobile/lib/ui/`.
> Status bayar: **LUNAS = cobalt blue, BELUM = signal red** (dipakai konsisten di semua layar).

- **Badge** → `@components/badge.html` — `badge-numeric`, `badge-dot`
- **Button** → `@components/button.html` — `button-primary`, `button-icon`, `button-with-icon`
- **Card** → `@components/card.html` — `card-elevated`, `card-action`, `card-interactive`, `card-interactive-2`
- **Table** → `@components/table.html` — `table-standard`, `table-interactive`, `table-selectable`

## Do's and Don'ts

- **DO** use `2px` solid `#111111` borders on cards, progress bars, buttons, and navigation bars.
- **DO** use geometric Bauhaus accents (circles, triangles, quarter-circles, segmented blocks) as data visualizations and avatar frames.
- **DO** use `tabular-nums` on every Rupiah amount, percentage, date, and countdown.
- **DON'T** use soft drop shadows, `backdrop-blur`, glassmorphism, or linear/radial gradients anywhere.
- **DON'T** use rounded pill cards (`rounded-xl`, `rounded-2xl`); keep rectangular containers at `0px` or `2px` radius.
- **DON'T** load Material Symbols or icon fonts; use inline geometric `<svg>` icons only.
