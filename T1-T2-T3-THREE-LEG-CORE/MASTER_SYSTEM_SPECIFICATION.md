# Главная спецификация — T1–T2–T3 Three-Leg Core

Статус: RESEARCH ONLY · REAL_TRADING_ALLOWED=NO.

## 1. Lifecycle
T1: BUY 1.00 + SELL 1.00. При P2>P1 закрыть SELL 1.00, оставить BUY 1.00, открыть BUY 0.20 + SELL 0.90. При P2<P1 закрыть BUY 1.00, оставить SELL 1.00, открыть SELL 0.20 + BUY 0.90. После подтверждения обоих T2 fills ровно три позиции неизменны до T3 включительно. За T3 не выходим.

## 2. Q: два разных определения
Q_directional, измеренное вдоль первоначального движения T1→T2, всегда +0.30:
- вверх: BUY 1.00 + BUY 0.20 − SELL 0.90 = +0.30;
- вниз: SELL 1.00 + SELL 0.20 − BUY 0.90 = +0.30.

Q_market — обычная signed market exposure (BUY=+, SELL=−):
- вверх: +1.00 +0.20 −0.90 = +0.30;
- вниз: −1.00 −0.20 +0.90 = −0.30.
Q_market=s·Q_directional, s=sign(P2−P1). Это разные системы отсчёта.

## 3. Полный gross ledger
A=|P2−P1|, s=sign(P2−P1), x=P−P2, K>0 — стоимость единицы цены на 1.00 лота.
- realized закрытой исходной ноги: −KA;
- floating сохранённой ноги: K(A+sx);
- floating новой ноги 0.20: +0.20Ksx;
- floating новой ноги 0.90: −0.90Ksx.
Итого G=−KA+K(A+sx)+0.20Ksx−0.90Ksx=**0.30Ksx**. В T2 G=0 до расходов. A и B независимы.

## 4. BE и направления после T2
Если T1→T2 вверх (s=+1): G=0.30K(P−P2); выше P2 gross profit, ниже P2 gross loss, в P2 gross BE. Если T1→T2 вниз (s=−1): G=0.30K(P2−P); ниже P2 gross profit, выше P2 gross loss, в P2 gross BE. Возврат к T1 в обоих случаях G=−0.30KA, НЕ BE. При P3=P2−B: G(P3)=−0.30KsB; значит +0.30KB для первого движения вниз и −0.30KB для первого движения вверх.

## 5. Net ledger
N(P)=0.30Ksx−C(P)+S(P). C — только расходы, ещё не отражённые в фактических fills/mark prices; S — чистые начисления. При постоянных C,S: x_BE=(C−S)/(0.30K·s). Spread/slippage, уже включённые в fills/quotes, повторно не вычитать. Комиссии и FX учитывать один раз.

## 6. Ограничения
Это доказательство только идеальной линейной модели с постоянным K. Не доказаны broker fills, Bid/Ask, costs, FX, margin, stop-out, partial fills и account-wide BE. REAL_TRADING_ALLOWED=NO.
