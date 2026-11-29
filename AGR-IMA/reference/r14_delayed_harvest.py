"""Conditional return harvest after delayed defense; cents and lot units."""
def replay(a, full_segment=False):
    if type(a) is not int or not 5<=a<=118: raise ValueError("excursion")
    gain=16*(a-4)
    # At -182 after opening SELL16, U21013, reserve217.
    close_u=21013-51*a+32
    return_u=close_u+35*a
    assert return_u<600*35
    u=30295-gain
    r=217+gain
    limit=300 if full_segment else 600
    n=(u+14+116)//(limit-2)+1
    j=n+58
    need=2*(7+j)
    return (gain,u,r,n,j,need,r-need,u+need,216+n)

def minimum(full_segment=False):
    return next((a,replay(a,full_segment)) for a in range(5,119) if replay(a,full_segment)[6]>=0)
