# SetuHaul FDE prototype

Driver delay conversations + dock re-slotting without infeasible or conflicting promises.
**The LLM talks, code decides.** Spec: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) · **How to test it end to end: [docs/TESTING.md](docs/TESTING.md)** · **Readout: [docs/handin/6_client_readout.md](docs/handin/6_client_readout.md)** · **Hand-ins: [docs/handin/](docs/handin/README.md)**

## Status

| Phase | Scope | State |
| --- | --- | --- |
| 1 | Skeleton, Postgres schema + snapshot loader, migrations, simulated clock, pinned versions | done; **deployed** (Postgres on EC2 + S3), see [infra/README.md](infra/README.md) |
| 2 | Booking service: feasibility, quotes, holds, requests, confirm/reject, escalate, sweeper, integrity test | done; **deployed** on ECS/EC2; test output in [docs/evidence/phase2_test_output.txt](docs/evidence/phase2_test_output.txt) |
| 3 | LangChain agent, intake, middleware, Redis checkpointer, LangSmith, AgentCore entrypoint | done (local); deployed on AgentCore in phase 4; output in [docs/evidence/phase3_test_output.txt](docs/evidence/phase3_test_output.txt) |
| 4 | React driver chat + ops console, Cognito, CloudFront, AgentCore | done; **deployed**; output in [docs/evidence/phase4_test_output.txt](docs/evidence/phase4_test_output.txt) |
| 5 | CP-SAT scheduler vs dispatch-rule baseline | done; comparison in [docs/evidence/phase5_comparison.md](docs/evidence/phase5_comparison.md), tests in [docs/evidence/phase5_test_output.txt](docs/evidence/phase5_test_output.txt) |
| 6 | Scripted scenario run, brief steps 1-7 (+ duplicates, on-time correction, no-slot load) | done; **47/47 checks on AWS (28 Nov 2026)**: [docs/handin/4_scenario_run.md](docs/handin/4_scenario_run.md) |

## Changes from the spec (agreed with the project owner)

| Spec | Now | Why |
| --- | --- | --- |
| SQLite (WAL) file owned by the booking service | **PostgreSQL 16** (container beside the booking service on the EC2 instance) | Row locks and partial unique indexes for the race guarantees; no extra paid database service |
| `BEGIN IMMEDIATE` single-writer lock | Transaction + `SELECT … FOR UPDATE` on the claimed slots (slot-id order), feasibility re-checked under the lock | Postgres equivalent; the same partial unique indexes are the last guard |
| DB file on the host, backed up to S3 | Supplied snapshot in a **private S3 bucket**, read into memory and loaded into Postgres on first start | The database can always be rebuilt from the snapshot |
| `slot_holds` only | `slot_holds` + `slot_hold_claims` (one row per slot) | A hold for a multi-slot unload (A6) must cover several slots while keeping one active hold per shipment |
| Slot is free if no appointment row sits on it | A booking occupies its dock for its **real unload time**, even past its slot | APT1009 (75 min in a 60-min slot on D4 11:00) unloads until 12:15, so D4 12:00 is *not* free. The spec's own example ("D2 or D4 at 12:00" for SHP1006) would have promised a busy dock |
| ETA = latest update | Records stamped after the simulated "now" are ignored; a driver update recorded by the system wins a tie | The snapshot holds 09:35+ updates; without this a new driver ETA lost to a "future" seed row |
| Default "now" 09:30 | **10:00** | After every morning ETA report in the data, so SHP1006's 11:20 update exists |
| Holds need only feasibility | Holds and requests also refuse a **LOW-confidence ETA** (`ETA_UNCONFIRMED`) and **contradictory driver data** (A8) | Code, not only the agent prompt, stops a promise built on a vague ETA or a driver on two trucks |
| 10 concurrent `request_booking` for one slot (Decision 13) | Race tested at three layers: 10 clients hold one slot; 10 clients request one hold; 10 writers bypass app checks and insert directly | Holds are exclusive per slot, so 10 requests for one slot can only arrive through one hold, or through a bug |
| Surge-mode batching (Decision 7): requests batched for 2 minutes | Synchronous priority window: a slot shown to a higher-priority truck in the last 2 min is kept for it during a surge | Same winner as batching; a driver in a chat never waits for a batch to close |
| A range ETA ("12:30-13:00") is LOW | A stated range is **MEDIUM**, planned on its late edge; LOW is kept for unbounded phrases ("late by an hour", a repair time) | LOW blocks holds, so a driver who gives an honest range could never book |
| `langgraph-checkpoint-redis` | Small custom `RedisSaver` on plain keys (`agent/checkpointer.py`) | Upstash has no RediSearch/RedisJSON modules |
| Agent writes the transcript | Intake writes it through the booking API (`/threads/...`) | The agent never touches the database |
| Agent -> booking API with a Cognito machine-to-machine token | A service key in SSM (`X-Agent-Key`) paired with the driver id the booking service verified | Cognito M2M app clients are billed monthly; the $20 budget matters more here |
| Browser calls AgentCore directly | Browser -> booking `/chat` -> AgentCore with the driver's own token (AgentCore validates it again) | One origin, no CORS on AgentCore, driver id verified twice |
| `amazon-cognito-identity-js` | Cognito `InitiateAuth` called with `fetch` (USER_PASSWORD_AUTH over TLS + refresh) | The SDK is deprecated; no dependency needed |
| Scheduler weights waiting the same for every truck | Lateness is priority-weighted for **every** truck (due = promise, or earliest start if none) | First run pushed a HIGH truck 90 min back to favour a NORMAL one |
| CP-SAT run cold | CP-SAT starts from the baseline as a solution hint | Cold, it was once worse than the rule within 5 s; a proposal tool must never be worse |
| Agent decides when to show options | When the slot no longer fits and the ETA is usable, the tool fetches options; if the reply omits them, code appends them from the quote | Live runs: the model kept asking "would you like to see options?", costing turns |
| Agent may hold any option it fetched | Only an option the driver has already **seen** (shown in an earlier message, same numbering) | Live test: the model fetched and held "option 1" before the driver saw the list |

