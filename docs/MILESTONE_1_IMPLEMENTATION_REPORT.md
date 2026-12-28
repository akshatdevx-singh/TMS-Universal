# TMS Universal — Milestone 1 Implementation Report

- **Branch:** `feature/m1-frontend-foundation`
- **Backend Reference Baseline:** V1.2.6 (patch 2) — read-only, untouched
- **Status:** Milestone 1 (Mock-First Frontend Foundation) Complete; **No Supabase connection, no real auth, no production deployment**

---

## 1. Implemented Architecture

The `frontend/` application follows a strict layered architecture separating UI from data access and translation dictionaries:

- **`src/app/`**: `App.tsx`, `router.tsx` (`AppRoutes` separating public routes `/login`, `/portal/:token` from authenticated routes), and `providers/` (`AppProviders`, `AuthProvider`, `ServiceProvider`, `I18nProvider`, `contexts.ts`).
- **`src/screens/`**: Placeholder screens (`LoginScreen`, `WorkspaceScreen`, `HomeScreen`, `PropertiesScreen`, `TenantsScreen`, `MoneyScreen`, `SettingsScreen`, `PortalPlaceholderScreen`) consuming only hooks (`useServices`, `useAuth`, `useI18n`)—never importing `services/mock/*` directly.
- **`src/components/`**:
  - `layout/`: `AppShell`, `TopHeader`, `BottomNav`, `PageContainer`
  - `ui/`: `LanguageSwitcher`
  - `feedback/`: `EmptyState`, `SkeletonList`, `LoadingState`, `ErrorBanner`, `UnauthorizedState`
- **`src/services/`**: Backend-aligned DTOs (`types.ts`), repository interfaces (`repositories.ts`), and deterministic in-memory mock implementations (`mock/seed.ts`, `mock/mockRepositories.ts`).
- **`src/domain/`**: Display-only helpers (`formatINR`, `formatDateIST`, `createRequestId`) with zero financial calculations.
- **`src/i18n/`**: Externalized `en.json` and `hi.json` dictionaries plus `errorCodes.ts` mapping SQL error codes.
- **`src/styles/`**: Design tokens (`tokens.css`) and Tailwind CSS entry (`index.css`) with safe-area bottom spacing.

---

## 2. Created Files and Purpose

- `frontend/package.json`, `frontend/package-lock.json` — Dependencies and scripts (`dev`, `build`, `lint`, `test`, `typecheck`).
- `frontend/tsconfig.json`, `frontend/tsconfig.app.json`, `frontend/tsconfig.node.json` — Strict TypeScript configuration.
- `frontend/vite.config.ts` — Vite, React, Tailwind CSS v4, Vitest, and `vite-plugin-pwa` configuration.
- `frontend/eslint.config.js` — ESLint 9 flat config with React Hooks and React Refresh rules.
- `frontend/index.html`, `frontend/public/icons/icon-192.svg`, `frontend/public/icons/icon-512.svg` — App entry and PWA icons.
- `frontend/src/main.tsx` — React root mount.
- `frontend/src/test/setup.ts`, `i18n.test.ts`, `repositories.test.ts`, `shellAndRoutes.test.tsx` — Vitest + Testing Library test suites.

*(Preserved untouched: `frontend/FRONTEND_DISCOVERY.md`, all `backend-reference/*.sql`, and all existing `docs/*.md`.)*

---

## 3. Installed Dependencies and Reasons

- **Runtime:** `react`, `react-dom` (UI); `react-router-dom` (routing); `@tanstack/react-query` (server/query state); `react-hook-form`, `zod` (form/schema validation foundation for M2+); `lucide-react` (mobile icons).
- **Dev/Build/Test:** `typescript`, `vite`, `@vitejs/plugin-react`, `tailwindcss`, `@tailwindcss/vite`, `vite-plugin-pwa`, `vitest`, `jsdom`, `@testing-library/react`, `@testing-library/jest-dom`, `@testing-library/user-event`, `eslint`, `typescript-eslint`, `eslint-plugin-react-hooks`, `eslint-plugin-react-refresh`, `globals`.

---

## 4. Routes and Mock Behaviour

- **`/login`**: Mock sign-in screen allowing selection of Mock Owner or Mock Co-owner (actual auth method pending PRD).
- **`/workspace`**: Mock workspace preview screen.
- **`/home`**, **`/properties`**, **`/tenants`**, **`/money`**, **`/settings`**: Authenticated routes wrapped in `AppShell` with sticky `TopHeader` and 4-tab `BottomNav`.
- **`/portal/:token`**: Isolated public presentation placeholder without landlord bottom navigation (actual Portal Edge Function contract is not yet in the repository).
- **Mock Data**: Strictly fictional (`Sample Niwas Workspace`, `Demo Residency Block A`, `Aarav Test Tenant`, `Meera Exited Tenant`, static pre-computed `bill_status` rows).

---

## 5. i18n Implementation

- Runtime toggle (`LanguageSwitcher`) between English (`en`) and Simple Hindi (`hi`), persisted in `localStorage` (`tms.language`) and reflected on `document.documentElement.lang`.
- All UI strings externalized to `en.json` and `hi.json`; verified by automated key-parity test.
- SQL error codes (`not_authorised`, `owner_only`, `close_water_period_first`, `previous_period_unbilled`, `reading_lower_than_previous`, `request_id_reused`) mapped in `errorCodes.ts`.

---

## 6. PWA Configuration

- Configured via `vite-plugin-pwa` (`registerType: 'autoUpdate'`, standalone display, `#0f766e` theme color, `#f8fafc` background, SVG icons).
- Workbox caches **only** static app-shell assets (`**/*.{js,css,html,svg,ico}`). Zero offline financial write queues or private API caching.

---

## 7. Test & Build Results

Executed in `C:\Users\user\Desktop\TMS\frontend`:
- `npm run typecheck` (`tsc --noEmit`): **PASS** (0 errors)
- `npm run lint` (`eslint .`): **PASS** (0 errors, 0 warnings)
- `npm run test` (`vitest run`): **PASS** — **3 test files, 13 tests passed** (`i18n.test.ts`: 2, `repositories.test.ts`: 4, `shellAndRoutes.test.tsx`: 7)
- `npm run build` (`tsc -b && vite build`): **PASS** (built in 6.22s; generated `dist/manifest.webmanifest` and `dist/sw.js` precaching 9 static entries)

---

## 8. Security & Backend Boundaries Preserved

- Zero Supabase SDK imports, keys, or `service_role` references in `frontend/`.
- Zero client-side financial math (rent, bill totals, water splits, allocations, deposits, refunds).
- No document deletion/archiving UI implemented.
- `swap_units` and `reverse_payment` omitted.
- No real portal token generation or external portal API calls.

---

## 9. Known Limitations & Deferred Product Decisions

- `TMS_UNIVERSAL_PRD.md` and `ASSUMPTIONS_AND_RISKS.md` are still missing; `frontend/FRONTEND_DISCOVERY.md` remains a **PROVISIONAL FRONTEND PLAN**.
- Portal Edge Function source (`index.ts`) is not in the repository.
- Auth method, workspace provisioning, multi-workspace UX, UPI QR/deep-link behavior, PDF export, WhatsApp sharing, and offline expectations remain pending product confirmation.

---

## 10. Recommended Next Milestone

- Obtain `TMS_UNIVERSAL_PRD.md`, `ASSUMPTIONS_AND_RISKS.md`, and the Portal Edge Function contract before finalizing Milestone 2+ scope; then proceed to **Milestone 2** (Property, Floor, Unit, and Meter setup against `PropertyRepo` / `MeterRepo`).
