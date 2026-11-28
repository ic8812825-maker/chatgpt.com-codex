from fractions import Fraction


def strict_horizon(u, budget, tariff, f_cap, be, exposure_cap, n):
    values = (u, budget, tariff, f_cap, be, exposure_cap)
    if any(type(x) not in (int,Fraction) for x in values) or type(n) is not int or n < 1:
        raise ValueError("exact inputs and positive horizon required")
    u, b, d, f, B, q = map(Fraction, values)
    if u <= 0 or b < 0 or d < 0 or q <= 0:
        raise ValueError("invalid positive-deficit problem")
    if min(f,B) <= d:
        return None
    gamma = max(d/(f-d), d/(B-d))
    slack = 1-(n-1)*gamma
    if slack <= 0:
        return None
    t = gamma*u/slack
    cash_cap, price_cap = B*q, (f-d)*q
    f_ok = u <= price_cap if n == 1 else u+(n-1)*t < price_cap
    if b > n*t and u+n*t < cash_cap and f_ok:
        return n*t
    return None
