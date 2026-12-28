# ER diagram
```mermaid
erDiagram
  workspaces ||--o{ workspace_members : has
  workspaces ||--o{ invitations : sends
  workspaces ||--o{ properties : owns
  workspaces ||--o{ rent_policies : defaults
  properties ||--o{ floors : has
  properties ||--o{ units : has
  properties ||--o{ meters : has
  properties ||--o{ tenant_profiles : has
  meters ||--o{ meter_units : serves
  units ||--o{ meter_units : on
  meters ||--o{ meter_readings : records
  meter_readings ||--o{ reading_corrections : corrected
  tenant_profiles ||--o{ tenant_phones : has
  tenant_profiles ||--o{ documents : has
  tenant_profiles ||--o{ portal_links : has
  tenant_profiles ||--o{ tenant_verifications : verified
  tenant_profiles ||--o{ rent_accounts : holds
  tenant_profiles ||--o{ payments : makes
  units ||--o{ rent_accounts : let_as
  units ||--o{ unit_occupancy : history
  rent_accounts ||--o{ unit_occupancy : occupies
  rent_accounts ||--o{ rent_policies : overrides
  rent_accounts ||--o{ account_meter_starts : baseline
  rent_accounts ||--o{ bills : billed
  rent_accounts ||--o{ deposit_refunds : refunds
  rent_accounts ||--o{ account_transfers : moves
  bills ||--o{ bill_lines : contains
  bills ||--o{ bill_readings : used
  properties ||--o{ water_batches : periods
  water_batches ||--o{ water_shares : split
  rent_accounts ||--o{ water_shares : charged
  bills ||--o{ water_shares : carries
  payments ||--o{ payment_allocations : pays
  bills ||--o{ payment_allocations : paid_by
  payments ||--o{ refunds : refunded
  bills ||--o| bill_reversals : reversed_by
  bills ||--o| bill_reversals : replaced_by
  payments ||--o| credit_reversals : compensated_by
  water_shares ||--o| bill_lines : billed_as
  water_shares ||--o{ share_corrections : corrected
  bill_reversals ||--o{ credit_reversals : creates
```
`audit_log` records changes; `portal_rate` holds rate-limit counters.

# Financial workflows
**Periods.** Period n runs from anchor+(n-1) months to anchor+n months minus one day, always counted from the original anchor.
Arrears bills it the day after it ends; advance bills it on its first day. Due date = actual generation + 10 days.

**Policy change.** Applies to periods starting on or after the effective date. Billed periods cannot be rewritten, and periods must be billed in order, so none is skipped or repeated.

**Money sources.**
| Source | Cash? | Effect |
|---|---|---|
| received | Yes | Allocates; extra is advance |
| opening_credit | No | Advance from before TMS |
| prepaid_adjustment | No | Landlord-chosen credit for prepaid rent at exit/move |
| deposit | No | Deposit applied at exit |
| transfer | No | Clears old account; matching bill on new account |

Refunds of money or credit are cash out.

**Exit.** Read the meters → close common water (estimate only for missing intermediate readings; record `set_departure` first) → `exit_preview` → type final rent if a period is unbilled, and a prepaid credit (at most the rent actually paid) → advance, then deposit → `settle_account`.

**Room change.** Same water rule and checks → final bill on old account → new account → linked transfer. Deposit stays; old account stays pending until refunded. The unit is free immediately. To exchange two tenants, move one through a vacant unit.

**Common water.** Enter a reading at each move or occupant change and close one segment per call. Weight = occupants × days inside both the occupancy and the meter assignment. Units, rate and amount freeze at close. No charge is ever added to an exited account.

**Final bill reversal (Owner).** Original bill cancelled and kept → its deposit, prepaid and transfer credits get `credit_reversals` rows → replacement bill with the same readings and water shares → deposit reapplied or balance re-transferred. Cash already received or refunded is untouched. The tenancy is never reopened; only the settlement can become pending.

**Opening credit correction (Owner).** Reverse the original, add the corrected non-cash credit, reallocate. No cash entry.

**Cancel.** Newest first; refunds per payment are summed and validated before anything is written.

**Portal.** Token = linkId.version.HMAC; only its SHA-256 is stored. Limits: per client IP, then per authentic link. Keep each PORTAL_HMAC_Vn secret until its links are reissued.

# Added in V1.2.3
**Departure.** `set_departure` records the day (the anchor day is allowed). No period starting on or after it can be billed; exit must use the same date; `cancel_departure` undoes it while no later water period is closed.

**Advance bill on the exit date.** Exit or move cancels it, returns money paid to advance, recalculates meter and shared water, and carries manual usage and one-off charges only.

