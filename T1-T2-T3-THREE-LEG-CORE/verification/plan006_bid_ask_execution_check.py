#!/usr/bin/env python3
"""PLAN-006 parameterized Bid/Ask execution-cost checks; no broker adapter."""
from __future__ import annotations
from dataclasses import dataclass
from decimal import Decimal, ROUND_CEILING, ROUND_FLOOR
from math import isclose

@dataclass(frozen=True)
class Fills:
    buy1: float
    buy2: float
    sell2: float

@dataclass(frozen=True)
class Costs:
    entry_commission: float = 0.0
    exit_commission_estimate: float = 0.0
    swap: float = 0.0
    other_costs: float = 0.0

@dataclass(frozen=True)
class Mark:
    bid: float
    ask: float
    quote_value_per_price_unit_per_lot: float
    quote_to_account_fx: float = 1.0

@dataclass(frozen=True)
class Ledger:
    l1_gross: float
    l2_gross: float
    l3_gross: float
    gross_total: float
    entry_costs: float
    accrued_swap: float
    net_mark_to_market: float
    estimated_closeout_costs: float
    net_liquidation_equivalent: float


def pnl_at_mark(fills: Fills, mark: Mark, costs: Costs, *,
                buy2_lots: float = 0.20, sell2_lots: float = 0.90,
                t2_activated: bool) -> Ledger:
    """Mark open BUYs at Bid and open SELLs at Ask; no pre-T2 phantom legs."""
    if mark.ask < mark.bid:
        raise ValueError("Ask cannot be below Bid")
    if mark.quote_to_account_fx <= 0 or mark.quote_value_per_price_unit_per_lot <= 0:
        raise ValueError("quote value and FX conversion must be positive")
    if min(buy2_lots, sell2_lots) < 0:
        raise ValueError("filled volumes cannot be negative")
    if min(costs.entry_commission, costs.exit_commission_estimate, costs.other_costs) < 0:
        raise ValueError("commission and other cost fields must be nonnegative")
    k = mark.quote_value_per_price_unit_per_lot * mark.quote_to_account_fx
    l1 = (mark.bid - fills.buy1) * k
    l2 = buy2_lots * (mark.bid - fills.buy2) * k if t2_activated else 0.0
    l3 = sell2_lots * (fills.sell2 - mark.ask) * k if t2_activated else 0.0
    gross = l1 + l2 + l3
    entry_and_other = costs.entry_commission + costs.other_costs
    net_mtm = gross - entry_and_other + costs.swap
    closeout = costs.exit_commission_estimate
    return Ledger(l1, l2, l3, gross, entry_and_other, costs.swap,
                  net_mtm, closeout, net_mtm - closeout)


def round_adverse_to_tick(price: float, tick_size: float, side: str) -> float:
    """Conservative fill rounding: BUY up, SELL down."""
    if tick_size <= 0:
        raise ValueError("tick_size must be positive")
    p, t = Decimal(str(price)), Decimal(str(tick_size))
    rounding = ROUND_CEILING if side == "BUY" else ROUND_FLOOR if side == "SELL" else None
    if rounding is None:
        raise ValueError("side must be BUY or SELL")
    return float((p / t).to_integral_value(rounding=rounding) * t)


def volume_is_valid(volume: float, minimum: float, maximum: float, step: float) -> bool:
    """Validate target volume; never silently resize it."""
    if step <= 0 or minimum < 0 or maximum < minimum:
        raise ValueError("invalid broker volume constraints")
    v, lo, hi, st = map(lambda x: Decimal(str(x)), (volume, minimum, maximum, step))
    return lo <= v <= hi and ((v - lo) / st) == ((v - lo) / st).to_integral_value()


def quote_to_fill(bid: float, spread: float, side: str, slippage: float = 0.0) -> float:
    if spread < 0 or slippage < 0:
        raise ValueError("spread and adverse slippage must be nonnegative")
    if side == "BUY":
        return bid + spread + slippage
    if side == "SELL":
        return bid - slippage
    raise ValueError("side must be BUY or SELL")


def check_t1_to_t2() -> None:
    b1, w1, b2, w2 = 100.0, 0.4, 200.0, 0.6
    f1 = quote_to_fill(b1, w1, "BUY")
    r = pnl_at_mark(Fills(f1, 0.0, 0.0), Mark(b2, b2+w2, 2.5), Costs(),
                    t2_activated=False)
    assert isclose(r.l1_gross, (b2-(b1+w1))*2.5)
    assert isclose(r.l2_gross, 0.0) and isclose(r.l3_gross, 0.0)


def check_t2_spread_drag() -> None:
    b1, w1, b2, w2 = 100.0, 0.4, 200.0, 0.6
    f = Fills(quote_to_fill(b1,w1,"BUY"), quote_to_fill(b2,w2,"BUY"),
              quote_to_fill(b2,w2,"SELL"))
    r = pnl_at_mark(f, Mark(b2,b2+w2,2.5), Costs(), t2_activated=True)
    assert isclose(r.l2_gross, -0.20*w2*2.5)
    assert isclose(r.l3_gross, -0.90*w2*2.5)
    assert isclose(r.gross_total, (b2-b1-w1-1.10*w2)*2.5)


