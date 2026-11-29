"""Conditional five-ticket harvest; integer cents, .01 lots."""
def replay():
    # Close historical SELL1@-100 at -300: profit 200, fee 2.
    u,r,q,g=16851,249,35,149
    original,overlay=67,0
    rows=[]
    while u+2*g>0:
        h=max((j for j in range(max(1,overlay),q)
               if j<=original+overlay and u-98*j<600*(q-j)),default=0)
        if not h: break
        # Fully close prior overlay, then reduce original ticket.
        original-=h-overlay
        overlay=h
        u-=96*h
        r+=96*h
        rows.append((h,u,r,original,overlay))
    return tuple(rows)

def liquidation():
    h,u,r,original,overlay=replay()[-1]
    # Remaining BUY57@0, SELL25@-300, original and overlay@-300.
    debit=17100+298
    return -u-298,r-debit