**Meter history.** Assignment dates are [start, end): a reading on the end date belongs to the next assignment. History that bills depend on cannot be rewritten.

**Final utility correction (Owner).** Wrong individual reading: `correct_final_reading`. Wrong shared-water share: `correct_final_water_share` (others unchanged). Both restate the bill through the reversal flow.

**Workspace.** Ownership moves only to the co-owner. Deletion hides the workspace and revokes links; records are kept; the owner can restore.

# Rules locked in V1.2.4 (these replace any conflicting text above)
| Area | Rule |
|---|---|
| Departure | `set_departure` before every exit or move; dates must match |
| Exit rent | 0 if no rental period before departure is unbilled |
| Meter at exit | Actual reading on the departure date; never estimated; nothing later is charged |
| Rent and fixed charges | Apply to periods starting after the day of change |
| Meter and common-water rates | Apply to intervals or segments whose opening reading is after the change |
| Deposit | Opening balance (not cash), receipts (cash in), Owner adjustments; refunds are cash out |
| Water correction | Others unchanged; meter total = tenant shares + property variance |
| Invitations | One Owner, at most one Co-owner, one live invitation |
| Workspace | Deactivation, reversible; records retained |

New tables: `rate_history`, `deposit_entries`, `water_variances`, `share_corrections`; view `water_reconciliation`.

# V1.2.5 rules (replace any conflicting text above)
**Refund dates.** One trigger covers every refund. Account-linked money: not before that account's exit. Profile-level money: not before the latest exit once no account is active; while any account is active, not before the payment date.

**Corrections after money has moved (Owner).** The original bill, payments, refunds and deposit entries are never edited. The difference is appended: an `adjustment` bill if the tenant owes more, a `correction_credit` if the tenant is owed. `correct_bill_charge` (rent, electricity, maintenance, other, hand-entered water), `correct_water_share` (one share), `correct_common_reading` (the meter; all shares of the affected periods). A credit returns as advance-type money even if the deposit originally paid the bill. A corrected bill can no longer be cancelled, edited or reversed.

**Meter correction and hand-made shares.** A common-meter correction re-splits by the recorded occupant-days and cancels earlier unit variances. A manual amount override keeps its amount.

**Meter replacement (individual only).** On day D the old assignment is [start, D) and the new one [D, ...). The closing reading belongs to the old meter; the opening reading is the new baseline. Common meters cannot be replaced by this function. An occupied unit cannot get a new individual meter after a hand-ended one.

**Departure date** is the first day not occupied. A tenant who stays all of 10 December is entered as 11 December; that day gets no occupant-days.

**Final rent** is 0 when nothing is unbilled; extra charges go in Other.

**Existing tenant baseline** is the actual reading on the billing anchor. If none exists, start tracking on the day the meter is read; never estimate. Onboarding screen must say: "Enter the reading that was on the meter on this date. If you don't know it, choose today."

**Workspace lifecycle.** Deactivation (reversible; everything retained; show `deactivation_preview` first) and restoration exist. Permanent purge does not. It needs a decision on who may request it, legal retention of financial records, document erasure, backups and notice period. No period is assumed here.

# V1.2.6 rules (replace any conflicting text above)
**Corrected advance bill at exit or move.** Earlier corrections on the cancelled bill are offset with opposite entries, then the bill is cancelled. Nothing recorded or paid is edited. Hand-entered one-off, water and manual-electricity charges carry at their corrected value; metered and shared amounts are recalculated. Prepaid credit is capped by the corrected rent.

**Composable corrections.** A reading or share correction uses a bill reversal when that is still possible, and appends an adjustment when it is not. `reverse_final_bill` itself stays blocked on a corrected bill.

**Reading corrections.** `correct_meter_reading` (Owner, individual meter) restates every live bill whose span contains the reading. The entered value stays in `reading_corrections`; `meter_reading_history` shows both. A credit never exceeds what is still charged for that utility on that bill.

**Locking.** Every ledger write takes the caller's workspace advisory lock before any row lock, in workspace-id order. Writes in one workspace run one at a time; different workspaces do not block each other. Maintenance scripts run as the database owner do not take this lock: stop app writes first.

**Opening and transfer bills.** Opening dues are changed with `edit_bill` or `cancel_bill`; opening credit with `correct_opening_credit`. Transfer bills are not editable: correct the source bill on the old account.

**Common meters.** `replace_meter` refuses them. Close the period first; assignment history cannot be rewritten. A guided common-meter replacement is not built, and a manual procedure has not been tested.
