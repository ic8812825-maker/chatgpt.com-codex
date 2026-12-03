#!/usr/bin/env python3
from fractions import Fraction as F

def coeff(L,R,M,S):
    L,R,M,S=map(F,(L,R,M,S))
    a,b,g=M-S-R,L+S-M,L-R
    assert a+b==g
    return a,b,g

def ledger(L,R,M,S,A,K,v,q):
    L,R,M,S,A,K,q=map(F,(L,R,M,S,A,K,q))
    if min(L,R,M,S,A,K)<=0 or q<0 or v not in (1,2,3,4):
        raise ValueError("invalid input")
    a,b,g=coeff(L,R,M,S)
    realized=-R*K*A
    if v in (1,3):
        if q>=A: raise ValueError("T4 excluded")
        legs=(L*K*(A-q),M*K*q,-S*K*q)
        formula=K*(a*A+b*(A-q))
    else:
        legs=(L*K*(A+q),-M*K*q,S*K*q)
        formula=K*(g*A+b*q)
    opened=sum(legs,F(0))
    stage=opened+realized
    assert stage==formula
    return opened,realized,stage,legs

def positive(L,R,M,S):
    L,R,M,S=map(F,(L,R,M,S))
    return L>R and R+S<=M<=L+S

def uniform(L,R,M,S):
    L,R,M,S=map(F,(L,R,M,S))
    return R+S<M<=L+S

def witness(L,R,M,S,A=F(1)):
    a,b,g=coeff(L,R,M,S)
    if g<=0: return 2,F(0)
    if b<0: return 2,g*A/(-b)+1
    if a<0:
        d=A/2 if b==0 else min(A/2,-a*A/(2*b))
        return 1,A-d
    raise AssertionError("criterion holds")

def verify():
    n=0; A,K=F(7,3),F(11,5)
    cases=((F(9,10),F(1,5),F(7,10),F(1,10)),
           (F(9,10),F(1,5),F(3,10),F(1,10)),
           (F(9,10),F(1,5),F(1),F(1,5)),
           (F(9,10),F(1,5),F(6,5),F(1,5)),
           (F(9,10),F(1,5),F(1,5),F(1,10)),
           (F(1,5),F(1,5),F(2,5),F(1,5)))
    for L,R,M,S in cases:
        a,b,g=coeff(L,R,M,S)
        for v in (1,3):
            for x in (F(0),A/4,A/2,3*A/4,A-F(1,1000)):
                o,r,s,legs=ledger(L,R,M,S,A,K,v,x)
                assert o==sum(legs,F(0)) and s==o+r==K*(a*A+b*(A-x)); n+=1
        for v in (2,4):
            for y in (F(0),A/4,A,10*A):
                o,r,s,legs=ledger(L,R,M,S,A,K,v,y)
                assert o==sum(legs,F(0)) and s==o+r==K*(g*A+b*y); n+=1
        assert positive(L,R,M,S)==(g>0 and a>=0 and b>=0)
        assert uniform(L,R,M,S)==(a>0 and b>=0); n+=2
        if not positive(L,R,M,S):
            v,q=witness(L,R,M,S,A)
            assert ledger(L,R,M,S,A,K,v,q)[2]<=0; n+=1
    # Repeated coordinates after arbitrary reversals preserve mark-to-market.
    L,R,M,S=F(9,10),F(1,5),F(4,5),F(1,5)
    for v,path in ((1,(F(0),A/3,A/2,A/3,F(0),A/2)),
                   (3,(F(0),A/3,A/2,A/3,F(0),A/2))):
        seen={}
        for x in path:
            val=ledger(L,R,M,S,A,K,v,x)[2]
            if x in seen: assert val==seen[x]; n+=1
            seen[x]=val
    for v in (2,4):
        seen={}
        for y in (F(0),A,3*A,A,A/4,F(0),3*A):
            val=ledger(L,R,M,S,A,K,v,y)[2]
            if y in seen: assert val==seen[y]; n+=1
            seen[y]=val
    try: ledger(L,R,M,S,A,K,1,A)
    except ValueError: n+=1
    else: raise AssertionError("x=A accepted")
    for v in (2,4):
        assert ledger(L,R,M,S,A,K,v,0)[2]==(L-R)*K*A; n+=1
    a,b,g=coeff(L,R,M,S)
    assert (a,b,g)==(F(2,5),F(3,10),F(7,10)); n+=1
    vals=tuple(map(F,(1,2,3,4,5)))
    for L in vals:
      for R in vals:
       for M in vals:
        for S in vals:
         a,b,g=coeff(L,R,M,S)
         assert positive(L,R,M,S)==(g>0 and a>=0 and b>=0)
         assert uniform(L,R,M,S)==(a>0 and b>=0); n+=2
    return n

if __name__=="__main__":
    print(f"PLAN-043 exact adverse-trajectory checks: {verify()} checks; PASS")
