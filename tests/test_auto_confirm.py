"""Auto-confirm (Decision 6/12): a low-risk driver request confirms in code; anything riskier waits for a person."""
import pytest

from booking import bookings, clock, handoffs, holds
from booking.feasibility import Reason, Verdict
from tests.test_booking_flow import appt, quote
from tests.test_surge import start_surge


@pytest.fixture()
def auto_on(monkeypatch):
    monkeypatch.setenv("AUTO_CONFIRM", "1")


def request(conn, sid, actor="agent:DRV006"):
    q = quote(conn, sid)
    h = holds.hold_option(conn, q["quote_id"], 1)
    assert h["ok"], h
    return bookings.request_booking(conn, h["hold_id"], actor=actor)


def test_low_risk_driver_request_confirms_without_a_coordinator(frozen, auto_on):
    r = request(frozen, "SHP1006")
    assert r["ok"] and r["status"] == "CONFIRMED" and r["auto_confirmed"] is True, r
    assert r["cancelled"] == ["APT1006"]                       # the old slot is released in the same swap
    new = appt(frozen, r["appointment_id"])
    assert new["is_current"] == 1 and new["warehouse_confirmation_ref"].startswith("auto-rule@")
    assert appt(frozen, "APT1006")["appointment_status"] == "CANCELLED"
    actors = {row["actor"] for row in frozen.execute(
        "SELECT actor FROM audit_log WHERE entity_id = %s AND action = 'CONFIRM'", (r["appointment_id"],))}
    assert actors == {"auto-rule"}


def test_staff_requests_still_wait_for_a_coordinator(frozen, auto_on):
    r = request(frozen, "SHP1006", actor="planner:planner")
    assert r["status"] == "PENDING_CONFIRMATION" and r["waiting_for_coordinator_because"] == ["requested by staff"]


def test_surge_requests_wait_for_a_coordinator(frozen, auto_on):
    start_surge(frozen)
    r = request(frozen, "SHP1006")
    assert r["status"] == "PENDING_CONFIRMATION" and "surge at the facility" in r["waiting_for_coordinator_because"]


def test_open_handoff_blocks_auto_confirm(frozen, auto_on):
    handoffs.escalate(frozen, "SHP1006", "SAFETY", "Driver reports a brake problem")
    r = request(frozen, "SHP1006")
    assert r["status"] == "PENDING_CONFIRMATION" and "open hand-off" in r["waiting_for_coordinator_because"]


def test_approval_flag_blocks_auto_confirm(frozen, auto_on):
    v = Verdict(ok=True, needs_approval=[Reason("AFTER_LAST_START", "starts 21:30")])
    why = bookings.auto_confirm_blockers(frozen, "SHP1006", "2026-08-04T21:30:00+05:30", v,
                                         clock.now(frozen), "agent:DRV006")
    assert why == ["needs approval: AFTER_LAST_START"]


def test_switch_off_means_every_request_waits(frozen):
    r = request(frozen, "SHP1006")                              # conftest sets AUTO_CONFIRM=0
    assert r["status"] == "PENDING_CONFIRMATION" and r["waiting_for_coordinator_because"] == ["auto-confirm switched off"]
