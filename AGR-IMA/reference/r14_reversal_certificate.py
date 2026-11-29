"""Necessary crossing bound and funded direct reversal; cents, .01 lots."""
def direct(legs,mark,u,reserve,*,cap=150,c=2,d=300):
    if type(legs) is not tuple or not 1<=len(legs)<=5 or any(type(l) is not tuple or len(l)!=2 or any(type(x) is not int for x in l) or not l[0] for l in legs): raise ValueError("legs")
    if any(type(x) is not int for x in (mark,u,reserve,cap,c,d)) or not (reserve>=0 and 1<=cap<=500 and c>=0 and 1<=d<=300): raise ValueError("domain")
    p=sum(q for q,e in legs); g=sum(abs(q) for q,e in legs)
    if not p or g>cap: raise ValueError("state")
    s=1 if p>0 else -1
    rows=[]
    def add(action,n,gross,fee,real):
        U=u+fee; R=reserve+real-fee
        if n*s>=0 or R<0 or U+d*abs(n)>599*abs(n): return
        rows.append((U+d*abs(n),gross,fee,action,n,R))
    for i,(q,e) in enumerate(legs):
        if q*s>0:
            for z in range(abs(p)+1,abs(q)+1):
                add(("CLOSE",i,z),p-s*z,g-z,c*z,s*z*(mark-e))
    if len(legs)<5:
        for z in range(abs(p)+1,cap-g+1):
            add(("OPEN",-1,-s*z),p-s*z,g+z,c*z,0)
    return tuple(sorted(rows))

def crossing_lower_bound(u,*,limit=600):
    if type(u) is not int or type(limit) is not int or limit<=0: raise ValueError("domain")
    return max(1,u//limit+1)
