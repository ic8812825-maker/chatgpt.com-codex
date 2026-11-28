# Трассировка

| Этап | Подтверждённый SHA | Файлы в AGR-IMA |
|---|---|---|
| 00 | [be3f7739f46b4ed91fb434eb0a96df16b5e4af09](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/be3f7739f46b4ed91fb434eb0a96df16b5e4af09) | audits/FIA_00_BASELINE_AND_INVENTORY.md, audits/fia_inventory/agr_ima_math.md, audits/fia_inventory/audits.md, audits/fia_inventory/baseline.md, audits/fia_inventory/contracts.md, audits/fia_inventory/evidence.md, audits/fia_inventory/historical.md, audits/fia_inventory/reference.md, audits/fia_inventory/releases.md, audits/fia_inventory/research.md, audits/fia_inventory/root.md, audits/fia_inventory/tests.md |
| 01 | [df97dfffe18af9d86a028ebfb3cc457e98e89e01](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/df97dfffe18af9d86a028ebfb3cc457e98e89e01) | audits/FIA_01_NORMATIVE_COMPATIBILITY.md |
| 02 | [61c4aa0ad3531f423c24ad460e19a2b468f8cfe9](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/61c4aa0ad3531f423c24ad460e19a2b468f8cfe9) | audits/FIA_02_MONEY_AND_LEDGER_AUDIT.md |
| 03 | [f4135c306c9a2628a358365cf33d508c72e57080](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/f4135c306c9a2628a358365cf33d508c72e57080) | audits/FIA_03_BE_AND_DRAWDOWN.md |
| 04 | [ecc0d7b3e0e162e86185b2665b178d145259324b](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/ecc0d7b3e0e162e86185b2665b178d145259324b) | audits/FIA_04_THEOREM_REVALIDATION.md |
| 05 | [ef243d003c7631f422df452c4dce43d12b3c3759](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/ef243d003c7631f422df452c4dce43d12b3c3759) | audits/FIA_05_GLOBAL_OPTIMIZER.md, reference/fia_route_oracle.py |
| 06 | [fe76c4ceb9f4a60a45e3b37e31bcb2ac482899bd](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/fe76c4ceb9f4a60a45e3b37e31bcb2ac482899bd) | audits/FIA_06_REVERSAL_GEOMETRY.md |
| 07 | [5bf6bcb0f29e815f294f71e060aaecabc3ae4bb2](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/5bf6bcb0f29e815f294f71e060aaecabc3ae4bb2) | audits/FIA_07_PHASE_SAFETY.md |
| 08 | [68a94cbb22b178e208a2781a6020139a612532dd](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/68a94cbb22b178e208a2781a6020139a612532dd) | audits/FIA_08_SOURCE_PROVENANCE.md |
| 09 | [e4c067ccfd4e240856fc3d0e5cd155d828276f0e](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/e4c067ccfd4e240856fc3d0e5cd155d828276f0e) | audits/FIA_09_TEST_MATRIX.md, evidence/FIA_TEST_EXECUTION_STATUS.md, tests/independent_fia/test_fia_certificates.py |
| 10 | [c2bf2b3d19a6be3c3b3acaee0b7fdab1e9eaf3e9](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/c2bf2b3d19a6be3c3b3acaee0b7fdab1e9eaf3e9) | audits/FIA_10_ARCHITECTURE_COMPARISON.md |
| 11 | [ec4f1e73b6e11c83c5835a613e44d5d8490f5f0b](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/ec4f1e73b6e11c83c5835a613e44d5d8490f5f0b) | audits/FIA_11_DEFECT_REGISTER.md |
| 12 | SHA подтверждается после публикации | итог, реестры, квалификация импортов независимого набора |

Тесты предполагают запуск из AGR-IMA с repo root проекта в Python search path. Импорты R7 через reference.* предотвращают top-level ошибку относительных импортов. Подтверждённый запуск отсутствует.
