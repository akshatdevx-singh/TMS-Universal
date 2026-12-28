# TMS Universal (V1.2.6) — Frontend Discovery & Planning

> **Status: PROVISIONAL FRONTEND PLAN**
> This document was prepared solely from the currently available project files (`docs/DESIGN_V1.2.6.md`, `docs/CHANGELOG_V1.2.6.md`, `docs/SUPABASE_CHECKLIST.md`, `docs/TEST_RESULTS.md`, and `backend-reference/01_schema.sql`–`04_decisions.sql`). `TMS_UNIVERSAL_PRD.md` and `ASSUMPTIONS_AND_RISKS.md` are not yet available; no missing product requirements have been invented, and open questions are explicitly flagged in Section 9.

---

## 1. Application Understanding

TMS Universal is a multi-tenant property and tenancy management system tailored for Indian landlords (with `Asia/Kolkata` business-date semantics, INR currency, UPI collection support, Aadhaar/ID document storage, and English/`en` + Hindi/`hi` tenant language preferences).

### 1.1 Workspace & User Roles
- **Workspaces (`workspaces`)**: Each landlord business operates inside a workspace with a `name`, optional `upi_id` and `upi_name`, and soft-deletion lifecycle (`deleted_at`, `deleted_by`).
- **Roles (`workspace_members`)**:
  - **Owner (`owner`)**: Exactly one per workspace. Full access to all workspace operations, plus exclusive authority over:
    - Inviting a Co-owner (`invite_co_owner`, max 1 co-owner, max 1 live invitation with 48-hour expiry).
    - Transferring ownership to the Co-owner (`transfer_ownership`).
    - Setting workspace UPI details (`set_upi`).
    - Deactivating (`deactivate_workspace` after `deactivation_preview`) and restoring (`restore_workspace`) the workspace.
    - Re-registering/verifying a previously seen tenant (`register_tenant` with `previous` tenant ID and verification note).
    - Financial corrections and reversals: `correct_bill_charge`, `correct_water_share`, `correct_common_reading`, `correct_meter_reading`, `correct_opening_credit`, `reverse_final_bill`, `correct_final_reading`, `correct_final_water_share`, `adjust_deposit`.
  - **Co-owner (`co_owner`)**: At most one per workspace (`accept_invitation`). Can perform all day-to-day property, tenant, meter, billing, payment, deposit receipt, exit, room-change, and portal-link operations, but cannot execute Owner-only actions above.
- **Serialization**: In V1.2.6 (including patches 1 & 2), all write RPCs and direct table writes (`properties`, `floors`, `units`, `tenant_profiles`, `documents`, `workspaces`, `meters`, `meter_units`) acquire the caller's workspace advisory lock (`app.serialize()`) in workspace-ID order. The UI must handle brief lock waits gracefully and prevent accidental double-submissions (passing idempotency `request_id` UUIDs on the RPCs that support them, and locking submit controls on all other mutations).

### 1.2 Properties, Floors & Units
- **Properties (`properties`)**: Hold address fields (`address`, `city`, `state`, `pin`), `description`, `structure` (`entire`, `floor`, `room`, `mixed`), default `elec_rate`, `water_rate`, and `archived_at`.
  - Changing `structure` is guarded (`app.guard_structure`) if active unarchived units conflict with the new structure.
  - Rates can only be updated via `set_property_rates` (which records `rate_history` and clears account-level rate overrides).
- **Floors (`floors`)**: Ordered (`sort`) floors belonging to a property.
- **Units (`units`)**: Belong to a property (and a `floor_id` unless `scope = 'building'`).
  - `scope`: `building` | `floor` | `room`. Overlapping active occupancy across building/floor/room scopes on the same property is blocked (`overlapping_occupancy`).
  - `default_rent`: Baseline monthly rent.
  - `elec_mode`: `meter` | `manual` | `fixed` (with `elec_fixed`) | `included`.
  - `water_mode`: `meter` | `common` | `manual`.
  - `property_id`, `floor_id`, `scope` are immutable once accounts or meter assignments exist; `elec_mode`/`water_mode` and archiving are blocked while occupied.

### 1.3 Tenant Onboarding & Management
- **Tenant Profiles (`tenant_profiles`)**: Scoped to a single `property_id` (`one profile = one property`). Stores `full_name`, `language` (`en` | `hi`), `address`, `occupation`, `emergency_contact`, `notes`, `archived_at`.
- **Phones (`tenant_phones`)**: `primary` (required) and optional `additional` slots, validated as 10–15 digits (`^[1-9][0-9]{9,14}$`), unique among active phones in the workspace. Managed via `register_tenant` and `change_phone`.
- **Onboarding & Account Creation (`add_account`)**:
  - Links a tenant profile to a vacant unit with `joined_on`, `billing_anchor` (`>= joined_on`), `rent`, `occupants` (`>= 1`), optional `opening` balance (> 0 creates an `opening` bill; < 0 creates a non-cash `opening_credit`), optional `deposit` (> 0 creates an `opening` `deposit_entries` row), and initial meter readings (`elec_start`, `water_start`) if the unit uses individual meters.
  - **Locked Onboarding Rule (V1.2.5)**: The UI must display the exact guidance for meter baselines: *"Enter the reading that was on the meter on this date. If you don't know it, choose today."*

