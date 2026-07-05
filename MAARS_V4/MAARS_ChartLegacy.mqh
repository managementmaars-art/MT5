//+------------------------------------------------------------------+
//| MAARS V4 Legacy Chart Drawing                                    |
//| Kept separate from the EA hub. Modular indicators are preferred.  |
//+------------------------------------------------------------------+

//+------------------------------------------------------------------+
//| Chart visualization helpers                                      |
//+------------------------------------------------------------------+
void ChartClean() {
   int total = ObjectsTotal(0);
   for(int i = total - 1; i >= 0; i--) {
      string name = ObjectName(0, i);
      if(StringFind(name, DRAW_PREFIX) == 0 || StringFind(name, "MAARS4_") == 0)
         ObjectDelete(0, name);
   }
   ChartRedraw();
}

datetime DrawForwardTime(const datetime t1) {
   int secs = PeriodSeconds(SignalTF);
   if(secs <= 0) secs = 300;
   return (datetime)(t1 + MathMax(1, DrawBarsForward) * secs);
}

string ChartTimeKey(const datetime t) {
   string s = TimeToString(t, TIME_DATE|TIME_MINUTES);
   StringReplace(s, ".", "");
   StringReplace(s, ":", "");
   StringReplace(s, " ", "_");
   return s;
}

void ChartCleanOld() {
   if(!DrawChartSignals) return;
   datetime cutoff = TimeCurrent() - 60 * 60 * 24 * 7;
   int total = ObjectsTotal(0);
   for(int i = total - 1; i >= 0; i--) {
      string name = ObjectName(0, i);
      if(StringFind(name, DRAW_PREFIX) != 0) continue;
      datetime objTime = (datetime)ObjectGetInteger(0, name, OBJPROP_TIME, 0);
      if(objTime > 0 && objTime < cutoff)
         ObjectDelete(0, name);
   }
   ChartRedraw();
}

int SeriesShiftFromClosedArrayIndex(const int nBars, const int idx) {
   int shift = nBars - idx;  // CopyRates(..., shift=1): newest array bar maps to series shift 1
   if(shift < 1) shift = 1;
   return shift;
}

datetime TimeFromClosedArrayIndex(const int nBars, const int idx) {
   return iTime(_Symbol, SignalTF, SeriesShiftFromClosedArrayIndex(nBars, idx));
}

datetime DrawStructureForwardTime(const datetime t1) {
   int secs = PeriodSeconds(SignalTF);
   if(secs <= 0) secs = 300;
   return (datetime)(t1 + MathMax(1, StructureExtendBars) * secs);
}

bool PredictionDrawRelevant(const datetime barTime, const int direction,
                            const double entryPrice, const double slPrice,
                            const double tpPrice, const double pip) {
   if(barTime != gLastPredictionBarTime) return true;
   if(direction != gLastPredictionDir) return true;

   bool entryVisibleNow  = (entryPrice > 0.0);
   bool entryVisibleLast = (gLastPredictionEntry > 0.0);
   bool slVisibleNow     = (slPrice > 0.0);
   bool slVisibleLast    = (gLastPredictionSL > 0.0);
   bool tpVisibleNow     = (tpPrice > 0.0);
   bool tpVisibleLast    = (gLastPredictionTP > 0.0);
   if(entryVisibleNow != entryVisibleLast) return true;
   if(slVisibleNow    != slVisibleLast)    return true;
   if(tpVisibleNow    != tpVisibleLast)    return true;

   bool anchoredTrade = (gDrawDir != 0 || gDrawEntry > 0.0 || gDrawSL > 0.0 || gDrawTP > 0.0);
   if(!anchoredTrade) return false;

   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double tol = MathMax((pip > 0.0 ? pip * 2.0 : 0.0), point * 10.0);
   if(tol <= 0.0) tol = 0.0000001;

   if(MathAbs(entryPrice - gLastPredictionEntry) > tol) return true;
   if(MathAbs(slPrice    - gLastPredictionSL)    > tol) return true;
   if(MathAbs(tpPrice    - gLastPredictionTP)    > tol) return true;
   return false;
}

void RememberPredictionDraw(const datetime barTime, const int direction,
                            const double entryPrice, const double slPrice,
                            const double tpPrice) {
   gLastPredictionBarTime = barTime;
   gLastPredictionDir     = direction;
   gLastPredictionEntry   = entryPrice;
   gLastPredictionSL      = slPrice;
   gLastPredictionTP      = tpPrice;
}

bool IsSwingHighAt(const double &highs[], const int nBars, const int idx, const int span) {
   if(idx < span || idx >= nBars - span) return false;
   for(int k=1; k<=span; k++) {
      if(highs[idx] <= highs[idx-k]) return false;
      if(highs[idx] <  highs[idx+k]) return false;
   }
   return true;
}

bool IsSwingLowAt(const double &lows[], const int nBars, const int idx, const int span) {
   if(idx < span || idx >= nBars - span) return false;
   for(int k=1; k<=span; k++) {
      if(lows[idx] >= lows[idx-k]) return false;
      if(lows[idx] >  lows[idx+k]) return false;
   }
   return true;
}

void DrawSegment(const string name, const datetime t1, const datetime t2,
                 const double price, const color clr,
                 const int width=1, const int style=STYLE_SOLID) {
   if(!DrawChartSignals || t1 <= 0 || t2 <= 0 || price <= 0.0) return;
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TREND, 0, t1, price, t2, price);
   else {
      ObjectMove(0, name, 0, t1, price);
      ObjectMove(0, name, 1, t2, price);
   }
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
}

void DrawFixedZone(const string name, const datetime t1, const datetime t2,
                   const double priceHigh, const double priceLow, const color clr) {
   if(!DrawChartSignals || t1 <= 0 || t2 <= 0 || priceHigh <= priceLow) return;
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_RECTANGLE, 0, t1, priceHigh, t2, priceLow);
   else {
      ObjectMove(0, name, 0, t1, priceHigh);
      ObjectMove(0, name, 1, t2, priceLow);
   }
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FILL, true);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
}

