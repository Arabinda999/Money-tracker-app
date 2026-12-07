## What's new in v1.2.0

### Wealth Hub
- New **Assets** hub with 4 tabs: Overview, Holdings, Net Worth, Goals
- Auto-calculated **Net Worth** with preset filters, breakdown charts and trend
- Asset editor for FD, RD, Mutual Funds, Stocks, Gold, Cash, Real Estate and PPF
- 3-step **Goal wizard** with inflation & expected-return math, live SIP preview and linked assets

### Profile
- Rich money profile (nickname, tagline, occupation, city, birthday, contact)
- Photo picker with circular crop and Hero transition from the Home avatar
- Check-in streaks and badges
- Language switcher: **English / हिन्दी / ଓଡ଼ିଆ**

### Calculation library
- New `lib/core/calc/` engine (integer paise, no third-party math deps): FD, RD, PPF, SIP & lumpsum, EMI/PMT, NPER, RATE, CAGR, XIRR, IRR, GST and inflation
- 30 golden unit tests plus full regression suite
- Tappable **"How is this calculated?"** info sheets on every figure

### Bug fixes
1. Gold summary now shows a 22K/24K rate pill and purity chip with rate source and last-updated time
2. Compact single-line home header that survives 200% text scaling
3. Tools row right-edge fade with FAB clearance; FAB auto-hides on scroll down
4. Safe-to-Spend uses an inclusive days-left denominator and shows the full formula
5. Asset/goal/net-worth data survives upgrades via schema v12 migration (v10 -> v11 -> v12)

### Downloads
| File | ABI |
| --- | --- |
| `app-arm64-v8a-release.apk` | arm64-v8a (most modern phones) |
| `app-armeabi-v7a-release.apk` | armeabi-v7a (older 32-bit phones) |
| `app-x86_64-release.apk` | x86_64 (emulators) |
| `app-release.aab` | App Bundle for Play Store |

Install the arm64 APK on a modern phone. The app is fully offline-first: no account, no login, all data stays on the device.

Upgrade notes: installing over v1.1.0 keeps all existing data (lossless migration).