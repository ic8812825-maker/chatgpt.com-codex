from .agf_independent_reference import exact


def allocations(budget, fractions):
    b = exact(budget)
    if b <= 0:
        raise ValueError("positive budget required")
    for fraction in fractions:
        f = exact(fraction)
        if not 0 < f < 1:
            raise ValueError("allocation must leave a positive tail")
        loss = f*b
        b -= loss
        yield loss, b


def loss_at(budget, n, family, ratio="0.5"):
    b, r = exact(budget), exact(ratio)
    if type(n) is not int or n < 0 or b <= 0 or not 0 < r < 1:
        raise ValueError("invalid schedule")
    if family == "geometric":
        return b*(1-r)*r**n
    if family == "telescoping":
        return b/((n+1)*(n+2))
    if family == "paired":
        return b*(1-r)*r**(n//2)*((2+r) if n%2 == 0 else (1+2*r))/(3*(1+r))
    raise ValueError("unrecognized schedule")
