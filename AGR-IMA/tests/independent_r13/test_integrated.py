"""R13-01 contract probes. Execution results require an actual test runner."""
from dataclasses import replace
from fractions import Fraction as F

import pytest

from reference.r10_replay import Event
from reference.r9_phase_certificate import Limits
from reference.r12_execution import Binding, Fill, Manifest
from reference.r12_genesis import Genesis, Journal
from reference.r13_integrated import audit_recorded_phase


def fixture():
    root = Genesis("r13-epoch", 0, 100, 110, 1)
    events = (
        Event(1, "p1", "OPEN", 0, "M", 1, 0),
        Event(2, "p2", "OPEN", 0, "H", -F(1, 2), 0),
        Event(3, "c1", "CLOSE", 0, "H", F(1, 2), 0),
        Event(4, "c2", "CLOSE", 0, "M", 1, 0),
        Event(5, "flat", "MARK", 0, price=0),
        Event(6, "n1", "OPEN", 0, "N", -1, 0),
        Event(7, "n2", "OPEN", 0, "K", F(1, 2), 0),
    )
    trades = tuple(e for e in events if e.kind in ("OPEN", "CLOSE"))
    fills = tuple(Fill("physical-" + e.id, e.kind, e.leg, e.amount, e.price, e.fee)
                  for e in trades)
    manifest = Manifest(root.epoch, fills)
    bindings = tuple(Binding(e.id, f.key) for e, f in zip(trades, fills))
    return (root, Journal(root.epoch, events), manifest, bindings,
            Limits(2, 1, 600, 1000, 1000, 10))


def audit(args, *, margin=lambda _: True, prefix_count=2):
    return audit_recorded_phase(*args, prefix_count=prefix_count,
                                max_events=7, peak=100, margin=margin)


def test_one_integrated_recorded_phase():
    verdict = audit(fixture())
    assert verdict.status == "CONDITIONAL_RECORDED_ROUTE"
    assert not verdict.issues
    assert (verdict.start.ledger.net, verdict.final.ledger.net) == (F(1, 2), -F(1, 2))
    assert verdict.recorded_events == 7
    assert "OUTCOME_COMPLETENESS_NOT_PROVEN" in verdict.limitations
    assert "MARK_NOT_INDEPENDENTLY_ATTESTED" in verdict.limitations


def test_no_shortcut_to_prefix_or_unrecorded_tail():
    args = fixture()
    with pytest.raises(ValueError):
        audit(args, prefix_count=1)
    with pytest.raises(ValueError):
        audit((args[0], replace(args[1], events=args[1].events[:-1]), *args[2:]))


def test_manifest_and_binding_tamper_fail_closed():
    root, journal, manifest, bindings, limits = fixture()
    with pytest.raises(ValueError):
        audit((root, journal, replace(manifest, fills=manifest.fills[:-1]),
               bindings, limits))
    bad_fills = manifest.fills[:-1] + (replace(manifest.fills[-1], price=1),)
    with pytest.raises(ValueError):
        audit((root, journal, replace(manifest, fills=bad_fills), bindings, limits))
    with pytest.raises(ValueError):
        audit((root, journal, manifest, bindings[:-1] + (bindings[0],), limits))


def test_invalid_phase_and_unknown_margin_never_claim_safe():
    args = fixture()
    result = audit(args, margin=lambda _: None)
    assert result.status == "REJECTED_RECORDED_ROUTE"
    assert "MARGIN_UNKNOWN" in result.issues
    altered = replace(args[1].events[2], amount=F(1, 4))
    trades = args[2].fills
    changed = replace(trades[2], amount=F(1, 4))
    journal = replace(args[1], events=args[1].events[:2] + (altered,) + args[1].events[3:])
    manifest = replace(args[2], fills=trades[:2] + (changed,) + trades[3:])
    result = audit((args[0], journal, manifest, args[3], args[4]))
    assert "INVALID_ROUTE" in result.issues
    assert result.status == "REJECTED_RECORDED_ROUTE"


def test_risk_must_be_checked_at_intermediate_phase():
    args = fixture()
    tighter = replace(args[4], net=F(1, 2))
    result = audit((*args[:4], tighter))
    assert "RISK_LIMIT" in result.issues
