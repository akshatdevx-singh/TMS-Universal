# TMS Universal — Milestone 1 Implementation & Final Verification Report

- **Branch:** `feature/m1-frontend-foundation`
- **Original M1 Commit:** `1dbca5a` — `feat(frontend): establish milestone 1 foundation`
- **Stabilization Commit:** `1256efd` — `fix(frontend): stabilize milestone 1 foundation`
- **Backend Reference Baseline:** V1.2.6 (patch 2) — read-only, untouched
- **Final Verdict:** **`CONDITIONALLY READY — SPECIFIC ITEMS PENDING`**

---

## 1. Stabilization Fixes Applied (`1256efd`)

1. **Mock Auth Default (`src/services/mock/mockRepositories.ts`, `src/services/repositories.ts`)**: Default `initialRole` changed from `'owner'` to `null` so launch starts unauthenticated at `/login`; `signInMock?` isolated as mock-only.
2. **Auth Error Handling (`src/app/providers/AuthProvider.tsx`, `contexts.ts`, `LoginScreen.tsx`)**: Added `authError`, `retryAuth()`, and `try / catch / finally` around `loadState()`, `signInMock()`, and `signOutMock()` so failures clear session/workspace, resolve `isLoading`, and render `<ErrorBanner />`.
3. **i18n Raw Enum Elimination (`en.json`, `hi.json`, `PropertiesScreen.tsx`, `TenantsScreen.tsx`, `MoneyScreen.tsx`)**: Replaced raw `{bill.payStatus}`, `{prop.structure}`, and `{tenant.language}` with translated `t(...)` keys across `en.json` and `hi.json` (identical key sets verified). `errorCodes.ts` covers 6 core codes; full SQL exception coverage is deferred to M2–M5.
4. **Mock Data Privacy (`src/services/mock/seed.ts`)**: Replaced realistic 10-digit numbers with `000-DEMO-0001` / `000-DEMO-0002` and `demo-only@example.invalid` (backend `^[1-9][0-9]{9,14}$` rule preserved for production).
5. **PWA Manifest & PNG Icons (`vite.config.ts`, `index.html`, `public/icons/`)**: Added `192x192` and `512x512` PNG icons, `apple-touch-icon`, and `id: '/?source=pwa'`.

---

## 2. Complete `npm` Security Audit & Dependency Review

Commands executed in `C:\Users\user\Desktop\TMS\frontend`:
- `npm audit --json` (exit code `1` — 9 total: 4 moderate, 3 high, 2 critical)
- `npm audit --omit=dev --json` (exit code `1` — 1 total: 1 high)
- `npm ls vite --all` -> `vite@6.4.6` (deduped across `@tailwindcss/vite`, `@vitejs/plugin-react`, `vite-plugin-pwa`, `vitest`; **unaffected** by the 6.1.0–6.1.3 advisory, patched in 6.1.4).
- `npm ls zod --all` -> `zod@3.25.76` (direct dependency).
- `npm audit fix` (without `--force`) made **no** changes (`up to date, audited 565 packages`).

| Package (Installed) | Direct / Transitive | Scope | Advisory ID & Severity | Affected Range | Fixed Version | `npm audit fix` Changed? |
|---|---|---|---|---|---|---|
| `@vitest/mocker` (`3.2.7`) | Transitive (`vitest`) | Dev-only | `GHSA-82fw-gwwq-j7x9`, `GHSA-qxg6-89mg-rqv8` (Moderate) | `<=4.1.11` | `vitest@5.1.2` (major) | No |
| `vitest` (`3.2.7`) | Direct | Dev-only | `GHSA-82fw-gwwq-j7x9` (Critical rollup via `tinypool`) | `0.0.95 - 4.1.10` | `vitest@5.1.2` (major) | No |
| `tinypool` (`1.1.1`) | Transitive (`vitest`) | Dev-only | `GHSA-5gmw-xhrv-c9v3`, `GHSA-85c8-ppgw-ccpr` (Critical) | `<=2.1.1` | `vitest@5.1.2` (major) | No |
| `jsdom` (`26.1.0`) | Direct | Dev-only | Via `parse5` (High) | `20.0.0 - 27.0.0` | `jsdom@29.1.1` (major) | No |
| `parse5` (`7.3.0`) | Transitive (`jsdom`) | Dev-only | `GHSA-wp8c-jm64-5g84` (High) | `7.0.0 - 8.1.0` | `jsdom@29.1.1` (major) | No |
| `glob` (`11.1.0`) | Transitive (`workbox-build`) | Dev/Build | `GHSA-3g3m-2fjr-6pw4` (Moderate) | `9.0.0 - 13.0.7` | Semver-compatible fix unavailable without breaking `workbox-build` | No |
| `minimatch` (`3.1.5`, `5.1.9`, `10.2.6`, `11.0.28`) | Transitive (`glob`, `filelist`, `typescript-estree`) | Dev/Build | `GHSA-g3hv-75wg-m249`, `GHSA-c859-jr93-m5j4` (Moderate) | `7.0.0 - 11.0.7` | Upstream transitive pin | No |
| `workbox-build` (`7.4.1`) | Transitive (`vite-plugin-pwa`) | Dev/Build | Via `glob` (Moderate) | `>=7.4.0` | Upstream transitive pin | No |
| `zod` (`3.25.76`) | Direct | Production | `GHSA-mrhx-c7xc-m3w5` (High) | `<4.6.6` | `zod@4.6.7` (major) | No |

