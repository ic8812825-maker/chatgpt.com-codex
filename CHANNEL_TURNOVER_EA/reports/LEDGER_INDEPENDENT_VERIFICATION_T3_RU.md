# Независимая проверка ledger — ТЗ №3
Проектная формула: TOTAL=REALIZED_GROSS+FLOATING_GROSS-COSTS. Реализованный результат — закрытые части; floating — только открытый остаток каждой логической позиции.

DEAL_PROFIT, DEAL_COMMISSION, DEAL_SWAP, DEAL_FEE должны храниться раздельно и дедуплицироваться по DEAL_TICKET. POSITION_PROFIT и POSITION_SWAP — отдельные поля позиции; не добавлять swap второй раз, если выбранный источник уже его включает. Нельзя одновременно суммировать deal realized и тот же PnL из snapshot. Partial close отражается отдельными deals; остаток остаётся floating. INOUT/OUT_BY, reversal, сделки без обычного Position ID и валютная конвертация требуют отдельных правил.

Если поля — signed cashflows, отрицательные commission/swap/fee являются charges, положительные rebates уменьшают net costs. Формула Σmax(0,-component) теряет rebates. Рекомендуется хранить CHARGES и REBATES отдельно, NET_COSTS=CHARGES-REBATES; NET_COSTS может быть отрицательным. Внешние account charges без position ID не приписывать стратегии без атрибуционного правила.

Ledger не доказан для брокера: нет sample history, sign validation, exact gross floating source, currency conversion, external charges, rebate policy и теста сверки с balance/equity. Теоретическая формула не является подтверждением фактической бухгалтерии.