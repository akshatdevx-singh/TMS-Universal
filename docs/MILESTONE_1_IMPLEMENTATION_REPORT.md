# TMS Universal — Milestone 1 Implementation & Final Security Report

- **Branch:** `feature/m1-frontend-foundation`
- **Key Commits:** `1dbca5a` (M1 foundation), `1256efd` (stabilization), `8f7d1ba` (verification evidence), plus final security cleanup
- **Backend Reference Baseline:** V1.2.6 (patch 2) — read-only, untouched
- **QA & Audit Evidence:** Preserved in `docs/qa-evidence/m1/`

---

## 1. Unused `zod` Dependency Removal

- Searched `frontend/src/`, `vite.config.ts`, `eslint.config.js`, and `package.json`: **0 references** to `zod`.
- Removed `"zod"` from `frontend/package.json` and regenerated `frontend/package-lock.json` via `npm install` (exit `0`, removed 1 package).
- `npm ls zod --all` returned `-- (empty)` (exit `1` — zero direct or transitive copies remain).
- `npm audit --omit=dev --json` returned **exit `0`** (**0 production runtime vulnerabilities**).

---

## 2. Remaining 8 Development / Build Dependency Advisories

`npm audit --json` returned **exit `1`** with **8 dev/build-only advisories** (4 moderate, 2 high, 2 critical). None ship in `dist/` production runtime bundles; `npm audit fix` (without `--force`) cannot resolve them because all require major upgrades or upstream dependency updates.

| Package (Installed) | Dependency Path | GHSA ID(s) & Severity | Affected Range | Fixed Version | Safe Non-Major Fix? | Local/CI Reachability & Mitigation | Blocks Merge? |
|---|---|---|---|---|---|---|---|
| `@vitest/mocker` (`3.2.7`) | `vitest@3.2.7 > @vitest/mocker@3.2.7` | `GHSA-82fw-gwwq-j7x9`, `GHSA-qxg6-89mg-rqv8` (Moderate) | `<=4.1.11` | `vitest@5.1.2` (major) | No | Test runner only; requires untrusted mock paths or exposed Vitest server. Local/CI tests run static repo specs only. | No |
| `tinypool` (`1.1.1`) | `vitest@3.2.7 > tinypool@1.1.1` | `GHSA-5gmw-xhrv-c9v3`, `GHSA-85c8-ppgw-ccpr` (Critical) | `<=2.1.1` | `vitest@5.1.2` (major) | No | Test worker pool only; requires attacker-controlled `worker`/`run()` options. Not reachable with static Vitest specs; never exposed to untrusted input. | No |
| `vitest` (`3.2.7`) | Direct (`devDependencies`) | `GHSA-82fw-gwwq-j7x9` + Critical rollup via `tinypool` | `0.0.95 - 4.1.10` | `vitest@5.1.2` (major) | No | Same as `@vitest/mocker` and `tinypool` above. Schedule `vitest` major upgrade in a dedicated tooling PR if desired. | No |
| `parse5` (`7.3.0`) | `jsdom@26.1.0 > parse5@7.3.0` | `GHSA-wp8c-jm64-5g84` (High) | `7.0.0 - 8.1.0` | `jsdom@29.1.1` (major) | No | Test DOM parser only; requires untrusted HTML with malformed low-surrogate pairs. | No |
| `jsdom` (`26.1.0`) | Direct (`devDependencies`) | High rollup via `parse5` | `20.0.0 - 27.0.0` | `jsdom@29.1.1` (major) | No | Same as `parse5` above. | No |
| `glob` (`11.1.0`) | `vite-plugin-pwa@0.21.2 > workbox-build@7.4.1 > glob@11.1.0` | `GHSA-3g3m-2fjr-6pw4` (Moderate) | `9.0.0 - 13.0.7` | `glob@13.0.7` (major) | No | Build-time precache file globbing over static `dist/` paths only. | No |
| `minimatch` (`10.2.6`) | `vite-plugin-pwa@0.21.2 > workbox-build@7.4.1 > glob@11.1.0 > minimatch@10.2.6` | `GHSA-g3hv-75wg-m249`, `GHSA-c859-jr93-m5j4` (Moderate) | `7.0.0 - 11.0.7` | `minimatch@11.0.8+` | No | Build-time glob matching over static `dist/` filenames only. | No |
| `workbox-build` (`7.4.1`) | `vite-plugin-pwa@0.21.2 > workbox-build@7.4.1` | Moderate rollup via `glob` | `>=7.4.0` | Upstream pin | No | Build-time Workbox SW generation only. | No |

---

## 3. Post-Cleanup Validation Results

All commands executed in `C:\Users\user\Desktop\TMS\frontend`:
- `npm audit --omit=dev --json` -> **exit `0`** (0 production vulnerabilities; saved in `docs/qa-evidence/m1/audit-prod-post.json`)
- `npm audit --json` -> **exit `1`** (8 dev/build vulnerabilities listed above; saved in `docs/qa-evidence/m1/audit-full-post.json`)
- `npm ls --all` -> **exit `0`** (1,359 lines)
- `npm run typecheck` (`tsc --noEmit`) -> **exit `0`** (0 errors)
- `npm run lint` (`eslint .`) -> **exit `0`** (0 errors, 0 warnings)
- `npm run test` (`vitest run`) -> **exit `0`** (**3 test files, 17 tests passed**)
- `npm run build` (`tsc -b && vite build`) -> **exit `0`** (5.59s; `dist/manifest.webmanifest` + `dist/sw.js` precaching 13 entries)

---

## 4. Browser QA & PWA Evidence

Headless Chrome CDP (`360x800`, `390x844`, `1280x800`) verified all routes, Owner/Co-owner flows, EN/HI switching, 0 horizontal overflow, `>= 44px` touch targets, 0 console errors, manifest HTTP 200, all 4 icons HTTP 200, and service worker registration (`swRegistered: true`). Screenshots preserved in `docs/qa-evidence/m1/`. OS-level PWA shortcut installation/launch remains `NOT VERIFIED` (requires interactive browser/device test).

---

## 5. Separate Final Verdicts

1. **M1 Code & Functional Acceptance:** **PASS** — Mock-first foundation, auth default/error handling, i18n parity, non-dialable mock privacy, 17/17 tests, typecheck, lint, build, and headless browser QA all pass.
2. **Dependency / Security Readiness:** **PASS (Production) / CONDITIONAL (Dev Tooling)** — `npm audit --omit=dev --json` exits `0` (0 runtime vulnerabilities after removing unused `zod`). 8 dev/build advisories remain in `vitest`/`jsdom`/`workbox-build` and do not ship in `dist/` or block M1 merge.
3. **PWA Installation Readiness:** **PARTIAL (`NOT VERIFIED` at OS level)** — Manifest, PNG/SVG icons, and SW registration are verified in Chrome; interactive OS shortcut install/launch requires manual device/browser testing.
4. **M2 Readiness:** **NOT READY (BLOCKED ON SPECS)** — `TMS_UNIVERSAL_PRD.md`, `ASSUMPTIONS_AND_RISKS.md`, and the Portal Edge Function source (`index.ts`) are still missing, and schema validation (`zod@4.6.7+` or alternative) must be selected before M2 forms.

**Merge Recommendation:** **Ready to merge `feature/m1-frontend-foundation` into `main`** as the Milestone 1 foundation (no Supabase integration, no financial math, backend SQL untouched).
