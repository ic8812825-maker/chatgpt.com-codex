from reference.r14_joint_defensive_harvest import frontier,minimum_risk

def test_caps():
    assert frontier(150)==()
    assert frontier(200)[0]==(2,700,42753,51,175,200,89)
    assert frontier(300)[0]==(1,294,64799,124,147,273,87)
    assert frontier(500)[0]==frontier(300)[0]
    assert minimum_risk(200)==(3,1596,33995,22,266,171,55)
