#property strict
#property script_show_inputs
#property version "1.01"
#property description "Non-trading exhaustive T1-T6 adjusted ledger; excludes initial T2 loss"

struct CT_SimPosition
{
   bool active;
   int generation;
   int sign;
   double volume;
   double entry_price;
};

int g_passed = 0;
int g_failed = 0;

void CT_Assert(const string name, const bool condition)
{
   if(condition)
   {
      g_passed++;
      Print("PASS ", name);
   }
   else
   {
      g_failed++;
      Print("FAIL ", name);
   }
}

bool CT_Near(const double actual, const double expected,
             const double epsilon=0.0000001)
{
   return MathAbs(actual-expected) <= epsilon;
}

double CT_SimPnL(const CT_SimPosition &position, const double mark_price)
{
   return (double)position.sign * position.volume *
          (mark_price-position.entry_price);
}

// Simulate one normalized price path P1..P6 with all 2^3 role choices.
// choice bit 0 at T4/T5/T6: close the oldest big position.
// choice bit 1 at T4/T5/T6: close the newest big position.
// The small 0.70 position is always closed. This deliberately enumerates
// both possible interpretations of the unresolved "far big" role.
bool CT_RunPath(const double &prices[], const int choice_mask,
                double &realized_at[], double &floating_at[],
                double &total_at[])
{
   if(ArraySize(prices) < 6)
      return false;

   ArrayResize(realized_at,4);
   ArrayResize(floating_at,4);
   ArrayResize(total_at,4);

   CT_SimPosition positions[5];
   for(int i=0; i<5; i++)
   {
      positions[i].active=false;
      positions[i].generation=0;
      positions[i].sign=0;
      positions[i].volume=0.0;
      positions[i].entry_price=0.0;
   }

   const int d1 = (prices[1] > prices[0] ? 1 : -1);
   double realized = 0.0; // analytical basis: exclude initial losing T1 hedge closed at T2

   positions[0].active=true;
   positions[0].generation=1;
   positions[0].sign=d1;
   positions[0].volume=1.00;
   positions[0].entry_price=prices[0];

   const int d3 = (prices[2] > prices[1] ? 1 : -1);
   positions[1].active=true;
   positions[1].generation=3;
   positions[1].sign=-d3; // Limit big: opposite to movement
   positions[1].volume=1.00;
   positions[1].entry_price=prices[2];

   positions[2].active=true;
   positions[2].generation=3;
   positions[2].sign=d3; // Stop small: follows movement
   positions[2].volume=0.70;
   positions[2].entry_price=prices[2];

   double floating=0.0;
   for(int i=0; i<5; i++)
      if(positions[i].active)
         floating += CT_SimPnL(positions[i],prices[2]);

   realized_at[0]=realized;
   floating_at[0]=floating;
   total_at[0]=realized+floating;

   // T4, T5, T6
   for(int point_index=3; point_index<=5; point_index++)
   {
      int oldest_big=-1;
      int newest_big=-1;
      int small_index=-1;
      int active_before=0;

      for(int i=0; i<5; i++)
      {
         if(!positions[i].active)
            continue;
         active_before++;
         if(CT_Near(positions[i].volume,1.00))
         {
            if(oldest_big<0 ||
               positions[i].generation < positions[oldest_big].generation)
               oldest_big=i;
            if(newest_big<0 ||
               positions[i].generation > positions[newest_big].generation)
               newest_big=i;
         }
         else if(CT_Near(positions[i].volume,0.70))
            small_index=i;
      }

      if(active_before!=3 || oldest_big<0 || newest_big<0 ||
         small_index<0 || oldest_big==newest_big)
         return false;

      const int bit_index=point_index-3;
      const int close_newest=(choice_mask >> bit_index) & 1;
      const int big_to_close=(close_newest==0 ? oldest_big : newest_big);

      // Closing moves each position's PnL into Realized exactly once.
      realized += CT_SimPnL(positions[big_to_close],prices[point_index]);
      realized += CT_SimPnL(positions[small_index],prices[point_index]);
      positions[big_to_close].active=false;
      positions[small_index].active=false;

      const int direction=(prices[point_index] > prices[point_index-1] ? 1 : -1);
      int big_slot=-1;
      int small_slot=-1;
      for(int i=0; i<5; i++)
      {
         if(!positions[i].active)
         {
            if(big_slot<0)
               big_slot=i;
            else
               small_slot=i;
         }
      }
      if(big_slot<0 || small_slot<0)
         return false;

      // New pair at this point: Limit big opposite to movement,
      // Stop small in the direction of movement.
      positions[big_slot].active=true;
      positions[big_slot].generation=point_index+1;
      positions[big_slot].sign=-direction;
      positions[big_slot].volume=1.00;
      positions[big_slot].entry_price=prices[point_index];

      positions[small_slot].active=true;
      positions[small_slot].generation=point_index+1;
      positions[small_slot].sign=direction;
      positions[small_slot].volume=0.70;
      positions[small_slot].entry_price=prices[point_index];

      floating=0.0;
      int active_after=0;
      for(int i=0; i<5; i++)
      {
         if(positions[i].active)
         {
            active_after++;
            floating += CT_SimPnL(positions[i],prices[point_index]);
         }
      }
      if(active_after!=3)
         return false;

      const int output_index=point_index-2;
      realized_at[output_index]=realized;
      floating_at[output_index]=floating;
      total_at[output_index]=realized+floating;
   }
   return true;
}

