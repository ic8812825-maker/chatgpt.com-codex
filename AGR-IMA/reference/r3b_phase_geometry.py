from fractions import Fraction


def pnl(intervals, fills=(), cash=(), pending_change=0):
    market = sum(size * (Fraction(end) - Fraction(start)) for size, start, end in intervals)
    execution = sum(size * (Fraction(fill) - Fraction(mark)) * side
                    for size, mark, fill, side in fills)
    equity = market + execution - sum(cash)
    return equity, equity - pending_change
