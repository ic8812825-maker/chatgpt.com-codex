from ._ir_exact import rational


def outcome(main, hedge, adverse, favorable, *, fixed=400, rate=4):
    main, hedge, adverse, favorable, fixed, rate = map(
        rational, (main, hedge, adverse, favorable, fixed, rate),
    )
    if not 0 <= hedge <= main or min(adverse, favorable) <= 0 or min(fixed, rate) < 0:
        raise ValueError("invalid exposure or cost")
    net, gross = main - hedge, main + hedge
    cost = fixed + rate * gross
    return net, gross, cost, cost + net * adverse, net * favorable - cost
