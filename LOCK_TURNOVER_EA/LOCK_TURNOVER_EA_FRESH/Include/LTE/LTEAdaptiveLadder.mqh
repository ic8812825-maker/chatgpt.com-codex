#ifndef __LTE_ADAPTIVE_LADDER_MQH__
#define __LTE_ADAPTIVE_LADDER_MQH__

// Расчетное ядро многоточечной адаптивной геометрии.
// ВАЖНО: модуль не отправляет торговые запросы и не изменяет реальные позиции.

struct LTE_LadderPosition
{
   ulong              position_ticket;
   ulong              position_identifier;
   ENUM_POSITION_TYPE side;
   double             volume;
   double             entry_price;
   double             accrued_swap;
};

struct LTE_LadderState
{
   string symbol;
   double realized_net;
   double current_price;
   double spread_price;
   double point_size;
   double buy_money_per_point_profit;
   double buy_money_per_point_loss;
   double sell_money_per_point_profit;
   double sell_money_per_point_loss;
   double estimated_close_cost_per_lot;
};

struct LTE_LadderMetrics
{
   double floating_net;
   double equity_result;
   double buy_volume;
   double sell_volume;
   double net_buy_volume;
   double gross_volume;
   double profitable_volume;
   double losing_volume;
   double profitable_money;
   double losing_money_abs;
   double net_directional_sensitivity;
};

struct LTE_LadderClosePlan
{
   double profitable_close_volume;
   double losing_close_volume;
   double total_close_volume;
   double realized_gross;
   double estimated_cost;
   double realized_net;
   bool   profitable_lots_exceed_losing_lots;
   bool   positive_realized_net;
   bool   valid;
};

bool LTE_LadderFinite(const double value)
{
   return MathIsValidNumber(value);
}

// Точная денежная оценка брокера в валюте счёта для произвольной сценарной цены.
// Для BUY используется Bid, для SELL — Ask; накопленный swap добавляется отдельно.
bool LTE_LadderTryPositionResultAtPrice(const LTE_LadderPosition &position,
                                        const double price,
                                        const LTE_LadderState &state,
                                        double &result)
{
   result=0.0;
   if(position.volume<=0.0 || state.symbol=="" || !LTE_LadderFinite(price) ||
      !LTE_LadderFinite(state.spread_price) || state.spread_price<0.0 ||
      !LTE_LadderFinite(position.entry_price) || !LTE_LadderFinite(position.accrued_swap))
      return false;

   double executable_close_price=price;
   ENUM_ORDER_TYPE order_type;
   if(position.side==POSITION_TYPE_BUY)
   {
      executable_close_price-=state.spread_price*0.5;
      order_type=ORDER_TYPE_BUY;
   }
   else if(position.side==POSITION_TYPE_SELL)
   {
      executable_close_price+=state.spread_price*0.5;
      order_type=ORDER_TYPE_SELL;
   }
   else
      return false;

   double broker_profit=0.0;
   if(!OrderCalcProfit(order_type,state.symbol,position.volume,
                       position.entry_price,executable_close_price,broker_profit) ||
      !LTE_LadderFinite(broker_profit))
      return false;

   result=broker_profit+position.accrued_swap;
   return LTE_LadderFinite(result);
}

bool LTE_LadderEvaluate(const LTE_LadderPosition &positions[],
                        const int count,
                        const LTE_LadderState &state,
                        const double scenario_price,
                        LTE_LadderMetrics &metrics)
{
   ZeroMemory(metrics);
   if(count<=0 || ArraySize(positions)<count ||
      !LTE_LadderFinite(scenario_price) ||
      state.symbol=="" ||
      !LTE_LadderFinite(state.realized_net) ||
      !LTE_LadderFinite(state.current_price) ||
      !LTE_LadderFinite(state.spread_price) || state.spread_price<0.0 ||
      !LTE_LadderFinite(state.point_size) || state.point_size<=0.0 ||
      !LTE_LadderFinite(state.buy_money_per_point_profit) ||
      !LTE_LadderFinite(state.buy_money_per_point_loss) ||
      !LTE_LadderFinite(state.sell_money_per_point_profit) ||
      !LTE_LadderFinite(state.sell_money_per_point_loss) ||
      !LTE_LadderFinite(state.estimated_close_cost_per_lot) ||
      state.buy_money_per_point_profit<0.0 ||
      state.buy_money_per_point_loss<0.0 ||
      state.sell_money_per_point_profit<0.0 ||
      state.sell_money_per_point_loss<0.0 ||
      state.estimated_close_cost_per_lot<0.0)
      return false;

   for(int i=0;i<count;i++)
   {
      if(positions[i].volume<=0.0 || !LTE_LadderFinite(positions[i].volume) ||
         !LTE_LadderFinite(positions[i].entry_price) ||
         !LTE_LadderFinite(positions[i].accrued_swap))
         return false;
      if(positions[i].side!=POSITION_TYPE_BUY && positions[i].side!=POSITION_TYPE_SELL)
         return false;

      // Один брокерский объект нельзя дважды включать в снимок корзины.
      // Нулевые ID допустимы только для виртуальных позиций, созданных моделью.
      for(int j=0;j<i;j++)
      {
         if(positions[i].position_ticket!=0 &&
            positions[i].position_ticket==positions[j].position_ticket)
            return false;
         if(positions[i].position_identifier!=0 &&
            positions[i].position_identifier==positions[j].position_identifier)
            return false;
      }

      double result=0.0;
      if(!LTE_LadderTryPositionResultAtPrice(positions[i],scenario_price,state,result))
         return false;
      metrics.floating_net+=result;
      metrics.gross_volume+=positions[i].volume;
      if(positions[i].side==POSITION_TYPE_BUY)
         metrics.buy_volume+=positions[i].volume;
      else
         metrics.sell_volume+=positions[i].volume;

      double move_points=(scenario_price-positions[i].entry_price)/state.point_size;
      bool is_profit=(positions[i].side==POSITION_TYPE_BUY ? move_points>=0.0 : move_points<=0.0);
      double sensitivity=0.0;
      if(positions[i].side==POSITION_TYPE_BUY)
         sensitivity=(is_profit ? state.buy_money_per_point_profit : state.buy_money_per_point_loss);
      else
         // Производная по росту цены в точке входа SELL использует
         // коэффициент убытка: малый рост сразу переводит SELL в минус.
         sensitivity=(move_points<0.0 ? -state.sell_money_per_point_profit :
                                       -state.sell_money_per_point_loss);
      metrics.net_directional_sensitivity+=positions[i].volume*sensitivity;

      if(result>0.0)
      {
         metrics.profitable_volume+=positions[i].volume;
         metrics.profitable_money+=result;
      }
      else if(result<0.0)
      {
         metrics.losing_volume+=positions[i].volume;
         metrics.losing_money_abs+=MathAbs(result);
      }
   }

   metrics.net_buy_volume=metrics.buy_volume-metrics.sell_volume;
   // Scenario equity is valued as if every remaining position were liquidated
   // at this price. Include estimated costs for the entire residual basket,
   // not only the partial closes already booked into realized_net.
   double estimated_liquidation_cost=
      metrics.gross_volume*state.estimated_close_cost_per_lot;
   metrics.equity_result=state.realized_net+metrics.floating_net-
                         estimated_liquidation_cost;
   return LTE_LadderFinite(metrics.equity_result) &&
          LTE_LadderFinite(estimated_liquidation_cost);
}

