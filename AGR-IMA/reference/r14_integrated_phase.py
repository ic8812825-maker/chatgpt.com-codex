"""Bounded causal graph derived from journal projections.
Research only: cancelled remainder after each observed fill; no pending orders.
"""
from dataclasses import dataclass
from fractions import Fraction as F
from .r9_ledger import exact
from .r14_journal import Journal, Event, project, grid_be_pass
from .r14_causal_phase import Node, Action, certify

@dataclass(frozen=True)
class Limits:
    gross: F
    net: F
    drawdown: F
    target: F
    horizon: int
    refusals: int
    max_nodes: int = 5000
    def __post_init__(self):
        exact(self.gross,self.net,self.drawdown,self.target)
        if min(self.gross,self.net,self.target)<=0 or self.drawdown<0 or self.target>self.net:
            raise ValueError("risk limits")
        if type(self.horizon) is not int or not 1<=self.horizon<=8 or type(self.refusals) is not int or not 0<=self.refusals<=8:
            raise ValueError("bounded horizon")
        if type(self.max_nodes) is not int or not 2<=self.max_nodes<=10000:
            raise ValueError("node bound")

def analyze(terms, genesis_mark, history, requests, price_moves, limits):
    """Finite request alphabet and price outcomes; price moves BEFORE each fill.
    All nonzero grid fills and bounded consecutive refusals included.
    No transition BE exemption, no persistent order or external funding.
    Returns conditional reachability, not a global market certificate.
    """
    if type(history) is not tuple or type(requests) is not tuple or type(price_moves) is not tuple or type(limits) is not Limits:
        raise ValueError("immutable inputs required")
    if not 1<=len(requests)<=20 or not 1<=len(price_moves)<=20 or len(history)>1000:
        raise ValueError("input bounds")
    exact(*price_moves)
    if any(d%terms.tick for d in price_moves):
        raise ValueError("off-grid move")
    for e in requests:
        if type(e) is not Event or e.kind not in ("open","close") or not 1<=abs(e.value)*100<=500 or (abs(e.value)*100)%1:
            raise ValueError("request alphabet")
    j=Journal(terms,genesis_mark)
    peak=terms.initial
    for i,e in enumerate(history):
        last=j.append(i,e)
        peak=max(peak,last.after.ledger.wealth)
    if not history or not last.after.ledger.net:
        raise ValueError("active initial direction required")
    direction=1 if last.after.ledger.net>0 else -1
    nodes=[Node("FAIL",False,False)]
    actions=[]
    edge_count=0
    def safe(b,p):
        l=b.ledger
        return (l.gross<=limits.gross and abs(l.net)<=limits.net and
                p-l.wealth<=limits.drawdown and
                (not l.legs or grid_be_pass(b.be(),terms.tick)))
    def visit(b,sources,p,r,depth):
        nonlocal edge_count
        if len(nodes)>=limits.max_nodes:
            raise ValueError("INCOMPLETE_RESOURCE_BOUND")
        name=str(len(nodes))
        ok=safe(b,p)
        done=b.ledger.net*direction<=-limits.target
        nodes.append(Node(name,ok,done))
        if not ok or done or depth==limits.horizon:
            return name
        for ai,req in enumerate(requests):
            dest=[]
            for di,dp in enumerate(price_moves):
                prefix=f"phase:{name}:{ai}:{di}"
                try:
                    marked=project(terms,b,sources,Event(prefix+":mark","mark",b.ledger.mark+dp))
                except ValueError:
                    dest.append("FAIL")
                    continue
                m=marked.after
                mp=max(p,m.ledger.wealth)
                if not safe(m,mp):
                    dest.append("FAIL")
                    continue
                if r:
                    dest.append(visit(m,marked.remainder,mp,r-1,depth+1))
                for n in range(1,int(abs(req.value)*100)+1):
                    amount=F(n,100)*(1 if req.value>0 else -1)
                    # Fresh leg per request when opening; close uses named existing leg.
                    leg=prefix+":leg" if req.kind=="open" else req.leg_id
                    try:
                        rec=project(terms,m,marked.remainder,Event(prefix+f":fill:{n}",req.kind,amount,leg))
                    except ValueError:
                        dest.append("FAIL")
                    else:
                        dest.append(visit(rec.after,rec.remainder,max(mp,rec.after.ledger.wealth),limits.refusals,depth+1))
            edge_count+=len(dest)
            if edge_count>100000:
                raise ValueError("INCOMPLETE_RESOURCE_BOUND")
            actions.append(Action(name,str(ai),tuple(dest)))
        return name
    root=visit(last.after,last.remainder,peak,limits.refusals,0)
    levels,policy=certify(tuple(nodes),tuple(actions),limits.horizon)
    return root in levels[-1],tuple(nodes),tuple(actions),policy
