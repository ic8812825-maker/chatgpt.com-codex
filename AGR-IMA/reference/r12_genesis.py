"""Replay from a separately trusted flat epoch root; no external authentication."""
from dataclasses import dataclass
from .r9_ledger import Ledger, exact
from .r10_replay import Checkpoint, Event, apply

@dataclass(frozen=True)
class Genesis:
    epoch: str
    mark: object
    cash: object
    reference: object
    point_value: object
    def __post_init__(self):
        exact(self.mark,self.cash,self.reference,self.point_value)
        if type(self.epoch) is not str or not self.epoch or self.point_value<=0:
            raise ValueError("invalid genesis")
    def initial(self):
        return Checkpoint(Ledger(self.mark,self.cash,0,self.reference,
                                 self.point_value,()),frozenset())

@dataclass(frozen=True)
class Journal:
    epoch: str
    events: tuple
    def __post_init__(self):
        if type(self.epoch) is not str or not self.epoch or type(self.events) is not tuple:
            raise TypeError("immutable epoch journal required")
        if any(type(e) is not Event or e.seq!=i for i,e in enumerate(self.events,1)):
            raise ValueError("noncanonical journal sequence")
        if len({e.id for e in self.events})!=len(self.events):
            raise ValueError("duplicate journal ID")

def reconstruct(root,journal,*,max_events):
    if type(root) is not Genesis or type(journal) is not Journal:
        raise TypeError("genesis and journal required")
    if type(max_events) is not int or max_events<0:
        raise ValueError("invalid replay bound")
    if root.epoch!=journal.epoch or len(journal.events)>max_events:
        raise ValueError("epoch mismatch or replay bound exceeded")
    state=root.initial()
    for event in journal.events:
        state=apply(state,event)
    return state

def verify_checkpoint(root,journal,claimed,*,max_events):
    """Return derived checkpoint only on exact full-state agreement."""
    if type(claimed) is not Checkpoint:
        raise TypeError("checkpoint required")
    derived=reconstruct(root,journal,max_events=max_events)
    if derived!=claimed:
        raise ValueError("checkpoint differs from genesis replay")
    return derived
