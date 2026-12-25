---
name: flrd-scaffold-screen
description: Create a new Flutter screen that follows the open project's own patterns, through FLRD. Use when the user asks for a new screen, page or flow in an existing app.
---

# FLRD Scaffold Screen

## Goal
A new screen that looks like it always belonged to this app, wired into
navigation and verified on device.

## Steps
1. Map the app first (flrd-routes-map): existing screens, route style,
   theme, state management and naming conventions.
2. Reuse the project's components and patterns before inventing new ones.
   Match its language: a fully-English project gets English strings.
3. Create the screen, register the route, and add the navigation entry
   point the user asked for. No orphan screens.
4. Placeholder or mocked data must be labelled as such in code and in your
   report. Never present mock data as a working backend.
5. Validate: analyze, relevant tests, then run on device and navigate to
   the new screen for real (flrd-run-device).
6. Report files created/changed and what is still placeholder.

## Guardrails
- Follow the project's architecture even when you would choose another;
  propose changes separately instead of smuggling them in.
- AI-generated screens (BYOK or otherwise) go through the same validation
  as hand-written code. Generated is not verified.
