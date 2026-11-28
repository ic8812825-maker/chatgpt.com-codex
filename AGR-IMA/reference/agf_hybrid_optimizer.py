from dataclasses import dataclass

from .agf_cost_models import route_cost
from .agf_independent_reference import exact


@dataclass(frozen=True)
class Result:
    score: tuple
    action: tuple


def chart(actions, *, deficit, budget, dd_headroom, point_value, be_limit=600,
          ticket=0, rate=0, carry=0, check_route=lambda action: True):
    """Finite candidate benchmark with cost and reachability supplied by the model.

    Action: (buy, sell, A, F, turnover, operations, duration, worst_error, horizon).
    Requires simultaneous nominal PnL and a certified operational route summary.
    """
    u, b, dd, v, bound = map(exact, (deficit,budget,dd_headroom,point_value,be_limit))
    if u <= 0 or min(b, dd) < 0 or min(v,bound) <= 0:
        return ()
    result = []
    for action in actions:
        buy,sell,a,f,t,ops,duration,error,horizon = action
        buy,sell,a,f,t,error = map(exact, (buy,sell,a,f,t,error))
        q = v*abs(buy-sell)
        if (min(buy,sell,t,error) < 0 or min(a,f,q) <= 0
                or type(horizon) is not int or horizon < 0 or not check_route(action)):
            continue
        c = route_cost(t,ops,duration,ticket=ticket,rate=rate,carry=carry)
        loss, gain = c+q*a, q*f-c
        worst = loss+error
        slack = bound-(u+worst)/q
        if worst > min(b,dd) or slack <= 0 or gain < u:
            continue
        score = (worst, loss, u+worst, f, -slack, t, c, buy+sell, -horizon, error)
        result.append(Result(score, tuple(action)))
    return tuple(r for r in result if not any(
        other.score != r.score and all(a <= b for a,b in zip(other.score,r.score))
        for other in result
    ))
