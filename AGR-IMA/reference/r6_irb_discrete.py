"""Exact finite-grid reset research; no execution or broker integration."""
from dataclasses import dataclass
from fractions import Fraction as F
from functools import lru_cache

@dataclass(frozen=True)
class State:
    u: F
    b: F
    prev: F | None = None

@dataclass(frozen=True)
class Action:
    q: F
    a: F
    f: F
    loss: F
    gain: F

def actions(s, qs, adverse, favorable, d, B, full_only=False):
    """Finite supplied grids; monetary q, point distances, exact rational inputs."""
    if s.u <= 0 or s.b < 0:
        return
    for q in qs:
        if q <= 0:
            continue
        for a in adverse:
            if a <= 0:
                continue
            l = q*(a+d)
            if l > s.b or (s.prev is not None and l >= s.prev):
                continue
            if s.u+l >= B*q:
                continue
            for f in favorable:
                if f <= d:
                    continue
                g = q*(f-d)
                if full_only and g < s.u:
                    continue
                yield Action(q,a,f,l,g)

def successors(s, a):
    # Signed terminal deficit preserves overshoot, not silently discarded.
    return State(s.u+a.loss,s.b-a.loss,a.loss), State(s.u-a.gain,s.b,s.prev)

def solver(qs, adverse, favorable, d, B, full_only=False):
    qs, adverse, favorable = tuple(qs), tuple(adverse), tuple(favorable)
    if any(type(x) not in (int,F) for x in (*qs,*adverse,*favorable,d,B)):
        raise TypeError("exact rational grid required")
    if d < 0 or B <= 0:
        raise ValueError("invalid tariff or BE")
    @lru_cache(None)
    def viable(s,n):
        if type(n) is not int or n < 0:
            raise ValueError("invalid horizon")
        if any(type(x) not in (int,F) for x in (s.u,s.b)) or (s.prev is not None and type(s.prev) not in (int,F)):
            raise TypeError("exact rational state required")
        if s.b < 0 or (s.prev is not None and s.prev <= 0):
            return False
        if s.u <= 0 or n == 0:
            return True
        return any(all(viable(t,n-1) for t in successors(s,a))
                   for a in actions(s,qs,adverse,favorable,d,B,full_only))
    def policy(s,n):
        if not viable(s,n) or n == 0 or s.u <= 0:
            return ()
        return tuple(a for a in actions(s,qs,adverse,favorable,d,B,full_only)
                     if all(viable(t,n-1) for t in successors(s,a)))
    return viable, policy
