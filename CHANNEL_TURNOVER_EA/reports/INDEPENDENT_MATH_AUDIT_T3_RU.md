# Независимый математический аудит — ТЗ №3
Предпосылки: A=1, K=1, P1=0; fills точно в точках; Stop=0.70, Limit=1.00; spread/costs/swap/slippage/gaps=0. PnL=direction×volume×(exit-entry). Для иных A,K все значения умножаются на KA.

## Геометрия T1–T6
| Сценарий | T1 | T2 | T3 | T4 | T5 | T6 |
|---|---:|---:|---:|---:|---:|---:|
| UP_REV | 0 | 1 | 0 | 1 | 0 | 1 |
| UP_CONT | 0 | 1 | 2 | 1 | 2 | 1 |
| DOWN_REV | 0 | -1 | 0 | -1 | 0 | -1 |
| DOWN_CONT | 0 | -1 | -2 | -1 | -2 | -1 |

Проверены 4 траектории × A={1,10,100,250,1000} до T20: каждый соседний шаг A; Tn=Tn-2 для n≥4; рабочая ширина A. Integer ticks не накапливают double drift.

## Финансовый пересчёт
T2: закрытый loser=-1.00KA realized; survivor=+1.00KA floating; actual total=0.00KA.
T3: новые fills имеют нулевой PnL; survivor floating=0 в reversal, +2KA в continuation. Actual total=-1.00KA reversal, +1.00KA continuation.
T4: закрываемая BIG имеет +1.00KA; SMALL имеет -0.70KA; реализованное приращение +0.30KA. Сохраняемая BIG floating=+1.00KA. С учётом T2: realized=-0.70KA, floating=+1.00KA, total=+0.30KA.

| Сценарий | T3 actual | T4 actual | T5 actual possibilities | T6 actual possibilities |
|---|---:|---:|---:|---:|
| UP_REV | -1.00 | +0.30 | -0.40 | -1.10 / +0.90 |
| UP_CONT | +1.00 | +0.30 | -0.40 / +1.60 | -1.10 / +0.90 |
| DOWN_REV | -1.00 | +0.30 | -0.40 | -1.10 / +0.90 |
| DOWN_CONT | +1.00 | +0.30 | -0.40 / +1.60 | -1.10 / +0.90 |

FOUR_SCENARIOS ledger исключает T2 loss. Его значения равны actual+1.00KA: T3 0/+2; T4 +1.30; T5 +0.60/+2.60; T6 -0.10/+1.90. Арифметической ошибки в опубликованных агрегатах при заявленных предпосылках не найдено.

## Экспозиция и пределы
На T3 continuation gross=2.70 lots, net=±0.70 lots. Gross не равен net и ни один из них не равен денежному риску без contract/tick value/conversion/margin data. Закрытие переносит PnL из floating в realized, не создаёт прибыль. +0.70 — локальное изменение floating конкретной тройки; +0.30 — конкретное realized закрытие, не универсальное приращение цикла. Единственная таблица T4+ невозможна без решения OPEN-03.