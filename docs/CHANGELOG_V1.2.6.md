# TMS Universal V1.2.6
All SQL changes are in `upgrade_v1.2.5_to_v1.2.6.sql`, appended verbatim to `04_decisions.sql`. `00`-`03` and the Edge Function are unchanged. `05` is unchanged.

## Fixed (each reproduced on V1.2.5; see BASELINE_V1.2.5_FAILURES.log)
1. Exit and room change failed with `bill_has_corrections` after an advance bill was corrected.
2. Prepaid credit could include rent already credited back by a correction (tenant paid 5000, exit returned 6000).
3. Reading and share corrections were blocked on a financially corrected final bill.
4. A wrong reading on an ordinary cycle bill had no correction path.
5. A bill generated while a meter replacement was uncommitted had no electricity line.
6. Test defect: the parallel replacement test chose a random meter and could fail.
Also fixed before release: a reading correction after a hand correction could over-credit (found in self-review, K29).

## Not reproduced
Reading-first correction order, correction after a prepaid refund, and exit capped at corrected rent when the amount was already correct passed on V1.2.5.
Loss of consumption in the race: the tail stayed billable on the next bill.

## New
`correct_meter_reading`, `meter_reading_history`, workspace write serialization (41 write functions now wrap `app.*__impl`).

## Limitations
- No common-meter replacement workflow.
- A replacement is refused on the same day as a bill that used a different reading.
- A hand correction to a metered charge on a bill later cancelled at exit is not carried; the amount is recalculated from readings.
- A correction credit returns as advance, even when a deposit paid the original bill.
- `reverse_final_bill` is blocked on corrected bills. The old correction functions have no request id.
- `edit_bill` that removes a metered line, followed by a reading correction, adjusts by the difference only.
- All writes in a workspace are serialized; not load-tested.
- Retention period and permanent purge are undecided.
- Default privileges cover only objects created by the installing role.

## Patch 1 (`patch_v1.2.6_p1.sql`, also appended to `04_decisions.sql`)
- Portal issue raced workspace deactivation: on unpatched V1.2.6 a link stayed unrevoked in 38 of 40 unordered rounds and opened after restore. `portal_issue` and `restore_workspace` now take the workspace lock; restore revokes any unrevoked link; already stranded links are revoked by the patch.
- `service_role` could write `meter_units` directly, including `closing_reading_id`. Revoked.
- Meter assignment default start used the UTC date. Now the India date. Existing rows are not changed.
- Test defect: suites used UTC `current_date` and failed between 18:30 and 00:00 UTC, on unpatched V1.2.6 too. Test sessions now use Asia/Kolkata; assertions unchanged.
- Catalog comparison now includes column ACLs and effective column privileges for anon, authenticated, service_role and PUBLIC, with a negative control.

(The `service_role` item left open here is closed by patch 2.)

## Patch 2 (`patch_v1.2.6_p2.sql`, also appended to `04_decisions.sql`)
- `service_role`: all table, view and sequence write privileges in `public` revoked (39 relations had them under legacy default grants). Reads unchanged. It keeps EXECUTE on the four portal functions. The portal function uses only RPC and Auth.
- Direct writes to properties, floors, units, tenant_profiles, documents and workspaces now take the workspace lock, so "writes in a workspace are serialized" holds for application users. Owner/SQL-editor sessions are not serialized.
- `restore_workspace` takes all the caller's locks in order before writing.
- No data corruption from the unlocked direct writes was demonstrated; only that they overlapped.
- This closes the known open items before staging. Further backend changes should come from defects found in staging.
