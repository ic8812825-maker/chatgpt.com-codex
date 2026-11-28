def greatest(safe, recovered, actions, successors):
    """Finite graph, active actions only; successful states are absorbing."""
    safe = frozenset(safe)
    terminal = frozenset(recovered) & safe
    viable = safe-terminal
    while True:
        selectors = {}
        for state in viable:
            for action in actions(state):
                outcomes = frozenset(successors(state, action))
                if outcomes and outcomes <= viable | terminal:
                    selectors[state] = action
                    break
        reduced = frozenset(selectors)
        if reduced == viable:
            return reduced, terminal, selectors
        viable = reduced
