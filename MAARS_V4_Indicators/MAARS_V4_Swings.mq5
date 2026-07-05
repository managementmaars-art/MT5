//+------------------------------------------------------------------+
//| MAARS V4 Swings                                                  |
//+------------------------------------------------------------------+
#property copyright "MAARS"
#property version   "1.00"
#property strict
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots   2

#property indicator_type1   DRAW_ARROW
#property indicator_color1  C'255,80,80'
#property indicator_width1  1
#property indicator_label1  "Swing High"
#property indicator_type2   DRAW_ARROW
#property indicator_color2  C'0,255,120'
#property indicator_width2  1
#property indicator_label2  "Swing Low"
#include "MAARS_V4_DrawCore.mqh"

input int  InpSwingSpan  = 2;     // Bars on each side
input bool InpShowSwings = true;  // Show swing arrows

double SwingHigh[];
double SwingLow[];

int OnInit() {
   SetIndexBuffer(0, SwingHigh, INDICATOR_DATA);
   SetIndexBuffer(1, SwingLow, INDICATOR_DATA);
   PlotIndexSetInteger(0, PLOT_ARROW, 218);
   PlotIndexSetInteger(1, PLOT_ARROW, 217);
   PlotIndexSetInteger(0, PLOT_ARROW_SHIFT, -6);
   PlotIndexSetInteger(1, PLOT_ARROW_SHIFT, 6);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);
   IndicatorSetString(INDICATOR_SHORTNAME, "MAARS V4 Swings");
   return INIT_SUCCEEDED;
}

double PipSize() {
   string s = _Symbol;
   StringToUpper(s);
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   if(StringFind(s, "XAU") >= 0 || StringFind(s, "XAG") >= 0) return 0.01;
   if(StringFind(s, "JPY") >= 0) return 0.01;
   if(StringFind(s, "BTC") >= 0 || StringFind(s, "ETH") >= 0 ||
      StringFind(s, "NAS") >= 0 || StringFind(s, "US30") >= 0) return 1.0;
   if(digits == 3 || digits == 5) return point * 10.0;
   return (point > 0.0 ? point : 0.0001);
}

bool IsSwingHighAt(const double &high[], const int rates_total, const int idx, const int span) {
   if(idx < span || idx >= rates_total - span) return false;
   for(int k = 1; k <= span; k++) {
      if(high[idx] <= high[idx - k]) return false;
      if(high[idx] <  high[idx + k]) return false;
   }
   return true;
}

bool IsSwingLowAt(const double &low[], const int rates_total, const int idx, const int span) {
   if(idx < span || idx >= rates_total - span) return false;
   for(int k = 1; k <= span; k++) {
      if(low[idx] >= low[idx - k]) return false;
      if(low[idx] >  low[idx + k]) return false;
   }
   return true;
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
   ArrayInitialize(SwingHigh, EMPTY_VALUE);
   ArrayInitialize(SwingLow, EMPTY_VALUE);
   if(!InpShowSwings) return rates_total;

   int span = MathMax(1, InpSwingSpan);
   double pip = PipSize();
   for(int i = span; i < rates_total - span && !IsStopped(); i++) {
      if(IsSwingHighAt(high, rates_total, i, span)) SwingHigh[i] = high[i] + 2.0 * pip;
      if(IsSwingLowAt(low, rates_total, i, span)) SwingLow[i] = low[i] - 2.0 * pip;
   }
   return rates_total;
}
//+------------------------------------------------------------------+

