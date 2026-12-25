# FLRD Agent Skills

FLRD is AI-first: built for your coding agent to work in, and for you to see,
approve and undo everything it does.

These skills teach an agent how to work with FLRD the safe way: verify before
claiming, stop at the exact human step, never deploy or enable billing without
approval, and treat the real device as ground truth.

Copy the skill folders you want into your agent's skills directory. Each
`SKILL.md` is agent-agnostic.

| Skill | What it teaches |
|---|---|
| [flrd-doctor](flrd-doctor/SKILL.md) | Environment, ADB and USB authorization diagnosis |
| [flrd-run-device](flrd-run-device/SKILL.md) | Run on a real device and observe it live |
| [flrd-logcat-triage](flrd-logcat-triage/SKILL.md) | Evidenced Logcat diagnosis, no invented fixes |
| [flrd-native-crash-fix](flrd-native-crash-fix/SKILL.md) | Known native crash signatures, confirmed fixes |
| [flrd-analyze-and-test](flrd-analyze-and-test/SKILL.md) | Honest validation numbers, flaky declared |
| [flrd-packages-permissions](flrd-packages-permissions/SKILL.md) | Dependencies and native permissions safely |
| [flrd-routes-map](flrd-routes-map/SKILL.md) | Map screens and navigation before editing |
| [flrd-firebase-provision](flrd-firebase-provision/SKILL.md) | Guided Firebase provisioning (experimental) |
| [flrd-release-check](flrd-release-check/SKILL.md) | Signing key, R8 and store checks before shipping |
| [flrd-scaffold-screen](flrd-scaffold-screen/SKILL.md) | New screens that follow the project's patterns |
