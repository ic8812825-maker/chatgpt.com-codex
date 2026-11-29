"""R13-01: one conditional, recorded-only evidence chain (not a trading approval).

Every journal event is rebuilt from Genesis and reconciled to an independently
supplied physical-fill manifest. The last five events are inspected as one
complete reversal. MARK events have no independent execution attestation;
observed routes do NOT establish outcome completeness or continuous safety.
"""
from dataclasses import dataclass

from .r9_ledger import exact
from .r9_phase_certificate import Limits
from .r10_replay import Checkpoint, apply
from .r12_execution import reconcile
from .r12_genesis import Genesis, Journal, reconstruct
from .r12_phase import inspect_route


@dataclass(frozen=True)
class RecordedPhase:
    status: str
    issues: frozenset
    start: Checkpoint
    final: Checkpoint
    recorded_events: int
    limitations: tuple = (
        "GENESIS_AND_MANIFEST_TRUST_EXTERNAL",
        "MARK_NOT_INDEPENDENTLY_ATTESTED",
        "OUTCOME_COMPLETENESS_NOT_PROVEN",
        "CONTINUOUS_PRICE_SAFETY_NOT_PROVEN",
    )

    def __post_init__(self):
        if self.status not in ("CONDITIONAL_RECORDED_ROUTE", "REJECTED_RECORDED_ROUTE"):
            raise ValueError("invalid recorded-only status")
        if type(self.issues) is not frozenset or type(self.limitations) is not tuple:
            raise TypeError("immutable diagnostics required")
        if type(self.start) is not Checkpoint or type(self.final) is not Checkpoint:
            raise TypeError("derived checkpoints required")
        if type(self.recorded_events) is not int or self.recorded_events < 5:
            raise ValueError("invalid event count")


def audit_recorded_phase(root, journal, manifest, bindings, limits, *,
                         prefix_count, max_events, peak, margin):
    """Inspect precisely one five-event reversal at the end of the full journal.

    prefix_count identifies the reversal; a caller-supplied checkpoint cannot
    replace the replayed prefix. All fills must reconcile bijectively.
    Not a proof of price-path safety, anchors, or physical origin of records.
    """
    if type(root) is not Genesis or type(journal) is not Journal:
        raise TypeError("trusted genesis and immutable journal required")
    if type(limits) is not Limits or not callable(margin):
        raise TypeError("limits and deterministic margin predicate required")
    if type(prefix_count) is not int or prefix_count < 0:
        raise ValueError("invalid prefix count")
    if type(max_events) is not int or max_events < 5:
        raise ValueError("invalid replay bound")
    if prefix_count + 5 != len(journal.events):
        raise ValueError("exact five-event terminal reversal required")
    exact(peak)

    final = reconcile(root, journal, manifest, bindings, max_events=max_events)
    prefix = Journal(journal.epoch, journal.events[:prefix_count])
    start = reconstruct(root, prefix, max_events=max_events)
    tail = journal.events[prefix_count:]
    issues = inspect_route(start, tail, limits, peak=peak, margin=margin)

    state = start
    for event in tail:
        state = apply(state, event)
    if state != final:
        raise ValueError("phase replay diverges from full manifest reconciliation")

    return RecordedPhase(
        "REJECTED_RECORDED_ROUTE" if issues else "CONDITIONAL_RECORDED_ROUTE",
        issues, start, final, len(journal.events),
    )