### 1.4 Rent Accounts & Billing
- **Rent Accounts (`rent_accounts`)**: Statuses `active`, `settlement_pending`, `closed`. Tracks `exited_on`, `departure_on`, `refund_due`, `transferred_from`.
- **Rent Policies (`rent_policies`)**: Effective-dated `advance` or `arrears` at workspace default or account override level (`set_rent_policy`). Cannot rewrite already-billed periods.
- **Billing Cycles (`bills` & `bill_lines`)**:
  - Period `n` runs from `anniversary(billing_anchor, n-1)` to `anniversary(billing_anchor, n) - 1`.
  - `arrears` is ready the day after period end; `advance` is ready on period start. `due_date = generated_on + 10 days`.
  - Periods must be billed strictly in order (`generate_bill` accepts `cycle`, optional `elec_manual`, `water_manual`, `maint`, `other`).
  - Bill kinds: `cycle`, `opening`, `transfer`, `final`, `adjustment`.
  - Line kinds: `rent`, `electricity`, `water`, `maintenance`, `other`, `opening`, `transfer`.
  - `bill_status` view computes `total`, `paid`, `balance`, `pay_status` (`paid` | `partial` | `pending` | `cancelled`), and `overdue` boolean.
  - Edits (`edit_bill`) and cancellations (`cancel_bill`, newest metered bill first, with optional per-payment refunds) are blocked once a bill has financial corrections (`app.guard_corrected`).

### 1.5 Payments, Refunds & Deposits
- **Payments (`payments` & `payment_allocations`)**:
  - Credit lives on the **tenant profile** and allocates automatically (`app.allocate`) to the chosen account first, then oldest unpaid active bills across the tenant's accounts. Excess remains as tenant **advance**.
  - Sources: `received` (cash in, `mode`: `cash` | `upi` | `bank`), `opening_credit`, `prepaid_adjustment`, `correction_credit`, `deposit`, `transfer`.
  - Corrections: `edit_payment` (if `received` and not marked incorrect), `mark_incorrect` (if no refunds), `refund_advance` (cash out, subject to `app.refund_floor` date rules and no unresolved water).
  - `cash_flow` view tracks actual cash in (`received` payments + `deposit_entries` receipts) and cash out (`refunds` + `deposit_refunds`).
- **Deposits (`deposit_entries` & `deposit_refunds`)**:
  - `record_deposit` (cash receipt), `adjust_deposit` (Owner-only positive/negative adjustment with reason).
  - At exit, deposit is applied to dues first; remaining deposit becomes `refund_due` until settled.

### 1.6 Electricity & Water Management
- **Meters (`meters`, `meter_units`, `meter_readings`)**:
  - Individual meters (`electricity` or `water`) and shared common water meters (`utility = 'water'`, `is_common = true`).
  - `meter_units` uses `[start, end)` `daterange` defaulting to India date. Direct writes to `closing_reading_id` are blocked.
  - `add_reading` enforces monotonic dates and non-decreasing values.
  - `replace_meter` (available to any workspace member — Owner or Co-owner — via `app.need`, unlike Owner-only financial corrections) retires an individual meter with a closing reading and installs a new one with an opening reading on day `D` (common meters cannot be replaced).
  - Reading corrections: `reading_impact` previews affected bills; `correct_reading` works if no bills depend on it; `correct_meter_reading` (Owner-only, individual meter) restates or adjusts affected live bills and logs `reading_corrections` (both original and effective values visible in `meter_reading_history`).
- **Common & Manual Water (`water_batches`, `water_shares`, `water_variances`)**:
  - `close_common_water`: Closes one segment per call, splitting consumption by `occupants × days` within both `unit_occupancy` and `meter_units` using largest-remainder (`app.split`). If occupancy changed without a reading, requires explicit `allow_estimate = true` (labels share `'estimated allocation'`).
  - `split_water_amount`: Splits a manual property water bill total across selected active accounts by occupant count.
  - `override_water` (before billing), `correct_water_share` (Owner, after billing), `correct_common_reading` (Owner, re-splits affected periods).
  - `water_reconciliation` and `water_amount_reconciliation` views track meter/batch totals vs tenant shares vs `water_variances`.

