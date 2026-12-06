# Детерминированные сценарии проверки спецификации ТЗ №2

**Статус:** тест-план/ожидаемые реакции; это не отчёт о выполненном прогоне.  
**MetaEditor/MT5:** не запускались. Ни один сценарий не объявляется PASS.

## 1. Геометрия и роли

Использовать T1=100, A=10:
- UP_REV: 100,110,100,110,100,110,100 (T1–T7);
- UP_CONT: 100,110,120,110,120,110,120;
- DOWN_REV: 100,90,100,90,100,90,100;
- DOWN_CONT: 100,90,80,90,80,90,80.

Ожидания:
- каждый соседний шаг |ΔP|=10;
- T3 соответствует развороту/продолжению;
- T4=T2, T5=T3, T6=T2, T7=T3;
- role resolver должен вернуть AMBIGUOUS на T4 при равной удалённости двух больших позиций; запрещено выбирать по PnL.

## 2. События пары

Каждый сценарий проигрывается на одном и том же детерминированном event log:
1. STOP deal full → LIMIT deal full;
2. LIMIT full → STOP full;
3. STOP partial → STOP remaining partial → LIMIT full;
4. LIMIT partial → LIMIT remaining partial → STOP full;
5. STOP full → LIMIT partial;
6. LIMIT full → STOP partial;
7. STOP full → LIMIT rejected;
8. LIMIT full → STOP rejected;
9. STOP full → LIMIT remains active;
10. delayed DEAL_ADD after later ORDER_UPDATE;
11. duplicate DEAL_ADD same deal ticket;
12. terminal restart after first fill and before second;
13. gap crosses L, only one order fills;
14. cancel residual rejected.

Ожидаемая реакция: пока оба target volume не подтверждены уникальными deals и остатки не разрешены, pair incomplete; старые позиции не закрывать; следующую пару не выставлять; одиночную позицию не компенсировать автоматически. При неоднозначном/отклонённом остатке ERROR_RECOVERY.

## 3. Протоколы перестройки

Для A/B/C моделировать:
- первая операция успешна, вторая отклонена;
- первая операция timeout, но фактически исполнена на сервере;
- close #1 успешен, close #2 rejected;
- открытие новой позиции rejected;
- рестарт после каждой операции;
- duplicate transaction callback;
- серверная книга отличается от локального журнала.

Ожидания: операция не повторяется без read-only reconciliation; REBUILT не возникает; неизвестная книга → ERROR_RECOVERY.

## 4. OPEN-08 сценарии

- терминал stop/restart;
- ручное закрытие каждой из трёх позиций;
- ручное удаление каждого pending;
- disconnect/reconnect;
- недостаток маржи;
- неизвестная позиция;
- неизвестный pending;
- mismatch journal/server;
- stop-out/внешняя сделка;
- устаревшая котировка;
- режим счёта NETTING/EXCHANGE.

Ожидания: read-only snapshot, журнал причины, запрет новых операций; никакой автоматической ликвидации или восстановления без явного правила.

## 5. A и свойства символа

- A=0, отрицательный, NaN, Inf;
- tick_size=0/невалиден;
- A не кратно tick_size;
- digits изменился, tick size изменился;
- stops level больше расстояния до pending;
- volume не кратен volume step;
- volatility изменяется при фиксированном A.

Ожидания: конфигурация invalid/ERROR_RECOVERY, если невозможно сохранить исходную геометрию; A не меняется автоматически.

## 6. Ledger

- duplicate deal ticket;
- partial entry/partial exit;
- повторно полученный deal;
- commission/swap/fee на входе и выходе;
- внешний account charge;
- положительный rebate;
- DEAL_UPDATE/DELETE;
- restart после записи deal, до записи aggregate;
- аналитическое исключение первоначального T2 loss.

Ожидания: повторный deal не меняет суммы; realized и floating не пересекаются по объёму; costs учитываются один раз; фактическая база включает T2; adjustment аналитической базы не меняет фактическую.

## 7. Статус проверки

| Уровень | Статус |
|---|---|
| Сценарии описаны | ДА |
| Ожидаемые реакции заданы | ДА, кроме вопросов владельца |
| Тестовый код создан | НЕТ |
| Тесты скомпилированы | НЕ ПРОВЕРЕНО |
| Тесты запущены | НЕТ |
| PASS/FAIL | НЕ ЗАЯВЛЯЕТСЯ |

Перед написанием кода тестового симулятора требуется закрыть D-01/D-03 либо тестировать AMBIGUOUS/ERROR_RECOVERY как единственный допустимый исход при неразрешённой спецификации.
