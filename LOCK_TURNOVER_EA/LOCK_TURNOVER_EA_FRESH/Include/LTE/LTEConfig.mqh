#ifndef LTE_CONFIG_MQH
#define LTE_CONFIG_MQH

// LOCK TURNOVER EA — static configuration validation only.
// This module contains no trade requests and no position/order modifications.

struct LTE_StaticConfig
{
   bool   enable_trading;
   bool   real_trading_allowed;
   bool   enable_range_trading;
   ulong  strategy_magic;
   double initial_buy_lots;
   double initial_sell_lots;
   double profit_side_close_lots;
   double loss_side_close_lots;
   double initial_trigger_points;
   double reentry_impulse_points;
   double reentry_retracement_points;
   double reentry_confirmation_points;
};

// Static checks only. Broker-specific volume and margin checks belong to
// LTEMarket.mqh and must be performed separately.
bool LTE_ValidateStaticConfig(const LTE_StaticConfig &config,
                              string &error_message)
{
   error_message = "";

   if(config.strategy_magic == 0)
   {
      error_message = "StrategyMagic must be non-zero.";
      return false;
   }

   if(config.initial_buy_lots <= 0.0 ||
      config.initial_sell_lots <= 0.0)
   {
      error_message = "Initial BUY/SELL volumes must be positive.";
      return false;
   }

   if(config.profit_side_close_lots <= 0.0 ||
      config.loss_side_close_lots <= 0.0)
   {
      error_message = "Partial-close volumes must be positive.";
      return false;
   }

   if(config.profit_side_close_lots >= config.initial_buy_lots ||
      config.loss_side_close_lots >= config.initial_sell_lots)
   {
      error_message = "Partial-close volume must be smaller than its source volume.";
      return false;
   }

   if(config.initial_trigger_points <= 0.0 ||
      config.reentry_impulse_points <= 0.0 ||
      config.reentry_retracement_points <= 0.0 ||
      config.reentry_confirmation_points <= 0.0)
   {
      error_message = "All configured point distances must be positive.";
      return false;
   }

   // These switches are intentionally not interpreted as permission to trade.
   // A separate execution authorization gate is required in a later phase.
   return true;
}

#endif // LTE_CONFIG_MQH
