# Контракт трёхпозиционной книги

T1: одновременно BUY 1.00 + SELL 1.00. Если P2>P1: закрыть SELL 1.00, сохранить BUY 1.00, открыть BUY 0.20 + SELL 0.90. Если P2<P1: закрыть BUY 1.00, сохранить SELL 1.00, открыть SELL 0.20 + BUY 0.90. После T2 остаются ровно три позиции без закрытий/изменений/переоткрытий до T3 включительно.

## Q
Q_directional измеряется вдоль T1→T2 и всегда +0.30:
- вверх: BUY 1.00 + BUY 0.20 − SELL 0.90 = +0.30;
- вниз: SELL 1.00 + SELL 0.20 − BUY 0.90 = +0.30.
Q_market — signed exposure относительно роста цены (BUY=+, SELL=−): +0.30 при первом движении вверх, −0.30 при первом движении вниз. Q_market=sign(P2−P1)·Q_directional.

## Ledger
При s=sign(P2−P1), x=P−P2: realized close=−KA; floating kept=K(A+sx); floating new pair=−0.70Ksx; полный gross G=0.30Ksx. В T2 G=0; возврат к T1 даёт −0.30KA. Расходы учитываются один раз. REAL_TRADING_ALLOWED=NO.
