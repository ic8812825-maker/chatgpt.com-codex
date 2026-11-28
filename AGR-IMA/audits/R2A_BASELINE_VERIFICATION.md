# Проверка исходного состояния R2A

Ветка `work` указывает на ожидаемый `b24f4654474f9d5efa23a10838809604684b6618`. GitHub compare подтверждает последовательность непосредственных переходов. Для каждого перехода один коммит вперёд и ноль назад.

## R0

`d81c048bac82e7d8fd5e5c872d68a96e6983927f` → [`7173fe767b620caf8ec4e9163c2ffd376b934c33`](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/7173fe767b620caf8ec4e9163c2ffd376b934c33)

- added `AGR-IMA/EXECUTION_POLICY.md`
- added `AGR-IMA/PROJECT_CONTRACT.md`
- added `AGR-IMA/README.md`
- added `AGR-IMA/SOURCE_REGISTER.md`
- added `AGR-IMA/STATUS.md`
- added `AGR-IMA/baseline/REPOSITORY_SNAPSHOT.md`

## R1

`7173fe767b620caf8ec4e9163c2ffd376b934c33` → [`762ec65fbb867e2f5fe27c1acb2d72ef61206c3a`](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/762ec65fbb867e2f5fe27c1acb2d72ef61206c3a)

- modified `AGR-IMA/STATUS.md`
- added `AGR-IMA/contracts/ACCEPTANCE_RULES.md`
- added `AGR-IMA/contracts/BE_DEFINITIONS.md`
- added `AGR-IMA/contracts/DRAWDOWN_INVARIANT.md`
- added `AGR-IMA/contracts/LOT_GEOMETRY.md`
- added `AGR-IMA/contracts/MONEY_CONSERVATION.md`
- added `AGR-IMA/contracts/PRICE_GEOMETRY.md`
- added `AGR-IMA/releases/RELEASE_REGISTER.md`

## R2

`762ec65fbb867e2f5fe27c1acb2d72ef61206c3a` → [`b24f4654474f9d5efa23a10838809604684b6618`](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/b24f4654474f9d5efa23a10838809604684b6618)

- modified `AGR-IMA/STATUS.md`
- added `AGR-IMA/audits/DEFECT_REGISTER.md`
- added `AGR-IMA/audits/IMA01_FINDINGS.md`
- added `AGR-IMA/audits/IMA02_RECONCILIATION.md`
- added `AGR-IMA/audits/PROOF_REGISTER.md`
- added `AGR-IMA/baseline/AGR_NC18_SOURCE_STATUS.md`
- added `AGR-IMA/baseline/IMA01_SOURCE_STATUS.md`
- modified `AGR-IMA/releases/RELEASE_REGISTER.md`

**OUTSIDE_PROJECT_CHANGES = 0** для каждого из R0–R2.

## Опубликованные документы на исходном HEAD

- `EXECUTION_POLICY.md`
- `PROJECT_CONTRACT.md`
- `README.md`
- `SOURCE_REGISTER.md`
- `STATUS.md`
- `audits/DEFECT_REGISTER.md`
- `audits/IMA01_FINDINGS.md`
- `audits/IMA02_RECONCILIATION.md`
- `audits/PROOF_REGISTER.md`
- `baseline/AGR_NC18_SOURCE_STATUS.md`
- `baseline/IMA01_SOURCE_STATUS.md`
- `baseline/REPOSITORY_SNAPSHOT.md`
- `contracts/ACCEPTANCE_RULES.md`
- `contracts/BE_DEFINITIONS.md`
- `contracts/DRAWDOWN_INVARIANT.md`
- `contracts/LOT_GEOMETRY.md`
- `contracts/MONEY_CONSERVATION.md`
- `contracts/PRICE_GEOMETRY.md`
- `releases/RELEASE_REGISTER.md`

Первичные архивы NC18, IMA01 и исторический отчёт отсутствуют в проверенном дереве AGR-IMA. Имеются сводки владельца и производные записи R0–R2. Достоверность исходных контрольных сумм, содержимого архивов и привязки 467,20 USD к историческому событию открыта.

Прочитаны все шесть контрактов. Требуют уточнения фазы и базы BE, атрибуция расходов полного цикла и ликвидации, различие скалярной допустимости и ядра полного состояния, границы применимости абстрактного дерева A/F. Статус R2 называет R3 следующим этапом. Задание владельца вводит обязательную проверку R2A перед R3.

## Исполнение

- [Excel Formula Cycle Check](https://github.com/ic8812825-maker/chatgpt.com-codex/actions/runs/46147132611) — completed/success.
- [Lyapunov Audit CI](https://github.com/ic8812825-maker/chatgpt.com-codex/actions/runs/46147132696) — completed/success.

В документации R0–R2 запуск автоматических тестов AGR-IMA не зарегистрирован. Перечисленные запуски GitHub не подтверждают тесты AGR-IMA. LIVE_TRADING_APPROVAL = CLOSED.
