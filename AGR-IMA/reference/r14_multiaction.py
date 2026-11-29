"""Bounded same-mark sequence search; cents, .01 lots, v=1."""
def search(legs,mark,u,reserve,up,down,*,cap=150,c=2,depth=2,budget=100000):
    if type(legs) is not tuple or not 1<=len(legs)<=5 or any(type(l) is not tuple or len(l)!=2 or any(type(x) is not int for x in l) or not l[0] for l in legs): raise ValueError("legs")
    if any(type(x) is not int for x in (mark,u,reserve,up,down,cap,c,depth,budget)) or not (0<=reserve and 1<=up<=300 and 1<=down<=300 and 1<=cap<=500 and c>=0 and 0<=depth<=5 and 1<=budget<=1000000): raise ValueError("domain")
    if sum(abs(q) for q,e in legs)>cap: raise ValueError("gross")
    best=None; count=0; blocked=False
    def visit(ls,U,R,path):
        nonlocal best,count,blocked
        if count>=budget: blocked=True; return
        count+=1
        n=sum(q for q,e in ls); g=sum(abs(q) for q,e in ls)
        if not n or U>599*abs(n): return
        w=U+max(-n*up,n*down)
        if w<=599*abs(n):
            row=(w,g,U,-R,path,ls,n)
            if best is None or row<best: best=row
        if len(path)==depth: return
        def emit(new,fee,real,action):
            if R+real-fee>=0: visit(new,U+fee,R+real-fee,path+(action,))
        for i,(q,e) in enumerate(ls):
            s=1 if q>0 else -1
            for z in range(1,abs(q)+1):
                if blocked: return
                new=ls[:i]+(((q-s*z,e),) if abs(q)>z else ())+ls[i+1:]
                emit(new,c*z,s*z*(mark-e),("CLOSE",i,z))
        if len(ls)<5:
            for z in range(1,cap-g+1):
                for s in (-1,1):
                    if blocked: return
                    emit(ls+((s*z,mark),),c*z,0,("OPEN",-1,s*z))
    visit(legs,u,reserve,())
    return ("INCOMPLETE_RESOURCE_BOUND" if blocked else "COMPLETE",best,count)
