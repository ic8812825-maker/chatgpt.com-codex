"""Finite abstract causal reachability certificate; not a complete market graph."""
from dataclasses import dataclass

@dataclass(frozen=True)
class Node:
    id: str
    safe: bool
    reversed: bool

@dataclass(frozen=True)
class Action:
    source: str
    id: str
    outcomes: tuple

def certify(nodes, actions, horizon, *, max_nodes=10000, max_edges=100000):
    """Controller chooses action, environment chooses outcome. All outcomes required.
    Safety and reversal labels and outcome completeness are external assumptions.
    Terminal reversal is absorbing for this reachability objective only.
    """
    if type(nodes) is not tuple or type(actions) is not tuple or type(horizon) is not int or not 0<=horizon<=1000:
        raise ValueError("bounded immutable graph required")
    if not 1<=len(nodes)<=max_nodes or len(actions)>max_edges:
        raise ValueError("resource bound")
    if any(type(n) is not Node or type(n.id) is not str or not n.id or type(n.safe) is not bool or type(n.reversed) is not bool for n in nodes):
        raise ValueError("invalid node")
    by_id={n.id:n for n in nodes}
    if len(by_id)!=len(nodes):
        raise ValueError("duplicate node")
    grouped={n.id:[] for n in nodes}
    seen=set()
    edges=0
    for a in actions:
        if type(a) is not Action or a.source not in by_id or type(a.id) is not str or not a.id or type(a.outcomes) is not tuple or not a.outcomes:
            raise ValueError("invalid action")
        edges+=len(a.outcomes)
        if edges>max_edges or (a.source,a.id) in seen or any(x not in by_id for x in a.outcomes):
            raise ValueError("invalid edge or bound")
        seen.add((a.source,a.id))
        grouped[a.source].append(a)
    winning={n.id for n in nodes if n.safe and n.reversed}
    levels=[frozenset(winning)]
    policy=[]
    for h in range(1,horizon+1):
        new=set(winning)
        for n in nodes:
            if not n.safe or n.id in winning:
                continue
            choices=[a.id for a in grouped[n.id] if all(x in winning for x in a.outcomes)]
            if choices:
                new.add(n.id)
                policy.append((h,n.id,min(choices)))
        levels.append(frozenset(new))
        winning=new
    return tuple(levels),tuple(policy)

def refusal_graph(max_refusals):
    """Toy safe execution with one successful fill or bounded consecutive refusals.
    None means unbounded refusals. No prices, funding or partial quantities modeled.
    """
    if max_refusals is None:
        return (Node("pending",True,False),Node("done",True,True)),(Action("pending","request",("pending","done")),)
    if type(max_refusals) is not int or not 0<=max_refusals<=999:
        raise ValueError("refusal bound")
    nodes=tuple(Node(str(i),True,False) for i in range(max_refusals+1))+(Node("done",True,True),)
    actions=tuple(Action(str(i),"request",("done",str(i-1)) if i else ("done",)) for i in range(max_refusals+1))
    return nodes,actions
