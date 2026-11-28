# R12-00 — R11-D05 corrective candidate
Base 4bff6abd02deb451ec000e8ab0da005769ea62dd. R9 phase now imports Ledger relative to its package when package-loaded, preserving legacy top-level loading otherwise. Within reference namespace both replay and phase use reference.r9_ledger; legacy namespace remains separate. Mixing objects from both namespaces is unsupported. No sys.modules aliases, no search-path changes in implementation, no economic or phase-rule changes.
New isolated subprocess tests check package class identity and actual R10 no-change branch call, and legacy class identity. NOT_RUN. Historical R11 test_clean_phase_package_import_characterization deliberately expects the old failure and must not be counted as a current acceptance regression; preserve historical evidence and distinguish characterization at base SHA from current acceptance. R11-D05 remains OPEN_CORRECTIVE_CANDIDATE until execution. Other R11 findings remain open.
TEST_EXECUTION=BLOCKED_EXECUTION
TESTS_PASSED=NOT_RUN
TESTS_FAILED=NOT_RUN
EXECUTED_COMBINATIONS=0
LIVE_TRADING_APPROVAL=CLOSED
Next: verified genesis replay and canonical execution identity, without claiming external authenticity from internal consistency.
