//+------------------------------------------------------------------+
//| MAARS V4 Equal Liquidity                                         |
//+------------------------------------------------------------------+
#property copyright "MAARS"
#property version   "1.00"
#property strict
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1
#property indicator_type1   DRAW_NONE
#property indicator_label1  "Equal Liquidity State"
#include "MAARS_V4_DrawCore.mqh"

input bool   InpShowEqualLiquidity = true; // Draw EQH/EQL
input int    InpSwingSpan          = 2;    // Swing bars on each side
input int    InpLookbackBars       = 160;  // Bars scanned
input double InpTolerancePips      = 5.0;  // Equality tolerance
input int    InpMaxLevels          = 5;    // Max visible levels

double State[];
string gPrefix = "";
datetime gLastBar = 0;
int gLastTotal = 0;

int OnInit() {
   SetIndexBuffer(0, State, INDICATOR_DATA);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME, "MAARS V4 EqualLiquidity");
   gPrefix = StringFormat("MAARS4_EQ_%I64d_", ChartID());
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason) {
   ObjectsDeleteAll(0, gPrefix);
   ChartRedraw(0);
}

double PipSize() {
   string s = _Symbol;
   StringToUpper(s);
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   if(StringFind(s, "XAU") >= 0 || StringFind(s, "XAG") >= 0) return 0.01;
   if(StringFind(s, "JPY") >= 0) return 0.01;
   if(digits == 3 || digits == 5) return point * 10.0;
   return point > 0.0 ? point : 0.0001;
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

string TimeKey(datetime t) {
   string s = TimeToString(t, TIME_DATE | TIME_MINUTES);
   StringReplace(s, ".", "");
   StringReplace(s, ":", "");
   StringReplace(s, " ", "_");
   return s;
}

void DrawEq(const string name, datetime t1, datetime t2, double price, color clr, string labelText) {
   if(price <= 0.0 || t1 <= 0 || t2 <= 0) return;
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TREND, 0, t1, price, t2, price);
   else {
      ObjectMove(0, name, 0, t1, price);
      ObjectMove(0, name, 1, t2, price);
   }
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DOT);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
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
   ObjectSetInteger(0, label, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, label, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, label, OBJPROP_HIDDEN, true);
}

void Redraw(const datetime &time[], const double &high[], const double &low[], int total) {
   if(!InpShowEqualLiquidity || total < 30) {
      ObjectsDeleteAll(0, gPrefix);
      return;
   }
   if(time[total - 1] == gLastBar && total == gLastTotal) return;
   gLastBar = time[total - 1];
   gLastTotal = total;
   ObjectsDeleteAll(0, gPrefix);

   int span = MathMax(1, InpSwingSpan);
   int start = MathMax(span, total - MathMax(30, InpLookbackBars));
   double tol = MathMax(InpTolerancePips * PipSize(), SymbolInfoDouble(_Symbol, SYMBOL_POINT) * 10.0);
   int drawn = 0;

   double prevH = 0.0, prevL = 0.0;
   datetime prevHT = 0, prevLT = 0;
   for(int i = start; i < total - span && drawn < MathMax(0, InpMaxLevels) && !IsStopped(); i++) {
      if(IsHigh(high, total, i, span)) {
         if(prevH > 0.0 && MathAbs(high[i] - prevH) <= tol) {
            double eq = (high[i] + prevH) * 0.5;
            DrawEq(gPrefix + "H_" + TimeKey(time[i]), prevHT, time[i], eq, C'0,200,255', "EQH");
            drawn++;
         }
         prevH = high[i]; prevHT = time[i];
      }
      if(IsLow(low, total, i, span)) {
         if(prevL > 0.0 && MathAbs(low[i] - prevL) <= tol) {
            double eq = (low[i] + prevL) * 0.5;
            DrawEq(gPrefix + "L_" + TimeKey(time[i]), prevLT, time[i], eq, C'0,200,255', "EQL");
            drawn++;
         }
         prevL = low[i]; prevLT = time[i];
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
   Redraw(time, high, low, rates_total);
   return rates_total;
}
//+------------------------------------------------------------------+