void CT_TestScenario(const string scenario_name, const double &prices[],
                     const bool continuation)
{
   for(int mask=0; mask<8; mask++)
   {
      double realized[];
      double floating[];
      double total[];
      const string suffix=StringFormat("%s mask=%d ",scenario_name,mask);

      const bool ran=CT_RunPath(prices,mask,realized,floating,total);
      CT_Assert(suffix+"simulation valid",ran);
      if(!ran)
         continue;

      CT_Assert(suffix+"T3 AdjustedRealized=0",CT_Near(realized[0],0.0));
      CT_Assert(suffix+"T3 Floating",
                CT_Near(floating[0],continuation ? 2.0 : 0.0));
      CT_Assert(suffix+"T3 Total",
                CT_Near(total[0],continuation ? 2.0 : 0.0));

      CT_Assert(suffix+"T4 AdjustedRealized=+0.30",CT_Near(realized[1],0.30));
      CT_Assert(suffix+"T4 Floating=+1.00",CT_Near(floating[1],1.00));
      CT_Assert(suffix+"T4 Total=+1.30",CT_Near(total[1],1.30));

      const double expected_t5=(continuation && ((mask & 1)==1) ? 2.60 : 0.60);
      CT_Assert(suffix+"T5 Total",CT_Near(total[2],expected_t5));

      const double expected_t6=(((mask >> 1) & 1)==1 ? 1.90 : -0.10);
      CT_Assert(suffix+"T6 Total",CT_Near(total[3],expected_t6));

      for(int point=0; point<4; point++)
      {
         CT_Assert(suffix+StringFormat("T%d Realized+Floating=Total",point+3),
                   CT_Near(realized[point]+floating[point],total[point]));
      }
   }
}

void OnStart()
{
   double s1[6]={0,1,0,1,0,1};
   double s2[6]={0,1,2,1,2,1};
   double s3[6]={0,-1,0,-1,0,-1};
   double s4[6]={0,-1,-2,-1,-2,-1};

   CT_TestScenario("S1_UP_REVERSAL",s1,false);
   CT_TestScenario("S2_UP_CONTINUATION",s2,true);
   CT_TestScenario("S3_DOWN_REVERSAL",s3,false);
   CT_TestScenario("S4_DOWN_CONTINUATION",s4,true);

   PrintFormat("CT full-cycle ledger self-test complete: passed=%d failed=%d",
               g_passed,g_failed);
}
