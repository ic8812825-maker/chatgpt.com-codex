#ifndef CTN_INSTANCE_MQH
#define CTN_INSTANCE_MQH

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
   if(ticket==0 || !PositionSelectByTicket(ticket)) return false;
   return (PositionGetString(POSITION_SYMBOL)==symbol &&
           (ulong)PositionGetInteger(POSITION_MAGIC)==magic);
}

// Отложенный ордер принадлежит только экземпляру, который обслуживает данный символ.
bool CTN_IsInstanceOrder(const ulong ticket,const string symbol,const ulong magic)
{
   if(ticket==0 || !OrderSelect(ticket)) return false;
   return (OrderGetString(ORDER_SYMBOL)==symbol &&
           (ulong)OrderGetInteger(ORDER_MAGIC)==magic);
}

#endif
