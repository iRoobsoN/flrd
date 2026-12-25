---
name: flrd-run-device
description: Run a Flutter app on a real device through FLRD and observe it live. Use when the user asks to test on the phone, reproduce a device-only bug, or verify a change outside the emulator.
---

# FLRD Run Device

## Goal
Get the app running on the real device and report what the device actually
shows, not what the code should do.

## Steps
1. Run flrd-doctor first. Do not launch into an unauthorized device.
2. Confirm project, device and mode (Debug/Profile/Release) before launching.
   Default to Debug; Release only when the user asks or the bug is
   release-only (R8, signing, performance).
3. Launch through FLRD and wait for the live screen tracking to name the
   current screen. "Build succeeded" is not "app opened".
4. Watch the first seconds of Logcat (flrd-logcat-triage): startup crashes,
   permission denials and silent offline fallbacks hide there.
5. Use hot reload for UI tweaks, hot restart for state/init changes, and a
   full relaunch after native, manifest or dependency changes.
6. End the session cleanly and say what was verified on the device versus
   only compiled.

## Guardrails
- The phone is ground truth. If the user sees something different, their
  screen wins over your log.
- Never leave a debug session running unattended without telling the user.
- Installing over the user's existing app can wipe local data in some
  signing situations; warn before a signing-key change.
