from fractions import Fraction


def account(start, base, closed, live, mark, cash, estimates, prior_peak, reserve=0):
    """Legs use signed hundredths of a lot. Money is in cents."""
    proceeds = sum(size * Fraction(fill) for size, _, fill in closed)
    acquisition = sum(size * Fraction(entry) for size, entry, _ in closed)
    realized = proceeds - acquisition
    floating = sum(size * (Fraction(mark) - Fraction(entry)) for size, entry in live)
    balance = Fraction(start) + realized - sum(cash)
    equity = balance + floating
    wealth = equity - sum(estimates)
    peak = max(prior_peak, wealth)
    return balance, equity, wealth, base - wealth, peak, peak - wealth, balance - reserve
