# Итог R2A

- R2A_STATUS = PARTIAL_SOURCE_BLOCKED
- CONTRACT_RECONCILIATION = COMPLETED
- R3_APPROVAL = OPEN_INDEPENDENT_RESEARCH_ONLY
- LIVE_TRADING_APPROVAL = CLOSED

Исходный HEAD — [b24f4654474f9d5efa23a10838809604684b6618](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/b24f4654474f9d5efa23a10838809604684b6618). Проверенный HEAD перед публикацией этого вердикта — [c178e20721b1be5ca3dcb04eb547a0f2c5600f7f](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/c178e20721b1be5ca3dcb04eb547a0f2c5600f7f). SHA R2A-11 подтверждается после публикации во внешнем отчёте, чтобы не включать SHA в его собственное содержимое. Реализация R3 ждёт проверки владельцем.

## Публикации

| Подэтап | Предыдущий HEAD | Проверенный SHA | Изменённые файлы внутри AGR-IMA | За пределами AGR-IMA |
|---|---|---|---|---:|
| R2A-00 | b24f4654474f9d5efa23a10838809604684b6618 | [5e0a1d82a9eff099835cb42e2854907ef1852174](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/5e0a1d82a9eff099835cb42e2854907ef1852174) | added `audits/R2A_BASELINE_VERIFICATION.md` | 0 |
| R2A-01 | 5e0a1d82a9eff099835cb42e2854907ef1852174 | [014a2db88951582f1679f47a43134d7f06bb0c19](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/014a2db88951582f1679f47a43134d7f06bb0c19) | added `historical/README.md`, added `historical/SHA256SUMS`, added `historical/SOURCE_AVAILABILITY.md`, added `historical/SOURCE_MANIFEST.md` | 0 |
| R2A-02 | 014a2db88951582f1679f47a43134d7f06bb0c19 | [7e536f24a5fcc8bf119063fcd2718c142c743661](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/7e536f24a5fcc8bf119063fcd2718c142c743661) | added `audits/R2A_SOURCE_INTEGRITY.md` | 0 |
| R2A-03 | 7e536f24a5fcc8bf119063fcd2718c142c743661 | [b41b78865090b32a395bbe01cf95146e50e4b32e](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/b41b78865090b32a395bbe01cf95146e50e4b32e) | added `audits/R2A_AUDIT_RECOVERY_MATRIX.md` | 0 |
| R2A-04 | b41b78865090b32a395bbe01cf95146e50e4b32e | [35ebd2b0ea74159558709b67e614ad4085e4de16](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/35ebd2b0ea74159558709b67e614ad4085e4de16) | added `audits/R2A_BE_BOUNDARY_CERTIFICATE.md`, modified `contracts/BE_DEFINITIONS.md` | 0 |
| R2A-05 | 35ebd2b0ea74159558709b67e614ad4085e4de16 | [a7ed1fef03d15d8edab0acf78ee84d30e42acf69](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/a7ed1fef03d15d8edab0acf78ee84d30e42acf69) | added `audits/R2A_MONEY_CONSERVATION_CERTIFICATE.md`, added `contracts/EXECUTION_ACCOUNTING.md`, modified `contracts/MONEY_CONSERVATION.md` | 0 |
| R2A-06 | a7ed1fef03d15d8edab0acf78ee84d30e42acf69 | [d34222229379635db914e2edefc521b52e14f029](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/d34222229379635db914e2edefc521b52e14f029) | added `audits/R2A_FULL_STATE_CONTRACT.md`, modified `contracts/DRAWDOWN_INVARIANT.md` | 0 |
| R2A-07 | d34222229379635db914e2edefc521b52e14f029 | [bd087b70a51e3f95ac0765c1088d55f2564d44a4](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/bd087b70a51e3f95ac0765c1088d55f2564d44a4) | added `contracts/MODEL_SEPARATION.md`, modified `contracts/PRICE_GEOMETRY.md` | 0 |
| R2A-08 | bd087b70a51e3f95ac0765c1088d55f2564d44a4 | [ea1a7a40a1ad317f94297eb9a53feb199fb6b849](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/ea1a7a40a1ad317f94297eb9a53feb199fb6b849) | modified `audits/DEFECT_REGISTER.md` | 0 |
| R2A-09 | ea1a7a40a1ad317f94297eb9a53feb199fb6b849 | [5db2a730dacc644d00093224b0f8083021f7cb9b](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/5db2a730dacc644d00093224b0f8083021f7cb9b) | modified `audits/PROOF_REGISTER.md` | 0 |
| R2A-10 | 5db2a730dacc644d00093224b0f8083021f7cb9b | [c178e20721b1be5ca3dcb04eb547a0f2c5600f7f](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/c178e20721b1be5ca3dcb04eb547a0f2c5600f7f) | modified `audits/PROOF_REGISTER.md`, added `audits/R2A_DEPENDENCY_MATRIX.md`, added `audits/R2A_DRAWDOWN_BOUNDARY_CERTIFICATE.md`, modified `audits/R2A_FULL_STATE_CONTRACT.md` | 0 |

