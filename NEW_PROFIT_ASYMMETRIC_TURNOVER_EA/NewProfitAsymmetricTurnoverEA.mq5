#property strict
#property version   "0.10"
#property description "Наблюдательный каркас NEW PROFIT ASYMMETRIC TURNOVER EA. Торговые операции не выполняются."

input ulong InpMagicNumber = 26012201;
input bool  InpEnableTrading = false; // Резервный флаг. Торговая логика ещё не реализована.
input bool  InpLogEachTick = false;

struct BasketSnapshot
{
   int      positions;
   int      buy_positions;
   int      sell_positions;
   double   buy_volume;
   double   sell_volume;
   double   net_volume;
   double   floating_profit;
   double   floating_swap;
   double   floating_total;
};

ENUM_ACCOUNT_MARGIN_MODE g_account_mode;
bool g_is_hedging = false;
datetime g_last_log_bar = 0;

//+------------------------------------------------------------------+
//| Human-readable account margin mode                               |
//+------------------------------------------------------------------+
string AccountModeToString(const ENUM_ACCOUNT_MARGIN_MODE mode)
{
   switch(mode)
   {
      case ACCOUNT_MARGIN_MODE_RETAIL_HEDGING: return "HEDGING";
      case ACCOUNT_MARGIN_MODE_RETAIL_NETTING: return "NETTING";
      case ACCOUNT_MARGIN_MODE_EXCHANGE:       return "EXCHANGE";
   }
   return "UNKNOWN";
}

//+------------------------------------------------------------------+
//| Collect only positions belonging to this chart symbol and magic  |
//+------------------------------------------------------------------+
void CollectBasket(BasketSnapshot &snapshot)
{
   snapshot.positions       = 0;
   snapshot.buy_positions   = 0;
   snapshot.sell_positions  = 0;
   snapshot.buy_volume      = 0.0;
   snapshot.sell_volume     = 0.0;
   snapshot.net_volume      = 0.0;
   snapshot.floating_profit = 0.0;
   snapshot.floating_swap   = 0.0;
   snapshot.floating_total  = 0.0;

   const int total = PositionsTotal();
   for(int i = 0; i < total; ++i)
   {
      const ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;

      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;

      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber)
         continue;

      const ENUM_POSITION_TYPE type =
         (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      const double volume = PositionGetDouble(POSITION_VOLUME);
      const double profit = PositionGetDouble(POSITION_PROFIT);
      const double swap   = PositionGetDouble(POSITION_SWAP);

      snapshot.positions++;
      snapshot.floating_profit += profit;
      snapshot.floating_swap   += swap;

      if(type == POSITION_TYPE_BUY)
      {
         snapshot.buy_positions++;
         snapshot.buy_volume += volume;
      }
      else if(type == POSITION_TYPE_SELL)
      {
         snapshot.sell_positions++;
         snapshot.sell_volume += volume;
      }
   }

   snapshot.net_volume     = snapshot.buy_volume - snapshot.sell_volume;
   snapshot.floating_total = snapshot.floating_profit + snapshot.floating_swap;
}

//+------------------------------------------------------------------+
//| Print an auditable account/basket snapshot                        |
//+------------------------------------------------------------------+
void LogSnapshot(const string reason)
{
   BasketSnapshot basket;
   CollectBasket(basket);

   MqlTick tick;
   const bool has_tick = SymbolInfoTick(_Symbol, tick);

   string quote = "Bid/Ask unavailable";
   if(has_tick)
      quote = StringFormat("Bid=%.*f Ask=%.*f",
                           (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS),
                           tick.bid,
                           (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS),
                           tick.ask);

   PrintFormat("[%s] %s | mode=%s | magic=%I64u | positions=%d "
               "BUY=%d/%.2f SELL=%d/%.2f net=%.2f "
               "floating_profit=%.2f swap=%.2f floating_total=%.2f | %s",
               reason, _Symbol, AccountModeToString(g_account_mode),
               InpMagicNumber, basket.positions,
               basket.buy_positions, basket.buy_volume,
               basket.sell_positions, basket.sell_volume,
               basket.net_volume, basket.floating_profit,
               basket.floating_swap, basket.floating_total, quote);
}

//+------------------------------------------------------------------+
//| Expert initialization                                             |
//+------------------------------------------------------------------+
int OnInit()
{
   g_account_mode = (ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE);
   g_is_hedging = (g_account_mode == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);

   Print("NEW PROFIT ASYMMETRIC TURNOVER EA: наблюдательный каркас запускается.");
   PrintFormat("Режим счёта: %s", AccountModeToString(g_account_mode));

   if(!g_is_hedging)
   {
      Print("ОШИБКА: для этой версии требуется счёт Hedging. Инициализация остановлена.");
      return INIT_FAILED;
   }

   if(InpEnableTrading)
   {
      Print("БЕЗОПАСНОСТЬ: InpEnableTrading=true, но торговые правила и исполнение "
            "ещё не реализованы. Советник остаётся в режиме наблюдения; "
            "торговые запросы не отправляются.");
   }
   else
   {
      Print("Режим наблюдения: InpEnableTrading=false. Торговые запросы отключены.");
   }

   LogSnapshot("INIT");
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization                                           |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   LogSnapshot("DEINIT");
   PrintFormat("Советник остановлен. reason=%d", reason);
}

//+------------------------------------------------------------------+
//| Tick handler: monitoring only                                    |
//+------------------------------------------------------------------+
void OnTick()
{
   if(InpLogEachTick)
   {
      LogSnapshot("TICK");
      return;
   }

   const datetime current_bar = iTime(_Symbol, PERIOD_CURRENT, 0);
   if(current_bar == 0 || current_bar == g_last_log_bar)
      return;

   g_last_log_bar = current_bar;
   LogSnapshot("BAR");
}

//+------------------------------------------------------------------+
//| Trade event: refresh inventory after account trade transactions  |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
{
   // Никаких торговых действий здесь не выполняется.
   LogSnapshot("TRADE_TRANSACTION");
}
