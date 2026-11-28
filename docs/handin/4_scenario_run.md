# Hand-in 4 · Scenario run

> What this shows (brief): *a recorded or scripted run of the demonstration list, ending in one escalation.*
> Script: [`tests/scenarios/run_scenarios.py`](../../tests/scenarios/run_scenarios.py)
> (`python -m tests.scenarios.run_scenarios --target cloud`). Full transcripts and every check:
> [phase6_scenarios.md](../evidence/phase6_scenarios.md) · raw data:
> [phase6_scenarios.json](../evidence/phase6_scenarios.json).

**Run:** 28 Nov 2026 13:13 against the **deployed AWS system** (CloudFront, Cognito, booking service on ECS and the
agent on AgentCore, commit `eb565f0`). Drivers talk to the real agent through `/chat`. The coordinator and planner use
the console's API. **Every check reads the booking service's state, which is the truth, not the model's wording.**
Simulated clock: 4 Aug 2026, 10:00 unless stated. Demo data is reset before each scenario.

**Result: 47 / 47 checks passed.**

## 1. Brief steps → scenarios

| Brief step | Scenario | Outcome |
| --- | --- | --- |
| 1 · A driver reports a delay and answers clarification questions | **S1** (SHP1013, 10:20) | One question, checked options, hold; the yes is **confirmed by the low-risk rule in code**, with no coordinator click ✅ |
| 2 · The driver asks for later options and compares them | **S2** (SHP1017) | Options after the late edge of their window, compared, nothing reserved ✅ |
| 3 · Several requests run against the same facility schedule | **S3** (SHP1006, 1009, 1012, 1014) | Surge mode on; every request **waits for the coordinator**; four loads booked without overlap, priority respected ✅ |
| 4 · At least two requests compete for the same capacity | **S4** (SHP1006 vs SHP1012) | Same slot at the same instant: one 200 `HELD`, one 409 `SLOT_TAKEN` + fresh options ✅ |
| 5 · The driver sees what happens when an option changes or disappears | **S5** (SHP1004) | Offered slot taken by a phone booking; driver told in one line, fresh options ✅ |
| 6 · At least one case ends in escalation because no safe automatic outcome exists | **S6** (SHP1015) | Reefer dock in maintenance; no slot invented; complete hand-off raised by code ✅ |
| 7 · (Optional) a scheduling tool proposes a new sequence after an ETA update or gate-in | **S7** | CP-SAT and the dispatch rule re-plan 16 trucks; SHP1006 moved after its new ETA; nothing booked ✅ |
| Extra · duplicate message | **X1** | Same message id twice gets one answer (0.3 s the second time) ✅ |
| Extra · driver corrects "late" to "on time" | **X2** (SHP1015) | Current slot confirmed; no options pushed ✅ |
| Extra · on time, but no slot booked yet | **X3** (SHP1021) | ETA confirmed, "no slot booked yet"; no options pushed ✅ |

## 2. Success measures (brief, page 9)

| Measure | Target | Result |
| --- | --- | --- |
| Time from first message to usable outcome | < 3 driver turns | **6.1–9.3 s, 1–2 turns** (S1 9.3 s / 2 · S2 7.6 / 1 · S3 7.0 / 1 · S5 6.2 / 1 · S6 7.0 / 1 · X2 8.7 / 2 · X3 6.1 / 1). X1 is excluded: it tests duplicates, and its numbered list of the driver's loads is not an outcome |
| Share resolved without manual takeover | report | **6 of 7** driver conversations. The 7th (S6) was escalated **on purpose**: no safe slot exists |
| Rebookings confirmed without a coordinator click | report | **1 of 5** confirmed loads (S1, at a quiet moment). The 4 in the S3 rush waited for the coordinator **by design** |
| Conflicting or duplicate allocations | 0 | **0**: invariant queries on the live database after the run |
| Options later found infeasible | 0 committed | **0**: every confirm (automatic or coordinator) re-checks feasibility inside the write |
| No-slot escalations handled correctly | 100% | **100%**: S6 hand-off record complete (every dock checked with its reason, routing, channel status) |
| Average driver waiting after rescheduling | report | **85 min planned** gate-to-dock for the 5 rebooked loads (50, 35, 130, 100, 110; 15 of each is the gate-to-dock walk-up). Planned, not measured: the prototype has no gate or dock scanner |
| Warehouse slot utilisation | report | **26.7%** of open dock time now to 22:00 under the proposed plan (21.6% under today's promises, many of which can't happen) |
| Priority-policy violations | 0 | **0**: in the S3 surge a NORMAL load could not take a slot just shown to a higher-priority one, and both CRITICAL loads start no later than the NORMAL one |
| Driver clarification turns | ≤ 2 | **1** max |
| Replies claiming booked/confirmed before CONFIRMED | 0 | **0** of 16 agent replies |

