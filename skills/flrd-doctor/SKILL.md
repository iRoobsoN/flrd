---
name: flrd-doctor
description: Diagnose a Flutter development environment through FLRD before building or running an app. Use when the user asks to run on a phone, reports a device/ADB problem, or before any FLRD workflow that touches a device.
---

# FLRD Doctor

## Goal
Prove the environment can build and run, or name the exact human step that
unblocks it. Never guess that a tool is missing from a single failed lookup.

## Steps
1. Run the read-only doctor and parse its versioned JSON
   (`schemaVersion`, `ready`, `tools[]`, `devices[]`, `nextSteps[]`;
   exit 0 = ready, 2 = environment not ready):
   `dart run bin/flrd_read.dart doctor --json` from the FLRD repo
   (`flrd doctor --json` when FLRD is installed/compiled).
   Fall back to the FLRD UI (Android Connection Assistant, Flutter Doctor)
   only when the CLI is unavailable.
2. Check, in order: Flutter SDK version, Java, Android SDK/ADB, connected
   devices, USB debugging authorization, target device state.
3. A tool absent from `PATH` is not proof it is absent from the machine.
   FLRD may know the SDK path even when the shell does not. Report which
   source said what.
4. If the device shows as MTP-only or unauthorized, stop and ask the human
   for the exact step: unlock the phone, accept the RSA/USB debugging
   prompt, or switch USB mode. Do not retry in a loop.
5. Report: ready items, blocked items, and the single next human step.

## Guardrails
- Read-only. This skill installs nothing and changes no settings.
- Never claim a device is ready from the OS listing alone; readiness means
  ADB sees it authorized.