// Оценивает уже выбранный план частичного закрытия по фактической цене.
// close_volumes[] соответствует positions[]; нулевой объем означает не закрывать.
bool LTE_LadderEvaluateClosePlan(const LTE_LadderPosition &positions[],
                                 const double &close_volumes[],
                                 const int count,
                                 const LTE_LadderState &state,
                                 LTE_LadderClosePlan &plan)
{
   ZeroMemory(plan);
   if(count<=0 || ArraySize(positions)<count || ArraySize(close_volumes)<count)
      return false;
   // Не вызываем LTE_LadderEvaluate() для всей корзины здесь:
   // результат этой оценки не участвует в расчёте плана закрытия.
   // Каждая реально закрываемая позиция ниже отдельно оценивается
   // через OrderCalcProfit(), без повторной полной переоценки корзины.

   for(int i=0;i<count;i++)
   {
      double close_volume=close_volumes[i];
      if(!LTE_LadderFinite(close_volume) || close_volume<0.0 ||
         close_volume>positions[i].volume+1e-8)
         return false;
      if(close_volume<=0.0)
         continue;

      // Расходы начисляются на весь закрываемый объём, включая позицию
      // с нулевым P/L: безубыточное закрытие не является бесплатным.
      plan.total_close_volume+=close_volume;
      double full_result=0.0;
      if(!LTE_LadderTryPositionResultAtPrice(positions[i],state.current_price,state,full_result))
         return false;
      double per_lot_result=full_result/positions[i].volume;
      double closed_result=per_lot_result*close_volume;
      if(closed_result>0.0)
      {
         plan.profitable_close_volume+=close_volume;
         plan.realized_gross+=closed_result;
      }
      else if(closed_result<0.0)
      {
         plan.losing_close_volume+=close_volume;
         plan.realized_gross+=closed_result;
      }
   }

   plan.estimated_cost=plan.total_close_volume*state.estimated_close_cost_per_lot;
   plan.realized_net=plan.realized_gross-plan.estimated_cost;
   plan.profitable_lots_exceed_losing_lots=
      (plan.profitable_close_volume>plan.losing_close_volume+1e-8);
   plan.positive_realized_net=(plan.realized_net>0.0);
   plan.valid=true;
   return true;
}

// Применяет подтверждённый расчётный план к виртуальной корзине следующего этапа.
// Это моделирование состояния: функция не закрывает брокерские позиции.
bool LTE_LadderApplyStageWithPlan(const LTE_LadderPosition &positions[],
                                 const double &close_volumes[],
                                 const int count,
                                 const LTE_LadderState &state,
                                 const LTE_LadderClosePlan &plan,
                                 const ENUM_POSITION_TYPE flip_side,
                                 const double flip_volume,
                                 LTE_LadderPosition &next_positions[],
                                 int &next_count,
                                 LTE_LadderState &next_state)
{
   next_count=0;
   next_state=state;
   if(count<=0 || ArraySize(positions)<count || ArraySize(close_volumes)<count ||
      !LTE_LadderFinite(flip_volume) || flip_volume<0.0 ||
      (flip_volume>0.0 && flip_side!=POSITION_TYPE_BUY && flip_side!=POSITION_TYPE_SELL) ||
      !plan.valid ||
      !LTE_LadderFinite(plan.total_close_volume) ||
      !LTE_LadderFinite(plan.profitable_close_volume) ||
      !LTE_LadderFinite(plan.losing_close_volume) ||
      !LTE_LadderFinite(plan.realized_gross) ||
      !LTE_LadderFinite(plan.estimated_cost) ||
      !LTE_LadderFinite(plan.realized_net) ||
      plan.total_close_volume<0.0 ||
      plan.profitable_close_volume<0.0 ||
      plan.losing_close_volume<0.0 ||
      plan.profitable_close_volume+plan.losing_close_volume>
         plan.total_close_volume+1e-7 ||
      plan.estimated_cost<0.0 ||
      MathAbs(plan.realized_net-(plan.realized_gross-plan.estimated_cost))>1e-7 ||
      !LTE_LadderFinite(state.realized_net) ||
      !LTE_LadderFinite(state.current_price) ||
      !LTE_LadderFinite(state.spread_price) ||
      state.current_price<=0.0 || state.spread_price<0.0 ||
      !LTE_LadderFinite(state.realized_net+plan.realized_net))
      return false;

   double validated_close_volume=0.0;
   for(int i=0;i<count;i++)
   {
      if(!LTE_LadderFinite(positions[i].volume) ||
         !LTE_LadderFinite(positions[i].accrued_swap) ||
         positions[i].volume<=0.0 ||
         !LTE_LadderFinite(close_volumes[i]) ||
         close_volumes[i]<0.0 ||
         close_volumes[i]>positions[i].volume+1e-8)
         return false;
      validated_close_volume+=close_volumes[i];
   }
   if(!LTE_LadderFinite(validated_close_volume) ||
      MathAbs(validated_close_volume-plan.total_close_volume)>1e-7)
      return false;

   if(ArrayResize(next_positions,count+(flip_volume>0.0 ? 1 : 0))!=count+(flip_volume>0.0 ? 1 : 0))
      return false;

   for(int i=0;i<count;i++)
   {
      double remaining=positions[i].volume-close_volumes[i];
      if(remaining< -1e-8)
         return false;
      if(remaining<=1e-8)
         continue;
      next_positions[next_count]=positions[i];
      next_positions[next_count].accrued_swap=
         positions[i].accrued_swap*(remaining/positions[i].volume);
      next_positions[next_count].volume=remaining;
      next_count++;
   }

   if(flip_volume>0.0)
   {
      ZeroMemory(next_positions[next_count]);
      next_positions[next_count].position_ticket=0;
      next_positions[next_count].position_identifier=0;
      next_positions[next_count].side=flip_side;
      next_positions[next_count].volume=flip_volume;
      next_positions[next_count].entry_price=
         state.current_price+(flip_side==POSITION_TYPE_BUY ? state.spread_price*0.5 : -state.spread_price*0.5);
      next_count++;
   }

   next_state.realized_net+=plan.realized_net;
   return true;
}