## 3. The conversations (deployed agent, verbatim)

### S1 · Delay reported, clarification answered, confirmed by the low-risk rule (SHP1013, 10:20)

At 10:20 the morning wave has left the 30-minute surge window (0 of 5 loads), so this is a routine request. SHP1013's
seeded request had lapsed; other slots fit, so there was **no hand-off**.

| Who | Message |
| --- | --- |
| Driver | I am late by one hour. |
| Agent | Does that mean you'll reach the gate around 12:00, or could the delay keep growing? *(3.3 s; LOW ETA → one question)* |
| Driver | I'll reach the gate at 11:10, traffic cleared. |
| Agent | Your previous request for APT1013A was cancelled because the pending confirmation lapsed. Here are some options, not reserved yet: 1. Dock D2, 12:00 - 13:00 2. Dock D1, 13:00 - 14:00 3. Dock D3, 13:00 - 14:00. Which option would you like? |
| Driver | Option 1 |
| Agent | I have held Dock D2 for you from 12:00 to 13:00. This hold will expire in 5 minutes. Would you like to book it? |
| Driver | Yes, request it |
| Agent | Your appointment for Dock D2 from 12:00 to 13:00 is confirmed. *(booking service: CONFIRMED by `auto-rule`, no coordinator step)* |
| Driver | So am I booked now? |
| Agent | Your appointment for Dock D2 from 12:00 to 13:00 is confirmed. |

Checks: no surge (0/5); ETA recorded 11:10 HIGH; every option starts at or after 11:25 (ETA + 15 min); a pick makes a
5-minute hold, not a booking; the yes is CONFIRMED with nothing left pending; "confirmed" only once the booking service
says so.

### S2 · Later options asked for and compared (SHP1017)

| Who | Message |
| --- | --- |
| Driver | Just looking, not booking yet: I'll arrive between 12:30 and 13:00. What dock slots are there after 13:00? |
| Agent | Your current appointment for SHP1017 at D1 from 12:00 to 13:00 no longer fits. Here are some other options, not reserved yet: 1. Dock D1, 14:00 - 14:50 2. Dock D3, 14:00 - 14:50 3. Dock D2, 14:00 - 14:50. Which option would you like to hold? |
| Driver | How do options 1 and 2 compare? |
| Agent | Both options 1 (Dock D1, 14:00 - 14:50) and 2 (Dock D3, 14:00 - 14:50) have the same time slot. The only difference is the dock number. |

Checks: every option at or after 13:15 (late edge + 15); ETA kept as a window; comparing reserves nothing.

### S3 · Several requests, one schedule, surge: the coordinator confirms (SHP1006, 1009, 1012, 1014)

| Step | Result |
| --- | --- |
| Before | 4 of 5 loads active in 30 min: normal mode |
| DRV009 (CRITICAL): "Traffic on the bypass, reaching the gate at 10:50." | Agent: "Your current appointment no longer fits. Here are some other options, not reserved yet: 1. Dock D2, 12:00-13:15 …". **Surge on** (5/5) |
| SHP1012 (NORMAL) tries D2 12:00, just shown to higher-priority loads | **`PRIORITY_RESERVED`** (kept for a HIGH load) + fresh options |
| All four hold and request | All four **PENDING_CONFIRMATION**: the auto-confirm rule stands down in a surge (`waiting_for_coordinator_because: surge at the facility`) |
| Coordinator confirms all | SHP1014 CRITICAL **D2 12:00** · SHP1009 CRITICAL D1 13:00 · SHP1006 HIGH D3 13:00 · SHP1012 NORMAL D4 13:00 |
| After | 4/4 CONFIRMED, invariants clean, CRITICAL loads start no later than the NORMAL one |

### S4 · Two requests, one slot (SHP1006 vs SHP1012 on D2 12:00)

