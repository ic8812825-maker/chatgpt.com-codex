"""Symmetric endpoint risk; integer cents and lot units."""
def reduction(distance):
    if type(distance) is not int or not 0<=distance<600:
        raise ValueError("distance")
    rows=[]
    for x in range(58):
        for y in range(115):
            n=57+x-y
            u=16895+2*(x+y)
            if n>0 and u<(600-distance)*n and u+distance*n<16895+57*distance:
                rows.append((u+distance*n,171-x-y,302*x+2*y,x,y,n,u))
    return tuple(sorted(rows))

def reversal(cap):
    rows=[]
    for x in range(115):
        for b in range(max(0,cap-171+x)+1):
            n=x+b-57
            u=33995+2*(x+b)
            g=171-x+b
            if n>0 and u<600*n and g<=cap:
                rows.append((u+300*n,302*x+2*b,x,b,n,g,u))
    return min(rows,default=None)