// Совместимый вход: самостоятельно рассчитывает план закрытия.
// Оптимизатор ниже передаёт уже проверенный LTE_LadderClosePlan,
// чтобы не вызывать OrderCalcProfit повторно для тех же позиций.
bool LTE_LadderApplyStage(const LTE_LadderPosition &positions[],
                         const double &close_volumes[],
                         const int count,
                         const LTE_LadderState &state,
                         const ENUM_POSITION_TYPE flip_side,
                         const double flip_volume,
                         LTE_LadderPosition &next_positions[],
                         int &next_count,
                         LTE_LadderState &next_state)
{
   LTE_LadderClosePlan plan;
   if(!LTE_LadderEvaluateClosePlan(positions,close_volumes,count,state,plan))
      return false;
   return LTE_LadderApplyStageWithPlan(positions,close_volumes,count,state,plan,
                                       flip_side,flip_volume,next_positions,
                                       next_count,next_state);
}

// Решает объем новой позиции указанной стороны так, чтобы результат
// существующей корзины вместе с новым переворотом в заданной цене
// достиг target_total_result. Цена открытия и закрытия переворота
// рассчитывается по той же midpoint/spread-модели, что и виртуальная корзина.
bool LTE_LadderSolveFlipVolume(const LTE_LadderPosition &positions[],
                               const int count,
                               const LTE_LadderState &state,
                               const ENUM_POSITION_TYPE flip_side,
                               const double target_price,
                               const double target_total_result,
                               double &flip_volume)
{
   flip_volume=0.0;
   if((flip_side!=POSITION_TYPE_BUY && flip_side!=POSITION_TYPE_SELL) ||
      !LTE_LadderFinite(target_price) || !LTE_LadderFinite(target_total_result))
      return false;

   LTE_LadderMetrics metrics;
   if(!LTE_LadderEvaluate(positions,count,state,target_price,metrics))
      return false;

   LTE_LadderPosition flip_position;
   ZeroMemory(flip_position);
   flip_position.side=flip_side;
   flip_position.volume=1.0;
   flip_position.entry_price=
      state.current_price+(flip_side==POSITION_TYPE_BUY ?
                           state.spread_price*0.5 : -state.spread_price*0.5);

   double unit_result=0.0;
   if(!LTE_LadderTryPositionResultAtPrice(flip_position,target_price,state,unit_result))
      return false;

   // Target is net liquidation result: include costs for the existing basket
   // and the estimated cost of closing one lot of the new flip position.
   double unit_net_result=unit_result-state.estimated_close_cost_per_lot;
   double required=target_total_result-metrics.equity_result;
   if(MathAbs(unit_net_result)<1e-12)
      return (MathAbs(required)<1e-8);

   flip_volume=required/unit_net_result;
   return LTE_LadderFinite(flip_volume) && flip_volume>=0.0;
}



struct LTE_LadderStageScore
{
   // Финансовая расшифровка выбранного частичного закрытия.
   double profitable_close_volume;
   double losing_close_volume;
   double total_close_volume;
   double realized_close_gross;
   double estimated_close_cost;
   double realized_close_net;

   // Состав виртуальной корзины сразу после этапа.
   double next_buy_volume;
   double next_sell_volume;
   double next_gross_volume;
   double next_net_buy_volume;

   // Результаты стресс-сценариев.
   double reversal_equity;
   double continuation_equity;
   double worst_case_equity;
   double best_case_equity;
   double worst_case_floating;
   double max_scenario_loss;
   int    scenarios_evaluated;
   bool   profitable_lots_condition;
   bool   positive_cash_condition;
   bool   reversal_positive;
   bool   continuation_positive;
   bool   continuation_exceeds_reversal;
   bool   valid;
};

// Проверяет, что объём кратен шагу брокера и не является ненулевым
// объёмом меньше минимального. Допуск нужен только для ошибок double.
bool LTE_LadderVolumeOnStep(const double volume,
                            const double volume_step,
                            const double minimum_volume)
{
   if(!LTE_LadderFinite(volume) || !LTE_LadderFinite(volume_step) ||
      !LTE_LadderFinite(minimum_volume) || volume<0.0 ||
      volume_step<=0.0 || minimum_volume<=0.0)
      return false;
   if(volume<=1e-10)
      return true;
   double minimum_steps=minimum_volume/volume_step;
   if(MathAbs(minimum_steps-MathRound(minimum_steps))>1e-7)
      return false;
   if(volume+1e-9<minimum_volume)
      return false;

   double steps=volume/volume_step;
   return MathAbs(steps-MathRound(steps))<=1e-7;
}

