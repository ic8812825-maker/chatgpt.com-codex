from .irb_discrete_geometry import exact


def trajectory(base, balance, floating, pending, peak, events):
    """Events: (net, delta mark, realized transfer, fill, cash cost, delta k)."""
    base, balance, floating, pending, peak = map(exact, (base,balance,floating,pending,peak))
    if pending < 0 or peak < balance+floating-pending:
        raise ValueError("invalid initial ledger")
    for net, dp, realized, fill, cost, dk in events:
        net, dp, realized, fill, cost, dk = map(exact, (net,dp,realized,fill,cost,dk))
        if cost < 0 or pending+dk < 0:
            raise ValueError("invalid costs")
        balance += realized-cost
        floating += net*dp+fill-realized
        equity = balance+floating
        pending += dk
        wealth = equity-pending
        peak = max(peak,wealth)
        yield balance, floating, equity, wealth, base-wealth, peak-wealth
