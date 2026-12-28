# TMS Universal (V1.2.6) — Frontend Readiness Review

> **Readiness Decision:** `CONDITIONALLY READY — SPECIFIC DECISIONS REQUIRED`
> **Baseline Reviewed:** Backend V1.2.6 (patch 2) SQL reference (`backend-reference/01_schema.sql`–`04_decisions.sql`), `docs/`, `README.md`, and `frontend/FRONTEND_DISCOVERY.md` (Provisional).
> **Note:** `TMS_UNIVERSAL_PRD.md` and `ASSUMPTIONS_AND_RISKS.md` are **missing** from the repository. Final product approval is blocked until those documents are added and reviewed, though Milestone 1 (mock-first frontend foundation) can safely begin under explicit architectural boundaries.

---

## 1. Executive Summary

TMS Universal has a mature, thoroughly tested **local** PostgreSQL/SQL backend reference (V1.2.6 patch 2; 469 local tests passing across SQL, concurrency, upgrade, portal token, and Edge Function suites) and a well-aligned provisional frontend discovery document (`frontend/FRONTEND_DISCOVERY.md`).

However, the project is **not unconditionally ready** for full frontend implementation or production integration:
1. **Missing Product Documents (`BLOCKER` for final product approval):** `TMS_UNIVERSAL_PRD.md` and `ASSUMPTIONS_AND_RISKS.md` do not exist in the project directory. Core product decisions (auth method, multi-workspace UX, provisioning, portal UPI QR/deep-link behavior, PDF exports, WhatsApp sharing, offline tolerance, and audit visibility) remain unconfirmed.
2. **Missing Portal Edge Function Contract (`BLOCKER` for Milestone 3+):** `docs/TEST_RESULTS.md` and `docs/CHANGELOG_V1.2.6.md` reference the Portal Edge Function (`index.ts`), but its source code is not in the repository. Its HTTP endpoint path and request/response payload format cannot be verified from current files.
3. **No Real Supabase Staging Verification (`BLOCKER` for Milestone 6 / Production):** Per `docs/SUPABASE_CHECKLIST.md` and `docs/TEST_RESULTS.md`, all 469 tests ran on local PostgreSQL 16 with stubbed auth/storage. Real Supabase JWT RLS, Storage limits, CORS, rate-limiting, and `app.serialize()` lock timeouts are untested.

**Conclusion:** The project is **`CONDITIONALLY READY — SPECIFIC DECISIONS REQUIRED`**. **Milestone 1** (React + Vite + TypeScript foundation, mobile `AppShell`, 4-tab navigation, English/Simple Hindi i18n, repository interfaces, mock repository, and seed data) can proceed safely now because it depends only on the verified V1.2.6 domain model and does not hardcode unresolved product choices or connect to Supabase.

---

## 2. Sources Inspected and Missing Documents

### 2.1 Inspected Files (`VERIFIED` present in `C:\Users\user\Desktop\TMS`)
- `README.md` — Project overview, V1.2.6 baseline, planned stack (React + Vite + TS, Supabase, Cloudflare), and status.
- `docs/DESIGN_V1.2.6.md` — ER diagram, financial workflows, and V1.2.3–V1.2.6 locked business rules.
- `docs/CHANGELOG_V1.2.6.md` — V1.2.6 fixes, limitations, and patch 1 / patch 2 changes.
- `docs/SUPABASE_CHECKLIST.md` — 23-item Supabase staging verification checklist (all pending real project).
- `docs/TEST_RESULTS.md` — 469 local test results (PostgreSQL 16, stubbed auth/storage, Node 22, Deno 2.9.10).
- `backend-reference/01_schema.sql` — Core tables, constraints, and V1.2.1–V1.2.4 schema additions.
- `backend-reference/02_logic.sql` — Core helper functions, `bill_status` view, and public RPCs.
- `backend-reference/03_security.sql` — `app.audit()` trigger, RLS policies, Storage `documents` bucket, and Realtime publication.
- `backend-reference/04_decisions.sql` — Decisions C1–C13, V1.2.1–V1.2.6 patch 2 functions/views/grants/serialization wrappers.
- `frontend/FRONTEND_DISCOVERY.md` — Provisional frontend discovery and planning document.

