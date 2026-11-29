from reference.r14_regeneration_bridge import frontier,safe_distance

def test_frontier():
    rows=frontier()
    assert len(rows)==1600
    assert rows[0][0]==25519
    assert max(r[7] for r in rows)==36
    assert all(safe_distance(r)<300 for r in rows)
