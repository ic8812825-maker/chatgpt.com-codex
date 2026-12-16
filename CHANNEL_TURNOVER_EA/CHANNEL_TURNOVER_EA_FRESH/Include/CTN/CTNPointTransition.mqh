#ifndef CTN_POINT_TRANSITION_MQH
#define CTN_POINT_TRANSITION_MQH

#include "CTNMarket.mqh"
#include "CTNInventory.mqh"
#include "CTNIdentity.mqh"
#include "CTNPositionBook.mqh"
#include "CTNPointExecution.mqh"
#include "CTNRotation.mqh"

// Координатор завершения одной точки T4+.
// Вызывается после исполнения обеих заявок пары; направление и target-point
// выбираются внешним планировщиком, здесь они не переопределяются.
string CTN_PointTransitionKey(const ulong magic,const string symbol,
                              const int generation)
{
   // Маркер перехода обязан принадлежать конкретному Cycle ID. Без sequence
   // старый marker поколения мог блокировать/подменять переход такого же
   // поколения следующего цикла на том же Symbol/Magic.
   ulong sequence=CTN_GetCycleSequenceContext();
   if(sequence==0 || magic==0 || symbol=="" || generation<2)
      return "";

   // Для уже существующего первого цикла сохраняем историческое имя ключа,
   // чтобы не потерять подтверждённые переходы после обновления EA.
   if(sequence==1)
      return StringFormat("CTN.T.%I64u.%s.%d",
                          magic,CTN_KeyFingerprint(symbol),generation);

   uint scope=CTN_KeyHash(StringFormat("%I64u|%s|%I64u",
                                       magic,symbol,sequence));
   return StringFormat("CTN.T.%08X.%I64u.%d",scope,sequence,generation);
}

// Маркер завершения перехода записывается только с проверкой результата
// и обратным чтением. При ошибке координатор не подтверждает точку.
bool CTN_StorePointTransitionCommitted(const string symbol,const ulong magic,
                                       const int generation)
{
   string key=CTN_PointTransitionKey(magic,symbol,generation);
   if(StringLen(key)>63)
   {
      PrintFormat("Имя checkpoint перехода поколения %d превышает лимит Global Variables.",generation);
      return false;
   }
   if(GlobalVariableSet(key,1.0)==0)
   {
      PrintFormat("Не удалось сохранить checkpoint перехода поколения %d: error=%d",
                  generation,GetLastError());
      return false;
   }

   if(!GlobalVariableCheck(key) || GlobalVariableGet(key)!=1.0)
   {
      PrintFormat("Не подтверждён checkpoint перехода поколения %d после записи.",
                  generation);
      return false;
   }

   GlobalVariablesFlush();
   if(!GlobalVariableCheck(key) || GlobalVariableGet(key)!=1.0)
   {
      PrintFormat("Checkpoint перехода поколения %d не прошёл проверку после сброса.",
                  generation);
      return false;
   }
   return true;
}

bool CTN_PointTransitionAlreadyCommitted(const string symbol,const ulong magic,
                                         const int generation,
                                         const ulong new_big_order,
                                         const ulong new_small_order);

// Наличие ключа проверяется отдельно от его корректности: повреждённый marker
// не должен интерпретироваться как обычное отсутствие завершения.
bool CTN_PointTransitionMarkerPresent(const string symbol,const ulong magic,
                                      const int generation)
{
   return GlobalVariableCheck(CTN_PointTransitionKey(magic,symbol,generation));
}

// Маркер принимается только вместе с доказанным survivor, двумя новыми
// позициями, полными fills и исторически подтверждёнными выходами старых ролей.
bool CTN_PointTransitionCheckpointCommitted(const string symbol,const ulong magic,
                                             const int generation,
                                             const ulong new_big_order,
                                             const ulong new_small_order)
{
   string key=CTN_PointTransitionKey(magic,symbol,generation);
   if(!GlobalVariableCheck(key) || GlobalVariableGet(key)!=1.0)
      return false;
   return CTN_PointTransitionAlreadyCommitted(symbol,magic,generation,
                                               new_big_order,new_small_order);
}

double CTN_TransitionOrderInitialVolume(const ulong order_ticket)
{
   if(order_ticket==0) return 0.0;
   if(OrderSelect(order_ticket))
      return OrderGetDouble(ORDER_VOLUME_INITIAL);
   if(!HistoryOrderSelect(order_ticket))
   {
      g_ctn_history_access_uncertain=true;
      return 0.0;
   }
   return HistoryOrderGetDouble(order_ticket,ORDER_VOLUME_INITIAL);
}

