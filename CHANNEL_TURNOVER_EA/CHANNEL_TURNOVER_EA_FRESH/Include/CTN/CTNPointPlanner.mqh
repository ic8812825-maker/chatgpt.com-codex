#ifndef CTN_POINT_PLANNER_MQH
#define CTN_POINT_PLANNER_MQH

// Каноническая геометрия цикла: после первого перехода T1->T2
// T3 всегда возвращается на исходный уровень T1.
bool CTN_CalculateT3Point(const double t1,const double t2,const double step,
                          double &t3)
{
   if(!MathIsValidNumber(t1) || !MathIsValidNumber(t2) ||
      !MathIsValidNumber(step) || t1<=0.0 || t2<=0.0 || step<=0.0)
   {
      CTN_LogDiagnostic("ERROR","PointPlanner","CalculateT3Point","INVALID_GEOMETRY_INPUT",
                        0,_Symbol,CTN_GetCycleSequenceContext(),3,0,0,
                        StringFormat("t1=%.12f t2=%.12f step=%.12f",t1,t2,step));
      return false;
   }
   double actual_step=MathAbs(t2-t1);
   if(MathAbs(actual_step-step)>step*1.0e-8)
   {
      CTN_LogDiagnostic("CRITICAL","PointPlanner","CalculateT3Point","T1_T2_DISTANCE_DOES_NOT_MATCH_CHANNEL_STEP",
                        0,_Symbol,CTN_GetCycleSequenceContext(),3,0,0,
                        StringFormat("t1=%.12f t2=%.12f expected_step=%.12f actual_step=%.12f difference=%.12f tolerance=%.12f",
                                     t1,t2,step,actual_step,MathAbs(actual_step-step),step*1.0e-8));
      return false;
   }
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
   {
      CTN_LogDiagnostic("ERROR","PointPlanner","NextAlternatingPoint","INVALID_ALTERNATING_POINT_INPUT",
                        0,_Symbol,CTN_GetCycleSequenceContext(),0,0,0,
                        StringFormat("older_point=%.12f current_latest_point=%.12f",
                                     older_point,current_latest_point));
      return 0.0;
   }
   return older_point;
}

#endif
