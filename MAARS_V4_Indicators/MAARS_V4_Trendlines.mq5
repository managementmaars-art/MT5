//+------------------------------------------------------------------+
//| MAARS V4 Trendlines                                              |
//+------------------------------------------------------------------+
#property copyright "MAARS"
#property version   "1.00"
#property strict
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1
#property indicator_type1   DRAW_NONE
#property indicator_label1  "Trendline State"
#include "MAARS_V4_DrawCore.mqh"

input bool  InpShowTrendlines = true; // Draw recent swing trendlines
input int   InpSwingSpan      = 2;    // Swing bars on each side
input int   InpLookbackBars   = 160;  // Bars scanned
input color InpHighColor      = C'255,80,80';
input color InpLowColor       = C'0,255,120';

double State[];
string gPrefix = "";
datetime gLastBar = 0;
int gLastTotal = 0;

int OnInit() {
   SetIndexBuffer(0, State, INDICATOR_DATA);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME, "MAARS V4 Trendlines");
   gPrefix = StringFormat("MAARS4_TL_%I64d_", ChartID());
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason) {
   ObjectsDeleteAll(0, gPrefix);
   ChartRedraw(0);
}

bool IsHigh(const double &h[], int total, int i, int span) {
   if(i < span || i >= total - span) return false;
   for(int k = 1; k <= span; k++) if(h[i] <= h[i-k] || h[i] < h[i+k]) return false;
   return true;
}

bool IsLow(const double &l[], int total, int i, int span) {
   if(i < span || i >= total - span) return false;
   for(int k = 1; k <= span; k++) if(l[i] >= l[i-k] || l[i] > l[i+k]) return false;
   return true;
}

void DrawTL(const string name, datetime t1, double p1, datetime t2, double p2, color clr) {
   if(t1 <= 0 || t2 <= 0 || p1 <= 0.0 || p2 <= 0.0 || t1 == t2) return;
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TREND, 0, t1, p1, t2, p2);
   else {
      ObjectMove(0, name, 0, t1, p1);
      ObjectMove(0, name, 1, t2, p2);
   }
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DOT);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, true);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

void Redraw(const datetime &time[], const double &high[], const double &low[], int total) {
   if(!InpShowTrendlines || total < 40) {
      ObjectsDeleteAll(0, gPrefix);
      return;
   }
   if(time[total - 1] == gLastBar && total == gLastTotal) return;
   gLastBar = time[total - 1];
   gLastTotal = total;
   ObjectsDeleteAll(0, gPrefix);

   int span = MathMax(1, InpSwingSpan);
   int start = MathMax(span, total - MathMax(40, InpLookbackBars));
   double h1 = 0.0, h2 = 0.0, l1 = 0.0, l2 = 0.0;
   datetime ht1 = 0, ht2 = 0, lt1 = 0, lt2 = 0;

   for(int i = total - span - 1; i >= start && !IsStopped(); i--) {
      if(IsHigh(high, total, i, span)) {
         if(h2 == 0.0) { h2 = high[i]; ht2 = time[i]; }
         else if(h1 == 0.0) { h1 = high[i]; ht1 = time[i]; }
      }
      if(IsLow(low, total, i, span)) {
         if(l2 == 0.0) { l2 = low[i]; lt2 = time[i]; }
         else if(l1 == 0.0) { l1 = low[i]; lt1 = time[i]; }
      }
      if(h1 > 0.0 && h2 > 0.0 && l1 > 0.0 && l2 > 0.0) break;
   }
   DrawTL(gPrefix + "HIGH", ht1, h1, ht2, h2, InpHighColor);
   DrawTL(gPrefix + "LOW", lt1, l1, lt2, l2, InpLowColor);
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
   Redraw(time, high, low, rates_total);
   return rates_total;
}
//+------------------------------------------------------------------+

