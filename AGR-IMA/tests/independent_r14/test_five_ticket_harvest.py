from reference.r14_five_ticket_harvest import replay,liquidation

def test_control():
    rows=replay()
    assert [r[0] for r in rows]==[8,9,11,13,16,19,22,27,32,34]
    assert rows[-1]==(34,-1485,18585,33,34)
    assert all(r[3]+r[4]==67 for r in rows)
    assert liquidation()==(1187,1187)
