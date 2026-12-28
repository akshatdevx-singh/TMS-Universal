# TMS Universal V1.2.6 patch 2 test results. Local PostgreSQL 16, stubbed Supabase auth/storage; Node 22; Deno 2.9.10. NOTHING RAN ON SUPABASE.

| Suite | Passed | Failed |
|---|---|---|
| 05 + 08 SQL (unchanged assertions) | 374 | 0 |
| 06 parallel | 9 | 0 |
| 09 concurrent operations | 8 | 0 |
| 10 portal race and columns | 23 | 0 |
| 11 hardening (new) | 16 | 0 |
| 07 upgrade and catalog | 18 | 0 |
| Portal token | 7 | 0 |
| Edge Function | 14 | 0 |
| Total | 469 | 0 |

11 on the patch-1 build: 4 passed, 12 failed (one of those a test-query bug, since fixed).

## Commands
    psql -v ON_ERROR_STOP=1 -d u -f 00_stub_TEST_ONLY.sql -f 01_schema.sql -f 02_logic.sql -f 03_security.sql -f 04_decisions.sql -f 05_tests_TEST_ONLY.sql -f 08_v126_TEST_ONLY.sql
    sh 06_parallel_TEST_ONLY.sh "-h HOST -p PORT -d u"   (same for 09 and 10)
    sh 07_upgrade_TEST_ONLY.sh "-h HOST -p PORT" /path/v125 /path/v124 /path/v126-unpatched
    node --experimental-strip-types token_test.mjs
    deno check index.ts function_test.ts && deno run -A function_test.ts

