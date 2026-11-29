"""Exact endpoint bounds for neutral waiting and reactivation."""
from fractions import Fraction as F
from .r9_ledger import exact

def neutral_deficit(deficit, costs):
    if type(costs) is not tuple or len(costs)>100000:
        raise ValueError("bounded costs")
    exact(deficit,*costs)
    if any(c<0 for c in costs):
        raise ValueError("nonnegative effective costs")
    return deficit+sum(costs)

def minimum_exit_net(deficit, distance, *, point_value=1, cost_per_lot=0, fixed_cost=0, limit=600):
    """Minimum positive .01 grid net for strict BE over fixed adverse segment.
    Assumes same-mark exit, effective costs fixed + proportional to new net.
    None means no finite feasible net under this cost model.
    """
    exact(deficit,distance,point_value,cost_per_lot,fixed_cost,limit)
    if distance<0 or point_value<=0 or min(cost_per_lot,fixed_cost)<0 or limit<=0:
        raise ValueError("domain")
    a=point_value*(limit-distance)-cost_per_lot
    u=deficit+fixed_cost
    step=F(1,100)
    if a<=0:
        return step if u<a*step else None
    return max(step,step*(int(F(u)/(a*step)//1)+1))

def feasible_exit(deficit,net,distance,*,point_value=1,cost_per_lot=0,fixed_cost=0,limit=600):
    exact(deficit,net,distance,point_value,cost_per_lot,fixed_cost,limit)
    if net<=0 or (F(net)*100).denominator!=1 or distance<0 or point_value<=0 or min(cost_per_lot,fixed_cost)<0 or limit<=0:
        raise ValueError("domain")
    return deficit+fixed_cost+net*cost_per_lot < point_value*net*(limit-distance)
