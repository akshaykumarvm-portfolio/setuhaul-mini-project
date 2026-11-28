# Hand-in 5 · Integrity proof

> What this shows (brief): *a test that sends competing requests for the same slot and shows no double booking.*
> Code: [`tests/integrity/test_race.py`](../../tests/integrity/test_race.py). Output:
> [final_test_output.txt](../evidence/final_test_output.txt). Decision 13 in the [register](2_decision_register.md).

## 1. The claim

**Two drivers can never be promised the same dock time.** That holds when they press "yes" in the same
millisecond, when a messaging channel retries a request, and even if the application code had a bug.

## 2. How it is enforced (three layers)

| Layer | What it does | Fails how? |
| --- | --- | --- |
| **1. Transaction + row locks** | Every hold, request and confirm runs in one PostgreSQL transaction. It locks the slot rows in a fixed order (`SELECT ... FOR UPDATE`) and re-checks feasibility *under the lock*. Then it writes claim rows. | The second writer waits, re-reads the claim, and gets `SLOT_TAKEN` with fresh options |
| **2. Partial unique indexes** | `ux_active_claim_per_slot` (one active booking claim per slot) and `ux_active_hold_claim_per_slot` (one active hold per slot), plus the snapshot's own one-appointment-per-slot and one-current-appointment-per-shipment indexes | The database rejects the insert with a unique violation, even if layer 1 were skipped |
| **3. Idempotency keys** | Each write tool call carries `thread:tool:call_id`; a retry returns the first result | A duplicate request becomes `ALREADY_REQUESTED`, not a second booking |

The snapshot's two indexes cover only `appointments`. They do **not** cover holds, multi-slot bookings (a 75-minute
unload spans two slots), or overlapping unloads on one dock (audit A2, A14). The added claim tables and invariants
close those gaps.

## 3. The attack

The booking service runs as a real `uvicorn` process. Clients call it over HTTP, exactly as the agent and console do.
All racers target **SLOT-JAI-019 (D2 12:00-13:00)**. Each round starts every client at the same instant, with
jitter.

| Test | Attack | Pass condition |
| --- | --- | --- |
| `test_hold_race_threads` | 10 clients (threads) hold the same slot, **100 rounds** | Exactly 1 `OK` + 9 `SLOT_TAKEN` every round |
| `test_hold_race_processes` | Same with 10 **separate OS processes**, 100 rounds | Same |
| `test_request_race_one_hold` | 10 clients turn **one hold** into a booking at once (different idempotency keys), 20 rounds | Exactly 1 pending appointment, 9 `ALREADY_REQUESTED` |
| `test_db_guard_rejects_second_claim_even_if_app_checks_are_skipped` | 10 writers **bypass every application check** and insert a claim straight into the DB, 20 rounds | The unique index lets exactly 1 through |
| `test_invariants_hold_on_fresh_snapshot` | No attack | Invariants clean before anything runs |

After each round (or every 10 rounds) the **invariant queries** (`booking/invariants.py`) must all return zero rows:

| Invariant | Meaning |
| --- | --- |
| `one_active_claim_per_slot` | No slot claimed twice |
| `one_active_appointment_per_slot` | No slot with two live appointments |
| `no_overlapping_intervals_per_dock` | No two unloads overlap on one dock (real unload length, not slot length) |
| `one_current_appointment_per_shipment` | No truck with two live bookings |
| `no_live_hold_on_booked_slot` | No hold sitting on a booked slot |
| `one_active_hold_per_slot` | No slot held for two drivers |
| `claims_match_status` | Claim rows agree with appointment status |

## 4. Result

From [final_test_output.txt](../evidence/final_test_output.txt):

```
[threads]       100 rounds x 10 clients: 100 holds granted, 900 SLOT_TAKEN, 0 double holds; invariants clean
[processes]     100 rounds x 10 clients: 100 holds granted, 900 SLOT_TAKEN, 0 double holds; invariants clean
[request race]   20 rounds x 10 clients:  20 bookings, 180 ALREADY_REQUESTED; invariants clean
[db guard]      direct inserts bypassing app checks: exactly 1 claim per round; invariants clean
```

**2,400 competing attempts, 240 winners, one per round, 0 double bookings.**

## 5. The same thing on the deployed system

* **Scenario S4** ([hand-in 4](4_scenario_run.md)): SHP1006 and SHP1012 pick D2 12:00 at the same instant against
  the live AWS stack. One gets HTTP 200 `HELD`; the other gets HTTP 409 `SLOT_TAKEN` with fresh options.
* **Scenario S3**: in a surge, four loads chase the same 11:00-13:00 slots. All four end up confirmed with no
  overlap, and a NORMAL load cannot take a slot just shown to a CRITICAL one.
* After the full scenario run, the invariant queries on the **live database** return **0** violations (rubric row
  "Conflicting or duplicate allocations" in hand-in 4).

## 6. What this does not prove

* It proves one database. A multi-region or multi-database setup would need the same claim to be made in one place.
* Feasibility (is this the *right* slot?) is proved separately: by `tests/feasibility/` and by re-checking inside
  hold, request and confirm. This hand-in proves the slot is never *promised twice*.
