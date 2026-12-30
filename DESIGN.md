# HealthBar Design Spec

## Color Palette (warm canvas)
- Background: `#FAFAF8` light / `#1A1A1C` dark
- Text primary: `#18181B` / `#FAFAF8`
- Accent (all normal): `#5B6CF7` / `#9AB3FF`
- Warning: `#F59E0B` / `#FCD34D`  
- Danger: `#EF4444` / `#FCA5A5`
- Subtle bg: `#F3F4F6` / `#27272A`

## Typography
- Metric value: 36pt, SF Pro Rounded, weight bold
- Label: 13pt, SF Pro, weight semibold
- Caption: 11pt, SF Pro
- Numbers: tabular figures

## Layout (popover 380px)
```
┌─────────────────────────────┐
│ Updated 2m ago        ↻     │  ← fresh indicator
├─────────────────────────────┤
│  [ 8,432 ]                  │  ← 140pt ring
│      84%                    │  ← value + label
│                             │
│  ⚡  342 min                │  ← stat cards row
│  🫀  62 bpm                 │
│  🌙  7h 21m                 │
├─────────────────────────────┤
│  Last 7 days                │
│  [▬▬▬▬▬▬]                  │  ← 7-day bars
│  S  M  T  W  T  F  S       │
├─────────────────────────────┤
│  💬 Coach                   │
│  "You're 84% there..."      │  ← tip card
│  [ Ask coach... ] [ → ]     │  ← chat input
└─────────────────────────────┘
```

## Rules (from Ring Stats)
1. **One Blue Rule** — all normal scores use ONE accent color
2. **No grey tracks** — ring has no muted background track
3. **Status first** — icon in menu bar shows green/amber/red dot
4. **Five-second glance** — popover reads in 5s without thinking
5. **Reduce Motion** — respect accessibility settings

## Icon States (menu bar)
- 🟢 All on target (>80%)
- 🟡 Behind (50-80%)  
- 🔴 Critical (<50% or error)

## Animations
- Ring fill: spring easing 0.4s
- Popover open: scale + fade (Apple style)
- Sync refresh: spin 1s, then green check 0.5s
- Chat bubbles: slide + fade 0.2s