### 2.2 Missing Documents (`BLOCKER`)
- **`TMS_UNIVERSAL_PRD.md`**: **Not found** anywhere in `C:\Users\user\Desktop\TMS` (no equivalent or newer PRD exists).
- **`ASSUMPTIONS_AND_RISKS.md`**: **Not found** anywhere in `C:\Users\user\Desktop\TMS`.
- **Impact:** Without these files, no product-level requirement can be marked finalized. Specifically, authentication UX, user provisioning, multi-workspace switching, audit visibility, UPI QR/deep-link UX, PDF generation, notification workflows, and offline behavior remain `OPEN DECISION` items.

---

## 3. Product Requirement Consistency Matrix

| # | Area | Backend / Design Source | Discovery (`FRONTEND_DISCOVERY.md`) | Status | Notes |
|---|---|---|---|---|---|
| 1 | Workspace ownership & Co-owner permissions | `01_schema.sql:7-10`, `02_logic.sql:529-536`, `04_decisions.sql:24-25, 86-88, 233, 320, 381, 401-412, 479, 518, 561-568, 739, 762, 799, 941, 958, 1106` | Section 1.1 | `CONFIRMED` | Max 1 owner, 1 co-owner, 1 live invite (48h). Owner-only RPCs accurately separated from member RPCs (`replace_meter` uses `app.need`). |
| 2 | Multi-workspace & provisioning | `02_logic.sql:41-44`, `04_decisions.sql:1160-1163`, `SUPABASE_CHECKLIST.md:21` | Section 2.1, Section 9 #4 | `OPEN DECISION` | `create_workspace` exists and `app.serialize()` locks all caller workspaces, but public sign-ups are off. Provisioning & multi-workspace UX need PRD. |
| 3 | Property, floor, unit & occupancy structures | `01_schema.sql:14-26`, `02_logic.sql:327-328`, `04_decisions.sql:601-614` | Section 1.2 | `CONFIRMED` | `entire`/`floor`/`room`/`mixed` property structures, `building`/`floor`/`room` unit scopes, `overlapping_occupancy`, and immutability guards match. |
| 4 | Tenant registration & onboarding | `01_schema.sql:28-37`, `02_logic.sql:319-360`, `04_decisions.sql:34-55`, `DESIGN_V1.2.6.md:118` | Section 1.3 | `CONFIRMED` | `register_tenant` (with Owner `previous` verification), `change_phone`, `add_account`, and mandatory V1.2.5 meter baseline prompt match. |
| 5 | Rent policies & billing cycles | `01_schema.sql:64-76, 115-117`, `02_logic.sql:80-86, 90-95, 197-202, 218-227, 362-388, 442-469` | Section 1.4 | `CONFIRMED` | `advance`/`arrears`, sequential cycles, `due_date = generated_on + 10`, `bill_status` view, and `guard_corrected` blocks match. |
| 6 | Payments, advance, refunds & deposits | `01_schema.sql:86-102, 161-165`, `02_logic.sql:59-73, 97-109, 160-170, 471-484`, `04_decisions.sql:501-559, 570-574, 689-755, 938-954` | Section 1.5 | `CONFIRMED` | Profile-level credit allocation, `cash_flow` view, `deposit_entries`, `refund_floor` trigger, and idempotent `req` RPCs match. |
| 7 | Electricity & common-water workflows | `01_schema.sql:49-62, 78-84`, `02_logic.sql:113-121, 229-232, 486-498`, `04_decisions.sql:440-498, 758-935` | Section 1.6 | `CONFIRMED` | `close_common_water` (`allow_estimate`), `split_water_amount`, `override_water`, and reconciliation views match. |
| 8 | Departure, exit, room change & settlement | `02_logic.sql:235-246`, `04_decisions.sql:179-224, 316-397, 418-438, 537-559, 1008-1150`, `DESIGN_V1.2.6.md:114` | Section 1.7 | `CONFIRMED` | `departure_on` = first day not occupied; `exit_preview` → `exit_account`, `transfer_unit`, `settle_account`, and `reverse_final_bill` match. |
| 9 | Meter replacement & reading corrections | `04_decisions.sql:58-80, 877-924, 1102-1156`, `CHANGELOG_V1.2.6.md:21` | Section 1.6, Section 9 #3 | `CONFIRMED` | `replace_meter` (individual only, member-accessible), `correct_reading`, `correct_meter_reading` (Owner), and `meter_reading_history` match. |
| 10 | Tenant documents & private Storage | `01_schema.sql:107-110`, `03_security.sql:25, 49-54`, `04_decisions.sql:21-22` | Section 1.8 | `CONFIRMED` (with note) | 5MB max, `jpg/jpeg/png/pdf`, `<workspace>/<tenant>/<file>`. Note: SQL has **no DELETE** policy on `documents` or `storage.objects` — only `archived_at` update. |
| 11 | Tenant Portal & token revocation | `01_schema.sql:104-106, 122`, `04_decisions.sql:6-7, 83-84, 140-156, 576-589, 1207-1230` | Section 1.8, Section 8 | `CONFLICT` / Gap | SQL functions (`portal_view`, `portal_issue`, `portal_current`, `portal_rate_hit`) exist, **but Edge Function source (`index.ts`) is missing from repo**. |
| 12 | Audit history & correction visibility | `03_security.sql:2-9, 16, 19-20`, `04_decisions.sql:623-629, 967-973` | Section 1.9, Section 9 #2 | `OPEN DECISION` | `audit_log` and `correction_requests` have **no `authenticated` SELECT policy**. Specialized correction tables are readable. |
| 13 | WhatsApp sharing & UPI payment UX | `04_decisions.sql:86-88, 577` | Section 4, Section 9 #5-6 | `OPEN DECISION` | `workspaces.upi_id` / `upi_name` exist; client-side QR/deep-link and WhatsApp share behavior require PRD confirmation. |
| 14 | English & Simple Hindi support | `01_schema.sql:29` (`language in ('en','hi')`) | Section 3.6, Section 6 | `CONFIRMED` (UI scope pending PRD) | Backend stores `en`/`hi` on `tenant_profiles`; full landlord UI i18n is a frontend requirement. |
| 15 | Mobile-first usability for non-technical landlords | `DESIGN_V1.2.6.md:118` | Section 2, Section 3 | `RECOMMENDATION` | Mobile-first 4-tab layout and progressive disclosure are well-aligned; final UX flows await PRD. |

