#!/usr/bin/env python3
"""PLAN-037 exact-rational optimization identities for three post-T3 legs."""
from fractions import Fraction as F


SETS = {
    "A": (F(4), F(7, 2), F(3, 2)),
    "B": (F(5), F(9, 2), F(2)),
    "C": (F(6), F(5), F(2)),
    "D": (F(8), F(7), F(3)),
    "E": (F(8), F(8), F(3)),
    "F": (F(10), F(10), F(4)),
    "G": (F(12), F(12), F(5)),
}


def metrics(L, M, S):
    L, M, S = map(F, (L, M, S))
    alpha, beta, gamma = M - 2*S, L + S - M, L - S
    gross = L + M + S
    return {
        "gross": gross, "net": beta, "alpha": alpha, "beta": beta,
        "gamma": gamma, "alpha_ratio": alpha/gross,
        "beta_ratio": beta/gross,
        "min_ratio": min(alpha/gross, beta/gross),
    }


def balanced_lots(S, gross):
    """Maximize min(alpha,beta) at fixed S and gross, if feasible."""
    S, gross = F(S), F(gross)
    C = gross - 4*S
    if S <= 0 or C <= 0:
        raise ValueError("Need S>0 and gross>4S")
    t = C / 3
    L, M = S + 2*t, 2*S + t
    assert L + M + S == gross
    assert M - 2*S == L + S - M == t
    return L, M, S


def dominates(a, b):
    """True if normalized (alpha/V,beta/V) of a Pareto-dominates b."""
    return (a["alpha_ratio"] >= b["alpha_ratio"]
            and a["beta_ratio"] >= b["beta_ratio"]
            and (a["alpha_ratio"] > b["alpha_ratio"]
                 or a["beta_ratio"] > b["beta_ratio"]))


def verify():
    values = {name: metrics(*lots) for name, lots in SETS.items()}
    for name, (L, M, S) in SETS.items():
        m = values[name]
        assert S > 1 and L > F(3, 2) and M > F(3, 2)
        assert L > S and m["alpha"] > 0 and m["beta"] > 0
        assert m["alpha"] + m["beta"] == m["gamma"]
        assert m["gross"] == L + M + S

    frontier = []
    for name, metric in values.items():
        if not any(dominates(other, metric)
                   for other_name, other in values.items()
                   if other_name != name):
            frontier.append(name)
    assert set(frontier) == {"C", "E", "F"}

    best_balance = max(values, key=lambda n: values[n]["min_ratio"])
    best_beta = max(values, key=lambda n: values[n]["beta_ratio"])
    assert best_balance == "E"
    assert best_beta == "C"

    # Fixed S,V max-min solution: alpha=beta=(V-4S)/3.
    for S, V in ((F(2), F(13)), (F(3), F(19)), (F(4), F(24))):
        L, M, small = balanced_lots(S, V)
        assert L + M + small == V
        assert M - 2*small == L + small - M == (V - 4*small)/3

    return values, frontier, best_balance, best_beta


if __name__ == "__main__":
    vals, frontier, balance, beta = verify()
    print("PLAN-037 exact Fraction checks: PASS")
    print("Pareto frontier:", ", ".join(frontier))
    print("Best min normalized coefficient:", balance)
    print("Best normalized continuation coefficient:", beta)
