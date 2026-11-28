from .agf_independent_reference import exact


def routes(initial, state, next_edges, depth):
    if type(depth) is not int or depth < 0:
        raise ValueError("invalid horizon")

    def visit(current, u, left, count, variation):
        if u <= 0:
            yield count, variation
        elif left:
            for new, branch, change, move in next_edges(current, u):
                move = exact(move)
                if branch not in ("A","F") or move < 0:
                    raise ValueError("invalid edge")
                yield from visit(new,u+exact(change),left-1,
                                 count+(branch=="F"),variation+(move if branch=="F" else 0))
    return visit(state,exact(initial),depth,0,0)
