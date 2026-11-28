from fractions import Fraction as F
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"reference"))
from r9_ledger import Ledger,Leg,close,open_leg,remark
from r9_phase_certificate import Limits,certify

def test_compression():
    s=Ledger(100,1000,F(45,100),F(148550,100),1,
             (Leg("B",F(3,2),90),Leg("S",F(-3,4),105)))
    a=close(s,"B",F(1,4),100,F(1,20),F(2,5))
    b=close(a,"S",F(1,4),100,F(1,20),F(35,100))
    assert s.wealth==b.wealth==F(101830,100)
    assert b.cash==F(100365,100)
    assert b.net==s.net==F(3,4)
    assert b.gross==F(7,4) and b.turnover==F(1,2)
    assert b.static_be==s.static_be==F(9344,15)

def test_reserved_liquidation():
    s=Ledger(100,1000,2,1000,1,(Leg("B",1,100),))
    t=close(s,"B",1,99,1,0)
    assert t.wealth==s.wealth==998 and not t.legs

def test_open_and_remark():
    s=Ledger(100,1000,0,1000,1,())
    t=open_leg(s,"S",-2,99,1,2)
    assert t.wealth==995
    z=remark(t,98,2,1)
    assert z.wealth==998 and z.fees==2

def test_phase_unknown_and_breach():
    s=Ledger(100,100,0,101,1,(Leg("B",1,100),))
    a=remark(s,97,0)
    b=remark(a,100,0)
    lim=Limits(2,2,10,2,2,2)
    assert certify(s,((a,b),),lim,complete=True,margin=lambda _:True,peak=100)=="UNSAFE"
    assert certify(s,((b,),),lim,complete=False,margin=lambda _:True,peak=100)=="UNKNOWN"
    assert certify(s,((b,),),lim,complete=True,margin=lambda _:None,peak=100)=="UNKNOWN"
    assert certify(s,((b,),),lim,complete=True,margin=lambda _:True,peak=100)=="SAFE_DECLARED_SNAPSHOTS"
