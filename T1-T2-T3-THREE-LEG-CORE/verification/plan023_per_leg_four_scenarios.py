#!/usr/bin/env python3
"""PLAN-023: independent per-leg Decimal audit of the four approved scenarios.

Only the three open T2 legs are included. The initially closed losing leg is
excluded. No costs, executable quotes, FX, or broker mechanics are modeled.
"""
from dataclasses import dataclass
from decimal import Decimal, getcontext
getcontext().prec = 40
D = Decimal


@dataclass(frozen=True)
class LegResult:
    name: str
    side: int
    lots: Decimal
    entry: Decimal
    mark: Decimal
    pnl: Decimal


@dataclass(frozen=True)
class ScenarioResult:
    scenario: int
    branch: str
    mode: str
    distance: Decimal
    legs: tuple
    profit: Decimal
    loss: Decimal
    net: Decimal


def evaluate(scenario: int, A: Decimal, K: Decimal, distance: Decimal) -> ScenarioResult:
    """Evaluate scenario 1..4; distance is B for 1/3 and H for 2/4."""
    if scenario not in (1, 2, 3, 4):
        raise ValueError("scenario must be 1, 2, 3, or 4")
    A, K, distance = D(A), D(K), D(distance)
    if A <= 0 or K <= 0 or distance < 0:
        raise ValueError("A and K must be positive; distance must be non-negative")
    mode = "return" if scenario in (1, 3) else "continue"
    if mode == "return" and distance > A:
        raise ValueError("return distance B must be in [0, A]")

    branch = "UP" if scenario in (1, 2) else "DOWN"
    s = D(1) if branch == "UP" else D(-1)
    u = -distance if mode == "return" else distance
    p1 = D(0)
    p2 = s * A
    mark = p2 + s * u

    # side is +1 for BUY and -1 for SELL. All three positions remain open.
    specs = (
        ("retained_original_1.00", int(s), D("1.00"), p1),
        ("new_same_direction_0.20", int(s), D("0.20"), p2),
        ("new_counter_direction_0.90", int(-s), D("0.90"), p2),
    )
    legs = tuple(
        LegResult(name, side, lots, entry, mark,
                  D(side) * lots * (mark - entry) * K)
        for name, side, lots, entry in specs
    )
    values = tuple(x.pnl for x in legs)
    profit = sum((v for v in values if v > 0), D(0))
    loss = -sum((v for v in values if v < 0), D(0))
    net = sum(values, D(0))
    assert profit - loss == net

    # Independently derived closed forms for this fixed three-leg structure.
    if mode == "return":
        expected = (K * (A - D("0.10") * distance),
                    K * D("0.20") * distance,
                    K * (A - D("0.30") * distance))
        expected_leg_pnls = (K * (A - distance),
                             -K * D("0.20") * distance,
                             K * D("0.90") * distance)
        assert values == expected_leg_pnls
        assert net >= K * D("0.70") * A
        assert legs[0].pnl >= 0
        if distance > 0:
            assert legs[1].pnl < 0 and legs[2].pnl > 0
        if distance == A:
            assert legs[0].pnl == 0
    else:
        expected = (K * (A + D("1.20") * distance),
                    K * D("0.90") * distance,
                    K * (A + D("0.30") * distance))
        expected_leg_pnls = (K * (A + distance),
                             K * D("0.20") * distance,
                             -K * D("0.90") * distance)
        assert values == expected_leg_pnls
        if distance > 0:
            assert all(x.pnl > 0 for x in legs[:2])
            assert legs[2].pnl < 0
    assert (profit, loss, net) == expected
    return ScenarioResult(scenario, branch, mode, distance, legs, profit, loss, net)


def run_grid() -> int:
    checks = 0
    a_values = map(D, ("0.1", "1", "37.5", "500", "10000.125"))
    k_values = tuple(map(D, ("0.01", "0.7", "2", "13.25")))
    # Both branch orientations, all four scenarios; normalized distances.
    for A in a_values:
        for K in k_values:
            for fraction in map(D, ("0", "0.25", "0.5", "0.75", "1")):
                up = evaluate(1, A, K, A * fraction)
                down = evaluate(3, A, K, A * fraction)
                assert tuple(x.pnl for x in up.legs) == tuple(x.pnl for x in down.legs)
                assert up.net == down.net
                checks += 2
            for multiple in map(D, ("0", "0.01", "0.1", "1", "5", "25")):
                up = evaluate(2, A, K, A * multiple)
                down = evaluate(4, A, K, A * multiple)
                assert tuple(x.pnl for x in up.legs) == tuple(x.pnl for x in down.legs)
                assert up.net == down.net
                checks += 2
    return checks


def verify_control_points() -> int:
    A, K = D("500"), D("2")
    t2 = evaluate(1, A, K, D(0))
    t3_up = evaluate(1, A, K, A)
    t3_down = evaluate(3, A, K, A)
    cont_up = evaluate(2, A, K, D("100"))
    cont_down = evaluate(4, A, K, D("100"))
    assert tuple(x.pnl for x in t2.legs) == (D("1000"), D(0), D(0))
    assert tuple(x.pnl for x in t3_up.legs) == (D(0), D("-200"), D("900"))
    assert tuple(x.pnl for x in t3_down.legs) == tuple(x.pnl for x in t3_up.legs)
    assert tuple(x.pnl for x in cont_up.legs) == (D("1200"), D("40"), D("-180"))
    assert tuple(x.pnl for x in cont_down.legs) == tuple(x.pnl for x in cont_up.legs)
    assert (cont_up.profit, cont_up.loss, cont_up.net) == (D("1240"), D("180"), D("1060"))
    return 5


if __name__ == "__main__":
    count = run_grid()
    endpoints = verify_control_points()
    print(f"PLAN-023 Decimal scenario checks: {count}; control checks: {endpoints}; PASS")
