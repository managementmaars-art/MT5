//+------------------------------------------------------------------+
//| MAARS V4 Bollinger                                               |
//+------------------------------------------------------------------+
#property copyright "MAARS"
#property version   "1.00"
#property strict
#property indicator_chart_window
#property indicator_buffers 3
#property indicator_plots   3

#property indicator_type1   DRAW_LINE
#property indicator_color1  C'80,130,190'
#property indicator_width1  1
#property indicator_label1  "BB Upper"
#property indicator_type2   DRAW_LINE
#property indicator_color2  C'90,90,90'
#property indicator_width2  1
#property indicator_label2  "BB Mid"
#property indicator_type3   DRAW_LINE
#property indicator_color3  C'80,130,190'
#property indicator_width3  1
#property indicator_label3  "BB Lower"
#include "MAARS_V4_DrawCore.mqh"

input int    InpBBPeriod    = 20;    // Bollinger period
input double InpBBDeviation = 2.0;   // Bollinger deviation
input bool   InpVisible     = false; // Visible by default

double Upper[];
double Mid[];
double Lower[];

int OnInit() {
   SetIndexBuffer(0, Upper, INDICATOR_DATA);
   SetIndexBuffer(1, Mid, INDICATOR_DATA);
   SetIndexBuffer(2, Lower, INDICATOR_DATA);
   for(int i = 0; i < 3; i++)
      PlotIndexSetDouble(i, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);
   IndicatorSetString(INDICATOR_SHORTNAME, "MAARS V4 Bollinger");
   return INIT_SUCCEEDED;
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
   ArrayInitialize(Upper, EMPTY_VALUE);
   ArrayInitialize(Mid, EMPTY_VALUE);
   ArrayInitialize(Lower, EMPTY_VALUE);
   int period = MathMax(2, InpBBPeriod);
   if(!InpVisible || rates_total < period) return rates_total;

   for(int i = period - 1; i < rates_total && !IsStopped(); i++) {
      double sum = 0.0;
      for(int k = 0; k < period; k++) sum += close[i - k];
      double mean = sum / period;
      double variance = 0.0;
      for(int k = 0; k < period; k++) {
         double d = close[i - k] - mean;
         variance += d * d;
      }
      double dev = MathSqrt(variance / period) * MathMax(0.1, InpBBDeviation);
      Upper[i] = mean + dev;
      Mid[i] = mean;
      Lower[i] = mean - dev;
   }
   return rates_total;
}
//+------------------------------------------------------------------+

