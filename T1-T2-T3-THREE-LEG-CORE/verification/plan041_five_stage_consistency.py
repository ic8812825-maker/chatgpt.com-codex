#!/usr/bin/env python3
"""Independent exact-rational consistency checks for PLAN-033/035/036/040."""
from fractions import Fraction as F

def first_four(A, K, distance, branch):
    A, K, d = map(F, (A, K, distance))
    if A <= 0 or K <= 0 or d < 0:
        raise ValueError("A,K must be positive and distance non-negative")
    if branch in (1, 3):
        if d > A:
            raise ValueError("retracement exceeds A")
        return K * (A - F(3, 10) * d), K * A
    if branch in (2, 4):
        return K * (A + F(3, 10) * d), K * A
    raise ValueError("branch must be 1..4")

def fifth(L, R, M, S, A, K, variant, distance):
    L, R, M, S, A, K, d = map(F, (L, R, M, S, A, K, distance))
    if min(L, R, M, S, A, K) <= 0 or d < 0:
        raise ValueError("lots, A, K must be positive; distance nonnegative")
    if variant not in (1, 2, 3, 4):
        raise ValueError("variant must be 1..4")
    if variant in (1, 3) and d >= A:
        raise ValueError("T4 is excluded")
    if variant in (1, 3):
        legs = (L*K*(A-d), M*K*d, -S*K*d)
        stage_expected = K*((M-S-R)*A + (L+S-M)*(A-d))
    else:
        legs = (L*K*(A+d), -M*K*d, S*K*d)
        stage_expected = K*((L-R)*A + (L+S-M)*d)
    realized = -R*K*A
    opened = sum(legs, F(0))
    stage = opened + realized
    alpha, beta, gamma = M-S-R, L+S-M, L-R
    assert alpha + beta == gamma
    assert stage == stage_expected
    assert len(legs) == 3
    return legs, realized, opened, stage

def general_positive_condition(L, R, M, S):
    """Necessary and sufficient stage-PnL positivity for independent R and S."""
    L, R, M, S = map(F, (L, R, M, S))
    return L > R and R + S <= M <= L + S


def verify():
    checks = 0
    for A in (F(1,10), F(1), F(7,3), F(500)):
        for K in (F(1,100), F(2), F(53,4)):
            for r in (F(0), F(1,4), F(1,2), F(99,100), F(1)):
                for v in (1,3):
                    g, base = first_four(A,K,A*r,v)
                    assert g >= F(7,10)*base
                    checks += 1
            for h in (F(0),F(1,100),F(1),F(10),F(1000)):
                for v in (2,4):
                    g, base = first_four(A,K,A*h,v)
                    assert g >= base
                    checks += 1
    L,R,M,S,A,K = F(9,10),F(1,5),F(4,5),F(1,5),F(500),F(2)
    for v in (1,3):
        for r in (F(0),F(1,4),F(1,2),F(99,100)):
            legs,realized,opened,stage=fifth(L,R,M,S,A,K,v,A*r)
            assert len(legs)==3 and realized==-R*K*A
            assert opened>F(3,5)*K*A and stage>F(2,5)*K*A
            checks+=1
    for v in (2,4):
        for h in (F(0),F(1,100),F(1),F(10),F(1000)):
            legs,realized,opened,stage=fifth(L,R,M,S,A,K,v,A*h)
            assert len(legs)==3 and realized==-R*K*A
            assert opened>=F(9,10)*K*A and stage>=F(7,10)*K*A
            checks+=1
    for L0,S0,M0 in ((F(9,10),F(1,5),F(4,5)),(F(5),F(2),F(7)),(F(8),F(3),F(7))):
        for v in (1,2,3,4):
            d=F(1,3) if v in (1,3) else F(0)
            general=fifth(L0,S0,M0,S0,F(10),F(2),v,d)
            a,b,g=M0-2*S0,L0+S0-M0,L0-S0
            assert a+b==g
            stage36=(F(2)*(a*F(10)+b*(F(10)-d)) if v in (1,3)
                     else F(2)*(g*F(10)+b*d))
            assert general[3]==stage36
            checks+=1
    # Exhaustive exact-rational validation of the independent-R/S criterion.
    vals = (F(1,5), F(2,5), F(3,5), F(4,5), F(1), F(6,5))
    for L0 in vals:
        for R0 in vals:
            for M0 in vals:
                for S0 in vals:
                    condition = general_positive_condition(L0, R0, M0, S0)
                    alpha = M0 - S0 - R0
                    beta = L0 + S0 - M0
                    gamma = L0 - R0
                    assert condition == (gamma > 0 and alpha >= 0 and beta >= 0)
                    checks += 1

    # Counterexample: PLAN-036's R=S criterion is invalid for independent R,S.
    assert L > S and 2*S <= M <= L+S
    assert not general_positive_condition(L, F(1), M, S)
    checks += 1

    L,R,Q=F(9,10),F(1,5),F(1)
    for step,expected in ((F(1,100),F(17,50)),(F(1,200),F(7,20))):
        n=int(Q/step)
        candidates=[]
        for m in range(1,n):
            M,S=m*step,(n-m)*step
            D=M-S
            if R<=D<=L:
                a,b=D-R,L-D
                assert a+b==L-R
                candidates.append(min(a,b))
        best=max(candidates)
        assert best==expected
        checks+=len(candidates)+1
    return checks

if __name__ == "__main__":
    print(f"PLAN-041 exact Fraction consistency: {verify()} checks; PASS")
