---
name: flrd-packages-permissions
description: Add or remove Flutter dependencies and native permissions through FLRD's Packages & Permissions hub. Use when a feature needs a package, a permission, or a native config change.
---

# FLRD Packages & Permissions

## Goal
Change dependencies and permissions without corrupting project files or
surprising the user with native side effects.

## Steps
1. Inspect current state first: pubspec dependencies, AndroidManifest,
   Info.plist, and what FLRD's hub already shows.
2. Prefer the smallest change: add only the missing package, pin versions
   the project constraints allow, and say when a newer major exists.
3. Show the diff to pubspec/manifest/plist before applying when the change
   is not trivially reversible.
4. Permissions are user-facing promises: name what the app will ask the
   user for, on which platform, and what breaks if they refuse.
5. After any dependency or manifest change: `flutter pub get`, analyze,
   and a full relaunch on device. Hot reload does not validate native
   changes.
6. Removing a package means removing its imports, config and permissions,
   or explicitly listing what was left behind and why.

## Guardrails
- Never edit generated files by hand to make a dependency "work".
- A package that pulls ads, analytics or tracking SDKs changes store
  declarations; flag it before adding.
- Keep the project's existing version style; do not mass-upgrade in the
  middle of a feature.
