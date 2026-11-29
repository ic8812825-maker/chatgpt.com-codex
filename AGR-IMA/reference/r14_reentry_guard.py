"""Sufficient reentry guard, integer cents and .01 lots, v=1."""
def choose(x, last_trigger, profit, reserve, drawdown, peak_cap, *, loss=416,b=10,c=2,cap=150,step=1):
    vals=(x,last_trigger,profit,reserve,drawdown,peak_cap,loss,b,c,cap,step)
    if any(type(v) is not int for v in vals) or not (0<=last_trigger<300 and b<=x<300 and 1<=b<300 and 0<=c<150 and 1<=cap<=500 and step>=1 and min(reserve,drawdown,peak_cap)>=0 and loss>=300+2*c):
        raise ValueError("domain")
    base=300+2*c
    # HOLD certificate includes remaining baseline adverse move and future peak.
    if (base-profit>loss or 300+c-profit>599 or reserve+profit<base
        or drawdown+x+base>peak_cap or 600+2*c>peak_cap):
        return ("UNSAFE_HOLD",0)
    if x<last_trigger+step: return ("HOLD",0)
    h=min(cap-1,(loss-base+profit)//(b+2*c),
          (299-c+profit)//(b+2*c),(reserve+profit-base)//(b+2*c),
          (peak_cap-drawdown-x-base)//(b+2*c),
          (peak_cap-600-2*c)//(b+c))
    return ("ENTER",h) if h>0 else ("HOLD",0)

def settle(profit,h,displacement,c=2):
    if any(type(v) is not int for v in (profit,h,displacement,c)) or h<0 or c<0: raise ValueError("domain")
    return profit+h*(displacement-2*c)

def group_peak_bound(epoch_peak,k,loss):
    if any(type(v) is not int for v in (epoch_peak,k,loss)) or min(epoch_peak,k,loss)<0: raise ValueError("domain")
    return 2*epoch_peak+k*loss
