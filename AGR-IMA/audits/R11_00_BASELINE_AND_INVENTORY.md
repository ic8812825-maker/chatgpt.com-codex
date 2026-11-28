# База R11

Удалённый HEAD `19f28dcb8b3d485b7470d2e87d4bed59e33445e8` совпал с заданием. Полное дерево закреплено по SHA: 382 файлов и 908000 байт. Инвентаризация не означает, что каждому старому утверждению присвоен новый статус. Содержательно сверены исходный контракт, отчёты FIA, все обнаруженные материалы R10 и зависимые модули R7/R9. Происхождение R0–R9 связано с [полной инвентаризацией FIA](FIA_00_BASELINE_AND_INVENTORY.md) и [реестром](../releases/RELEASE_REGISTER.md).

- [root](r11_inventory/root.md) — 7
- [agr_ima_math](r11_inventory/agr_ima_math.md) — 17
- [audits](r11_inventory/audits.md) — 178
- [baseline](r11_inventory/baseline.md) — 3
- [contracts](r11_inventory/contracts.md) — 33
- [evidence](r11_inventory/evidence.md) — 9
- [historical](r11_inventory/historical.md) — 4
- [reference](r11_inventory/reference.md) — 53
- [releases](r11_inventory/releases.md) — 1
- [research](r11_inventory/research.md) — 41
- [tests](r11_inventory/tests.md) — 36

## R10 после FIA

- [7a8a4a3ceb14a86f46a72af4a7a7612b58d6cd09](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/7a8a4a3ceb14a86f46a72af4a7a7612b58d6cd09) agr-ima(r10-01): freeze finite outcomes and eliminate vacuous actions
- [11bf769284ecad9f8e499cec0fadbea9558db230](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/11bf769284ecad9f8e499cec0fadbea9558db230) agr-ima(r10-01): add corrective graph regression cases
- [385cfa335e02afb3380dbd92978920e8701f44a3](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/385cfa335e02afb3380dbd92978920e8701f44a3) agr-ima(r10-00-01): record corrective baseline and remaining gates
- [b2077aa4748c247e21cda0c68e7b8b2f7b805920](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/b2077aa4748c247e21cda0c68e7b8b2f7b805920) agr-ima(r10-02-03): add immutable identity-aware monetary replay
- [7b2b75bbaee99cea1e6a8d8cbff81c12089d9ca5](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/7b2b75bbaee99cea1e6a8d8cbff81c12089d9ca5) agr-ima(r10-02-03): add identity and monetary replay regressions
- [6b2ac5262dfd8e145ed0d24fd45c253b06ea9a8b](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/6b2ac5262dfd8e145ed0d24fd45c253b06ea9a8b) agr-ima(r10-02-03): document replay proof and trust boundaries
- [57b3bd389fab99a8d261d1b24d534c931dff006d](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/57b3bd389fab99a8d261d1b24d534c931dff006d) agr-ima(r10-04): certify derived event snapshots without safety promotion
- [2f93c1d46da90b70b5c99a86b8ae449379390f76](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/2f93c1d46da90b70b5c99a86b8ae449379390f76) agr-ima(r10-04): add forged-state and intermediate-risk regressions
- [19f28dcb8b3d485b7470d2e87d4bed59e33445e8](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/19f28dcb8b3d485b7470d2e87d4bed59e33445e8) agr-ima(r10-04): document conditional certificate proof and limitations

Исторические оригиналы NC18, IMA01 и торговый отчёт отсутствуют. Стадии публикуются только внутри AGR-IMA. Торговля закрыта.

- [Lyapunov Audit CI](https://github.com/ic8812825-maker/chatgpt.com-codex/actions/runs/46185601445): Set up job, Run actions/checkout@v4, Run actions/setup-python@v5, Compile Python sources, Run full Lyapunov audit, Run ALE unit/stress test suite, Post Run actions/setup-python@v5, Post Run actions/checkout@v4, Complete job
- [Excel Formula Cycle Check](https://github.com/ic8812825-maker/chatgpt.com-codex/actions/runs/46185601440): Set up job, Run actions/checkout@v4, Run actions/setup-python@v5, Install dependency, Verify no circular formula dependencies, Post Run actions/setup-python@v5, Post Run actions/checkout@v4, Complete job
