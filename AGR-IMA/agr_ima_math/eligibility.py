from dataclasses import dataclass, replace
from enum import Enum

from .be_model import modeled_marks, nominal_be
from .capital_state import CapitalState
from .cost_model import CostMode
from .drawdown import affine_segments, stress_passes
from .errors import ContractError
from .exact_units import Direction, exact, nonnegative
from .lot_space import LotPair
from .phase_transition import Phase
from .price_geometry import Model, Outcome, reachable_outcomes


class Status(Enum):
    ELIGIBLE = "ELIGIBLE"
    INELIGIBLE = "INELIGIBLE"
    INVALID_STATE = "INVALID_STATE"
    UNSUPPORTED_MODEL = "UNSUPPORTED_MODEL"
    INSUFFICIENT_INFORMATION = "INSUFFICIENT_INFORMATION"


class StressPolicy(Enum):
    REACHABLE_ONLY = "REACHABLE_ONLY"
    EXPLICIT_HYPOTHETICAL_STRESS = "EXPLICIT_HYPOTHETICAL_STRESS"
    LEGACY_COMBINED_STRESS = "LEGACY_COMBINED_STRESS"


class Scenario(Enum):
    OPEN = 0
    A = -300
    F = 300


@dataclass(frozen=True)
class Decision:
    status: Status
    reason: str
    model: Model | None = None
    reachable_outcomes: tuple = ()
    be_test_outcomes: tuple = ()
    capital_stress_outcomes: tuple = ()
    drawdown_stress_outcomes: tuple = ()
    failed_scenario: Scenario | None = None


def _scenarios(policy, reachable, be, extras):
    if not isinstance(policy, StressPolicy):
        raise ContractError("invalid stress policy")
    extras = tuple(extras)
    if any(not isinstance(item, Outcome) for item in extras):
        raise ContractError("hypothetical scenarios must be explicit A/F outcomes")
    if extras and policy is not StressPolicy.EXPLICIT_HYPOTHETICAL_STRESS:
        raise ContractError("hypothetical scenarios require explicit stress policy")
    if policy is StressPolicy.LEGACY_COMBINED_STRESS:
        additional = be
    else:
        additional = tuple(Scenario[item.name] for item in extras)
    return tuple(dict.fromkeys((*reachable, *additional)))


def assess(state, pair, be_mode, *, deficit_cap, drawdown_cap, step=None,
           capital_policy=StressPolicy.LEGACY_COMBINED_STRESS,
           drawdown_policy=StressPolicy.LEGACY_COMBINED_STRESS,
           capital_hypothetical=(), drawdown_hypothetical=()):
    """Prospective nominal entry. Monetary policies are independent of BE and geometry."""
    if not isinstance(state, CapitalState):
        return Decision(Status.INVALID_STATE, "capital state required")
    decision = Decision(Status.ELIGIBLE, "all specified one-step checks passed", state.model)

    def reject(status, reason, scenario=None):
        return replace(decision, status=status, reason=reason, failed_scenario=scenario)

    if state.model not in (Model.FIXED, Model.ABSTRACT_AF):
        return reject(Status.UNSUPPORTED_MODEL, "no transition model for candidate")
    if state.phase is not Phase.FLAT_CONFIRMED:
        return reject(Status.INELIGIBLE, "confirmed flat phase required")
    if not isinstance(pair, LotPair):
        return reject(Status.INELIGIBLE, "pair outside the normative lot space")
    if state.reversal.mode is not CostMode.NOMINAL_ROUND_TRIP:
        return reject(Status.INSUFFICIENT_INFORMATION, "event cost and price bounds required")

    ledger = state.ledger
    try:
        if deficit_cap is not None:
            deficit_cap = exact(deficit_cap, "deficit cap")
        if drawdown_cap is not None:
            drawdown_cap = nonnegative(drawdown_cap, "drawdown cap")
        actual = reachable_outcomes(state.model, state.anchor, Direction(-state.reversal.old_direction))
        if state.model is Model.FIXED and ledger.mark != state.anchor:
            return reject(Status.INSUFFICIENT_INFORMATION, "nominal entry requires the current anchor")
        be = tuple(Scenario(x) for x in modeled_marks(be_mode))
        reachable = tuple(Scenario[x.name] for x in actual)
        capital = _scenarios(capital_policy, reachable, be, capital_hypothetical)
        drawdown = _scenarios(drawdown_policy, reachable, be, drawdown_hypothetical)
        decision = replace(
            decision, reachable_outcomes=actual, be_test_outcomes=be,
            capital_stress_outcomes=capital, drawdown_stress_outcomes=drawdown,
        )
        results = nominal_be(ledger.deficit, pair, be_mode, step=step)
    except (ContractError, TypeError) as exc:
        return reject(Status.INVALID_STATE, str(exc))

    for scenario, (own, aggregate) in zip(be, results):
        if not own.below():
            return reject(Status.INELIGIBLE, "strict own break-even bound", scenario)
        if not aggregate.below():
            return reject(Status.INELIGIBLE, "strict aggregate break-even bound", scenario)

    opened = ledger.wealth - pair.nominal_cost
    if ledger.reserve > max(0, ledger.balance - pair.nominal_cost):
        return reject(Status.INELIGIBLE, "reserve must remain covered", Scenario.OPEN)
    if deficit_cap is not None:
        for scenario in capital:
            finished = opened + pair.net * scenario.value
            if ledger.base - min(ledger.wealth, opened, finished) > deficit_cap:
                return reject(Status.INELIGIBLE, "deficit cap across nominal segment", scenario)
    if drawdown_cap is not None:
        for scenario in drawdown:
            finished = opened + pair.net * scenario.value
            if not stress_passes(affine_segments(ledger, (opened, finished)), drawdown_cap):
                return reject(Status.INELIGIBLE, "drawdown cap across nominal segment", scenario)
    return decision
