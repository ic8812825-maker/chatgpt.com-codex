#!/usr/bin/env python3
"""PLAN-029 per-leg net ledger; symbolic expenses, four approved scenarios only."""
from decimal import Decimal as D


def finite(value, name):
    try:
        result = D(str(value))
    except Exception as exc:
        raise ValueError(f"{name} must be Decimal-compatible") from exc
    if not result.is_finite():
        raise ValueError(f"{name} must be finite")
    return result


def nonnegative(value, name):
    result = finite(value, name)
    if result < 0:
        raise ValueError(f"{name} must be nonnegative")
    return result


def positive(value, name):
    result = finite(value, name)
    if result <= 0:
        raise ValueError(f"{name} must be positive")
    return result


def allocate_shared_cost(shared_cost, shares):
    shared = nonnegative(shared_cost, "shared_cost")
    if len(shares) != 3:
        raise ValueError("exactly three allocation shares are required")
    weights = tuple(nonnegative(x, "allocation share") for x in shares)
    weight_total = sum(weights, D(0))
    if shared == 0 and weight_total == 0:
        return (D(0), D(0), D(0))
    if weight_total != D(1):
        raise ValueError("positive shared cost requires allocation shares summing exactly to 1")
    return tuple(shared * weight for weight in weights)


def per_leg_ledger(A, K, scenario, distance, individual_costs,
                   shared_cost=0, shared_shares=(0, 0, 0)):
    A, K = positive(A, "A"), positive(K, "K")
    distance = nonnegative(distance, "distance")
    if scenario not in (1, 2, 3, 4):
        raise ValueError("scenario must be one of 1, 2, 3, 4")
    if len(individual_costs) != 3:
        raise ValueError("exactly three individual costs are required")
    individual = tuple(nonnegative(x, "individual cost") for x in individual_costs)
    allocated = allocate_shared_cost(shared_cost, shared_shares)
    costs = tuple(individual[i] + allocated[i] for i in range(3))

    if scenario in (1, 3):
        if distance > A:
            raise ValueError("return distance B must satisfy 0<=B<=A")
        gross = (K*(A-distance), -D("0.20")*K*distance, D("0.90")*K*distance)
    else:
        gross = (K*(A+distance), D("0.20")*K*distance, -D("0.90")*K*distance)

    net = tuple(gross[i] - costs[i] for i in range(3))
    gross_total = sum(gross, D(0))
    cost_total = sum(costs, D(0))
    net_total = sum(net, D(0))
    assert net_total == gross_total - cost_total
    return {
        "scenario": scenario,
        "gross_legs": gross,
        "individual_costs": individual,
        "shared_allocations": allocated,
        "assigned_costs": costs,
        "net_legs": net,
        "gross_open": gross_total,
        "total_cost": cost_total,
        "net_open": net_total,
    }


def verify_aggregate_independent_of_allocation():
    checks = 0
    common = dict(A= D(100), K=D(2), scenario=1, distance=D(100))
    allocations = (
        ((D(10), D(20), D(30)), 0, (0, 0, 0)),
        ((D(60), D(0), D(0)), 0, (0, 0, 0)),
        ((D(0), D(0), D(60)), 0, (0, 0, 0)),
        ((D(0), D(0), D(0)), D(60), (D("0.2"), D("0.3"), D("0.5"))),
    )
    totals = []
    for individual, shared, shares in allocations:
        result = per_leg_ledger(**common, individual_costs=individual,
                                shared_cost=shared, shared_shares=shares)
        totals.append(result["net_open"])
        checks += 1
    assert len(set(totals)) == 1
    return checks


def verify_t3_leg1_zero_and_aggregate_can_remain_positive():
    checks = 0
    A, K = D(100), D(2)
    for epsilon in (D("0.01"), D(1), D(50), D(140)):
        result = per_leg_ledger(A, K, 1, A, (epsilon, 0, 0))
        assert result["gross_legs"][0] == 0
        assert result["net_legs"][0] == -epsilon
        assert result["net_open"] == D(140) - epsilon
        checks += 1
    return checks


def verify_leg_sign_constraints():
    checks = 0
    A, K = D(100), D(2)
    for distance in (D(0), D(1), D(25), D(100)):
        ret = per_leg_ledger(A, K, 1, distance, (0, 0, 0))
        if distance == 0:
            assert ret["gross_legs"][1] == 0
            assert ret["gross_legs"][2] == 0
        else:
            assert ret["gross_legs"][1] < 0
            assert ret["gross_legs"][2] > 0
        checks += 1
    for distance in (D(0), D(1), D(25), D(10000)):
        cont = per_leg_ledger(A, K, 2, distance, (0, 0, 0))
        assert cont["gross_legs"][0] > 0
        if distance == 0:
            assert cont["gross_legs"][1] == 0
            assert cont["gross_legs"][2] == 0
        else:
            assert cont["gross_legs"][1] > 0
            assert cont["gross_legs"][2] < 0
        checks += 1
    return checks


def verify_mirror_scenarios():
    checks = 0
    for distance in (D(0), D(10), D(50), D(100)):
        up = per_leg_ledger(100, 2, 1, distance, (3, 4, 5))
        down = per_leg_ledger(100, 2, 3, distance, (3, 4, 5))
        assert up["gross_legs"] == down["gross_legs"]
        assert up["net_legs"] == down["net_legs"]
        checks += 1
    for distance in (D(0), D(10), D(50), D(1000)):
        up = per_leg_ledger(100, 2, 2, distance, (3, 4, 5))
        down = per_leg_ledger(100, 2, 4, distance, (3, 4, 5))
        assert up["gross_legs"] == down["gross_legs"]
        assert up["net_legs"] == down["net_legs"]
        checks += 1
    return checks


def verify_shared_allocation_and_validation():
    checks = 0
    result = per_leg_ledger(100, 2, 4, 100, (1, 2, 3),
                            shared_cost=12, shared_shares=(D("0.2"), D("0.3"), D("0.5")))
    assert result["shared_allocations"] == (D("2.4"), D("3.6"), D("6.0"))
    assert result["total_cost"] == D(18)
    checks += 1
    invalid = (
        lambda: per_leg_ledger(100, 2, 5, 1, (0, 0, 0)),
        lambda: per_leg_ledger(100, 2, 1, 101, (0, 0, 0)),
        lambda: per_leg_ledger(100, 2, 2, -1, (0, 0, 0)),
        lambda: per_leg_ledger(100, 2, 1, 1, (0, 0)),
        lambda: per_leg_ledger(100, 2, 1, 1, (-1, 0, 0)),
        lambda: per_leg_ledger(100, 2, 1, 1, (0, 0, 0), 1, (D("0.2"), D("0.2"), D("0.2"))),
        lambda: per_leg_ledger("NaN", 2, 1, 1, (0, 0, 0)),
        lambda: per_leg_ledger(100, "Infinity", 1, 1, (0, 0, 0)),
    )
    for call in invalid:
        try:
            call()
        except ValueError:
            checks += 1
        else:
            raise AssertionError("invalid input accepted")
    return checks


def verify_all():
    return {
        "allocation_invariance": verify_aggregate_independent_of_allocation(),
        "t3_zero_leg1": verify_t3_leg1_zero_and_aggregate_can_remain_positive(),
        "leg_signs": verify_leg_sign_constraints(),
        "mirror_scenarios": verify_mirror_scenarios(),
        "shared_allocation_and_validation": verify_shared_allocation_and_validation(),
    }


if __name__ == "__main__":
    print("PLAN-029 per-leg net checks: " + repr(verify_all()) + "; PASS")
