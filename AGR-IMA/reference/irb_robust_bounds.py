from .irb_discrete_geometry import exact, strict_be


def loss_interval(plan, net, adverse_slip, added_cost, phase, cash_rounding=0):
    plan, net, adverse_slip, added_cost, phase, cash_rounding = map(
        exact, (plan,net,adverse_slip,added_cost,phase,cash_rounding),
    )
    if min(plan,net,adverse_slip,added_cost,phase,cash_rounding) < 0:
        raise ValueError("nonnegative stress bounds required")
    return plan, plan+net*adverse_slip+added_cost+phase+cash_rounding


def robust(plan, net, u, budget, dd_headroom, previous_lower, tick, errors, *, strict=False):
    lo, hi = loss_interval(plan, net, *errors)
    net, u, budget, dd_headroom = map(exact, (net,u,budget,dd_headroom))
    if net <= 0:
        return False
    return (hi <= min(budget, dd_headroom)
            and strict_be((max(0,u)+hi)/net, tick)
            and (previous_lower is None or (hi < exact(previous_lower) if strict
                                            else hi <= exact(previous_lower))))
