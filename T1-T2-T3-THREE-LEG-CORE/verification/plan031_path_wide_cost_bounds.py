#!/usr/bin/env python3
"""PLAN-031 path-wide fixed-cost bounds for the four approved scenarios."""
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


def cost_vector(costs):
    if len(costs) != 3:
        raise ValueError("exactly three assigned leg costs are required")
    return tuple(nonneg(x, "leg cost") for x in costs)


def gross_return(A, K, t):
    A, K, t = dec(A, "A"), dec(K, "K"), dec(t, "t")
    if A <= 0 or K <= 0 or not D(0) <= t <= D(1):
        raise ValueError("require A>0, K>0 and 0<=t<=1")
    return (K*A*(1-t), -D("0.20")*K*A*t, D("0.90")*K*A*t)


def gross_continuation(A, K, h):
    A, K, h = dec(A, "A"), dec(K, "K"), nonneg(h, "h")
    if A <= 0 or K <= 0:
        raise ValueError("A and K must be positive")
    return (K*A*(1+h), D("0.20")*K*A*h, -D("0.90")*K*A*h)


def evaluate_path_guarantees(A, K, costs):
    A, K = dec(A, "A"), dec(K, "K")
    if A <= 0 or K <= 0:
        raise ValueError("A and K must be positive")
    e1, e2, e3 = cost_vector(costs)
    C = e1+e2+e3
    KA = K*A
    return {
        "costs": (e1, e2, e3),
        "total_cost": C,
        "return_aggregate_min": D("0.70")*KA-C,
        "continuation_aggregate_min": KA-C,
        "all_four_aggregate_nonnegative": C <= D("0.70")*KA,
        "all_four_aggregate_strictly_positive": C < D("0.70")*KA,
        "return_protected_legs_1_and_3": e1 == 0 and e3 == 0,
        "continuation_protected_legs_1_and_2": e1 <= KA and e2 == 0,
        "all_four_eligible_leg_guarantees": e1 == 0 and e2 == 0 and e3 == 0,
    }


def verify_aggregate_boundaries():
    checks=0
    x=evaluate_path_guarantees(100,2,(0,0,0))
    assert x["return_aggregate_min"] == 140
    assert x["continuation_aggregate_min"] == 200
    assert x["all_four_aggregate_strictly_positive"]
    checks+=1
    edge=evaluate_path_guarantees(100,2,(140,0,0))
    assert edge["return_aggregate_min"] == 0
    assert edge["all_four_aggregate_nonnegative"]
    assert not edge["all_four_aggregate_strictly_positive"]
    checks+=1
    over=evaluate_path_guarantees(100,2,(141,0,0))
    assert over["return_aggregate_min"] == -1
    assert not over["all_four_aggregate_nonnegative"]
    checks+=1
    return checks


def verify_leg_path_bounds():
    checks=0
    # Return: e1=e3=0 is necessary/sufficient; e2 is not protectable.
    assert evaluate_path_guarantees(100,2,(0,5,0))["return_protected_legs_1_and_3"]
    checks+=1
    assert not evaluate_path_guarantees(100,2,(1,0,0))["return_protected_legs_1_and_3"]
    checks+=1
    assert not evaluate_path_guarantees(100,2,(0,0,1))["return_protected_legs_1_and_3"]
    checks+=1
    # Continuation: e1<=KA and e2=0.
    assert evaluate_path_guarantees(100,2,(200,0,5))["continuation_protected_legs_1_and_2"]
    checks+=1
    assert not evaluate_path_guarantees(100,2,(201,0,0))["continuation_protected_legs_1_and_2"]
    checks+=1
    assert not evaluate_path_guarantees(100,2,(0,1,0))["continuation_protected_legs_1_and_2"]
    checks+=1
    return checks


def verify_joint_impossibility():
    checks=0
    zero=evaluate_path_guarantees(100,2,(0,0,0))
    assert zero["all_four_eligible_leg_guarantees"]
    checks+=1
    for costs in ((1,0,0),(0,1,0),(0,0,1),(1,1,1)):
        result=evaluate_path_guarantees(100,2,costs)
        assert not result["all_four_eligible_leg_guarantees"]
        checks+=1
    return checks


def verify_pointwise_gross():
    checks=0
    for t in (D(0),D("0.25"),D("0.5"),D(1)):
        g=gross_return(100,2,t)
        assert sum(g,D(0)) == D(200)*(1-D("0.30")*t)
        checks+=1
    for h in (D(0),D("0.25"),D(1),D(10),D(1000)):
        g=gross_continuation(100,2,h)
        assert sum(g,D(0)) == D(200)*(1+D("0.30")*h)
        checks+=1
    return checks


def verify_all():
    return {
        "aggregate_boundaries": verify_aggregate_boundaries(),
        "leg_path_bounds": verify_leg_path_bounds(),
        "joint_impossibility": verify_joint_impossibility(),
        "pointwise_gross": verify_pointwise_gross(),
    }


if __name__ == "__main__":
    print("PLAN-031 checks: " + repr(verify_all()) + "; PASS")