bool CTN_PointTransitionAlreadyCommitted(const string symbol,const ulong magic,
                                         const int generation,
                                         const ulong new_big_order,
                                         const ulong new_small_order)
{
   ulong old_carry=CTN_LoadPositionRoleIdentifier(magic,symbol,generation,
                                                   "INITIAL_SURVIVOR");
   ulong old_big=CTN_LoadPositionRoleIdentifier(magic,symbol,generation,"BIG");
   ulong old_small=CTN_LoadPositionRoleIdentifier(magic,symbol,generation,"SMALL");
   ulong survivor=CTN_LoadPositionRoleIdentifier(magic,symbol,generation+1,
                                                  "INITIAL_SURVIVOR");
   ulong big=CTN_LoadPositionRoleIdentifier(magic,symbol,generation+1,"BIG");
   ulong small=CTN_LoadPositionRoleIdentifier(magic,symbol,generation+1,"SMALL");
   if(old_carry==0 || old_big==0 || old_small==0 ||
      survivor==0 || big==0 || small==0 || old_big!=survivor)
      return false;

   ulong expected_big_id=CTN_SinglePositionIdentifierForOrder(new_big_order);
   ulong expected_small_id=CTN_SinglePositionIdentifierForOrder(new_small_order);
   if(expected_big_id==0 || expected_small_id==0 ||
      big!=expected_big_id || small!=expected_small_id)
      return false;

   double expected_big=CTN_TransitionOrderInitialVolume(new_big_order);
   double expected_small=CTN_TransitionOrderInitialVolume(new_small_order);
   if(expected_big<=0.0 || expected_small<=0.0 ||
      !CTN_OrderIsFullyFilled(new_big_order,expected_big,symbol) ||
      !CTN_OrderIsFullyFilled(new_small_order,expected_small,symbol))
      return false;

   double step=SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP);
   if(!CTN_RotationPositionMatchesOrder(symbol,magic,big,new_big_order,
                                         expected_big,step) ||
      !CTN_RotationPositionMatchesOrder(symbol,magic,small,new_small_order,
                                         expected_small,step))
      return false;

   // Новый marker допускается только после доказанного закрытия обеих старых
   // позиций по истории, относящейся к двум исполненным заявкам этой точки.
   double carry_initial_volume=0.0;
   if(!CTN_PositionInitialVolumeForRotation(symbol,magic,old_carry,
                                            carry_initial_volume))
      return false;
   if(!CTN_PositionExitConfirmedAfterOrders(symbol,magic,old_carry,new_big_order,new_small_order,
                                             carry_initial_volume,step) ||
      !CTN_PositionExitConfirmedAfterOrders(symbol,magic,old_small,new_big_order,new_small_order,
                                             expected_small,step))
      return false;

   // Предыдущая LIMIT/BIG позиция обязана сохраниться; закрываются carry и STOP.
   ulong retained_ticket=CTN_FindPositionTicketByIdentifier(symbol,magic,old_big);
   if(retained_ticket==0 || CTN_FindPositionTicketByIdentifier(symbol,magic,survivor)==0 ||
      CTN_FindPositionTicketByIdentifier(symbol,magic,big)==0 ||
      CTN_FindPositionTicketByIdentifier(symbol,magic,small)==0 ||
      CTN_CountStrategyPositions(symbol,magic)!=3)
      return false;
   if(!PositionSelectByTicket(retained_ticket) ||
      MathAbs(PositionGetDouble(POSITION_VOLUME)-expected_big)>
         (step>0.0 ? step*0.25 : 0.0000001))
      return false;
   return true;
}

