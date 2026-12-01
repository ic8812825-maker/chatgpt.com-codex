# План разработки — T1–T2–T3 Three-Leg Core

## Зафиксированная конструкция
T1: BUY 1.00 + SELL 1.00. При T2 выше T1 закрыть SELL, сохранить BUY, добавить BUY 0.20 + SELL 0.90. При T2 ниже T1 закрыть BUY, сохранить SELL, добавить SELL 0.20 + BUY 0.90. После T2 три неизменные позиции до T3 включительно; за T3 не выходить.

## Обязательное Q
Q_directional=+0.30 в обоих случаях: вверх BUY 1.00 + BUY 0.20 − SELL 0.90; вниз SELL 1.00 + SELL 0.20 − BUY 0.90. Обычная signed exposure Q_market=+0.30 вверх и −0.30 вниз при BUY=+, SELL=−. Q_market=sign(P2−P1)·Q_directional.

## Математика
s=sign(P2−P1), x=P−P2, A=|P2−P1|, B=|P3−P2|. Полный gross ledger после T2: G=0.30Ksx. При текущей геометрии P3=P2−B; z=(P2−P)/B∈[0,1], поэтому на всём T2→T3: G(z)=−0.30KsBz. При s=+1 gross PnL монотонно падает от 0 до −0.30KB; при s=−1 растёт от 0 до +0.30KB. A и B независимы: A определяет положение T1, B — длину участка T2→T3. Gross экстремумы только на концах; для net PnL это не доказано при переменных расходах.

## Этапы
- PLAN-008 DONE: полный ledger, определения Q и BE.
- PLAN-009 DONE: геометрический sweep всех промежуточных цен T2→T3 включительно, независимые A/B, обе ориентации; см. reports/PLAN-009_T2_T3_GEOMETRY_SWEEP.md и verification/plan009_t2_t3_geometry_sweep.py.
- PLAN-010 NEXT: net/execution ledger с Bid/Ask, fills, spread, commissions, swap, slippage и FX без двойного учёта; пока без конкретного брокера не объявлять broker-verified.
- PLAN-011: независимые контрпримеры и маржинальная проверка после определения параметров инструмента/счёта.

Торговая реализация не начинается до математического и execution допуска. REAL_TRADING_ALLOWED=NO.