## SQL results
| # | Test | Expected | Actual | Result |
|---|---|---|---|---|
| 1 | arrears first bill 10 Jan covers 10 Dec-9 Jan | condition true | true | PASS |
| 2 | advance first bill 10 Dec covers 10 Dec-9 Jan | condition true | true | PASS |
| 3 | advance second bill 10 Jan covers 10 Jan-9 Feb | condition true | true | PASS |
| 4 | two policies in one workspace | condition true | true | PASS |
| 5 | due date is generation + 10 | condition true | true | PASS |
| 6 | arrears to advance: period 3 billed the day period 2 is billed | condition true | true | PASS |
| 7 | advance to arrears: period 5 billed 10 Jun | condition true | true | PASS |
| 8 | no gap or duplicate across two switches | condition true | true | PASS |
| 9 | policy cannot rewrite a billed period | error containing period_already_billed | period_already_billed | PASS |
| 10 | periods must be billed in order | error containing previous_period_unbilled | previous_period_unbilled | PASS |
| 11 | 31st anchor periods | condition true | true | PASS |
| 12 | workspace default is inherited | condition true | true | PASS |
| 13 | positive opening is owed | condition true | true | PASS |
| 14 | zero opening creates nothing | condition true | true | PASS |
| 15 | negative opening is a referenced non-cash credit | condition true | true | PASS |
| 16 | opening credit is not a collection | condition true | true | PASS |
| 17 | opening credit is audited | condition true | true | PASS |
| 18 | opening credit pays a later bill | condition true | true | PASS |
| 19 | opening credit counted at settlement | condition true | true | PASS |
| 20 | preview separates the unbilled period | condition true | true | PASS |
| 21 | unbilled period needs a typed final rent | error containing final_rent_required | final_rent_required | PASS |
| 22 | E1 exit before next arrears bill | condition true | true | PASS |
| 23 | final bill covers only the unbilled span | condition true | true | PASS |
| 24 | prepaid coverage needs an explicit decision | error containing prepaid_decision_required | prepaid_decision_required | PASS |
| 25 | prepaid credit capped at billed rent | error containing invalid_prepaid_credit | invalid_prepaid_credit | PASS |
| 26 | E2 exit during prepaid advance period refunds the chosen amount | condition true | true | PASS |
| 27 | prepaid refund is a cash refund, credit is not a collection | condition true | true | PASS |
| 28 | E3 exit on anniversary charges nothing extra | condition true | true | PASS |
| 29 | E4 partially paid bill | condition true | true | PASS |
| 30 | E5 dues less deposit | condition true | true | PASS |
| 31 | E6 unused advance is refundable | condition true | true | PASS |
| 32 | future exit date refused | error containing invalid_exit_date | invalid_exit_date | PASS |
| 33 | debt moves once by linked entries | condition true | true | PASS |
| 34 | deposit stays; old account pending | condition true | true | PASS |
| 35 | old unit can be re-let at once | condition true | true | PASS |
| 36 | deposit refund needs a mode | error containing payment_mode_required | payment_mode_required | PASS |
| 37 | deposit refunded exactly once | condition true | true | PASS |
| 38 | zero balance closes, no transfer money | condition true | true | PASS |
| 39 | advance stays on the profile, not duplicated | condition true | true | PASS |
| 40 | refundable deposit alone keeps the account pending | condition true | true | PASS |
| 41 | usage starts at the account initial reading | condition true | true | PASS |
| 42 | old meter history kept | condition true | true | PASS |
| 43 | fallback uses billing_anchor, not joined_on | condition true | true | PASS |
| 44 | bill period snapshot is immutable | error containing immutable | bill_snapshot_is_immutable | PASS |
| 45 | leap year and 29/30/31 anchors | condition true | true | PASS |
| 46 | exit is blocked until water is closed | error containing close_water_period_first | close_water_period_first | PASS |
| 47 | estimate is never silent | error containing occupancy_changed_without_reading | occupancy_changed_without_reading | PASS |
| 48 | 1 leaver estimated by occupant-days and labelled | condition true | true | PASS |
| 49 | exit date must match the recorded departure | error containing differs_from_departure | exit_date_differs_from_departure | PASS |
| 50 | estimate is inside the settlement, no later charge | condition true | true | PASS |
| 51 | 1 leaver exact with transition reading | condition true | true | PASS |
| 52 | 2 joiner never pays earlier usage | condition true | true | PASS |
| 53 | 3 room exchange follows people | condition true | true | PASS |
| 54 | 4 occupant change weighted by days | condition true | true | PASS |
| 55 | closed period is frozen | error containing water_period_frozen | water_period_frozen | PASS |
| 56 | rate frozen at close | condition true | true | PASS |
| 57 | 5 fully vacant segment charged to nobody | condition true | true | PASS |
| 58 | 5 vacant days get no share | condition true | true | PASS |
| 59 | 6 two meters stay independent | condition true | true | PASS |
| 60 | released share keeps its cycle | condition true | true | PASS |
| 61 | another cycle cannot take it | condition true | true | PASS |
| 62 | replacement bill carries water exactly once | condition true | true | PASS |
| 63 | retry returns the same payment | condition true | true | PASS |
| 64 | reused request id with new amount | error containing request_id_reused | request_id_reused | PASS |
| 65 | double tap returns the same bill | condition true | true | PASS |
| 66 | unit holds one active account | error containing one_active_per_unit | duplicate key value violates unique constraint "one_active_per_unit" | PASS |
| 67 | profile cannot take a unit in another property | error containing foreign key | insert or update on table "rent_accounts" violates foreign key constraint "rent_ | PASS |
| 68 | move cannot cross properties | error containing different_property | different_property | PASS |
| 69 | payment edit recalculates | condition true | true | PASS |
| 70 | incorrect payment excluded, kept | condition true | true | PASS |
| 71 | bill edit leaves extra as advance | condition true | true | PASS |
| 72 | partial refund then re-bill | condition true | true | PASS |
| 73 | pending settlement blocks the same number | error containing previous_settlement_pending | previous_settlement_pending | PASS |
| 74 | owner verification is logged | condition true | true | PASS |
| 75 | billed reading is locked | error containing bills_depend | bills_depend_on_reading | PASS |
| 76 | cancel, correct, regenerate | condition true | true | PASS |
| 77 | documents bucket private and accepts PDF | condition true | true | PASS |
| 78 | deposit refund impossible: exit blocked while water open | error containing close_water_period_first | close_water_period_first | PASS |
| 79 | room change blocked while water open | error containing close_water_period_first | close_water_period_first | PASS |
| 80 | advance refund blocked while a water share is unbilled | error containing unbilled_water | unbilled_water | PASS |
| 81 | advance refund allowed once billed | condition true | true | PASS |
| 82 | water bill of an exited account cannot be released | error containing water_bill_of_exited_account | water_bill_of_exited_account | PASS |
| 83 | settled with water included | condition true | true | PASS |
| 84 | settle_account refuses unallocated shares | error containing unbilled_water | unbilled_water | PASS |
| 85 | unpaid advance bill: paid rent is zero | condition true | true | PASS |
| 86 | unpaid advance bill gives no credit | error containing invalid_prepaid_credit | invalid_prepaid_credit | PASS |
| 87 | unpaid advance bill stays owed | condition true | true | PASS |
| 88 | partly paid: credit capped at paid part | error containing invalid_prepaid_credit | invalid_prepaid_credit | PASS |
| 89 | partly paid: 3000 owed less 2000 credit | condition true | true | PASS |
| 90 | fully paid: whole rent may be credited | condition true | true | PASS |
| 91 | covered by opening credit: credited once only | condition true | true | PASS |
| 92 | reverse before payment | condition true | true | PASS |
| 93 | original deposit credit kept and compensated | condition true | true | PASS |
| 94 | reversal linked and audited | condition true | true | PASS |
| 95 | same bill cannot be reversed twice | error containing not_reversible | not_reversible | PASS |
| 96 | reason required | error containing reason_required | reason_required | PASS |
| 97 | reverse after partial payment | condition true | true | PASS |
| 98 | reverse after full payment: excess is advance, no cash invented | condition true | true | PASS |
| 99 | tenancy is not reopened | condition true | true | PASS |
| 100 | reverse after room-change transfer | condition true | true | PASS |
| 101 | transfer reversal keeps deposit pending and old one on record | condition true | true | PASS |
| 102 | prepaid credit corrected | condition true | true | PASS |
| 103 | correction recalculates allocations | condition true | true | PASS |
| 104 | original kept, linked, with actor and reason | condition true | true | PASS |
| 105 | correction is not cash | condition true | true | PASS |
| 106 | settlement uses the corrected credit | condition true | true | PASS |
| 107 | correction to zero after exit | condition true | true | PASS |
| 108 | duplicate entries are added together | error containing refund_exceeds | refund_exceeds_paid_on_bill | PASS |
| 109 | rejected cancel writes nothing | condition true | true | PASS |
| 110 | negative refund refused | error containing invalid_refund_amount | invalid_refund_amount | PASS |
| 111 | valid duplicates become one refund | condition true | true | PASS |
| 112 | retry of a cancel adds nothing | error containing not_cancellable | not_cancellable | PASS |
| 113 | earlier refunds count toward the limit | error containing refund_exceeds | refund_exceeds_paid_on_bill | PASS |
| 114 | cumulative refunds equal the payment | condition true | true | PASS |
| 115 | billed period protected: default change, no override | error containing period_already_billed | period_already_billed | PASS |
| 116 | future override does not shield an earlier period | error containing period_already_billed | period_already_billed | PASS |
| 117 | workspace change after billed periods is accepted | condition true | true | PASS |
| 118 | default change allowed when an active override shields billed periods | condition true | true | PASS |
| 119 | override reverts to the workspace default | condition true | true | PASS |
| 120 | multiple switches: no gap or overlap | condition true | true | PASS |
| 121 | identical payload returns original | condition true | true | PASS |
| 122 | same amount, other mode | error containing request_id_reused | request_id_reused | PASS |
| 123 | same amount, other account | error containing request_id_reused | request_id_reused | PASS |
| 124 | same amount, other date | error containing request_id_reused | request_id_reused | PASS |
| 125 | retry still matches the original request after an edit | condition true | true | PASS |
| 126 | insert blocked while consumption is unallocated | error containing close_water_period_first | close_water_period_first | PASS |
| 127 | assignment cannot be backdated into a closed period | error containing assignment_predates_reading | assignment_predates_reading | PASS |
| 128 | new assignment gets nothing from earlier consumption | condition true | true | PASS |
| 129 | assignment history cannot be deleted | error containing permission denied | permission denied for table meter_units | PASS |
| 130 | old assignment is not billed as active | condition true | true | PASS |
| 131 | co-owner cannot reverse a final bill | error containing owner_only | owner_only | PASS |
| 132 | co-owner cannot correct opening credit | error containing owner_only | owner_only | PASS |
| 133 | swap_units removed | condition true | true | PASS |
| 134 | property rate change resets custom rates | condition true | true | PASS |
| 135 | manual water total splits exactly | condition true | true | PASS |
| 136 | override changes only that share | condition true | true | PASS |
| 137 | advance: period starting on departure date cannot be billed | error containing period_starts_after_departure | period_starts_after_departure | PASS |
| 138 | exit date must equal recorded departure | error containing differs_from_departure | exit_date_differs_from_departure | PASS |
| 139 | occupants cannot change after departure | error containing invalid_change | invalid_change | PASS |
| 140 | arrears: period starting on departure date cannot be billed | error containing period_starts_after_departure | period_starts_after_departure | PASS |
| 141 | cancelling a departure restores billing | 2 | 2 | PASS |
| 142 | unpaid advance bill on exit date is not charged | 0.00 | 0.00 | PASS |
| 143 | that bill is cancelled and kept | cancelled | cancelled | PASS |
| 144 | paid advance bill on exit date is returned | -5000.00 | -5000.00 | PASS |
| 145 | returned money is refunded once | 5000.00 | 5000.00 | PASS |
| 146 | one-off charge on the cancelled bill is carried | 300.00 | 300.00 | PASS |
| 147 | maintenance for the uncharged period is dropped | 0.00 | 0.00 | PASS |
| 148 | arrears: backdated exit drops the period starting that day | 5000.00 | 5000.00 | PASS |
| 149 | same day as anchor: nothing can be billed | error containing period_starts_after_departure | period_starts_after_departure | PASS |
| 150 | same-day exit on anchor costs nothing | 0.00 | 0.00 | PASS |
| 151 | same-day exit after paid advance bill refunds it | -5000.00 | -5000.00 | PASS |
| 152 | departure before anchor refused | error containing invalid_change | invalid_change | PASS |
| 153 | waiting for reading: next rent cannot be billed | error containing period_starts_after_departure | period_starts_after_departure | PASS |
| 154 | waiting for reading: exit still blocked | error containing close_water_period_first | close_water_period_first | PASS |
| 155 | after reading: one water charge, on the settlement | 1 | 1 | PASS |
| 156 | reading on the exclusive end date is not billed | 0 | 0 | PASS |
| 157 | reading on the day before the end date is billed | 800.00 | 800.00 | PASS |
| 158 | end date cannot move onto a billed reading | error containing assignment_history_is_fixed | assignment_history_is_fixed | PASS |
| 159 | individual start date is fixed | error containing assignment_history_is_fixed | assignment_history_is_fixed | PASS |
| 160 | individual assignment cannot move unit | error containing assignment_history_is_fixed | assignment_history_is_fixed | PASS |
| 161 | one individual meter cannot serve two units | error containing meter_already_assigned | meter_already_assigned | PASS |
| 162 | assignment utility must match meter | error containing foreign key | insert or update on table "meter_units" violates foreign key constraint "meter_u | PASS |
| 163 | meter utility cannot change | error containing meter_identity_is_fixed | meter_identity_is_fixed | PASS |
| 164 | common flag cannot change | error containing meter_identity_is_fixed | meter_identity_is_fixed | PASS |
| 165 | meter with open assignment cannot retire | error containing end_assignments_first | end_assignments_first | PASS |
| 166 | retirement is final | error containing meter_retirement_is_final | meter_retirement_is_final | PASS |
| 167 | billed individual assignment cannot be deleted | error containing assignment_history_is_fixed | assignment_history_is_fixed | PASS |
| 168 | member sees audit of meter assignment insert and update | condition true | true | PASS |
| 169 | member sees audit of bill readings | condition true | true | PASS |
| 170 | stranger sees no audit rows | 0 | 0 | PASS |
| 171 | no audit row lacks a workspace | 0 | 0 | PASS |
| 172 | rate counters are not audited | 0 | 0 | PASS |
| 173 | advance refund stores method, date, reference once | upi 2026-12-27 UTR1 | upi 2026-12-27 UTR1 | PASS |
| 174 | same refund id, other method | error containing request_id_reused | request_id_reused | PASS |
| 175 | same refund id, other date | error containing request_id_reused | request_id_reused | PASS |
| 176 | same refund id, other reference | error containing request_id_reused | request_id_reused | PASS |
| 177 | refund without method | error containing refund_mode_required | refund_mode_required | PASS |
| 178 | refund dated before the payment | error containing invalid_refund_date | invalid_refund_date | PASS |
| 179 | refund dated in the future | error containing invalid_refund_date | invalid_refund_date | PASS |
| 180 | editing a bill keeps its linked water share | 4500.00 | 4500.00 | PASS |
| 181 | share still points to a line on that bill | condition true | true | PASS |
| 182 | water line cannot be replaced by hand | error containing water_share_lines_are_protected | water_share_lines_are_protected | PASS |
| 183 | negative manual water total | error containing invalid_water_total | invalid_water_total | PASS |
| 184 | negative override | error containing invalid_water_amount | invalid_water_amount | PASS |
| 185 | table rejects negative share units | error containing check | new row for relation "water_shares" violates check constraint "water_shares_unit | PASS |
| 186 | table rejects negative share amount | error containing check | new row for relation "water_shares" violates check constraint "water_shares_amou | PASS |
| 187 | table rejects negative batch total | error containing check | new row for relation "water_batches" violates check constraint "water_batches_to | PASS |
| 188 | corrected reading restates the final bill | 4000.00 | 4000.00 | PASS |
| 189 | original final bill keeps its amount | cancelled 7200.00 | cancelled 7200.00 | PASS |
| 190 | old reading value retained | condition true | true | PASS |
| 191 | next tenant can start at the corrected value | condition true | true | PASS |
| 192 | corrected water share restates the final bill | 200.00 | 200.00 | PASS |
| 193 | other tenant share unchanged | 100.000 | 100.000 | PASS |
| 194 | old share values retained | condition true | true | PASS |
| 195 | co-owner cannot correct a share | error containing owner_only | owner_only | PASS |
| 196 | co-owner cannot correct a reading | error containing owner_only | owner_only | PASS |
| 197 | co-owner cannot transfer ownership | error containing owner_only | owner_only | PASS |
| 198 | co-owner cannot delete workspace | error containing owner_only | owner_only | PASS |
| 199 | ownership only to the co-owner | error containing new_owner_must_be_co_owner | new_owner_must_be_co_owner | PASS |
| 200 | former owner loses owner rights | error containing owner_only | owner_only | PASS |
| 201 | roles after transfer | co_owner,owner | co_owner,owner | PASS |
| 202 | delete needs the exact name | error containing name_does_not_match | name_does_not_match | PASS |
| 203 | deleted workspace is hidden from members | 0 | 0 | PASS |
| 204 | deleted workspace refuses writes | error containing not_authorised | not_authorised | PASS |
| 205 | only the current owner can restore | error containing not_authorised | not_authorised | PASS |
| 206 | records are retained after deletion | 1 | 1 | PASS |
| 207 | restore brings records back | 1 | 1 | PASS |
| 208 | A01 exit without set_departure | error containing departure_not_recorded | departure_not_recorded | PASS |
| 209 | A02 room change without set_departure | error containing departure_not_recorded | departure_not_recorded | PASS |
| 210 | A03 exit date differs from departure | error containing exit_date_differs_from_departure | exit_date_differs_from_departure | PASS |
| 211 | A04 same-day exit with positive final rent | error containing final_rent_must_be_zero | final_rent_must_be_zero | PASS |
| 212 | A05 cancel departure on a segment start restores history | 1:[2026-10-10,2026-11-01) 3:[2026-11-01,) | 1:[2026-10-10,2026-11-01) 3:[2026-11-01,) | PASS |
| 213 | A06 cancel departure before an occupant change restores history | 1:[2026-10-10,2026-11-01) 3:[2026-11-01,) | 1:[2026-10-10,2026-11-01) 3:[2026-11-01,) | PASS |
| 214 | A07 exit without a closing reading | error containing closing_reading_required | closing_reading_required | PASS |
| 215 | A08 reading after departure is never charged | 100 | 100 | PASS |
| 216 | A09 bill shows both reading dates | 2026-10-10 2026-12-20 | 2026-10-10 2026-12-20 | PASS |
| 217 | A10 earlier bill holding a post-departure reading blocks exit | error containing bill_includes | bill_includes_reading_after_departure | PASS |
| 218 | A11 intervals opened before a rate change keep the old rate | 200x8,100x10 | 200x8,100x10 | PASS |
| 219 | A12 rent change does not reach an earlier period | 5000.00 | 5000.00 | PASS |
| 220 | A13 rent changed mid-period: current period keeps old rent | 5000.00 | 5000.00 | PASS |
| 221 | A14 next period uses the new rent | 6000.00 | 6000.00 | PASS |
| 222 | A15 fixed charge change applies to periods starting after today | 0.00 then 300.00 | 0.00 then 300.00 | PASS |
| 223 | A16 open segment keeps its rate; the next one takes the new rate | 5,5,9 | 5,5,9 | PASS |
| 224 | A17 opening deposit is not a collection | condition true | true | PASS |
| 225 | A18 deposit receipt is in cash flow once | upi 2026-10-11 | upi 2026-10-11 | PASS |
| 226 | A19 changed deposit request | error containing request_id_reused | request_id_reused | PASS |
| 227 | A20 no direct deposit edit | error containing permission denied | permission denied for table rent_accounts | PASS |
| 228 | A21 deposit receipt after exit | error containing deposit_locked_after_exit | deposit_locked_after_exit | PASS |
| 229 | A22 owner adjustment after exit restates the refundable balance | 234.00 | 234.00 | PASS |
| 230 | A23 adjustment cannot exceed what is left | error containing invalid_deposit | invalid_deposit | PASS |
| 231 | A24 cancel refund without a method | error containing refund_mode_required | refund_mode_required | PASS |
| 232 | A25 cancel refund dated before the payment | error containing invalid_refund_date | invalid_refund_date | PASS |
| 233 | A26 bill-cancellation refund records its details | bank 2026-12-28 NEFT9 | bank 2026-12-28 NEFT9 | PASS |
| 234 | A27 settlement refund dated before the exit | error containing invalid_refund_date | invalid_refund_date | PASS |
| 235 | A28 settlement refund dated before the original payment | error containing invalid_refund_date | invalid_refund_date | PASS |
| 236 | A29 tenant shares plus property variance equal the meter total | 200=140+60 left 0 | 200=140+60 left 0 | PASS |
| 237 | A30 identical water request, other order | 74634446-af93-49a0-97fe-4fdc478833e6 | 74634446-af93-49a0-97fe-4fdc478833e6 | PASS |
| 238 | A31 same water request id, other total | error containing request_id_reused | request_id_reused | PASS |
| 239 | A32 same water request id, other accounts | error containing request_id_reused | request_id_reused | PASS |
| 240 | A33 no metered batch has unexplained units | condition true | true | PASS |
| 241 | A34 unit scope change while occupied | error containing unit_structure_is_fixed | unit_structure_is_fixed | PASS |
| 242 | A35 negative default rent | error containing check | new row for relation "units" violates check constraint "units_default_rent_check | PASS |
| 243 | A36 negative fixed charge | error containing check | new row for relation "units" violates check constraint "units_elec_fixed_check" | PASS |
| 244 | A37 property structure conflicting with units | error containing structure_conflicts | structure_conflicts_with_units | PASS |
| 245 | A38 portal lists payment, refund and deposit separately | deposit,payment,refund | deposit,payment,refund | PASS |
| 246 | A39 new table is closed to all app roles | condition true | true | PASS |
| 247 | A40 new function is closed to all app roles | condition true | true | PASS |
| 248 | A41 a replaced invitation no longer works | error containing invalid_invitation | invalid_invitation | PASS |
| 249 | A42 no invitation while a co-owner exists | error containing co_owner_exists | co_owner_exists | PASS |
| 250 | A43 co-owner cannot adjust a deposit | error containing owner_only | owner_only | PASS |
| 251 | B01 account-linked advance refund before exit | error containing invalid_refund_date | invalid_refund_date | PASS |
| 252 | B02 profile-level advance refund before exit | error containing invalid_refund_date | invalid_refund_date | PASS |
| 253 | B03 valid profile-level refund, retried, saved once | 1 100.00 | 1 100.00 | PASS |
| 254 | B04 refund key reused with another amount | error containing request_id_reused | request_id_reused | PASS |
| 255 | B05 while another account is active, profile advance follows the payment date only | condition true | true | PASS |
| 256 | B06 once no account is active, the latest exit date applies | error containing invalid_refund_date | invalid_refund_date | PASS |
| 257 | B07 negative consumption refused | error containing reading_out_of_sequence | reading_out_of_sequence | PASS |
| 258 | B08 affected shares recalculated | 50,50,250,250 | 50,50,250,250 | PASS |
| 259 | B09 billed tenant is credited | 6500.00 | 6500.00 | PASS |
| 260 | B10 exited tenant is credited too | -250.00 | -250.00 | PASS |
| 261 | B11 original bill keeps its lines | 1750.00 | 1750.00 | PASS |
| 262 | B12 old and new reading kept | condition true | true | PASS |
| 263 | B13 retry posts nothing more | 2 2 | 2 2 | PASS |
| 264 | B14 same request id, other value | error containing request_id_reused | request_id_reused | PASS |
| 265 | B15 unrelated meter tenant unaffected | 5050.00 | 5050.00 | PASS |
| 266 | B16 batches still reconcile | 0 | 0 | PASS |
| 267 | B17 co-owner cannot correct a common reading | error containing owner_only | owner_only | PASS |
| 268 | B18 vacant period correction stays reconciled | 20 20 0 | 20 20 0 | PASS |
| 269 | B19 a manual override keeps its amount through a meter correction | condition true | true | PASS |
| 270 | B20 cancel is still refused for that bill | error containing water_bill_of_exited_account | water_bill_of_exited_account | PASS |
| 271 | B21 unpaid bill: balance corrected | 5200.00 | 5200.00 | PASS |
| 272 | B22 other tenant in the batch unaffected | 5500.00 | 5500.00 | PASS |
| 273 | B23 original bill unchanged | 5500.00 | 5500.00 | PASS |
| 274 | B24 partly paid bill: balance corrected | 4200.00 | 4200.00 | PASS |
| 275 | B25 fully paid bill: difference becomes refundable | condition true | true | PASS |
| 276 | B26 refund of the difference is paid once | -300.00 then 0 | -300.00 then 0 | PASS |
| 277 | B27 after final settlement an increase becomes a receivable | condition true | true | PASS |
| 278 | B28 correcting to the same amount is refused | error containing no_change | no_change | PASS |
| 279 | B29 after an advance refund: a payable is created | condition true | true | PASS |
| 280 | B30 earlier refunds untouched | 6000.00 | 6000.00 | PASS |
| 281 | B31 retry creates one adjustment | -1000.00 1 | -1000.00 1 | PASS |
| 282 | B32 the payable is refunded once only | -1000.00 then 0 | -1000.00 then 0 | PASS |
| 283 | B33 an increase creates a receivable | 500.00 | 500.00 | PASS |
| 284 | B34 a corrected bill cannot also be reversed | error containing bill_has_corrections | bill_has_corrections | PASS |
| 285 | B35 original final bill unchanged | 4000.00 | 4000.00 | PASS |
| 286 | B36 after deposit settlement: difference payable, deposit history kept | condition true | true | PASS |
| 287 | B37 amount owed back | -2000.00 | -2000.00 | PASS |
| 288 | B38 after a room change and later deposit settlement | condition true | true | PASS |
| 289 | B39 co-owner cannot correct a bill | error containing owner_only | owner_only | PASS |
| 290 | B40 closing reading required | error containing closing_reading_required | closing_reading_required | PASS |
| 291 | B41 opening reading required | error containing opening_reading_required | opening_reading_required | PASS |
| 292 | B42 decreasing closing reading | error containing reading_lower_than_previous | reading_lower_than_previous | PASS |
| 293 | B43 retry creates one meter | cfe00fba-4413-4153-921d-3f967448f2ef 1 | cfe00fba-4413-4153-921d-3f967448f2ef 1 | PASS |
| 294 | B44 assignments meet with no gap or overlap | condition true | true | PASS |
| 295 | B45 mid-period: old and new consumption each billed once | 100+150 | 100+150 | PASS |
| 296 | B46 after a bill: only the tail of the old meter, zero on the new | 50+0 | 50+0 | PASS |
| 297 | B47 historical bill unchanged | 50 | 50 | PASS |
| 298 | B48 replacement dated before a billed reading | error containing reading_exists_after | reading_exists_after_replacement_date | PASS |
| 299 | B49 hand-ended meter cannot be followed by a new one while occupied | error containing use_replace_meter | use_replace_meter | PASS |
| 300 | B50 closing marker cannot be written directly | error containing permission denied | permission denied for table meter_units | PASS |
| 301 | B51 exit after replacement needs the new meter reading | error containing closing_reading_required | closing_reading_required | PASS |
| 302 | B52 exit bills both meters | 100+40 | 100+40 | PASS |
| 303 | B53 common meter replacement is blocked | error containing common_meter_replacement_not_supported | common_meter_replacement_not_supported | PASS |
| 304 | B54 manual batch reconciles; unlisted unit gets nothing | 1000=1000+0 reconciled | 1000=1000+0 reconciled | PASS |
| 305 | B55 positive variance | 1000=900+100 reconciled_with_variance | 1000=900+100 reconciled_with_variance | PASS |
| 306 | B56 negative variance | 1000=1200+-200 reconciled_with_variance | 1000=1200+-200 reconciled_with_variance | PASS |
| 307 | B57 correction after billing adjusts once | condition true | true | PASS |
| 308 | B58 invalid amount | error containing invalid_amount | invalid_amount | PASS |
| 309 | B59 request id reused for another amount | error containing request_id_reused | request_id_reused | PASS |
| 310 | B60 correction after settlement creates a payable | condition true | true | PASS |
| 311 | B61 identical adjustment applied once | 150.00 | 150.00 | PASS |
| 312 | B62 same id, other amount | error containing request_id_reused | request_id_reused | PASS |
| 313 | B63 same id, other reason | error containing request_id_reused | request_id_reused | PASS |
| 314 | B64 same id, other account | error containing request_id_reused | request_id_reused | PASS |
| 315 | B65 receipt id reused as adjustment | error containing request_id_reused | request_id_reused | PASS |
| 316 | B66 departure date is the first non-occupied day (20 and 10 days) | 200/100 | 200/100 | PASS |
| 317 | B67 owner sees what is retained before deactivating | condition true | true | PASS |
| 318 | B68 access is off while deactivated | 0 | 0 | PASS |
| 319 | B69 co-owner cannot restore | error containing not_authorised | not_authorised | PASS |
| 320 | B70 restore returns all history | condition true | true | PASS |
| 321 | B71 future app function closed to PUBLIC, anon, authenticated, service_role | condition true | true | PASS |
| 322 | B72 future app table and sequence closed | condition true | true | PASS |
| 323 | B73 anon and service_role cannot call the new functions | condition true | true | PASS |
| 324 | B74 new tables have RLS | condition true | true | PASS |
| 325 | co-owner cannot set UPI | error containing owner_only | owner_only | PASS |
| 326 | co-owner cannot update UPI directly | error containing permission denied | permission denied for table workspaces | PASS |
| 327 | no direct payment writes | error containing permission denied | permission denied for table payments | PASS |
| 328 | no direct occupant writes | error containing permission denied | permission denied for table rent_accounts | PASS |
| 329 | meter_units trigger runs for a member | error containing close_water_period_first | close_water_period_first | PASS |
| 330 | UPI unchanged and change audited | condition true | true | PASS |
| 331 | stranger sees no row in any table or view | condition true | true 42 | PASS |
| 332 | stranger cannot set policy | error containing not_authorised | not_authorised | PASS |
| 333 | stranger cannot preview an exit | error containing not_authorised | not_authorised | PASS |
| 334 | stranger cannot bill | error containing not_authorised | not_authorised | PASS |
| 335 | anon can execute no function | condition true | true | PASS |
| 336 | portal functions closed to users | condition true | true | PASS |
| 337 | definer functions pin search_path | condition true | true | PASS |
| 338 | portal link readable | condition true | true | PASS |
| 339 | regenerate revokes the old link | condition true | true | PASS |
| 340 | issue checks the actor | error containing not_authorised | not_authorised | PASS |
| 341 | rate limit | condition true | true | PASS |
| 342 | revoked link stops at once | condition true | true | PASS |
| 343 | archived tenant gets no new link | error containing not_authorised | not_authorised | PASS |
| 344 | K01 unpaid corrected advance bill, then exit | 0.00 | 0.00 | PASS |
| 345 | K02 partly paid corrected advance bill, then exit | -2000.00 | -2000.00 | PASS |
| 346 | K03 fully paid, corrected down, then exit | -5000.00 | -5000.00 | PASS |
| 347 | K04 corrected up with adjustment paid, then exit | -6000.00 | -6000.00 | PASS |
| 348 | K05 correction credit already refunded, then exit | -4000.00 | -4000.00 | PASS |
| 349 | K06 room change after correcting an advance bill | closed 0.00 5000.00 | closed 0.00 5000.00 | PASS |
| 350 | K07 corrected one-off charge is carried at its corrected value | 500.00 | 500.00 | PASS |
| 351 | K08 repeated exit changes nothing | not_active 0 | not_active 0 | PASS |
| 352 | K09 prepaid credit cannot include rent already credited back | error: invalid_prepaid_credit | error: invalid_prepaid_credit | PASS |
| 353 | K10 prepaid credit up to the corrected rent | -5000.00 | -5000.00 | PASS |
| 354 | K11 sequence A: rent, reading, share | 7200.00 | 7200.00 | PASS |
| 355 | K12 sequence B: reading, share, rent | 7200.00 | 7200.00 | PASS |
| 356 | K13 sequence A after full payment and settlement | -5000.00 | -5000.00 | PASS |
| 357 | K14 sequence B after full payment and settlement | -5000.00 | -5000.00 | PASS |
| 358 | K15 sequence A with an increase | 1000.00 | 1000.00 | PASS |
| 359 | K16 same charge twice and a second charge type | 11800.00 | 11800.00 | PASS |
| 360 | K17 cycle bill: wrong reading, unpaid | 5400.00 | 5400.00 | PASS |
| 361 | K18 cycle bill: wrong reading, fully paid | 0.00 | 0.00 | PASS |
| 362 | K19 cycle bill: reading was too low | 6600.00 | 6600.00 | PASS |
| 363 | K20 next tenant can start at the true reading | ok | ok | PASS |
| 364 | K21 reading correction after a prepaid refund | 0.00 settlement_pending | 0.00 settlement_pending | PASS |
| 365 | K22 closing reading of a replaced meter | 5640.00 | 5640.00 | PASS |
| 366 | K23 reading correction retried and reused | 5400.00 request_id_reused | 5400.00 request_id_reused | PASS |
| 367 | K24 decreasing consumption refused | error: reading_out_of_sequence | error: reading_out_of_sequence | PASS |
| 368 | K25 transfer bill refused; correct the source instead | not_correctable 4000.00 | not_correctable 4000.00 | PASS |
| 369 | K26 forty random tenancies conserve money | 0 of 40 broken | 0 of 40 broken | PASS |
| 370 | K29 reading correction after a hand correction never credits below zero | 5000.00 | 5000.00 | PASS |
| 371 | K30 corrected shared water on an advance bill, then exit | 5200.00 | 5200.00 | PASS |
| 372 | K31 corrected meter reading on an advance bill, then exit | 5400.00 | 5400.00 | PASS |
| 373 | K27 another workspace cannot correct a reading | error: owner_only | error: owner_only | PASS |
| 374 | K28 no ledger invariant is violated |  |  | PASS |

