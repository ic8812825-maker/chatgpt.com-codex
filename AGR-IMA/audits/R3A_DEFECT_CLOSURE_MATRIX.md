# Матрица дефектов R3A

Для всех строк исходный недостаток подтверждён статически. Исправления специфицированы, реализованы и прочитаны повторно. TESTED = NOT_RUN; CLOSED ожидает разрешённых регрессий и внешнего обзора. Первые шесть исходных контрпримеров сохраняются в [baseline](R3A_INDEPENDENT_BASELINE.md).

| ID | Контрпример | Модули | Исправление | Регрессия | Остаточное ограничение |
|---|---|---|---|---|---|
| R3A-D01 | Сиротский pending длится после полного H↓ | cost_model, phase_transition | Replay и владелец активной позиции | test_expense_lifecycle; test_phase_transitions | Импортная непрозрачная оценка блокирует переворот |
| R3A-D02 | observe на FLAT принимал g+100 | capital_ledger, capital_events | observe только переоценивает; typed event выводит g из исполнения | test_capital_provenance; test_event_conservation | Корневой снимок требует внешней проверки |
| R3A-D03 | Release с последующим переиспользованием ключа | cost_model | RELEASED терминален, ревизия и release имеют запись | test_expense_lifecycle | Достоверность причины отмены зависит от источника |
| R3A-D04 | Гипотетический A при фактически достижимом F влиял на денежный лимит без отдельного имени политики | eligibility, price_geometry | Четыре множества, независимые денежные режимы | test_scenario_separation | Legacy остаётся умолчанием; выбор владельца открыт |
| R3A-D05 | Активная старая пара с неизвестным признанием C | phase_transition, nominal_transition, be_model | Явное доказательство прежнего C и границы U | test_nominal_cost_boundaries; test_nominal_event_equivalence | Историческая атрибуция требует источника |
| R3A-D06 | 15300 комбинаций описывали номинал без полной событийной сетки | reference/, tests/ | Событийные, фазовые, денежные и мутационные контрпримеры | test_r3a_phase_grid; test_r3a_boundaries | Конечная сетка, запуск ожидается |
| R3A-D07 | SLIPPAGE из отклонения fill мог прийти позже самостоятельной проводкой | capital_events, phase_transition | Ценовые расходы признаются только на fill с явной атрибуцией | test_price_cost_cannot_be_posted_as_a_delayed_standalone_debit | Внешние сборы требуют отдельно согласованной категории и источника |
| R3A-D08 | OTHER с ключом round_trip и суммой C принимался как доказательство номинального режима | phase_transition | Типизированная запись должна иметь категорию NOMINAL и не привязываться к ноге | test_wrong_category_cannot_attest_existing_nominal_cost | Для непрозрачного импорта проверяется явно объявленный checkpoint |

Доказательные основания для R3A-D01/D03 — [replay](R3A_EXPENSE_REPLAY_CERTIFICATE.md); для D02/D07 — [инвариант](R3A_CAPITAL_CONSERVATION_CERTIFICATE.md); для D04 — [достижимость](R3A_REACHABILITY_CERTIFICATE.md); для D05/D08 — [границы](R3A_NOMINAL_EVENT_RECONCILIATION.md); для D06 — [матрица покрытия](R3A_REGRESSION_COVERAGE_MATRIX.md).
