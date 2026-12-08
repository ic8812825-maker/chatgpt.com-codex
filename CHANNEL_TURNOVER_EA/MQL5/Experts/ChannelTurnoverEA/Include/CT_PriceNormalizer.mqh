#ifndef CHANNEL_TURNOVER_CT_PRICE_NORMALIZER_MQH
#define CHANNEL_TURNOVER_CT_PRICE_NORMALIZER_MQH
#include "CT_Types.mqh"

enum CT_ChannelStepUnit { CT_STEP_UNDEFINED=0, CT_STEP_PRICE=1, CT_STEP_POINTS=2, CT_STEP_TICKS=3 };
enum CT_PriceRoundMode { CT_ROUND_NEAREST=0, CT_ROUND_DOWN=1, CT_ROUND_UP=2 };

struct CT_SymbolPriceSpec {
   string symbol;
   double point;
   double tick_size;
   int digits;
   double volume_step;
   datetime captured_at;
};

bool CT_ReadSymbolPriceSpec(const string symbol,CT_SymbolPriceSpec &spec)
{
   if(symbol=="") return false;
   spec.symbol=symbol;
   spec.point=SymbolInfoDouble(symbol,SYMBOL_POINT);
   spec.tick_size=SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_SIZE);
   spec.digits=(int)SymbolInfoInteger(symbol,SYMBOL_DIGITS);
   spec.volume_step=SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP);
   spec.captured_at=TimeCurrent();
   return (spec.point>0.0 && spec.tick_size>0.0 && spec.volume_step>0.0 && spec.digits>=0);
}

bool CT_ConvertChannelStep(const double value,const CT_ChannelStepUnit unit,
                           const CT_SymbolPriceSpec &spec,double &price_distance)
{
   price_distance=0.0;
   if(!MathIsValidNumber(value) || value<=0.0 || spec.point<=0.0 || spec.tick_size<=0.0)
      return false;
   if(unit==CT_STEP_PRICE) price_distance=value;
   else if(unit==CT_STEP_POINTS) price_distance=value*spec.point;
   else if(unit==CT_STEP_TICKS) price_distance=value*spec.tick_size;
   else return false;
   return (MathIsValidNumber(price_distance) && price_distance>0.0);
}

bool CT_NormalizePriceToTick(const double raw_price,const CT_SymbolPriceSpec &spec,
                             const CT_PriceRoundMode mode,double &normalized_price)
{
   normalized_price=0.0;
   if(!MathIsValidNumber(raw_price) || spec.tick_size<=0.0 ||
      (mode!=CT_ROUND_NEAREST && mode!=CT_ROUND_DOWN && mode!=CT_ROUND_UP)) return false;
   double units=raw_price/spec.tick_size;
   if(mode==CT_ROUND_DOWN) units=MathFloor(units+1e-10);
   else if(mode==CT_ROUND_UP) units=MathCeil(units-1e-10);
   else units=MathRound(units);
   normalized_price=NormalizeDouble(units*spec.tick_size,spec.digits);
   double check=normalized_price/spec.tick_size;
   return (MathAbs(check-MathRound(check))<1e-7);
}

bool CT_SymbolPriceSpecUnchanged(const CT_SymbolPriceSpec &old_spec,
                                 const CT_SymbolPriceSpec &current_spec)
{
   if(old_spec.symbol!=current_spec.symbol) return false;
   return (old_spec.point==current_spec.point && old_spec.tick_size==current_spec.tick_size &&
           old_spec.digits==current_spec.digits && old_spec.volume_step==current_spec.volume_step);
}
#endif
