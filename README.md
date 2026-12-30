# HealthBar

![Swift](https://img.shields.io/badge/Swift-6.3-FA7343?logo=swift)
![macOS](https://img.shields.io/badge/macOS-14+-000000?logo=apple)
![License](https://img.shields.io/badge/license-MIT-blue)
![Deps](https://img.shields.io/badge/dependencies-zero-green)

Native macOS menu bar app for your health data — steps, heart rate, sleep.
Pulls straight from the **Google Health API** into your status bar. No servers,
no accounts, no data leaving your Mac.

Zero dependencies. Pure Swift / SwiftUI, plain SwiftPM build. No Xcode needed.

## What it does

- **Daily dashboard** in a menu bar popover: steps, logged activity, resting
  heart rate, sleep, your age from your Google health profile
- **7-day bar charts** for steps and sleep — fixed Monday-to-Sunday grid, today
  highlighted
- **Auto-sync** in the background
- **Refresh** on demand, re-auth from settings if the token expires

An AI coach is planned but not there yet — the menu bar hint says so. 🧠

## Why SwiftPM and no deps

The app runs on a lean loop: build, check data displays correctly, ship.
No Keychain (ad-hoc signing would prompt for passwords), secrets live in a
local JSON file chmod 600'd to just your user. For a personal health widget
that's a reasonable trade.

## Setup

### 1. Google Cloud

1. Create a project at https://console.cloud.google.com
2. Enable **Google Health API** (APIs & Services → Library)
3. Configure the OAuth consent screen (External), add your email as a **Test user**
4. Add scopes on the Data Access page:
   - `googlehealth.activity_and_fitness.readonly`
   - `googlehealth.health_metrics_and_measurements.readonly`
   - `googlehealth.sleep.readonly`
   - `googlehealth.profile.readonly`
5. Create an **OAuth 2.0 Client ID** (Desktop app), keep the Client ID + Secret

### 2. Build & run

```bash
./scripts/build.sh
open build/HealthBar.app
```

### 3. Configure

Open HealthBar → ⚙️ → paste Client ID and Secret → Save → **Connect**.

Google asks for permission in your browser, then the app grabs the token over
a loopback callback and syncs.

## How the data works

Small gotchas worth knowing, since the API doesn't make them obvious:

- Steps for *today* come from `dataPoints:aggregate` with `dailyRollUp` — plain
  `dataPoints` returns minute-level buckets that undercount the real total
- Sleep uses `dataPoints:reconcile` (the daily rollup endpoint 400s on sleep),
  with days computed in 24h windows from midnight
- The 7-day charts always start on Monday, so the week doesn't shift around as
  days go by

## Project layout

```
Sources/HealthBar/
├── AppState.swift      — sync state, caching, refresh
├── ContentView.swift   — dashboard UI: ring, stats, charts
├── SettingsView.swift  — client ID/secret, reconnect
├── StatusBar.swift     — NSStatusItem + popover + hotkey
└── Fitbit/
    ├── HealthAPI.swift — Google Health API v4 client
    ├── OAuth.swift     — loopback OAuth (RFC 8252) + token refresh
    └── Secrets.swift   — local JSON with secrets (chmod 600)
```

## License

MIT