"""Conditional replay certificate. Never certifies real-world route safety."""
from dataclasses import dataclass
from .r10_replay import Checkpoint, Event, replay
from .r9_phase_certificate import Limits, certify
from .r9_ledger import exact

@dataclass(frozen=True)
class Branch:
    events: tuple
    expected: tuple
    def __post_init__(self):
        if type(self.events) is not tuple or type(self.expected) is not tuple:
            raise TypeError("immutable branch required")
        if any(type(e) is not Event for e in self.events):
            raise TypeError("event required")
        if any(type(s) is not Checkpoint for s in self.expected):
            raise TypeError("checkpoint required")

def certify_replay(start, branches, limits, *, peak, margin):
    """Check declared finite event branches from an externally trusted start.
    Expected checkpoints exclude start and duplicate deliveries.
    No completeness flag can promote the result to real-world safety.
    """
    exact(peak)
    if type(start) is not Checkpoint or type(limits) is not Limits:
        raise TypeError("invalid inputs")
    if peak < start.ledger.wealth:
        raise ValueError("invalid historical peak")
    if type(branches) is not tuple or not branches:
        return "UNKNOWN"
    unknown=False
    for branch in branches:
        if type(branch) is not Branch:
            raise TypeError("branch required")
        try:
            states=replay(start,branch.events)
        except (ValueError,TypeError):
            return "INVALID_REPLAY"
        if states[1:] != branch.expected:
            return "INVALID_REPLAY"
        if len(states)==1:
            # Explicit no-change outcome, not an empty outcome set.
            route=(start.ledger,)
        else:
            route=tuple(s.ledger for s in states[1:])
        result=certify(start.ledger,(route,),limits,complete=True,
                       margin=margin,peak=peak)
        if result=="UNSAFE":
            return "UNSAFE"
        if result!="SAFE_DECLARED_SNAPSHOTS":
            unknown=True
    return "UNKNOWN" if unknown else "CONSISTENT_DECLARED_REPLAY"
