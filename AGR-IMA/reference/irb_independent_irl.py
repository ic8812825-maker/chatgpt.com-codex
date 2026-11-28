from fractions import Fraction


def certificate(deficit, budget, net, ratio, share, n):
    if type(n) is not int or n < 0:
        raise ValueError("nonnegative integer index required")
    u, b, q, r, a = map(Fraction, (deficit, budget, net, ratio, share))
    if u < 0 or b <= 0 or q <= 0 or not 0 < r < 1 or not 0 < a < 1:
        raise ValueError("outside IR-L envelope")
    tail = b*r**n
    current = u+b-tail
    loss = (1-r)*tail
    cost = a*loss
    return current, tail, loss, cost, (loss-cost)/q, (current+cost)/q
