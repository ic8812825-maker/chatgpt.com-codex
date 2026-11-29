"""Bounded one-request outcome enumeration, not a broker simulator."""
from dataclasses import dataclass
from fractions import Fraction as F
from .r14_journal import Event, project, grid_be_pass

@dataclass(frozen=True)
class Outcome:
    filled: F
    status: str
    record: object = None

def outcomes(terms, basket, sources, request, *, max_units=500):
    """All single observed fill sizes including rejection; same mark only.
    An invalid projection is an explicit failure, never a removed branch.
    No claim of completeness for multi-fill sequences or changing quotes.
    """
    if type(request) is not Event or request.kind not in ("open","close"):
        raise ValueError("execution request required")
    units=abs(request.value)*100
    if F(units).denominator!=1 or type(max_units) is not int or not 1<=units<=max_units:
        raise ValueError("bounded lot grid required")
    safe=not basket.ledger.legs or grid_be_pass(basket.be(),terms.tick)
    result=[Outcome(F(0),"REJECTED_UNCHANGED" if safe else "FAIL_UNSAFE_INITIAL")]
    sign=1 if request.value>0 else -1
    for n in range(1,int(units)+1):
        amount=F(n,100)
        event=Event(request.id,request.kind,sign*amount,request.leg_id)
        try:
            record=project(terms,basket,sources,event)
        except ValueError:
            result.append(Outcome(amount,"FAIL_CONTRACT"))
        else:
            result.append(Outcome(amount,"FULL" if n==units else "PARTIAL",record))
    return tuple(result)

def all_outcomes_safe(branches):
    if type(branches) is not tuple or not branches:
        raise ValueError("nonempty outcome domain required")
    return all(b.status in ("FULL","PARTIAL","REJECTED_UNCHANGED") for b in branches)
