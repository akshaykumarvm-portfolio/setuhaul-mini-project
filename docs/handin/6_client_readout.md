# Hand-in 6 · Client readout

*For the Head of Operations and the Jaipur warehouse planner. One page.*

**In short.** A late driver messages us and gets a new dock time they can trust, in one or two messages, in under
ten seconds. Before offering anything, the system checks the real situation: which docks can take the truck, what's
broken or under maintenance, and who's already booked. Routine rebookings confirm themselves; your coordinators
confirm anything unusual. Above all,
**we never tell a driver something that isn't true**. Nobody hears "you're booked" before a coordinator confirms,
nobody is offered a dock that can't take their load, and no slot is promised to two drivers.

### The policy

- **Showing isn't reserving.** A list of options reserves nothing. A pick holds the slot for 5 minutes. "Yes" books
  it. **The driver keeps their old slot** until the new one is confirmed.
- **Routine rebookings confirm themselves.** A fixed rule (not the chatbot) confirms a request on the spot when it's
  low-risk: a normal day, the same day, no special sign-off needed, nothing odd about the load. Your coordinators
  confirm the rest: anything in a rush, after 21:00, on the heavy dock, or on a load already with a coordinator.
- **Who gets a scarce slot.** On a normal day, the first driver to confirm. In a rush (5 or more delayed trucks at a
  site within 30 minutes), a slot just shown to a higher-priority load is kept for it for 2 minutes. Confirmed
  bookings are never bumped, and arriving early doesn't jump the queue.
- **Arrival times.** A stated time is trusted. "About an hour late" gets one follow-up question. A repair time is never
  treated as an arrival time. We allow 15 minutes from gate to dock. A driver who's on time is simply told their slot
  still stands.
- **When a person steps in:**
  - when no dock can take the truck;
  - when the data contradicts itself;
  - when a slot needs sign-off (after 21:00, or the heavy dock for a standard load);
  - when safety, penalties, customer commitments or disputes come up;
  - when the assistant can't understand the driver.

  Everyday clashes (two drivers wanting one slot, a request turned down while others are free) are handled
  automatically with fresh options. Every hand-off comes with the full picture, including every dock we checked and
  why it didn't work.

### What we've shown (live system, 28 Nov)

| | |
| --- | --- |
| Double bookings | **0** from 2,400 simultaneous attempts on one slot |
| Scripted real-world situations | **47 of 47** checks passed |
| Conversations resolved without a coordinator | **6 of 7**; the 7th, a reefer truck with nowhere to go, was handed over on purpose |
| Routine rebooking at a quiet moment | **Confirmed on the spot**, no coordinator click |
| Four rebookings during a rush | **All waited for the coordinator**, as intended |
| Replies claiming a booking before it was confirmed | **0** |

### Limits

It runs on the 4 August snapshot with a simulated clock, not live operations. Arrivals come from what drivers tell
us: there's no GPS or gate scanner, so waiting times are planned, not measured (about 85 minutes after rebooking in
today's tight wave). Coordinators are alerted only in the console; no email, SMS or WhatsApp is sent yet. A driver
hears about a turned-down request only when they next message.

### Risks to watch

1. **Coordinators can still be the bottleneck in a big wave.** In a rush every request waits for them, by design,
   and requests lapse after 15 minutes. Watch the queue on bad-weather days.
2. **Arrival times are only as good as drivers' updates.** We plan on the late side of a range, but a driver who's
   still stuck has to tell us.
3. **The 15-minute gate-to-dock allowance rests on two real check-ins.** Measure it properly.
4. **The source data has gaps** (19 found, e.g. overweight bookings, an unreconciled no-show). Fix them at the source.

**Next step:** a two-week pilot at Jaipur alongside phone re-planning. Go ahead if we see zero wrong promises and
fewer coordinator calls per delayed truck.
