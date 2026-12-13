#ifndef CTN_POINT_PLANNER_MQH
#define CTN_POINT_PLANNER_MQH

// Кандидаты T3 по четырём заданным траекториям.
// Функция возвращает обе геометрические возможности и не выбирает ветвь
// по PnL, случайному тику или предположению о первом STOP/LIMIT fill.
bool CTN_CalculateT3Candidates(const double t1,const double t2,const double step,
                               double &reversal_t3,double &continuation_t3)
{
   if(step<=0.0 || MathAbs(t2-t1)<=0.0) return false;
   double direction=(t2>t1 ? 1.0 : -1.0);
   reversal_t3=t1;
   continuation_t3=t2+direction*step;
   return true;
}

// После того как T3 выбран и подтверждён, точки чередуются:
// T4=T2, T5=T3, T6=T2 и далее.
// На входе older_point=T2, current_latest_point=T3; функция выдаёт следующую точку.
double CTN_NextAlternatingPoint(const double older_point,
                                const double current_latest_point)
{
   return older_point;
}

#endif
