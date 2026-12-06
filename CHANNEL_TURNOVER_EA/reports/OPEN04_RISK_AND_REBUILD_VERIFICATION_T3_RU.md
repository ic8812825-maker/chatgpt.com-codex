# OPEN-04: проверка перестройки A/B/C
Исходная тройка: BIG 1.00 + BIG 1.00 + SMALL 0.70 = gross 2.70. Новая пара =1.70. Open-first A временно даёт 5 позиций, gross 4.40; после close BIG+SMALL остаётся gross 2.70. Gross volume — сумма модулей, не net exposure.

| Вариант | Порядок | Промежуточное состояние | Отказ |
|---|---|---|---|
| A | open pair, затем close old roles | до 5 позиций / 4.40 gross | close reject оставляет повышенную книгу |
| B | close old roles, затем open pair | после closes временно одна BIG (1.00 gross) | open reject оставляет нарушенную стратегию |
| C | staged action-confirm-snapshot | зависит от шага; при opens-first до 4.40 | не атомарен; нужны решения на каждом шаге |

Отклонение любого open может оставить одиночный fill. Отказ одного close после двух успешных opens оставляет 4 позиции или больше в зависимости от предыдущих фактов. Timeout с неизвестным результатом не повторять до read-only reconciliation. Restart после каждого действия требует сверки orders/deals/positions и durable journal.

Значение 4.40 из OPEN04 корректно как gross при A/open-first. Оно не является net exposure или margin. Без лимита gross, margin headroom, max floating loss, symbol contract specs и owner policy нельзя объявить A/B/C безопасным. Никакой порядок не выбран.