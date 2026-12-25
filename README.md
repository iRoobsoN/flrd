<div align="center">

# ⚡ FLRD — Flutter Rapid Deployment

**A visual desktop studio and CLI to scaffold, inspect, and evolve Flutter apps — with AI generation that is planned, verified, and reversible.**

[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.x-0175C2?style=for-the-badge&logo=dart&logoColor=white)](https://dart.dev)
[![CI](https://github.com/iRoobsoN/flrd/actions/workflows/ci.yml/badge.svg)](https://github.com/iRoobsoN/flrd/actions/workflows/ci.yml)
[![Release](https://img.shields.io/badge/Release-v0.5.0-blueviolet?style=for-the-badge)](https://github.com/iRoobsoN/flrd/releases/tag/v0.5.0)
[![Download Windows x64](https://img.shields.io/badge/Download-Windows_x64_(.zip)-28a745?style=for-the-badge&logo=windows&logoColor=white)](https://github.com/iRoobsoN/flrd/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg?style=for-the-badge)](LICENSE)

Built by **[Robson David](https://github.com/iRoobsoN)** — FLRD stands for **FL**utter **R**apid **D**eployment (and **FL**utter **R**obson **D**avid).

<p align="center">
  <img src="assets/screenshots/preview.png" alt="FLRD desktop interface" width="100%" />
</p>

[Why FLRD](#why-flrd) • [Highlights](#highlights) • [Quick start](#quick-start) • [Presets](#stack-presets) • [AI studio](#ai-screen-studio-bring-your-own-key) • [Diagnostics](#diagnostics-that-fix-things) • [Status](#project-status) • [Roadmap](#roadmap)

</div>

---

## Why FLRD

`flutter create` gives you a counter app. Turning it into a real project means wiring routing and route guards, auth, state management, theming, folder structure, environment handling, and native Android/iOS permissions before you write a single feature.

FLRD moves those decisions into a visual studio (or a CLI, if you prefer the terminal): pick a stack preset, navigation style, auth layer, permissions, and theme, and FLRD generates a structured Flutter project on top of your locally installed Flutter SDK — so the scaffold follows the SDK version you actually have, instead of a frozen template.

After generation, the same studio keeps working on the project: it maps your routes on an interactive canvas, edits Dart code in place, generates new screens with AI under a plan-verify-rollback flow, and diagnoses the build and device problems that usually eat an afternoon.

## Highlights

- **Visual App Studio** — Interactive route flowchart with pan/zoom canvas, Bézier connectors, route cards showing path, auth-guard status, and native permissions. Click a node to inspect details or edit its Dart code in the embedded editor with syntax highlighting, then save back to disk.
- **6-step project wizard** — Stack preset, navigation shell (bottom tabs, drawer, or adaptive rail), auth layer (Supabase, Firebase, or mock), native permissions, theme with a live contrast checker, and a dependency review step before anything is written.
- **AI screen generation, verified** — Bring your own Gemini API key (default model: `gemini-2.5-flash`). Generation is *Plan-First*: FLRD shows the plan, writes files with backups, runs `flutter analyze` afterwards, and can roll back if verification fails. No key, no fake output — AI features simply stay off.
- **Import existing projects** — Point FLRD at a folder with a `pubspec.yaml` and it statically scans dependencies, `AndroidManifest.xml`, and `Info.plist`, detects screens and state-management approach, and renders the route topology on the studio canvas.
- **Native config without hand-editing** — Permissions, `minSdk`/`targetSdk`, namespace, and iOS plist entries are written by FLRD's parsers (XML/YAML/plist + targeted Dart source analysis) instead of manual edits in fragile native files.
- **Companion CLI** — The same scaffolding from the terminal, interactive or flag-driven (see below).
- **Three languages** — Interface in Português (🇧🇷), English (🇺🇸), and Español (🇪🇸), switchable at runtime without restart.
- **Tested like a tool should be** — 533 test cases across 42 test files, with `flutter analyze` and `flutter test` running in CI on every push, and a Windows release pipeline on GitHub Actions.

## Diagnostics that fix things

Most scaffolding tools stop at generation. FLRD also helps when the project stops building:

- **Flutter Doctor, interpreted** — Runs `flutter doctor -v` plus local toolchain probes and groups results into ready vs. pending, with guided fixes instead of raw log output.
- **Android build diagnostics** — Detects Gradle/compileSdk/Java/CMake problems, stale Gradle daemons, and SDK license issues, and offers one-click patches with revert.
- **Live device tooling** — ADB device discovery and troubleshooting, device screenshots from the studio toolbar, and a non-intrusive indicator of the active phone screen via the Dart VM Service.
- **Embedded terminal** — Multi-tab interactive shells (PowerShell/CMD/system shell) inside the studio, with command history, so fixes can be applied without leaving the app.
- **Package & permission hub** — See current dependencies first, browse pub.dev on demand, and audit native permissions in one place.
- **Firebase hub** — Diagnose a project's Firebase setup, then provision Auth, Firestore, Hosting and more through an ordered plan with risk labels, dry-run deploys and console-guided steps. Billing is never enabled automatically.
- **Community badges** — Sequential member numbers with Founder/Early Builder/Pioneer seniority badges and Bronze-to-Diamond contribution tiers, backed by a free Firebase Spark project over REST (see [community/README.md](community/README.md)). Configured in release builds; inert in dev until `--dart-define` is passed.
- **AI-first agent skills** — FLRD ships [agent skills](skills/README.md) that teach your coding agent to work in FLRD the safe way: verify before claiming, stop at the exact human step, and treat the real device as ground truth.

## Quick start

### Option A — Windows app (easiest)

1. Download `flrd-windows-x64.zip` from the [latest release](https://github.com/iRoobsoN/flrd/releases/latest).
2. Extract it and run `flrd.exe`.

> The desktop app currently ships for **Windows**. Generating and running Flutter projects also requires the [Flutter SDK](https://flutter.dev/docs/get-started/install) installed on your machine — FLRD drives your local SDK rather than bundling one. The latest published release is **v0.5.0**.

### Option B — CLI

```bash
# Interactive wizard
dart run bin/flrd.dart

# Flag-driven scaffolding
dart run bin/flrd.dart create my_saas_app --preset=saas --nav=tabs
dart run bin/flrd.dart create my_corp_app --preset=clean-lite --nav=adaptive --org=com.company
dart run bin/flrd.dart create my_notes_app --preset=offline --permissions=camera,notifications
```

Read-only commands for coding agents (AI-first, versioned JSON, exit codes
0 ok / 1 usage error / 2 environment not ready):

```bash
dart run bin/flrd_read.dart doctor --json
dart run bin/flrd_read.dart project inspect <path> --json
dart run bin/flrd_read.dart firebase plan <path> --json   # plan only, executes nothing
```

### Option C — Run from source

```bash
git clone https://github.com/iRoobsoN/flrd.git
cd flrd
flutter pub get
flutter run -d windows
```

## Stack presets

| Preset | State management | Backend / storage | Routing | Best for |
| --- | --- | --- | --- | --- |
| **SaaS & Indie Hacker** (`saas`) | Riverpod | Supabase auth + database | GoRouter with auth guards | Subscription apps and MVPs |
| **Clean-Lite** (`clean-lite`) | BLoC / Cubit | Dio networking, GetIt DI | Feature-first structure | Larger, longer-lived codebases |
| **Offline-First Utility** (`offline`) | Provider / Riverpod | SQLite + shared preferences | Local-first navigation | Tools that must work without a network |

Every preset includes splash/onboarding/auth screens wired to the chosen auth layer, light/dark theming with persisted preference, and generated tests for the scaffolded structure.

## AI screen studio (bring your own key)

1. Add your Gemini API key in Settings. It is stored locally on your machine; FLRD calls the Gemini API directly with your key.
2. In the studio canvas, choose **Generate screen with AI**, pick a screen type (form, dashboard, list, details, profile), and describe what you need — including where it should be placed in the navigation.
3. FLRD presents a **plan first**: files to create or modify, placement, and dependencies. Nothing is written until you approve.
4. On approval, files are written with timestamped backups, the new screen is injected into the route graph, and `flutter analyze` verifies the result. If verification fails, you can roll back.

The generator is conditioned on the project's own context snapshot — existing routes, design tokens, and state-management rules — so generated screens follow the architecture already in the project instead of drifting from it.

## Architecture

FLRD is a Flutter desktop app (Riverpod for state) organized feature-first: `wizard`, `studio`, `ai`, `generator`, `projects`, `marketplace`, `settings`, `auth`, and `hub`, plus a Dart CLI in `bin/`.

Design choices worth knowing:

- **Host-SDK grounded** — Project creation delegates to your installed `flutter create`, and dependencies are resolved at generation time through the pub.dev API and `flutter pub add`, which keeps scaffolds from rotting as Flutter evolves.
- **Parsers, not string templates, for native files** — Android/iOS configuration is mutated through XML/YAML/plist parsing and targeted source analysis, with backups before writes.
- **Verification over generation** — AI output is treated as untrusted until `flutter analyze` passes; backups and rollback are part of the write path, not an afterthought.

Full details in [ARCHITECTURE.md](ARCHITECTURE.md).

## Project status

FLRD is an actively developed open-source project, and this README separates what works today from what is still experimental:

| Area | Status |
| --- | --- |
| Project wizard, presets, and CLI | ✅ Available |
| Visual studio, route flowchart, embedded editor | ✅ Available |
| AI screen generation (BYOK Gemini, Plan-First + verify + rollback) | ✅ Available |
| Project import / route topology | ✅ Available |
| Doctor, Android/ADB diagnostics, embedded terminal | ✅ Available |
| Windows releases via GitHub Actions | ✅ Available |
| Templates marketplace (catalog, submission, guardian checks) | 🧪 Experimental — checkout is simulated; no real payments or creator payouts yet |
| Subscription plans (Starter / Studio Pro) | 🧪 Experimental — Stripe checkout is in test mode; nothing is charged |
| macOS / Linux desktop builds | 🔜 Planned — currently Windows only |

## Roadmap

- [ ] Cut a release with the current studio/diagnostics work and refresh the changelog
- [ ] macOS and Linux desktop builds
- [ ] Marketplace payments and creator payouts for real (Stripe Connect)
- [ ] Subscription billing out of test mode, with entitlement checks in the app
- [ ] Community template bricks / plugin creator
- [ ] Deeper static analysis of Dart sources

## Contributing

Issues and pull requests are welcome. If you try FLRD on a real project, a report of what worked and what broke is the most valuable contribution there is. See [CONTRIBUTING.md](CONTRIBUTING.md) for setup and guidelines, and [CHANGELOG.md](CHANGELOG.md) for release history.

## Support the project

If FLRD saves you setup time, you can support development via PayPal or Pix (`robson.dv14@gmail.com`). Starring the repo and sharing it with other Flutter developers helps just as much.

## License

Distributed under the MIT License. See [LICENSE](LICENSE).

---

Crafted by **[Robson David](https://github.com/iRoobsoN)** — building tools for Flutter developers.
