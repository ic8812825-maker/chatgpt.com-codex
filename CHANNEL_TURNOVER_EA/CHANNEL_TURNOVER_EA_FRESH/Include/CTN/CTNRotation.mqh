#ifndef CTN_ROTATION_MQH
#define CTN_ROTATION_MQH

// Ротация адресуется сохранёнными POSITION_IDENTIFIER.
// Поколение 2 — тройка, зарегистрированная после T2.
// В следующем поколении сохраняется прежняя третья позиция,
// а BIG и SMALL берутся из двух исполненных заявок новой пары.

string CTN_RolePrefix(const ulong magic,const string symbol,
                      const int generation,const string role)
{
   string identity=CTN_KeyFingerprint(symbol+"|"+IntegerToString(generation)+"|"+role);
   return StringFormat("CTN.R.%I64u.%s.",magic,identity);
}

string CTN_LegacyRolePrefix(const ulong magic,const string symbol,
                            const int generation,const string role)
{
   return StringFormat("CTN.%I64u.%s.role.%d.%s.",
                       magic,symbol,generation,role);
}

ulong CTN_LoadPositionRoleIdentifier(const ulong magic,const string symbol,
                                     const int generation,const string role)
{
   string prefixes[2]={CTN_RolePrefix(magic,symbol,generation,role),
                       CTN_LegacyRolePrefix(magic,symbol,generation,role)};
   ulong found=0;
   for(int p=0;p<2;++p)
   {
      int prefix_len=StringLen(prefixes[p]);
      for(int i=GlobalVariablesTotal()-1;i>=0;--i)
      {
         string name=GlobalVariableName(i);
         if(StringFind(name,prefixes[p])!=0) continue;
         string suffix=StringSubstr(name,prefix_len);
         long parsed=StringToInteger(suffix);
         if(parsed<=0) continue;
         ulong id=(ulong)parsed;
         if(found!=0 && found!=id) return 0;
         found=id;
      }
   }
   return found;
}

bool CTN_CloseIdentifier(CTrade &trade,const string symbol,
                         const ulong magic,const ulong position_id)
{
   ulong ticket=CTN_FindPositionTicketByIdentifier(symbol,magic,position_id);
   if(ticket==0) return false;
   if(!trade.PositionClose(ticket) || trade.ResultRetcode()!=TRADE_RETCODE_DONE)
      return false;
   return (CTN_FindPositionTicketByIdentifier(symbol,magic,position_id)==0);
}

// Вызывается только после полного исполнения обеих заявок очередной точки.
// Старые BIG и SMALL закрываются; старый INITIAL_SURVIVOR сохраняется.
// Новые роли регистрируются лишь после подтверждения конечной тройки.
bool CTN_ExecutePositionRotation(CTrade &trade,
                                 const string symbol,const ulong magic,
                                 const int current_generation,
                                 const ulong new_big_order,
                                 const ulong new_small_order,
                                 const double expected_big,
                                 const double expected_small,
                                 const double volume_step)
{
   if(current_generation<2) return false;

   ulong survivor_id=CTN_LoadPositionRoleIdentifier(magic,symbol,
                                                     current_generation,
                                                     "INITIAL_SURVIVOR");
   ulong old_big_id=CTN_LoadPositionRoleIdentifier(magic,symbol,
                                                   current_generation,"BIG");
   ulong old_small_id=CTN_LoadPositionRoleIdentifier(magic,symbol,
                                                     current_generation,"SMALL");
   ulong new_big_id=CTN_SinglePositionIdentifierForOrder(new_big_order);
   ulong new_small_id=CTN_SinglePositionIdentifierForOrder(new_small_order);
   if(survivor_id==0 || old_big_id==0 || old_small_id==0 ||
      new_big_id==0 || new_small_id==0) return false;
   if(survivor_id==old_big_id || survivor_id==old_small_id ||
      old_big_id==old_small_id || new_big_id==new_small_id ||
      new_big_id==survivor_id || new_small_id==survivor_id ||
      new_big_id==old_big_id || new_big_id==old_small_id ||
      new_small_id==old_big_id || new_small_id==old_small_id) return false;

   // До начала/возобновления ротации должны существовать survivor и обе новые позиции.
   // Старые BIG/SMALL могут уже отсутствовать: это допустимый результат предыдущего
   // частичного прохода, поэтому повторный вызов продолжает ротацию, а не зависает.
   if(CTN_FindPositionTicketByIdentifier(symbol,magic,survivor_id)==0 ||
      CTN_FindPositionTicketByIdentifier(symbol,magic,new_big_id)==0 ||
      CTN_FindPositionTicketByIdentifier(symbol,magic,new_small_id)==0)
      return false;

   int positions_before=CTN_CountStrategyPositions(symbol,magic);
   if(positions_before<3 || positions_before>5) return false;

   // Не закрываем по ticket-порядку или PnL: используем только сохранённые IDs.
   // Если одна из старых позиций уже закрыта, пропускаем её — это делает шаг
   // повторяемым после сбоя между двумя закрытиями или после перезапуска.
   if(CTN_FindPositionTicketByIdentifier(symbol,magic,old_big_id)!=0 &&
      !CTN_CloseIdentifier(trade,symbol,magic,old_big_id)) return false;
   if(CTN_FindPositionTicketByIdentifier(symbol,magic,old_small_id)!=0 &&
      !CTN_CloseIdentifier(trade,symbol,magic,old_small_id)) return false;

   if(CTN_CountStrategyPositions(symbol,magic)!=3) return false;
   if(CTN_FindPositionTicketByIdentifier(symbol,magic,survivor_id)==0 ||
      CTN_FindPositionTicketByIdentifier(symbol,magic,new_big_id)==0 ||
      CTN_FindPositionTicketByIdentifier(symbol,magic,new_small_id)==0)
      return false;

   double tolerance=(volume_step>0.0 ? volume_step*0.25 : 0.0000001);
   if(MathAbs(CTN_PositionVolumeByIdentifier(symbol,magic,new_big_id)-expected_big)>tolerance ||
      MathAbs(CTN_PositionVolumeByIdentifier(symbol,magic,new_small_id)-expected_small)>tolerance)
      return false;

   int next_generation=current_generation+1;
   if(!CTN_StorePositionRole(magic,symbol,next_generation,
                             "INITIAL_SURVIVOR",survivor_id)) return false;
   if(!CTN_StorePositionRole(magic,symbol,next_generation,"BIG",new_big_id)) return false;
   if(!CTN_StorePositionRole(magic,symbol,next_generation,"SMALL",new_small_id)) return false;
   return true;
}

#endif
