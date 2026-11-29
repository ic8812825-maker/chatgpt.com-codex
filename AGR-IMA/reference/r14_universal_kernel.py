"""Finite exact safety and recurrent-progress game, conditional on complete graph."""
from dataclasses import dataclass

@dataclass(frozen=True)
class Edge:
    source: str
    action: str
    outcomes: tuple

def solve(states, edges, safe, progress, *, max_states=2000,max_edges=20000):
    """Greatest safety kernel and Buchi winning set.
    Progress is a state label, not automatically monetary recovery.
    Environment chooses any outcome after controller chooses action.
    """
    if any(type(x) is not tuple for x in (states,edges,safe,progress)):
        raise ValueError("immutable domain")
    if not 1<=len(states)<=max_states or len(edges)>max_edges:
        raise ValueError("resource bound")
    if any(type(s) is not str or not s for s in states):
        raise ValueError("state identity")
    S=set(states); K=set(safe); P=set(progress)
    if len(S)!=len(states) or not K<=S or not P<=S:
        raise ValueError("domain")
    grouped={s:[] for s in S}; seen=set(); count=0
    for e in edges:
        if type(e) is not Edge or e.source not in S or type(e.action) is not str or not e.action or type(e.outcomes) is not tuple or not e.outcomes:
            raise ValueError("edge")
        count+=len(e.outcomes)
        if count>max_edges or not set(e.outcomes)<=S or (e.source,e.action) in seen:
            raise ValueError("edge domain")
        seen.add((e.source,e.action)); grouped[e.source].append(set(e.outcomes))
    def pre(X):
        return {s for s in S if any(o<=X for o in grouped[s])}
    while True:
        nxt=K & pre(K)
        if nxt==K: break
        K=nxt
    Z=set(K)
    while True:
        target=Z & P & pre(Z)
        Y=set(target)
        while True:
            nxt=Y | (Z & pre(Y))
            if nxt==Y: break
            Y=nxt
        if Y==Z: break
        Z=Y
    return frozenset(K),frozenset(Z)
