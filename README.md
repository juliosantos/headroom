<div align="center">

<img src="docs/icon.png" width="128" alt="Headroom icon">

# Headroom

**A tiny macOS menu bar app that tracks 5-hour and 7-day usage across Claude Code, Codex, and Antigravity - and tells you which subscription to spend next.**

![macOS 13+](https://img.shields.io/badge/macOS-13%2B-111?style=for-the-badge&logo=apple)
![Swift 6](https://img.shields.io/badge/Swift-6-f05138?style=for-the-badge&logo=swift&logoColor=white)
![Zero Dependencies](https://img.shields.io/badge/deps-0-2ea44f?style=for-the-badge)

<img src="docs/screenshot.png" width="360" alt="Headroom panel showing subscription quotas, reset countdowns, and model speeds using demo data">

</div>

## Why

Usage monitors usually do one of two annoying things: jam wide segmented progress bars into the menu bar until they clip behind the notch, or open a tall stack of horizontal bars for one account at a time.

```
 other monitors                              Headroom
 ──────────────                              ────────
 menu bar: 5h ■■■■■■■□□□ 69% · 2h (clips)    menu bar: 3 usage rings with provider logos
 popup:    one account, giant progress bars  panel:    all seats aligned in one matrix
 math:     raw % only                        math:     projected waste-at-reset score
 auth:     Keychain nags / cookie scraping   auth:     local caches + zero-token CLI reads
```

Headroom scores each subscription by how much of its 7-day window will go unused at reset (`free% - dailyPace * daysLeft`), gated by its 5-hour window. The seat with the most to lose wins, so an expiring plan gets spent and a freshly reset plan is spared.

## What you get

| | |
|---|---|
| **Compact matrix** | Aligned `SUBSCRIPTION`, `5-HOUR`, `7-DAY`, and `HEADROOM` columns with thin ring gauges (`% used`) and reset countdowns. A 5-hour window that hasn't started shows `0%` and *not started*. |
| **Always-on menu bar modes** | Pick **Vendor Rings** (default, 24 pt tall with provider logos), **2x2 Micro Rings** (16 pt single-icon footprint), **Single Concentric** (Wi-Fi width), or **Ring + Best %**, in semantic colors (green/blue/amber/red) or macOS monochrome template. |
| **Multi-account discovery** | Auto-discovers `~/.claude` and `~/.claude-*` profiles, `~/.codex`, and `agy` / `~/.agy-*` profiles. |
| **Zero Keychain prompts** | Reads passive local caches first (`~/.cache/claude/statusline/*.json`, `~/.codex/sessions/**/*.jsonl`, `~/.cache/claude/agy*-quota.tsv`) and falls back to zero-token CLI reads (`claude -p /usage`, `codex app-server`, `agy -p /quota`) when stale, right after a limit resets, or on `⌘R`. |
| **Model speed (optional)** | When [`search-sessions`](https://github.com/STRML/search-sessions) is installed, shows per-model decode rate (`t/s`), `vs prev` delta, TTFT, and 14-day sparklines below the quota matrix. Expands to all models with sorting and per-day drill-downs on click. |
| **Click or press Return to copy** | Clicking a subscription row or pressing Return on a focused row copies its launch command to the clipboard. |
| **Keyboard** | `↑` / `↓` move between seats, `Return` copies the focused seat, `⌘R` refreshes live, `Esc` closes. |

## Model speed (optional, via `search-sessions`)

If [`search-sessions`](https://github.com/STRML/search-sessions) is in `~/.cargo/bin`, `~/.local/bin`, `/opt/homebrew/bin`, or `/usr/local/bin`, Headroom adds a **Model Speed** section under the quota matrix. When `search-sessions` is not installed (or has no speed samples), nothing changes.

| Behavior | Detail |
|---|---|
| Default view | Picks the top 6 models by step count and orders them fastest-first so low-sample outliers do not crowd out your daily drivers. |
| Expand & drill-down | Click `All N ▾` to see every model sorted by `Speed`, `Steps`, `Model`, or `TTFT`. Click any row for its last 7 active days (`R²` / `exact`, E2E ≥2k, TTFT, steps) and context-length TTFT buckets. |
| Refresh cadence | Paints cached telemetry via `search-sessions speed --no-sync --json` (~100 ms), then runs an incremental scan in the background on a 5-minute TTL (or on `⌘R`) without blocking quota reads. |

## Config: subscriptions and policy (optional)

Headroom auto-discovers `~/.claude*`, `~/.codex`, and `agy`/`~/.agy-*` out of the box. You can add, hide, or remove subscriptions right inside **Settings → Subscriptions**, or edit `~/.config/headroom/config.json` directly:

```json
{
  "autoDiscover": true,
  "disabled": ["agy-claude"],
  "subscriptions": [
    {
      "id": "claude-work",
      "vendor": "claude",
      "configDir": "~/.claude-work",
      "subtitle": "Work"
    },
    {
      "id": "codex-work",
      "vendor": "codex",
      "configDir": "~/.codex-work",
      "subtitle": "Work Pro"
    }
  ],
  "dailyPacePct": 14,
  "floorPct": 5,
  "staleAfterSeconds": 600,
  "vendorBonus": {
    "antigravity": 15
  },
  "seats": {
    "claude": {
      "subtitle": "Personal",
      "deferWhileUsable": "claude-pro"
    },
    "claude-team": {
      "subtitle": "Team · 80% res",
      "weight": 0.5,
      "weeklyReservePct": 80
    }
  }
}
```

- `autoDiscover`: set to `false` to track only the explicit `subscriptions` list.
- `disabled`: seat IDs to hide and skip live CLI refreshes for.
- `subscriptions`: add custom Claude (`CLAUDE_CONFIG_DIR`), Codex (`CODEX_HOME`), or Antigravity profiles (optional `label`, `subtitle`, `configDir`, `binary`, `command`, `enabled`).
- `weeklyReservePct`: keeps at least that much of a seat's 7-day window open (useful for shared team accounts) and scores only the spendable slice above it.
- `deferWhileUsable`: holds a seat back while another seat still has headroom.
- `weight`: scales a seat's score (e.g. `0.5` for a shared plan).
- `vendorBonus`: adds a preference offset to unthrottled primary seats of a vendor.

## Phone dashboard (optional)

Set `exportDirectory` in `~/.config/headroom/config.json` and Headroom writes `usage.json` there after every refresh:

```json
{ "exportDirectory": "~/headroom-web" }
```

Copy the contents of [`web/`](web) into the same directory and serve it, for example on a Tailscale network with `tailscale serve`. The page shows each subscription's 5-hour and weekly quota with both the countdown and the local reset time, follows light and dark mode, and can be added to an iPhone Home Screen. It polls `usage.json` every minute and warns when the numbers are more than 20 minutes old.

On a static host, **Refresh** reloads the latest export. To let the button request fresh quotas from the providers, run the included server as the same macOS user running Headroom, with the export directory as its argument.

```bash
python3 scripts/serve-dashboard.py ~/headroom-web
```

The server listens on `127.0.0.1:51646`. Point a private reverse proxy such as Tailscale Serve at that address. Keep access limited to trusted devices. Anyone with access can read your usage and request a live check once every 30 seconds. Headroom runs the check in the logged-in Mac session. The page keeps the last snapshot visible if the check times out. Automatic polling only reads the export.

`scripts/make-web-icons.swift` regenerates the Home Screen icons.

## Read usage from another Mac (optional)

A Mac without signed-in CLIs can show the usage of one that has them. Set up the phone dashboard above on the signed-in Mac, then put its address in `~/.config/headroom/config.json` on the other one:

```json
{ "remoteURL": "https://mac-mini.example.ts.net" }
```

Headroom then reads only that export and never runs local CLIs. **Refresh** asks the other Mac for a live check when it runs `serve-dashboard.py`. While that Mac is unreachable, the last export stays visible with its real age. Scores use the policy in the local config.

## Build from source

Runs on macOS 13+ on Apple silicon and Intel. Building requires Xcode 16+ (Swift 6).

For an older Intel Mac that cannot run Xcode 16, run `UNIVERSAL=1 scripts/bundle.sh` on another Mac and copy `build/Headroom.app` over.

```bash
swift test                                        # unit tests for parsers, scorer, and panel model
scripts/install.sh                                # build, sign, and install to ~/Applications/Headroom.app
Headroom.app/Contents/MacOS/Headroom --demo --open-panel   # fake multi-account data for previews
scripts/release.sh 0.1.0                          # universal build, Developer ID signing, notarized zip
```

## License

MIT