The 18 supplied tables keep every column exactly as supplied (timestamps stay `TEXT`, `+05:30`);
the database uses the `C` collation so text timestamps sort exactly in time order. The only
added column is `appointment_slots.version`.

## Scenario run (phase 6)

`python -m tests.scenarios.run_scenarios --target cloud` drives the deployed system as its users: drivers chat through
`/chat` (AgentCore), the coordinator and planner use the console's API. Checks read the booking service, not the
model's wording. Steps: S1 vague delay -> clarify -> options -> hold -> request -> confirm; S2 ask-only options after
13:00; S3 surge wave with four loads and priority; S4 two drivers, one slot; S5 a slot taken mid-conversation and
re-offered on rejection; S6 no feasible reefer slot -> complete hand-off; S7 CP-SAT re-plan after an ETA update; X1
duplicate retry. `python -m evals.score_scenarios` then writes rubric feedback onto each LangSmith trace and keeps the
turns as dataset `setuhaul-scenario-turns`.

**Surge priority (Decision 7)**: with >= 5 loads reporting at a facility within 30 minutes, a slot shown to a
higher-priority truck in the last 2 minutes is kept for it while it decides (`PRIORITY_RESERVED` + fresh options for a
lower-priority asker); outside a surge the first valid commit wins. Same winner as the spec's 2-minute batch, without
making drivers wait.

## Facility scheduler (phase 5)

`booking/scheduling/`: re-sequences **every** truck still to unload at a facility from structured state only. Read-only:
proposals never book; any change still goes through hold -> request -> coordinator confirm.

