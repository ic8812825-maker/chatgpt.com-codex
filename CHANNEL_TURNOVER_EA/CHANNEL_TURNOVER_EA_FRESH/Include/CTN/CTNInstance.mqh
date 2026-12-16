#ifndef CTN_INSTANCE_MQH
#define CTN_INSTANCE_MQH

#include "CTNMarket.mqh"

// Эти объявления нужны и при независимой проверке заголовка.
ulong CTN_GetCycleSequenceContext();
void CTN_LogDiagnostic(const string severity,const string module,
                       const string stage,const string reason,
                       const ulong magic,const string symbol,
                       const ulong cycle_id,const int generation,
                       const ulong order_ticket,const ulong position_id,
                       const string details);

// Устойчивый Magic Number конкретного символа.
// Один базовый StrategyMagic допускается использовать на разных графиках:
// символ включён в хеш, поэтому сделки разных окон получают разные Magic.
ulong CTN_SymbolMagic(const ulong base_magic,const string symbol)
{
   uint seed=(uint)(base_magic ^ (base_magic >> 32));
   uint hash=(uint)2166136261 ^ seed;
   int length=StringLen(symbol);
   for(int i=0;i<length;i++)
   {
      hash^=(uint)StringGetCharacter(symbol,i);
      hash*=(uint)16777619;
   }
   if(hash==0) hash=1;
   return (ulong)hash;
}

// Позиция принадлежит только экземпляру, который обслуживает данный символ.
bool CTN_IsInstancePosition(const ulong ticket,const string symbol,const ulong magic)
{
   if(ticket==0 || !PositionSelectByTicket(ticket))
   {
      CTN_LogDiagnostic("WARN","Instance","IsInstancePosition","POSITION_TICKET_NOT_SELECTABLE",
                        magic,symbol,CTN_GetCycleSequenceContext(),0,0,0,
                        StringFormat("position_ticket=%I64u",ticket));
      return false;
   }
   string actual_symbol=PositionGetString(POSITION_SYMBOL);
   ulong actual_magic=(ulong)PositionGetInteger(POSITION_MAGIC);
   bool matches=(actual_symbol==symbol && actual_magic==magic);
   if(!matches)
      CTN_LogDiagnostic("WARN","Instance","IsInstancePosition","POSITION_SCOPE_MISMATCH",
                        magic,symbol,CTN_GetCycleSequenceContext(),0,0,
                        (ulong)PositionGetInteger(POSITION_IDENTIFIER),
                        StringFormat("position_ticket=%I64u actual_symbol='%s' actual_magic=%I64u expected_symbol='%s' expected_magic=%I64u",
                                     ticket,actual_symbol,actual_magic,symbol,magic));
   return matches;
}

// Отложенный ордер принадлежит только экземпляру, который обслуживает данный символ.
bool CTN_IsInstanceOrder(const ulong ticket,const string symbol,const ulong magic)
{
   if(ticket==0 || !OrderSelect(ticket))
   {
      CTN_LogDiagnostic("WARN","Instance","IsInstanceOrder","ORDER_TICKET_NOT_SELECTABLE",
                        magic,symbol,CTN_GetCycleSequenceContext(),0,ticket,0,
                        StringFormat("order_ticket=%I64u",ticket));
      return false;
   }
   string actual_symbol=OrderGetString(ORDER_SYMBOL);
   ulong actual_magic=(ulong)OrderGetInteger(ORDER_MAGIC);
   bool matches=(actual_symbol==symbol && actual_magic==magic);
   if(!matches)
      CTN_LogDiagnostic("WARN","Instance","IsInstanceOrder","ORDER_SCOPE_MISMATCH",
                        magic,symbol,CTN_GetCycleSequenceContext(),0,ticket,0,
                        StringFormat("actual_symbol='%s' actual_magic=%I64u expected_symbol='%s' expected_magic=%I64u",
                                     actual_symbol,actual_magic,symbol,magic));
   return matches;
}

#endif
