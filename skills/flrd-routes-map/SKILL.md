---
name: flrd-routes-map
description: Map an app's screens and navigation through FLRD's Routes Flowchart before editing. Use when the user mentions a screen by name, asks where something lives, or before adding a new screen or flow.
---

# FLRD Routes Map

## Goal
Know the app's shape before touching it: screens, routes, and who navigates
to whom.

## Steps
1. Read the Routes Flowchart (or `flrd project inspect --json` when
   available) and list the routes FLRD actually recognizes.
2. Resolve the user's words to a concrete screen/file. If two screens could
   match, ask instead of guessing.
3. Before editing, state the entry points to the screen and what it
   navigates to, so the change does not break a flow elsewhere.
4. When adding a screen, register its route the same way existing screens
   are registered, and re-check the flowchart shows it.
5. Routes FLRD cannot recognize (dynamic/generated) are reported as
   unmapped, not assumed absent.

## Guardrails
- Read-only until the user asks for a change.
- A route existing in code is not proof users can reach it; check for an
  actual navigation path.