### 1.7 Tenant Exit & Room Changes
- **Departure (`set_departure`, `cancel_departure`)**: `departure_on` is the **first day NOT occupied** (e.g., staying through 10 Dec = `11 Dec`). Must be recorded before exit or room change; blocks billing periods starting on/after `departure_on`.
- **Exit (`exit_preview` → `exit_account`)**:
  - Requires common water closed up to exit date and actual closing readings on `departure_on` for individually metered utilities.
  - Cancels any advance cycle bill starting on/after `departure_on` (carrying manual/one-off lines), requires explicit `final_rent` if an unbilled period exists before `departure_on` (else must be `0`), and requires explicit `prepaid_credit` decision (capped at rent paid on overlapping advance bill).
  - Applies advance and deposit; moves account to `settlement_pending` (if dues, `refund_due`, or advance remain) or `closed`.
- **Room Change (`transfer_unit`)**: Same water/departure prerequisites; closes old account (deposit stays on old account until refunded, unit freed immediately), creates new account on target unit in the same property, and transfers unpaid balance via `account_transfers` + `transfer` payment/bill.
- **Settlement (`settle_account`)**: Collects remaining dues or refunds remaining deposit + advance in one cash transaction, closing the account and archiving the tenant profile (`app.maybe_archive`) if no active accounts or advance remain.
- **Final Bill Reversal & Corrections (Owner)**: `reverse_final_bill`, `correct_final_reading`, `correct_final_water_share`.

### 1.8 Documents & Tenant Portal
- **Documents (`documents` + `documents` Storage bucket)**:
  - Private bucket; path `<workspace_id>/<tenant_id>/<file>`; max 5 MB; allowed MIME types: `image/jpeg`, `image/png`, `application/pdf`.
  - Document kinds: `aadhaar_front`, `aadhaar_back`, `id_front`, `id_back`, `photo`, `agreement`.
- **Tenant Portal (`portal_links` + Edge Function)**:
  - Authenticated landlord/co-owner requests Edge Function (`portal_issue` / `portal_current`) to generate/view a tokenized link (`linkId.version.HMAC`, only SHA-256 stored) or `revoke_portal_link`.
  - Public tenant view (`portal_view`, rate-limited by IP and link via `portal_rate_hit`) returns tenant name, workspace `upi_id`/`upi_name`, accounts with dues/active bills/bill lines, and transaction history.

### 1.9 Audit History & Permissions
- `audit_log` automatically captures `INSERT`/`UPDATE`/`DELETE` (`actor`, `table_name`, `action`, `old_row`, `new_row`) for all domain tables.
- Specialized audit/correction tables: `reading_corrections`, `bill_reversals`, `credit_reversals`, `share_corrections`, `financial_corrections`, `meter_replacements`, `tenant_verifications`.
- `audit_log` and `correction_requests` do not have `member_read` policies in `03_security.sql` / `04_decisions.sql` (see Section 9 for unresolved visibility question).

---

## 2. Proposed Screen & Navigation Map

Designed around a **4-tab bottom navigation bar** on mobile plus a **More / Settings** hub, keeping primary daily tasks (checking dues, recording payments, generating bills, reading meters) within 1–2 taps, and isolating public/auth routes cleanly.

### 2.1 Public & Onboarding Routes
- **Sign In / Auth Screen** (`/login`) — Authentication method (email/password, OTP, or magic link) is undecided until provisioning requirements are confirmed (public sign-ups disabled per `SUPABASE_CHECKLIST.md`).
- **Accept Co-Owner Invitation** (`/invite?token=...`) — Preview workspace invitation and accept (`accept_invitation`).
- **Workspace Gate / Create Workspace** (`/workspace/select` or `/workspace/new`) — Switch active workspace, create first workspace (`create_workspace`), or restore a deactivated workspace (Owner only, `restore_workspace`).
- **Tenant Portal (Public, Tokenized)** (`/portal/:token`) — Standalone mobile-first read-only view for tenants showing total due, UPI payment details (`upi_id` / `upi_name`), itemized bills, and payment/deposit/refund history.

### 2.2 Main App Navigation (Authenticated Workspace)

