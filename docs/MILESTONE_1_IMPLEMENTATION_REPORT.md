# TMS Universal — Milestone 1 Implementation & Stabilization Report

- **Branch:** `feature/m1-frontend-foundation`
- **Original M1 Commit:** `1dbca5a` — `feat(frontend): establish milestone 1 foundation`
- **Backend Reference Baseline:** V1.2.6 (patch 2) — read-only, untouched
- **Status:** Milestone 1 (Mock-First Frontend Foundation) Stabilized; **No Supabase connection, no real auth, no production deployment**

---

## 1. Original Milestone 1 Baseline (`1dbca5a`)

- Initialized React + Vite + TypeScript + Tailwind CSS v4 + React Router + TanStack Query + React Hook Form + Zod + Vitest + `vite-plugin-pwa`.
- Implemented layered `frontend/src/` architecture (`app/`, `screens/`, `components/`, `services/`, `domain/`, `hooks/`, `i18n/`, `styles/`, `test/`).
- Original validation: `tsc --noEmit` (0 errors), `eslint .` (0 errors, 0 warnings), `vitest run` (3 files, 13 tests passed), `vite build` (succeeded).

---

## 2. Stabilization Fixes Applied (Phases B–G)

1. **Mock Auth Default (`src/services/mock/mockRepositories.ts`, `src/services/repositories.ts`)**:
   - Changed `createMockServices()` default `initialRole` from `'owner'` to `null` so first launch starts unauthenticated at `/login` and never silently enters as Owner.
   - Marked `signInMock?` on `AuthRepo` as optional/mock-only and standardized `signOut()`.
2. **Auth & Workspace Error Handling (`src/app/providers/AuthProvider.tsx`, `contexts.ts`, `LoginScreen.tsx`)**:
   - Added `authError` state, `retryAuth()`, and `try / catch / finally` around `loadState()`, `signInMock()`, and `signOutMock()`.
   - Guaranteed `isLoading` resolves cleanly, `session` & `workspace` clear on error, and `<ErrorBanner />` renders on failure.
3. **i18n Raw Enum Elimination (`en.json`, `hi.json`, `PropertiesScreen.tsx`, `TenantsScreen.tsx`, `MoneyScreen.tsx`)**:
   - Replaced raw `{bill.payStatus}`, `{prop.structure}`, and `{tenant.language}` renders with translated `t(...)` keys across `en.json` and `hi.json` (identical key sets verified).
   - Added overdue badge (`money.overdue`) on overdue bills.
   - *Partial coverage note:* `src/i18n/errorCodes.ts` currently maps 6 core error codes (`not_authorised`, `owner_only`, `close_water_period_first`, `previous_period_unbilled`, `reading_lower_than_previous`, `request_id_reused`); full backend SQL exception coverage is deferred to M2–M5.
4. **Mock Data Privacy (`src/services/mock/seed.ts`)**:
   - Replaced realistic 10-digit numbers (`9000000001`, `9000000002`) with unmistakably fictional, non-dialable placeholders (`000-DEMO-0001`, `000-DEMO-0002`) and `demo-only@example.invalid`, while documenting that production `tenant_phones` enforces `^[1-9][0-9]{9,14}$`.
5. **PWA Manifest & PNG Icons (`vite.config.ts`, `index.html`, `public/icons/`)**:
   - Added real `192x192` and `512x512` PNG fallback icons (`icon-192.png`, `icon-512.png`), `apple-touch-icon`, and stable manifest `id: '/?source=pwa'`.
   - Verified `dist/manifest.webmanifest` references valid files with exact `192x192` and `512x512` IHDR dimensions.
   - Workbox caches only static app-shell assets (`**/*.{js,css,html,svg,png,ico}`); zero offline financial write queues or private API caching.

---

## 3. Dependency & Security Audit (Phase G)

- **Vite version:** `vite@6.4.6` resolved in `package-lock.json` (unaffected by the 6.1.0–6.1.3 advisory, patched in 6.1.4).
- **Non-breaking `npm audit fix`:** Executed without `--force`; no breaking upgrades applied.
- **Remaining `npm audit` findings (9 total):**
  - **8 dev/test/build-only:** `@vitest/mocker` + `tinypool` (via `vitest@3.2.7`, moderate/critical — requires major `vitest@5.1.2`), `parse5` (via `jsdom@26.1.0`, high — requires major `jsdom@29.1.1`), `glob`/`minimatch` (via `workbox-build`, moderate). None affect production runtime.
  - **1 runtime dependency:** `zod@3.25.76` (`<4.6.6`, high — `GHSA-mrhx-c7xc-m3w5`, requires major upgrade to `zod@4.x`; `zod` is not yet imported in M1 runtime code and can be evaluated before M2 forms).

---

## 4. Verification Results (Post-Stabilization)

- `npm run typecheck` (`tsc --noEmit`): **PASS** (0 errors)
- `npm run lint` (`eslint .`): **PASS** (0 errors, 0 warnings)
- `npm run test` (`vitest run`): **PASS** — **3 test files, 17 tests passed** (`repositories.test.ts`: 5, `i18n.test.ts`: 2, `shellAndRoutes.test.tsx`: 10)
- `npm run build` (`tsc -b && vite build`): **PASS** (built in 5.27s; `dist/manifest.webmanifest` + `dist/sw.js` precaching 13 static entries)
- **Live Browser & PWA Installability Audit:** **NOT VERIFIED** — Chrome DevTools MCP could not connect to Chrome (`ENOENT: C:\Users\user\AppData\Local\Google\Chrome\User Data\DevToolsActivePort` missing; Chrome remote debugging not enabled on host).

---

## 5. Security & Backend Boundaries Preserved

- Zero `@supabase/supabase-js` imports, keys, or `service_role` references in `frontend/src/`.
- Zero client-side financial calculations.
- `backend-reference/*.sql` and `frontend/FRONTEND_DISCOVERY.md` are untouched.

---

## 6. Remaining Limitations & Next Milestone

- `TMS_UNIVERSAL_PRD.md`, `ASSUMPTIONS_AND_RISKS.md`, and the Portal Edge Function source (`index.ts`) remain absent from the repository.
- Live mobile/desktop browser QA and browser-level PWA installability require enabling Chrome remote debugging or testing manually on a device.
- **Next:** Review `feature/m1-frontend-foundation`, then obtain missing PRD/Risks/Edge Function specs before starting **Milestone 2**.