## Parallel
- PASS 10 parallel retries make one payment
- PASS 10 distinct parallel payments all saved
- PASS no bill over-allocated
- PASS no payment over-spent
- PASS 5 parallel reversals give one replacement
- PASS 10 parallel corrections post one adjustment
- PASS 10 parallel deposit adjustments apply once
- PASS 5 parallel replacements create one new meter
- PASS 10 parallel refunds pay once

## Concurrency
- PASS replacement then bill generation
- PASS bill after replacement holds old tail once
- PASS replacement then tenant departure
- PASS bill generation then replacement
- PASS two different tenancies in one workspace
- PASS 10 retries of one replacement make one meter
- PASS 10 different replacements all succeed
- PASS no deadlock reported

## Portal and columns
- PASS S1 issue first: no unrevoked link after deactivation
- PASS S1 issue first: link stays dead after restore
- PASS S2 deactivation first: issue is refused
- PASS S2 deactivation first: no unrevoked link
- PASS S2 deactivation first: nothing live after restore
- PASS S3 40 unordered pairs: rounds leaving an unrevoked link
- PASS S3 40 unordered pairs: rounds with a live link after restore
- PASS S3 no deadlock
- PASS S4 link works before deactivation
- PASS S4 deactivate then restore: old link stays revoked
- PASS S5 issue on a deactivated workspace is refused
- PASS S6 restore revokes any stray link
- PASS S7 a link issued after restore works
- PASS S8 issue during a restore waits, then works
- PASS C anon cannot update meter_units.closing_reading_id
- PASS C anon cannot insert meter_units.closing_reading_id
- PASS C authenticated cannot update meter_units.closing_reading_id
- PASS C authenticated cannot insert meter_units.closing_reading_id
- PASS C service_role cannot update meter_units.closing_reading_id
- PASS C service_role cannot insert meter_units.closing_reading_id
- PASS C up_public cannot update meter_units.closing_reading_id
- PASS C up_public cannot insert meter_units.closing_reading_id
- PASS meter assignment default uses the India date

