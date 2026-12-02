#!/usr/bin/env python3
"""PLAN-030 feasibility region for aggregate net and protected legs."""
from decimal import Decimal as D


def dec(x, name):
    try:
        y = D(str(x))
    except Exception as exc:
        raise ValueError(f"{name} must be Decimal-compatible") from exc
    if not y.is_finite():
        raise ValueError(f"{name} must be finite")
    return y


def nonneg(x, name):
    y = dec(x, name)
    if y < 0:
        raise ValueError(f"{name} must be nonnegative")
    return y


def gross_legs(A, K, scenario, distance):
    A, K = dec(A, "A"), dec(K, "K")
    d = nonneg(distance, "distance")
    if A <= 0 or K <= 0:
        raise ValueError("A and K must be positive")
    if scenario not in (1, 2, 3, 4):
        raise ValueError("scenario must be 1..4")
    if scenario in (1, 3):
        if d > A:
            raise ValueError("return distance must be <= A")
        return (K*(A-d), -D("0.20")*K*d, D("0.90")*K*d)
    return (K*(A+d), D("0.20")*K*d, -D("0.90")*K*d)


def evaluate(A, K, scenario, distance, individual_costs, shared_cost,
             shares, protected=None):
    gross = gross_legs(A, K, scenario, distance)
    c = tuple(nonneg(x, "individual cost") for x in individual_costs)
    if len(c) != 3 or len(shares) != 3:
        raise ValueError("exactly three costs and shares are required")
    S = nonneg(shared_cost, "shared cost")
    alpha = tuple(nonneg(x, "share") for x in shares)
    if S > 0 and sum(alpha, D(0)) != 1:
        raise ValueError("shares must sum exactly to 1 when shared cost is positive")
    if S == 0 and sum(alpha, D(0)) not in (D(0), D(1)):
        raise ValueError("zero-cost shares must be all zero or sum to 1")
    assigned = tuple(c[i] + alpha[i]*S for i in range(3))
    net = tuple(gross[i]-assigned[i] for i in range(3))
    C = sum(c, D(0)) + S
    G = sum(gross, D(0))
    if protected is None:
        if scenario in (1, 3):
            protected = (1, 3) if distance > 0 else (1, 2, 3)
        else:
            protected = (1, 2) if distance > 0 else (1, 2, 3)
    protected = tuple(protected)
    if any(i not in (1, 2, 3) for i in protected) or len(set(protected)) != len(protected):
        raise ValueError("protected legs must be unique indices 1,2,3")
    protected_ok = all(net[i-1] >= 0 for i in protected)
    return {
        "gross": gross, "individual_costs": c, "shares": alpha,
        "assigned_costs": assigned, "net_legs": net,
        "gross_open": G, "total_cost": C, "net_open": G-C,
        "aggregate_ok": C <= G, "protected_legs": protected,
        "protected_ok": protected_ok,
        "joint_ok": C <= G and protected_ok,
    }


def verify_examples():
    # Return t=0.5: protect legs 1 and 3; leg 2 is structurally negative.
    r = evaluate(100, 2, 1, 50, (10, 0, 5), 20,
                 (D("0.25"), D("0.25"), D("0.50")))
    assert r["gross"] == (D(100), D(-20), D(90))
    assert r["assigned_costs"] == (D(15), D(5), D(15))
    assert r["net_legs"] == (D(85), D(-25), D(75))
    assert r["net_open"] == 130 and r["joint_ok"]
    # Continuation h=0.5: protect legs 1 and 2.
    q = evaluate(100, 2, 2, 50, (10, 0, 5), 20,
                 (D("0.25"), D("0.25"), D("0.50")))
    assert q["gross"] == (D(300), D(20), D(-90))
    assert q["net_legs"] == (D(285), D(15), D(-105))
    assert q["net_open"] == 190 and q["joint_ok"]
    return 2


def verify_structural_impossibility():
    checks = 0
    # Nonnegative costs cannot protect the structurally losing leg.
    for scenario, distance, losing in (
        (1, 1, 2), (3, 50, 2), (2, 1, 3), (4, 100, 3)
    ):
        result = evaluate(100, 2, scenario, distance, (0, 0, 0), 0,
                          (0, 0, 0), protected=(losing,))
        assert result["net_legs"][losing-1] < 0
        assert not result["protected_ok"]
        checks += 1
    return checks


def verify_boundaries():
    checks = 0
    # T2: all gross legs zero; protecting all requires zero assigned costs.
    zero = evaluate(100, 2, 1, 0, (0, 0, 0), 0, (0, 0, 0))
    assert zero["gross"] == (0, 0, 0) and zero["joint_ok"]
    checks += 1
    charged = evaluate(100, 2, 1, 0, (1, 0, 0), 0, (0, 0, 0))
    assert not charged["protected_ok"] and charged["net_open"] == -1
    checks += 1
    # T3: leg 1 gross is zero; any positive assigned cost breaks its protection.
    t3 = evaluate(100, 2, 3, 100, (1, 0, 0), 0, (0, 0, 0))
    assert t3["net_legs"][0] == -1
    assert t3["aggregate_ok"] and not t3["protected_ok"]
    checks += 1
    # Aggregate remains nonnegative at exact headroom boundary.
    edge = evaluate(100, 2, 1, 100, (0, 0, 0), 140, (0, 0, 1),
                    protected=(3,))
    assert edge["net_open"] == 0 and edge["aggregate_ok"] and edge["protected_ok"]
    checks += 1
    return checks


def verify_allocation_caps():
    checks = 0
    # Given protected legs, their exact net constraints are c_i + alpha_i*S <= g_i.
    # A valid allocation is accepted; exceeding a protected leg's cap is rejected.
    good = evaluate(100, 2, 1, 50, (10, 0, 5), 20,
                    (D("0.25"), D("0.25"), D("0.50")), protected=(1, 3))
    assert good["protected_ok"]
    checks += 1
    bad = evaluate(100, 2, 1, 50, (10, 0, 5), 20,
                   (D("0.75"), D("0.05"), D("0.20")), protected=(1, 3))
    assert not bad["protected_ok"]
    checks += 1
    # Cost aggregation is invariant to allocation when total cost is fixed.
    a = evaluate(100, 2, 1, 50, (0, 0, 0), 30,
                 (D("1"), D("0"), D("0")), protected=(1, 3))
    b = evaluate(100, 2, 1, 50, (0, 0, 0), 30,
                 (D("0"), D("0"), D("1")), protected=(1, 3))
    assert a["net_open"] == b["net_open"]
    assert a["net_legs"] != b["net_legs"]
    checks += 1
    return checks


def verify_all():
    return {
        "examples": verify_examples(),
        "structural_impossibility": verify_structural_impossibility(),
        "boundaries": verify_boundaries(),
        "allocation_caps": verify_allocation_caps(),
    }


if __name__ == "__main__":
    print("PLAN-030 checks: " + repr(verify_all()) + "; PASS")