| Piece | What it does |
| --- | --- |
| `problem.py` | Truck = job, dock = machine; release = ETA window late edge + 15 min (or gate-in); processing = unload minutes; due = current promise (or release if none); fixed = trucks still unloading, dock events, blocked slots; frozen horizon = confirmed slots in the next 60 min the truck can still make (and no dock event over them) |
| `dispatch_rule.py` | Baseline: priority, then earliest release; earliest compatible slot; approval-free docks first; tightest weight fit |
| `cpsat.py` | OR-Tools CP-SAT: optional fixed-size intervals per (truck, compatible dock), starts only at open slot starts, `AddNoOverlap` per dock incl. merged fixed blocks, "unscheduled" escape (hand-off) instead of infeasibility, hinted with the baseline so it is never worse, 5 s cap |
| `evaluate.py` | One validator for every plan (dock type/weight, release, slot starts, fixed blocks, overlaps) and one scorer: weighted lateness, waiting, promises changed, unscheduled, approvals, utilisation, and the shared objective |
| API / UI / agent | `GET /facilities/{id}/proposal` (staff) feeds the console's **Facility re-plan** panel (three plans side by side, Gantt of the recommended plan, per-truck diff); `GET /shipments/{id}/proposal` gives a driver only their own truck's line; the agent's `propose_schedule` tool uses it and must say "not reserved" |

Objective (Decision 8): `100 * priority_weight * lateness_vs_due + waiting + 30 * promise_changed`, plus 10,000 for a
start after 21:00 or a standard load on the heavy dock (approval, last resort) and 100,000 x weight for no slot.
Trucks with contradictory data (A8) count at weight 1 so they never displace confirmed work.
**Result**: CP-SAT is never worse than the rule and strictly better at 6 of 9 snapshot times (09:00: weighted
lateness -12%, waiting -21%, proven optimal in 0.1 s); at 10:00 they tie, so the rule is recommended. CLI:
`python -m booking.scheduling --at 10:00 --sweep 09:00,10:00,11:00`.

## Live architecture (phase 4)

```text
Browser (React)  --HTTPS-->  CloudFront  --/*-->      S3 (private, OAC)               React build
                                         --/api/*-->  ECS on EC2 :8000                booking service (sole writer)
                                                         | verifies the Cognito ID token (driver/coordinator/planner)
                                                         | POST /chat -> AgentCore Runtime with the SAME token
                                                         v
                                         AgentCore Runtime (JWT inbound auth, audience = web client)
                                                         | LangChain agent; reads secrets from SSM
                                                         | calls the booking API via CloudFront with X-Agent-Key
                                                         v
                                         Postgres (same EC2, private)    Upstash Redis    OpenRouter    LangSmith
```

| Role | Can | Cannot |
| --- | --- | --- |
| driver | chat; read own loads, status, transcript | touch another driver's load (`NOT_YOURS`), see queues, confirm, move the clock |
| coordinator | confirm/reject, hand-offs, timeline, live events, **own facility only** | other facilities, clock, reset |
| planner | everything a coordinator can, all facilities, simulated clock, sweeper, reset demo data | chat as a driver |
| agent (service key) | act for the driver id the booking service verified in `/chat` | anything without that driver id |

The driver id comes **only** from the verified token (`custom:driver_id`); a spoofed `X-Driver-Id` or body field is
ignored. A coordinator's confirm/reject is recorded in the audit log as `coordinator:<username>`, not the request body.

### Web app (`web/`)

* **Driver (phone-first)**: chat with quick replies, plus a trip card fed by the booking service (not the model):
  load, ETA + confidence, current slot, hold countdown, pending request and its lapse time, hand-off notice, and a
  Reported → Options → Held → Requested → Confirmed stepper. "Warehouse confirmed" appears only when the booking
  state says CONFIRMED for the request made in this conversation.
* **Ops console (desktop)**: dock timeline 08:00-22:00 (booked, pending, held, unloading, blocked, dock events,
  "now" line), the confirmation queue (old slot → new slot, priority, weight, lapse countdown, Confirm/Reject),
  hand-offs with the full record, KPIs, live updates over server-sent events (Redis pub/sub), planner clock controls
  and **Reset demo data**.

## Conversation agent (phase 3)

**The LLM talks, code decides.** One driver message runs through:

1. **Intake (fixed workflow)**: dedupe on the channel message id *and* driver + text + 2-minute bucket (THR009 repeats
   THR001 under a different id), rate limit, open/append the thread and transcript in the booking service.
2. **Extraction**: the model fills a `DriverMessage`; **code** turns phrases into an ETA window and decides confidence
   (stated time = HIGH, stated range = MEDIUM on the late edge, "late by an hour" or a repair time = LOW, ask once).
   ETA facts said before the load is known carry forward until it is.
