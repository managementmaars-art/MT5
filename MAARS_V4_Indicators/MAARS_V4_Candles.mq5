//+------------------------------------------------------------------+
//| MAARS V4 Candle Markers                                          |
//+------------------------------------------------------------------+
#property copyright "MAARS"
#property version   "1.00"
#property strict
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1
#property indicator_type1   DRAW_NONE
#property indicator_label1  "Candle Pattern State"
#include "MAARS_V4_DrawCore.mqh"

input bool InpShowCandles  = true; // Show compact candle pattern labels
input int  InpLookbackBars = 40;   // Bars scanned
input int  InpMaxLabels    = 8;    // Max visible labels

double State[];
string gPrefix = "";
datetime gLastBar = 0;
int gLastTotal = 0;

int OnInit() {
   SetIndexBuffer(0, State, INDICATOR_DATA);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME, "MAARS V4 Candles");
   gPrefix = StringFormat("MAARS4_CDL_%I64d_", ChartID());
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

string PatternAt(const double &open[], const double &high[], const double &low[], const double &close[], int i) {
   double range = high[i] - low[i];
   if(range <= 0.0) return "";
   double body = MathAbs(close[i] - open[i]);
   double upper = high[i] - MathMax(open[i], close[i]);
   double lower = MathMin(open[i], close[i]) - low[i];
   if(body <= range * 0.10) return "DOJI";
   if(lower > body * 2.0 && upper < body * 0.7) return "HAMMER";
   if(upper > body * 2.0 && lower < body * 0.7) return "SHOOT";
   if(i <= 0) return "";
   bool bullEngulf = (close[i] > open[i] && close[i-1] < open[i-1] &&
                      close[i] > open[i-1] && open[i] < close[i-1]);
   bool bearEngulf = (close[i] < open[i] && close[i-1] > open[i-1] &&
                      close[i] < open[i-1] && open[i] > close[i-1]);
   if(bullEngulf) return "B-ENG";
   if(bearEngulf) return "S-ENG";
   return "";
}

void DrawText(const string name, datetime t, double price, string text, color clr) {
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TEXT, 0, t, price);
   else
      ObjectMove(0, name, 0, t, price);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 7);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

void Redraw(const datetime &time[], const double &open[], const double &high[],
            const double &low[], const double &close[], int total) {
   if(!InpShowCandles || total < 5) {
      ObjectsDeleteAll(0, gPrefix);
      return;
   }
   if(time[total - 1] == gLastBar && total == gLastTotal) return;
   gLastBar = time[total - 1];
   gLastTotal = total;
   ObjectsDeleteAll(0, gPrefix);

   int start = MathMax(1, total - MathMax(5, InpLookbackBars));
   int drawn = 0;
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   for(int i = total - 2; i >= start && drawn < MathMax(0, InpMaxLabels) && !IsStopped(); i--) {
      string p = PatternAt(open, high, low, close, i);
      if(p == "") continue;
      bool bullish = (p == "HAMMER" || p == "B-ENG");
      color clr = bullish ? C'0,255,120' : C'255,80,80';
      double price = bullish ? low[i] - point * 40.0 : high[i] + point * 40.0;
      DrawText(gPrefix + TimeKey(time[i]), time[i], price, p, clr);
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

