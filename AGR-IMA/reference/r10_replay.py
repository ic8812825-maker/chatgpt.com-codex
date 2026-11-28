"""Exact event replay for a trusted checkpoint and declared execution records.
No broker authentication, reserve validation or outcome completeness implied.
"""
from dataclasses import dataclass
from .r9_ledger import Ledger, exact, close, open_leg, remark

@dataclass(frozen=True)
class Event:
    seq: int
    id: str
    kind: str
    reserve: object
    leg: str = ""
    amount: object = 0
    price: object = 0
    fee: object = 0
    def __post_init__(self):
        exact(self.reserve,self.amount,self.price,self.fee)
        if type(self.seq) is not int or self.seq<1 or type(self.id) is not str or not self.id:
            raise ValueError("invalid event identity")
        if type(self.leg) is not str or self.reserve<0 or self.fee<0:
            raise ValueError("invalid event fields")
        if self.kind=="OPEN":
            valid=bool(self.leg) and self.amount!=0
        elif self.kind=="CLOSE":
            valid=bool(self.leg) and self.amount>0
        elif self.kind=="MARK":
            valid=not self.leg and self.amount==0
        else:
            valid=False
        if not valid:
            raise ValueError("invalid event shape")

@dataclass(frozen=True)
class Checkpoint:
    ledger: Ledger
    used_legs: frozenset
    events: tuple = ()
    def __post_init__(self):
        if type(self.ledger) is not Ledger or type(self.used_legs) is not frozenset or type(self.events) is not tuple:
            raise TypeError("immutable checkpoint required")
        if any(type(x) is not str or not x for x in self.used_legs):
            raise ValueError("invalid position history")
        if not {x.id for x in self.ledger.legs} <= self.used_legs:
            raise ValueError("missing active position IDs")
        if any(type(e) is not Event or e.seq!=i for i,e in enumerate(self.events,1)):
            raise ValueError("invalid sequence history")
        if len({e.id for e in self.events})!=len(self.events):
            raise ValueError("duplicate event history")

def apply(s,e):
    if type(s) is not Checkpoint or type(e) is not Event:
        raise TypeError("checkpoint and event required")
    for old in s.events:
        if old.id==e.id:
            if old!=e:
                raise ValueError("conflicting duplicate event")
            return s
    if e.seq!=len(s.events)+1:
        raise ValueError("sequence gap or reordering")
    used=s.used_legs
    if e.kind=="OPEN":
        if e.leg in used:
            raise ValueError("position ID already used")
        ledger=open_leg(s.ledger,e.leg,e.amount,e.price,e.fee,e.reserve)
        used=used|{e.leg}
    elif e.kind=="CLOSE":
        ledger=close(s.ledger,e.leg,e.amount,e.price,e.fee,e.reserve)
    else:
        ledger=remark(s.ledger,e.price,e.reserve,e.fee)
    return Checkpoint(ledger,used,s.events+(e,))

def replay(start,events):
    """Return all newly derived snapshots, including the trusted start."""
    states=[start]
    for e in events:
        nxt=apply(states[-1],e)
        if nxt is not states[-1]:
            states.append(nxt)
    return tuple(states)
