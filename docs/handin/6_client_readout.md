# Hand-in 6 · Client readout

*For the Head of Operations and the Jaipur warehouse planner. About a five-minute read.*

---

## The short version

When a driver is running late, they can now message us and get a **new dock time they can trust** in one or two
messages, in under ten seconds. Behind the scenes, the system checks the real situation before it offers
anything: which docks can take that truck, what's broken or under maintenance, and who else is already booked.
Your coordinators still have the final say on every booking.

The thing we worked hardest on is simple to say: **we never tell a driver something that isn't true.** We don't say
"you're booked" before a coordinator confirms. We don't offer a dock that can't take the load. And two drivers are
never promised the same slot.

---

## What a driver sees

*(A real conversation from our test run on the live system.)*

> **Driver:** I am late by one hour.
> **Assistant:** Does that mean you'll reach the gate around 12:00, or could the delay keep growing?
> **Driver:** I'll reach the gate at 11:10, traffic cleared.
> **Assistant:** Here are the available options (not reserved): 1. Dock D2, 12:00 - 13:00 2. Dock D1, 13:00 - 14:00 3. Dock D3, 13:00 - 14:00
> **Driver:** Option 1
> **Assistant:** I have held Dock D2 for you from 12:00 to 13:00. This hold will expire in 5 minutes. Would you like to book it?
> **Driver:** Yes, request it
> **Assistant:** Requested, waiting for the warehouse. Keep your current slot until I confirm.
> *(The coordinator confirms.)*
> **Driver:** Is it confirmed now?
> **Assistant:** Yes, your appointment for Dock D2 from 12:00 to 13:00 is confirmed.

A few things are deliberate here:

- **It asks only what it can't look up.** It knows the driver's load, their current slot and the dock rules. It
  asks for an arrival time, and only when "about an hour late" isn't precise enough to plan on.
- **"Not reserved yet" means what it says.** Seeing a list reserves nothing. Picking one holds it for five minutes.
  Saying yes sends it to your coordinator.
- **The driver keeps their old slot** until the new one is confirmed, so a "no" never leaves them with nothing.
- **If the driver is on time, it doesn't push new slots.** It just confirms the slot they already have.

---

## What your coordinators do

The coordinator console shows a live dock timeline, a queue of requests waiting for confirmation (each with a
countdown), and any cases handed over to a person.

**Coordinators confirm every rebooking.** Nothing becomes a real booking without them. If they turn a request down,
the driver hears the reason and gets fresh options. The slot that was turned down isn't offered to that driver again.

**A person is only brought in when the system can't safely sort it out on its own:**

| When | Why a person |
| --- | --- |
| No dock can take the truck after its new arrival time | There's no safe answer to give; someone has to make a call |
| The data contradicts itself (e.g. one driver listed on two trucks) | We won't book on bad data |
| A slot after 21:00, or a standard load on the heavy dock | Needs sign-off under your rules |
| A safety problem, an unfixed breakdown, penalties, customer commitments or a dispute | These are your decisions, not a chatbot's |
| The assistant can't understand the driver after two tries, or is unavailable | So a driver is never left without an answer |

Everyday clashes don't need anyone. Two drivers picking the same slot, or a request turned down while other slots
are free, are handled automatically with fresh options.

When a case is handed over, the coordinator gets the **full picture in one place**: the load, the driver's phone,
their new arrival time, every dock we checked and why it didn't work, and the nearest option outside policy. No phone
tag needed to work out what happened.

---

## The rules it follows

| Situation | Rule |
| --- | --- |
| Normal day | First driver to confirm a slot gets it |
| A rush (5 or more delayed trucks at one site within 30 minutes) | A slot just shown to a higher-priority load is kept for it for 2 minutes while it decides |
| Priority order | Critical, then high, then normal, then low; confirmed bookings are never bumped |
| Arriving early | Doesn't jump the queue ahead of trucks already booked; if a dock frees up, it's offered |
| Arrival times | A stated time is trusted; "about an hour late" gets one follow-up question; a repair time ("fixed in 30 min") is never treated as an arrival time |
| Walking up to the dock | We allow 15 minutes from the gate to the dock |
| Requests nobody answers | They lapse after 15 minutes (or 30 minutes before the slot), and the driver gets fresh options |

