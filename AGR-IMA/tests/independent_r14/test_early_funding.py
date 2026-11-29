from reference.r14_early_funding import relaxed,five_ticket

def test_relaxed():
    assert max(t for t in range(301) if relaxed(t)[1]<=205)==173

def test_five():
    assert five_ticket()==((0,"S22",22,64,29,17067,33,213),(0,"S25",25,61,29,17067,33,207),(0,"S67",67,19,29,17067,33,123),(1,"S22",22,64,29,17124,11,213),(1,"S25",25,61,29,17124,8,207))
