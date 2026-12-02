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

## Build

Runs on GitHub Actions: `gh workflow run build-2xray.yml -R Kup1ng/2xray --ref main`, or push to `main`.
The `2xray-windows-x64` artifact holds the installer (`.exe`) and a portable `.zip`.
