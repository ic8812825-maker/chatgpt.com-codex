"""Causal research geometry; decisions only at observed marks."""
from dataclasses import dataclass
from fractions import Fraction as F
from .r9_ledger import exact
from .r14_money import Basket, adverse_envelope

@dataclass(frozen=True)
class Geometry:
    anchor: F
    direction: int
    policy: str
    def __post_init__(self):
        exact(self.anchor)
        if type(self.direction) is not int or self.direction not in (-1,1):
            raise ValueError("direction")
        if self.policy not in ("FIXED_300","EARLY_OR_300","ADAPTIVE"):
            raise ValueError("policy")

    def assess(self,basket):
        if type(basket) is not Basket:
            raise TypeError("basket")
        net=basket.ledger.net
        if not net or net*self.direction <= 0:
            raise ValueError("active direction mismatch")
        displacement=abs(basket.ledger.mark-self.anchor)
        remaining=max(0,300-displacement)
        worst,ok=adverse_envelope(basket,remaining)
        due=self.policy != "ADAPTIVE" and displacement >= 300
        return {"displacement":displacement,"remaining":remaining,
                "mandatory_reversal_due":due,
                "hypothetical_adverse_be":worst,"conditional_be_pass":ok}

    def confirm_reversal(self,before,after):
        if type(before) is not Basket or type(after) is not Basket:
            raise TypeError("basket")
        if before.ledger.net*self.direction <= 0 or after.ledger.net*self.direction >= 0:
            raise ValueError("actual net sign reversal required")
        if before.ledger.mark != after.ledger.mark:
            raise ValueError("same observed decision mark required")
        if before.ledger.reference != after.ledger.reference:
            raise ValueError("aggregate basis changed")
        if self.policy=="FIXED_300" and abs(before.ledger.mark-self.anchor)!=300:
            raise ValueError("fixed policy requires exact 300 anchor")
        return Geometry(after.ledger.mark,-self.direction,self.policy)
