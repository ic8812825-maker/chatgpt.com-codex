from fractions import Fraction as F
from reference.r14_neutral_exit import neutral_deficit,minimum_exit_net,feasible_exit

def test_wait():
    assert neutral_deficit(50,(0,2,3))==55

def test_strict_grid():
    assert minimum_exit_net(150,300)==F(51,100)
    assert not feasible_exit(150,F(1,2),300)
    assert feasible_exit(150,F(51,100),300)

def test_cost():
    assert minimum_exit_net(50,300,cost_per_lot=4,fixed_cost=1)==F(18,100)

def test_long_segment_and_surplus():
    assert minimum_exit_net(50,600) is None
    assert minimum_exit_net(-10,700)==F(1,100)
    assert minimum_exit_net(0,600) is None
