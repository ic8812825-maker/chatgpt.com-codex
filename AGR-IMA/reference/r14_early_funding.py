"""Early reversal endpoint search; cents, hundredths of lots."""
def relaxed(t):
    if type(t) is not int or not 0<=t<=300: raise ValueError("distance")
    u=16895+57*t
    n=(u+114)//598+1
    return n,2*(n+57),u+2*(n+57)

def five_ticket():
    rows=[]
    for t in range(301):
        for name,x,s in (("B7",7,-1),("B50",50,-1),("S22",22,1),("S25",25,1),("S67",67,1)):
            debit=x*(2+(t if s==1 else 300-t))
            p=-57+s*x
            u=16895+57*t+2*x
            b=max(1,1-p,(u-2*p)//598+1-p)
            n=p+b
            fee=2*b
            if debit+fee<=205 and u+fee<600*n:
                rows.append((t,name,x,b,n,u+fee,205-debit-fee,171-x+b))
    return tuple(rows)
