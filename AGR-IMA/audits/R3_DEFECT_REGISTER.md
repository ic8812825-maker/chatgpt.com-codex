# Дефекты статического аудита R3

| ID | Значимость | Контрпример | Модуль | Исправление | Регрессия |
|---|---|---|---|---|---|
| R3-D01 | высокая | H закрыта, ожидаемая комиссия 40 сохраняется на H в k | phase_transition, cost_model, capital_ledger | Журнал атрибуции сохраняет владельца оценки. После полного закрытия требуется снять оценку или провести факт. | test_closed_leg_cannot_leave_a_scoped_liquidation_charge |
| R3-D02 | средняя | nominal_be получает кортеж вместо LotPair и ранее выдавал AttributeError | be_model | Вход проверяется, отказ ContractError. | test_nominal_be_rejects_invalid_pair |
| R3-D03 | средняя | transition получает строку вместо Event | phase_transition | Вход проверяется до обработки и даёт ContractError. Массивы события фиксируются. | test_closed_leg_cannot_leave_a_scoped_liquidation_charge |

Статус всех записей FIX_IMPLEMENTED, проверено статически, FIX_TESTED = NOT_RUN. Исторические дефекты R2A имеют прежние статусы.