int FindOrderBlockIndex(const double &opens[], const double &closes[],
                        const int fromIdx, const bool bullishBreak) {
   int start = MathMin(fromIdx, ArraySize(opens)-1);
   int stop  = MathMax(0, start - 14);
   for(int i=start; i>=stop; i--) {
      bool bearishCandle = (closes[i] < opens[i]);
      bool bullishCandle = (closes[i] > opens[i]);
      if(bullishBreak && bearishCandle) return i;
      if(!bullishBreak && bullishCandle) return i;
   }
   return -1;
}

void DrawHLine(const string name, const datetime t1, const double price,
               const color clr, const int width=2, const int style=STYLE_SOLID) {
   if(!DrawChartSignals) return;
   datetime t2 = DrawPredictedLevels ? DrawForwardTime(t1) : t1;
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TREND, 0, t1, price, t2, price);
   else {
      ObjectMove(0, name, 0, t1, price);
      ObjectMove(0, name, 1, t2, price);
   }
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, DrawPredictedLevels);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
}

void DrawZone(const string prefix, const datetime t1, const datetime t2,
              const double priceHigh, const double priceLow, const color clr) {
   if(!DrawChartSignals || priceHigh <= priceLow) return;
   string name = prefix + ChartTimeKey(t1);
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_RECTANGLE, 0, t1, priceHigh, t2, priceLow);
   else {
      ObjectMove(0, name, 0, t1, priceHigh);
      ObjectMove(0, name, 1, t2, priceLow);
   }
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FILL, true);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
}

void DrawLabel(const string name, const datetime t, const double price,
               const string text, const color clr, const int fontSize=12,
               const color bgColor=clrNONE, const color borderColor=clrNONE) {
   if(!DrawChartSignals) return;

   if(bgColor != clrNONE) {
      string rectName = name + "_bg";
      int secs = PeriodSeconds(SignalTF);
      if(secs <= 0) secs = 300;
      int sideBars = MathMax(3, MathMin(14, (int)MathCeil((double)StringLen(text) * 0.45)));
      datetime t1 = (datetime)(t - sideBars * secs);
      datetime t2 = (datetime)(t + sideBars * secs);
      double pip = GetPipSize(_Symbol);
      if(pip <= 0.0) pip = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
      double pricePad = MathMax(pip * (double)MathMax(2, fontSize), SymbolInfoDouble(_Symbol, SYMBOL_POINT) * 30.0);
      double priceHigh = price + pricePad;
      double priceLow  = price - pricePad;
      if(ObjectFind(0, rectName) < 0)
         ObjectCreate(0, rectName, OBJ_RECTANGLE, 0, t1, priceHigh, t2, priceLow);
      else {
         ObjectMove(0, rectName, 0, t1, priceHigh);
         ObjectMove(0, rectName, 1, t2, priceLow);
      }
      ObjectSetInteger(0, rectName, OBJPROP_COLOR, borderColor != clrNONE ? borderColor : clr);
      ObjectSetInteger(0, rectName, OBJPROP_BGCOLOR, bgColor);
      ObjectSetInteger(0, rectName, OBJPROP_FILL, true);
      ObjectSetInteger(0, rectName, OBJPROP_BACK, false);
      ObjectSetInteger(0, rectName, OBJPROP_STYLE, STYLE_SOLID);
      ObjectSetInteger(0, rectName, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, rectName, OBJPROP_ZORDER, 8);
   }

   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TEXT, 0, t, price);
   else
      ObjectMove(0, name, 0, t, price);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, fontSize);
   ObjectSetString(0, name, OBJPROP_FONT, UseBoldFont ? "Arial Bold" : "Arial");
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_ZORDER, 10);
}

void DrawArrow(const string name, const datetime t, const double price, const color clr, const bool up) {
   if(!DrawChartSignals) return;
   int arrowCode = up ? 241 : 242;
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_ARROW, 0, t, price);
   else
      ObjectMove(0, name, 0, t, price);
   ObjectSetInteger(0, name, OBJPROP_ARROWCODE, arrowCode);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 3);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
}

//+------------------------------------------------------------------+
//| DRAW EMA 50 & 200 LINES                                         |
//+------------------------------------------------------------------+
void DrawEMAs(const string suffix, const double ema50, const double ema200) {
   if(!DrawChartSignals) return;
   datetime t0 = iTime(_Symbol, SignalTF, 0);
   datetime t1 = DrawForwardTime(t0);
   string labelPrefix = (suffix == "") ? "EMA" : suffix;

   if(ema50 > 0.0) {
      string n50 = DRAW_PREFIX+"EMA50";
      if(ObjectFind(0, n50) < 0)
         ObjectCreate(0, n50, OBJ_TREND, 0, t0, ema50, t1, ema50);
      else {
         ObjectMove(0, n50, 0, t0, ema50);
         ObjectMove(0, n50, 1, t1, ema50);
      }
      ObjectSetInteger(0, n50, OBJPROP_COLOR, (color)C'255,200,0');
      ObjectSetInteger(0, n50, OBJPROP_WIDTH, 1);
      ObjectSetInteger(0, n50, OBJPROP_STYLE, STYLE_SOLID);
      ObjectSetInteger(0, n50, OBJPROP_RAY_RIGHT, true);
      ObjectSetInteger(0, n50, OBJPROP_SELECTABLE, false);
      DrawLabel(DRAW_PREFIX+"EMA50_LBL", t1, ema50, labelPrefix+" 50", (color)C'255,200,0', 8);
   }

   if(ema200 > 0.0) {
      string n200 = DRAW_PREFIX+"EMA200";
      if(ObjectFind(0, n200) < 0)
         ObjectCreate(0, n200, OBJ_TREND, 0, t0, ema200, t1, ema200);
      else {
         ObjectMove(0, n200, 0, t0, ema200);
         ObjectMove(0, n200, 1, t1, ema200);
      }
      ObjectSetInteger(0, n200, OBJPROP_COLOR, (color)C'255,100,0');
      ObjectSetInteger(0, n200, OBJPROP_WIDTH, 2);
      ObjectSetInteger(0, n200, OBJPROP_STYLE, STYLE_DASH);
      ObjectSetInteger(0, n200, OBJPROP_RAY_RIGHT, true);
      ObjectSetInteger(0, n200, OBJPROP_SELECTABLE, false);
      DrawLabel(DRAW_PREFIX+"EMA200_LBL", t1, ema200, labelPrefix+" 200", (color)C'255,100,0', 8);
   }
}

