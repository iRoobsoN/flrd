---
name: flrd-logcat-triage
description: Triage Android Logcat through FLRD, filtered by app package. Use when an app crashes, misbehaves on a real device, or the user asks why something failed on the phone.
---

# FLRD Logcat Triage

## Goal
Turn raw device logs into an evidenced diagnosis: what failed, where, and
whether it is fatal, expected, or noise.

## Steps
1. Confirm the app package id from the project, not from memory.
2. Capture Logcat filtered by that package (FLRD Logcat view, or
   `flrd logcat --package <id> --json` when available).
3. Group repeated lines; count occurrences instead of pasting the flood.
4. Separate: fatal crash, handled error, permission denial, framework noise,
   and build-tool warnings. A warning is not a crash.
5. For each real error, quote the decisive line, name the likely cause, and
   mark confidence. If the cause is unknown, say so; never invent a fix.
6. Check known native-crash signatures (see flrd-native-crash-fix) before
   proposing manual changes.

## Guardrails
- The phone is ground truth. A clean log does not prove the app works, and a
  log line does not prove a feature reached the user.
- Redact tokens, API keys and personal data from anything you quote.
- Diagnosis is read-only; applying a fix is a separate, confirmed step.
