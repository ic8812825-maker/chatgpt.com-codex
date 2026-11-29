"""Exact, conservative close-batch funding research; not an execution adapter."""
from dataclasses import dataclass
from fractions import Fraction as F
from .r9_ledger import exact
from .r14_money import Basket, adverse_envelope

@dataclass(frozen=True)
class Credit:
    current: F = F(0)
    prior: F = F(0)
    initial: F = F(0)
    def __post_init__(self):
        exact(self.current,self.prior,self.initial)
        if min(self.current,self.prior,self.initial)<0:
            raise ValueError("negative credit")

@dataclass(frozen=True)
class Close:
    id: str
    amount: F
    fee: F = F(0)
    def __post_init__(self):
        exact(self.amount,self.fee)
        if self.amount<=0 or self.fee<0:
            raise ValueError("invalid close")

@dataclass(frozen=True)
class Result:
    basket: Basket
    credit: Credit
    profit: F
    loss: F
    fees: F
    uncovered: F
    wealth_change: F
    risk_improved: bool
    accepted: bool

def audit_batch(basket,credit,orders,*,mode,distance,allow_partial=False):
    """Same observed mark, zero liquidation estimate, no favorable fill assumption.
    Credits are conditional input earmarks, not authenticated cash or external inflow.
    All intermediate states are transitions, not certified active states.
    """
    if type(basket) is not Basket or type(credit) is not Credit:
        raise TypeError("basket and credit required")
    if type(orders) is not tuple or not 1<=len(orders)<=5 or any(type(o) is not Close for o in orders):
        raise ValueError("bounded immutable close batch required")
    if len({o.id for o in orders})!=len(orders):
        raise ValueError("one close per leg per batch")
    if mode not in ("CURRENT","PRIOR","INITIAL"):
        raise ValueError("funding mode")
    exact(distance)
    if distance<0 or basket.ledger.reserve or not basket.ledger.legs:
        raise ValueError("active zero-estimate research model required")
    if credit.current+credit.prior+credit.initial>max(0,basket.ledger.cash):
        raise ValueError("earmarks exceed cash")
    b=basket
    profit=loss=fees=F(0)
    for o in orders:
        leg=next((x for x in b.ledger.legs if x.id==o.id),None)
        if leg is None:
            raise ValueError("unknown leg")
        signed=o.amount if leg.lots>0 else -o.amount
        pnl=b.ledger.point_value*signed*(b.ledger.mark-leg.entry)
        profit+=max(0,pnl)
        loss+=max(0,-pnl)
        fees+=o.fee
        b=b.close(o.id,o.amount,b.ledger.mark,o.fee,0)
    need=loss+fees
    pools=[credit.current+profit,credit.prior,credit.initial]
    for i in range(("CURRENT","PRIOR","INITIAL").index(mode)+1):
        used=min(need,pools[i])
        pools[i]-=used
        need-=used
    remaining=Credit(*pools)
    if b.ledger.wealth-basket.ledger.wealth != -fees:
        raise AssertionError("money conservation")
    old_worst=basket.own_deficit+distance*abs(basket.ledger.net)*basket.ledger.point_value
    new_worst=b.own_deficit+distance*abs(b.ledger.net)*b.ledger.point_value
    old_be=basket.be()
    new_be=b.be()
    improved=(b.ledger.gross<basket.ledger.gross and new_worst<old_worst
              and new_be is not None and (old_be is None or new_be<=old_be))
    safe=not b.ledger.legs or adverse_envelope(b,distance)[1]
    cash_ok=remaining.current+remaining.prior+remaining.initial<=max(0,b.ledger.cash)
    accepted=safe and cash_ok and (need==0 or (allow_partial and improved))
    return Result(b,remaining,profit,loss,fees,need,-fees,improved,accepted)

def recovery_step(before,after,*,distance,fees):
    """Fixed exposure between observed marks, unchanged liquidation estimate."""
    exact(before,after,distance,fees)
    if fees<0:
        raise ValueError("negative costs")
    # before is signed net monetary sensitivity; after is initial deficit.
    gain=before*distance-fees
    return gain,after-gain