// Оценивает один кандидат следующего этапа на заданном наборе цен.
// Кандидат считается допустимым только если одновременно:
// 1) закрываемый прибыльный объём больше закрываемого убыточного;
// 2) реализованный денежный результат после оценочных расходов положителен;
// 3) каждый объём закрытия соответствует шагу/минимуму брокера;
// 4) корзина корректно пересчитана и рассчитана на всех сценарных ценах.
// Функция ничего не исполняет и не выбирает параметры риска за пользователя.
bool LTE_LadderScoreStageCandidate(const LTE_LadderPosition &positions[],
                                   const double &close_volumes[],
                                   const int count,
                                   const LTE_LadderState &state,
                                   const double volume_step,
                                   const double minimum_volume,
                                   const ENUM_POSITION_TYPE flip_side,
                                   const double flip_volume,
                                   const double &scenario_prices[],
                                   const int scenario_count,
                                   const int reversal_scenario_index,
                                   const int continuation_scenario_index,
                                   LTE_LadderStageScore &score)
{
   ZeroMemory(score);
   if(count<=0 || ArraySize(positions)<count ||
      ArraySize(close_volumes)<count ||
      scenario_count<=0 || ArraySize(scenario_prices)<scenario_count ||
      reversal_scenario_index<0 || reversal_scenario_index>=scenario_count ||
      continuation_scenario_index<0 || continuation_scenario_index>=scenario_count ||
      reversal_scenario_index==continuation_scenario_index ||
      !LTE_LadderVolumeOnStep(flip_volume,volume_step,minimum_volume))
      return false;

   for(int i=0;i<count;i++)
   {
      if(!LTE_LadderVolumeOnStep(close_volumes[i],volume_step,minimum_volume) ||
         close_volumes[i]>positions[i].volume+1e-8)
         return false;
      double remaining_volume=positions[i].volume-close_volumes[i];
      if(remaining_volume>1e-8 &&
         !LTE_LadderVolumeOnStep(remaining_volume,volume_step,minimum_volume))
         return false;
   }

   LTE_LadderClosePlan close_plan;
   if(!LTE_LadderEvaluateClosePlan(positions,close_volumes,count,state,close_plan))
      return false;

   // Сохраняем финансовую расшифровку даже для корректного, но
   // недопустимого кандидата: вызывающий код сможет объяснить отказ.
   score.profitable_close_volume=close_plan.profitable_close_volume;
   score.losing_close_volume=close_plan.losing_close_volume;
   score.total_close_volume=close_plan.total_close_volume;
   score.realized_close_gross=close_plan.realized_gross;
   score.estimated_close_cost=close_plan.estimated_cost;
   score.realized_close_net=close_plan.realized_net;
   score.profitable_lots_condition=close_plan.profitable_lots_exceed_losing_lots;
   score.positive_cash_condition=close_plan.positive_realized_net;
   if(!score.profitable_lots_condition || !score.positive_cash_condition)
      return true; // Корректный, но недопустимый кандидат.

   LTE_LadderPosition next_positions[];
   int next_count=0;
   LTE_LadderState next_state;
   if(!LTE_LadderApplyStageWithPlan(positions,close_volumes,count,state,close_plan,
                                    flip_side,flip_volume,
                                    next_positions,next_count,next_state))
      return false;

   LTE_LadderMetrics next_inventory;
   if(!LTE_LadderEvaluate(next_positions,next_count,next_state,
                          state.current_price,next_inventory))
      return false;
   score.next_buy_volume=next_inventory.buy_volume;
   score.next_sell_volume=next_inventory.sell_volume;
   score.next_gross_volume=next_inventory.gross_volume;
   score.next_net_buy_volume=next_inventory.net_buy_volume;

   LTE_LadderMetrics reversal_metrics;
   LTE_LadderMetrics continuation_metrics;
   if(!LTE_LadderEvaluate(next_positions,next_count,next_state,
                          scenario_prices[reversal_scenario_index],reversal_metrics) ||
      !LTE_LadderEvaluate(next_positions,next_count,next_state,
                          scenario_prices[continuation_scenario_index],continuation_metrics))
      return false;

   score.reversal_equity=reversal_metrics.equity_result;
   score.continuation_equity=continuation_metrics.equity_result;
   score.reversal_positive=(score.reversal_equity>0.0);
   score.continuation_positive=(score.continuation_equity>0.0);
   score.continuation_exceeds_reversal=
      (score.continuation_equity>score.reversal_equity+1e-8);

   // Обязательный финансовый фильтр: разворот остаётся в плюсе,
   // продолжение тоже положительно и приносит больше разворота.
   if(!score.reversal_positive || !score.continuation_positive ||
      !score.continuation_exceeds_reversal)
      return true;

   score.worst_case_equity=DBL_MAX;
   score.best_case_equity=-DBL_MAX;
   score.worst_case_floating=DBL_MAX;
   score.max_scenario_loss=0.0;

   for(int s=0;s<scenario_count;s++)
   {
      if(!LTE_LadderFinite(scenario_prices[s]))
         return false;

      LTE_LadderMetrics metrics;
      if(!LTE_LadderEvaluate(next_positions,next_count,next_state,
                             scenario_prices[s],metrics))
         return false;

      if(metrics.equity_result<score.worst_case_equity)
         score.worst_case_equity=metrics.equity_result;
      if(metrics.equity_result>score.best_case_equity)
         score.best_case_equity=metrics.equity_result;
      if(metrics.floating_net<score.worst_case_floating)
         score.worst_case_floating=metrics.floating_net;
      if(metrics.equity_result<0.0 &&
         MathAbs(metrics.equity_result)>score.max_scenario_loss)
         score.max_scenario_loss=MathAbs(metrics.equity_result);
   }

   score.scenarios_evaluated=scenario_count;
   score.valid=true;
   return true;
}


struct LTE_LadderSelection
{
   int    candidates_examined;
   int    feasible_candidates;
   int    best_candidate_index;
   double best_worst_case_equity;
   double best_case_equity;
   double best_continuation_equity;
   bool   valid;
};

