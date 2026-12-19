# 2xray

2xray is a fork of [OneXray](https://github.com/YuanDevTeam/OneXray) v26.11.7 with a more capable Smart routing mode, aimed at Windows TUN (VPN) use.

## What's new

- **Default route (Smart routing):**
  - **All**: everything goes through the proxy; your rules add Direct/Block exceptions (the original behaviour).
  - **None**: everything goes direct; only your **Proxy** rules use the VPN, and **Block** rules are dropped. Unmatched DNS also resolves directly.
- **My rules**: an ordered list of rules, checked before every built-in Smart option. Each rule has its own action: **Proxy**, **Direct** or **Block**.
  - **App** (Windows): choose installed programs (Start menu, desktop and running apps), browse for an `.exe`, or type a process name such as `chrome.exe`. Uses Xray-core `process` matching.
  - **Domain**: `example.com` matches the domain and its subdomains. `full:`, `keyword:`, `regexp:`, `geosite:` and `ext:` are passed through unchanged.
  - **IP / CIDR**: `1.1.1.1`, `10.0.0.0/8`, `2001:db8::/32`, `geoip:ir`.
  - **Country**: region code (`IR`, `CN`, …), expanded to the installed geosite/geoip categories.
- No 3-item limits: user rules, custom routing profiles and Raw configurations are unlimited.

## Separate from OneXray

On Windows, 2xray and the original OneXray can be installed side by side:

| | 2xray | OneXray |
| --- | --- | --- |
| Program | `2xray.exe`, `2xrayCore.exe` | `OneXray.exe`, `OneXrayCore.exe` |
| Installer ID | its own | `835d7bbd-…` |
| Network adapter | `2xrayTun` | `OneXrayTun` |
| Settings | `%APPDATA%\YuanDevLLC\2xray` | `%APPDATA%\YuanDevLLC\OneXray` |
| Updates | [2xray releases](https://github.com/Kup1ng/2xray/releases) | OneXray / Microsoft Store / winget |

Connect only one of them at a time. `onexray://` links stay with OneXray; paste them into 2xray to import.

Builds before this change used OneXray's installer ID and folder. Uninstall that copy ("OneXray 26.11.7" in Windows settings) before installing a newer 2xray; settings are kept.

## Build

Runs on GitHub Actions: `gh workflow run build-2xray.yml -R Kup1ng/2xray --ref main`, or push to `main`.
The `2xray-windows-x64` artifact holds the installer (`.exe`) and a portable `.zip`. The same run installs it beside the latest OneXray ([check](build_scripts/verify_windows_identity.ps1)).