//+------------------------------------------------------------------+
//| DRAW KILL ZONE VERTICAL LINES                                   |
//+------------------------------------------------------------------+
void DrawKillZones() {
   if(!DrawChartSignals) return;
   datetime now = TimeGMT();
   MqlDateTime dt;
   TimeToStruct(now, dt);

   dt.hour = 8; dt.min = 0; dt.sec = 0;
   datetime londonOpen = StructToTime(dt);
   dt.hour = 13; dt.min = 0; dt.sec = 0;
   datetime nyOpen = StructToTime(dt);

   if(londonOpen < now) londonOpen += 86400;
   if(nyOpen < now) nyOpen += 86400;

   double hi = iHigh(_Symbol, SignalTF, 0);
   double lo = iLow(_Symbol, SignalTF, 0);
   if(hi <= 0.0) hi = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(lo <= 0.0) lo = hi;

   string lz = DRAW_PREFIX+"LDN_KZ";
   if(ObjectFind(0, lz) < 0)
      ObjectCreate(0, lz, OBJ_VLINE, 0, londonOpen, 0);
   else
      ObjectMove(0, lz, 0, londonOpen, 0);
   ObjectSetInteger(0, lz, OBJPROP_COLOR, (color)C'50,150,255');
   ObjectSetInteger(0, lz, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, lz, OBJPROP_STYLE, STYLE_SOLID);
   ObjectSetInteger(0, lz, OBJPROP_SELECTABLE, false);
   DrawLabel(DRAW_PREFIX+"LDN_LBL", (datetime)(londonOpen + 1800), hi, "LONDON", (color)C'50,150,255', 8);

   string nz = DRAW_PREFIX+"NY_KZ";
   if(ObjectFind(0, nz) < 0)
      ObjectCreate(0, nz, OBJ_VLINE, 0, nyOpen, 0);
   else
      ObjectMove(0, nz, 0, nyOpen, 0);
   ObjectSetInteger(0, nz, OBJPROP_COLOR, (color)C'255,150,50');
   ObjectSetInteger(0, nz, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, nz, OBJPROP_STYLE, STYLE_SOLID);
   ObjectSetInteger(0, nz, OBJPROP_SELECTABLE, false);
   DrawLabel(DRAW_PREFIX+"NY_LBL", (datetime)(nyOpen + 1800), lo, "NEW YORK", (color)C'255,150,50', 8);
}

//+------------------------------------------------------------------+
//| DRAW TRENDLINE BREAK                                            |
//+------------------------------------------------------------------+
void DrawTrendlineBreak(const double &highs[], const double &lows[], const int nBars, const int direction) {
   if(!DrawChartSignals || nBars < 12 || direction == 0) return;
   int start = nBars - 10;
   double lineSrc[];
   ArrayResize(lineSrc, nBars);
   for(int i = 0; i < nBars; i++)
      lineSrc[i] = (direction == 1) ? highs[i] : lows[i];

   double slope = LinearSlope(lineSrc, start, 10);
   if((direction == 1 && slope >= 0.0) || (direction == -1 && slope <= 0.0)) return;

   double sumX = 0.0, sumY = 0.0;
   for(int i = 0; i < 10; i++) { sumX += i; sumY += lineSrc[start+i]; }
   double intercept = (sumY - slope * sumX) / 10.0;
   double lineStart = intercept;
   double lineEnd = slope * 9.0 + intercept;

   datetime tStart = iTime(_Symbol, SignalTF, SeriesShiftFromClosedArrayIndex(nBars, start));
   datetime tEnd = iTime(_Symbol, SignalTF, SeriesShiftFromClosedArrayIndex(nBars, start + 9));

   string trName = DRAW_PREFIX+"TREND";
   if(ObjectFind(0, trName) < 0)
      ObjectCreate(0, trName, OBJ_TREND, 0, tStart, lineStart, tEnd, lineEnd);
   else {
      ObjectMove(0, trName, 0, tStart, lineStart);
      ObjectMove(0, trName, 1, tEnd, lineEnd);
   }

   ObjectSetInteger(0, trName, OBJPROP_COLOR, (direction == 1) ? ColorBull : ColorBear);
   ObjectSetInteger(0, trName, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, trName, OBJPROP_STYLE, STYLE_DOT);
   ObjectSetInteger(0, trName, OBJPROP_RAY_RIGHT, true);
   ObjectSetInteger(0, trName, OBJPROP_SELECTABLE, false);
}

//+------------------------------------------------------------------+
//| DRAW CHART PATTERN STRUCTURE (Necklines/Resistance)             |
//+------------------------------------------------------------------+
void DrawPatternStructure(const double &highs[], const double &lows[], const int nBars) {
   if(!DrawChartSignals || nBars < 35) return;

   int p1 = ArrayMaximum(highs, nBars - 30, 10);
   int p3 = ArrayMaximum(highs, nBars - 10, 10);
   int v1 = ArrayMinimum(lows,  nBars - 30, 10);
   int v3 = ArrayMinimum(lows,  nBars - 10, 10);

   if(p1 >= 0 && p3 >= 0 && v1 >= 0 && v3 >= 0) {
      double neckline = (lows[v1] + lows[v3]) * 0.5;
      datetime t1 = iTime(_Symbol, SignalTF, SeriesShiftFromClosedArrayIndex(nBars, v1));
      datetime t3 = iTime(_Symbol, SignalTF, SeriesShiftFromClosedArrayIndex(nBars, v3));
      if(t1 <= 0 || t3 <= 0) return;

      string nlName = DRAW_PREFIX+"NECK";
      if(ObjectFind(0, nlName) < 0)
         ObjectCreate(0, nlName, OBJ_TREND, 0, t1, neckline, t3, neckline);
      else {
         ObjectMove(0, nlName, 0, t1, neckline);
         ObjectMove(0, nlName, 1, t3, neckline);
      }
      ObjectSetInteger(0, nlName, OBJPROP_COLOR, (color)C'200,200,0');
      ObjectSetInteger(0, nlName, OBJPROP_WIDTH, 2);
      ObjectSetInteger(0, nlName, OBJPROP_STYLE, STYLE_DASHDOTDOT);
      ObjectSetInteger(0, nlName, OBJPROP_RAY_RIGHT, true);
      ObjectSetInteger(0, nlName, OBJPROP_SELECTABLE, false);
      DeleteChartObjectWithBg(DRAW_PREFIX+"NECK_LBL");
   }
}