// Выбирает лучший вариант из конечного набора векторов, подготовленного
// вызывающим кодом. Входная матрица хранится плоско:
// candidate_close_volumes[candidate * position_count + position].
// Жёсткий max_candidates ограничивает вычислительную работу. Набор не
// генерируется здесь: функция не делает скрытых предположений о геометрии.
bool LTE_LadderSelectBoundedCandidate(const LTE_LadderPosition &positions[],
                                      const int position_count,
                                      const LTE_LadderState &state,
                                      const double &candidate_close_volumes[],
                                      const int candidate_count,
                                      const int max_candidates,
                                      const double volume_step,
                                      const double minimum_volume,
                                      const ENUM_POSITION_TYPE flip_side,
                                      const double flip_volume,
                                      const double &scenario_prices[],
                                      const int scenario_count,
                                      const int reversal_scenario_index,
                                      const int continuation_scenario_index,
                                      double &selected_close_volumes[],
                                      LTE_LadderStageScore &selected_score,
                                      LTE_LadderSelection &selection)
{
   ZeroMemory(selection);
   ZeroMemory(selected_score);
   if(position_count<=0 || candidate_count<=0 || max_candidates<=0 ||
      candidate_count>max_candidates ||
      ArraySize(positions)<position_count ||
      candidate_count>ArraySize(candidate_close_volumes)/position_count ||
      scenario_count<=0 || ArraySize(scenario_prices)<scenario_count ||
      reversal_scenario_index<0 || reversal_scenario_index>=scenario_count ||
      continuation_scenario_index<0 || continuation_scenario_index>=scenario_count ||
      reversal_scenario_index==continuation_scenario_index)
      return false;

   if(ArrayResize(selected_close_volumes,position_count)!=position_count)
      return false;

   double candidate_vector[];
   if(ArrayResize(candidate_vector,position_count)!=position_count)
      return false;

   for(int candidate=0;candidate<candidate_count;candidate++)
   {
      for(int p=0;p<position_count;p++)
         candidate_vector[p]=candidate_close_volumes[candidate*position_count+p];

      LTE_LadderStageScore candidate_score;
      selection.candidates_examined++;
      // Отдельная комбинация может быть недопустима (например, оставляет
      // остаток меньше минимального лота); это не должно останавливать
      // проверку остальных комбинаций.
      if(!LTE_LadderScoreStageCandidate(positions,candidate_vector,
                                        position_count,state,
                                        volume_step,minimum_volume,
                                        flip_side,flip_volume,
                                        scenario_prices,scenario_count,
                                        reversal_scenario_index,
                                        continuation_scenario_index,
                                        candidate_score))
         continue;

      if(!candidate_score.valid)
         continue;

      selection.feasible_candidates++;
      bool better=(!selection.valid ||
                   candidate_score.continuation_equity>selection.best_continuation_equity+1e-8 ||
                   (MathAbs(candidate_score.continuation_equity-selection.best_continuation_equity)<=1e-8 &&
                    candidate_score.worst_case_equity>selection.best_worst_case_equity+1e-8) ||
                   (MathAbs(candidate_score.continuation_equity-selection.best_continuation_equity)<=1e-8 &&
                    MathAbs(candidate_score.worst_case_equity-selection.best_worst_case_equity)<=1e-8 &&
                    candidate_score.best_case_equity>selection.best_case_equity+1e-8));
      if(!better)
         continue;

      for(int p=0;p<position_count;p++)
         selected_close_volumes[p]=candidate_vector[p];
      selected_score=candidate_score;
      selection.best_candidate_index=candidate;
      selection.best_worst_case_equity=candidate_score.worst_case_equity;
      selection.best_case_equity=candidate_score.best_case_equity;
      selection.best_continuation_equity=candidate_score.continuation_equity;
      selection.valid=true;
   }

   return selection.valid;
}


 
// Генерирует полный дискретный набор частичных закрытий по шагу брокера
// и выбирает лучший вариант. Если полный набор превышает max_candidates,
// функция прекращает расчёт без выборочного пропуска комбинаций.
// Поэтому результат всегда относится ко всему перебранному пространству.
bool LTE_LadderGenerateAndSelectStage(const LTE_LadderPosition &positions[],
                                      const int position_count,
                                      const LTE_LadderState &state,
                                      const int max_candidates,
                                      const double volume_step,
                                      const double minimum_volume,
                                      const ENUM_POSITION_TYPE flip_side,
                                      const double flip_volume,
                                      const double &scenario_prices[],
                                      const int scenario_count,
                                      const int reversal_scenario_index,
                                      const int continuation_scenario_index,
                                      double &selected_close_volumes[],
                                      LTE_LadderStageScore &selected_score,
                                      LTE_LadderSelection &selection)
{
   ZeroMemory(selection);
   ZeroMemory(selected_score);
   if(position_count<=0 || ArraySize(positions)<position_count ||
      max_candidates<=0 || !LTE_LadderFinite(volume_step) ||
      !LTE_LadderFinite(minimum_volume) || volume_step<=0.0 ||
      minimum_volume<=0.0 || scenario_count<=0 ||
      ArraySize(scenario_prices)<scenario_count ||
      reversal_scenario_index<0 || reversal_scenario_index>=scenario_count ||
      continuation_scenario_index<0 || continuation_scenario_index>=scenario_count ||
      reversal_scenario_index==continuation_scenario_index)
      return false;

   int choices[];
   int digits[];
   if(ArrayResize(choices,position_count)!=position_count ||
      ArrayResize(digits,position_count)!=position_count)
      return false;

   int combination_count=1;
   for(int p=0;p<position_count;p++)
   {
      if(!LTE_LadderFinite(positions[p].volume) ||
         positions[p].volume<=0.0 ||
         !LTE_LadderVolumeOnStep(positions[p].volume,volume_step,minimum_volume))
         return false;

      double raw_steps=positions[p].volume/volume_step;
      if(raw_steps>(double)2147483000)
         return false;
      int full_steps=(int)MathRound(raw_steps);
      if(MathAbs(raw_steps-(double)full_steps)>1e-7 || full_steps<1)
         return false;

      // Для каждой позиции возможны нулевое закрытие и любое целое
      // количество шагов вплоть до полного закрытия.
      choices[p]=full_steps+1;
      digits[p]=0;
      if(choices[p]>max_candidates/combination_count)
         return false; // Полный перебор не помещается в заданный предел.
      combination_count*=choices[p];
   }

   if(combination_count<=0 ||
      combination_count>2147483000/position_count)
      return false;

   double candidate_matrix[];
   if(ArrayResize(candidate_matrix,combination_count*position_count)!=
      combination_count*position_count)
      return false;

   for(int candidate=0;candidate<combination_count;candidate++)
   {
      for(int p=0;p<position_count;p++)
         candidate_matrix[candidate*position_count+p]=
            (double)digits[p]*volume_step;

      // Счётчик с основанием choices[p]: каждая комбинация встречается
      // ровно один раз, включая нулевое и полное закрытие.
      for(int p=0;p<position_count;p++)
      {
         digits[p]++;
         if(digits[p]<choices[p])
            break;
         digits[p]=0;
      }
   }

   return LTE_LadderSelectBoundedCandidate(positions,position_count,state,
                                            candidate_matrix,combination_count,
                                            max_candidates,volume_step,
                                            minimum_volume,flip_side,flip_volume,
                                            scenario_prices,scenario_count,
                                            reversal_scenario_index,
                                            continuation_scenario_index,
                                            selected_close_volumes,
                                            selected_score,selection);
}


 
// Совместный перебор частичных закрытий и объёма переворота.
// flip_min_volume=0 включает вариант без переворота; следующий ненулевой
// вариант начинается с minimum_volume. Иначе перебор начинается с
// flip_min_volume. Все ненулевые объёмы кратны шагу брокера.
// max_joint_candidates ограничивает произведение двух пространств поиска.
bool LTE_LadderGenerateAndSelectJointStage(const LTE_LadderPosition &positions[],
                                           const int position_count,
                                           const LTE_LadderState &state,
                                           const int max_joint_candidates,
                                           const double volume_step,
                                           const double minimum_volume,
                                           const ENUM_POSITION_TYPE flip_side,
                                           const double flip_min_volume,
                                           const double flip_max_volume,
                                           const double &scenario_prices[],
                                           const int scenario_count,
                                           const int reversal_scenario_index,
                                           const int continuation_scenario_index,
                                           double &selected_close_volumes[],
                                           double &selected_flip_volume,
                                           LTE_LadderStageScore &selected_score,
                                           LTE_LadderSelection &selection)
{
   ZeroMemory(selection);
   ZeroMemory(selected_score);
   selected_flip_volume=0.0;
   if(position_count<=0 || ArraySize(positions)<position_count ||
      max_joint_candidates<=0 || !LTE_LadderFinite(volume_step) ||
      !LTE_LadderFinite(minimum_volume) || !LTE_LadderFinite(flip_min_volume) ||
      !LTE_LadderFinite(flip_max_volume) || volume_step<=0.0 ||
      minimum_volume<=0.0 || flip_min_volume<0.0 ||
      flip_max_volume<flip_min_volume || scenario_count<=0 ||
      ArraySize(scenario_prices)<scenario_count ||
      reversal_scenario_index<0 || reversal_scenario_index>=scenario_count ||
      continuation_scenario_index<0 || continuation_scenario_index>=scenario_count ||
      reversal_scenario_index==continuation_scenario_index ||
      (flip_max_volume>0.0 &&
       flip_side!=POSITION_TYPE_BUY && flip_side!=POSITION_TYPE_SELL))
      return false;

   if(flip_min_volume>0.0 &&
      !LTE_LadderVolumeOnStep(flip_min_volume,volume_step,minimum_volume))
      return false;
   if(flip_max_volume>0.0 &&
      !LTE_LadderVolumeOnStep(flip_max_volume,volume_step,minimum_volume))
      return false;

   int close_combinations=1;
   for(int p=0;p<position_count;p++)
   {
      if(!LTE_LadderFinite(positions[p].volume) || positions[p].volume<=0.0 ||
         !LTE_LadderVolumeOnStep(positions[p].volume,volume_step,minimum_volume))
         return false;
      double raw_steps=positions[p].volume/volume_step;
      if(raw_steps>(double)2147483000)
         return false;
      int full_steps=(int)MathRound(raw_steps);
      if(MathAbs(raw_steps-(double)full_steps)>1e-7 || full_steps<1)
         return false;
      int choices=full_steps+1;
      if(choices>max_joint_candidates/close_combinations)
         return false;
      close_combinations*=choices;
   }

   int flip_count=0;
   if(flip_min_volume==0.0)
   {
      flip_count=1;
      if(flip_max_volume>0.0)
      {
         if(flip_max_volume+1e-9<minimum_volume)
            return false;
         double raw=(flip_max_volume-minimum_volume)/volume_step;
         int nonzero_count=(int)MathFloor(raw+1e-7)+1;
         if(nonzero_count<=0 || nonzero_count>2147483000-flip_count)
            return false;
         flip_count+=nonzero_count;
      }
   }
   else
   {
      double raw=(flip_max_volume-flip_min_volume)/volume_step;
      if(raw< -1e-7 || raw>(double)2147483000)
         return false;
      flip_count=(int)MathFloor(raw+1e-7)+1;
   }
   if(flip_count<=0 || close_combinations>max_joint_candidates/flip_count)
      return false;

   for(int f=0;f<flip_count;f++)
   {
      double flip_volume=0.0;
      if(flip_min_volume==0.0)
      {
         if(f>0)
            flip_volume=minimum_volume+(double)(f-1)*volume_step;
      }
      else
         flip_volume=flip_min_volume+(double)f*volume_step;

      double candidate_close[];
      LTE_LadderStageScore candidate_score;
      LTE_LadderSelection candidate_selection;
      bool found=LTE_LadderGenerateAndSelectStage(positions,position_count,state,
                                                   close_combinations,volume_step,
                                                   minimum_volume,flip_side,
                                                   flip_volume,scenario_prices,
                                                   scenario_count,
                                                   reversal_scenario_index,
                                                   continuation_scenario_index,
                                                   candidate_close,
                                                   candidate_score,candidate_selection);
      selection.candidates_examined+=candidate_selection.candidates_examined;
      selection.feasible_candidates+=candidate_selection.feasible_candidates;
      if(!found || !candidate_selection.valid)
         continue;
      bool better=(!selection.valid ||
                   candidate_score.continuation_equity>selection.best_continuation_equity+1e-8 ||
                   (MathAbs(candidate_score.continuation_equity-selection.best_continuation_equity)<=1e-8 &&
                    candidate_score.worst_case_equity>selection.best_worst_case_equity+1e-8) ||
                   (MathAbs(candidate_score.continuation_equity-selection.best_continuation_equity)<=1e-8 &&
                    MathAbs(candidate_score.worst_case_equity-selection.best_worst_case_equity)<=1e-8 &&
                    candidate_score.best_case_equity>selection.best_case_equity+1e-8));
      if(!better)
         continue;
      if(ArrayResize(selected_close_volumes,position_count)!=position_count)
         return false;
      for(int p=0;p<position_count;p++)
         selected_close_volumes[p]=candidate_close[p];
      selected_flip_volume=flip_volume;
      selected_score=candidate_score;
      selection.best_candidate_index=candidate_selection.best_candidate_index;
      selection.best_worst_case_equity=candidate_score.worst_case_equity;
      selection.best_case_equity=candidate_score.best_case_equity;
      selection.best_continuation_equity=candidate_score.continuation_equity;
      selection.valid=true;
   }
   return selection.valid;
}



