"""R13-02: exact conditional full-adverse BE envelope, without a broker simulator.

This checks one fixed two-leg basket under a constant point value, unchanged
liquidation estimate, no intervening fills, and a 300-point adverse price move.
It is NOT an execution-path certificate or universal recovery guarantee.
"""
from dataclasses import dataclass
from fractions import Fraction as F

from .r9_ledger import exact
from .r9_phase_certificate import Limits
from .r10_replay import Checkpoint
from .r12_phase import pair


@dataclass(frozen=True)
class SegmentBE:
    status: str
    opening_be: F
    worst_be: F
    closing_deficit: F
    adverse_reachable: bool

    def __post_init__(self):
        if self.status not in (
            "CONDITIONAL_FULL_ADVERSE_BE_PASS",
            "FULL_ADVERSE_BE_REJECTED",
            "FIXED_ADVERSE_OUTCOME_UNREACHABLE",
        ):
            raise ValueError("invalid segment status")
        exact(self.opening_be, self.worst_be, self.closing_deficit)
        if type(self.adverse_reachable) is not bool:
            raise TypeError("reachable flag required")


def audit_fixed_adverse_segment(state, limits):
    """Check the MODEL-FIXED adverse direction over exactly 300 points.

    BUY main at upper anchor 300 can fall to 0; SELL main at lower anchor 0
    can rise to 300. At the other anchor the adverse move is geometrically
    unreachable in this model. The implied hypothetical worst BE is reported
    there too, but is not a reachable-path claim.
    """
    if type(state) is not Checkpoint or type(limits) is not Limits:
        raise TypeError("checkpoint and limits required")
    main, hedge = pair(state)  # Enforce two normative lots, not arbitrary net.
    ledger = state.ledger
    if ledger.mark not in (0, 300):
        raise ValueError("MODEL-FIXED mark must equal anchor 0 or 300")
    q = abs(main.lots) - abs(hedge.lots)
    assert q > 0
    shift = F(300) * ledger.point_value * q
    closing_deficit = ledger.deficit + shift
    worst_be = max(F(0), closing_deficit) / (ledger.point_value * q)
    opening_be = ledger.static_be
    if opening_be is None:
        raise ValueError("normative pair must have nonzero exposure")
    reachable = (main.lots > 0 and ledger.mark == 300) or (
        main.lots < 0 and ledger.mark == 0)
    if not reachable:
        status = "FIXED_ADVERSE_OUTCOME_UNREACHABLE"
    elif worst_be >= limits.be:
        status = "FULL_ADVERSE_BE_REJECTED"
    else:
        status = "CONDITIONAL_FULL_ADVERSE_BE_PASS"
    return SegmentBE(status, opening_be, worst_be, closing_deficit, reachable)


def universal_pair_impossibility(deficit, point_value, *, be_limit=600,
                                 adverse_points=300):
    """Sufficient impossibility bound for normative M <= 1.50, H >= 0.50.

    Therefore q = M-H <= 1.00. If U >= (BE_limit - adverse_points)
    * point_value * 1.00, no allowable pair can meet strict full-segment BE.
    This is only a sufficient impossibility test; a smaller deficit does not
    imply feasibility. No extra financing, price-dependent costs or net changes.
    """
    exact(deficit, point_value, be_limit, adverse_points)
    if point_value <= 0 or adverse_points < 0 or be_limit <= adverse_points:
        raise ValueError("invalid full-adverse bound")
    threshold = (be_limit - adverse_points) * point_value
    return ("IMPOSSIBLE_FOR_ALL_NORMATIVE_PAIRS" if deficit >= threshold
            else "NOT_PROVEN_IMPOSSIBLE"), threshold
