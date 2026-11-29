from fractions import Fraction as F
from reference.r14_asymmetric_cycle import certify

def test_cycle():
    z=certify(F(1,10),F(1,5))
    assert z["gain"]==F(296,5)
    assert z["gross_high"]==F(1,2)
    assert z["gross_low"]==F(3,10)
    assert z["close_receipt"]==F(298,5)
    assert z["safe"]