// Формирует цены двух соседних уровней относительно текущей точки.
// continuation_side задаёт направление продолжения: BUY — вверх, SELL — вниз.
// distance_price — расстояние между соседними уровнями в единицах цены,
// а не в points/pips; перевод единиц выполняет вызывающий код.
bool LTE_LadderBuildAdjacentScenarioPrices(const double current_price,
                                           const double distance_price,
                                           const ENUM_POSITION_TYPE continuation_side,
                                           double &reversal_price,
                                           double &continuation_price)
{
   reversal_price=0.0;
   continuation_price=0.0;
   if(!LTE_LadderFinite(current_price) || !LTE_LadderFinite(distance_price) ||
      current_price<=0.0 || distance_price<=0.0 ||
      (continuation_side!=POSITION_TYPE_BUY &&
       continuation_side!=POSITION_TYPE_SELL))
      return false;

   if(continuation_side==POSITION_TYPE_BUY)
   {
      reversal_price=current_price-distance_price;
      continuation_price=current_price+distance_price;
   }
   else
   {
      reversal_price=current_price+distance_price;
      continuation_price=current_price-distance_price;
   }

   if(reversal_price<=0.0 || continuation_price<=0.0 ||
      !LTE_LadderFinite(reversal_price) ||
      !LTE_LadderFinite(continuation_price))
   {
      reversal_price=0.0;
      continuation_price=0.0;
      return false;
   }
   return true;
}

