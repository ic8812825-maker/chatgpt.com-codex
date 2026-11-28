from dataclasses import dataclass

from .errors import ContractError
from .exact_units import exact
from .lot_space import LotPair
from .price_geometry import Model, Outcome, fixed_outcome


@dataclass(frozen=True)
class NominalResult:
    outcome: Outcome
    gross_pnl: int
    cost: int
    deficit: object

    @property
    def wealth_delta(self):
        return self.gross_pnl - self.cost


def nominal_transition(deficit, pair, outcome, *, model, anchor=None, direction=None):
    if not isinstance(pair, LotPair) or not isinstance(outcome, Outcome):
        raise ContractError("valid pair and outcome required")
    if model is Model.FIXED:
        if fixed_outcome(anchor, direction) is not outcome:
            raise ContractError("outcome is unreachable from the fixed orientation")
    elif model is not Model.ABSTRACT_AF:
        raise ContractError("unsupported nominal model")
    gross = (-300 if outcome is Outcome.A else 300) * pair.net
    cost = pair.nominal_cost
    return NominalResult(outcome, gross, cost, exact(deficit) + cost - gross)
