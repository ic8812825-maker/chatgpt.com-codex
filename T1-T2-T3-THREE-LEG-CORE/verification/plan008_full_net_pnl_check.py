#!/usr/bin/env python3
"""PLAN-008 regression: directional Q vs signed market exposure."""
from math import isclose
K,A,B=12.5,37.0,53.0
def ledger(s,x):
    r=-K*A
    keep=K*(A+s*x)
    n020=0.20*K*s*x
    n090=-0.90*K*s*x
    return r,keep,n020,n090,r+keep+n020+n090
checks=0
for s in (-1,1):
    q_directional=1.00+0.20-0.90
    q_market=s*1.00-s*0.20+s*0.90
    assert isclose(q_directional,0.30)
    assert isclose(q_market,0.30*s)
    assert isclose(q_market,s*q_directional)
    checks+=3
    r,k,n2,n9,g=ledger(s,0)
    assert isclose(r,-K*A) and isclose(k,K*A) and isclose(n2+n9,0) and isclose(g,0)
    checks+=1
    for h in (0.01,1.0,B):
        *_,fav=ledger(s,s*h)
        *_,adv=ledger(s,-s*h)
        assert isclose(fav,0.30*K*h) and isclose(adv,-0.30*K*h)
        checks+=2
    *_,back=ledger(s,-s*A)
    assert isclose(back,-0.30*K*A)
    checks+=1
    *_,t3=ledger(s,-B)
    assert isclose(t3,-0.30*K*s*B)
    checks+=1
for a in (0.5,3.0,37.0,1000.0):
    old=A; A=a
    for s in (-1,1):
        *_,g=ledger(s,-B)
        assert isclose(g,-0.30*K*s*B)
        checks+=1
    A=old
print("PASS: PLAN-008 Q definitions and full gross ledger")
print(f"Checks: {checks}")
print("Q_directional=+0.30 both branches; Q_market=0.30*s")
print("T2 BE, favorable/adverse paths, return to T1, T3 endpoint")
print("No post-T3, broker execution/costs/margin, or live trading")