// Последовательно строит несколько виртуальных этапов.
// stage_trigger_prices задаёт фактическую цену принятия решения каждого этапа.
// Для каждого этапа передаётся собственный набор абсолютных сценарных цен:
// scenario_prices_by_stage[stage * scenario_count + scenario].
// Выход stage_close_volumes хранит векторы закрытия подряд; offsets указывает
// начало каждого вектора, а stage_position_counts — его длину.
// Функция не отправляет торговые запросы и не изменяет реальные позиции.
bool LTE_LadderRunAdaptiveSequence(const LTE_LadderPosition &initial_positions[],
                                   const int initial_position_count,
                                   const LTE_LadderState &initial_state,
                                   const int stage_count,
                                   const int max_joint_candidates_per_stage,
                                   const double volume_step,
                                   const double minimum_volume,
                                   const double &stage_trigger_prices[],
                                   const ENUM_POSITION_TYPE &stage_flip_sides[],
                                   const double &stage_flip_min_volumes[],
                                   const double &stage_flip_max_volumes[],
                                   const double &scenario_prices_by_stage[],
                                   const int scenario_count,
                                   const int reversal_scenario_index,
                                   const int continuation_scenario_index,
                                   double &stage_close_volumes[],
                                   int &stage_close_offsets[],
                                   int &stage_position_counts[],
                                   double &stage_flip_volumes[],
                                   LTE_LadderStageScore &stage_scores[],
                                   LTE_LadderSelection &stage_selections[],
                                   LTE_LadderPosition &final_positions[],
                                   int &final_position_count,
                                   LTE_LadderState &final_state)
{
   // Публичные выходы очищаются сразу. Результат строится во временных
   // массивах и публикуется только после успешного завершения всех этапов.
   final_position_count=0;
   final_state=initial_state;
   ArrayResize(stage_close_volumes,0);
   ArrayResize(stage_close_offsets,0);
   ArrayResize(stage_position_counts,0);
   ArrayResize(stage_flip_volumes,0);
   ArrayResize(stage_scores,0);
   ArrayResize(stage_selections,0);
   ArrayResize(final_positions,0);

   if(initial_position_count<=0 || ArraySize(initial_positions)<initial_position_count ||
      stage_count<=0 || max_joint_candidates_per_stage<=0 ||
      scenario_count<=0 ||
      ArraySize(stage_trigger_prices)<stage_count ||
      ArraySize(stage_flip_sides)<stage_count ||
      ArraySize(stage_flip_min_volumes)<stage_count ||
      ArraySize(stage_flip_max_volumes)<stage_count ||
      scenario_count>2147483000/stage_count ||
      ArraySize(scenario_prices_by_stage)<stage_count*scenario_count ||
      reversal_scenario_index<0 || reversal_scenario_index>=scenario_count ||
      continuation_scenario_index<0 || continuation_scenario_index>=scenario_count ||
      reversal_scenario_index==continuation_scenario_index)
      return false;

   LTE_LadderPosition working_positions[];
   if(ArrayResize(working_positions,initial_position_count)!=initial_position_count)
      return false;
   for(int p=0;p<initial_position_count;p++)
      working_positions[p]=initial_positions[p];
   int working_count=initial_position_count;
   LTE_LadderState working_state=initial_state;

   double result_close_volumes[];
   int result_close_offsets[];
   int result_position_counts[];
   double result_flip_volumes[];
   LTE_LadderStageScore result_scores[];
   LTE_LadderSelection result_selections[];
   LTE_LadderPosition result_final_positions[];
   int result_final_count=0;
   LTE_LadderState result_final_state=initial_state;

   if(ArrayResize(result_close_offsets,stage_count+1)!=stage_count+1 ||
      ArrayResize(result_position_counts,stage_count)!=stage_count ||
      ArrayResize(result_flip_volumes,stage_count)!=stage_count ||
      ArrayResize(result_scores,stage_count)!=stage_count ||
      ArrayResize(result_selections,stage_count)!=stage_count)
      return false;
   result_close_offsets[0]=0;

   for(int stage=0;stage<stage_count;stage++)
   {
      if(!LTE_LadderFinite(stage_trigger_prices[stage]) ||
         !LTE_LadderFinite(stage_flip_min_volumes[stage]) ||
         !LTE_LadderFinite(stage_flip_max_volumes[stage]))
         return false;

      working_state.current_price=stage_trigger_prices[stage];
      double stage_scenarios[];
      if(ArrayResize(stage_scenarios,scenario_count)!=scenario_count)
         return false;
      for(int s=0;s<scenario_count;s++)
         stage_scenarios[s]=scenario_prices_by_stage[stage*scenario_count+s];

      double selected_close[];
      double selected_flip=0.0;
      LTE_LadderStageScore selected_score;
      LTE_LadderSelection selected_selection;
      if(!LTE_LadderGenerateAndSelectJointStage(working_positions,working_count,
                                                working_state,
                                                max_joint_candidates_per_stage,
                                                volume_step,minimum_volume,
                                                stage_flip_sides[stage],
                                                stage_flip_min_volumes[stage],
                                                stage_flip_max_volumes[stage],
                                                stage_scenarios,scenario_count,
                                                reversal_scenario_index,
                                                continuation_scenario_index,
                                                selected_close,selected_flip,
                                                selected_score,selected_selection))
         return false;

      int close_offset=ArraySize(result_close_volumes);
      if(working_count>2147483000-close_offset)
         return false;
      if(ArrayResize(result_close_volumes,close_offset+working_count)!=
         close_offset+working_count)
         return false;
      for(int p=0;p<working_count;p++)
         result_close_volumes[close_offset+p]=selected_close[p];

      result_close_offsets[stage+1]=close_offset+working_count;
      result_position_counts[stage]=working_count;
      result_flip_volumes[stage]=selected_flip;
      result_scores[stage]=selected_score;
      result_selections[stage]=selected_selection;

      // Reuse the already broker-valued close-plan totals from the selected
      // candidate. Re-running OrderCalcProfit here would repeat the same
      // per-position valuation without changing the selected plan.
      LTE_LadderClosePlan selected_close_plan;
      ZeroMemory(selected_close_plan);
      selected_close_plan.profitable_close_volume=selected_score.profitable_close_volume;
      selected_close_plan.losing_close_volume=selected_score.losing_close_volume;
      selected_close_plan.total_close_volume=selected_score.total_close_volume;
      selected_close_plan.realized_gross=selected_score.realized_close_gross;
      selected_close_plan.estimated_cost=selected_score.estimated_close_cost;
      selected_close_plan.realized_net=selected_score.realized_close_net;
      selected_close_plan.profitable_lots_exceed_losing_lots=
         selected_score.profitable_lots_condition;
      selected_close_plan.positive_realized_net=selected_score.positive_cash_condition;
      selected_close_plan.valid=selected_score.valid;

      LTE_LadderPosition next_positions[];
      int next_count=0;
      LTE_LadderState next_state;
      if(!LTE_LadderApplyStageWithPlan(working_positions,selected_close,working_count,
                                       working_state,selected_close_plan,
                                       stage_flip_sides[stage],selected_flip,
                                       next_positions,next_count,next_state))
         return false;
      if(next_count<=0 && stage<stage_count-1)
         return false;

      if(ArrayResize(working_positions,next_count)!=next_count)
         return false;
      for(int p=0;p<next_count;p++)
         working_positions[p]=next_positions[p];
      working_count=next_count;
      working_state=next_state;
   }

   if(ArrayResize(result_final_positions,working_count)!=working_count)
      return false;
   for(int p=0;p<working_count;p++)
      result_final_positions[p]=working_positions[p];
   result_final_count=working_count;
   result_final_state=working_state;

   // Публикация атомарна на уровне контракта функции: при любой ошибке
   // до этой точки вызывающий код видит только очищенные публичные выходы.
   if(ArrayResize(stage_close_volumes,ArraySize(result_close_volumes))!=
      ArraySize(result_close_volumes) ||
      ArrayResize(stage_close_offsets,ArraySize(result_close_offsets))!=
      ArraySize(result_close_offsets) ||
      ArrayResize(stage_position_counts,ArraySize(result_position_counts))!=
      ArraySize(result_position_counts) ||
      ArrayResize(stage_flip_volumes,ArraySize(result_flip_volumes))!=
      ArraySize(result_flip_volumes) ||
      ArrayResize(stage_scores,ArraySize(result_scores))!=
      ArraySize(result_scores) ||
      ArrayResize(stage_selections,ArraySize(result_selections))!=
      ArraySize(result_selections) ||
      ArrayResize(final_positions,ArraySize(result_final_positions))!=
      ArraySize(result_final_positions))
   {
      ArrayResize(stage_close_volumes,0);
      ArrayResize(stage_close_offsets,0);
      ArrayResize(stage_position_counts,0);
      ArrayResize(stage_flip_volumes,0);
      ArrayResize(stage_scores,0);
      ArrayResize(stage_selections,0);
      ArrayResize(final_positions,0);
      return false;
   }

   for(int i=0;i<ArraySize(result_close_volumes);i++)
      stage_close_volumes[i]=result_close_volumes[i];
   for(int i=0;i<ArraySize(result_close_offsets);i++)
      stage_close_offsets[i]=result_close_offsets[i];
   for(int i=0;i<ArraySize(result_position_counts);i++)
      stage_position_counts[i]=result_position_counts[i];
   for(int i=0;i<ArraySize(result_flip_volumes);i++)
      stage_flip_volumes[i]=result_flip_volumes[i];
   for(int i=0;i<ArraySize(result_scores);i++)
      stage_scores[i]=result_scores[i];
   for(int i=0;i<ArraySize(result_selections);i++)
      stage_selections[i]=result_selections[i];
   for(int i=0;i<ArraySize(result_final_positions);i++)
      final_positions[i]=result_final_positions[i];

   final_position_count=result_final_count;
   final_state=result_final_state;
   return true;
}


