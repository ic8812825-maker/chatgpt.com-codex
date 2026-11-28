"""Exact immutable liquidation ledger; research only, no execution adapter."""
from dataclasses import dataclass, replace
from fractions import Fraction as F

def exact(*xs):
    if any(type(x) not in (int,F) for x in xs):
        raise TypeError("exact rational values required")

@dataclass(frozen=True)
class Leg:
    id: str
    lots: F
    entry: F
    def __post_init__(self):
        exact(self.lots,self.entry)
        if type(self.id) is not str or not self.id or not self.lots:
            raise ValueError("invalid leg")

@dataclass(frozen=True)
class Ledger:
    mark: F
    cash: F
    reserve: F
    reference: F
    point_value: F
    legs: tuple
    turnover: F = F(0)
    fees: F = F(0)
    def __post_init__(self):
        exact(self.mark,self.cash,self.reserve,self.reference,self.point_value,self.turnover,self.fees)
        if self.point_value<=0 or min(self.reserve,self.turnover,self.fees)<0:
            raise ValueError("invalid ledger")
        if type(self.legs) is not tuple or any(type(x) is not Leg for x in self.legs):
            raise TypeError("immutable legs required")
        if len({x.id for x in self.legs})!=len(self.legs):
            raise ValueError("duplicate leg ID")
        if not self.legs and self.reserve:
            raise ValueError("flat liquidation reserve must be zero")
    @property
    def net(self):
        return sum((x.lots for x in self.legs),F(0))
    @property
    def gross(self):
        return sum((abs(x.lots) for x in self.legs),F(0))
    @property
    def equity(self):
        return self.cash+self.point_value*sum((x.lots*(self.mark-x.entry) for x in self.legs),F(0))
    @property
    def wealth(self):
        return self.equity-self.reserve
    @property
    def deficit(self):
        return self.reference-self.wealth
    @property
    def static_be(self):
        if self.deficit<=0:
            return F(0)
        if not self.net:
            return None
        return F(self.deficit)/(self.point_value*abs(self.net))

def remark(s,mark,reserve,carry=0):
    exact(mark,reserve,carry)
    if carry<0:
        raise ValueError("negative carry")
    return replace(s,mark=mark,reserve=reserve,cash=s.cash-carry,fees=s.fees+carry)

def close(s,id,amount,fill,fee,reserve):
    exact(amount,fill,fee,reserve)
    leg=next((x for x in s.legs if x.id==id),None)
    if leg is None or amount<=0 or amount>abs(leg.lots) or fee<0:
        raise ValueError("invalid close")
    signed=amount if leg.lots>0 else -amount
    remaining=leg.lots-signed
    legs=tuple(y for x in s.legs for y in
               ((x,) if x.id!=id else ((replace(x,lots=remaining),) if remaining else ())))
    return replace(s,legs=legs,cash=s.cash+s.point_value*signed*(fill-leg.entry)-fee,
                   reserve=reserve,turnover=s.turnover+amount,fees=s.fees+fee)

def open_leg(s,id,lots,fill,fee,reserve):
    exact(lots,fill,fee,reserve)
    if fee<0:
        raise ValueError("negative fee")
    return replace(s,legs=s.legs+(Leg(id,lots,fill),),cash=s.cash-fee,
                   reserve=reserve,turnover=s.turnover+abs(lots),fees=s.fees+fee)
