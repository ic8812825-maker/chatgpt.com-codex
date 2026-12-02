import unittest
from decimal import Decimal as D

from verification.plan016_open_book_invariants import reversal, continuation


class Plan016InvariantTests(unittest.TestCase):
    def test_reversal_segment_never_falls_below_seventy_percent_of_ka(self):
        A, K = D("500"), D("1.7")
        floor = D("0.70") * K * A
        for i in range(1001):
            B = A * D(i) / D(1000)
            self.assertGreaterEqual(reversal(A, B, K), floor)

    def test_reversal_segment_is_monotonically_decreasing(self):
        A, K = D("125.5"), D("2.4")
        values = [reversal(A, A*D(i)/D(100), K) for i in range(101)]
        self.assertTrue(all(values[i+1] < values[i] for i in range(100)))

    def test_continuation_segment_is_monotonically_increasing(self):
        A, K = D("700"), D("0.75")
        values = [continuation(A, A*D(i)/D(10), K) for i in range(101)]
        self.assertTrue(all(values[i+1] > values[i] for i in range(100)))

    def test_exact_endpoints(self):
        A, K = D("500"), D("1")
        self.assertEqual(reversal(A, A, K), D("350.00"))
        self.assertEqual(continuation(A, D(0), K), D("500"))


if __name__ == "__main__":
    unittest.main()