3. **Agent loop** (`create_agent`, model via OpenRouter, Redis checkpointer on Upstash) with these middleware:

| Middleware | What code enforces |
| --- | --- |
| `CaseContextPrompt` | Booking-service case state (stage, current/pending slot, hold, ETA) injected before every model call |
| `WriteGuard` | No shipment tools before a load is linked; no hold/request on a LOW ETA |
| `ReplyPostCheck` | A reply claiming "booked/confirmed" when the stage isn't CONFIRMED is replaced with a true one; a dock no tool returned is blocked; a promised hand-off is created if the model forgot |
| `TurnOutcome` | Two failed clarifications -> coordinator hand-off; a run cut short by limits -> fixed hand-off reply |
| Tool code | No feasible slot -> the tool raises the hand-off itself (Decision 10); the model may not record an ETA with more confidence than code resolved |
| Built-ins | Model retry + fallback model, tool/model call limits, summarisation for long threads |

Identity: `driver_id`/`thread_id` live in the runtime context (from the verified session), every booking call carries
`X-Driver-Id`, and the booking service refuses another driver's loads (`NOT_YOURS`). LangSmith: one `driver_message`
trace per message with extraction, middleware, model and tool spans nested, tagged with thread, shipment and scenario.

```powershell
uvicorn booking.api:app --port 8000                      # booking service (terminal 1)
python -m agent.app chat --driver DRV013                  # chat as a driver (terminal 2)
python -m agent.app say --driver DRV004 "I will be late by 45 minutes."
python -m agent.app serve                                 # AgentCore contract on :8080 (/invocations, /ping)
```

Seeded drivers worth trying: `DRV013` (vague delay, THR003), `DRV004` (two loads, THR010), `DRV006` (SHP1006 late,
THR001), `DRV008` (cancelled load, THR012), `DRV015` with the clock at 16:30 (no feasible reefer slot, THR005),
`DRV007` (on two trucks at once: hand-off).

## Booking API (phase 2)

Writes accept an `Idempotency-Key` header. Refusals: HTTP 409 (404 for unknown ids) with `{"ok": false, "code": ...}`;
lock wait over 5 s: 503 `BUSY`.

| Method + path | Purpose | Refusal codes |
| --- | --- | --- |
| `GET /drivers/{id}/context` | Live shipments, current appointment, ETA window, check-in, flags | `UNKNOWN_DRIVER` |
| `POST /eta` | Record an ETA window + confidence; re-checks the current slot and any hold | `SHIPMENT_NOT_ACTIVE`, `BAD_WINDOW` |
| `POST /quotes` | Up to 3 ranked options (not reserved) + why each other dock was excluded | `UNKNOWN_SHIPMENT` |
| `POST /holds` | Pick an option: 5-min hold, re-checked under row locks | `SLOT_TAKEN`, `STALE`, `NO_LONGER_FEASIBLE`, `ETA_UNCONFIRMED` (with fresh options) |
| `DELETE /holds/{id}` | Release a hold | |
| `POST /bookings` | Hold -> pending request (the step that claims capacity) | `HOLD_EXPIRED`, `ALREADY_REQUESTED`, `SLOT_TAKEN`, `NO_LONGER_FEASIBLE` |
| `POST /bookings/{id}/confirm` | Coordinator confirms: old -> CANCELLED, new -> CONFIRMED + current, one transaction | `INVALID_STATE`, `PENDING_EXPIRED`, `NO_LONGER_FEASIBLE` |
| `POST /bookings/{id}/reject` | Coordinator rejects: slots freed, hand-off created | `INVALID_STATE` |
| `GET /bookings?status=` | Pending queue for the console, with expiry times | |
| `GET /shipments/{id}/status` | NONE / HELD / PENDING / CONFIRMED in plain fields | |
| `POST /handoffs`, `GET /handoffs`, `POST /handoffs/{id}/close` | Escalation with the full record (docks checked, nearest out-of-policy option, routing) | |
| `GET /facilities/{id}/timeline` | Dock timeline: every slot, booking, hold and dock event | |
| `POST /admin/clock`, `POST /admin/sweep` | Simulated clock; run the sweeper now (it also runs every 30 s) | |