---

## How we know it works

**No double bookings.** We had 10 drivers try to grab the same slot at the same instant, a hundred times over, both
through the normal system and by going straight at the database. That's **2,400 competing attempts**: each round had
exactly one winner, and there were **zero double bookings**.

**A full run-through on the live system.** We scripted ten real situations against the live system: delays, people
comparing options, a rush of four trucks, two drivers clashing, a slot disappearing mid-conversation, a reefer truck
with nowhere to go, a re-plan of the whole site, a duplicate message, a driver correcting themselves, and a truck
with no slot yet. **All 47 checks passed:**

| What we measured | Result |
| --- | --- |
| Time to a useful answer | **4–10 seconds**, in **1–2 driver messages** |
| Resolved without a coordinator stepping in | **6 of 7** conversations; the seventh (the reefer truck with no slot) was handed over on purpose |
| Replies that claimed a booking before it was confirmed | **0** |
| Priority rule broken in the rush | **0** times |
| Double bookings after the whole run | **0** |
| Waiting at the gate after rescheduling (as planned) | About **85 minutes** on average for the rebooked trucks (35 to 130). Today's wave is genuinely tight: slots, not the system, are the limit |
| Dock use (now until 22:00) | About **27%** of the open dock time is planned to be in use |

**Testing it ourselves before you did.** Testing on the live system on 28 November caught cases where the
assistant was too eager or too cautious. A driver who said "actually I'm on time" was still offered new slots. A
late driver with no slot was asked "would you like to see options?" instead of just being shown them. And a safety
check blocked perfectly true replies like "no slot is booked yet". All are fixed, and each now has a test so they
stay fixed. We also changed one rule: a turned-down request used to go to a coordinator every time; now the driver
simply gets other options, and a coordinator only steps in if nothing else fits.

---

## What it can't do yet

- **It runs on a snapshot.** Everything is tested on the 4 August data with a simulated clock, not live operations.
- **No live gate or dock scanners.** Arrivals come from what drivers tell us, not from GPS or the gate system. That's
  why the waiting figure above is planned, not measured.
- **The console is the only alert channel.** No SMS or WhatsApp yet. Emails to coordinators are recorded but not
  sent, so nobody mistakes "queued" for "delivered".
- **A driver only hears about a rejection when they next message.** We can't push messages to drivers yet.

---

## Risks to keep an eye on

1. **Drivers' arrival times are only as good as what they tell us.** We ask once when it's vague and plan on the
   late side of a range, but a driver who's still stuck will need to update us.
2. **Coordinators become the bottleneck in a big wave.** Every rebooking needs their click, and requests lapse after
   15 minutes. Watch the queue on bad-weather days.
3. **The rules come from the snapshot.** The 15-minute gate-to-dock allowance is based on just two real check-ins.
   It's worth measuring properly during the pilot.
4. **The underlying data has gaps** (we found 19 issues, listed in hand-in 1). For example, a no-show that was never
   reconciled, and a pending booking for a load too heavy for its dock. We work around them, but they should be
   fixed at the source.

---

## What we suggest next

Run a **two-week pilot at Jaipur** alongside the current phone process. Go ahead if we see **zero wrong promises**
and **fewer coordinator calls per delayed truck**. During the pilot, measure the real gate-to-dock time, and decide
whether some low-risk rebookings (say, a normal load moving to a free slot later the same day) could be confirmed
automatically.

---

*Supporting detail: [problem sheet and data audit](1_problem_definition_and_data_audit.md) ·
[decision register](2_decision_register.md) · [prototype](3_working_prototype.md) ·
[scenario run](4_scenario_run.md) · [integrity proof](5_integrity_proof.md) ·
[scheduling tool](7_optional_scheduling_tool.md)*
