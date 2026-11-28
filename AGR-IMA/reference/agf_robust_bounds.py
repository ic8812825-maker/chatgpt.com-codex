from .agf_independent_reference import exact


def bounds(loss, gain, net, adverse_gap, favorable_shortfall, add_a, add_f):
    l,g,q,ea,ef,ca,cf = map(exact, (loss,gain,net,adverse_gap,favorable_shortfall,add_a,add_f))
    if min(l,q,ea,ef,ca,cf) < 0:
        raise ValueError("negative error bound")
    return l+q*ea+ca, g-q*ef-cf


def admissible(worst_a, guaranteed_f, *, u, risk, dd, prev_lower, net, be=600):
    l,g,u,b,d,q,cap = map(exact, (worst_a,guaranteed_f,u,risk,dd,net,be))
    return (q > 0 and l <= min(b,d) and (max(0,u)+l) < cap*q and g >= u
            and (prev_lower is None or l < exact(prev_lower)))
