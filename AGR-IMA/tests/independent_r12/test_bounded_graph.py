from dataclasses import replace
import pytest
from reference.r12_graph import Bounds,capture,audit,frontier
from reference.r7_graph_optimizer import Edge

B=Bounds(3,3,4,3,100)
S=("s","t","bad")
SAFE=("s","t")
T=("t",)

def test_no_generator_consumption():
    seen=[]
    def stream():
        while True:
            seen.append(1)
            yield "t"
    shared=stream()
    for rows in ((("s","a",shared),), (("s","a",(x for x in shared)),("s","b",(x for x in shared)))):
        with pytest.raises(ValueError):
            capture(S,rows,B)
    assert seen==[]

def test_invalid_graph():
    for rows in ((("s","a",()),),(("s","a",("missing",)),),(("s","a",("t",)),("s","a",("t",)))):
        with pytest.raises(ValueError):
            capture(S,rows,B)
    with pytest.raises(ValueError):
        capture(S,(("s","a",("t","t")),),replace(B,edges=1))

def test_quantifiers():
    rows=(("s","a",("s","t")),)
    result=audit(S,rows,SAFE,T,3,B)
    assert result["SAFE_FOR_N"]==set(SAFE)
    assert result["EXISTS_RECOVERY_PATH"]==set(SAFE)
    assert result["FOR_ALL_OUTCOMES"]==set(T)
    assert audit(S,(("s","a",("t",)),),SAFE,T,1,B)["FOR_ALL_OUTCOMES"]==set(SAFE)
    assert audit(S,(("s","a",("t","bad")),),SAFE,T,1,B)["SAFE_FOR_N"]==set(T)

def test_limits_and_immutable():
    rows=(("s","a",("t",)),)
    g=capture(S,rows,B)
    with pytest.raises(TypeError):
        g["s"]["a"]=()
    for depth in (-1,4,True):
        with pytest.raises(ValueError):
            audit(S,rows,SAFE,T,depth,B)
    with pytest.raises(ValueError):
        audit(S,rows,SAFE,("bad",),1,B)

def test_weighted_loop():
    rows=(("s","a",(Edge("s",1,2,3,4),)),)
    assert frontier(S,rows,SAFE,T,"s",2,B)==("EXACT_FINITE_GRID",((1,2,4,6,4),))
    assert frontier(S,rows,SAFE,T,"s",2,replace(B,work=1))==("BLOCKED_RESOURCE",())
    assert frontier(S,rows,SAFE,T,"s",2,B,finish=True)==("NO_VALID_ACTION",())

def test_invalid_metrics_even_unreachable():
    for cost in (-1,0.5,True):
        with pytest.raises(ValueError):
            capture(S,(("bad","a",(Edge("t",0,0,cost,0),)),),B,weighted=True)