void DeleteChartObjectWithBg(const string name) {
   if(ObjectFind(0, name) >= 0)
      ObjectDelete(0, name);
   string bgName = name + "_bg";
   if(ObjectFind(0, bgName) >= 0)
      ObjectDelete(0, bgName);
}

void ClearPredictiveSide(const string pfx) {
   DeleteChartObjectWithBg(pfx+"_TRIGGER");
   DeleteChartObjectWithBg(pfx+"_TRIGGER_LBL");
   DeleteChartObjectWithBg(pfx+"_ENTRY");
   DeleteChartObjectWithBg(pfx+"_ENTRY_LBL");
   DeleteChartObjectWithBg(pfx+"_SL");
   DeleteChartObjectWithBg(pfx+"_SL_LBL");
   DeleteChartObjectWithBg(pfx+"_TP1");
   DeleteChartObjectWithBg(pfx+"_TP1_LBL");
   DeleteChartObjectWithBg(pfx+"_TP2");
   DeleteChartObjectWithBg(pfx+"_TP2_LBL");
   DeleteChartObjectWithBg(pfx+"_TP3");
   DeleteChartObjectWithBg(pfx+"_TP3_LBL");
}

void ClearLegacyPredictiveTradeProjection() {
   DeleteChartObjectWithBg(DRAW_PREFIX+"PROJ_REWARD");
   DeleteChartObjectWithBg(DRAW_PREFIX+"PROJ_RISK");
   DeleteChartObjectWithBg(DRAW_PREFIX+"ENTRY");
   DeleteChartObjectWithBg(DRAW_PREFIX+"ENTRY_LBL");
   DeleteChartObjectWithBg(DRAW_PREFIX+"SL");
   DeleteChartObjectWithBg(DRAW_PREFIX+"SL_LBL");
   DeleteChartObjectWithBg(DRAW_PREFIX+"TP1");
   DeleteChartObjectWithBg(DRAW_PREFIX+"TP1_LBL");
   DeleteChartObjectWithBg(DRAW_PREFIX+"TP2");
   DeleteChartObjectWithBg(DRAW_PREFIX+"TP2_LBL");
   DeleteChartObjectWithBg(DRAW_PREFIX+"TP3");
   DeleteChartObjectWithBg(DRAW_PREFIX+"TP3_LBL");
   DeleteChartObjectWithBg(DRAW_PREFIX+"PROJ_REASON");
}

void ClearPredictiveTradeProjection() {
   ClearLegacyPredictiveTradeProjection();
   ClearPredictiveSide(DRAW_PREFIX+"PBUY");
   ClearPredictiveSide(DRAW_PREFIX+"PSELL");
   DeleteChartObjectWithBg(DRAW_PREFIX+"P_REASON");
}

void ClearSignalMarker() {
   DeleteChartObjectWithBg(DRAW_PREFIX+"BIAS");
   DeleteChartObjectWithBg(DRAW_PREFIX+"BIAS_LBL");
   DeleteChartObjectWithBg(DRAW_PREFIX+"REASON");
}

void ClearMarketStructureObjects() {
   int total = ObjectsTotal(0);
   for(int i = total - 1; i >= 0; i--) {
      string name = ObjectName(0, i);
      if(StringFind(name, DRAW_PREFIX+"EQH_") == 0 ||
         StringFind(name, DRAW_PREFIX+"EQL_") == 0 ||
         StringFind(name, DRAW_PREFIX+"MS_UP_") == 0 ||
         StringFind(name, DRAW_PREFIX+"MS_DN_") == 0 ||
         StringFind(name, DRAW_PREFIX+"OB_B_") == 0 ||
         StringFind(name, DRAW_PREFIX+"OB_S_") == 0 ||
         StringFind(name, DRAW_PREFIX+"OB_BLBL_") == 0 ||
         StringFind(name, DRAW_PREFIX+"OB_SLBL_") == 0 ||
         StringFind(name, DRAW_PREFIX+"FVG_B_") == 0 ||
         StringFind(name, DRAW_PREFIX+"FVG_S_") == 0 ||
         StringFind(name, DRAW_PREFIX+"PD_") == 0 ||
         StringFind(name, DRAW_PREFIX+"PAT") == 0 ||
         StringFind(name, DRAW_PREFIX+"NECK") == 0 ||
         StringFind(name, DRAW_PREFIX+"TREND") == 0)
         ObjectDelete(0, name);
   }
}

void ClearCRTLevels() {
   string prefix = DRAW_PREFIX + "CRT_";
   int total = ObjectsTotal(0);
   for(int i = total - 1; i >= 0; i--) {
      string name = ObjectName(0, i);
      if(StringFind(name, prefix) == 0)
         ObjectDelete(0, name);
   }
}

void DrawCRTCandleGlyph(const string pfx, const datetime tLeft, const datetime tRight,
                        const double open, const double high, const double low,
                        const double close, const double pip, const string label) {
   if(open <= 0.0 || high <= 0.0 || low <= 0.0 || close <= 0.0 || high <= low) return;

   color c = (close >= open) ? ColorBull : ColorBear;
   color bg = (close >= open) ? (color)C'0,70,35' : (color)C'70,20,25';
   datetime tMid = (datetime)((long)tLeft + ((long)tRight - (long)tLeft) / 2);
   double bodyHigh = MathMax(open, close);
   double bodyLow  = MathMin(open, close);
   double minBody  = MathMax(pip * 2.0, (high - low) * 0.025);
   if(bodyHigh - bodyLow < minBody) {
      double mid = (bodyHigh + bodyLow) * 0.5;
      bodyHigh = mid + minBody * 0.5;
      bodyLow  = mid - minBody * 0.5;
   }

   string wick = pfx + "_WICK";
   if(ObjectFind(0, wick) < 0)
      ObjectCreate(0, wick, OBJ_TREND, 0, tMid, high, tMid, low);
   else {
      ObjectMove(0, wick, 0, tMid, high);
      ObjectMove(0, wick, 1, tMid, low);
   }
   ObjectSetInteger(0, wick, OBJPROP_COLOR, c);
   ObjectSetInteger(0, wick, OBJPROP_WIDTH, MathMax(1, LineWidth));
   ObjectSetInteger(0, wick, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, wick, OBJPROP_SELECTABLE, false);

   string body = pfx + "_BODY";
   if(ObjectFind(0, body) < 0)
      ObjectCreate(0, body, OBJ_RECTANGLE, 0, tLeft, bodyHigh, tRight, bodyLow);
   else {
      ObjectMove(0, body, 0, tLeft, bodyHigh);
      ObjectMove(0, body, 1, tRight, bodyLow);
   }
   ObjectSetInteger(0, body, OBJPROP_COLOR, c);
   ObjectSetInteger(0, body, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, body, OBJPROP_FILL, true);
   ObjectSetInteger(0, body, OBJPROP_BACK, false);
   ObjectSetInteger(0, body, OBJPROP_SELECTABLE, false);

   DrawLabel(pfx+"_LBL", tMid, high + MathMax(pip * 8.0, (high - low) * 0.06),
             label, c, MathMax(7, MathMin(9, LabelFontSize - 6)));
}

