//+------------------------------------------------------------------+
//| MAARS V4 Patterns                                                |
//+------------------------------------------------------------------+
#property copyright "MAARS"
#property version   "1.00"
#property strict
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1
#property indicator_type1   DRAW_NONE
#property indicator_label1  "Pattern State"
#include "MAARS_V4_DrawCore.mqh"

input bool  InpShowPatterns = true; // Draw compact neckline/pattern hints
input int   InpLookbackBars = 80;   // Bars scanned
input color InpColor        = C'200,200,0';

double State[];
string gPrefix = "";
datetime gLastBar = 0;
int gLastTotal = 0;

int OnInit() {
   SetIndexBuffer(0, State, INDICATOR_DATA);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME, "MAARS V4 Patterns");
   gPrefix = StringFormat("MAARS4_PAT_%I64d_", ChartID());
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason) {
   ObjectsDeleteAll(0, gPrefix);
   ChartRedraw(0);
}

void DrawLine(const string name, datetime t1, datetime t2, double price, string labelText) {
   if(t1 <= 0 || t2 <= 0 || price <= 0.0) return;
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TREND, 0, t1, price, t2, price);
   else {
      ObjectMove(0, name, 0, t1, price);
      ObjectMove(0, name, 1, t2, price);
   }
   ObjectSetInteger(0, name, OBJPROP_COLOR, InpColor);
   ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DASHDOTDOT);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, true);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);

   string label = name + "_L";
   if(ObjectFind(0, label) < 0)
      ObjectCreate(0, label, OBJ_TEXT, 0, t2, price);
   else
      ObjectMove(0, label, 0, t2, price);
   ObjectSetString(0, label, OBJPROP_TEXT, labelText);
   ObjectSetString(0, label, OBJPROP_FONT, "Arial");
   ObjectSetInteger(0, label, OBJPROP_FONTSIZE, 7);
   ObjectSetInteger(0, label, OBJPROP_COLOR, InpColor);
   ObjectSetInteger(0, label, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, label, OBJPROP_HIDDEN, true);
}

int MinIndex(const double &arr[], int from, int count) {
   int best = from;
   for(int i = from + 1; i < from + count; i++) if(arr[i] < arr[best]) best = i;
   return best;
}

int MaxIndex(const double &arr[], int from, int count) {
   int best = from;
   for(int i = from + 1; i < from + count; i++) if(arr[i] > arr[best]) best = i;
   return best;
}

void Redraw(const datetime &time[], const double &high[], const double &low[], int total) {
   if(!InpShowPatterns || total < 40) {
      ObjectsDeleteAll(0, gPrefix);
      return;
   }
   if(time[total - 1] == gLastBar && total == gLastTotal) return;
   gLastBar = time[total - 1];
   gLastTotal = total;
   ObjectsDeleteAll(0, gPrefix);

   int span = MathMin(MathMax(30, InpLookbackBars), total - 5);
   int a = total - span;
   int third = MathMax(8, span / 3);
   int p1 = MaxIndex(high, a, third);
   int p2 = MaxIndex(high, a + third, third);
   int p3 = MaxIndex(high, a + 2 * third, span - 2 * third);
   int v1 = MinIndex(low, a, third);
   int v2 = MinIndex(low, a + third, third);
   int v3 = MinIndex(low, a + 2 * third, span - 2 * third);

   double range = high[p1] - low[v1];
   for(int i = a; i < total; i++) range = MathMax(range, high[i] - low[i]);
   double tol = MathMax(range * 0.20, SymbolInfoDouble(_Symbol, SYMBOL_POINT) * 50.0);

   if(MathAbs(high[p1] - high[p3]) <= tol && high[p2] > high[p1] + tol * 0.25) {
      double neck = (low[v1] + low[v3]) * 0.5;
      DrawLine(gPrefix + "HS", time[v1], time[v3], neck, "H&S neck");
   } else if(MathAbs(low[v1] - low[v3]) <= tol && low[v2] < low[v1] - tol * 0.25) {
      double neck = (high[p1] + high[p3]) * 0.5;
      DrawLine(gPrefix + "IHS", time[p1], time[p3], neck, "Inv H&S neck");
   } else if(MathAbs(high[p1] - high[p3]) <= tol) {
      DrawLine(gPrefix + "DT", time[p1], time[p3], (high[p1] + high[p3]) * 0.5, "Double top");
   } else if(MathAbs(low[v1] - low[v3]) <= tol) {
      DrawLine(gPrefix + "DB", time[v1], time[v3], (low[v1] + low[v3]) * 0.5, "Double bottom");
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
   Redraw(time, high, low, rates_total);
   return rates_total;
}
//+------------------------------------------------------------------+

