"""Bounded explicit finite graph; no iterator consumption or completeness claim."""
from dataclasses import dataclass
from fractions import Fraction
from types import MappingProxyType
from .r7_outcome_kernel import audit_levels as _audit
from .r7_graph_optimizer import Edge, policy_frontier as _frontier

@dataclass(frozen=True)
class Bounds:
    states: int
    actions: int
    edges: int
    horizon: int
    work: int
    def __post_init__(self):
        if any(type(x) is not int or x<1 for x in (self.states,self.actions,self.edges,self.work)) or type(self.horizon) is not int or self.horizon<0:
            raise ValueError("invalid bounds")

def _ids(values,cap):
    if type(values) is not tuple or len(values)>cap:
        raise ValueError("bounded tuple required")
    if any(type(x) is not str or not x for x in values) or len(set(values))!=len(values):
        raise ValueError("unique string IDs required")
    return frozenset(values)

def capture(states,rows,bounds,*,weighted=False):
    if type(bounds) is not Bounds or type(weighted) is not bool:
        raise TypeError("invalid graph parameters")
    ids=_ids(states,bounds.states)
    if type(rows) is not tuple or len(rows)>bounds.actions:
        raise ValueError("bounded action tuple required")
    graph={s:{} for s in states}
    count=0
    for row in rows:
        if type(row) is not tuple or len(row)!=3:
            raise ValueError("invalid action row")
        s,a,out=row
        if type(s) is not str or s not in ids or type(a) is not str or not a or a in graph[s]:
            raise ValueError("invalid or duplicate action")
        if type(out) is not tuple or not out or len(out)>bounds.edges-count:
            raise ValueError("nonempty bounded outcome tuple required")
        count+=len(out)
        for e in out:
            if weighted:
                if type(e) is not Edge:
                    raise TypeError("Edge required")
                target=e.state
                if any(type(x) not in (int,Fraction) or x<0 for x in (e.loss,e.turnover,e.cost,e.break_even)):
                    raise ValueError("invalid edge metric")
            else:
                target=e
            if type(target) is not str or target not in ids:
                raise ValueError("unknown successor")
        graph[s][a]=out
    return MappingProxyType({s:MappingProxyType(a) for s,a in graph.items()})

def _prepare(states,rows,safe,terminal,depth,bounds,weighted):
    if type(bounds) is not Bounds or type(depth) is not int or not 0<=depth<=bounds.horizon:
        raise ValueError("invalid horizon")
    graph=capture(states,rows,bounds,weighted=weighted)
    safe=_ids(safe,bounds.states)
    terminal=_ids(terminal,bounds.states)
    if not terminal<=safe<=graph.keys():
        raise ValueError("invalid safe or terminal set")
    return graph,safe,terminal

def audit(states,rows,safe,terminal,depth,bounds):
    graph,safe,terminal=_prepare(states,rows,safe,terminal,depth,bounds,False)
    return _audit(safe,terminal,graph,depth)

def frontier(states,rows,safe,terminal,root,depth,bounds,*,finish=False):
    graph,safe,terminal=_prepare(states,rows,safe,terminal,depth,bounds,True)
    if type(root) is not str or root not in graph or type(finish) is not bool:
        raise ValueError("invalid root or finish")
    return _frontier(safe,terminal,graph,root,depth,finish=finish,limit=bounds.work)
