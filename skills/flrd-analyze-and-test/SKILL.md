---
name: flrd-analyze-and-test
description: Validate a Flutter change with analyze and tests through FLRD. Use after any code change, before declaring work done, and before commit, push or release.
---

# FLRD Analyze and Test

## Goal
Report validation with real numbers, including what was not run.

## Steps
1. Run `flutter analyze` on the whole project (FLRD Hunt warnings), not
   only on edited files.
2. Run the tests that cover the change, then the full suite when feasible.
3. Report exact counts: passed, failed, skipped. A flaky test that passes
   in isolation is reported as flaky, never silently as green.
4. If the suite cannot run fully, say which part ran and why the rest did
   not. "No single fully-green run" is an honest result.
5. For UI or device behavior, analyze/tests are necessary but not
   sufficient: verify on the device (flrd-run-device) or say it is pending.

## Guardrails
- Never declare a feature done from analyze alone.
- Never weaken a test, lint or rule just to make the run green; if a test
  expectation is outdated, show why and update it deliberately.
- Newer package versions being available is information, not an instruction
  to upgrade mid-task.
