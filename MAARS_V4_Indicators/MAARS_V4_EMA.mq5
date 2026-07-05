//+------------------------------------------------------------------+
//| MAARS V4 EMA                                                     |
//+------------------------------------------------------------------+
#property copyright "MAARS"
#property version   "1.00"
#property strict
#property indicator_chart_window
#property indicator_buffers 3
#property indicator_plots   3

#property indicator_type1   DRAW_LINE
#property indicator_color1  C'0,200,255'
#property indicator_width1  1
#property indicator_label1  "EMA20"
#property indicator_type2   DRAW_LINE
#property indicator_color2  C'255,200,0'
#property indicator_width2  1
#property indicator_label2  "EMA50"
#property indicator_type3   DRAW_LINE
#property indicator_color3  C'255,100,0'
#property indicator_width3  2
#property indicator_label3  "EMA200"
#include "MAARS_V4_DrawCore.mqh"

input bool InpShowEMA20  = true;  // Show EMA20
input bool InpShowEMA50  = true;  // Show EMA50
input bool InpShowEMA200 = true;  // Show EMA200

double Ema20[];
double Ema50[];
double Ema200[];

int OnInit() {
   SetIndexBuffer(0, Ema20, INDICATOR_DATA);
   SetIndexBuffer(1, Ema50, INDICATOR_DATA);
   SetIndexBuffer(2, Ema200, INDICATOR_DATA);
   for(int i = 0; i < 3; i++)
      PlotIndexSetDouble(i, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);
   IndicatorSetString(INDICATOR_SHORTNAME, "MAARS V4 EMA");
   return INIT_SUCCEEDED;
}

void FillEMA(const double &close[], const int rates_total,
             const int period, double &buffer[], const bool enabled) {
   ArrayInitialize(buffer, EMPTY_VALUE);
   if(!enabled || rates_total < period) return;
   double k = 2.0 / (period + 1.0);
   double ema = close[0];
   for(int i = 0; i < rates_total && !IsStopped(); i++) {
      if(i == 0) ema = close[i];
      else       ema = close[i] * k + ema * (1.0 - k);
      if(i >= period - 1) buffer[i] = ema;
   }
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
   FillEMA(close, rates_total, 20, Ema20, InpShowEMA20);
   FillEMA(close, rates_total, 50, Ema50, InpShowEMA50);
   FillEMA(close, rates_total, 200, Ema200, InpShowEMA200);
   return rates_total;
}
//+------------------------------------------------------------------+

