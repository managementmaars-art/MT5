//+------------------------------------------------------------------+
//| MAARS V4 Order Blocks                                            |
//+------------------------------------------------------------------+
#property copyright "MAARS"
#property version   "1.00"
#property strict
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1
#property indicator_type1   DRAW_NONE
#property indicator_label1  "OrderBlock State"
#include "MAARS_V4_DrawCore.mqh"

input bool InpShowOrderBlocks = true; // Draw order block zones
input int  InpLookbackBars    = 120;  // Bars scanned
input int  InpExtendBars      = 35;   // Bars extended right
input int  InpMaxBlocks       = 4;    // Max visible zones

double State[];
string gPrefix = "";
datetime gLastBar = 0;
int gLastTotal = 0;

int OnInit() {
   SetIndexBuffer(0, State, INDICATOR_DATA);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME, "MAARS V4 OrderBlocks");
   gPrefix = StringFormat("MAARS4_OB_%I64d_", ChartID());
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason) {
   ObjectsDeleteAll(0, gPrefix);
   ChartRedraw(0);
}

string TimeKey(datetime t) {
   string s = TimeToString(t, TIME_DATE | TIME_MINUTES);
   StringReplace(s, ".", "");
   StringReplace(s, ":", "");
   StringReplace(s, " ", "_");
   return s;
}

datetime ForwardTime(datetime fromTime) {
   int secs = PeriodSeconds(_Period);
   if(secs <= 0) secs = 300;
   return (datetime)(fromTime + MathMax(1, InpExtendBars) * secs);
}

void DrawZone(const string name, datetime t1, datetime t2, double top, double bottom, color clr) {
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

void DrawMid(const string name, datetime t1, datetime t2, double price, color clr) {
   if(price <= 0.0) return;
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TREND, 0, t1, price, t2, price);
   else {
      ObjectMove(0, name, 0, t1, price);
      ObjectMove(0, name, 1, t2, price);
   }
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DOT);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

void Redraw(const datetime &time[], const double &open[], const double &high[],
            const double &low[], const double &close[], int total) {
   if(!InpShowOrderBlocks || total < 25) {
      ObjectsDeleteAll(0, gPrefix);
      return;
   }
   if(time[total - 1] == gLastBar && total == gLastTotal) return;
   gLastBar = time[total - 1];
   gLastTotal = total;
   ObjectsDeleteAll(0, gPrefix);

   int start = MathMax(12, total - MathMax(30, InpLookbackBars));
   int drawn = 0;
   for(int i = total - 3; i >= start && drawn < MathMax(0, InpMaxBlocks) && !IsStopped(); i--) {
      double avgBody = 0.0;
      for(int j = i - 10; j < i; j++) avgBody += MathAbs(close[j] - open[j]);
      avgBody /= 10.0;
      if(avgBody <= 0.0) continue;

      double impulse = MathAbs(close[i] - open[i]);
      if(impulse < avgBody * 1.5) continue;

      int ob = i - 1;
      bool bullishImpulse = (close[i] > open[i] && close[ob] < open[ob]);
      bool bearishImpulse = (close[i] < open[i] && close[ob] > open[ob]);
      if(!bullishImpulse && !bearishImpulse) continue;

      datetime t1 = time[ob];
      datetime t2 = ForwardTime(time[total - 1]);
      color clr = bullishImpulse ? (color)C'28,88,58' : (color)C'94,38,46';
      string side = bullishImpulse ? "B_" : "S_";
      string key = TimeKey(t1);
      DrawZone(gPrefix + side + key, t1, t2, high[ob], low[ob], clr);
      DrawMid(gPrefix + side + "M_" + key, t1, t2, (high[ob] + low[ob]) * 0.5,
              bullishImpulse ? C'0,255,120' : C'255,80,80');
      drawn++;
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
   Redraw(time, open, high, low, close, rates_total);
   return rates_total;
}
//+------------------------------------------------------------------+

