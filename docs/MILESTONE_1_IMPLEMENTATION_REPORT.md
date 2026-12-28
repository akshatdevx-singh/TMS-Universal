# TMS Universal — Milestone 1 Implementation & Final Security Report

- **Branch:** `feature/m1-frontend-foundation`
- **Backend Reference Baseline:** V1.2.6 (patch 2) — read-only, untouched
- **QA & Audit Evidence:** Preserved in `docs/qa-evidence/m1/`

---

## 1. Controlled Dependency Remediation Summary

1. **Removed unused `zod` (`3.25.76`)**:
   - Confirmed 0 imports in `frontend/src/`, `vite.config.ts`, or `eslint.config.js`.
   - `npm ls zod --all` -> `-- (empty)` (exit `1`).
   - Eliminated the only production runtime advisory (`GHSA-mrhx-c7xc-m3w5`, High).
2. **Upgraded `vitest` (`3.2.7` -> `4.1.12`) & `jsdom` (`26.1.0` -> `29.1.1`)**:
   - Verified compatibility: `vitest@4.1.12` requires `vite: '^6.0.0 || ^7.0.0 || ^8.0.0'` (compatible with `vite@6.4.6`) and `node: '>=24.0.0'` (compatible with Node `24.13.0`), with `jsdom: '*'`.
   - `tinypool` was removed from the dependency tree (eliminating both Critical advisories `GHSA-5gmw-xhrv-c9v3` & `GHSA-85c8-ppgw-ccpr`).
   - `@vitest/mocker` upgraded to `4.1.12` (eliminating `GHSA-82fw-gwwq-j7x9` & `GHSA-qxg6-89mg-rqv8`).
   - `parse5` upgraded to `8.1.1` (eliminating `GHSA-wp8c-jm64-5g84`, High).
3. **Evaluated `glob` & `minimatch` (No blind override applied)**:
   - `workbox-build@7.4.1` (under `vite-plugin-pwa@0.21.2`) depends on `glob@^11.0.0` (`glob@11.1.0` -> `minimatch@10.2.6`).
   - `glob@13.0.7` still depends on `minimatch@^10.2.2`, and `glob@14.0.2` is a 3-major-version jump (`11 -> 14`, `path-scurry@^3.0.0`, `minimatch@^11.0.0`). Per strict policy against blind overrides, `glob` was not forced; instead, these 3 moderate build-time advisories are recorded as an explicit exception until `workbox-build` updates upstream.

### Before / After Audit Counts

| Stage | Production (`--omit=dev`) | Total (`npm audit --json`) | Critical | High | Moderate |
|---|---|---|---|---|---|
| Initial (`1dbca5a` / `1256efd`) | 1 (`zod`) | 9 | 2 | 3 | 4 |
| After `zod` removal (`a9036b9`) | 0 | 8 | 2 | 2 | 4 |
| **After Vitest 4.1.12 + jsdom 29.1.1** | **0** | **3** | **0** | **0** | **3** |

---

## 2. Remaining 3 Advisories (Build-Tool Exception)

| Package (Installed) | Dependency Path | GHSA ID(s) & Severity | Affected Range | Fixed Version | Reachability & Mitigation |
|---|---|---|---|---|---|
| `glob` (`11.1.0`) | `vite-plugin-pwa@0.21.2 > workbox-build@7.4.1 > glob@11.1.0` | `GHSA-3g3m-2fjr-6pw4` (Moderate) | `9.0.0 - 13.0.7` | `glob@13.0.7` / `14.0.2` | Build-time static precache globbing over `dist/` only; not in runtime bundle. |
| `minimatch` (`10.2.6`) | `vite-plugin-pwa@0.21.2 > workbox-build@7.4.1 > glob@11.1.0 > minimatch@10.2.6` | `GHSA-g3hv-75wg-m249`, `GHSA-c859-jr93-m5j4` (Moderate) | `7.0.0 - 11.0.7` | `minimatch@11.0.8+` | Build-time glob matching over static `dist/` filenames only. |
| `workbox-build` (`7.4.1`) | `vite-plugin-pwa@0.21.2 > workbox-build@7.4.1` | Moderate rollup via `glob` | `>=7.4.0` | Upstream pin | Build-time SW generation only. |

---

## 3. Final Validation Results

All commands executed in `C:\Users\user\Desktop\TMS\frontend`:
- `npm audit --omit=dev --json` -> **exit `0`** (0 production vulnerabilities; `docs/qa-evidence/m1/audit-prod-v2.json`)
- `npm audit --json` -> **exit `1`** (3 moderate build-time advisories; `docs/qa-evidence/m1/audit-full-v2.json`)
- `npm ls --all` -> **exit `0`** (1,352 lines)
- `npm run typecheck` (`tsc --noEmit`) -> **exit `0`** (0 errors)
- `npm run lint` (`eslint .`) -> **exit `0`** (0 errors, 0 warnings)
- `npm run test` (`vitest run` v4.1.12) -> **exit `0`** (**3 test files, 17 tests passed** in 7.46s)
- `npm run build` (`tsc -b && vite build`) -> **exit `0`** (4.01s; `dist/manifest.webmanifest` + `dist/sw.js` precaching 13 entries)

---

## 4. Browser QA & PWA Evidence

Headless Chrome CDP (`360x800`, `390x844`, `1280x800`) verified all routes, Owner/Co-owner flows, EN/HI switching, 0 horizontal overflow, `>= 44px` touch targets, 0 console errors, manifest HTTP 200, all 4 icons HTTP 200, and service worker registration (`swRegistered: true`). Screenshots preserved in `docs/qa-evidence/m1/`. OS-level PWA shortcut installation/launch remains `NOT VERIFIED` (requires interactive browser/device test).

---

## 5. Separate Final Verdicts

1. **M1 Code & Functional Acceptance:** **PASS** — All 17 tests, typecheck, lint, build, and headless browser QA pass.
2. **Dependency / Security Readiness:** **PASS (Production, 0 vulnerabilities; 0 Critical/High dev)** — 3 moderate build-time advisories (`glob`/`minimatch`/`workbox-build`) documented as an explicit non-blocking exception.
3. **PWA Installation Readiness:** **PARTIAL (`NOT VERIFIED` at OS level)** — Manifest, icons, and SW registration verified; interactive OS shortcut install/launch requires manual device testing.
4. **M2 Readiness:** **NOT READY (BLOCKED ON SPECS)** — `TMS_UNIVERSAL_PRD.md`, `ASSUMPTIONS_AND_RISKS.md`, and Portal Edge Function source (`index.ts`) remain absent; schema validation (`zod@4.6.7+` or alternative) must be selected before M2 forms.

**Merge Recommendation:** **Ready to merge `feature/m1-frontend-foundation` into `main`**.
