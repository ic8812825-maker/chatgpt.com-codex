# PLAN-008 — Полный PnL-профиль и корректное определение Q

Статус: VERIFIED для идеализированной линейной модели; broker validation NOT_ESTABLISHED. REAL_TRADING_ALLOWED=NO.

## 1. Конструкция
T1: BUY 1.00 + SELL 1.00. При P2>P1 закрыть SELL, оставить BUY, открыть BUY 0.20 + SELL 0.90. При P2<P1 закрыть BUY, оставить SELL, открыть SELL 0.20 + BUY 0.90. После T2 три неизменные позиции до T3 включительно.

## 2. Два определения Q
Q_directional измеряется вдоль первоначального движения T1→T2 и всегда **+0.30**:
- вверх: BUY 1.00 + BUY 0.20 − SELL 0.90 = +0.30;
- вниз: SELL 1.00 + SELL 0.20 − BUY 0.90 = +0.30.

Q_market — обычная signed exposure (BUY=+, SELL=−):
- вверх: +1.00 +0.20 −0.90 = +0.30;
- вниз: −1.00 −0.20 +0.90 = −0.30.
Q_market=s·Q_directional, s=sign(P2−P1). Прежнее Q=+0.30/−0.30 относилось к Q_market, а не к направленному Q пользователя.

## 3. Полный gross ledger
A=|P2−P1|; s=sign(P2−P1); x=P−P2; K>0 — стоимость единицы цены для 1.00 лота.
- realized закрытой ноги: −KA;
- floating сохранённой ноги: K(A+sx);
- floating BUY/SELL новой пары суммарно: −0.70Ksx.
Итого G=−KA+K(A+sx)−0.70Ksx=**0.30Ksx**. В T2 (x=0) G=0 до расходов.

## 4. Продолжение, разворот и BE
**T1→T2 вверх (s=+1):** G=0.30K(P−P2). P2 — gross BE; выше P2 gross profit; ниже P2 gross loss. Возврат к P1=P2−A: G=−0.30KA (не BE). При P3=P2−B: G=−0.30KB.

**T1→T2 вниз (s=−1):** G=0.30K(P2−P). P2 — gross BE; ниже P2 gross profit; выше P2 gross loss. Возврат к P1=P2+A: G=−0.30KA (не BE). При P3=P2−B: G=+0.30KB.

Таким образом, прибыль даёт продолжение первоначального движения; движение против него убыточно. T2 — только gross BE до расходов, а не гарантированный net BE.

## 5. Net BE и расходы
N(P)=0.30Ksx−C(P)+S(P). C содержит только расходы, не отражённые в фактических fills/mark prices; S — чистые начисления. При постоянных C,S: x_BE=(C−S)/(0.30K·s), то есть net BE смещён в сторону первоначального движения. Spread/slippage, уже включённые в fills/quotes, повторно не вычитать; комиссии и FX учитывать ровно один раз.

## 6. Границы
A и B независимы. T3 endpoint включён; цен за T3 нет. Не подтверждены реальные Bid/Ask, fills, commissions, swap, slippage, FX, margin, stop-out и account-wide BE. REAL_TRADING_ALLOWED=NO.