- **Implications of Dev/Build Vulnerabilities:** Dev-only vulnerabilities (`vitest`/`tinypool`, `jsdom`/`parse5`, `glob`/`minimatch`/`workbox-build`) do not ship in the browser bundle, **but** they affect local developer machines, CI runners, and build/test pipelines if untrusted test inputs, mock paths, or HTML/glob inputs are processed.
- **Zod Analysis (`3.25.76`):** Installed because `package.json` specified `"zod": "^3.24.2"`. Verified via `Select-String` that `zod` (and `react-hook-form`) are **not imported anywhere** in `frontend/src/`. Upgrading to `zod@4.6.7` is a major version bump (requiring `@hookform/resolvers` v5+ in M2). **Safest M1 decision:** Defer upgrading until immediately before Milestone 2 form implementation (or remove if unused until M2), rather than running `--force`.

---

## 3. Unit, Type-Check, Lint & Build Evidence

Executed in `C:\Users\user\Desktop\TMS\frontend`:
- `npm run typecheck` (`tsc --noEmit`): **exit 0** (0 errors)
- `npm run lint` (`eslint .`): **exit 0** (0 errors, 0 warnings)
- `npm run test` (`vitest run`): **exit 0** — **3 test files, 17 tests passed** (`repositories.test.ts`: 5, `i18n.test.ts`: 2, `shellAndRoutes.test.tsx`: 10)
- `npm run build` (`tsc -b && vite build`): **exit 0** (5.27s; `dist/manifest.webmanifest` + `dist/sw.js` precaching 13 entries)

---

## 4. Live Browser QA & PWA Verification (Headless Chrome CDP)

Executed against `npx vite preview --port 4174 --strictPort` using `C:\Program Files\Google\Chrome\Application\chrome.exe --headless=new --remote-debugging-port=9223` via Node 24 CDP WebSocket:
- **Viewports verified:** `360x800` (mobile), `390x844` (mobile), `1280x800` (desktop).
- **Functional & layout checks (all 3 viewports):**
  - Fresh unauthenticated `/home` redirects to `/login`.
  - Mock Owner login -> `/home`, `/properties` (`Room-wise`), `/tenants` (`000-DEMO-0001`), `/money` (`Partial`), `/settings` (`Access Restricted` absent), Sign Out -> `/login`.
  - Mock Co-owner login -> `/settings` displays `Access Restricted`.
  - Language toggle `EN` <-> `HI` switches UI to Hindi (`बिल और पैसे`).
  - `/portal/demo-token` renders `Tenant Portal` with `portalHasBottomNav: false`.
  - `overflow: false` (`scrollWidth === innerWidth` across all 15 screen/viewport checks), `smallTargets: []` (all interactive controls `>= 44px`), `brokenSvgs: 0`, `consoleErrors: []`.
- **PWA checks in live Chrome:**
  - `/manifest.webmanifest` HTTP 200 (`id: "/?source=pwa"`, `start_url: "/home"`): **PASS**.
  - All 4 icons (`/icons/icon-192.png`, `/icons/icon-512.png`, `/icons/icon-192.svg`, `/icons/icon-512.svg`) HTTP 200 with valid `image/png` / `image/svg+xml` MIME types: **PASS**.
  - Service worker registration (`navigator.serviceWorker.getRegistration()`): `swRegistered: true`, `swScope: "http://localhost:4174/"`: **PASS**.
  - **OS Shortcut Installation & Installed-App Launch:** **NOT VERIFIED** (headless Chrome does not trigger interactive OS install prompts or installed shortcut launches).

---

## 5. Final Verdict & Remaining Limitations

**Verdict: `CONDITIONALLY READY — SPECIFIC ITEMS PENDING`**

Remaining items before/during Milestone 2 or production merge:
1. **OS-level PWA installability & shortcut launch** remains `NOT VERIFIED` (requires interactive Chrome/Android test).
2. **`zod@3.25.76` high advisory (`GHSA-mrhx-c7xc-m3w5`)** in production dependencies must be resolved (upgrade to `zod@4.6.7+` with compatible resolver, or remove until needed) before Milestone 2 forms.
3. **`TMS_UNIVERSAL_PRD.md`**, **`ASSUMPTIONS_AND_RISKS.md`**, and the **Portal Edge Function source (`index.ts`)** are still absent from the repository.
