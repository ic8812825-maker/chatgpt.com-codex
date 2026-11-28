from fractions import Fraction


def exact(value):
    if type(value) not in (int, str, Fraction):
        raise TypeError("exact integer, decimal string or Fraction required")
    return Fraction(value)


def cbe(deficit, budget, ratio, share, target):
    u, b, r, a, f = map(exact, (deficit, budget, ratio, share, target))
    if u < 0 or min(b, f) <= 0 or not 0 < r < 1 or not 0 <= a < 1:
        raise ValueError("invalid envelope")
    loss = (1-r)*b
    cost = a*loss
    q = (u+cost)/f
    if not q:
        raise ValueError("zero exposure")
    adverse = (loss-cost)/q
    return q, loss, cost, adverse, f, (u+loss)/q
