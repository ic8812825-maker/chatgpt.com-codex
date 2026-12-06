#!/usr/bin/env python3
"""No-trading reference model. Standard library only; not an MT5 simulator."""
from dataclasses import dataclass, field
from decimal import Decimal, getcontext
getcontext().prec = 40
D = Decimal

def points(a, direction, branch, n=20):
    if a <= 0 or direction not in (-1,1) or branch not in ("REV","CONT"): raise ValueError("invalid geometry")
    p1,p2=100000,100000+direction*a
    p3=p1 if branch=="REV" else p2+direction*a
    p=[p1,p2,p3]
    for i in range(3,n): p.append(p[i-2])
    return p

def geometry_tests():
    count=0
    for a in (1,10,100,250,1000):
        for d in (1,-1):
            for b in ("REV","CONT"):
                p=points(a,d,b,20)
                assert all(abs(p[i+1]-p[i])==a for i in range(19))
                assert all(p[i]==p[i-2] for i in range(3,20))
                assert max(p[2:])-min(p[2:])==a
                count+=1
    tick=D("0.00001"); p=points(7,1,"CONT",20000); px=[D(x)*tick for x in p]
    assert all(abs(px[i+1]-px[i])==D(7)*tick for i in range(len(px)-1))
    return count

@dataclass(frozen=True)
class Quote:
    bid: Decimal
    ask: Decimal
    def __post_init__(self): assert self.ask>=self.bid

def bid_ask_tests():
    L=D("100")
    up=[Quote(D("99.80"),D("100.00")),Quote(D("99.60"),D("99.80")),Quote(D("98.90"),D("99.10"))]
    dn=[Quote(D("100.00"),D("100.20")),Quote(D("100.20"),D("100.40")),Quote(D("100.80"),D("101.00"))]
    u=[(q.ask>=L,q.bid>=L) for q in up]
    d=[(q.bid<=L,q.ask<=L) for q in dn]
    assert u[0]==(True,False) and all(not x[1] for x in u)
    assert d[0]==(True,False) and all(not x[1] for x in d)
    return u,d

@dataclass
class Child:
    target: Decimal
    filled: Decimal=D("0")
    active: bool=False
    rejected: bool=False
    cancelled: bool=False

@dataclass
class Pair:
    children: dict=field(default_factory=lambda:{"STOP":Child(D("0.70")),"LIMIT":Child(D("1.00"))})
    seen_deals: set=field(default_factory=set)
    statuses: list=field(default_factory=list)
    def apply(self,event):
        typ=event["type"]; child=event.get("child")
        self.statuses.append(typ)
        if typ=="deal_added":
            ticket=event["ticket"]
            if ticket in self.seen_deals:return
            self.seen_deals.add(ticket)
            c=self.children[child]; c.filled+=D(event["volume"]); c.active=c.filled<c.target
        elif typ=="order_placed":
            self.children[child].active=True
        elif typ=="order_cancelled":
            self.children[child].active=False; self.children[child].cancelled=True
        elif typ=="order_rejected":
            self.children[child].active=False; self.children[child].rejected=True
        elif typ=="reconciliation":
            for name,c in self.children.items():
                c.filled=D(event["fills"].get(name,"0"))
                c.active=bool(event["active"].get(name,False))
                c.rejected=bool(event.get("rejected",{}).get(name,False))
                c.cancelled=not c.active and bool(event.get("cancelled",{}).get(name,False))
        elif typ in ("order_accepted","partial_fill_notice","order_partially_filled","position_updated","duplicate_transaction","delayed_transaction","restart"):
            pass
        else: raise ValueError("unsupported event "+typ)
    def complete(self):
        return all(c.filled>=c.target and not c.active and not c.rejected for c in self.children.values())

def event_tests():
    def run(events):
        p=Pair()
        for e in events:p.apply(e)
        state=tuple((k,str(c.filled),c.active,c.rejected) for k,c in sorted(p.children.items()))
        return state,p.complete(),frozenset(p.seen_deals)
    setup=[{"type":"order_accepted","child":"STOP"},{"type":"order_placed","child":"STOP"},{"type":"order_placed","child":"LIMIT"}]
    facts=[{"type":"deal_added","child":"STOP","ticket":"d1","volume":"0.40"},{"type":"deal_added","child":"STOP","ticket":"d2","volume":"0.30"},{"type":"deal_added","child":"LIMIT","ticket":"d3","volume":"1.00"}]
    a=run(setup+facts)
    b=run(setup+[facts[2],{"type":"delayed_transaction"},facts[1],facts[0]])
    c=run(setup+facts+[{"type":"duplicate_transaction"},facts[0]])
    assert a[1] and a==b==c
    one=run(setup+facts[:1]); assert not one[1]
    # Restart alone creates no fills and no new intention.
    restarted=run(setup+facts[:1]+[{"type":"restart"}]); assert restarted[0]==one[0]
    # A rejected sibling prevents completion even after the other child filled.
    rejected=run(setup+[facts[0],{"type":"order_rejected","child":"LIMIT"}]); assert not rejected[1]
    # Authoritative snapshot replaces, rather than adds to, local fill state.
    p=Pair(); p.apply(facts[0]); p.apply({"type":"reconciliation","fills":{"STOP":"0.20","LIMIT":"0"},"active":{"STOP":True,"LIMIT":True}})
    assert p.children["STOP"].filled==D("0.20") and not p.complete()
    # Active remainder means incomplete even if filled target volume appears in snapshot.
    p.apply({"type":"reconciliation","fills":{"STOP":"0.70","LIMIT":"1.00"},"active":{"STOP":True,"LIMIT":False}})
    assert not p.complete()
    return True

@dataclass(frozen=True)
class Deal:
    ticket: str
    gross: Decimal
    commission: Decimal=D("0")
    swap: Decimal=D("0")
    fee: Decimal=D("0")

@dataclass
class Ledger:
    deals: dict=field(default_factory=dict)
    floating: Decimal=D("0")
    def add(self,x): self.deals.setdefault(x.ticket,x)
    def result(self):
        realized=sum((x.gross for x in self.deals.values()),D("0"))
        costs=-sum((x.commission+x.swap+x.fee for x in self.deals.values()),D("0"))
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

if __name__=="__main__":
    n=geometry_tests(); u,d=bid_ask_tests(); event_tests(); r=ledger_tests()
    print("PASS geometry_cases=%s; T1-T20; integer_tick_chain=20000" % n)
    print("PASS upper_one_sided=%s" % u)
    print("PASS lower_one_sided=%s" % d)
    print("PASS events: duplicate/delayed/order permutations, partials, reject, restart, reconciliation")
    print("PASS ledger: realized=%s costs=%s floating=%s total=%s" % tuple(map(str,r)))
    print("LIMITATION: abstract deterministic model; not an MT5 server/broker simulator; no RoleResolver.")
