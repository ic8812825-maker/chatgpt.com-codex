from fractions import Fraction as F
import pytest
from reference.r14_epoch_bound import optimize,funded_blocks

def test_zero():
    x=optimize(600)
    assert (x.net,x.own_be,x.block_loss,x.max_blocks)==(F(1,100),300,3,200)

def test_linear():
    x=optimize(600,c=2)
    assert x.block_loss==F(76,25) and x.max_blocks==197

def test_ticket():
    x=optimize(600,c=2,ticket=5)
    assert x.net==F(1,50) and x.own_be==552
    assert x.block_loss==F(402,25) and x.max_blocks==37

def test_funding():
    x=optimize(600,c=2)
    assert funded_blocks(x,100,"CURRENT")==0
    assert funded_blocks(x,100,"PRIOR")==32

def test_infeasible():
    with pytest.raises(ValueError):
        optimize(600,c=300)
