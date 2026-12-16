#ifndef CTN_POINT_PLANNER_MQH
#define CTN_POINT_PLANNER_MQH

// Каноническая геометрия цикла: после первого перехода T1->T2
// T3 всегда возвращается на исходный уровень T1.
bool CTN_CalculateT3Point(const double t1,const double t2,const double step,
                          double &t3)
{
   if(!MathIsValidNumber(t1) || !MathIsValidNumber(t2) ||
      !MathIsValidNumber(step) || t1<=0.0 || t2<=0.0 || step<=0.0)
      return false;
   if(MathAbs(MathAbs(t2-t1)-step)>step*1.0e-8)
      return false;
   t3=t1;
   return true;
}

// После T3 и далее две границы чередуются:
// T4=T2, T5=T1, T6=T2, T7=T1 и т.д.
// older_point — противоположный уровень относительно current_latest_point.
double CTN_NextAlternatingPoint(const double older_point,
                                const double current_latest_point)
{
   if(!MathIsValidNumber(older_point) ||
      !MathIsValidNumber(current_latest_point) ||
      older_point<=0.0 || current_latest_point<=0.0 ||
      MathAbs(older_point-current_latest_point)<=0.0)
      return 0.0;
   return older_point;
}

#endif
