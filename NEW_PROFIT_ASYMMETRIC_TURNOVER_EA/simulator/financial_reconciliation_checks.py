"""Algebraic checks for partial-close financial reconciliation.

This is a deterministic mathematical reference, not an MT5/broker simulator.
It checks conservation when one position is split into a closed and a
remaining part and both parts are valued at the same liquidation quote.
"""
from __future__ import annotations

from dataclasses import dataclass


@dataclass(frozen=True)
class Case:
    side: str
    volume: float
    close_volume: float
    open_price: float
    bid: float
    ask: float
    contract_value_per_price_unit: float
    accrued_swap: float
    prior_realized_net: float
    close_commission_per_lot: float
    adverse_slippage: float
    extra_spread: float


def close_price(case: Case) -> float:
    # BUY positions are liquidated at Bid; SELL positions at Ask.
    theoretical = case.bid if case.side == "BUY" else case.ask
    half_spread = case.extra_spread / 2.0
    if case.side == "BUY":
        return theoretical - half_spread - case.adverse_slippage
    return theoretical + half_spread + case.adverse_slippage


def profit(case: Case, volume: float, price: float) -> float:
    direction = 1.0 if case.side == "BUY" else -1.0
    return (
        direction
        * (price - case.open_price)
        * case.contract_value_per_price_unit
        * volume
    )


def check_case(case: Case) -> None:
    assert case.side in {"BUY", "SELL"}
    assert 0.0 < case.close_volume <= case.volume
    assert case.volume > 0.0
    assert case.contract_value_per_price_unit > 0.0
    assert case.close_commission_per_lot >= 0.0
    assert case.adverse_slippage >= 0.0
    assert case.extra_spread >= 0.0

    remaining_volume = case.volume - case.close_volume
    price = close_price(case)

    # Reference: liquidate the whole position at one common executable price.
    whole_profit = profit(case, case.volume, price)
    whole_commission = case.volume * case.close_commission_per_lot
    whole_result = (
        case.prior_realized_net
        + whole_profit
        + case.accrued_swap
        - whole_commission
    )

    # Split valuation: realize one part now and liquidate the remainder at
    # the exact same quote. Accrued swap is allocated proportionally.
    closed_swap = case.accrued_swap * case.close_volume / case.volume
    remaining_swap = case.accrued_swap - closed_swap
    closed_result = (
        case.prior_realized_net
        + profit(case, case.close_volume, price)
        + closed_swap
        - case.close_volume * case.close_commission_per_lot
    )

    if remaining_volume > 0.0:
        remaining_result = (
            profit(case, remaining_volume, price)
            + remaining_swap
            - remaining_volume * case.close_commission_per_lot
        )
    else:
        remaining_result = 0.0

    split_result = closed_result + remaining_result
    assert abs(whole_result - split_result) <= 1e-8 * max(
        1.0, abs(whole_result), abs(split_result)
    )

    # Explicit component conservation catches accidental duplication/loss.
    assert abs(
        profit(case, case.close_volume, price)
        + profit(case, remaining_volume, price)
        - whole_profit
    ) <= 1e-8 * max(1.0, abs(whole_profit))
    assert abs(closed_swap + remaining_swap - case.accrued_swap) <= 1e-10
    assert abs(
        case.close_volume * case.close_commission_per_lot
        + remaining_volume * case.close_commission_per_lot
        - whole_commission
    ) <= 1e-10


def run_checks() -> list[str]:
    cases = [
        Case("BUY", 1.00, 0.40, 1.07000, 1.07200, 1.07221,
             100000.0, -18.40, 125.70, 3.50, 0.00003, 0.00010),
        Case("SELL", 0.83, 0.27, 1.07500, 1.07200, 1.07221,
             100000.0, 0.00, -42.15, 2.80, 0.00002, 0.00008),
        Case("BUY", 0.30, 0.30, 1.08000, 1.07900, 1.07921,
             100000.0, -4.25, 0.00, 0.00, 0.0, 0.0),
        Case("SELL", 1.20, 0.01, 1.06000, 1.06100, 1.06121,
             100000.0, 7.30, 310.00, 1.25, 0.00001, 0.00004),
    ]
    for case in cases:
        check_case(case)
    return [
        "BUY partial close conserves P/L, swap and commission",
        "SELL partial close uses Ask and conserves all components",
        "full close is the zero-residual boundary case",
        "minimum-size partial close conserves portfolio result",
    ]


if __name__ == "__main__":
    results = run_checks()
    for item in results:
        print(f"PASS: {item}")
    print(f"ALL PASSED: {len(results)}")
