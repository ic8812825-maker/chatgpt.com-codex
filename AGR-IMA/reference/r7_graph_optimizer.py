from dataclasses import dataclass

from .r7_outcome_kernel import exact


@dataclass(frozen=True)
class Edge:
    state: object
    loss: object
    turnover: object
    cost: object
    break_even: object


def skyline(rows):
    scored = tuple(dict.fromkeys(rows))
    return tuple(row for row in scored if not any(
        other != row and all(a <= b for a,b in zip(other,row)) for other in scored
    ))


def policy_frontier(safe, terminals, graph, root, horizon, *, finish=False, limit=100000):
    """Optimal finite causal Pareto vectors: peak loss, total loss, turnover, cost, peak BE.

    Robust scores use componentwise worst outcomes, possibly on distinct paths.
    The graph supplies every reachable outcome and local metric.
    """
    if type(horizon) is not int or horizon < 0 or type(limit) is not int or limit < 1:
        raise ValueError("invalid horizon or resource limit")
    safe = frozenset(safe)
    terminal = safe & frozenset(terminals)
    zero = (0,0,0,0,0)
    if root not in safe:
        return "NO_VALID_ACTION", ()
    levels = {s:(zero,) for s in (terminal if finish else safe)}
    work = 0
    for _ in range(horizon):
        update = {s:(zero,) for s in terminal}
        for s in safe-terminal:
            scores = []
            for outcomes in graph.get(s,{}).values():
                edges = tuple(outcomes)
                if not edges or any(not levels.get(e.state) for e in edges):
                    continue
                partial = (zero,)
                for edge in edges:
                    l,t,c,be = map(exact,(edge.loss,edge.turnover,edge.cost,edge.break_even))
                    if min(l,t,c,be)<0:
                        raise ValueError("invalid edge metrics")
                    nxt = []
                    for old in partial:
                        for child in levels[edge.state]:
                            work += 1
                            if work > limit:
                                return "BLOCKED_RESOURCE", ()
                            score = (max(l,child[0]),l+child[1],t+child[2],c+child[3],max(be,child[4]))
                            nxt.append(tuple(max(a,b) for a,b in zip(old,score)))
                    partial = skyline(nxt)
                scores.extend(partial)
            if scores:
                update[s] = skyline(scores)
        levels = update
    frontier = levels.get(root,())
    return ("EXACT_FINITE_GRID",frontier) if frontier else ("NO_VALID_ACTION",())
