#!/usr/bin/env python3
"""No-trading mathematical/event reference checks; Python standard library only."""
from dataclasses import dataclass, field
from decimal import Decimal, getcontext
getcontext().prec = 40
D = Decimal

def points(a, direction, branch, n=20):
    if a <= 0 or direction not in (-1, 1) or branch not in ("REV", "CONT"):
        raise ValueError("invalid geometry")
    p1, p2 = 100000, 100000 + direction*a
    p3 = p1 if branch == "REV" else p2 + direction*a
    p = [p1, p2, p3]
    for i in range(3, n):
        p.append(p[i-2])
    return p

def geometry_tests():
    count = 0
    for a in (1, 10, 100, 250, 1000):
        for d in (1, -1):
            for b in ("REV", "CONT"):
                p = points(a, d, b, 20)
                assert all(abs(p[i+1]-p[i]) == a for i in range(19))
                assert all(p[i] == p[i-2] for i in range(3, 20))
                assert max(p[2:])-min(p[2:]) == a
                count += 1
    tick = D("0.00001")
    p = points(7, 1, "CONT", 20000)
    px = [D(x)*tick for x in p]
    assert all(abs(px[i+1]-px[i]) == D(7)*tick for i in range(len(px)-1))
    return count

@dataclass(frozen=True)
class Quote:
    bid: Decimal
    ask: Decimal
    def __post_init__(self):
        assert self.ask >= self.bid

def bid_ask_tests():
    L = D("100")
    upper = [Quote(D("99.80"),D("100.00")), Quote(D("99.60"),D("99.80")), Quote(D("98.90"),D("99.10"))]
    lower = [Quote(D("100.00"),D("100.20")), Quote(D("100.20"),D("100.40")), Quote(D("100.80"),D("101.00"))]
    u = [(q.ask >= L, q.bid >= L) for q in upper]
    lo = [(q.bid <= L, q.ask <= L) for q in lower]
    assert u[0] == (True,False) and all(not x[1] for x in u)
    assert lo[0] == (True,False) and all(not x[1] for x in lo)
    return u, lo

@dataclass
class Child:
    target: Decimal
    filled: Decimal = D("0")
    active: bool = False
    rejected: bool = False

@dataclass
class Pair:
    children: dict = field(default_factory=lambda: {"STOP":Child(D("0.70")), "LIMIT":Child(D("1.00"))})
    seen: set = field(default_factory=set)
    def deal(self, child, ticket, volume):
        if ticket in self.seen:
            return
        self.seen.add(ticket)
        c = self.children[child]
        c.filled += D(volume)
        c.active = c.filled < c.target
    def complete(self):
        return all(c.filled >= c.target and not c.active and not c.rejected for c in self.children.values())

def event_tests():
    def run(order):
        p = Pair()
        for child,ticket,volume in order:
            p.deal(child,ticket,volume)
        return tuple((k,str(v.filled),v.active) for k,v in sorted(p.children.items())),p.complete(),frozenset(p.seen)
    facts=[("STOP","d1","0.40"),("STOP","d2","0.30"),("LIMIT","d3","1.00")]
    a=run(facts); b=run([facts[2],facts[1],facts[0]])
    c=run(facts+[facts[0]])
    assert a[1] and a==b==c
    one=run(facts[:1])
    assert not one[1]
    return True

@dataclass(frozen=True)
class Deal:
    ticket: str
    gross: Decimal
    commission: Decimal = D("0")
    swap: Decimal = D("0")
    fee: Decimal = D("0")

@dataclass
class Ledger:
    deals: dict = field(default_factory=dict)
    floating: Decimal = D("0")
    def add(self, deal):
        self.deals.setdefault(deal.ticket,deal)
    def result(self):
        realized=sum((x.gross for x in self.deals.values()),D("0"))
        signed_cost=sum((x.commission+x.swap+x.fee for x in self.deals.values()),D("0"))
        costs=-signed_cost
        return realized,costs,self.floating,realized+self.floating-costs

def ledger_tests():
    x=Ledger(floating=D("12"))
    x.add(Deal("a",D("5"),D("-1"),D("-0.2"),D("-0.1")))
    x.add(Deal("b",D("-2"),D("-0.5")))
    x.add(Deal("a",D("5"),D("-1"),D("-0.2"),D("-0.1")))
    assert x.result()==(D("3"),D("1.8"),D("12"),D("13.2"))
    x.add(Deal("rebate",D("0"),D("0.25")))
    assert x.result()==(D("3"),D("1.55"),D("12"),D("13.45"))
    return x.result()

if __name__ == "__main__":
    n=geometry_tests()
    u,l=bid_ask_tests()
    assert event_tests()
    r=ledger_tests()
    print("PASS geometry_cases=",n,"max_point_index=20; integer_tick_chain=20000")
    print("PASS upper_one_sided=",u)
    print("PASS lower_one_sided=",l)
    print("PASS events: duplicate_idempotent=True; delivery_order_invariant=True; single_fill_incomplete=True")
    print("PASS ledger: realized_gross=%s costs=%s floating_gross=%s total=%s" % tuple(map(str,r)))
    print("LIMITATION: abstract deterministic model; not an MT5 server/broker simulator; no RoleResolver.")
