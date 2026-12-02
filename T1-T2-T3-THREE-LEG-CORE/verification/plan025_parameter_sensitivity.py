#!/usr/bin/env python3
"""PLAN-025 Decimal sensitivity checks; OPEN ledger only, constant positive K."""
from decimal import Decimal, getcontext
getcontext().prec = 40
D = Decimal

def finite_decimal(x, name):
    try:
        value = D(x)
    except Exception as exc:
        raise ValueError(f"{name} must be a finite Decimal-compatible value") from exc
    if not value.is_finite():
        raise ValueError(f"{name} must be finite")
    return value

def positive(x, name):
    x = finite_decimal(x, name)
    if x <= 0: raise ValueError(f"{name} must be positive")
    return x

def return_legs(A, K, B):
    A, K, B = positive(A, "A"), positive(K, "K"), finite_decimal(B, "B")
    if B < 0 or B > A: raise ValueError("B must be in [0, A]")
    return K*(A-B), -D("0.20")*K*B, D("0.90")*K*B

def continuation_legs(A, K, H):
    A, K, H = positive(A, "A"), positive(K, "K"), finite_decimal(H, "H")
    if H < 0: raise ValueError("H must be non-negative")
    return K*(A+H), D("0.20")*K*H, -D("0.90")*K*H

def aggregates(legs):
    p = sum((x for x in legs if x > 0), D(0))
    loss = -sum((x for x in legs if x < 0), D(0))
    return p, loss, p-loss

def normalized_return(t):
    t = finite_decimal(t, "t")
    if not D(0) <= t <= D(1): raise ValueError("t must be in [0, 1]")
    return D(1)-D("0.10")*t, D("0.20")*t, D(1)-D("0.30")*t

def normalized_continuation(h):
    h = finite_decimal(h, "h")
    if h < 0: raise ValueError("h must be non-negative")
    return D(1)+D("1.20")*h, D("0.90")*h, D(1)+D("0.30")*h

def verify_normalized_scale_invariance():
    checks = 0
    grid = [(D("0.01"),D("0.0001"),D("0.000001")),(D(1),D("0.5"),D(2)),(D(500),D(2),D("0.75")),(D(1000000),D(250),D("0.125"))]
    for A,K,t in grid:
        legs=return_legs(A,K,A*t)
        assert tuple(v/(K*A) for v in legs)==(1-t,-D("0.20")*t,D("0.90")*t)
        p,l,n=aggregates(legs)
        assert (p/(K*A),l/(K*A),n/(K*A))==normalized_return(t)
        checks+=2
    for A,K,h in grid:
        legs=continuation_legs(A,K,A*h)
        assert tuple(v/(K*A) for v in legs)==(1+h,D("0.20")*h,-D("0.90")*h)
        p,l,n=aggregates(legs)
        assert (p/(K*A),l/(K*A),n/(K*A))==normalized_continuation(h)
        checks+=2
    return checks

def verify_k_scaling():
    checks=0
    for A,K,B,H in [(D(100),D("0.5"),D(25),D(40)),(D(500),D(2),D(300),D(150)),(D("0.25"),D(1000),D("0.1"),D("0.5"))]:
        for fn,d in ((return_legs,B),(continuation_legs,H)):
            base=fn(A,K,d)
            for c in (D("0.1"),D(3),D(100)):
                scaled=fn(A,K*c,d)
                assert scaled==tuple(v*c for v in base)
                assert aggregates(scaled)==tuple(v*c for v in aggregates(base))
                checks+=2
    return checks

def verify_fixed_distance_a_derivatives():
    checks=0
    K,delta=D("2.5"),D(7)
    for A,B,H in [(D(100),D(20),D(35)),(D(500),D(300),D(150)),(D(1000),D(25),D(400))]:
        r0,r1=aggregates(return_legs(A,K,B)),aggregates(return_legs(A+delta,K,B))
        c0,c1=aggregates(continuation_legs(A,K,H)),aggregates(continuation_legs(A+delta,K,H))
        assert (r1[0]-r0[0],r1[1]-r0[1],r1[2]-r0[2])==(K*delta,D(0),K*delta)
        assert (c1[0]-c0[0],c1[1]-c0[1],c1[2]-c0[2])==(K*delta,D(0),K*delta)
        checks+=2
    return checks

def oriented_legs(A, K, u, direction):
    """Direct BUY/SELL PnL; direction is +1 for UP and -1 for DOWN."""
    A, K, u = positive(A, "A"), positive(K, "K"), finite_decimal(u, "u")
    if direction not in (-1, 1):
        raise ValueError("direction must be +1 or -1")
    # Current price P=P2+direction*u; entries are P1=P2-direction*A and P2.
    p2 = D(0)
    p1 = -D(direction)*A
    price = p2 + D(direction)*u
    return (
        K * D(direction) * (price-p1),
        K * D("0.20") * D(direction) * (price-p2),
        K * D("0.90") * D(-direction) * (price-p2),
    )


def verify_mirror_pairs():
    checks=0
    for A,K,B,H in [(D(1),D("0.01"),D(0),D(0)),(D(100),D(2),D(50),D(50)),(D(500),D("0.5"),D(500),D(1000))]:
        for u, expected in ((-B, return_legs(A,K,B)), (H, continuation_legs(A,K,H))):
            up=oriented_legs(A,K,u,1)
            down=oriented_legs(A,K,u,-1)
            assert up==expected
            assert down==expected
            assert aggregates(up)==aggregates(down)
            checks+=3
    return checks

def verify_domains_and_boundaries():
    checks=0
    assert aggregates(return_legs(100,2,0))==(D(200),D(0),D(200))
    assert aggregates(return_legs(100,2,100))==(D(180),D(40),D(140))
    assert aggregates(continuation_legs(100,2,0))==(D(200),D(0),D(200))
    for args in ((0,1,0),(100,0,0),(100,1,-1),(100,1,101)):
        try: return_legs(*args)
        except ValueError: pass
        else: raise AssertionError(f"invalid return args accepted: {args}")
        checks+=1
    for args in ((0,1,0),(100,0,0),(100,1,-1)):
        try: continuation_legs(*args)
        except ValueError: pass
        else: raise AssertionError(f"invalid continuation args accepted: {args}")
        checks+=1
    return checks+3

def run_all():
    return verify_normalized_scale_invariance()+verify_k_scaling()+verify_fixed_distance_a_derivatives()+verify_mirror_pairs()+verify_domains_and_boundaries()

if __name__=="__main__":
    print(f"PLAN-025 Decimal sensitivity checks: {run_all()}; PASS")