```
Bottom Navigation (4 Primary Tabs)
├── 1. Home (Dashboard)
│   ├── Workspace Summary & Action Alerts (Overdue bills, Ready-to-bill cycles, Pending settlements, Unclosed water)
│   ├── Cash Flow Summary (Collections vs Refunds)
│   └── Quick Actions (Record Payment, Add Meter Reading, Generate Bills)
├── 2. Properties & Units
│   ├── Property List → Property Detail
│   │   ├── Floors & Units Grid (Vacant / Occupied / Departure Scheduled)
│   │   ├── Unit Detail (Occupancy history, Assigned meters, Fixed charges, Archive/Edit)
│   │   ├── Property Settings & Rates (Address, Structure, Elec/Water rates)
│   │   └── Meters & Common Water Hub
│   │       ├── Individual & Common Meters List
│   │       ├── Meter Detail (Reading history with corrections, Replace Meter)
│   │       ├── Close Common Water Wizard
│   │       ├── Split Manual Water Wizard
│   │       └── Water Reconciliation View
├── 3. Tenants & Accounts
│   ├── Tenant List (Filter: Active / Settlement Pending / Archived; Search by Name/Phone/Unit)
│   ├── Register Tenant + Onboard Account Wizard
│   ├── Tenant Profile Detail
│   │   ├── Overview (Phones, Language `en`/`hi`, Emergency Contact, Portal Link Share/Revoke)
│   │   ├── Documents Tab (Upload/View Aadhaar, ID, Photo, Agreement)
│   │   └── Rent Accounts List → Account Detail
│   │       ├── Bills Tab (Generate Bill, Bill Detail, Edit/Cancel Bill, Owner Corrections)
│   │       ├── Payments & Advance Tab (Record Payment, Edit/Mark Incorrect, Refund Advance)
│   │       ├── Deposit Tab (Record Deposit, Owner Adjust Deposit, Deposit History)
│   │       ├── Account Settings (Rent, Occupants, Policy, Account Rates)
│   │       └── Exit / Room Change / Settle Flows
│   │           ├── Set / Cancel Departure Date
│   │           ├── Exit Account Wizard (with `exit_preview`)
│   │           ├── Room Change (`transfer_unit`) Wizard
│   │           ├── Settle Account Wizard (`settle_account`)
│   │           └── Owner Final Bill Reversal / Final Utility Corrections
└── 4. Billing & Money
    ├── Bills Queue (Ready to Bill, Pending/Partial, Overdue, All)
    ├── Payments & Cash Flow Ledger (Collections, Refunds, Deposit Receipts/Refunds)
    └── More / Workspace Settings (accessible from header avatar or 5th "More" tab if preferred)
        ├── Workspace Profile & UPI Setup (Owner)
        ├── Team & Invitations (Owner: Invite Co-owner, Transfer Ownership)
        ├── Default Rent Policy (`advance` / `arrears`)
        ├── Language Toggle (English / Simple Hindi)
        ├── Correction & Activity History (Financial/Reading/Share corrections)
        └── Deactivate Workspace (Owner: `deactivation_preview` + name confirmation)
```

---

## 3. Proposed Mobile UI/UX Direction

### 3.1 Mobile-First Layout
- **Single-column card layout** (`max-width: 480px` centered on desktop/tablet, full-width on mobile) with `16px` horizontal gutters and generous touch targets (`>= 44px` height on all buttons, list rows, and inputs).
- **Sticky top bar** with workspace/property switcher, back navigation on sub-screens, and language toggle (`EN / हिं`).
- **Sticky bottom action bar** on wizards and detail screens (e.g., primary CTA *"Record Payment"* or *"Generate Bill"* anchored above the safe area).
- **Progressive disclosure**: Hide advanced/Owner-only correction actions behind an explicit *"Corrections / Owner Actions"* menu or bottom sheet so everyday landlord workflows stay uncluttered.

### 3.2 Dashboard Structure
Designed to answer the landlord's top 3 daily questions in 5 seconds:
1. **"How much money is pending / collected this month?"** — Top KPI strip: *Total Due*, *Overdue Count*, *This Month Collected* (with *Refunds* subtext).
2. **"What needs my attention today?"** — Actionable task cards:
   - *Cycles Ready to Bill* (tap to open pre-filled `generate_bill` sheet).
   - *Overdue Bills* (tap to view tenant / share portal link / record payment).
   - *Settlements Pending* (exited tenants awaiting final payment or deposit refund).
   - *Unbilled / Unclosed Common Water* (alerts when common water needs closing).
3. **"Quick Actions"** — 2–3 prominent buttons: *Record Payment*, *Enter Meter Reading*, *Add Tenant*.

### 3.3 Navigation Pattern
- **Bottom Tab Bar** (4 tabs: *Home*, *Properties*, *Tenants*, *Money*) for top-level switching without losing context.
- **Stack Navigation** for drill-downs (e.g., *Tenants → Tenant Detail → Account Detail → Bill Detail*).
- **Bottom Sheets / Drawers** for quick single-step actions (*Record Payment*, *Add Reading*, *Set Departure Date*, *Share Portal Link*) and **Multi-step Wizards** with a clear step indicator (`Step 1 of 3`) for complex flows (*Tenant Onboarding*, *Exit Account*, *Room Change*, *Replace Meter*).

### 3.4 Forms & Input Design
- **Numeric keyboards** (`inputmode="decimal"` / `inputmode="numeric"`) for rent, meter readings, phone numbers, and amounts, with INR (`₹`) prefix and Indian number formatting (`1,00,000`).
- **Inline business-rule hints**:
  - Meter baseline onboarding: Display the mandatory V1.2.5 copy verbatim (*"Enter the reading that was on the meter on this date. If you don't know it, choose today."*).
  - Departure date: Explicit helper text explaining *"First day the tenant is NOT in the room (e.g., if leaving on 10 Dec night, select 11 Dec)."*
  - Destructive/Owner actions: Require a non-empty `reason` field and show impact previews (`exit_preview`, `reading_impact`, `deactivation_preview`) before confirmation.
