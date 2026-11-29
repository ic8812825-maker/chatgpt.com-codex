"""Same-mark endpoint relaxation; cents and hundredths of lots."""
def minimum_credit(cap):
    rows=[]
    for x in range(115):
        for b in range(max(0,cap-171+x)+1):
            g=171-x+b
            q=x+b-57
            u=33995+2*(x+b)
            if g<=cap and q>0 and u<300*q:
                rows.append((302*x+2*b,x,b,q,g,u))
    return min(rows,default=None)

def lower_bound():
    # x+b must exceed (33995+300*57)/298.
    return (33995+300*57)//298+1
