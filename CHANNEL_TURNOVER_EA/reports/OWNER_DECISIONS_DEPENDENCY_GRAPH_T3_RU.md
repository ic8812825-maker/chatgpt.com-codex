# Решения владельца и зависимости — ТЗ №3
| ID | Решение | Блокирует |
|---|---|---|
| D01 | BIG role на T4+ (старшая/новая/полная owner role table) | уникальный T4–Tn ledger, RoleResolver, infinite recurrence |
| D02 | Одиночный/partial fill, timeout, остаток, policy | pair completion, state machine, recovery |
| D03 | Порядок A/B/C и допустимые промежуточные состояния | rebuild protocol |
| D04 | Источник A, units, price/ticks conversion, rounding | point generator |
| D05 | target vs actual fill, gap/slippage policy | pair completion, ledger |
| D06 | costs/rebates/external charges/currency/gross floating | actual ledger |
| D07 | restart/manual/disconnect recovery permissions | state machine |
| D08 | account/symbol/margin constraints and limits | startup/risk validation |
| D09 | pair completion definition: full child volumes and residual status | REBUILT transition |

D04/D05 нужны для точного fill ledger; D01 нужен для единственного рекурсивного пути; D02/D09 определяют завершение точки; D03 зависит от D02/D08; D06 нужен для фактического PnL; D07 определяет recovery. До решений не реализовывать RoleResolver и торговое исполнение.