## Layout

```text
booking/   FastAPI service, the ONLY writer of capacity (feasibility, holds, bookings, handoffs, sweeper, scheduling/)
  db/      Postgres access, snapshot loader (S3 or local), migrations
agent/     LangChain v1 agent + intake workflow + AgentCore entrypoint (never touches the DB)
web/       React + TypeScript (Vite): driver chat + ops console
tests/     integrity/ (race + invariants), feasibility/, scenarios/
evals/     LangSmith datasets and evaluators
infra/     AWS deployment notes and scripts
data/      supplied data package (seed SQL is the loader's input)
docs/      spec
```

## Run locally (Windows, no Docker needed)

```powershell
conda create -n setuhaul python=3.12 -y
conda activate setuhaul
conda install -c conda-forge postgresql=16 -y
pip install -r requirements-dev.txt -r agent/requirements.txt
copy .env.example .env      # fill in keys (never commit .env)

# one-time local Postgres
initdb -D $HOME\.setuhaul\pgdata -U postgres -A trust -E UTF8 --locale=C
pg_ctl -D $HOME\.setuhaul\pgdata -l $HOME\.setuhaul\pg.log start

python -m booking.db.migrate          # creates DB 'setuhaul', loads the snapshot once, applies migrations
uvicorn booking.api:app --port 8000   # http://localhost:8000/health and /docs
pytest                                # clones a fresh test DB per test
```

- `python -m booking.db.migrate --reset` drops the database and reloads from the snapshot.
- **Simulated clock:** defaults to `2026-08-04T10:00+05:30` (after every morning ETA report in the data), then runs in real time.
  Records stamped after the simulated time are treated as not yet happened.
  `POST /admin/clock` with `{"sim_ts": "...", "rate": 0}` to jump or freeze, or `{"advance_min": 5}`.

With Docker (optional): `docker compose up --build` runs Postgres + the booking service.

## Pinned versions

Python **3.12**, PostgreSQL **16**.

| Package | Version | Used by |
| --- | --- | --- |
| fastapi | 0.163.1 | booking |
| starlette | 1.10.0 | booking |
| uvicorn[standard] | 0.54.0 | booking |
| pydantic | 2.14.3 | booking, agent |
| psycopg[binary] | 3.3.9 | booking |
| psycopg-pool | 3.3.3 | booking |
| boto3 | 1.44.3 | booking (S3 snapshot) |
| python-dotenv | 1.2.4 | booking, agent |
| redis (redis-py) | 8.1.0 | booking, agent |
| httpx | 0.28.1 | booking tests, agent tools |
| ortools (CP-SAT) | 9.15.6755 | booking/scheduling |
| langchain | 1.5.0 | agent |
| langchain-core | 1.8.1 | agent |
| langchain-openrouter | 0.2.9 | agent |
| langgraph | 1.2.22 | agent |
| langgraph-checkpoint | 4.3.2 | agent |
| langsmith | 0.14.17 | agent, evals |
| fakeredis | 2.40.0 | tests (no Upstash traffic) |
| bedrock-agentcore | 1.26.0 | agent (Runtime entrypoint) |
| pytest | 9.2.0 | tests |
| Redis server | Upstash (managed, TLS) | cache, dedupe, checkpoints, pub/sub |
| Node | 20 LTS | web build |
| react / react-dom | 18.3.1 | web |
| vite | 6.4.6 | web |
| @vitejs/plugin-react | 4.7.0 | web |
| typescript | 5.9.3 | web |
| PyJWT[crypto] | 2.15.1 | booking (Cognito tokens) |

Exact pins: `booking/requirements.txt`, `agent/requirements.txt`, `requirements-dev.txt`.

## Defaults for open assumptions (config, change on request)

15 min gate-to-dock · 5 min holds · pending requests expire at 15 min or 30 min before slot start
(whichever first) · standard loads may use the heavy dock only as a last-ranked option needing
coordinator approval · reefer/heavy rules applied by dock type at both facilities; 21:00 rule Jaipur only.
