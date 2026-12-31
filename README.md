<div align="center">

# ⚡ FLRD — Flutter Rapid Deployment

**A visual desktop studio and AI-first toolkit to scaffold, inspect, diagnose, and evolve Flutter apps — with planned, verified, and reversible changes.**

[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.x-0175C2?style=for-the-badge&logo=dart&logoColor=white)](https://dart.dev)
[![CI](https://github.com/iRoobsoN/flrd/actions/workflows/ci.yml/badge.svg)](https://github.com/iRoobsoN/flrd/actions/workflows/ci.yml)
[![Release](https://img.shields.io/badge/Release-v0.5.1-blueviolet?style=for-the-badge)](https://github.com/iRoobsoN/flrd/releases/tag/v0.5.1)
[![Download Windows x64](https://img.shields.io/badge/Download-Windows_x64_(.zip)-28a745?style=for-the-badge&logo=windows&logoColor=white)](https://github.com/iRoobsoN/flrd/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg?style=for-the-badge)](LICENSE)

Built by **[Robson David](https://github.com/iRoobsoN)** — FLRD stands for **FL**utter **R**apid **D**eployment (and **FL**utter **R**obson **D**avid).

<p align="center">
  <img src="assets/screenshots/preview.png" alt="FLRD desktop interface" width="100%" />
</p>

[Why FLRD](#why-flrd) • [Highlights](#highlights) • [Diagnostics & Tooling](#diagnostics-that-fix-things) • [Quick Start](#quick-start) • [Presets](#stack-presets) • [AI Studio](#ai-screen-studio-bring-your-own-key) • [Community](#optional-community--public-web-profile) • [Status](#project-status) • [Roadmap](#roadmap)

</div>

---

## Why FLRD

`flutter create` gives you a counter app. Turning it into a real project means wiring routing and auth guards, state management, theming, folder structure, environment handling, Firebase setup, and native Android/iOS permissions before you write a single feature.

FLRD moves those decisions into a visual desktop studio: pick a stack preset, navigation style, auth layer, native permissions, and theme, and FLRD scaffolds a structured Flutter project on top of your **locally installed Flutter SDK** — so the project follows the SDK version you actually have instead of a frozen template.

After generation, the same studio stays useful on real projects: it maps your routes on an interactive canvas, edits Dart code in place, generates new screens with AI under a plan-verify-rollback flow, guides Firebase provisioning, diagnoses build and release-only native crashes, and exposes a read-only JSON CLI plus official skills so your coding agent can work inside FLRD safely.

## Highlights

- **Visual App Studio** — Interactive pan/zoom route flowchart with Bézier connectors, route cards showing path, auth-guard status, and native permissions, a Screen Materials builder, and an embedded Dart code viewer/editor with syntax highlighting that saves directly to disk.
- **6-step project wizard & 4 presets** — Pick from `saas`, `clean-lite`, `offline`, or `boutique-service` (whitelabel Boutique Service OS with niche packs), choose a navigation shell (bottom tabs, drawer, or adaptive rail), auth layer (Supabase, Firebase, or mock), native permissions, theme with a live WCAG contrast checker, and review dependencies before anything is written.
- **Plan-First AI screen & widget studio (BYOK)** — Bring your own Gemini API key (default model: `gemini-2.5-flash`), stored in your **OS credential vault** (Windows Credential Manager/DPAPI via `flutter_secure_storage`, never plaintext JSON). Generation is *Plan-First*: FLRD shows the plan, writes files with timestamped backups, verifies with `flutter analyze`, and rolls back on failure. No key, no fake output — AI stays off cleanly.
- **Import existing projects** — Point FLRD at any folder with a `pubspec.yaml` and it statically scans dependencies, `AndroidManifest.xml`, and `Info.plist`, detects screens and state management, and renders the route topology on the canvas.
- **Native config without hand-editing** — Permissions, `minSdk`/`targetSdk`, namespace, and iOS `Info.plist` entries are updated via structured XML/YAML/plist parsers and targeted Dart analysis with backups before writes.
- **Strict 3-language isolation** — Full interface in Português (🇧🇷), English (🇺🇸), and Español (🇪🇸), switchable live at runtime without restart (including live re-localization of cached FLRD Doctor reports) and guarded in CI by [`test/localization_guard_test.dart`](test/localization_guard_test.dart).
- **Optional community identity & public web profile** — Sequential, unforgeable member numbers (`#1` Founder, `#2–99` reserved Honorary Founders, `#100–1,000` Early Builder, `#1,001–10,000` Pioneer), Bronze-to-Diamond contribution tiers, Ups, and a standalone public web profile page (`community/hosting/index.html`, live at `flrd-community.web.app/u/{number}` with PT/EN/ES switcher). **100% optional** — FLRD works completely without an account.
- **Hardened & tested** — **650 test cases across 56 test files**, with `dart format` verification, `flutter analyze`, and `flutter test` enforced in CI on every push, OS credential vault storage for secrets, and automated Windows x64 releases with bundled VC++ runtime DLLs and zip SHA256.

## Diagnostics that fix things

Most scaffolding tools stop at generation. FLRD is built for the real day-to-day issues that block builds and store releases:

- **FLRD Doctor (interpreted & live-localized)** — Runs `flutter doctor -v` plus extended local PC toolchain probes and groups results into ready vs. pending with guided fixes in PT/EN/ES instead of raw log walls.
- **Error Explainer** — A local pattern classifier turns build and runtime failures into plain-language cards (error type, location, likely cause, how to fix, and suggested command). Gemini BYOK is only an optional fallback for unknown errors.
- **Warning Hunter** — Detects analyzer and log warnings, explains them, and generates reviewable real diffs before applying — never `// ignore:` suppression. Unsafe fixes stay explain-only.
- **Native Crash Detector & ProGuard auto-fix** — Recognizes release-only native Android crashes (such as R8 stripping constructors required by WorkManager/Room), explains them clearly, offers confirmation-gated `proguard-rules.pro` keep-rule fixes, and surfaces a preventive AdMob + minify warning banner.
- **Debug / Profile / Release run modes & filtered Logcat** — Launch directly on a physical Android device or emulator in Debug, Profile, or Release mode, inspect package-filtered ADB Logcat, view live grouped log summaries (filtering non-actionable Android noise), capture device screenshots from the toolbar, and track the active phone screen via the Dart VM Service.
- **Android build diagnostics** — Detects Gradle/`compileSdk`/Java/CMake mismatches, stale Gradle daemons, and unaccepted SDK licenses, with one-click patches and revert.
- **Multi-tab embedded terminal** — Interactive shells (PowerShell/CMD/system shell) inside the studio with log search (`Ctrl+F`), clear (`Ctrl+L`), smart scroll, severity colors, command history, and one-click *Explain error* / *Hunt warnings*.
- **Packages & permissions hub** — Shows installed dependencies first, searches `pub.dev` on demand, and edits Android/iOS native permissions in one place.
- **Firebase Hub** — Diagnoses a project's Firebase setup (packages, placeholder vs. real config, `firebase.json`, rules, `applicationId`), detects local CLIs, and builds an ordered, idempotent provisioning plan (Auth, Firestore, Storage, Hosting, Functions, Messaging) with risk badges, confirmation gates, dry-run deploys by default, and console-guided steps. Billing is never enabled automatically.
- **AI-first agent skills** — Ships 10 agent-agnostic skills in [`skills/`](skills/README.md) (`flrd-doctor`, `flrd-run-device`, `flrd-logcat-triage`, `flrd-native-crash-fix`, `flrd-analyze-and-test`, `flrd-packages-permissions`, `flrd-routes-map`, `flrd-firebase-provision`, `flrd-release-check`, `flrd-scaffold-screen`) teaching coding agents to verify before claiming, stop at human steps, and treat the real device as ground truth.

## Quick start

### Option A — Windows desktop app (easiest)

1. Download `flrd-windows-x64.zip` from the [latest release](https://github.com/iRoobsoN/flrd/releases/latest) (SHA256 checksum included in the release notes; VC++ runtime DLLs are bundled).
2. Extract it and run `flrd.exe`.

> The desktop binary currently ships for **Windows x64**. Creating and running Flutter projects requires the [Flutter SDK](https://flutter.dev/docs/get-started/install) installed locally — FLRD drives your host SDK rather than bundling one.

### Option B — Agent CLI (read-only JSON)

Scaffolding from the terminal is not available yet: the `create` command still depends on Flutter UI imports and does not run under pure Dart. Use the desktop app's wizard to scaffold projects.

What runs under pure Dart today is the **AI-first read-only CLI** (`schemaVersion: 1` JSON output, zero secrets leaked, exit codes `0` ok / `1` usage error / `2` environment not ready):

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

| Preset | State management | Backend / storage | Routing & structure | Best for |
| --- | --- | --- | --- | --- |
| **SaaS / Indie Hacker** (`saas`) | Riverpod | Supabase auth + database | GoRouter with auth guards | Cloud-connected MVPs and member apps |
| **Clean-Lite Scalable** (`clean-lite`) | BLoC / Cubit | Dio networking, GetIt DI | Feature-first layered structure | Teams and apps consuming their own REST API |
| **Offline-First Utility** (`offline`) | Provider | SQLite (`sqflite`) + `shared_preferences` | Local-first navigation | Fast utilities that must work with zero connectivity |
| **Boutique Service OS** (`boutique-service`) | Modular whitelabel OS | Offline cache + Cloud Firestore realtime | 6 screens + 9 modals + public `/#/agendar` flow | Service businesses (clinics, salons, barbershops, pet shops, studios) |

Every preset configures light/dark theming with persisted preferences, native permissions, and generated structure tests.

## AI screen studio (bring your own key)

1. Add your Gemini API key in **Settings**. It is saved in your operating system's secure credential vault (`flutter_secure_storage`; any legacy plaintext files under `~/.flrd/` are automatically migrated and scrubbed). FLRD calls the Gemini API directly with your key.
2. In the studio canvas, open **Generate screen with AI**, choose a screen type (form, dashboard, list, details, profile), and describe what you need and where it belongs in navigation.
3. FLRD presents a **plan first**: files to create or modify, route placement, and dependencies. Nothing is written until you approve.
4. On approval, files are written with timestamped backups, the new screen is injected into the route graph, and `flutter analyze` verifies the result. If verification fails, you can roll back immediately.

Prompts are conditioned on the project's own context snapshot — existing routes, design tokens, and state-management conventions — so generated code matches your architecture instead of drifting from it.

## Optional community & public web profile

FLRD includes an **optional** community layer backed by a free Firebase Spark project (`flrd-community`) over REST — no Firestore client SDK and no Cloud Functions:

- **100% optional** — Core FLRD features are never gated behind sign-in. Dev builds run inert (mock mode) unless `--dart-define=FLRD_FIREBASE_PROJECT_ID=flrd-community --dart-define=FIREBASE_API_KEY=<key>` is supplied.
- **Unforgeable sequential IDs & badges** — `#1` Founder, `#2–99` reserved admin-granted Honorary Founders, `#100–1,000` Early Builder, `#1,001–10,000` Pioneer, plus Bronze → Diamond contribution tiers and one-per-member Ups.
- **Standalone public web profile** — [`community/hosting/index.html`](community/hosting/index.html) serves member cards at `/u/{number}` (with tier-adaptive metallic accents, custom SVG emblems, contribution progress bar, editable GitHub/site/projects links, and a live PT/EN/ES language switcher). No login is needed to view a profile.

See [`community/README.md`](community/README.md) for backend details, Firestore security rules, and manual deployment instructions.

## Architecture

FLRD is a Flutter desktop app (Riverpod for state) organized feature-first: `wizard`, `studio`, `ai`, `generator`, `projects`, `marketplace`, `settings`, `auth`, `community`, and `hub`, alongside a pure-Dart agent CLI (`bin/flrd_read.dart` / `lib/cli/`), agent skills (`skills/`), and static community web hosting (`community/hosting/`).

Key engineering choices:

- **Host-SDK grounded** — Project creation delegates to your local `flutter create`, and dependencies resolve live via `pub.dev` and `flutter pub add`, preventing scaffolds from rotting as Flutter evolves.
- **Parsers over blind string templates** — Native Android/iOS/pubspec files are mutated via structured XML/YAML/plist parsers and targeted Dart analysis, always with backups before writes.
- **Verification & honesty first** — AI output is untrusted until `flutter analyze` passes; mutating Firebase/ProGuard actions require explicit confirmation; and the UI never fabricates plans, prices, or simulated checkouts.

See [`ARCHITECTURE.md`](ARCHITECTURE.md) for system design and [`SECURITY.md`](SECURITY.md) for security policy.

## Project status

FLRD is free, open-source, and actively developed. This table separates what works today from what is experimental or planned:

| Area | Status |
| --- | --- |
| Project wizard & 4 presets (`saas`, `clean-lite`, `offline`, `boutique-service`) | ✅ Available |
| Visual App Studio, route canvas, Screen Materials, embedded code editor | ✅ Available |
| AI screen & widget generation (BYOK Gemini, OS credential vault, Plan-First + verify + rollback) | ✅ Available |
| Project import & static route topology analysis | ✅ Available |
| Diagnostics (FLRD Doctor, Error Explainer, Warning Hunter, Native Crash + ProGuard fix, Logcat & Run Modes, embedded terminal) | ✅ Available |
| Agent CLI (read-only JSON via `bin/flrd_read.dart`) & 10 Agent Skills (`skills/`) | ✅ Available |
| Strict PT-BR / EN-US / ES localization (CI-guarded) | ✅ Available |
| Windows x64 releases via GitHub Actions (with VC++ DLLs & SHA256) | ✅ Available |
| Optional community identity & public web profile (`/u/{number}`) | ✅ Available — email/password working; Google/GitHub desktop OAuth coming soon |
| Firebase Hub (diagnosis, ordered provisioning plan, dry-run deploys) | 🧪 Experimental — confirmation-gated; billing is never enabled automatically |
| Official Templates Marketplace (6 starter kits) | 🔜 Preview — visible as Coming soon; no checkout or pricing yet |
| Paid plans / Subscriptions | ➖ Not launched — FLRD is free & open-source; paid plans do not exist yet |
| Terminal `create` scaffolding (pure-Dart CLI) | 🔜 Planned — decouple generator from Flutter UI imports; use Desktop wizard today |
| macOS / Linux desktop builds | 🔜 Planned — currently Windows x64 only |

## Roadmap

- [ ] Desktop OAuth sign-in (Google / GitHub) for optional community accounts
- [ ] Decouple `bin/flrd.dart create` from Flutter UI imports for standalone pure-Dart CLI scaffolding
- [ ] Opt-in mutating agent CLI commands with dry-run previews and confirmation gates
- [ ] macOS and Linux desktop builds
- [ ] Official starter templates store release (direct checkout, zero fake theater)
- [ ] Deeper AST-level static analysis and refactoring helpers for Dart sources

## Contributing

Issues and pull requests are welcome. Trying FLRD on a real Flutter project and reporting what worked or broke is the most valuable contribution you can make. See [`CONTRIBUTING.md`](CONTRIBUTING.md), [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md), and [`CHANGELOG.md`](CHANGELOG.md).

## Support the project

If FLRD saves you setup or debugging time, you can support development via PayPal or Pix (`robson.dv14@gmail.com`). Starring the repository and sharing it with other Flutter developers helps just as much.

## License

Distributed under the MIT License. See [`LICENSE`](LICENSE).

---

Crafted by **[Robson David](https://github.com/iRoobsoN)** — building tools for Flutter developers.
