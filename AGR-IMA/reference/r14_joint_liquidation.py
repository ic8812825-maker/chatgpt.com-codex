"""Exact direct-opening reversal with favorable funded reset; cents, .01 lots."""
def frontier(legs,mark,u,reserve,*,cap=150,c=2,d=300,new=1):
    if type(legs) is not tuple or not 1<=len(legs)<=4 or any(type(l) is not tuple or len(l)!=2 or any(type(x) is not int for x in l) or not l[0] for l in legs): raise ValueError("legs")
    if any(type(x) is not int for x in (mark,u,reserve,cap,c,d,new)) or not (reserve>=0 and 1<=cap<=500 and c>=0 and 1<=d<=300 and 1<=new<=cap): raise ValueError("domain")
    p=sum(q for q,e in legs); g=sum(abs(q) for q,e in legs)
    if not p or g>cap: raise ValueError("state")
    floating=sum(q*(mark-e) for q,e in legs)
    rows=[]
    for h in range(abs(p)+1,cap-g+1):
        n=h-abs(p); U=u+c*h; G=g+h; R=reserve-c*h
        worst=U+n*d
        if R<0 or worst>599*n or c+d>599: continue
        terminal=U-n*d+c*(G+new)
        remaining=R+floating+n*d-c*(G+new)
        if remaining<0 or terminal>0: continue
        rows.append((worst,h,n,G,U,R,terminal,remaining))
    return tuple(sorted(rows))
