---
name: flrd-release-check
description: Pre-release checklist for shipping a Flutter app to a store through FLRD. Use before building a release AAB/APK, uploading to Play Console, or starting a rollout.
---

# FLRD Release Check

## Goal
Catch the failures that only appear in production: wrong signing key,
R8-stripped code, stale declarations, untested release build.

## Steps
1. Confirm which machine holds the release signing key and build there.
   A store-rejected AAB from the wrong key is a known, avoidable failure.
2. Verify version name/code increased and matches what the store expects.
3. Build Release and run that exact build on a real device. Debug passing
   proves nothing about R8, shrinking or startup in production.
4. Check known native-crash signatures and preventive warnings
   (flrd-native-crash-fix), especially ads/analytics SDKs with minify on.
5. Review store declarations affected by recent changes: permissions,
   ads, data safety, trader/account status, target API level.
6. Screenshots and listing text must match the current app, not an older
   build.
7. State the rollout plan and its reversibility before uploading. Pausing
   or halting a rollout is the user's decision; present evidence, do not
   nag after they decide.

## Guardrails
- Never upload, submit or change rollout without explicit approval.
- Never declare a release safe from analyze/tests alone; the release build
  must open on a real device.
- Signing keys and keystore passwords never appear in chat, logs or commits.
