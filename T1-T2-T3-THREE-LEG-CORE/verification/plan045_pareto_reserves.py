#!/usr/bin/env python3
"""PLAN-045 exact Pareto analysis for alpha/beta with fixed upstream L/R."""
from fractions import Fraction as F

def Q(x):
    return x if isinstance(x, F) else F(str(x))

def margins(L, R, M, S):
    L, R, M, S = map(Q, (L, R, M, S))
    if min(L, R, M, S) <= 0:
        raise ValueError("all volumes must be positive")
    a, b, g = M-R-S, L+S-M, L-R
    assert a+b == g
    return a, b, g

def from_D(L, R, D):
    L, R, D = map(Q, (L, R, D))
    if not (R < D <= L):
        raise ValueError("D outside positive-uniform-floor region")
    return D-R, L-D, L-R

def no_worse_than_baseline(a, b, a0, b0):
    a, b, a0, b0 = map(Q, (a,b,a0,b0))
    return a >= a0 and b >= b0

def pareto_nonworsening_D(L, R, D, a0, b0):
    a,b,_ = from_D(L,R,D)
    return no_worse_than_baseline(a,b,a0,b0)

def max_min_point(L, R):
    L,R=map(Q,(L,R))
    if L <= R:
        raise ValueError("requires L>R")
    D=(L+R)/2
    return D, (L-R)/2, (L-R)/2

def symmetric_error_limit_all_four(a,b):
    a,b=map(Q,(a,b))
    if a<=0 or b<0:
        return None
    return min(a,b)/3

def symmetric_error_limit_M_S(a,b):
    a,b=map(Q,(a,b))
    if a<=0 or b<0:
        return None
    return min(a,b)/2

def verify():
    n=0
    L,R,M,S=map(Q,("0.90","0.20","0.80","0.20"))
    a0,b0,g0=margins(L,R,M,S)
    assert (a0,b0,g0)==(F(2,5),F(3,10),F(7,10)); n+=1

    # Exact Pareto non-worsening theorem on a dense rational grid:
    # alpha+beta=gamma fixed; both >= baseline implies equality.
    for i in range(1,701):
        D=F(i,1000)
        if R < D <= L:
            a,b,g=from_D(L,R,D)
            assert a+b==g==g0; n+=1
            if no_worse_than_baseline(a,b,a0,b0):
                assert (a,b)==(a0,b0) and D==M-S
                n+=1

    # Explicit trade-off on either side of baseline.
    for delta in (F(1,1000),F(1,100),F(1,20),F(1,10)):
        if M-S+delta <= L:
            a,b,_=from_D(L,R,M-S+delta)
            assert a>a0 and b<b0; n+=1
        if M-S-delta > R:
            a,b,_=from_D(L,R,M-S-delta)
            assert a<a0 and b>b0; n+=1

    # The max-min point is .55 and sacrifices alpha by .05.
    d,am,bm=max_min_point(L,R)
    assert (d,am,bm)==(F(11,20),F(7,20),F(7,20)); n+=1
    assert am<a0 and bm>b0; n+=1
    assert not no_worse_than_baseline(am,bm,a0,b0); n+=1

    # Independent equal absolute error limits: M/S-only vs all four.
    assert symmetric_error_limit_M_S(a0,b0)==F(3,20); n+=1
    assert symmetric_error_limit_all_four(a0,b0)==F(1,10); n+=1

    # For M/S-only box, both worst margins lose the same eM+eS.
    for em in (F(0),F(1,100),F(1,10),F(3,20)):
        for es in (F(0),F(1,100),F(1,10),F(3,20)):
            amin=a0-em-es
            bmin=b0-em-es
            assert (a0-amin)==(b0-bmin)==em+es; n+=1
            if amin>0 and bmin>=0:
                assert em+es<=b0; n+=1

    # Increasing gamma is necessary for a strict joint improvement.
    for dL in (F(-1,10),F(0),F(1,10)):
        for dR in (F(-1,10),F(0),F(1,10)):
            dg=dL-dR
            da=F(1,100)
            db=dg-da
            if da>0 and db>0:
                assert dg>0; n+=1
    return n

if __name__ == "__main__":
    print(f"PLAN-045 exact Fraction checks: {verify()} checks; PASS")
