"""Bounded exact search of maximal-overlay-per-reduction policies."""
from .r14_joint_neutral_reduction import frontier

def search(q,buy_entry,sell_entry,u,reserve,dd,cap,limit,*,horizon=10,max_edges=2000000,max_states=100000,a=100,b=10,c=2,k=6):
    if any(type(x) is not int for x in (horizon,max_edges,max_states)) or not (0<=horizon<=100 and 1<=max_edges<=2000000 and 1<=max_states<=100000): raise ValueError("bounds")
    # Validate initial domain even at zero horizon.
    frontier(q,buy_entry,sell_entry,u,reserve,dd,cap,limit,a=a,b=b,c=c,k=k)
    states={(q,u,reserve,dd):()}
    edges=0
    def terminal(s):
        q,u,r,d=s
        return u+2*c*q<=0 and d+2*c*q<=limit
    def best(states):
        return min(states.items(),key=lambda item:(item[0][1]+2*c*item[0][0],len(item[1]),item[0],item[1]),default=None)
    history=[(0,len(states),best(states))]
    for i in range(1,horizon+1):
        nxt={}
        for s,path in states.items():
            q,u,r,d=s
            if terminal(s):
                nxt.setdefault(s,path)
                continue
            # Charge a conservative bound for inner lot enumeration.
            edges+=q*cap
            if edges>max_edges:
                return "RESOURCE_BOUND",tuple(history)
            for score,neg_z,h,U,R,gross,bound,D in frontier(q,buy_entry,sell_entry,u,r,d,cap,limit,a=a,b=b,c=c,k=k):
                z=-neg_z
                drift=score+2*c*z
                state=(q-z,U-drift,R+drift,D)
                candidate=path+((z,h),)
                if state not in nxt or candidate<nxt[state]: nxt[state]=candidate
                if len(nxt)>max_states: return "RESOURCE_BOUND",tuple(history)
        if not nxt: return "NO_CONTINUATION",tuple(history)
        states=nxt
        history.append((i,len(states),best(states)))
    return "COMPLETE_RESTRICTED",tuple(history)
