"""Exact integer benchmark: cents, hundredths lots, unit point value."""
def audit(u,q,width,n,*,c=2):
    if any(type(x) is not int for x in (u,q,width,n,c)) or not (u>=0 and q>0 and 1<=width<300 and n>=0 and c>=0):
        raise ValueError("domain")
    # Start at upper wall with BUY q, already-open position, same OWN epoch.
    # HOLD through n complete down/up excursions, no additional costs.
    worst=u+q*width
    return dict(hold_safe=worst<=599*q,hold_end=u,
                hold_worst=worst,hold_be_numerator=worst,hold_be_denominator=q,
                reversal_end=u+2*n*q*(width+2*c),
                additional_turnover=4*n*q)

def cycle(q_down,q_up,width,*,c=2):
    if any(type(x) is not int for x in (q_down,q_up,width,c)) or not (1<=width<300 and c>=0):
        raise ValueError("domain")
    # Closed exposure cycle: start upper wall with q_down, switch at lower
    # wall to q_up, restore q_down at upper wall. Ideal minimum turnover.
    turnover=2*abs(q_up-q_down)
    return dict(gain=width*(q_up-q_down)-c*turnover,turnover=turnover)
