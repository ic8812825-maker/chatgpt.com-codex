"""Restricted deterministic fixed-mark route oracle; research only."""
from fractions import Fraction
from heapq import heappush, heappop

def minimum_cost_route(start, target, *, gross_cap, max_fill, deficit,
                       be_cap, unit_value, per_unit, ticket):
    """Integer side units; exact rational money; strict BE at every node.
    Returns (cost, path) or None. No partial-fill or margin certificate.
    """
    for x in (*start, *target, gross_cap, max_fill):
        if type(x) is not int or x < 0:
            raise ValueError("nonnegative integer units required")
    if len(start) != 2 or len(target) != 2 or max_fill == 0:
        raise ValueError("invalid geometry")
    vals = (deficit, be_cap, unit_value, per_unit, ticket)
    if any(not isinstance(x, (int, Fraction)) or isinstance(x, bool) for x in vals):
        raise TypeError("exact rational inputs required")
    if deficit <= 0 or be_cap <= 0 or unit_value <= 0 or min(per_unit, ticket) < 0:
        raise ValueError("invalid monetary parameters")
    start, target = tuple(start), tuple(target)
    def safe(node, cost):
        b, s = node
        return b >= 0 and s >= 0 and b+s <= gross_cap and deficit+cost < be_cap*unit_value*abs(b-s)
    if not safe(start, 0) or not safe(target, 0):
        return None
    best = {start: Fraction(0)}
    parent = {}
    queue = [(Fraction(0), start)]
    while queue:
        cost, node = heappop(queue)
        if cost != best[node]:
            continue
        if node == target:
            path = [node]
            while path[-1] != start:
                path.append(parent[path[-1]])
            return cost, tuple(reversed(path))
        for side in (0, 1):
            for d in range(-min(max_fill, node[side]), min(max_fill, gross_cap-sum(node))+1):
                if d == 0:
                    continue
                nxt = list(node)
                nxt[side] += d
                nxt = tuple(nxt)
                c = cost + ticket + per_unit*abs(d)
                if safe(nxt, c) and (nxt not in best or c < best[nxt]):
                    best[nxt] = c
                    parent[nxt] = node
                    heappush(queue, (c, nxt))
    return None