## Hardening
- PASS service_role has no table or view write privilege
- PASS service_role has no sequence privilege
- PASS service_role refused: insert into payments default values
- PASS service_role refused: update rent_accounts set rent=0
- PASS service_role refused: delete from audit_log
- PASS service_role refused: update portal_links set revoked_at=null
- PASS service_role keeps exactly the four portal functions
- PASS portal functions still run as service_role
- PASS every directly writable table is serialized
- PASS direct update of workspaces then a ledger write
- PASS direct update of properties then a ledger write
- PASS direct update of floors then a ledger write
- PASS direct update of units then a ledger write
- PASS direct update of tenant_profiles then a ledger write
- PASS direct update of documents then a ledger write
- PASS 25 rounds of restore beside direct writes: errors

## Upgrade
- PASS upgrade of empty V1.2.5 applies
- PASS catalog query returns a real catalog
- PASS catalog identical: V1.2.5 upgraded vs fresh (2874 lines)
- PASS comparison detects one extra column grant
- PASS 05 and 08 on upgraded database
- PASS 06 on upgraded database
- PASS 10 on upgraded database
- PASS 11 on upgraded database
- PASS 09 on upgraded database
- PASS populated V1.2.5 has bills
- PASS upgrade of populated V1.2.5 applies
- PASS no financial or meter row changed
- PASS V1.2.4 to 1.2.5 to 1.2.6 applies
- PASS catalog identical: chain from V1.2.4 vs fresh
- PASS patch applies to a populated V1.2.6
- PASS patch revokes the stranded link
- PASS patch changes no financial or meter row
- PASS catalog identical: patched V1.2.6 vs fresh