- **Idempotency protection**: Disable submit buttons immediately on tap and show a spinner on all mutations. For RPCs that accept a `req` (`request_id`) UUID, reuse the same `request_id` across network retries so double-taps or retries never create duplicate records.

### 3.5 Empty, Loading & Error States
- **Empty states**: Friendly icon + plain-language explanation + single primary CTA (e.g., *"No properties yet — Add your first property"*).
- **Loading states**: Skeleton cards matching list/detail layouts; optimistic UI is **avoided** for financial writes because server-side serialization locks and allocation rules determine exact balances.
- **Error states**: Map PostgreSQL/RPC error codes (e.g., `close_water_period_first`, `previous_period_unbilled`, `reading_lower_than_previous`, `owner_only`, `request_id_reused`, `overlapping_occupancy`) to clear, actionable English and Simple Hindi messages—never raw SQL error strings.

### 3.6 English & Simple Hindi Language Support
- Instant runtime switch between **English (`en`)** and **Simple Hindi (`hi`)** in the app header/settings, persisted per user/device.
- Tenant profile `language` (`en` | `hi`) also drives the default language of the **Tenant Portal** link view.
- Use everyday conversational Hindi (Hinglish-friendly Devanagari, e.g., *"किराया (Rent)"*, *"बिजली मीटर (Electricity Meter)"*, *"जमा राशि (Deposit)"*, *"बाकी राशि (Balance Due)"*) rather than formal legal/Sanskritized Hindi, since primary users are non-technical landlords.

---

## 4. Reusable Component Inventory

| Category | Components | Purpose & Key Props/Behavior |
|---|---|---|
| **Layout & Navigation** | `AppShell`, `BottomNav`, `TopHeader`, `PropertySwitcher`, `StepWizard`, `BottomSheet` | Mobile-first frame, 4-tab nav, multi-step wizard progress, modal action sheets |
| **Data Display** | `SummaryKpiCard`, `StatusBadge`, `CurrencyText`, `DateBadge`, `TimelineList`, `KeyValueRow` | INR formatting (`₹`), `paid`/`partial`/`pending`/`overdue`/`settlement_pending` badges, IST date formatting |
| **Domain Cards** | `PropertyCard`, `UnitTile`, `TenantRow`, `BillCard`, `BillLineItem`, `PaymentRow`, `MeterCard` | Compact mobile cards with primary status, due amount, and single-tap drill-down |
| **Forms & Inputs** | `MoneyInput`, `PhoneInput`, `MeterReadingInput`, `DatePickerIST`, `ReasonTextarea`, `SelectModeChips` | `cash`/`upi`/`bank` chips, 10–15 digit phone validation, field-specific IST date bounds matching each backend RPC's constraints (no global `<= today` restriction) |
| **Feedback & Guards** | `EmptyState`, `SkeletonList`, `ErrorBanner`, `ImpactPreviewDialog`, `OwnerOnlyGate`, `ConfirmDangerModal` | Maps backend error codes; hides/disables Owner-only actions for Co-owners; renders `exit_preview`/`reading_impact`/`deactivation_preview` |
| **Documents & Portal** | `DocumentUploader`, `DocumentThumbnail`, `PortalShareSheet`, `UpiPayCard` | 5MB JPG/PNG/PDF validation, signed URL preview, WhatsApp/Copy share for portal link, UPI ID/name display (QR / deep-link behavior pending PRD decision) |

### 4.1 Date-Field Validation Rules (`DatePickerIST`)

#### User-Editable Date Fields

