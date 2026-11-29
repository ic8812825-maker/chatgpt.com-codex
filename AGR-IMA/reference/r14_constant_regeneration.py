"""Fixed-lot conditional group regeneration, cents and .01 lots, v=1."""
def group(k,m,h=1,*,c=2):
    if any(type(x) is not int for x in (k,m,h,c)) or not (0<=k<=10000 and 1<=m<=10000 and 1<=h<=500 and 0<=c<150):
        raise ValueError("domain")
    L=h*(300+2*c); G=h*(300-2*c)
    # Group ends after m favorable blocks, at most k adverse before that.
    # Worst funding prefix: k losses then opening of first favorable block.
    credit=k*L+c*h
    # Worst historical-peak excursion: favorable excursion in a losing block
    # or unfinished favorable block after k losses. Conservative bound.
    X=k*L+L
    peak=X+300*h
    return {"gain":m*G-k*L,"credit":credit,"excursion":X,"peak":peak,
            "loss":L,"success":G,"own_be":300+c}

def minimum_successes(k,*,c=2):
    group(k,1,c=c)
    return k*(300+2*c)//(300-2*c)+1

def admissible(k,m,h,reserve,dd,limit,*,c=2,cap=150):
    if any(type(x) is not int for x in (reserve,dd,limit,cap)) or min(reserve,dd,limit)<0 or not 1<=cap<=500:
        raise ValueError("domain")
    p=group(k,m,h,c=c)
    return h<=cap and p["gain"]>0 and reserve>=p["credit"] and max(dd+p["excursion"],p["peak"])<=limit

def frontier(k,m,reserve,dd,limit,*,c=2,cap=150):
    return tuple((h,group(k,m,h,c=c)) for h in range(1,cap+1)
                 if admissible(k,m,h,reserve,dd,limit,c=c,cap=cap))