// Упрощённый запуск последовательности с двумя обязательными соседними
// сценариями на каждом этапе. stage_step_prices задаёт расстояние в единицах
// цены (для EURUSD 300 пипсов обычно 0.03000). Сценарий 0 — разворот,
// сценарий 1 — продолжение в направлении stage_flip_sides.
bool LTE_LadderRunAdjacentAdaptiveSequence(const LTE_LadderPosition &initial_positions[],
                                           const int initial_position_count,
                                           const LTE_LadderState &initial_state,
                                           const int stage_count,
                                           const int max_joint_candidates_per_stage,
                                           const double volume_step,
                                           const double minimum_volume,
                                           const double &stage_trigger_prices[],
                                           const double &stage_step_prices[],
                                           const ENUM_POSITION_TYPE &stage_flip_sides[],
                                           const double &stage_flip_min_volumes[],
                                           const double &stage_flip_max_volumes[],
                                           double &stage_close_volumes[],
                                           int &stage_close_offsets[],
                                           int &stage_position_counts[],
                                           double &stage_flip_volumes[],
                                           LTE_LadderStageScore &stage_scores[],
                                           LTE_LadderSelection &stage_selections[],
                                           LTE_LadderPosition &final_positions[],
                                           int &final_position_count,
                                           LTE_LadderState &final_state)
{
   final_position_count=0;
   final_state=initial_state;
   ArrayResize(stage_close_volumes,0);
   ArrayResize(stage_close_offsets,0);
   ArrayResize(stage_position_counts,0);
   ArrayResize(stage_flip_volumes,0);
   ArrayResize(stage_scores,0);
   ArrayResize(stage_selections,0);
   ArrayResize(final_positions,0);

   if(stage_count<=0 || stage_count>2147483000/2 ||
      ArraySize(stage_trigger_prices)<stage_count ||
      ArraySize(stage_step_prices)<stage_count ||
      ArraySize(stage_flip_sides)<stage_count)
      return false;

   double adjacent_scenarios[];
   if(ArrayResize(adjacent_scenarios,stage_count*2)!=stage_count*2)
      return false;

   for(int stage=0;stage<stage_count;stage++)
   {
      double reversal_price=0.0;
      double continuation_price=0.0;
      if(!LTE_LadderBuildAdjacentScenarioPrices(stage_trigger_prices[stage],
                                                stage_step_prices[stage],
                                                stage_flip_sides[stage],
                                                reversal_price,
                                                continuation_price))
         return false;
      adjacent_scenarios[stage*2]=reversal_price;
      adjacent_scenarios[stage*2+1]=continuation_price;
   }

   return LTE_LadderRunAdaptiveSequence(initial_positions,
                                        initial_position_count,
                                        initial_state,
                                        stage_count,
                                        max_joint_candidates_per_stage,
                                        volume_step,
                                        minimum_volume,
                                        stage_trigger_prices,
                                        stage_flip_sides,
                                        stage_flip_min_volumes,
                                        stage_flip_max_volumes,
                                        adjacent_scenarios,
                                        2,
                                        0,
                                        1,
                                        stage_close_volumes,
                                        stage_close_offsets,
                                        stage_position_counts,
                                        stage_flip_volumes,
                                        stage_scores,
                                        stage_selections,
                                        final_positions,
                                        final_position_count,
                                        final_state);
}



// Формирует два абсолютных сценария для каждого чередующегося этапа T2..T50.
// BUY: разворот к предыдущей нижней границе, продолжение на один шаг выше.
// SELL: зеркально. Порядок в строке: [reversal, continuation],
// индексы для LTE_LadderRunAdaptiveSequence — 0 и 1.
bool LTE_LadderBuildAlternatingScenarioGrid(
   const double &stage_trigger_prices[],
   const double &stage_step_prices[],
   const ENUM_POSITION_TYPE &stage_flip_sides[],
   const int stage_count,
   double &scenario_prices_by_stage[])
{
   ArrayResize(scenario_prices_by_stage,0);
   if(stage_count<=0 ||
      ArraySize(stage_trigger_prices)<stage_count ||
      ArraySize(stage_step_prices)<stage_count ||
      ArraySize(stage_flip_sides)<stage_count ||
      stage_count>2147483000/2)
      return false;

   if(ArrayResize(scenario_prices_by_stage,stage_count*2)!=stage_count*2)
      return false;

   for(int stage=0;stage<stage_count;stage++)
   {
      double trigger=stage_trigger_prices[stage];
      double step=stage_step_prices[stage];
      ENUM_POSITION_TYPE side=stage_flip_sides[stage];
      if(!LTE_LadderFinite(trigger) || !LTE_LadderFinite(step) ||
         trigger<=0.0 || step<=0.0 ||
         (side!=POSITION_TYPE_BUY && side!=POSITION_TYPE_SELL))
      {
         ArrayResize(scenario_prices_by_stage,0);
         return false;
      }

      double reversal=(side==POSITION_TYPE_BUY ? trigger-step : trigger+step);
      double continuation=(side==POSITION_TYPE_BUY ? trigger+step : trigger-step);
      if(!LTE_LadderFinite(reversal) || !LTE_LadderFinite(continuation) ||
         reversal<=0.0 || continuation<=0.0 || reversal==continuation)
      {
         ArrayResize(scenario_prices_by_stage,0);
         return false;
      }

      scenario_prices_by_stage[stage*2]=reversal;
      scenario_prices_by_stage[stage*2+1]=continuation;
   }
   return true;
}

#endif // __LTE_ADAPTIVE_LADDER_MQH__