| Field / Operation | Relevant RPC | Minimum Date Constraint | Maximum Date Constraint | Enforcement |
|---|---|---|---|---|
| Tenant joined date (`joined`) | `add_account` | None in SQL (`Needs verification` for UI lower bound) | `<= billing_anchor` | Backend (`rent_accounts` check in `04_decisions.sql:3`) |
| Billing anchor (`anchor`) | `add_account` | `>= joined_on` (`04_decisions.sql:3`); if metered & `at_ <= last_.read_at`, `>= latest reading date` (`02_logic.sql:346`) | None in SQL (`Needs verification` if future anchors allowed) | Backend |
| Rent policy effective date (`effective`) | `set_rent_policy` | Must be strictly later than the `period_start` of every applicable active cycle bill whose stored `rent_policy` would differ under the proposed effective date; otherwise the backend rejects the change (`period_already_billed`) | None (future dates allowed) | Backend (`02_logic.sql:201-202`) |
| Meter replacement date (`on_`) | `replace_meter` | `> lower(meter_units.active)` and `>= latest reading date` | `<= app.today()` (IST) | Backend (`04_decisions.sql:889, 894, 896`) |
| Payment date (`on_`) | `record_payment`, `edit_payment` | None in SQL (`Needs verification` for UI lower bound) | `<= app.today()` (IST) | Backend (`02_logic.sql:63, 167`) |
| Deposit receipt date (`on_`) | `record_deposit` | None in SQL (`Needs verification` for UI lower bound) | `<= app.today()` (IST) | Backend (`04_decisions.sql:512`) |
| Cancel-bill refund date (`date`) | `cancel_bill` | `>= greatest(paid_on, exited_on)` and `>= app.refund_floor(pid)` | `<= app.today()` (IST) | Backend (RPC `02_logic.sql:454` + `guard_refund_date` trigger) |
| Occupant change date (`on_`) | `set_occupants` | `>= lower(current occupancy)` and `>= closed water batch period_end` | `<= app.today()` (IST) | Backend (`04_decisions.sql:118-121`) |
| Departure date (`on_`) | `set_departure` | `>= billing_anchor` and `>= closed water batch period_end` | `<= app.today()` (IST) | Backend (`04_decisions.sql:422-423`) |
| Exit / Room-change date (`on_`) | `exit_account`, `transfer_unit` | `>= billing_anchor` and must equal `departure_on` | `<= app.today()` (IST) and must equal `departure_on` | Backend (`02_logic.sql:395-397`; `exit_preview` is read-only) |
| Settlement date (`on_`) | `settle_account` | `>= exited_on` (and `>= advance payment paid_on` if `adv > 0`) | `<= app.today()` (IST) | Backend (`04_decisions.sql:545-548`) |

#### Dates with Backend Defaults — UI Decision Pending
- **Meter reading date (`add_reading`)**: Defaults to database `clock_timestamp()` when `on_` is omitted. An optional date can be supplied (`02_logic.sql:113`), subject to backend date (`<= app.today()`, strictly after `last_.read_at`) and reading-sequence (`reading_lower_than_previous`) validation. Whether the UI should expose backdated readings remains undecided (`Needs verification`).
- **Advance refund date (`refund_advance`)**: Defaults to `app.today()` when `on_` is omitted. An optional date can be supplied (`02_logic.sql:471`), subject to the refund-date constraints (`>= app.refund_floor(pid)` and `<= app.today()`, enforced by `guard_refund_date` in `04_decisions.sql:695-697`). Whether the UI should expose a date picker remains undecided (`Needs verification`).

---

## 5. Proposed Frontend Architecture

To keep UI, business rules, mock data, translations, and Supabase completely decoupled—and without selecting a new framework prematurely (pending PRD confirmation of stack, though the backend references Node 22 / TypeScript / Deno Edge Functions)—the frontend should follow a **layered, repository-pattern architecture**:

```
frontend/src/
├── app/                  # Routing, providers (Auth, Workspace, I18n, Query/Cache)
├── screens/              # Page-level compositions (Home, Properties, Tenants, Money, Portal, Settings)
├── components/           # Pure presentational & reusable UI components (no Supabase/fetch calls)
├── services/             # Data-access interfaces (Ports)
│   ├── types.ts          # Domain & RPC DTOs aligned 1:1 with 01_schema.sql–04_decisions.sql
│   ├── repositories.ts   # Interfaces: WorkspaceRepo, PropertyRepo, TenantRepo, BillingRepo, MoneyRepo, MeterRepo, PortalRepo
│   ├── mock/             # In-memory mock implementations of repositories (Phase 1 development)
│   └── supabase/         # Future Supabase RPC + PostgREST + Storage + Edge Function adapters (Phase 2)
├── domain/               # Client-side display helpers ONLY (INR/date formatting, error-code mapping, request_id UUID generation, role-visibility checks)
└── i18n/                 # Translation dictionaries & formatting helpers
    ├── en.json
    ├── hi.json
    └── errorCodes.ts     # Maps backend exception keys -> en/hi user messages
```

### Key Architectural Boundaries
1. **Zero financial math in the UI**: The frontend never computes bill totals, rent-policy dates, meter consumption splits, largest-remainder water shares, payment allocations, deposit offsets, or refund floors. It displays values returned by views (`bill_status`, `cash_flow`, `water_reconciliation`, `water_amount_reconciliation`, `meter_reading_history`) and RPC previews (`exit_preview`, `reading_impact`, `deactivation_preview`).
2. **Backend-agnostic screens**: Screens call `useWorkspaceService()`, `useBillingService()`, etc., backed by `repositories.ts` interfaces. Swapping `mock/` for `supabase/` requires zero changes to screens or UI components.
3. **Request-ID management**: Only the following 11 RPCs accept a `req uuid` idempotency parameter in V1.2.6: `record_payment`, `refund_advance`, `split_water_amount`, `record_deposit`, `adjust_deposit`, `settle_account` (optional `req` default `gen_random_uuid()`), `correct_bill_charge`, `correct_water_share`, `correct_common_reading`, `replace_meter`, and `correct_meter_reading`. For these RPCs, generate `request_id` at form-open/action-initiation time and retain it across retries. Other mutations (e.g., `generate_bill`, `edit_bill`, `cancel_bill`, `edit_payment`, `mark_incorrect`, `add_reading`, `add_account`, `exit_account`, `transfer_unit`, `close_common_water`, and legacy correction functions `correct_reading`, `correct_final_reading`, `correct_final_water_share`, `correct_opening_credit`, `reverse_final_bill`) do not accept `request_id` and must rely on UI submit-locking and backend state guards.