void DrawCRTKeyLevels(const datetime t0, const datetime labelT, const double pip) {
   static datetime lastCRTDrawTime = 0;
   if(!DrawChartSignals || !UseCRTLogic || !DrawCRTLevels || !gCRT_Valid) {
      ClearCRTLevels();
      lastCRTDrawTime = 0;
      return;
   }

   if(gCRT_Time != lastCRTDrawTime) {
      ClearCRTLevels();
      lastCRTDrawTime = gCRT_Time;
   }

   datetime startTime = (gCRT_Time > 0) ? gCRT_Time : t0;
   datetime endTime = DrawStructureForwardTime(t0);
   if(endTime <= startTime) endTime = labelT;

   string key = ChartTimeKey(startTime);
   double pad = MathMax(pip * 8.0, (gCRT_High - gCRT_Low) * 0.03);
   int wide = MathMax(1, CRT_LineWidth);

   DrawSegment(DRAW_PREFIX+"CRT_H_"+key, startTime, endTime, gCRT_High,
               CRT_ColorHigh, MathMax(3, wide), STYLE_SOLID);
   DrawLabel(DRAW_PREFIX+"CRT_H_LBL_"+key, endTime, gCRT_High + pad, "CRT HIGH",
             CRT_ColorHigh, 10, (color)C'20,15,5', CRT_ColorHigh);

   DrawSegment(DRAW_PREFIX+"CRT_L_"+key, startTime, endTime, gCRT_Low,
               CRT_ColorLow, MathMax(3, wide), STYLE_SOLID);
   DrawLabel(DRAW_PREFIX+"CRT_L_LBL_"+key, endTime, gCRT_Low - pad, "CRT LOW",
             CRT_ColorLow, 10, (color)C'5,15,20', CRT_ColorLow);

   DrawSegment(DRAW_PREFIX+"CRT_M_"+key, startTime, endTime, gCRT_Mid,
               CRT_ColorMid, MathMax(1, wide - 1), STYLE_SOLID);
   DrawLabel(DRAW_PREFIX+"CRT_M_LBL_"+key, endTime, gCRT_Mid + pad * 0.35, "CRT 50%",
             CRT_ColorMid, 8);

   int sigSecs = PeriodSeconds(SignalTF);
   if(sigSecs <= 0) sigSecs = 300;
   int crtSecs = PeriodSeconds(CRT_Timeframe);
   if(crtSecs <= 0) crtSecs = 4 * 60 * 60;
   int candleWidthSec = MathMax(60, MathMin(sigSecs * 2, MathMax(60, crtSecs / 2)));
   int candleGapSec = MathMax(60, sigSecs);
   datetime candleBase = (gCRT_LiveEndTime > 0)
                         ? (datetime)(gCRT_LiveEndTime + 2 * sigSecs)
                         : (datetime)(endTime + 2 * sigSecs);
   datetime crtLeft  = candleBase;
   datetime crtRight = (datetime)(crtLeft + candleWidthSec);
   datetime nowLeft  = (datetime)(crtRight + candleGapSec);
   datetime nowRight = (datetime)(nowLeft + candleWidthSec);
   DrawCRTCandleGlyph(DRAW_PREFIX+"CRT_KEY_CANDLE", crtLeft, crtRight,
                      gCRT_Open, gCRT_High, gCRT_Low, gCRT_Close, pip, "CRT");
   if(gCRT_LiveHigh > 0.0 && gCRT_LiveLow > 0.0)
      DrawCRTCandleGlyph(DRAW_PREFIX+"CRT_NOW_CANDLE", nowLeft, nowRight,
                         gCRT_LiveOpen, gCRT_LiveHigh, gCRT_LiveLow, gCRT_LiveClose, pip, "NOW");
}

