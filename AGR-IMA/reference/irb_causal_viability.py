def kernel(safe, terminal, actions, successors, horizon, *, objective="active"):
    """Safe finite levels indexed by steps; selectors read current state only."""
    if type(horizon) is not int or horizon < 0 or objective not in (
        "active", "safe_finish", "possible", "guaranteed",
    ):
        raise ValueError("invalid viability problem")
    safe = frozenset(safe)
    terminal = frozenset(terminal) & safe
    absorbing = terminal if objective != "active" else frozenset()
    current = safe if objective in ("active", "safe_finish") else terminal
    yield current, {}
    for _ in range(horizon):
        winners = {}
        for state in safe - absorbing:
            for action in actions(state):
                outcomes = tuple(successors(state, action))
                if not outcomes or not set(outcomes) <= safe:
                    continue
                accepts = any if objective == "possible" else all
                if accepts(x in current for x in outcomes):
                    winners[state] = action
                    break
        current = absorbing | frozenset(winners)
        yield current, winners