---

## 6. English / Hindi Internationalisation (i18n) Plan

- **Externalized Dictionaries**: All labels, navigation items, helper texts, empty states, and error messages live in `i18n/en.json` and `i18n/hi.json`. No hardcoded user-facing strings inside components.
- **Error Code Translation Table**: All known SQL exception identifiers (e.g., `close_water_period_first`, `previous_period_unbilled`, `reading_lower_than_previous`, `owner_only`, `overlapping_occupancy`, `exit_date_differs_from_departure`, `invalid_prepaid_credit`, `occupancy_changed_without_reading`) are mapped in `i18n/errorCodes.ts` to both English and Simple Hindi explanations.
- **Locale Formatting**:
  - Dates formatted in `Asia/Kolkata` (`DD MMM YYYY` in EN, localized month/numeric in HI).
  - Currency formatted in Indian numbering (`₹12,500` / `₹1,25,000`).
- **Tenant Portal Language**: `portal_view` returns tenant data; the portal UI respects `tenant_profiles.language` (`en` or `hi`) as its initial language while allowing the tenant to toggle if desired.
- **Mandatory Strings**: Preserve exact required copy such as the V1.2.5 meter baseline prompt in English and provide an accurate Simple Hindi equivalent.

---

## 7. Mock Data Strategy

Before connecting to Supabase, all screens and wizards should be built and validated against a deterministic, stateful in-memory mock layer (`services/mock/`):
- **Realistic Seed Dataset**:
  - 1 Workspace (`"Shanti Niwas Properties"`) with 1 Owner and 1 Co-owner, UPI configured.
  - 2 Properties: e.g., a `room`-structured building (with common water meter, individual electricity meters, and mixed `advance`/`arrears` accounts) and a `mixed` property (floor + rooms, manual/fixed electricity).
  - Tenants across all lifecycle states: active (paid, partial, overdue, advance credit), `departure_on` set, `settlement_pending` (after exit and after room transfer), and `closed`/archived.
  - Sample `meter_readings` with a `reading_corrections` entry, a `water_batches` estimated allocation, and sample `documents` metadata.
- **Simulated Backend Constraints in Mock**:
  - Enforce role checks (`owner` vs `co_owner`) so Owner-only UI gating can be tested.
  - Simulate network latency (`300–600ms`) and toggleable error scenarios (e.g., `close_water_period_first`, `owner_only`, `request_id_reused`) to test loading, retry, and error states.
- **Strict Separation**: Mock data lives exclusively in `services/mock/` and implements the exact TypeScript interfaces in `services/repositories.ts`.

---

## 8. Future Supabase Integration Boundary

When backend staging is ready, `services/supabase/` will implement `services/repositories.ts` without touching screens:
- **Authentication**: Supabase Auth (sign-in method—email/password, OTP, or magic link—is undecided pending PRD confirmation; public sign-ups disabled). Role (`owner` / `co_owner`) read from `workspace_members`.
- **Reads**:
  - PostgREST `select` on RLS-protected tables (`workspaces`, `properties`, `floors`, `units`, `tenant_profiles`, `tenant_phones`, `rent_accounts`, `bills`, `bill_lines`, `payments`, `payment_allocations`, `refunds`, `deposit_entries`, `deposit_refunds`, `meters`, `meter_units`, `meter_readings`, `water_batches`, `water_shares`, `water_variances`, `documents`, etc.) and views (`bill_status`, `cash_flow`, `water_reconciliation`, `water_amount_reconciliation`, `meter_reading_history`).
- **Writes**:
  - Direct PostgREST `insert`/`update` **only** where `03_security.sql` & `04_decisions.sql` grant it (`properties`, `floors`, `units`, `tenant_profiles` allowed columns, `meters`, `meter_units` excluding `closing_reading_id`, `documents`).
  - All financial, tenancy, billing, meter-reading, and workspace-lifecycle mutations **strictly via `supabase.rpc(...)`** calling the 44+ whitelisted `public` functions.
- **Storage**: Upload/download via `documents` private bucket (`<workspace_id>/<tenant_id>/<filename>`, client-side pre-check for `<= 5 MB` and `JPG/PNG/PDF`, short-lived signed URLs for viewing).
- **Edge Function**: Tenant portal link issuance/lookup (`portal_issue`, `portal_current`) and public `portal_view` calls go through the deployed Portal Edge Function (never exposing `service_role` to the client).
- **Realtime**: Optional subscriptions on `bills`, `bill_lines`, `payments`, `payment_allocations`, `rent_accounts`, `meter_readings` (configured in `03_security.sql`).
- **Testing Caveat**: Per `docs/SUPABASE_CHECKLIST.md` and `docs/TEST_RESULTS.md`, the 469 passing tests ran on local PostgreSQL 16 with stubbed auth/storage; **nothing has been tested on a real Supabase project yet**. Staging integration must verify all items in `SUPABASE_CHECKLIST.md` (schema cache after V1.2.6 wrappers, real JWT RLS, storage limits, CORS, rate-limiting, and lock timeouts).

