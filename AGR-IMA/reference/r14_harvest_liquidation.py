"""Conditional repeated harvest to actual flat; cents and lot units."""
def plan(a):
    if type(a) is not int or not 5<=a<=118:
        raise ValueError("excursion")
    gain=16*(a-4)
    target=21343
    k=(target+gain-1)//gain
    return (a,gain,k,k*gain-target,2*a*k)

def optimum():
    rows=tuple(plan(a) for a in range(5,119))
    return min(rows,key=lambda z:(z[2],z[4])),min(rows,key=lambda z:(z[4],z[2]))

def variable_minimum():
    # For k cycles total excursion S must satisfy 16(S-4k)>=21343.
    k=(21343+1824-1)//1824
    s=(21343+15)//16+4*k
    return k,s,2*s,16*(s-4*k)-21343
