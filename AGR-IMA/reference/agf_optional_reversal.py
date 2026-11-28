from .agf_independent_reference import exact


def side_changes(current, target):
    """Turnover lower bound for signed exposure, in matching lot units."""
    return abs(exact(target)-exact(current))


def permitted_options(current, keep, reduce, flip):
    return tuple(action for allowed, action in
                 ((keep, ("KEEP", current)), (reduce, ("REDUCE", 0)),
                  (flip, ("FLIP", -current))) if allowed)