---

## 9. Unresolved Questions & Assumptions

The following cannot be determined from the current files and require confirmation from `TMS_UNIVERSAL_PRD.md`, `ASSUMPTIONS_AND_RISKS.md`, or product stakeholders:

1. **Frontend Tech Stack**: No `package.json`, framework, or UI library exists in `frontend/` yet. Which framework (e.g., React/Vite, Next.js, or PWA/React Native Web) and styling system should be used?
2. **Audit Log & Correction History Visibility**: `audit_log` and `correction_requests` do not have `member_read` RLS policies in `03_security.sql` / `04_decisions.sql`. Should landlords see a full `audit_log` screen, or only the readable correction/history tables (`reading_corrections`, `financial_corrections`, `bill_reversals`, `share_corrections`, `meter_replacements`, `meter_reading_history`)?
3. **`swap_units` and `reverse_payment` RPCs**: Both names appear in the V1.2.6 `app.serialize()` wrapper list in `04_decisions.sql` (line 1175–1176), but their `CREATE FUNCTION` definitions are not present in `01_schema.sql`–`04_decisions.sql` (and `DESIGN_V1.2.6.md` states: *"To exchange two tenants, move one through a vacant unit"*). Confirm these are not exposed in the UI.
4. **Workspace Creation, Provisioning & Auth Method**: Public sign-ups are turned off in `SUPABASE_CHECKLIST.md`. The authentication method (email/password, OTP, or magic link), how new landlords/owners are provisioned, and whether a single user can belong to multiple workspaces (requiring a workspace switcher) are undecided.
5. **Tenant Portal Branding & Actions**: Should the Tenant Portal (`/portal/:token`) support UPI intent deep-links (`upi://pay?...`) and QR code generation client-side from `upi_id` + `upi_name`, or display-only UPI ID? Also confirm whether receipts/bills need printable PDF export.
6. **Notification / Reminder Sharing**: Does the landlord share bills and portal links manually via WhatsApp/SMS share sheets, or is automated messaging planned?
7. **Offline / Poor-Connectivity Expectations**: Landlords inspecting meters in basements may have weak signal. Is read-only caching or offline queue required for meter readings, or is online-only with retry sufficient for V1.2.6?
8. **Data Retention & Permanent Purge**: `DESIGN_V1.2.6.md` notes permanent workspace purge is undecided; UI should only offer reversible `deactivate_workspace` and `restore_workspace`.

---

## 10. Recommended Implementation Milestones

1. **Milestone 1 — Project Setup, Architecture & i18n Foundation**
   - Confirm frontend stack (post-PRD), initialize `frontend/` structure, design tokens, `AppShell` + `BottomNav`, `en`/`hi` i18n setup, and `services/repositories.ts` + `services/mock/` seed data.
2. **Milestone 2 — Core Property, Unit & Meter Setup**
   - Property list/detail, floor & unit management, property rates, individual/common meter setup, and meter reading entry + history.
3. **Milestone 3 — Tenant Onboarding, Documents & Portal Links**
   - `register_tenant` + `add_account` onboarding wizard (with V1.2.5 meter baseline guidance), phone management, document upload/preview, and Portal Link share/revoke + public `/portal/:token` view.
4. **Milestone 4 — Billing, Payments, Deposits & Common Water**
   - Dashboard KPIs & action alerts, `generate_bill` / `edit_bill` / `cancel_bill`, `record_payment` / `edit_payment` / `mark_incorrect` / `refund_advance`, `record_deposit`, `close_common_water`, `split_water_amount`, and reconciliation views.
5. **Milestone 5 — Exit, Room Change, Settlement, Meter Replacement & Owner Corrections**
   - `set_departure` / `cancel_departure`, `exit_account` (with `exit_preview`), `transfer_unit`, `settle_account`, member-accessible `replace_meter`, and Owner-only correction/reversal flows (`correct_bill_charge`, `correct_water_share`, `correct_common_reading`, `correct_meter_reading`, `reverse_final_bill`, `correct_final_reading`, `correct_final_water_share`, `adjust_deposit`, `correct_opening_credit`).
6. **Milestone 6 — Workspace Admin, Supabase Adapter & Staging Verification**
   - Co-owner invitations, ownership transfer, UPI settings, `deactivation_preview` / deactivate / restore, implement `services/supabase/`, and execute `docs/SUPABASE_CHECKLIST.md` against a real staging Supabase project.