---

## 4. Confirmed Backend / Frontend Compatibility Findings

1. **`CONFIRMED` — Zero client-side financial math:** Backend views (`bill_status`, `cash_flow`, `water_reconciliation`, `water_amount_reconciliation`, `meter_reading_history`) and preview RPCs (`exit_preview`, `reading_impact`, `deactivation_preview`) provide all computed totals, balances, statuses, and impact previews.
2. **`CONFIRMED` — Exact 11 idempotent (`req uuid`) RPCs:** `record_payment`, `refund_advance`, `split_water_amount`, `record_deposit`, `adjust_deposit`, `settle_account` (optional `req`), `correct_bill_charge`, `correct_water_share`, `correct_common_reading`, `replace_meter`, and `correct_meter_reading`. All other mutations lack `req uuid` and require UI submit-locking.
3. **`CONFIRMED` — `replace_meter` permission:** `04_decisions.sql:880` calls `app.need(mt.workspace_id)`, allowing both Owner and Co-owner to replace individual meters.
4. **`CONFIRMED` — Field-specific date validation:** `FRONTEND_DISCOVERY.md` Section 4.1 accurately reflects SQL constraints (including `set_rent_policy` `period_already_billed` semantics and `add_reading` / `refund_advance` optional `on_` parameters).
5. **`CONFIRMED` — Workspace write serialization:** `04_decisions.sql:1160-1187, 1256-1260` serializes all 44 public write RPCs and directly writable tables (`properties`, `floors`, `units`, `tenant_profiles`, `documents`, `workspaces`, `meters`, `meter_units`) via `app.serialize()`.

---

## 5. Conflicts and Incorrect Assumptions