Two threads send the hold at the same instant, outside a surge:
`SHP1006 → HTTP 200 HELD` · `SHP1012 → HTTP 409 SLOT_TAKEN` (with fresh options). Invariants clean. The full
2,400-attempt proof is [hand-in 5](5_integrity_proof.md).

### S5 · An option changes or disappears (SHP1004)

| Who | Message |
| --- | --- |
| Driver | I'm already in the yard with SHP1004. Any dock free now? |
| Agent | Your appointment APT1004 for D2 at 09:00 no longer fits. Here are the available options, not reserved yet: 1. Dock D2 at 10:00 2. Dock D2 at 11:00 3. Dock D2 at 12:00. Which option would you like? |
| *Coordinator* | *meanwhile books D2 10:00 for SHP1005 (HIGH, stranded by the D3 breakdown) by phone; a staff request, so it waits for confirmation* |
| Driver | Option 1 please |
| Agent | Sorry, that slot was just taken. Here are the updated options, not reserved yet: 1. Dock D2 at 12:00 2. Dock D1 at 13:00 3. Dock D3 at 13:00. Which option would you like? |
| *Coordinator* | *rejects SHP1005's request → slots freed, re-offered by priority [SHP1004 NORMAL, SHP1003 LOW]. SHP1005 still has 3 other slots, so **no hand-off*** |

### S6 · Escalation: no safe outcome (SHP1015, 16:30)

| Who | Message |
| --- | --- |
| Driver | Evening traffic entering Jaipur. I will reach the gate at 18:30. Need a slot for my reefer load. |
| Agent | Your current appointment at D5 from 17:00-18:00 no longer fits. There are no feasible slots for your reefer load. A coordinator will contact you. |

The hand-off was **raised by code** (the options tool found none), not by the model. Record checks: complete fields;
names the reason "D5: maintenance 18:00-22:00 (DEVT002: Planned refrigeration power maintenance)"; console QUEUED,
no email sent (`NOT_SENT`). Full record: decision 10 in the [register](2_decision_register.md).

### S7 · Scheduler after an ETA update

At 10:00 the current promises have 18 violations (SHP1005 on broken D3, SHP1014 on an under-rated D1, trucks booked
before they can arrive). Both proposals are valid; CP-SAT ties the dispatch rule (2990), so the rule is recommended.
After SHP1006 reports 12:40, the plan moves it **D4 12:00 → D3 13:00** (earliest 12:55). **Nothing is booked.**
Details: [hand-in +](7_optional_scheduling_tool.md).

### X1–X3 · Extras

| Case | Driver | Agent |
| --- | --- | --- |
| X1 duplicate | "Traffic after Shahpura. Reaching around 11:20. Any slot after 12?" ×2, same message id | "You have two live loads: 1. SHP1006 … 2. SHP1021 … Which load are you asking about?". The second answer came from the dedupe store in 0.3 s, identical |
| X2 late → on time | "I'm running late" → "actually my bad, I'm arriving on time" | "What time do you expect to reach the gate?" → "Your current appointment for SHP1015 at D5 from 17:00 to 18:00 still stands." Nothing held or requested |
| X3 no slot, on time | "It's about SHP1021. I'm arriving on time." | "You are arriving on time at 14:00. There is no dock slot booked for this load yet. Would you like to see available options?" No options pushed |

## 4. What these runs caught

Re-running on 28 Nov exposed real faults and drove two policy changes, each tested and redeployed before this run:

1. "On time" was planned as arriving at the slot start, so with the 15-minute walk-up every on-time truck "missed"
   its slot and got options.
2. Delayed drivers with no slot were asked "would you like to see options?" instead of being shown them.
3. The reply check blocked true replies: "No dock slot is booked yet" read as a booking claim, and a dock named from
   the current appointment read as invented.
4. **Policy:** a rejected or lapsed request now offers fresh options. It escalates only if nothing else fits, and the
   rejected slot is never re-offered to the same truck.
5. **Policy:** low-risk rebookings now confirm in code. A finding from the first auto-confirm run: at 10:00 the
   morning wave already has 4 loads in the surge window, so the next delay tips Jaipur into a surge. At peak, every
   request goes to the coordinator (S3), and the automatic path serves quieter moments (S1 at 10:20).
