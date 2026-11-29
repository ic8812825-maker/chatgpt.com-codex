"""Exact R14 research ledger; no execution adapter."""
from dataclasses import dataclass
from fractions import Fraction as F
from .r9_ledger import Ledger, exact, open_leg, close, remark

@dataclass(frozen=True)
class Basket:
    ledger: Ledger
    basis: F
    epoch: int = 0
    def __post_init__(self):
        exact(self.basis)
        if type(self.ledger) is not Ledger or type(self.epoch) is not int or self.epoch < 0:
            raise ValueError("invalid basket")
        if len(self.ledger.legs) > 5:
            raise ValueError("position cap")
        if any((F(x.lots)*100).denominator != 1 for x in self.ledger.legs):
            raise ValueError("lot grid")

    @property
    def own_deficit(self):
        return self.basis - self.ledger.wealth

    @property
    def aggregate_deficit(self):
        return self.ledger.reference - self.ledger.wealth

    def be(self, *, aggregate=False):
        u = self.aggregate_deficit if aggregate else self.own_deficit
        q = abs(self.ledger.net)*self.ledger.point_value
        return F(0) if u <= 0 else F(u)/q if q else None

    def open(self, id, lots, fill, fee, reserve):
        if not self.ledger.legs:
            raise ValueError("start new epoch explicitly")
        return Basket(open_leg(self.ledger,id,lots,fill,fee,reserve),self.basis,self.epoch)

    def close(self, id, amount, fill, fee, reserve):
        exact(amount)
        if (F(amount)*100).denominator != 1:
            raise ValueError("lot grid")
        return Basket(close(self.ledger,id,amount,fill,fee,reserve),self.basis,self.epoch)

    def mark(self, price, reserve, carry=0):
        return Basket(remark(self.ledger,price,reserve,carry),self.basis,self.epoch)

    def restart(self,id,lots,fill,fee,reserve):
        if self.ledger.legs:
            raise ValueError("actual flat required")
        return Basket(open_leg(self.ledger,id,lots,fill,fee,reserve),
                      self.ledger.wealth,self.epoch+1)

def adverse_envelope(basket, distance):
    """Fixed lots, point value and liquidation estimate; no intervening fees."""
    exact(distance)
    if distance < 0 or not basket.ledger.legs:
        raise ValueError("active segment required")
    q = abs(basket.ledger.net)*basket.ledger.point_value
    u = basket.own_deficit + distance*q
    worst = F(0) if u <= 0 else F(u)/q if q else None
    return worst, worst is not None and worst < 600
