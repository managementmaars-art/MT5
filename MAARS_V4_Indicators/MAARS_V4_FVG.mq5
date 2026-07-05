//+------------------------------------------------------------------+
//| MAARS V4 FVG Zones                                               |
//+------------------------------------------------------------------+
#property copyright "MAARS"
#property version   "1.00"
#property strict
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1
#property indicator_type1   DRAW_NONE
#property indicator_label1  "FVG State"
#include "MAARS_V4_DrawCore.mqh"

input bool InpShowFVG      = true; // Draw FVG zones
input int  InpLookbackBars = 160;  // Bars scanned
input int  InpExtendBars   = 40;   // Bars extended
input int  InpMaxFVG       = 5;    // Max visible zones

double State[];
string gPrefix = "";
datetime gLastBarTime = 0;
int gLastRatesTotal = 0;

int OnInit() {
   SetIndexBuffer(0, State, INDICATOR_DATA);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME, "MAARS V4 FVG");
   gPrefix = StringFormat("MAARS4_FVG_%I64d_", ChartID());
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason) {
   ObjectsDeleteAll(0, gPrefix);
   ChartRedraw(0);
}

datetime ForwardTime(const datetime &time[], const int rates_total, const int idx) {
   int secs = PeriodSeconds(_Period);
   if(secs <= 0) secs = 300;
   int target = idx + MathMax(1, InpExtendBars);
   if(target < rates_total) return time[target];
   return (datetime)(time[rates_total - 1] + (target - (rates_total - 1)) * secs);
}

string TimeKey(const datetime t) {
   string s = TimeToString(t, TIME_DATE | TIME_MINUTES);
   StringReplace(s, ".", "");
   StringReplace(s, ":", "");
   StringReplace(s, " ", "_");
   return s;
}

void DrawZone(const string name, const datetime t1, const datetime t2,
              const double top, const double bottom, const color clr) {
   if(t1 <= 0 || t2 <= 0 || top <= bottom) return;
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_RECTANGLE, 0, t1, top, t2, bottom);
   else {
      ObjectMove(0, name, 0, t1, top);
      ObjectMove(0, name, 1, t2, bottom);
   }
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FILL, true);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

void RedrawFVG(const datetime &time[], const double &high[],
               const double &low[], const int rates_total) {
   if(!InpShowFVG || rates_total < 4) {
      ObjectsDeleteAll(0, gPrefix);
      return;
   }
   datetime newest = time[rates_total - 1];
   if(newest == gLastBarTime && rates_total == gLastRatesTotal) return;
   gLastBarTime = newest;
   gLastRatesTotal = rates_total;

   ObjectsDeleteAll(0, gPrefix);
   int start = MathMax(2, rates_total - MathMax(20, InpLookbackBars));
   int drawn = 0;
   int maxZones = MathMax(0, InpMaxFVG);

   for(int i = rates_total - 1; i >= start && drawn < maxZones && !IsStopped(); i--) {
      datetime t1 = time[i - 2];
      datetime t2 = ForwardTime(time, rates_total, i);
      string key = TimeKey(t1);
      if(low[i] > high[i - 2]) {
         DrawZone(gPrefix + "B_" + key, t1, t2, low[i], high[i - 2], (color)C'18,62,72');
         drawn++;
      } else if(high[i] < low[i - 2]) {
         DrawZone(gPrefix + "S_" + key, t1, t2, low[i - 2], high[i], (color)C'72,34,36');
         drawn++;
      }
   }
   ChartRedraw(0);
}

int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[]) {
   ArrayInitialize(State, EMPTY_VALUE);
   RedrawFVG(time, high, low, rates_total);
   return rates_total;
}
//+------------------------------------------------------------------+

