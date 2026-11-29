"""Single-operation exact frontier, cents, .01 lots, v=1."""
def frontier(legs,mark,u,reserve,up,down,*,cap=150,c=2,reverse=False):
    if type(legs) is not tuple or not 1<=len(legs)<=5 or any(type(l) is not tuple or len(l)!=2 or any(type(x) is not int for x in l) or l[0]==0 for l in legs):
        raise ValueError("legs")
    if any(type(x) is not int for x in (mark,u,reserve,up,down,cap,c)) or not (0<=reserve and 1<=up<=300 and 1<=down<=300 and 1<=cap<=500 and c>=0):
        raise ValueError("domain")
    p=sum(q for q,e in legs); gross=sum(abs(q) for q,e in legs)
    if gross>cap: raise ValueError("gross")
    rows=[]
    def add(kind,i,z,n,g,fee,realized):
        if not n or (reverse and p*n>=0): return
        need=max(0,fee-realized)
        if need>reserve: return
        U=u+fee
        a=U-n*up; b=U+n*down
        worst=max(a,b)
        if worst>599*abs(n): return
        rows.append((worst,need,g,fee,kind,i,z,n,a,b,reserve+realized-fee))
    add("HOLD",-1,0,p,gross,0,0)
    for i,(q,e) in enumerate(legs):
        s=1 if q>0 else -1
        for z in range(1,abs(q)+1):
            add("CLOSE",i,z,p-s*z,gross-z,c*z,s*z*(mark-e))
    if len(legs)<5:
        for z in range(1,cap-gross+1):
            for s in (-1,1):
                add("OPEN",-1,s*z,p+s*z,gross+z,c*z,0)
    return tuple(sorted(rows))
