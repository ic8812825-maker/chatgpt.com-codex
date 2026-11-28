# База и инвентаризация

HEAD `241ee6337b751ba2027f199e2da665acad5760a3` совпал с контрольным. Исходный HEAD закреплён во всех чтениях. Перечислены и прочитаны все 343 файлов, суммарно 783158 байт. Рекурсивные поддеревья GitHub не усечены. Назначение, размер и blob каждого файла внесены в подреестры.

- [root](fia_inventory/root.md) — 7 файлов
- [agr_ima_math](fia_inventory/agr_ima_math.md) — 17 файлов
- [audits](fia_inventory/audits.md) — 148 файлов
- [baseline](fia_inventory/baseline.md) — 3 файлов
- [contracts](fia_inventory/contracts.md) — 33 файлов
- [evidence](fia_inventory/evidence.md) — 8 файлов
- [historical](fia_inventory/historical.md) — 4 файлов
- [reference](fia_inventory/reference.md) — 49 файлов
- [releases](fia_inventory/releases.md) — 1 файлов
- [research](fia_inventory/research.md) — 41 файлов
- [tests](fia_inventory/tests.md) — 32 файлов

## R8–R9 после R7

- [dd2a3006863bd4ded120c8cc8266e22890f3b6ed](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/dd2a3006863bd4ded120c8cc8266e22890f3b6ed) agr-ima(r8-gvc-00): record remote execution gate
- [2054901c73924531b6b8870e7dd174e276f1b0b0](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/2054901c73924531b6b8870e7dd174e276f1b0b0) agr-ima(r8-gvc-01): derive liquidation ledger and compression identities
- [6a6f9e872d2516fecb8b93a63bb74cd9e4e847e8](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/6a6f9e872d2516fecb8b93a63bb74cd9e4e847e8) agr-ima(r8-gvc-02): normalize W and IR-LG tariffs and retained routes
- [4f37b6d29baa2649bb8c7c776ebe5446aa617fa4](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/4f37b6d29baa2649bb8c7c776ebe5446aa617fa4) agr-ima(r8-gvc-03): formalize robust phase-aware viability and progress
- [012e2579d88a303a28b56dfc544bf5d7acd5b666](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/012e2579d88a303a28b56dfc544bf5d7acd5b666) agr-ima(r8-gvc-04): prove causal adverse-path obstruction on discrete game
- [22083a321a87ae954fe78d633f2994b16e0451dc](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/22083a321a87ae954fe78d633f2994b16e0451dc) agr-ima(r8-gvc-05): publish final verdict and next research contract
- [0ef2d457638e5a49e5a3259e8f83b01cb630f1f7](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/0ef2d457638e5a49e5a3259e8f83b01cb630f1f7) agr-ima(r9-gro-00): prove grid reversal and gross-cap obstruction
- [6ff55ca2cb808a451367a748eaa1d43253d78e95](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/6ff55ca2cb808a451367a748eaa1d43253d78e95) agr-ima(r9-gro-01): implement exact restricted grid route search
- [959a75a49fd7577166f471f39301e2c45be93f8c](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/959a75a49fd7577166f471f39301e2c45be93f8c) agr-ima(r9-gro-02): add independent exhaustive small-grid oracle
- [022a00432095fef55f141574e5657d80a27b0475](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/022a00432095fef55f141574e5657d80a27b0475) agr-ima(r9-gro-03): implement exact Pareto route labels
- [757d572370eccd5deaa05fa3b3912cb498912948](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/757d572370eccd5deaa05fa3b3912cb498912948) agr-ima(r9-gro-04): implement immutable exact position ledger
- [81839b22ad1725e958e63116af86d4d6742ce7c7](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/81839b22ad1725e958e63116af86d4d6742ce7c7) agr-ima(r9-gro-05): add fail-closed declared phase snapshot certificate
- [241ee6337b751ba2027f199e2da665acad5760a3](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/241ee6337b751ba2027f199e2da665acad5760a3) agr-ima(r9-gro-05): add ledger and phase regression controls

Для R0–R7 исходные ссылки и происхождение проверяются по закреплённым архивным реестрам. Два коммита R9-GRO-05 имеют разные SHA и содержание, фазовый сертификат и дополнение регрессий. Зафиксированы три отсутствующих оригинала: AGR_NC_18.zip, AGR_IMA_01_INDEPENDENT_AUDIT.zip, ReportTester-1.html. Исторические сводки доступны только как производные сведения. Локальное исполнение запрещено. Workflow наблюдались только по метаданным.

- [Excel Formula Cycle Check](https://github.com/ic8812825-maker/chatgpt.com-codex/actions/runs/46180578876): Set up job, Run actions/checkout@v4, Run actions/setup-python@v5, Install dependency, Verify no circular formula dependencies, Post Run actions/setup-python@v5, Post Run actions/checkout@v4, Complete job
- [Lyapunov Audit CI](https://github.com/ic8812825-maker/chatgpt.com-codex/actions/runs/46180578828): Set up job, Run actions/checkout@v4, Run actions/setup-python@v5, Compile Python sources, Run full Lyapunov audit, Run ALE unit/stress test suite, Post Run actions/setup-python@v5, Post Run actions/checkout@v4, Complete job

Подтверждения запуска AGR-IMA в этих шагах нет. Доступ к настройкам и конфигурации защиты не требуется. Нормативная логика и пользовательский контент сохранены.
