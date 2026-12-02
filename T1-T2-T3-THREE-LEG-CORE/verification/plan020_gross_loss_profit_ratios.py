#!/usr/bin/env python3
"""Independent Decimal verification of PLAN-020 four-scenario ratios."""
from dataclasses import dataclass
from decimal import Decimal, getcontext
getcontext().prec=40
D=Decimal
@dataclass(frozen=True)
class Result:
    profit: Decimal
    loss: Decimal
    net: Decimal
    legs: tuple

def direct_legs(branch,A,K,d,mode):
    if branch not in ("UP","DOWN"): raise ValueError("invalid branch")
    if A<=0 or K<=0 or d<0: raise ValueError("invalid parameters")
    if mode=="return":
        if d>A: raise ValueError("B outside [0,A]")
        u=-d
    elif mode=="continue": u=d
    else: raise ValueError("invalid mode")
    s=D(1) if branch=="UP" else D(-1); p1=D(0); p2=s*A; mark=p2+s*u
    legs=(s*D("1.00")*(mark-p1)*K,s*D("0.20")*(mark-p2)*K,-s*D("0.90")*(mark-p2)*K)
    P=sum((v for v in legs if v>0),D(0)); L=-sum((v for v in legs if v<0),D(0)); N=sum(legs,D(0))
    assert P-L==N
    return Result(P,L,N,legs)
def forms(A,K,d,mode):
    if mode=="return": return Result(K*(A-D("0.10")*d),K*D("0.20")*d,K*(A-D("0.30")*d),())
    if mode=="continue": return Result(K*(A+D("1.20")*d),K*D("0.90")*d,K*(A+D("0.30")*d),())
    raise ValueError("invalid mode")
def verify(branch,A,K,d,mode):
    r,f=direct_legs(branch,A,K,d,mode),forms(A,K,d,mode)
    assert (r.profit,r.loss,r.net)==(f.profit,f.loss,f.net)
    if mode=="return": assert r.loss/r.profit<=D(2)/D(9) and r.loss/r.net<=D(2)/D(7)
    else: assert r.loss/r.profit<D(3)/D(4) and r.loss/r.net<D(3)
    return r
def run_grid():
    n=0
    for b in ("UP","DOWN"):
        for A in map(D,("0.1","1","37.5","500","10000.125")):
            for K in map(D,("0.01","0.7","2","13.25")):
                for f in map(D,("0","0.01","0.2","0.5","0.9","1")): verify(b,A,K,A*f,"return"); n+=1
                for f in map(D,("0","0.1","0.5","1","5")): verify(b,A,K,A*f,"continue"); n+=1
    return n
def verify_threshold():
    for b in ("UP","DOWN"):
        A,K=D(300),D("2.4"); r=verify(b,A,K,D(500),"continue")
        assert r.profit==D(3)*K*A and r.loss==D("1.5")*K*A==r.net and r.loss==r.profit/D(2)
if __name__=="__main__":
    n=run_grid(); verify_threshold(); print(f"PLAN-020 Decimal checks: {n}; threshold checks: 2; PASS")