1. **`CONFLICT` / Missing Contract — Portal Edge Function (`index.ts`) absent:** `CHANGELOG_V1.2.6.md:2` and `TEST_RESULTS.md:22, 495-509` test `index.ts`, but the file is not in `backend-reference/` or elsewhere in the repo. The frontend cannot implement `PortalRepo` against the real Edge Function without its route/payload contract.
2. **`CONFIRMED` Gap — `swap_units` and `reverse_payment` in `04_decisions.sql:1175-1176`:** Both names appear in the `app.serialize()` wrapper list, but neither function is defined in `01_schema.sql`–`04_decisions.sql`, and `DESIGN_V1.2.6.md:67` explicitly states room swaps are done by moving one tenant through a vacant unit. **Resolution:** Do not expose `swap_units` or `reverse_payment` in the frontend.
3. **`CONFIRMED` Constraint — Document deletion:** `03_security.sql:25, 49-54` grants `INSERT`/`UPDATE` on `documents` and `SELECT`/`INSERT` on `storage.objects` (`documents` bucket), with **no `DELETE` policy**. **Resolution:** Frontend must implement document removal as soft-archiving (`archived_at`), not file deletion.
4. **`CONFIRMED` Limitation — No `audit_log` read access:** `03_security.sql:19-20` excludes `audit_log` from `member_read`. Frontend cannot build a general `audit_log` viewer without a backend RLS/RPC addition.
5. **`CONFIRMED` Risk — Local tests do not prove Supabase readiness:** `SUPABASE_CHECKLIST.md:1` and `TEST_RESULTS.md:1` explicitly state nothing has run on a real Supabase project.

---

## 6. Open Product Decisions and Recommendations

| # | Decision | Plain-Language Meaning & Why It Matters | Options | Architect Recommendation | Blocks Milestone? |
|---|---|---|---|---|---|
| 1 | **Auth method & provisioning** | How landlords log in and get their first account when public sign-ups are off (`SUPABASE_CHECKLIST.md:21`). | A) Email + Password<br>B) Email/Phone OTP<br>C) Magic Link | **Option A or B** (Phone/Email OTP is easiest for non-technical Indian landlords). Keep `AuthRepo` abstract in M1. | **M2+** (M1 uses mock auth) |
| 2 | **Multi-workspace support** | Can one user own/co-own multiple workspaces? Determines if a workspace switcher is needed. | A) Single workspace per user<br>B) Multi-workspace switcher | **Option B** (`04_decisions.sql:1162` already loops over multiple `workspace_id`s). | **M1** (header layout) — keep slot ready |
| 3 | **Audit log vs correction history** | Should landlords see raw `audit_log` or only readable correction tables? | A) Readable correction tables only<br>B) Add backend RPC for `audit_log` | **Option A** for V1.2.6 (no backend change needed; `reading_corrections`, `financial_corrections`, `bill_reversals`, etc. are already readable). | **M5 / M6** |
| 4 | **`swap_units` & `reverse_payment`** | Confirm these unimplemented wrapper names stay out of UI. | A) Omit from UI<br>B) Implement in SQL | **Option A** (use `transfer_unit` via vacant unit per `DESIGN_V1.2.6.md:67`). | **M5** |
| 5 | **Tenant Portal UPI QR & deep-link** | Should `/portal/:token` render a scannable UPI QR and `upi://pay` link or just text? | A) Text copy only<br>B) Client-side UPI QR + `upi://pay` deep-link | **Option B** (zero backend change; `upi_id` & `upi_name` are already returned by `portal_view`). | **M3** |
| 6 | **PDF bills & receipts** | Do landlords/tenants need downloadable PDF bills/receipts? | A) Web view + browser print/share<br>B) Client-side PDF generation | **Option A** for V1.2.6 (avoids heavy PDF libraries in mobile bundle). | **M3 / M4** |
| 7 | **WhatsApp / SMS sharing** | Manual share sheet (`wa.me` / Web Share API) vs automated backend messaging? | A) Manual share sheet<br>B) Automated WhatsApp API | **Option A** (no backend/API credentials required). | **M3 / M4** |
| 8 | **Offline / poor-connectivity** | Behavior when landlords read meters in basements without signal. | A) Online-only with retry + `request_id`<br>B) Offline write queue | **Option A** for V1.2.6 (offline write queues risk conflicts with `app.serialize()`, monotonic readings, and sequential billing). | **M1** (PWA config) — cache shell/reads only |
| 9 | **Data retention & permanent purge** | `DESIGN_V1.2.6.md:120` leaves permanent purge undecided. | A) Only reversible `deactivate_workspace` / `restore_workspace` | **Option A** (matches backend V1.2.6). | **M6** |

---

## 7. Recommended Frontend Technology Stack (with Justification)

