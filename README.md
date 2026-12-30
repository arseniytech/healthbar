# PulseBar

Native macOS menu bar app + AI health coach for Google Health / Fitbit.

Zero dependencies. Swift / SwiftUI. Builds with SwiftPM.

<img src="https://raw.githubusercontent.com/arseniytech/pulsebar/main/screenshot.png" width="400">

## What it does

- Shows your **daily steps**, active minutes, resting heart rate, sleep in a
  clean dashboard popover
- **7-day bar chart** of steps (aggregated via Google Health API `dailyRollUp`)
- **AI coach** — asks your tracker questions or gets a daily tip. Uses any
  OpenAI-compatible API (Gemini, DeepSeek, Ollama…). API key stays on your Mac
- **Auto-sync** in background every 10 minutes
- **Profile awareness** — knows your age, weight, body fat from Google Health
  and personalises coach responses

## Setup

### 1. Google Health API

1. Create a project at https://console.cloud.google.com
2. Enable **Google Health API** in APIs & Services → Library
3. Set up OAuth consent screen (External) and add your email as a **Test user**
4. Add these scopes on the Data Access page:
   - `googlehealth.activity_and_fitness.readonly`
   - `googlehealth.health_metrics_and_measurements.readonly`
   - `googlehealth.sleep.readonly`
   - `googlehealth.profile.readonly`
5. Create an **OAuth 2.0 Client ID** (type: Desktop app) — note the Client ID
   and Client Secret

### 2. LLM API key (optional)

For the AI coach:
- **Gemini** (free): https://aistudio.google.com/apikey → Create key
- **DeepSeek**: https://platform.deepseek.com → API Keys (paid, ~$1.4 min)
- **Ollama** (local/offline): run `ollama run qwen2.5`

### 3. Build & run

```bash
swift build
# Run:
.open build/PulseBar.app

# Or build .app bundle:
chmod +x scripts/build.sh && ./scripts/build.sh
open build/PulseBar.app
```

### 4. Configure

Open PulseBar → click the ⚙️ icon:
- Paste your **Client ID** and **Client Secret**
- Paste your **API key** (if using the coach)
- Click **Save**

Then click **Connect** → Google will ask for permissions in a browser.

## Architecture

```
PulseBar.app
├── AppKit NSStatusItem (menu bar icon)
├── SwiftUI NSPopover (dashboard)
│   ├── Progress ring (steps vs goal)
│   ├── Stat cards (active, HR, sleep)
│   ├── 7-day steps chart
│   ├── AI coach tip
│   └── Chat with coach
├── HealthAPI (Google Health API v4 client)
├── Coach (OpenAI-compatible LLM client)
└── Secrets (local JSON file, chmod 600)
```

No Keychain (ad-hoc code signing would trigger password prompts).
No Xcode — pure SwiftPM build.

## License

MIT