void DrawHistoricalMarketStructure(const double &highs[], const double &lows[],
                                   const double &closes[], const double &opens[],
                                   const int nBars, const double atrPips) {
   ClearMarketStructureObjects();
   if(!DrawChartSignals || !DrawHistoricalStructure || nBars < 40) return;

   int span = MathMax(1, StructureSwingSpan);
   int lookback = MathMin(StructureLookbackBars, nBars - span - 2);
   if(lookback < 20) return;

   int smartLookback = MathMin(lookback, 70);
   int start = MathMax(span + 2, nBars - smartLookback);
   int drawFrom = MathMax(start, nBars - 45);
   int maxStructureEvents = 6;
   int maxEqualLevels = 4;
   int maxOrderBlocks = 3;
   int structureEvents = 0;
   int equalLevels = 0;
   int orderBlocks = 0;
   double pip = GetPipSize(_Symbol);
   if(pip <= 0.0) pip = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double atrPx = MathMax(atrPips * pip, pip);
   double eqTol = MathMax(EqualLevelTolerancePips * pip, atrPx * 0.05);
   double labelPad = MathMax(0.25 * atrPx, pip * 5.0);
   datetime lastBarTime = TimeFromClosedArrayIndex(nBars, nBars - 1);
   datetime futureTime = DrawStructureForwardTime(lastBarTime);

   double lastSwingHigh = 0.0, lastSwingLow = 0.0;
   datetime lastSwingHighTime = 0, lastSwingLowTime = 0;
   int trend = 0;

   for(int i=span; i<start; i++) {
      if(IsSwingHighAt(highs, nBars, i, span)) {
         lastSwingHigh = highs[i];
         lastSwingHighTime = TimeFromClosedArrayIndex(nBars, i);
      }
      if(IsSwingLowAt(lows, nBars, i, span)) {
         lastSwingLow = lows[i];
         lastSwingLowTime = TimeFromClosedArrayIndex(nBars, i);
      }
   }

   for(int i=start; i<nBars; i++) {
      datetime ti = TimeFromClosedArrayIndex(nBars, i);
      if(ti <= 0) continue;

      if(IsSwingHighAt(highs, nBars, i, span)) {
         if(i >= drawFrom && equalLevels < maxEqualLevels &&
            lastSwingHigh > 0.0 && MathAbs(highs[i] - lastSwingHigh) <= eqTol) {
            double eq = (highs[i] + lastSwingHigh) * 0.5;
            string key = ChartTimeKey(ti);
            DrawSegment(DRAW_PREFIX+"EQH_"+key, lastSwingHighTime, ti, eq,
                        ColorNeutral, MathMax(1, LineWidth-1), STYLE_DOT);
            DrawLabel(DRAW_PREFIX+"EQH_L_"+key, ti, eq + labelPad, "EQH",
                      ColorNeutral, MathMax(7, MathMin(9, LabelFontSize-6)));
            equalLevels++;
         }
         lastSwingHigh = highs[i];
         lastSwingHighTime = ti;
      }

      if(IsSwingLowAt(lows, nBars, i, span)) {
         if(i >= drawFrom && equalLevels < maxEqualLevels &&
            lastSwingLow > 0.0 && MathAbs(lows[i] - lastSwingLow) <= eqTol) {
            double eq = (lows[i] + lastSwingLow) * 0.5;
            string key = ChartTimeKey(ti);
            DrawSegment(DRAW_PREFIX+"EQL_"+key, lastSwingLowTime, ti, eq,
                        ColorNeutral, MathMax(1, LineWidth-1), STYLE_DOT);
            DrawLabel(DRAW_PREFIX+"EQL_L_"+key, ti, eq - labelPad, "EQL",
                      ColorNeutral, MathMax(7, MathMin(9, LabelFontSize-6)));
            equalLevels++;
         }
         lastSwingLow = lows[i];
         lastSwingLowTime = ti;
      }

      if(i <= 0) continue;

      bool brokeUp = (lastSwingHigh > 0.0 && lastSwingHighTime > 0 &&
                      closes[i] > lastSwingHigh && closes[i-1] <= lastSwingHigh);
      bool brokeDn = (lastSwingLow > 0.0 && lastSwingLowTime > 0 &&
                      closes[i] < lastSwingLow && closes[i-1] >= lastSwingLow);

      if(brokeUp) {
         string eventName = (trend < 0) ? "CHOCH" : "BOS";
         color evColor = (trend < 0) ? ColorNeutral : ColorBull;
         string key = ChartTimeKey(ti);
         bool drawEvent = (i >= drawFrom && structureEvents < maxStructureEvents);
         if(drawEvent) {
            DrawSegment(DRAW_PREFIX+"MS_UP_"+key, lastSwingHighTime, ti, lastSwingHigh,
                        evColor, MathMax(1, LineWidth), STYLE_SOLID);
            DrawLabel(DRAW_PREFIX+"MS_UP_L_"+key, ti, highs[i] + labelPad,
                      eventName, evColor, MathMax(7, MathMin(9, LabelFontSize-6)));
            structureEvents++;
         }
         int ob = FindOrderBlockIndex(opens, closes, i-1, true);
         if(drawEvent && ob >= 0 && orderBlocks < maxOrderBlocks) {
            datetime tob = TimeFromClosedArrayIndex(nBars, ob);
            string obKey = ChartTimeKey(tob);
            datetime obEnd = (datetime)(tob + MathMax(12, StructureExtendBars / 3) * PeriodSeconds(SignalTF));
            DrawFixedZone(DRAW_PREFIX+"OB_B_"+obKey, tob, obEnd,
                          highs[ob], lows[ob], (color)C'28,88,58');
            DrawSegment(DRAW_PREFIX+"OB_B_M_"+obKey, tob, obEnd,
                        (highs[ob] + lows[ob]) * 0.5, ColorBull, 1, STYLE_DOT);
            orderBlocks++;
         }
         trend = 1;
      }

      if(brokeDn) {
         string eventName = (trend > 0) ? "CHOCH" : "BOS";
         color evColor = (trend > 0) ? ColorNeutral : ColorBear;
         string key = ChartTimeKey(ti);
         bool drawEvent = (i >= drawFrom && structureEvents < maxStructureEvents);
         if(drawEvent) {
            DrawSegment(DRAW_PREFIX+"MS_DN_"+key, lastSwingLowTime, ti, lastSwingLow,
                        evColor, MathMax(1, LineWidth), STYLE_SOLID);
            DrawLabel(DRAW_PREFIX+"MS_DN_L_"+key, ti, lows[i] - labelPad,
                      eventName, evColor, MathMax(7, MathMin(9, LabelFontSize-6)));
            structureEvents++;
         }
         int ob = FindOrderBlockIndex(opens, closes, i-1, false);
         if(drawEvent && ob >= 0 && orderBlocks < maxOrderBlocks) {
            datetime tob = TimeFromClosedArrayIndex(nBars, ob);
            string obKey = ChartTimeKey(tob);
            datetime obEnd = (datetime)(tob + MathMax(12, StructureExtendBars / 3) * PeriodSeconds(SignalTF));
            DrawFixedZone(DRAW_PREFIX+"OB_S_"+obKey, tob, obEnd,
                          highs[ob], lows[ob], (color)C'94,38,46');
            DrawSegment(DRAW_PREFIX+"OB_S_M_"+obKey, tob, obEnd,
                        (highs[ob] + lows[ob]) * 0.5, ColorBear, 1, STYLE_DOT);
            orderBlocks++;
         }
         trend = -1;
      }
   }

   int fvgStart = MathMax(2, nBars - 25);
   int fvgDrawn = 0;
   int fvgMax = 4;
   for(int i=fvgStart; i<nBars && fvgDrawn < fvgMax; i++) {
      datetime tStart = TimeFromClosedArrayIndex(nBars, i-2);
      if(tStart <= 0) continue;
      string key = ChartTimeKey(tStart);
      datetime fvgEnd = (datetime)(tStart + MathMax(10, StructureExtendBars / 4) * PeriodSeconds(SignalTF));
      if(lows[i] > highs[i-2]) {
         DrawFixedZone(DRAW_PREFIX+"FVG_B_"+key, tStart, fvgEnd,
                       lows[i], highs[i-2], (color)C'20,76,86');
         fvgDrawn++;
      }
      if(highs[i] < lows[i-2] && fvgDrawn < fvgMax) {
         DrawFixedZone(DRAW_PREFIX+"FVG_S_"+key, tStart, fvgEnd,
                       lows[i-2], highs[i], (color)C'88,44,36');
         fvgDrawn++;
      }
   }

   if(lastSwingHigh > 0.0 && lastSwingLow > 0.0 && lastSwingHigh > lastSwingLow) {
      double mid = (lastSwingHigh + lastSwingLow) * 0.5;
      DrawSegment(DRAW_PREFIX+"PD_MID", lastSwingLowTime, futureTime, mid,
                  ColorNeutral, 1, STYLE_DASH);
   }
}

