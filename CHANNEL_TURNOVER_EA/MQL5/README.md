# MQL5 scaffold

The EA entry point is:

`Experts/ChannelTurnoverEA/ChannelTurnoverEA.mq5`

The current source is intentionally non-trading. It contains no calls to open, close, modify, or delete trades. The domain, channel and math headers contain pure types/calculations only.

- `Include/CT_Types.mqh` — domain types.
- `Include/CT_Channel.mqh` — validation of supplied channel point geometry.
- `Include/CT_Math.mqh` — signed exposure, per-position gross/net PnL, and Realized/Floating ledger calculations.
- `Scripts/CT_Math_SelfTest.mq5` — non-trading assertion script for the math module; run manually in MetaTrader 5 after compiling.
- `Scripts/CT_Channel_SelfTest.mq5` — non-trading geometry tests for all four supplied trajectories, equal adjacent steps, invalid inputs, and point-sequence bounds.

See `docs/MATH_MODULE_CONTRACT_AND_TESTS_RU.md` for formulas and limitations. The geometry model conflict is documented in `docs/SPEC_CONSISTENCY_AND_FIXES_RU.md` and remains OPEN-01.

## Install

Copy `Experts/ChannelTurnoverEA/` into the terminal's `MQL5/Experts/` directory, then compile the EA in MetaEditor. Compilation has not been executed as part of this repository write.

## Activation policy

`REAL_TRADING_ALLOWED=NO`. The input `EnableTrading` is not a permission to trade; the code remains non-trading until the mathematical and operational open items are resolved, the full implementation is independently reviewed, and a separate explicit authorization is given.
