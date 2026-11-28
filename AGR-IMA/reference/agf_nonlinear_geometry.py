from .agf_independent_reference import exact


def zone_integral(start, end, gate, low, high):
    a, b, g, lo, hi = map(exact, (start,end,gate,low,high))
    if min(lo,hi) < 0:
        raise ValueError("negative exposure magnitude")
    def primitive(x):
        return lo*x+(hi-lo)*max(0,x-g)
    return primitive(b)-primitive(a)
