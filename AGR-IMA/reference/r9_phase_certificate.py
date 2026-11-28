"""Finite declared-outcome phase certificate, not an outcome generator."""
from dataclasses import dataclass
from fractions import Fraction as F
if __package__:
    from .r9_ledger import Ledger, exact
else:
    from r9_ledger import Ledger, exact

@dataclass(frozen=True)
class Limits:
    gross: F
    net: F
    be: F
    phase_loss: F
    peak_loss: F
    turnover: F
    def __post_init__(self):
        exact(self.gross,self.net,self.be,self.phase_loss,self.peak_loss,self.turnover)
        if min(self.gross,self.net,self.phase_loss,self.peak_loss,self.turnover)<0 or self.be<=0:
            raise ValueError("invalid limits")

def certify(start, outcomes, limits, *, complete, margin, peak):
    """outcomes: tuple of nonempty tuples of observed Ledger snapshots.
    complete is an external completeness assertion, not proved here.
    margin(snapshot) must return True, False or None (unknown).
    peak is historical peak liquidation wealth.
    """
    exact(peak)
    if type(start) is not Ledger or type(limits) is not Limits or type(complete) is not bool:
        raise TypeError("invalid certificate inputs")
    if peak<start.wealth:
        raise ValueError("invalid historical peak")
    if type(outcomes) is not tuple or not outcomes:
        return "UNKNOWN"
    unknown=not complete
    for route in outcomes:
        if type(route) is not tuple or not route:
            return "UNKNOWN"
        high=peak
        prev=start
        for s in (start,)+route:
            if type(s) is not Ledger:
                raise TypeError("ledger required")
            if s.reference!=start.reference or s.point_value!=start.point_value:
                raise ValueError("changed reference or point value")
            if s.turnover<prev.turnover or s.fees<prev.fees:
                raise ValueError("nonmonotone accounting counters")
            high=max(high,s.wealth)
            be=s.static_be
            if (s.gross>limits.gross or abs(s.net)>limits.net or
                be is None or be>=limits.be or
                start.wealth-s.wealth>limits.phase_loss or
                high-s.wealth>limits.peak_loss or
                s.turnover-start.turnover>limits.turnover):
                return "UNSAFE"
            m=margin(s)
            if m is False:
                return "UNSAFE"
            if m is not True:
                unknown=True
            prev=s
    return "UNKNOWN" if unknown else "SAFE_DECLARED_SNAPSHOTS"
