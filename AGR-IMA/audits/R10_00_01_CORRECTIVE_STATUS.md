# R10 corrective baseline and graph repair
Baseline FIA HEAD 486baf7031567baba5db673b15ad92b4aa965ee5. Preserve historical R7/R9 and FIA characterization. New API reference.r10_graph is opt-in; legacy callers are not migrated.
D04: materialize each action once, omit empty tuples before universal subset tests. Nonempty declared outcome set is necessary, not sufficient for real-world completeness.
D05: freeze each finite action iterable before horizon recursion; repeated levels see the same tuples. Shared one-shot iterator object rejected. Caller must provide finite stable input during capture and immutable/hash-stable states/actions. Reusing an exhausted original iterator across separate calls is unsupported; reuse frozen graph instead. No resource bound on input capture; existing DP limit does not bound capture.
Regression cases: empty tuple/list/iterator, two-level self-loop with one-shot iterator, frozen reuse, shared iterator, unknown successor. Seven planned collected cases; NOT_RUN.
D04/D05: CORRECTIVE_CANDIDATE_STATIC_ONLY in new API, legacy OPEN. D01/D02/D03 OPEN. No normative change, no live trading. TEST_EXECUTION=BLOCKED_EXECUTION; TESTS_PASSED=NOT_RUN; TESTS_FAILED=NOT_RUN; EXECUTED_COMBINATIONS=0.
Next: event identity, immutable replay and monetary transition validation; do not promote snapshot certificate to route safety.
