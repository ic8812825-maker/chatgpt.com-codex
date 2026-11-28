from .irb_discrete_geometry import exact


def recovery_paths(deficit, actions, horizon):
    """Yield (number of F, total favorable variation, event path) for finite paths."""
    if type(horizon) is not int or horizon < 0:
        raise ValueError("invalid horizon")
    initial = exact(deficit)

    def visit(u, depth, count, distance, path):
        if u <= 0:
            yield count, distance, path
        elif depth:
            for branch, change, variation in actions(u):
                change, variation = exact(change), exact(variation)
                if branch not in ("A", "F") or variation < 0:
                    raise ValueError("invalid path action")
                yield from visit(u+change, depth-1, count+(branch=="F"),
                                 distance+(variation if branch=="F" else 0), (*path, branch))
    return visit(initial, horizon, 0, 0, ())
