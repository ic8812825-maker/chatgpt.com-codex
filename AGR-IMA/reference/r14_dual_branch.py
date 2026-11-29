"""Control-family second reversal, exact cents and hundredths of lots."""
def adverse(h,*,cap=150):
    if type(h) is not int or not 25<=h<=58 or type(cap) is not int or not 92+h<=cap<=500: raise ValueError("domain")
    U=4668+2*h+300*(h-8)
    R=132-2*h
    best=None
    for y in range(10):
        for z in range(34):
            for w in range(h+1):
                f=2*(y+z+w)
                r=R+100*y-100*z-300*w-f
                if r<0: continue
                p=8-h+y+z+w
                g=92+h-y-z-w
                # U+f+2*a <= 299*(p+a)
                a=max(0,1-p,(U+f-299*p+296)//297)
                if g+a>cap or 2*a>r: continue
                n=p+a
                u=U+f+2*a
                row=(u+300*n,g+a,u,-(r-2*a),y,z,w,a,n)
                if best is None or row<best: best=row
    return best

def dual(cap=150):
    return tuple((h,296*h-7254,adverse(h,cap=cap)) for h in range(25,min(58,cap-92)+1))