| Layer | Recommended Choice | Verdict & Reasoning |
|---|---|---|
| **Language** | **TypeScript (strict)** | Essential for 1:1 DTO alignment with `01_schema.sql`–`04_decisions.sql` and repository interfaces. |
| **UI & Build** | **React + Vite** | **Next.js / SSR is NOT needed.** The app is an authenticated landlord tool plus a client-rendered tokenized portal (`/portal/:token`) with no SEO requirement. Vite produces a fast, lightweight bundle ideal for Cloudflare Workers Static Assets. |
| **Styling** | **Tailwind CSS** | Rapid mobile-first layout, consistent `>= 44px` touch targets, and clean design tokens without runtime CSS-in-JS overhead. |
| **Routing** | **React Router** | Clean separation between public routes (`/login`, `/invite`, `/portal/:token`) and authenticated workspace routes. Requires Cloudflare SPA fallback (`not_found_handling: "single-page-application"`). |
| **Server State** | **TanStack Query** | Standardizes loading/error/refetch states for views and RPCs; makes disabling optimistic updates on financial writes trivial. |
| **Forms** | **React Hook Form + Zod** | Minimal re-renders on mobile, clean integration with `i18n/errorCodes.ts` and field-specific IST date/numeric validation. *(Defer installing until M2 if M1 has no complex forms, or include in M1 foundation.)* |
| **PWA** | **`vite-plugin-pwa` (shell-only)** | Enables "Add to Home Screen" for landlords on smartphones. **Do not** enable offline mutation queueing in V1.2.6. |
| **i18n** | **Typed JSON dictionaries (`en.json`, `hi.json`, `errorCodes.ts`)** | Simple, zero-bloat runtime toggle (`en` / Simple `hi`), `Asia/Kolkata` dates, and `Intl.NumberFormat('en-IN')` currency formatting. |
| **Backend SDK** | **`@supabase/supabase-js` (M6 / adapter only)** | Keep out of UI components; isolate inside `services/supabase/`. |
| **Hosting** | **Cloudflare Workers Static Assets** | Fast global edge delivery for Vite static output, matching `README.md`. |

---

## 8. Security and Integration Boundaries

Verified against `03_security.sql`, `04_decisions.sql`, and `SUPABASE_CHECKLIST.md`:
1. **No `service_role` in frontend:** `04_decisions.sql:1243-1253` revokes all `service_role` table/view/sequence writes; only the Portal Edge Function uses `service_role` for the 4 portal RPCs. Frontend uses the `anon`/publishable key + user JWT only.
2. **Backend-only financial math:** All bill totals, splits, allocations, deposits, and refunds are read from views/RPCs (`bill_status`, `cash_flow`, `exit_preview`, etc.).
3. **RLS & RPC enforcement:** Frontend `OwnerOnlyGate` is purely UX convenience; `app.is_owner()` and `app.member()` enforce authorization in PostgreSQL.
4. **Private Storage & Signed URLs:** `documents` bucket is `public = false` (`03_security.sql:50`). Never construct public URLs; use short-lived signed URLs.
5. **PII protection:** Tenant portal uses opaque `linkId.version.HMAC` tokens (`portal_links`); never put names, phones, or amounts in URL query strings.
6. **Idempotency & Retries:** Attach a persistent `request_id` UUID (per form session) for the 11 supported RPCs; lock submit buttons for all other mutations.
7. **Staging Gate:** Production security cannot be claimed until all 23 items in `docs/SUPABASE_CHECKLIST.md` pass on a real Supabase project.

---

## 9. Detailed Milestone 1 Plan (Foundation Only — Do Not Implement Yet)

**Explicitly Out of Scope for Milestone 1:** Real Supabase connection, real authentication, real billing/payment/meter/water/exit logic, document uploads, Portal Edge Function calls, and Cloudflare deployment. All Milestone 1 tasks are **safe to complete before Supabase staging**.