void DrawPredictiveSide(const string pfx, const bool isBuy,
                        const datetime t0, const datetime t2,
                        const double triggerPrice, const double entry,
                        const double sl, const double tpStep,
                        const double pad, const bool active,
                        const int digits) {
   color entryClr = (color)C'0,200,255';
   color trigClr  = active ? ColorNeutral : (color)C'0,170,130';
   int   width    = active ? LineWidth + 1 : MathMax(1, LineWidth);
   string side    = isBuy ? "Buy" : "Sell";
   double sign    = isBuy ? 1.0 : -1.0;

   DrawSegment(pfx+"_TRIGGER", t0, t2, triggerPrice, trigClr,
               MathMax(1, LineWidth-1), STYLE_DASH);

   DrawSegment(pfx+"_ENTRY", t0, t2, entry, entryClr, width, STYLE_SOLID);
   DrawLabel(pfx+"_ENTRY_LBL", t2, entry + sign * pad,
             side+" entry", clrWhite, MathMax(7, MathMin(9, LabelFontSize-6)));

   DrawSegment(pfx+"_SL", t0, t2, sl, ColorSL, width, STYLE_SOLID);
   DrawLabel(pfx+"_SL_LBL", t2, sl - sign * pad,
             "SL", clrWhite, MathMax(7, MathMin(9, LabelFontSize-6)));

   for(int k=1; k<=3; k++) {
      string s = IntegerToString(k);
      double tp = entry + sign * tpStep * (double)k;
      DrawSegment(pfx+"_TP"+s, t0, t2, tp, ColorTP, MathMax(1, LineWidth), STYLE_SOLID);
      if(k == 3)
         DrawLabel(pfx+"_TP"+s+"_LBL", t2, tp + sign * pad,
                   "TP3", clrWhite, MathMax(7, MathMin(9, LabelFontSize-6)));
   }
}

void DrawPredictiveTradeProjection(const int direction, const double entryPrice,
                                   const double slPrice, const double tpPrice,
                                   const double atrPips, const string entryReason) {
   if(!DrawChartSignals || !DrawPredictedLevels || !DrawPredictiveTradeMap) {
      ClearPredictiveTradeProjection();
      return;
   }
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask <= 0.0 || bid <= 0.0) {
      ClearPredictiveTradeProjection();
      return;
   }

   datetime t0 = iTime(_Symbol, SignalTF, 0);
   datetime t2 = DrawStructureForwardTime(t0);
   double pip = GetPipSize(_Symbol);
   if(pip <= 0.0) pip = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double atrPx = MathMax(atrPips * pip, pip);
   double pad = MathMax(0.20 * atrPx, pip * 4.0);
   double spreadPips = (pip > 0.0) ? (ask - bid) / pip : 0.0;
   double triggerGap = MathMax(MathMax(spreadPips + 1.0, atrPips * 0.10), 2.0) * pip;

   double stopDist = 0.0;
   if(entryPrice > 0.0 && slPrice > 0.0)
      stopDist = MathAbs(entryPrice - slPrice);
   if(stopDist <= 0.0) {
      double stopMult = UseGoldMode(_Symbol) ? Gold_StopATRMult : InitialStopATRMult;
      stopDist = MathMax(MathMax(atrPips * stopMult, 5.0) * pip, pip * 5.0);
   }

   double tpStep = 0.0;
   if(entryPrice > 0.0 && tpPrice > 0.0)
      tpStep = MathAbs(tpPrice - entryPrice);
   if(tpStep <= 0.0)
      tpStep = MathMax(stopDist, MathMax(atrPx, pip * 10.0));

   double buyEntry  = (direction == 1  && entryPrice > 0.0) ? entryPrice : ask + triggerGap;
   double sellEntry = (direction == -1 && entryPrice > 0.0) ? entryPrice : bid - triggerGap;
   double buyTrigger  = buyEntry + triggerGap;
   double sellTrigger = sellEntry - triggerGap;
   double buySL  = buyEntry - stopDist;
   double sellSL = sellEntry + stopDist;

   ClearLegacyPredictiveTradeProjection();
   DeleteChartObjectWithBg(DRAW_PREFIX+"P_REASON");
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   if(direction == 1) {
      ClearPredictiveSide(DRAW_PREFIX+"PSELL");
      DrawPredictiveSide(DRAW_PREFIX+"PBUY", true, t0, t2,
                         buyTrigger, buyEntry, buySL, tpStep, pad,
                         true, digits);
   } else if(direction == -1) {
      ClearPredictiveSide(DRAW_PREFIX+"PBUY");
      DrawPredictiveSide(DRAW_PREFIX+"PSELL", false, t0, t2,
                         sellTrigger, sellEntry, sellSL, tpStep, pad,
                         true, digits);
   } else {
      ClearPredictiveTradeProjection();
      return;
   }

   DeleteChartObjectWithBg(DRAW_PREFIX+"P_REASON");
}