bool CTN_ProcessPointTransition(CTrade &trade_context,
                                const string symbol,const ulong magic,
                                const int current_generation,
                                const double expected_big,
                                const double expected_small,
                                const double volume_step)
{
   if(current_generation<2)
   {
      CTN_LogDiagnostic("ERROR","PointTransition","Process","INVALID_CURRENT_GENERATION",
                        magic,symbol,CTN_GetCycleSequenceContext(),current_generation,0,0,
                        "current_generation must be >= 2");
      return false;
   }

   ulong small_order=CTN_LoadOrderTicket(magic,symbol,
                                         CTN_PointSmallTag(current_generation+1));
   ulong big_order=CTN_LoadOrderTicket(magic,symbol,
                                       CTN_PointBigTag(current_generation+1));
   if(small_order==0 || big_order==0)
   {
      CTN_LogDiagnostic("CRITICAL","PointTransition","Process","NEXT_PAIR_TICKETS_NOT_RESOLVED",
                        magic,symbol,CTN_GetCycleSequenceContext(),current_generation+1,
                        (small_order!=0 ? small_order : big_order),0,
                        StringFormat("small_order=%I64u big_order=%I64u history_uncertain=%s inventory_ambiguous=%s",
                                     small_order,big_order,
                                     (g_ctn_history_access_uncertain ? "true" : "false"),
                                     (g_ctn_order_inventory_ambiguous ? "true" : "false")));
      return false;
   }

   // Не начинаем ротацию, пока обе позиции новой пары не исполнены полностью.
   bool small_filled=CTN_OrderIsFullyFilled(small_order,expected_small,symbol);
   bool big_filled=CTN_OrderIsFullyFilled(big_order,expected_big,symbol);
   if(!small_filled || !big_filled)
   {
      CTN_LogDiagnostic("INFO","PointTransition","Process","WAITING_FOR_BOTH_FULL_FILLS",
                        magic,symbol,CTN_GetCycleSequenceContext(),current_generation+1,
                        0,0,
                        StringFormat("small_order=%I64u small_filled=%s expected_small=%.8f big_order=%I64u big_filled=%s expected_big=%.8f history_uncertain=%s inventory_ambiguous=%s",
                                     small_order,(small_filled ? "true" : "false"),expected_small,
                                     big_order,(big_filled ? "true" : "false"),expected_big,
                                     (g_ctn_history_access_uncertain ? "true" : "false"),
                                     (g_ctn_order_inventory_ambiguous ? "true" : "false")));
      return false;
   }

   // Сначала читаем checkpoint завершения, но доверяем ему только при
   // повторном подтверждении трёх фактических позиций и связи с fills.
   if(CTN_PointTransitionCheckpointCommitted(symbol,magic,current_generation,
                                             big_order,small_order))
      return true;

   // Возможен обрыв после записи новой тройки, но до записи маркера.
   // В этом случае подтверждаем завершённую ротацию по POSITION_IDENTIFIER
   // и истории, затем безопасно дописываем отсутствующий checkpoint.
   if(CTN_PointTransitionAlreadyCommitted(symbol,magic,current_generation,
                                          big_order,small_order))
   {
      if(!CTN_StorePointTransitionCommitted(symbol,magic,current_generation))
         return false;
      return true;
   }

   if(!CTN_ExecutePositionRotation(trade_context,symbol,magic,current_generation,
                                   big_order,small_order,expected_big,
                                   expected_small,volume_step))
   {
      CTN_LogDiagnostic("CRITICAL","PointTransition","Process","POSITION_ROTATION_FAILED",
                        magic,symbol,CTN_GetCycleSequenceContext(),current_generation,
                        big_order,0,
                        StringFormat("small_order=%I64u big_order=%I64u expected_big=%.8f expected_small=%.8f positions_now=%d",
                                     small_order,big_order,expected_big,expected_small,
                                     CTN_CountStrategyPositions(symbol,magic)));
      return false;
   }

   if(!CTN_PointTransitionAlreadyCommitted(symbol,magic,current_generation,
                                            big_order,small_order))
   {
      CTN_LogDiagnostic("CRITICAL","PointTransition","Process","ROTATION_POSTCHECK_FAILED",
                        magic,symbol,CTN_GetCycleSequenceContext(),current_generation,
                        big_order,0,
                        StringFormat("small_order=%I64u positions_now=%d",
                                     small_order,CTN_CountStrategyPositions(symbol,magic)));
      return false;
   }

   if(!CTN_StorePointTransitionCommitted(symbol,magic,current_generation))
   {
      CTN_LogDiagnostic("CRITICAL","PointTransition","Process","TRANSITION_CHECKPOINT_COMMIT_FAILED",
                        magic,symbol,CTN_GetCycleSequenceContext(),current_generation,
                        big_order,0,StringFormat("small_order=%I64u",small_order));
      return false;
   }
   return true;
}

#endif
