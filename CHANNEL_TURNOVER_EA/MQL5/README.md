# MQL5 scaffold

The EA entry point is:

`Experts/ChannelTurnoverEA/ChannelTurnoverEA.mq5`

The current source is intentionally non-trading. It contains no calls to open, close, modify, or delete trades. The domain and channel headers are pure types/helpers only.

## Install

Copy `Experts/ChannelTurnoverEA/` into the terminal's `MQL5/Experts/` directory, then compile the EA in MetaEditor. Compilation has not been executed as part of this repository write.

## Activation policy

`REAL_TRADING_ALLOWED=NO`. The input `EnableTrading` is not a permission to trade; the code remains non-trading until the mathematical and operational open items are resolved, the full implementation is independently reviewed, and a separate explicit authorization is given.