| Task | Purpose | Expected Files / Modules | Dependencies | Acceptance Criteria | Verification Method |
|---|---|---|---|---|---|
| **1.1 Project Initialization** | Scaffold React + Vite + strict TS + Tailwind + ESLint/Vitest | `frontend/package.json`, `vite.config.ts`, `tsconfig.json`, `index.html` | Node 22 | App builds cleanly; strict TS & lint pass | `npm run build`, `npm run lint`, `npx tsc --noEmit` |
| **1.2 Design Tokens & `AppShell`** | Mobile-first single-column frame (`max-w-[480px]`), `>=44px` touch targets, sticky header, 4-tab bottom nav | `src/styles/tokens.css`, `src/components/layout/AppShell.tsx`, `BottomNav.tsx`, `TopHeader.tsx` | Task 1.1 | Renders cleanly at 360px–480px mobile width with 4 tabs (*Home, Properties, Tenants, Money*) + Settings access | Visual/DOM test at 375px viewport |
| **1.3 Routing & Route Guards** | Separate public routes (`/login`, `/invite`, `/portal/:token`) from authenticated workspace routes | `src/app/router.tsx`, `src/screens/*` (placeholder shells) | Task 1.2 | Navigating all routes works; unauthenticated users redirect to `/login`; `/portal/:token` renders without landlord nav | Router unit tests |
| **1.4 English & Simple Hindi i18n** | Externalized `en`/`hi` dictionaries, `errorCodes.ts`, INR (`en-IN`) & IST (`Asia/Kolkata`) formatters | `src/i18n/en.json`, `hi.json`, `errorCodes.ts`, `src/domain/format.ts` | Task 1.1 | Language toggle switches all shell/placeholder copy live; key parity check passes | Unit test verifying `en.json` & `hi.json` have identical keys |
| **1.5 Domain Types & Repo Interfaces** | Backend-aligned TypeScript DTOs and repository interfaces (`WorkspaceRepo`, `PropertyRepo`, `TenantRepo`, `BillingRepo`, `MoneyRepo`, `MeterRepo`, `PortalRepo`, `AuthRepo`) | `src/services/types.ts`, `src/services/repositories.ts`, `src/app/ServiceContext.tsx` | Task 1.1 | Zero Supabase imports in `screens/` or `components/`; interfaces match `01_schema.sql`–`04_decisions.sql` | `tsc --noEmit` + import-boundary lint check |
| **1.6 Mock Repository & Seed Data** | Deterministic in-memory state covering Owner/Co-owner roles, properties, active/exited/pending tenants, bills, meters, and error simulation | `src/services/mock/*.ts`, `src/services/mock/seed.ts` | Task 1.5 | Switching Owner vs Co-owner gates Owner-only placeholders; simulated latency & error triggers work | Unit tests on mock repositories |
| **1.7 UI Feedback States** | Reusable `EmptyState`, `SkeletonList`, `ErrorBanner`, and `UnauthorizedState` components | `src/components/feedback/*` | Tasks 1.2, 1.4 | All 4 states render localized EN/HI copy and map sample SQL error codes cleanly | Component unit tests (Vitest + Testing Library) |

---

## 10. Milestone 1 Acceptance Criteria

1. `npm run lint`, `npx tsc --noEmit`, `npm run test`, and `npm run build` all pass with zero errors.
2. Zero financial calculations (rent, bill totals, water splits, allocations, deposits, refunds) exist in `src/components/` or `src/screens/`.
3. Zero hardcoded user-facing English/Hindi strings exist outside `src/i18n/`.
4. Zero Supabase SDK calls or credentials exist in `frontend/`.
5. All 4 primary tabs, placeholder sub-routes, `/portal/:token` isolation, and EN/HI switching work end-to-end against `services/mock/`.

---

## 11. Blockers and Dependencies

| Blocker | Impacts | Owner / Action Needed |
|---|---|---|
| **Missing `TMS_UNIVERSAL_PRD.md` & `ASSUMPTIONS_AND_RISKS.md`** | Final product approval; M2–M6 scope & UX decisions | Product owner to add both documents to `docs/` |
| **Missing Portal Edge Function source (`index.ts`)** | M3 (`PortalRepo` real integration) | Backend/repo owner to add Edge Function source or API contract |
| **Unverified real Supabase staging (`SUPABASE_CHECKLIST.md`)** | M6 (`services/supabase/` integration & launch) | Run all 23 checklist items on a real staging Supabase project |

---

## 12. Final Readiness Assessment

**Decision: `CONDITIONALLY READY — SPECIFIC DECISIONS REQUIRED`**

- **Why not `READY FOR MILESTONE 1` unconditionally?** Because `TMS_UNIVERSAL_PRD.md` and `ASSUMPTIONS_AND_RISKS.md` are missing from the repository, leaving product-level requirements (auth method, multi-workspace UX, provisioning, portal UPI UX, offline expectations, and audit visibility) unconfirmed.
- **Why not `NOT READY`?** Because the V1.2.6 patch 2 backend SQL reference is complete and internally consistent, `frontend/FRONTEND_DISCOVERY.md` accurately models it, and **Milestone 1** is strictly a mock-first architectural foundation that can be built safely without locking in any of the pending product decisions.