## Portal token
- PASS same link gives the same token
- PASS valid token verifies
- PASS tampered token refused
- PASS unknown key version refused
- PASS other secret refused
- PASS stored value is a hash
- PASS short secret refused

## Edge Function
- PASS preflight allows POST and OPTIONS
- PASS preflight allows only the app origin
- PASS preflight allows authorization header
- PASS valid token returns data, not cached
- PASS forged token refused
- PASS revoked link refused
- PASS staff action needs sign-in
- PASS copy rebuilds the same token
- PASS issue stores a hash, never the token
- PASS limit key ignores x-forwarded-for
- PASS per-link limit applies across IPs
- PASS per-IP limit cannot be reset by spoofing
- PASS missing client IP does not throttle everyone at 30
- PASS GET refused

## Hardening on the patch-1 build
- FAIL service_role has no table or view write privilege got=39 want=0
- FAIL service_role has no sequence privilege got= want=0
- FAIL service_role refused: insert into payments default values got=0 want=1
- FAIL service_role refused: update rent_accounts set rent=0 got=0 want=1
- FAIL service_role refused: delete from audit_log got=0 want=1
- FAIL service_role refused: update portal_links set revoked_at=null got=0 want=1
- PASS service_role keeps exactly the four portal functions
- PASS portal functions still run as service_role
- FAIL every directly writable table is serialized got=6 want=0
- PASS direct update of workspaces then a ledger write
- FAIL direct update of properties then a ledger write got=overlapped want=serialized
- FAIL direct update of floors then a ledger write got=overlapped want=serialized
- FAIL direct update of units then a ledger write got=overlapped want=serialized
- FAIL direct update of tenant_profiles then a ledger write got=overlapped want=serialized
- FAIL direct update of documents then a ledger write got=overlapped want=serialized
- PASS 25 rounds of restore beside direct writes: errors
