from fractions import Fraction as F
from reference.r9_ledger import Ledger,Leg
from reference.r14_matched_epoch import audit,common_entry_bound

def test_common():
    s=Ledger(-300,1000,0,1000,1,(Leg("b",1,0),Leg("s",F(-99,100),0)))
    x=audit(s,(F(-1,100),))
    assert (x.profit,x.loss,x.required_credit,x.funded)==(297,300,3,False)

def test_geometry():
    s=Ledger(-300,1000,0,1000,1,(Leg("b",1,0),Leg("s",F(-99,100),100)))
    x=audit(s,(F(-1,100),),c=2)
    assert x.profit==396 and x.required_credit==0 and x.equity_change==-4

def test_gross():
    assert common_entry_bound(F(1,100),F(199,100),300,c=2,count=2)==F(274,25)

def test_five():
    s=Ledger(-300,1000,0,1000,1,(Leg("a",F(3,10),0),Leg("b",F(4,10),0),Leg("c",F(3,10),0),Leg("d",F(-49,100),0),Leg("e",F(-50,100),0)))
    assert audit(s,(F(-1,100),)).required_credit==3
