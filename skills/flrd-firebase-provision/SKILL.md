---
name: flrd-firebase-provision
description: Provision Firebase for a Flutter app through FLRD with a reviewed plan. Use when the user wants to add Firebase services (Auth, Firestore, Hosting, Storage, Functions, Messaging) or a custom domain.
status: experimental
---

# FLRD Firebase Provision

> Experimental until the FLRD Firebase tab is visually validated on Windows.

## Goal
Connect a Flutter app to a real Firebase project without surprise billing,
leaked secrets, or rules that only look secure.

## Steps
1. Diagnose locally first: Firebase packages, `firebase_options.dart`
   (placeholder vs real), `firebase.json`, `.firebaserc`,
   `google-services.json`, rules files, Android applicationId.
   Placeholder config means the app runs offline; say so plainly.
2. Build an ordered plan where every step is labelled: read-only, local
   file change, cloud change, console-guided, or deploy. Mark steps that
   require the Blaze plan.
3. Default scope is free: Auth + Firestore + Hosting. Functions and anything
   that needs billing are opt-in, never automatic.
4. Show the plan and exact commands. Execute only confirmed steps, one at a
   time, stopping at the first error. Deploys start as dry-run.
5. Console-guided steps (enabling auth providers, custom domain DNS/SSL,
   Blaze upgrade) are handed to the human with exact instructions; never
   pretend the CLI did them.
6. After provisioning, verify on a real device and report what actually
   flowed. A `PERMISSION_DENIED` from Firestore rules is a finding, not a
   failure to hide: check whether the rules depend on custom claims that
   nothing in the free scope can create.

## Guardrails
- Never enable billing, never deploy, and never create cloud resources
  without explicit approval for that step.
- Never overwrite existing rules or config files; scaffold only what is
  missing.
- Client config identifiers are not secrets, but tokens and service-account
  keys never appear in chat, logs or commits. Mask the signed-in account.
- Region choices for Firestore are permanent; confirm before creating.
