"""Conditional reconciliation against an independently trusted execution manifest."""
from dataclasses import dataclass
from .r9_ledger import exact
from .r10_replay import Event, Checkpoint
from .r12_genesis import Genesis, Journal, reconstruct

@dataclass(frozen=True)
class Fill:
    key: str
    kind: str
    leg: str
    amount: object
    price: object
    fee: object
    def __post_init__(self):
        exact(self.amount,self.price,self.fee)
        if any(type(x) is not str or not x for x in (self.key,self.kind,self.leg)):
            raise ValueError("invalid fill identity")
        if self.fee<0 or not ((self.kind=="OPEN" and self.amount!=0) or
                              (self.kind=="CLOSE" and self.amount>0)):
            raise ValueError("invalid fill")

@dataclass(frozen=True)
class Manifest:
    epoch: str
    fills: tuple
    def __post_init__(self):
        if type(self.epoch) is not str or not self.epoch or type(self.fills) is not tuple:
            raise TypeError("immutable manifest required")
        if any(type(f) is not Fill for f in self.fills):
            raise TypeError("fill required")
        if len({f.key for f in self.fills})!=len(self.fills):
            raise ValueError("duplicate physical execution key")

@dataclass(frozen=True)
class Binding:
    event_id: str
    fill_key: str
    def __post_init__(self):
        if any(type(x) is not str or not x for x in (self.event_id,self.fill_key)):
            raise ValueError("invalid binding")

def reconcile(root,journal,manifest,bindings,*,max_events):
    if type(root) is not Genesis or type(journal) is not Journal or type(manifest) is not Manifest:
        raise TypeError("invalid reconciliation inputs")
    if type(max_events) is not int or max_events<0:
        raise ValueError("invalid bound")
    if root.epoch!=journal.epoch or root.epoch!=manifest.epoch:
        raise ValueError("epoch mismatch")
    if type(bindings) is not tuple:
        raise TypeError("immutable bindings required")
    if max(len(journal.events),len(manifest.fills),len(bindings))>max_events:
        raise ValueError("reconciliation bound exceeded")
    if any(type(b) is not Binding for b in bindings):
        raise TypeError("binding required")
    trades={e.id:e for e in journal.events if e.kind in ("OPEN","CLOSE")}
    fills={f.key:f for f in manifest.fills}
    if (len(bindings)!=len(trades) or len(bindings)!=len(fills) or
        {b.event_id for b in bindings}!=set(trades) or
        {b.fill_key for b in bindings}!=set(fills)):
        raise ValueError("execution binding must be bijective")
    by_event={b.event_id:b.fill_key for b in bindings}
    if tuple(by_event[e.id] for e in journal.events if e.id in trades)!=tuple(f.key for f in manifest.fills):
        raise ValueError("execution order mismatch")
    for b in bindings:
        e=trades[b.event_id]
        f=fills[b.fill_key]
        if (e.kind,e.leg,e.amount,e.price,e.fee)!=(f.kind,f.leg,f.amount,f.price,f.fee):
            raise ValueError("execution payload mismatch")
    return reconstruct(root,journal,max_events=max_events)

def verify_reconciled(root,journal,manifest,bindings,claimed,*,max_events):
    if type(claimed) is not Checkpoint:
        raise TypeError("checkpoint required")
    state=reconcile(root,journal,manifest,bindings,max_events=max_events)
    if state!=claimed:
        raise ValueError("checkpoint mismatch")
    return state
