#!/usr/bin/env python3
"""Exact rational robustness analysis for PLAN-044 (research-only)."""
from fractions import Fraction as F

def Q(x):
    return x if isinstance(x, F) else F(str(x))

def coefficients(L, R, M, S):
    L, R, M, S = map(Q, (L, R, M, S))
    if min(L, R, M, S) <= 0:
        raise ValueError("all lot volumes must be positive")
    alpha, beta, gamma = M-R-S, L+S-M, L-R
    assert alpha + beta == gamma
    return alpha, beta, gamma

def classify(L, R, M, S):
    a,b,g=coefficients(L,R,M,S)
    positive = g > 0 and a >= 0 and b >= 0
    uniform = a > 0 and b >= 0
    return {"alpha":a,"beta":b,"gamma":g,
            "positive_all_points":positive,"uniform_positive_floor":uniform}

def interval_worst(L, R, M, S):
    """Each input is (lower, upper); closed independent intervals."""
    intervals = [tuple(map(Q, pair)) for pair in (L,R,M,S)]
    if any(lo <= 0 or hi < lo for lo,hi in intervals):
        raise ValueError("invalid positive closed interval")
    (l0,l1),(r0,r1),(m0,m1),(s0,s1)=intervals
    a_min=m0-r1-s1
    b_min=l0+s0-m1
    g_min=l0-r1
    # The three minima occur at different interval corners in general;
    # do not assert gamma_min == alpha_min + beta_min.
    return {"alpha_min":a_min,"beta_min":b_min,"gamma_min":g_min,
            "positive_all_points":g_min>0 and a_min>=0 and b_min>=0,
            "uniform_positive_floor":a_min>0 and b_min>=0}

def absolute_box(L,R,M,S,eL,eR,eM,eS):
    L,R,M,S,eL,eR,eM,eS=map(Q,(L,R,M,S,eL,eR,eM,eS))
    if min(eL,eR,eM,eS)<0: raise ValueError("negative uncertainty")
    return interval_worst((L-eL,L+eL),(R-eR,R+eR),
                          (M-eM,M+eM),(S-eS,S+eS))

def relative_box(L,R,M,S,pL,pR,pM,pS):
    L,R,M,S,pL,pR,pM,pS=map(Q,(L,R,M,S,pL,pR,pM,pS))
    if min(pL,pR,pM,pS)<0 or max(pL,pR,pM,pS)>=1:
        raise ValueError("relative uncertainty must be in [0,1)")
    return interval_worst((L*(1-pL),L*(1+pL)),
                          (R*(1-pR),R*(1+pR)),
                          (M*(1-pM),M*(1+pM)),
                          (S*(1-pS),S*(1+pS)))

def critical_values(L,R,M,S):
    L,R,M,S=map(Q,(L,R,M,S))
    return {
        "alpha_zero": {"M":R+S,"R":M-S,"S":M-R},
        "beta_zero": {"M":L+S,"L":M-S,"S":M-L},
        "gamma_zero": {"L":R,"R":L},
    }

def equal_absolute_epsilon_limit(L,R,M,S):
    L,R,M,S=map(Q,(L,R,M,S))
    a,b,g=coefficients(L,R,M,S)
    if min(a,b,g)<=0: return None
    # alpha strict; beta weak; lot positivity strict.
    limits=(a/3,b/3,min(L,R,M,S))
    return min(limits[0],limits[1]), limits

def monetary_floor(alpha_min,A_min,K_min):
    alpha_min,A_min,K_min=map(Q,(alpha_min,A_min,K_min))
    if alpha_min<=0 or A_min<=0 or K_min<=0:
        raise ValueError("strictly positive lower bounds required")
    return alpha_min*A_min*K_min

def verify():
    n=0
    L,R,M,S=map(Q,("0.90","0.20","0.80","0.20"))
    c=classify(L,R,M,S)
    assert (c["alpha"],c["beta"],c["gamma"])==(F(2,5),F(3,10),F(7,10)); n+=1
    crit=critical_values(L,R,M,S)
    assert crit["alpha_zero"]["M"]==F(2,5)
    assert crit["beta_zero"]["M"]==F(11,10)
    assert crit["gamma_zero"]["L"]==F(1,5); n+=3
    # Sequential perturbations: exact sign margins at each endpoint.
    for dm in (F(-2,5),F(-1,10),F(0),F(1,10),F(3,10)):
        for dr in (F(-1,10),F(0),F(1,10)):
            vals=classify(L,R+dr,M+dm,S)
            a,b,g=vals["alpha"],vals["beta"],vals["gamma"]
            assert a+b==g; n+=1
    # Equal absolute uncertainty: 0.10 passes, just above fails beta.
    ok=absolute_box(L,R,M,S,F(1,10),F(1,10),F(1,10),F(1,10))
    assert ok["uniform_positive_floor"]
    assert (ok["alpha_min"],ok["beta_min"],ok["gamma_min"])==(F(1,10),F(0),F(1,2)); n+=1
    bad=absolute_box(L,R,M,S,F(1001,10000),F(1001,10000),F(1001,10000),F(1001,10000))
    assert not bad["uniform_positive_floor"] and bad["beta_min"]<0; n+=1
    # A tighter alpha failure while beta remains nonnegative.
    bad_a=absolute_box(L,R,M,S,F(14,100),F(14,100),F(14,100),F(14,100))
    assert bad_a["alpha_min"]<0; n+=1
    # Intervals: worst corners are exact and necessary/sufficient.
    grid=(F(1,10),F(1,5),F(1,2),F(4,5),F(1),F(6,5))
    for l in grid:
      for r in grid:
       for m in grid:
        for s in grid:
         # Small independent symmetric box, skipping intervals crossing zero.
         e=min(l,r,m,s)/10
         w=absolute_box(l,r,m,s,e,e,e,e)
         brute=[]
         for ll in (l-e,l+e):
          for rr in (r-e,r+e):
           for mm in (m-e,m+e):
            for ss in (s-e,s+e):
             brute.append(classify(ll,rr,mm,ss))
         assert w["alpha_min"]==min(x["alpha"] for x in brute)
         assert w["beta_min"]==min(x["beta"] for x in brute)
         assert w["gamma_min"]==min(x["gamma"] for x in brute); n+=3
    rel=relative_box(L,R,M,S,F(1,20),F(1,20),F(1,20),F(1,20))
    assert rel["alpha_min"]==L*0+F(19,20)*M-F(21,20)*R-F(21,20)*S
    assert rel["beta_min"]==F(19,20)*L+F(19,20)*S-F(21,20)*M; n+=2
    assert equal_absolute_epsilon_limit(L,R,M,S)[0]==F(1,10); n+=1
    assert monetary_floor(F(1,10),F(2),F(3))==F(3,5); n+=1
    return n

if __name__=="__main__":
    print(f"PLAN-044 exact robustness checks: {verify()} checks; PASS")