Каждый указанный коммит сверён по родителю, фактическому HEAD, списку изменённых путей и повторному чтению содержимого GitHub. Для проверки итогового коммита применяется тот же порядок. Удалений не было.

## Источники

Восстановленных оригиналов и полных передач нет. AGR_NC_18.zip, AGR_IMA_01_INDEPENDENT_AUDIT.zip и ReportTester-1.html имеют статус BLOCKED_SOURCE_MISSING. Для независимого аудита опубликована пофайловая матрица известных имён. HASH_VERIFICATION = NOT_RUN. Заявленные SHA-256 и размеры сохранены отдельно от фактических проверок. Формат торгового отчёта, наличие тиков и историческая привязка U=467,20 USD открыты. [Манифест](../historical/SOURCE_MANIFEST.md) · [Целостность](R2A_SOURCE_INTEGRITY.md) · [Аудит](R2A_AUDIT_RECOVERY_MATRIX.md)

## Контракты и доказательства

Разделены базы и режимы BE. Зафиксированы единицы, однократный учёт расходов, фазовые состояния, отдельная рекурсия просадки и шесть моделей. Уточнены правила недопустимости и терминала на уровне исследовательского контракта. Реестр охватывает 19 дефектов. Историческое проявление D-01–D-08 и IMA02-D10–D14 остаётся непроверенным. Исправления R2A относятся к документации и исследовательским контрактам. [Дефекты](DEFECT_REGISTER.md)

Статически доказаны пространство лотов, денежная симметрия, границы убытка и прибыли, строгий BE, теорема фиксированной геометрии, причинная рекурсия минимакса в явном дереве A/F, расходимость активной all-A при положительном минимуме и усиленная оценка BE. Условие суммируемости доказано для заданных денежных потоков; реализация убывающей экспозиции открыта. В конечной модели r=3 со стрессом терминального входа аналитически получены контрольные границы D=246,40, 117,28 и 18,16 USD и отсутствие допустимого входа при U=15,36 USD. Полное ядро за пределами указанных допущений, бесконечная продолжимость, историческая политика, фактические расходы, структурное восстановление и историческое событие 467,20 USD требуют дальнейшей проверки. Перераспределение учётных величин сохраняет общий капитал при прежних ценах и расходах. [Доказательства](PROOF_REGISTER.md) · [Просадка](R2A_DRAWDOWN_BOUNDARY_CERTIFICATE.md)

## Исполнение

Подтверждённого разрешённого механизма нужных тестов в GitHub нет. TEST_EXECUTION = BLOCKED_EXECUTION. TESTS_PASSED = NOT_RUN. TESTS_FAILED = NOT_RUN. 273 и 19 PASS — переданные исторические сведения. Результаты текущего этапа основаны на чтении опубликованных документов и статических выводах. [Допуск и зависимости](R2A_DEPENDENCY_MATRIX.md)