void ChartDraw(const int direction, const double score, const double entryPrice,
               const double slPrice, const double tpPrice,
               const double swingHigh, const double swingLow, const string patternStr,
               const double atrPips, const double &highs[], const double &lows[],
               const double &closes[], const double &opens[], const int nBars,
               const string entryReason = "") {
   if(!DrawChartSignals) return;

   datetime t0 = iTime(_Symbol, SignalTF, 0);
   datetime labelT = DrawForwardTime(t0);
   double pip = GetPipSize(_Symbol);
   double atrPx = MathMax(atrPips * pip, pip);
   double offset = 0.5 * atrPx;

   if(swingHigh > 0.0) {
      DrawHLine(DRAW_PREFIX+"RES", t0, swingHigh, ColorBear, LineWidth, STYLE_DASHDOT);
      DrawLabel(DRAW_PREFIX+"RES_LBL", labelT, swingHigh + offset, "SELL Liq", ColorBear, LabelFontSize, BgBear, ColorBear);
   } else {
      DeleteChartObjectWithBg(DRAW_PREFIX+"RES");
      DeleteChartObjectWithBg(DRAW_PREFIX+"RES_LBL");
   }
   if(swingLow > 0.0) {
      DrawHLine(DRAW_PREFIX+"SUP", t0, swingLow, ColorBull, LineWidth, STYLE_DASHDOT);
      DrawLabel(DRAW_PREFIX+"SUP_LBL", labelT, swingLow - offset, "BUY Liq", ColorBull, LabelFontSize, BgBull, ColorBull);
   } else {
      DeleteChartObjectWithBg(DRAW_PREFIX+"SUP");
      DeleteChartObjectWithBg(DRAW_PREFIX+"SUP_LBL");
   }

   DrawEMAs("EMA", gEMA50, gEMA200);
   DrawKillZones();
   DrawHistoricalMarketStructure(highs, lows, closes, opens, nBars, atrPips);
   DrawCRTKeyLevels(t0, labelT, pip);

   DeleteChartObjectWithBg(DRAW_PREFIX+"PAT");

   int scanBars = MathMin(30, nBars);
   int secs = PeriodSeconds(SignalTF);
   if(secs <= 0) secs = 300;
   if(!DrawHistoricalStructure) {
      int scanStart = MathMax(2, nBars - scanBars);
      for(int i = scanStart; i < nBars; i++) {
         datetime tStart = iTime(_Symbol, SignalTF, SeriesShiftFromClosedArrayIndex(nBars, i-2));
         datetime tEnd = iTime(_Symbol, SignalTF, SeriesShiftFromClosedArrayIndex(nBars, i));
         if(tStart <= 0 || tEnd <= 0) continue;
         if(lows[i] > highs[i-2]) {
            double priceHigh = lows[i];
            double priceLow  = highs[i-2];
            color zoneColor = (direction == 1) ? ColorBull : ColorNeutral;
            DrawZone(DRAW_PREFIX+"FVG_B_", tStart, tEnd, priceHigh, priceLow, zoneColor);
         }
         if(highs[i] < lows[i-2]) {
            double priceHigh = lows[i-2];
            double priceLow  = highs[i];
            color zoneColor = (direction == -1) ? ColorBear : ColorNeutral;
            DrawZone(DRAW_PREFIX+"FVG_S_", tStart, tEnd, priceHigh, priceLow, zoneColor);
         }
      }
   }

   DrawTrendlineBreak(highs, lows, nBars, direction);

   if(!DrawHistoricalStructure) {
      int obStart = MathMax(15, nBars - 30);
      for(int i = obStart; i < nBars - 2; i++) {
         double avgBody = 0.0;
         for(int j = i - 10; j < i; j++) avgBody += MathAbs(closes[j] - opens[j]);
         avgBody /= 10.0;
         if(avgBody <= 0.0) continue;
         double impulse = MathAbs(closes[i] - opens[i]);
         if(impulse < 1.5 * avgBody) continue;

         int obIdx = i - 1;
         int seriesIdx = SeriesShiftFromClosedArrayIndex(nBars, obIdx);
         datetime tStart = iTime(_Symbol, SignalTF, seriesIdx);
         datetime tEnd = (datetime)(tStart + secs);
         if(closes[i] > opens[i] && closes[obIdx] < opens[obIdx]) {
            DrawZone(DRAW_PREFIX+"OB_B_", tStart, tEnd, highs[obIdx], lows[obIdx], (color)C'0,120,60');
            DeleteChartObjectWithBg(DRAW_PREFIX+"OB_BLBL_"+ChartTimeKey(tStart));
         }
         if(closes[i] < opens[i] && closes[obIdx] > opens[obIdx]) {
            DrawZone(DRAW_PREFIX+"OB_S_", tStart, tEnd, highs[obIdx], lows[obIdx], (color)C'120,0,60');
            DeleteChartObjectWithBg(DRAW_PREFIX+"OB_SLBL_"+ChartTimeKey(tStart));
         }
      }
   }

   if(direction != 0 && score > 60.0) {
      double arrowPrice = entryPrice;
      if(arrowPrice <= 0.0) arrowPrice = iClose(_Symbol, SignalTF, 0);
      DrawArrow(DRAW_PREFIX+"BIAS", t0, arrowPrice, (direction == 1) ? ColorBull : ColorBear, direction == 1);
      string biasText = (direction == 1) ? "BUY SIGNAL" : "SELL SIGNAL";
      double labelPrice = (direction == 1) ? arrowPrice + 0.6 * atrPx : arrowPrice - 0.6 * atrPx;
      color bgCol = (direction == 1) ? BgBull : BgBear;
      DrawLabel(DRAW_PREFIX+"BIAS_LBL", labelT, labelPrice, biasText, (direction == 1) ? ColorBull : ColorBear, LabelFontSize + 2, bgCol, (direction == 1) ? ColorBull : ColorBear);
      DeleteChartObjectWithBg(DRAW_PREFIX+"REASON");
   } else {
      ClearSignalMarker();
   }

   DrawPredictiveTradeProjection(direction, entryPrice, slPrice, tpPrice, atrPips, entryReason);

   DrawPatternStructure(highs, lows, nBars);

   ChartRedraw();
}

