from fractions import Fraction as F
from reference.r14_multistage import audit

def test_three():
    rows=audit(F(1,100),F(6,10),tuple((x,50,5,F(1,10)) for x in (80,160,240)))
    assert len(rows)==8
    assert all(r["safe"] for r in rows)
    assert rows[0]["gain"]==-F(574,100)
    assert rows[0]["be"]==572
    assert rows[-1]["gain"]==F(1076,100)
    assert min(r["gain"] for r in rows if sum(r["outcomes"])>=2)==F(526,100)
    assert max(r["credit"] for r in rows)==F(574,100)
