from .agf_independent_reference import exact


def route_cost(turnover, operations, duration, *, ticket=0, rate=0, carry=0):
    v, t, f, k, c = map(exact, (turnover, duration, ticket, rate, carry))
    if type(operations) is not int or min(v, t, f, k, c, operations) < 0:
        raise ValueError("invalid cost coordinates")
    return f*operations+k*v+c*t
