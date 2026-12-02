import unittest
from decimal import Decimal as D

from verification.plan016_open_book_invariants import reversal, continuation


def full_reversal(A, B, K):
    # Realized initial losing leg is included exactly once.
    return -K*A + reversal(A, B, K)


def full_continuation(A, H, K):
    return -K*A + continuation(A, H, K)


class Plan017LedgerBridgeTests(unittest.TestCase):
    def test_t2_open_positive_full_gross_zero(self):
        A, K = D("500"), D("1")
        self.assertEqual(reversal(A, D(0), K), D("500"))
        self.assertEqual(full_reversal(A, D(0), K), D(0))

    def test_t3_open_profit_and_full_loss_are_both_correct(self):
        A, K = D("500"), D("1")
        self.assertEqual(reversal(A, A, K), D("350"))
        self.assertEqual(full_reversal(A, A, K), D("-150"))

    def test_continuation_full_result_is_only_incremental_move(self):
        A, H, K = D("500"), D("100"), D("1")
        self.assertEqual(continuation(A, H, K), D("530"))
        self.assertEqual(full_continuation(A, H, K), D("30"))

    def test_closed_loss_is_subtracted_once(self):
        A, B, K = D("125.5"), D("40"), D("2.4")
        self.assertEqual(full_reversal(A, B, K), -D("0.30")*K*B)


if __name__ == "__main__":
    unittest.main()
