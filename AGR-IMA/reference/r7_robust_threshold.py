from math import ceil, floor

from .r7_outcome_kernel import exact


def minimum_exposure(u, tick, a_cost, f_net, extra, bound, risk, maximum, prior=None):
    u,step,a,f,e,B,b,Q = map(exact,(u,tick,a_cost,f_net,extra,bound,risk,maximum))
    if min(u,step,a,f,Q) <= 0 or e < 0 or b < 0:
        raise ValueError("invalid robust problem")
    if B <= a:
        return None
    q = step*max(1,ceil((u+e)/(f*step)),floor((u+e)/((B-a)*step))+1)
    loss, gain = q*a+e, q*f-e
    if q > Q or loss > b or (prior is not None and loss >= exact(prior)):
        return None
    return q,loss,gain
