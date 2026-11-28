# Hand-in + (optional) · Facility scheduling tool

> What this shows (brief): *a facility-level tool with an explicit objective, and a comparison with simple dispatch
> rules on the competing-trucks snapshot.* Code: `booking/scheduling/`. Full generated report:
> [phase5_comparison.md](../evidence/phase5_comparison.md) (`python -m booking.scheduling`).

## 1. What it is

The agent looks after one driver. This tool looks at **one facility and all its trucks together** and proposes a
sequence. It reads only structured data, never chat text, and it **books nothing**. Every change it suggests still goes
through hold, then request, then coordinator confirmation.

| Business idea | In the model |
| --- | --- |
| Truck / shipment | Job |
| Dock door | Machine (limited resource), with type and weight limits |
| Latest ETA + 15 min gate-to-dock | Release time (earliest dock start) |
| Gate-in | Evidence the truck is available now |
| Unload duration | Processing time |
| Appointment | Due time (the promised start) |
| Truck already unloading | Fixed task (frozen) |
| Priority | Weight: CRITICAL 8, HIGH 4, NORMAL 2, LOW 1 |

## 2. Objective, in plain words

In this order:

1. **Fewer high-priority trucks late against what they were promised** (priority-weighted lateness).
2. **Less waiting** after a truck could have started.
3. **Fewer changes** to slots already promised to drivers.

Plans that need coordinator approval (after 21:00) or leave a truck with no slot are heavily penalised. Trucks with
contradictory data (one driver on two trucks) carry the lowest weight, so they never push confirmed work aside.

## 3. Two methods, one judge

| Method | How | Why |
| --- | --- | --- |
| **Dispatch rule** (baseline) | Highest priority first, then earliest dock start; each truck takes the earliest compatible free dock | Simple, transparent, explainable to a planner |
| **CP-SAT** (OR-Tools) | Constraint model of the same rules, same objective; seeded with the dispatch-rule plan, 5-second limit | Can trade one truck's delay for another's when the rule's greedy order is wrong |

Both plans go through **one validator** (same feasibility rules as booking) and **one scoring function**. CP-SAT
starts from the rule's plan, so it can only match or beat it.

## 4. Result on the snapshot (Jaipur DC, 4 Aug 2026)

| Sim time | Weighted lateness: rule → CP-SAT | Waiting min: rule → CP-SAT | Valid |
| --- | --- | --- | --- |
| 09:00 | 2080 → **1840** | 710 → **560** | yes |
| 09:30 | 2510 → **2390** | 820 → **790** | yes |
| **10:00 (competing trucks)** | 3020 → 3020 | 685 → 685 | yes |
| 10:30 | 3920 → **3770** | 990 → 990 | yes |
| 11:00 | 4160 → **3950** | 1110 → **1050** | yes |
| 11:30 | 5260 → **5140** | 1495 → **1435** | yes |
| 12:00 | 5500 → 5500 | 1300 → 1300 | yes |
| 13:00 | 7410 → 7410 | 1260 → 1260 | yes |
| 16:30 | 15990 → **15780** | 1515 → **1395** | yes |

**The competing-trucks moment, 10:00, with 16 trucks:**

| Measure | Current promises | Dispatch rule | CP-SAT |
| --- | --- | --- | --- |
| Rule violations | **19** | 0 | 0 |
| Trucks with no feasible slot | 3 | 1 (SHP1015, hand-off) | 1 |
| Trucks later than due | 0 on paper | 14 | 14 |
| Waiting after earliest dock start | 0 on paper | 685 min | 685 min |
| Promises changed | 0 | 11 | 11 |
| Dock utilisation now to 22:00 | 23.3% | 26.7% | 26.7% |

The current promises look perfect on paper but **19 of them cannot happen**. Trucks are booked before they can
arrive, a 21 t load sits on a 20 t dock, and slots fall inside a breakdown. Both methods replace them with plans that
can actually run.

## 5. Decision

* CP-SAT is **never worse** and is **strictly better at 6 of 9** times through the day.
* At 10:00 it only ties, so the console recommends the **dispatch rule** there and says so.
* Policy: **the dispatch rule is the default. CP-SAT advises when a re-plan is triggered** (an ETA update, a gate-in, a
  dock event), and its plan is used only when the objective improves.
* **Scenario S7** ([hand-in 4](4_scenario_run.md)) shows a replay: after SHP1006 reports a later ETA, the plan moves
  it past 12:55 and books nothing.
