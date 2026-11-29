"""Exact same-mark partial-close funding bounds for two opposite legs."""
from dataclasses import dataclass
from fractions import Fraction as F
from .r9_ledger import exact

@dataclass(frozen=True)
class Result:
    reserve: F
    net: F
    gross: F
    wealth_change: F

def evaluate(buy, sell, buy_loss, sell_profit, x, y, *, cost=0):
    """Positive per-lot loss/profit at mark; x BUY and y SELL closed.
    cost is total incremental effective expense, with zero liquidation estimate.
    Funding is restricted to profit realized by this batch.
    """
    exact(buy,sell,buy_loss,sell_profit,x,y,cost)
    if not buy>sell>0 or min(buy_loss,sell_profit,cost,x,y)<0 or x>buy or y>sell:
        raise ValueError("invalid domain")
    if any((F(z)*100).denominator!=1 for z in (buy,sell,x,y)):
        raise ValueError("lot grid")
    reserve=y*sell_profit-x*buy_loss-cost
    if reserve<0:
        raise ValueError("unfunded batch")
    return Result(reserve,buy-sell+y-x,buy+sell-x-y,-cost)

def neutral_reserve_bound(sell,buy_loss,sell_profit,*,cost=0):
    """Upper bound for x>=y (non-increasing signed BUY net).
    Fixed total cost; no claim of feasible execution prefixes.
    """
    exact(sell,buy_loss,sell_profit,cost)
    if min(sell,buy_loss,sell_profit,cost)<0:
        raise ValueError("negative input")
    return sell*max(0,sell_profit-buy_loss)-cost

def neutral_candidates(buy,sell,buy_loss,sell_profit,*,cost_per_lot=0):
    """Enumerate equal-volume reductions; exact grid, bounded domain."""
    exact(buy,sell,buy_loss,sell_profit,cost_per_lot)
    if not buy>sell>0 or min(buy_loss,sell_profit,cost_per_lot)<0 or buy>5 or (sell*100)%1 or (buy*100)%1:
        raise ValueError("bounded grid")
    for n in range(int(sell*100)+1):
        z=F(n,100)
        cost=2*z*cost_per_lot
        if z*(sell_profit-buy_loss)>=cost:
            yield z,evaluate(buy,sell,buy_loss,sell_profit,z,z,cost=cost)
