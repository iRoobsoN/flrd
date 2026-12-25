# FLRD Community

> The community is an **optional add-on**, not the main FLRD service.
> FLRD must remain fully usable without an account or login; never
> gate core features behind community sign-in.

Backend (Firebase Spark, free):

- Project: `flrd-community` (separate from user projects). Auth
  (email/Google/GitHub) + Firestore `(default)` in `southamerica-east1`.
- The desktop app talks to Firestore over REST with the user's idToken
  (`lib/features/community/`); no Firestore SDK, no Cloud Functions.
- Build/run with real config:
  `--dart-define=FLRD_FIREBASE_PROJECT_ID=flrd-community --dart-define=FIREBASE_API_KEY=<web api key>`
  Without them the community layer is a silent no-op (mock mode).
- Rules live in `firestore.rules` here. Deploy manually after review:
  `firebase deploy --only firestore:rules`. The app never deploys.
- Member numbers come from `stats/counters` in one atomic REST commit
  (no `:beginTransaction` — 403 with user tokens); rules tie each
  increment to the profile creation (`getAfter`), so numbers cannot be
  burned or faked. Points/badges are cosmetic and client-bounded;
  plan/credits/manual badges are admin-only fields.
- Reserved numbers: #1 is the Founder, #2-99 are reserved, regular
  members start at #100 (Early Builder to #1000). Granting a reserved
  number is a manual admin action in the console, never client-side:
  check the chosen number is free (query `publicProfiles` by
  `memberNumber`), save the member's original number as
  `originalMemberNumber` in their private `users/{uid}` doc, then set
  `memberNumber` to the chosen 2-99 value and replace the seniority
  badge with `honorary_founder` (keep other badges). `createdAt` never
  changes, the counter is untouched, and a granted number is final:
  no swaps, no transfers.
- Public profile page: `hosting/index.html`, served at `/u/{number}`
  (Hosting rewrite in `firebase.json`). Static page, reads
  `publicProfiles`/`ups` over Firestore REST, no auth needed.
  Deploy: `firebase deploy --only hosting,firestore:rules`
  (project `flrd-community`). Reserved numbers show as reserved.
- Ups: `ups/{targetUid}_{giverUid}`, one per giver per member, no
  self-up, giver can undo; count is derived by query, never stored.
