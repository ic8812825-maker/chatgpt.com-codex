#ifndef CHANNEL_TURNOVER_CT_LEDGER_MQH
#define CHANNEL_TURNOVER_CT_LEDGER_MQH
#include "CT_Types.mqh"

// Read-only ledger snapshot. Realized gross and costs are accumulated from deals;
// floating gross and swap from the current matching positions. No FX conversion is invented.
bool CT_BuildAccountLedger(const string symbol,const long magic,const datetime from_time,
                           const CT_PositionRecord &positions[],CT_Ledger &ledger)
{
   ZeroMemory(ledger);
   if(symbol=="" || from_time<=0) return false;
   if(!HistorySelect(from_time,TimeCurrent())) return false;
   const int total=HistoryDealsTotal();
   for(int i=0;i<total;i++)
   {
      ulong deal=HistoryDealGetTicket(i); if(deal==0) continue;
      if(HistoryDealGetString(deal,DEAL_SYMBOL)!=symbol ||
         HistoryDealGetInteger(deal,DEAL_MAGIC)!=magic) continue;
      ledger.realized_gross+=HistoryDealGetDouble(deal,DEAL_PROFIT);
      ledger.costs+=HistoryDealGetDouble(deal,DEAL_COMMISSION);
      ledger.costs+=HistoryDealGetDouble(deal,DEAL_SWAP);
      ledger.costs+=HistoryDealGetDouble(deal,DEAL_FEE);
      ledger.deals_count++;
   }
   for(int p=0;p<ArraySize(positions);p++)
   {
      ledger.floating_gross+=positions[p].profit;
      ledger.costs+=positions[p].swap;
   }
   ledger.total=ledger.realized_gross+ledger.floating_gross+ledger.costs;
   ledger.valid=MathIsValidNumber(ledger.total) && MathIsValidNumber(ledger.costs);
   return ledger.valid;
}
#endif