def check_branches() -> None:
    b1,w1,b2,w2 = 100.0,0.4,200.0,0.6
    f=Fills(quote_to_fill(b1,w1,"BUY"),quote_to_fill(b2,w2,"BUY"),
            quote_to_fill(b2,w2,"SELL"))
    k,w,B=2.5,0.5,100.0
    base=pnl_at_mark(f,Mark(b2,b2+w,k),Costs(),t2_activated=True).gross_total
    for x in (0.0,1.0,25.0,100.0,500.0):
        r=pnl_at_mark(f,Mark(b2+x,b2+x+w,k),Costs(),t2_activated=True)
        assert isclose(r.gross_total-base,0.30*k*x)
    for y in (0.0,1.0,25.0,99.999):
        assert y<B
        r=pnl_at_mark(f,Mark(b2-y,b2-y+w,k),Costs(),t2_activated=True)
        assert isclose(r.gross_total-base,-0.30*k*y)


def check_costs_fx_tick_volume() -> None:
    f=Fills(100.4,200.6,200.0)
    m=Mark(210.0,210.5,2.5,1.0)
    c=Costs(entry_commission=3.0,exit_commission_estimate=3.0,swap=-1.25,other_costs=0.5)
    r=pnl_at_mark(f,m,c,t2_activated=True)
    assert isclose(r.net_mark_to_market,r.gross_total-3.5-1.25)
    assert isclose(r.net_liquidation_equivalent,r.net_mark_to_market-3.0)
    r_fx=pnl_at_mark(f,Mark(210.0,210.5,2.5,1.2),Costs(),t2_activated=True)
    r_base=pnl_at_mark(f,m,Costs(),t2_activated=True)
    assert isclose(r_fx.gross_total,1.2*r_base.gross_total)
    assert isclose(round_adverse_to_tick(10.001,0.01,"BUY"),10.01)
    assert isclose(round_adverse_to_tick(10.009,0.01,"SELL"),10.00)
    assert volume_is_valid(1.00,0.01,100.0,0.01)
    assert volume_is_valid(0.20,0.01,100.0,0.01)
    assert volume_is_valid(0.90,0.01,100.0,0.01)
    assert not volume_is_valid(0.20,0.10,100.0,0.30)


def check_partial_fills() -> None:
    f,m=Fills(100.4,200.6,200.0),Mark(200.0,200.6,2.5)
    only_buy=pnl_at_mark(f,m,Costs(),buy2_lots=0.20,sell2_lots=0.0,t2_activated=True)
    only_sell=pnl_at_mark(f,m,Costs(),buy2_lots=0.0,sell2_lots=0.90,t2_activated=True)
    both=pnl_at_mark(f,m,Costs(),t2_activated=True)
    assert isclose(only_buy.l3_gross,0.0) and isclose(only_sell.l2_gross,0.0)
    assert not isclose(only_buy.gross_total,both.gross_total)
    assert not isclose(only_sell.gross_total,both.gross_total)



def check_slippage_and_variable_spread_grid() -> None:
    b1, w1, b2, w2 = 100.0, 0.35, 200.0, 0.55
    d1, d_buy, d_sell = 0.07, 0.11, 0.13
    fills = Fills(b1 + w1 + d1, b2 + w2 + d_buy, b2 - d_sell)
    A = b2 - b1
    # Both branches, strictly inside the falling interval; spread and FX vary by point.
    zs = [-99.9, -75.0, -10.0, 0.0, 5.0, 50.0, 300.0]
    for z in zs:
        if z < 0:
            assert -z < 100.0
        wt = 0.20 + 0.001 * abs(z)
        fx = 1.0 + 0.0002 * abs(z)
        k_quote = 2.5
        mark = Mark(b2 + z, b2 + z + wt, k_quote, fx)
        result = pnl_at_mark(fills, mark, Costs(), t2_activated=True)
        expected = (k_quote * fx) * (
            A + 0.30*z - w1 - d1
            - 0.20*(w2 + d_buy) - 0.90*(wt + d_sell)
        )
        assert isclose(result.gross_total, expected, rel_tol=1e-11, abs_tol=1e-9)
    # Adverse slippage must never improve the entry fill for either side.
    buy_no_slip = quote_to_fill(b2, w2, "BUY", 0.0)
    buy_slip = quote_to_fill(b2, w2, "BUY", d_buy)
    sell_no_slip = quote_to_fill(b2, w2, "SELL", 0.0)
    sell_slip = quote_to_fill(b2, w2, "SELL", d_sell)
    assert buy_slip >= buy_no_slip
    assert sell_slip <= sell_no_slip


def main() -> None:
    check_t1_to_t2()
    check_t2_spread_drag()
    check_branches()
    check_costs_fx_tick_volume()
    check_partial_fills()
    check_slippage_and_variable_spread_grid()
    print("PASS: PLAN-006 parameterized Bid/Ask execution-cost model")
    print("Checks: lifecycle, spread drag, both branches, cost ledger, FX, tick/volume, partial fills, slippage and variable-spread grid")
    print("Scope: T1->T2; T2 upward; T2 downward strictly before T3; no live trading")

if __name__ == "__main__":
    main()
