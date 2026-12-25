---
name: flrd-native-crash-fix
description: Diagnose and fix known native/Android startup crashes through FLRD's crash detector. Use when an app closes on opening, especially in release builds, or Logcat shows a native stack trace.
---

# FLRD Native Crash Fix

## Goal
Match the crash to a known signature, explain it in plain language, and
apply only the proven fix, with confirmation.

## Steps
1. Capture the crash from Logcat on a real device (flrd-logcat-triage).
   A release-only crash must be reproduced in Release mode.
2. Check FLRD's crash signature catalog first. Known example: R8 strict
   full mode stripping a Room/WorkManager `*_Impl` constructor, which kills
   the app on startup while Debug works fine.
3. Explain: what broke, why Debug hid it, and what the fix changes.
4. Apply fix only after user confirmation. Fixes are idempotent: running
   twice must not duplicate keep rules or config.
5. Rebuild in Release, reinstall on the device, and prove the app opens.
   Analyze and tests alone do not close a native crash.
6. If no signature matches, say the cause is unknown and hand over the
   evidence. Never invent an auto-fix.

## Guardrails
- Preventive banners (e.g. ads SDK + minify without keep rules) are
  warnings, not proof of a crash. Present them as such.
- A fix that changes shrinking/obfuscation affects the whole release;
  show the exact diff before applying.
