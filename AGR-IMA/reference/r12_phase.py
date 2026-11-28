"""Research-only full reversal checker; declared events, not continuous safety."""
from fractions import Fraction as F
from .r9_ledger import exact
from .r9_phase_certificate import Limits
from .r10_replay import Checkpoint, Event, apply

def pair(s):
    legs=s.ledger.legs
    if len(legs)!=2:
        raise ValueError("two legs required")
    m,h=sorted(legs,key=lambda x:abs(x.lots),reverse=True)
    if not (1<=abs(m.lots)<=F(3,2) and F(1,2)<=abs(h.lots)<abs(m.lots)
            and m.lots*h.lots<0 and all((x.lots*100).denominator==1 for x in legs)):
        raise ValueError("invalid normative pair")
    return m,h

def inspect_route(start,events,limits,*,peak,margin):
    """Exactly four full trade events, explicit flat confirmation via MARK.
    BE applies to initial and final pairs only; all snapshots face risk limits.
    """
    exact(peak)
    if type(start) is not Checkpoint or type(limits) is not Limits or peak<start.ledger.wealth:
        raise ValueError("invalid start or limits")
    if type(events) is not tuple or len(events)!=5 or any(type(e) is not Event for e in events):
        return frozenset({"INVALID_ROUTE"})
    try:
        m,h=pair(start)
        a,b,c,d,e=events
        if (a.kind,a.leg,a.amount)!=("CLOSE",h.id,abs(h.lots)) or (b.kind,b.leg,b.amount)!=("CLOSE",m.id,abs(m.lots)):
            raise ValueError("wrong close sequence")
        if c.kind!="MARK" or d.kind!="OPEN" or e.kind!="OPEN" or d.amount*m.lots>=0:
            raise ValueError("wrong reversal sequence")
        states=[start]
        for event in events:
            if event.seq!=len(states[-1].events)+1:
                raise ValueError("noncanonical event")
            nxt=apply(states[-1],event)
            if nxt is states[-1]:
                raise ValueError("duplicate event")
            states.append(nxt)
        if states[2].ledger.legs or states[3].ledger.legs:
            raise ValueError("not flat")
        nm,nh=pair(states[-1])
        if nm.id!=d.leg or nh.id!=e.leg:
            raise ValueError("wrong open sequence")
    except (ValueError,TypeError):
        return frozenset({"INVALID_ROUTE"})
    issues=set()
    high=peak
    for i,state in enumerate(states):
        s=state.ledger
        high=max(high,s.wealth)
        if (s.gross>limits.gross or abs(s.net)>limits.net or
            start.ledger.wealth-s.wealth>limits.phase_loss or high-s.wealth>limits.peak_loss or
            s.turnover-start.ledger.turnover>limits.turnover):
            issues.add("RISK_LIMIT")
        if i in (0,5) and (s.static_be is None or s.static_be>=limits.be):
            issues.add("PAIR_BE_LIMIT")
        result=margin(s)
        if result is False:
            issues.add("MARGIN_REJECTED")
        elif result is not True:
            issues.add("MARGIN_UNKNOWN")
    return frozenset(issues)

def inspect_routes(start,routes,limits,*,peak,margin):
    if type(routes) is not tuple or not routes:
        return frozenset({"OUTCOMES_UNKNOWN"})
    issues=set()
    for route in routes:
        issues.update(inspect_route(start,route,limits,peak=peak,margin=margin))
    return frozenset(issues)
