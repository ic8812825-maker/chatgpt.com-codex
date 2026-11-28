from dataclasses import dataclass
from enum import Enum

from .be_model import modeled_marks, nominal_be
from .capital_state import CapitalState
from .cost_model import CostMode
from .drawdown import affine_segments, stress_passes
from .errors import ContractError
from .exact_units import Direction, exact, nonnegative
from .lot_space import LotPair
from .phase_transition import Phase
from .price_geometry import Model, Outcome, fixed_outcome


class Status(Enum):
    ELIGIBLE = "ELIGIBLE"
    INELIGIBLE = "INELIGIBLE"
    INVALID_STATE = "INVALID_STATE"
    UNSUPPORTED_MODEL = "UNSUPPORTED_MODEL"
    INSUFFICIENT_INFORMATION = "INSUFFICIENT_INFORMATION"


@dataclass(frozen=True)
class Decision:
    status: Status
    reason: str


def assess(state, pair, be_mode, *, deficit_cap, drawdown_cap, step=None):
    """Prospective nominal entry from a confirmed flat state; caps may be None."""
    if not isinstance(state, CapitalState):
        return Decision(Status.INVALID_STATE, "capital state required")
    if state.model not in (Model.FIXED, Model.ABSTRACT_AF):
        return Decision(Status.UNSUPPORTED_MODEL, "no transition model for candidate")
    if state.phase is not Phase.FLAT_CONFIRMED:
        return Decision(Status.INELIGIBLE, "confirmed flat phase required")
    if not isinstance(pair, LotPair):
        return Decision(Status.INELIGIBLE, "pair outside the normative lot space")
    if state.reversal.mode is not CostMode.NOMINAL_ROUND_TRIP:
        return Decision(Status.INSUFFICIENT_INFORMATION, "event cost and price bounds required")
    ledger = state.ledger
    try:
        if deficit_cap is not None:
            deficit_cap = exact(deficit_cap, "deficit cap")
        if drawdown_cap is not None:
            drawdown_cap = nonnegative(drawdown_cap, "drawdown cap")
        ends = (-300, 300)
        if state.model is Model.FIXED:
            direction = Direction(-state.reversal.old_direction)
            outcome = fixed_outcome(state.anchor, direction)
            if ledger.mark != state.anchor:
                return Decision(Status.INSUFFICIENT_INFORMATION, "nominal entry requires the current anchor")
            ends = (-300,) if outcome is Outcome.A else (300,)
        ends = tuple(dict.fromkeys((*ends, *modeled_marks(be_mode))))
        results = nominal_be(ledger.deficit, pair, be_mode, step=step)
    except ContractError as exc:
        return Decision(Status.INVALID_STATE, str(exc))

    if any(not own.below() for own, _ in results):
        return Decision(Status.INELIGIBLE, "strict own break-even bound")
    if any(not aggregate.below() for _, aggregate in results):
        return Decision(Status.INELIGIBLE, "strict aggregate break-even bound")

    opened = ledger.wealth - pair.nominal_cost
    if ledger.reserve > max(0, ledger.balance - pair.nominal_cost):
        return Decision(Status.INELIGIBLE, "reserve must remain covered after recognition")
    for end in ends:
        finished = opened + pair.net * end
        if deficit_cap is not None and ledger.base - min(ledger.wealth, opened, finished) > deficit_cap:
            return Decision(Status.INELIGIBLE, "deficit cap across the nominal segment")
        if drawdown_cap is not None:
            path = affine_segments(ledger, (opened, finished))
            if not stress_passes(path, drawdown_cap):
                return Decision(Status.INELIGIBLE, "drawdown cap across the nominal segment")
    return Decision(Status.ELIGIBLE, "all specified one-step checks passed")
