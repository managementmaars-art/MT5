//+------------------------------------------------------------------+
//| Extracted include for MAARS_V4.mq5                                |
//| This file is included textually and relies on host EA globals.     |
//+------------------------------------------------------------------+

//+------------------------------------------------------------------+
//| EMA — seeded online from first value (Spec §2.1)               |
//| Input closes[]: oldest [0] to newest [n-1]                      |
//+------------------------------------------------------------------+
double CalcEMA(const double &closes[], const int period) {
   int n = ArraySize(closes);
   if(n == 0) return 0;
   double k   = 2.0 / (period + 1.0);
   double ema = closes[0];
   for(int i = 1; i < n; i++)
      ema = closes[i] * k + ema * (1.0 - k);
   return ema;
}

//+------------------------------------------------------------------+
//| EMA50 & EMA200 Calculation (oldest-first rolling window)        |
//+------------------------------------------------------------------+
void CalcEMA50_200(const double &closes[], const int nBars, double &ema50, double &ema200) {
   ema50 = 0.0;
   ema200 = 0.0;
   if(nBars < 200) return;

   double closes50[50];
   double closes200[200];
   for(int i = 0; i < 50; i++) closes50[i] = closes[nBars - 50 + i];
   for(int i = 0; i < 200; i++) closes200[i] = closes[nBars - 200 + i];

   ema50 = CalcEMA(closes50, 50);
   ema200 = CalcEMA(closes200, 200);
}

//+------------------------------------------------------------------+
//| EMA 50/200 + RSI pullback scalping setup                        |
//+------------------------------------------------------------------+
string DetectEMAScalpSetup(const double &highs[], const double &lows[],
                           const double &closes[], const double &opens[],
                           const int nBars, const double rsiVal,
                           const double ema50, const double ema200,
                           const double pip) {
   if(nBars < 5 || ema50 <= 0.0 || ema200 <= 0.0 || pip <= 0.0) return "none";

   int last = nBars - 1;
   int prev = nBars - 2;
   double curClose = closes[last];

   bool bullishTrend = (curClose > ema50 && ema50 > ema200);
   bool bearishTrend = (curClose < ema50 && ema50 < ema200);

   double distToEMA50 = (curClose - ema50) / pip;
   bool nearEMA50 = (MathAbs(distToEMA50) < 3.0);

   bool rsiBuyZone = (rsiVal >= 30.0 && rsiVal <= 50.0);
   bool rsiSellZone = (rsiVal >= 50.0 && rsiVal <= 70.0);

   double bodyPrev = MathAbs(closes[prev] - opens[prev]);
   double rangePrev = highs[prev] - lows[prev];
   bool bullishCandle = (closes[prev] > opens[prev]);
   bool bearishCandle = (closes[prev] < opens[prev]);
   bool pinBarBull = (rangePrev > 0.0 && bodyPrev > 0.0 &&
                      (closes[prev] - lows[prev]) >= 2.0 * bodyPrev);
   bool pinBarBear = (rangePrev > 0.0 && bodyPrev > 0.0 &&
                      (highs[prev] - closes[prev]) >= 2.0 * bodyPrev);
   bool engulfingBull = (closes[last] > opens[last] &&
                         closes[last] > opens[prev] &&
                         opens[last] < closes[prev]);
   bool engulfingBear = (closes[last] < opens[last] &&
                         closes[last] < opens[prev] &&
                         opens[last] > closes[prev]);
   bool bullReversal = (pinBarBull || engulfingBull ||
                        (rangePrev > 0.0 && bullishCandle && bodyPrev > rangePrev * 0.6));
   bool bearReversal = (pinBarBear || engulfingBear ||
                        (rangePrev > 0.0 && bearishCandle && bodyPrev > rangePrev * 0.6));

   if(bullishTrend && nearEMA50 && rsiBuyZone && bullReversal)
      return "pullback_buy";
   if(bearishTrend && nearEMA50 && rsiSellZone && bearReversal)
      return "pullback_sell";

   return "none";
}

//+------------------------------------------------------------------+
//| Mean True Range — simple arithmetic mean of up to 14 TR values.  |
//| Deliberately NOT Wilder's smoothed ATR: this is a faster, more   |
//| reactive measure designed for M5 scalping entry/exit decisions.  |
//| highs/lows/prevCloses oldest-first, array size determines window.|
//+------------------------------------------------------------------+
double CalcMeanTrueRange(const double &highs[], const double &lows[], const double &prevCloses[]) {
   int period = 14;
   int n = MathMin(ArraySize(highs), MathMin(ArraySize(lows), ArraySize(prevCloses)));
   n = MathMin(n, period);
   if(n == 0) return 0;
   double sum = 0;
   for(int i = 0; i < n; i++) {
      double tr = MathMax(highs[i] - lows[i],
                  MathMax(MathAbs(highs[i] - prevCloses[i]),
                          MathAbs(lows[i]  - prevCloses[i])));
      sum += tr;
   }
   return sum / n;
}

// Backward-compat alias — prefer CalcMeanTrueRange in new code.
double CalcATR14(const double &highs[], const double &lows[], const double &prevCloses[]) {
   return CalcMeanTrueRange(highs, lows, prevCloses);
}

//+------------------------------------------------------------------+
//| RSI14 -- Wilder smoothing (Spec §2.2)                          |
//| closes[]: oldest [0] to newest [n-1], need >= 16 bars          |
//+------------------------------------------------------------------+
double CalcRSI14(const double &closes[]) {
   int n = ArraySize(closes);
   if(n < 16) return 50.0;
   int period = 14;
   double avgGain = 0, avgLoss = 0;
   // Seed with simple average of first period deltas
   for(int i = 1; i <= period; i++) {
      double d = closes[i] - closes[i-1];
      if(d > 0) avgGain += d; else avgLoss += -d;
   }
   avgGain /= period;
   avgLoss /= period;
   // Wilder smooth
   for(int i = period + 1; i < n; i++) {
      double d    = closes[i] - closes[i-1];
      double gain = (d > 0) ? d : 0;
      double loss = (d < 0) ? -d : 0;
      avgGain = (avgGain * (period - 1) + gain) / period;
      avgLoss = (avgLoss * (period - 1) + loss) / period;
   }
   if(avgLoss == 0) return 100.0;
   return 100.0 - 100.0 / (1.0 + avgGain / avgLoss);
}

string GetRSIZone(const double rsi) {
   if(rsi > 70)               return "overbought";
   if(rsi >= 55)              return "momentum_up";
   if(rsi < 30)               return "oversold";
   if(rsi >= 30 && rsi <= 45) return "momentum_down";
   return "neutral";
}

//+------------------------------------------------------------------+
//| Bollinger Bands -- population std dev (Spec §2.3)              |
//| closes[]: last 20 bars, oldest-first                            |
//+------------------------------------------------------------------+
void CalcBB20(const double &closes[], double &bbUpper, double &bbMiddle,
              double &bbLower, double &bandWidth) {
   int n = MathMin(20, ArraySize(closes));
   if(n == 0) { bbUpper = bbMiddle = bbLower = bandWidth = 0; return; }
   double sma = 0;
   for(int i = 0; i < n; i++) sma += closes[i];
   sma /= n;
   double var = 0;
   for(int i = 0; i < n; i++) var += (closes[i] - sma) * (closes[i] - sma);
   double std = MathSqrt(var / n);
   bbMiddle  = sma;
   bbUpper   = sma + 2.0 * std;
   bbLower   = sma - 2.0 * std;
   bandWidth = (sma > 0) ? (bbUpper - bbLower) / sma : 0;
}

// Squeeze: current band_width in lowest 25% of recent ~50 rolling widths (Spec §2.3)
bool IsBBSqueeze(const double &closes[], const int totalBars) {
   if(totalBars < 24) return false;
   int maxW = totalBars - 20 + 1;
   if(maxW < 4) return false;

   double bw[];
   ArrayResize(bw, maxW);
   double tmp[20];

   for(int w = 0; w < maxW; w++) {
      for(int i = 0; i < 20; i++) tmp[i] = closes[w + i];
      double u, m, l, bwidth;
      CalcBB20(tmp, u, m, l, bwidth);
      bw[w] = bwidth;
   }
   ArraySort(bw);
   int idx = (int)(maxW * 0.25);
   if(idx >= maxW) idx = maxW - 1;
   double threshold = bw[idx];

   // Current band width = last window
   double cu, cm, cl, cbw;
   double last20[20];
   for(int i = 0; i < 20; i++) last20[i] = closes[totalBars - 20 + i];
   CalcBB20(last20, cu, cm, cl, cbw);
   return (cbw <= threshold);
}

//+------------------------------------------------------------------+
//| Rolling ATR average for regime (Spec §3)                       |
//| 20 rolling 15-bar ATRs over the provided candles, oldest-first  |
//+------------------------------------------------------------------+
double CalcATRAverage(const double &highs[], const double &lows[],
                      const double &closes[], const int totalBars) {
   if(totalBars < 16) return 0;
   int maxW = MathMin(20, totalBars - 15 + 1);
   if(maxW <= 0) return 0;
   double sum = 0;
   for(int w = 0; w < maxW; w++) {
      double wsum = 0;
      for(int j = 0; j < 14; j++) {
         int bar  = w + 1 + j;
         int prev = w + j;
         if(bar >= totalBars) break;
         double tr = MathMax(highs[bar] - lows[bar],
                    MathMax(MathAbs(highs[bar] - closes[prev]),
                            MathAbs(lows[bar]  - closes[prev])));
         wsum += tr;
      }
      sum += wsum / 14.0;
   }
   return sum / maxW;
}

//+------------------------------------------------------------------+
//| Regime classification (Spec §3)                                 |
//+------------------------------------------------------------------+
RegimeResult ClassifyRegime(const double ema20Cur, const double ema20OneAgo,
                             const double curATR, const double atrAvg,
                             const bool aboveEMA, const double pip) {
   RegimeResult r;
   double slopeAbs   = MathAbs(ema20Cur - ema20OneAgo) / pip;
   double slopeSigned = (ema20Cur - ema20OneAgo) / pip;

   if(slopeAbs > 2.0)      r.momentum = "strong";
   else if(slopeAbs > 0.5) r.momentum = "weak";
   else                     r.momentum = "neutral";

   r.volRatio = (atrAvg > 0) ? curATR / atrAvg : 1.0;

   if(r.volRatio > 1.8)
      r.type = "volatile";
   else if(r.volRatio > 1.4 && r.momentum == "strong")
      r.type = "breakout";
   else if((r.momentum == "strong" || r.momentum == "weak") && slopeSigned > 0 && aboveEMA)
      r.type = "trending_up";
   else if((r.momentum == "strong" || r.momentum == "weak") && slopeSigned < 0 && !aboveEMA)
      r.type = "trending_down";
   else
      r.type = "ranging";

   r.strength = MathMin(1.0, (slopeAbs / 5.0) * 0.7 + (MathMin(r.volRatio, 2.0) / 2.0) * 0.3);
   return r;
}

//+------------------------------------------------------------------+
//| Scoring (Spec §4) -- returns 0-100                              |
//+------------------------------------------------------------------+
double ScorePair(const string symbol, const double atrPips,
                 const string regime,  const double regStrength,
                 const double spreadPips, const string session,
                 const string momentum, const bool goldMode = false) {
   double normSp = GetNormalSpread(symbol);

   if(goldMode) {
      // --- Gold-optimized scoring: XAUUSD sweet spots ---
      // ATR score (max 25): ideal 15-60 pips, degraded above 120
      double atrScore;
      if(atrPips >= 15.0 && atrPips <= 60.0)
         atrScore = 25.0;
      else if(atrPips < 15.0)
         atrScore = (15.0 > 0) ? (atrPips / 15.0) * 25.0 : 0;
      else if(atrPips <= 120.0)
         atrScore = 25.0 - (atrPips - 60.0) * (10.0 / 60.0);
      else
         atrScore = 5.0;

      // Regime score (max 25): gold rewards trending more than ranging
      double regScore;
      if(regime == "trending_up" || regime == "trending_down")
         regScore = 25.0 * (0.7 + 0.3 * regStrength);
      else if(regime == "breakout")
         regScore = 22.0 * (0.8 + 0.2 * regStrength);
      else if(regime == "volatile") regScore = 14.0;
      else                           regScore = 8.0;

      // Spread score (max 20): gold spreads are naturally wider
      double spreadQ;
      if(spreadPips <= normSp)              spreadQ = 1.00;
      else if(spreadPips <= normSp * 2.0)   spreadQ = 0.75;
      else if(spreadPips <= normSp * 3.0)   spreadQ = 0.40;
      else                                   spreadQ = 0.00;
      double spreadScore = 20.0 * spreadQ;

      // Session score (max 15)
      double sessionScore = 15.0 * GetSessionQuality(session);

      // Momentum score (max 15): gold has stronger momentum moves
      double momScore;
      if(momentum == "strong")    momScore = 15.0;
      else if(momentum == "weak") momScore = 10.0;
      else                         momScore = 4.0;

      return atrScore + regScore + spreadScore + sessionScore + momScore;
   }

   // --- Standard forex scoring ---
   // ATR score (max 25)
   double atrLo = MathMax(3.0,  normSp * 3.0);
   double atrHi = MathMax(30.0, normSp * 20.0);
   double atrScore;
   if(atrPips >= atrLo && atrPips <= atrHi)
      atrScore = 25.0;
   else if(atrPips < atrLo)
      atrScore = (atrLo > 0) ? (atrPips / atrLo) * 25.0 : 0;
   else
      atrScore = MathMax(0.0, 25.0 - (atrPips - atrHi) * (25.0 / atrHi));

   // Regime score (max 25)
   double regScore;
   if(regime == "trending_up" || regime == "trending_down")
      regScore = 25.0 * (0.6 + 0.4 * regStrength);
   else if(regime == "breakout") regScore = 22.0;
   else if(regime == "volatile") regScore = 12.0;
   else                           regScore = 8.0;

   // Spread score (max 20)
   double spreadQ;
   if(spreadPips <= normSp * 1.5)      spreadQ = 1.0;
   else if(spreadPips <= normSp * 2.0) spreadQ = 0.5;
   else                                 spreadQ = 0.0;
   double spreadScore = 20.0 * spreadQ;

   // Session score (max 15)
   double sessionScore = 15.0 * GetSessionQuality(session);

   // Momentum score (max 15)
   double momScore;
   if(momentum == "strong")    momScore = 15.0;
   else if(momentum == "weak") momScore = 8.0;
   else                         momScore = 3.0;

   return atrScore + regScore + spreadScore + sessionScore + momScore;
}

//+------------------------------------------------------------------+
//| AMD / FVG detection (Spec §7)                                   |
//| Arrays oldest-first, size >= AMDScanCandles                     |
//+------------------------------------------------------------------+
AMDResult DetectAMD(const double &highs[], const double &lows[],
                    const double &closes[], const int nBars, const double atr) {
   AMDResult res;
   res.manipulationDetected = false;
   res.distributionDir      = "";
   res.hasInversedFVG       = false;
   res.isAccumulation       = false;

   if(nBars < 5) return res;

   // --- FVG state (Spec §7.1-7.2) ---
   bool hasInvBull = false, hasInvBear = false;
   for(int i = 2; i < nBars; i++) {
      // Bullish FVG: candle[i].low > candle[i-2].high
      if(lows[i] > highs[i-2]) {
         double gapBot = highs[i-2];
         for(int j = i + 1; j < nBars; j++) {
            if(closes[j] < gapBot) { hasInvBull = true; break; }
         }
      }
      // Bearish FVG: candle[i].high < candle[i-2].low
      if(highs[i] < lows[i-2]) {
         double gapTop = lows[i-2];
         for(int j = i + 1; j < nBars; j++) {
            if(closes[j] > gapTop) { hasInvBear = true; break; }
         }
      }
   }

   // --- Accumulation range (Spec §7.3) ---
   // base window: candles [nBars-AMDAccumCandles .. nBars-AMDManipCandles-1]
   int baseStart = nBars - AMDAccumCandles;
   int baseEnd   = nBars - AMDManipCandles;
   if(baseStart < 0) baseStart = 0;
   if(baseEnd <= baseStart) return res;

   double rangeHi = highs[baseStart];
   double rangeLo = lows[baseStart];
   for(int i = baseStart + 1; i < baseEnd; i++) {
      if(highs[i] > rangeHi) rangeHi = highs[i];
      if(lows[i]  < rangeLo) rangeLo = lows[i];
   }
   res.isAccumulation = ((rangeHi - rangeLo) < AMDAccumATRMult * atr);

   // --- Manipulation fakeout (Spec §7.4) ---
   double minExc   = AMDManipMinATRFrac * atr;
   bool   fkHi     = false, fkLo = false;
   double excHi    = 0,     excLo = 0;
   int    mStart   = nBars - AMDManipCandles;
   if(mStart < 0) mStart = 0;

   for(int i = mStart; i < nBars; i++) {
      if(highs[i] > rangeHi + minExc && closes[i] <= rangeHi) {
         fkHi  = true;
         excHi = highs[i] - rangeHi;
      }
      if(lows[i] < rangeLo - minExc && closes[i] >= rangeLo) {
         fkLo  = true;
         excLo = rangeLo - lows[i];
      }
   }

   if(fkHi || fkLo) {
      res.manipulationDetected = true;
      if(fkHi && fkLo)      res.distributionDir = (excHi >= excLo) ? "SELL" : "BUY";
      else if(fkHi)          res.distributionDir = "SELL";
      else                   res.distributionDir = "BUY";
   }

   // Inversed FVG aligned with distribution direction (Spec §7.5)
   if(res.distributionDir == "BUY"  && hasInvBear) res.hasInversedFVG = true;
   if(res.distributionDir == "SELL" && hasInvBull) res.hasInversedFVG = true;

   return res;
}

//+------------------------------------------------------------------+
//| SMC / pattern detection add-ons                                  |
//| Arrays are oldest-first and contain closed bars only.            |
//+------------------------------------------------------------------+
bool IsRejectionWick(const double &highs[], const double &lows[],
                     const double &closes[], const double &opens[],
                     const int idx, const bool bullish) {
   int n = MathMin(ArraySize(highs), MathMin(ArraySize(lows), MathMin(ArraySize(closes), ArraySize(opens))));
   if(idx < 0 || idx >= n) return false;
   double body = MathAbs(closes[idx] - opens[idx]);
   double range = highs[idx] - lows[idx];
   if(body <= 0.0 || range <= 0.0) return false;
   double upperWick = highs[idx] - MathMax(closes[idx], opens[idx]);
   double lowerWick = MathMin(closes[idx], opens[idx]) - lows[idx];
   if(bullish) return (lowerWick >= 2.0 * body && upperWick <= body * 0.3);
   return (upperWick >= 2.0 * body && lowerWick <= body * 0.3);
}

string DetectCandlePattern(const double &highs[], const double &lows[],
                           const double &closes[], const double &opens[],
                           const int idx) {
   int n = MathMin(ArraySize(highs), MathMin(ArraySize(lows), MathMin(ArraySize(closes), ArraySize(opens))));
   if(idx < 1 || idx >= n) return "NONE";

   double body = MathAbs(closes[idx] - opens[idx]);
   double range = highs[idx] - lows[idx];
   if(range > 0.0 && body / range <= 0.10) return "DOJI";

   if(closes[idx] > opens[idx] && closes[idx] > opens[idx-1] && opens[idx] < closes[idx-1])
      return "BULL_ENGULF";
   if(closes[idx] < opens[idx] && closes[idx] < opens[idx-1] && opens[idx] > closes[idx-1])
      return "BEAR_ENGULF";

   if(closes[idx] > opens[idx] && IsRejectionWick(highs,lows,closes,opens,idx,true))
      return "HAMMER";
   if(closes[idx] < opens[idx] && IsRejectionWick(highs,lows,closes,opens,idx,false))
      return "SHOOTING_STAR";

   return "NONE";
}

string DetectAllCandles(const double &highs[], const double &lows[],
                        const double &closes[], const double &opens[],
                        const int idx) {
   int n = MathMin(ArraySize(highs), MathMin(ArraySize(lows), MathMin(ArraySize(closes), ArraySize(opens))));
   if(idx < 1 || idx >= n) return "NONE";

   double body1  = MathAbs(closes[idx] - opens[idx]);
   double range1 = highs[idx] - lows[idx];
   if(range1 <= 0.0) return "NONE";
   bool bull1 = closes[idx] > opens[idx];
   bool bear1 = closes[idx] < opens[idx];

   double topCloseDist = highs[idx] - MathMax(opens[idx], closes[idx]);
   double botCloseDist = MathMin(opens[idx], closes[idx]) - lows[idx];
   if(body1 <= range1 * 0.10 && botCloseDist <= range1 * 0.10 && highs[idx] > lows[idx])
      return "DRAGONFLY";
   if(body1 <= range1 * 0.10 && topCloseDist <= range1 * 0.10 && highs[idx] > lows[idx])
      return "GRAVESTONE";

   string base = DetectCandlePattern(highs,lows,closes,opens,idx);
   if(base != "NONE") return base;

   double body0  = MathAbs(closes[idx-1] - opens[idx-1]);
   double range0 = highs[idx-1] - lows[idx-1];
   bool bull0 = closes[idx-1] > opens[idx-1];
   bool bear0 = closes[idx-1] < opens[idx-1];

   if(bull1 && bear0 && body1 < body0 && closes[idx] < opens[idx-1] && opens[idx] > closes[idx-1])
      return "BULL_HARAMI";
   if(bear1 && bull0 && body1 < body0 && closes[idx] > opens[idx-1] && opens[idx] < closes[idx-1])
      return "BEAR_HARAMI";
   if(bull1 && bear0 && opens[idx] < closes[idx-1] && closes[idx] > (opens[idx-1] + closes[idx-1]) * 0.5)
      return "PIERCING";
   if(bear1 && bull0 && opens[idx] > closes[idx-1] && closes[idx] < (opens[idx-1] + closes[idx-1]) * 0.5)
      return "DARK_CLOUD";

   if(idx >= 2) {
      double body2  = MathAbs(closes[idx-2] - opens[idx-2]);
      double range2 = highs[idx-2] - lows[idx-2];
      bool bull2 = closes[idx-2] > opens[idx-2];
      bool bear2 = closes[idx-2] < opens[idx-2];
      bool middleSmall = (range0 > 0.0 && body0 <= range0 * 0.35);

      if(bear2 && middleSmall && bull1 && closes[idx] > (opens[idx-2] + closes[idx-2]) * 0.5)
         return "MORNING_STAR";
      if(bull2 && middleSmall && bear1 && closes[idx] < (opens[idx-2] + closes[idx-2]) * 0.5)
         return "EVENING_STAR";
      if(bull2 && bull0 && bull1 && closes[idx] > closes[idx-1] && closes[idx-1] > closes[idx-2] &&
         body1 > range1 * 0.60 && range0 > 0.0 && body0 > range0 * 0.60 && range2 > 0.0 && body2 > range2 * 0.60)
         return "3_SOLDIERS";
      if(bear2 && bear0 && bear1 && closes[idx] < closes[idx-1] && closes[idx-1] < closes[idx-2] &&
         body1 > range1 * 0.60 && range0 > 0.0 && body0 > range0 * 0.60 && range2 > 0.0 && body2 > range2 * 0.60)
         return "3_CROWS";
      if(bull1 && bear0 && bear2 && middleSmall && closes[idx] > opens[idx-2])
         return "INSIDE_UP";
      if(bear1 && bull0 && bull2 && middleSmall && closes[idx] < opens[idx-2])
         return "INSIDE_DOWN";
   }

   if(bull1 && bear0 && opens[idx] > closes[idx-1]) return "BULL_KICKER";
   if(bear1 && bull0 && opens[idx] < closes[idx-1]) return "BEAR_KICKER";
   if(bull1 && body1 <= range1 * 0.30 && topCloseDist >= 2.0 * body1 && botCloseDist <= body1 * 0.3)
      return "INV_HAMMER";
   if(body1 <= range1 * 0.30 && body1 > range1 * 0.05) return "SPINNING_TOP";
   return "NONE";
}

bool IsBullishCandlePattern(const string candle){
   return (candle=="BULL_ENGULF" || candle=="HAMMER" || candle=="BULL_HARAMI" ||
           candle=="PIERCING" || candle=="MORNING_STAR" || candle=="3_SOLDIERS" ||
           candle=="BULL_KICKER" || candle=="DRAGONFLY" || candle=="INSIDE_UP" ||
           candle=="INV_HAMMER");
}

bool IsBearishCandlePattern(const string candle){
   return (candle=="BEAR_ENGULF" || candle=="SHOOTING_STAR" || candle=="BEAR_HARAMI" ||
           candle=="DARK_CLOUD" || candle=="EVENING_STAR" || candle=="3_CROWS" ||
           candle=="BEAR_KICKER" || candle=="GRAVESTONE" || candle=="INSIDE_DOWN");
}

double LinearSlope(const double &values[], const int start, const int count){
   if(count < 2) return 0.0;
   double sumX=0.0, sumY=0.0, sumXY=0.0, sumX2=0.0;
   for(int i=0;i<count;i++){
      double x = (double)i;
      double y = values[start+i];
      sumX += x; sumY += y; sumXY += x*y; sumX2 += x*x;
   }
   double den = count*sumX2 - sumX*sumX;
   if(MathAbs(den) < 0.000000001) return 0.0;
   return (count*sumXY - sumX*sumY) / den;
}

string DetectAllChartPatterns(const double &highs[], const double &lows[],
                              const double &closes[], const int nBars) {
   if(nBars < 35) return "NONE";
   int start = nBars - 25;
   double highSlope = LinearSlope(highs, start, 25);
   double lowSlope  = LinearSlope(lows, start, 25);
   double span = (highs[nBars-1] - lows[nBars-1]);
   if(span <= 0.0) span = 1.0;
   double flatTol = span * 0.05;
   double avgRange = 0.0;
   for(int i=0; i<20; i++) avgRange += highs[start+i] - lows[start+i];
   avgRange /= 20.0;
   if(avgRange <= 0.0) avgRange = 1.0;

   double hiMax = highs[start], hiMin = highs[start];
   double loMax = lows[start], loMin = lows[start];
   for(int i=start+1; i<nBars; i++) {
      if(highs[i] > hiMax) hiMax = highs[i];
      if(highs[i] < hiMin) hiMin = highs[i];
      if(lows[i]  > loMax) loMax = lows[i];
      if(lows[i]  < loMin) loMin = lows[i];
   }

   // Legacy triangle/rectangle structures kept in the upgraded detector.
   if(highSlope < 0.0 && lowSlope > 0.0) return "SYM_TRI";
   if((hiMax-hiMin) <= flatTol && lowSlope > span * 0.005) return "ASC_TRI";
   if((loMax-loMin) <= flatTol && highSlope < -span * 0.005) return "DESC_TRI";
   if((hiMax-hiMin) <= flatTol && (loMax-loMin) <= flatTol) return "RECTANGLE";

   // --- 1. WEDGES (Rising & Falling) ---
   // Rising Wedge = Bearish (slopes up, converging)
   if(highSlope > 0.0 && lowSlope > 0.0 && highSlope > lowSlope + (flatTol * 0.01))
      return "RISING_WEDGE";
   // Falling Wedge = Bullish (slopes down, converging)
   if(highSlope < 0.0 && lowSlope < 0.0 && highSlope < lowSlope - (flatTol * 0.01))
      return "FALLING_WEDGE";

   // --- 2. CHANNELS (Rising & Falling) ---
   // Check if slopes are parallel (within 15% of each other)
   double avgSlope = (MathAbs(highSlope) + MathAbs(lowSlope)) / 2.0;
   if(avgSlope > 0.0 && MathAbs(highSlope - lowSlope) / avgSlope < 0.15) {
      if(highSlope > 0.0 && lowSlope > 0.0) return "RISING_CHANNEL";
      if(highSlope < 0.0 && lowSlope < 0.0) return "FALLING_CHANNEL";
      if(MathAbs(highSlope) < flatTol * 0.01 && MathAbs(lowSlope) < flatTol * 0.01) return "RECTANGLE";
   }

   // --- 3. PENNANTS (Bull & Bear) ---
   // Need an impulse move (sharp move) followed by a tight symmetrical triangle.
   double impulseUp = highs[nBars-12] - lows[nBars-20];
   double impulseDn = highs[nBars-20] - lows[nBars-12];
   double maxImpulse = MathMax(impulseUp, impulseDn);
   if(maxImpulse > avgRange * 1.8 && maxImpulse > 0.0) {
      int triStart = nBars - 12;
      double triHighSlope = LinearSlope(highs, triStart, 12);
      double triLowSlope  = LinearSlope(lows, triStart, 12);
      if(triHighSlope < 0.0 && triLowSlope > 0.0) {
         if(impulseUp > impulseDn) return "BULL_PENNANT";
         return "BEAR_PENNANT";
      }
   }

   // --- 4. TRIPLE TOP / TRIPLE BOTTOM (3 swings at same level) ---
   double swH[10]; int hCnt=0;
   double swL[10]; int lCnt=0;
   for(int i = nBars - 3; i >= nBars - 35; i--) {
      if(i < 2 || i >= nBars-1) continue;
      bool isHigh = (highs[i] > highs[i-1] && highs[i] > highs[i-2] &&
                     highs[i] > highs[i+1] && highs[i] > highs[i+2]);
      if(isHigh && hCnt < 10) { swH[hCnt] = highs[i]; hCnt++; }
      bool isLow = (lows[i] < lows[i-1] && lows[i] < lows[i-2] &&
                    lows[i] < lows[i+1] && lows[i] < lows[i+2]);
      if(isLow && lCnt < 10) { swL[lCnt] = lows[i]; lCnt++; }
   }
   if(hCnt >= 3) {
      for(int i=0; i<hCnt-2; i++) {
         double avg = (swH[i] + swH[i+1] + swH[i+2]) / 3.0;
         if(swH[i] > avg * 0.95 && swH[i] < avg * 1.05 &&
            swH[i+1] > avg * 0.95 && swH[i+1] < avg * 1.05 &&
            swH[i+2] > avg * 0.95 && swH[i+2] < avg * 1.05)
            return "TRIPLE_TOP";
      }
   }
   if(lCnt >= 3) {
      for(int i=0; i<lCnt-2; i++) {
         double avg = (swL[i] + swL[i+1] + swL[i+2]) / 3.0;
         if(swL[i] > avg * 0.95 && swL[i] < avg * 1.05 &&
            swL[i+1] > avg * 0.95 && swL[i+1] < avg * 1.05 &&
            swL[i+2] > avg * 0.95 && swL[i+2] < avg * 1.05)
            return "TRIPLE_BOTTOM";
      }
   }

   // --- 5. ROUNDING BOTTOM / TOP (Curved structure) ---
   double slope1 = LinearSlope(lows, nBars-20, 10);
   double slope2 = LinearSlope(lows, nBars-10, 10);
   if(slope1 < 0.0 && slope2 > 0.0 && (slope2 - slope1) > flatTol * 0.02)
      return "ROUNDING_BOTTOM";
   double slopeH1 = LinearSlope(highs, nBars-20, 10);
   double slopeH2 = LinearSlope(highs, nBars-10, 10);
   if(slopeH1 > 0.0 && slopeH2 < 0.0 && (slopeH1 - slopeH2) > flatTol * 0.02)
      return "ROUNDING_TOP";

   // --- 6. V BOTTOM / V TOP (Sharp reversal with no rounding) ---
   if(slope1 < 0.0 && slope2 > 0.0 && (slope2 - slope1) > flatTol * 0.04 &&
      lows[nBars-10] < lows[nBars-20] * 0.98)
      return "V_BOTTOM";
   if(slopeH1 > 0.0 && slopeH2 < 0.0 && (slopeH1 - slopeH2) > flatTol * 0.04 &&
      highs[nBars-10] > highs[nBars-20] * 1.02)
      return "V_TOP";

   // --- 7. CUP & HANDLE (Rounding bottom + small pullback to the right) ---
   if(slope1 < 0.0 && slope2 > 0.0) {
      double cupDepth = highs[nBars-20] - lows[nBars-10];
      double handle = highs[nBars-1] - lows[nBars-1];
      if(cupDepth > 0.0 && handle > 0.0 && handle < cupDepth * 0.5)
         return "CUP_HANDLE";
   }
   if(slopeH1 > 0.0 && slopeH2 < 0.0) {
      double cupDepth = highs[nBars-10] - lows[nBars-20];
      double handle = highs[nBars-1] - lows[nBars-1];
      if(cupDepth > 0.0 && handle > 0.0 && handle < cupDepth * 0.5)
         return "INV_CUP_HANDLE";
   }

   // --- 8. BROADENING / MEGAPHONE (Slopes are diverging) ---
   if(highSlope > 0.0 && lowSlope < 0.0 && highSlope > MathAbs(lowSlope) * 1.2)
      return "BROADENING";

   // --- 9. DIAMOND TOP / BOTTOM (Broadening then converging) ---
   double divSlope = LinearSlope(highs, nBars-30, 15) - LinearSlope(lows, nBars-30, 15);
   double convSlope = LinearSlope(highs, nBars-15, 15) - LinearSlope(lows, nBars-15, 15);
   if(divSlope > 0.01 && convSlope < -0.01) return "DIAMOND_TOP";
   if(divSlope < -0.01 && convSlope > 0.01) return "DIAMOND_BOTTOM";

   // --- 10. ISLAND REVERSAL (Gap up, consolidation, gap down) ---
   if(nBars > 10) {
      bool gapUp = (lows[nBars-2] > highs[nBars-4]);
      bool gapDn = (highs[nBars-1] < lows[nBars-3]);
      if(gapUp && gapDn) return "ISLAND_REVERSAL";
   }

   int p1 = ArrayMaximum(highs, nBars-30, 10);
   int p2 = ArrayMaximum(highs, nBars-20, 10);
   int p3 = ArrayMaximum(highs, nBars-10, 10);
   int v1 = ArrayMinimum(lows,  nBars-30, 10);
   int v3 = ArrayMinimum(lows,  nBars-10, 10);
   if(p1>=0 && p2>=0 && p3>=0 && v1>=0 && v3>=0) {
      double neckline = (lows[v1] + lows[v3]) * 0.5;
      bool shouldersNear = MathAbs(highs[p1]-highs[p3]) <= span * 0.20;
      if(highs[p2] > highs[p1] && highs[p2] > highs[p3] && shouldersNear &&
         highs[p1] > neckline && highs[p3] > neckline)
         return "H_SHOULDERS";
   }

   int b1 = ArrayMinimum(lows,  nBars-30, 10);
   int b2 = ArrayMinimum(lows,  nBars-20, 10);
   int b3 = ArrayMinimum(lows,  nBars-10, 10);
   int r1 = ArrayMaximum(highs, nBars-30, 10);
   int r3 = ArrayMaximum(highs, nBars-10, 10);
   if(b1>=0 && b2>=0 && b3>=0 && r1>=0 && r3>=0) {
      double resLine = (highs[r1] + highs[r3]) * 0.5;
      bool shouldersNear = MathAbs(lows[b1]-lows[b3]) <= span * 0.20;
      if(lows[b2] < lows[b1] && lows[b2] < lows[b3] && shouldersNear &&
         lows[b1] < resLine && lows[b3] < resLine)
         return "INV_H_SHOULDERS";
   }

   return "NONE";
}

bool FindRecentSwingLevels(const double &highs[], const double &lows[], const int nBars,
                           double &swingHigh, double &swingLow) {
   if(nBars < 7) return false;
   bool haveHigh=false, haveLow=false;
   swingHigh=0.0; swingLow=0.0;
   int start = MathMax(2, nBars - 45);
   for(int i = nBars - 3; i >= start; i--) {
      if(!haveHigh && highs[i] > highs[i-1] && highs[i] > highs[i-2] &&
                      highs[i] > highs[i+1] && highs[i] > highs[i+2]) {
         swingHigh = highs[i];
         haveHigh = true;
      }
      if(!haveLow && lows[i] < lows[i-1] && lows[i] < lows[i-2] &&
                    lows[i] < lows[i+1] && lows[i] < lows[i+2]) {
         swingLow = lows[i];
         haveLow = true;
      }
      if(haveHigh && haveLow) return true;
   }
   return (haveHigh || haveLow);
}

bool AggregateCRTCandleWindow(const string symbol, const datetime startServer,
                              const datetime endServer, const ENUM_TIMEFRAMES srcTf,
                              double &open, double &high, double &low, double &close) {
   MqlRates r[];
   ArraySetAsSeries(r, false);
   int copied = CopyRates(symbol, srcTf, startServer, (datetime)(endServer - 1), r);
   if(copied <= 0) return false;

   open = r[0].open;
   high = r[0].high;
   low = r[0].low;
   close = r[copied - 1].close;
   for(int i=0; i<copied; i++) {
      if(r[i].high > high) high = r[i].high;
      if(r[i].low  < low)  low  = r[i].low;
   }
   return (high > low);
}

bool AggregateCRTCandleWindow(const string symbol, const datetime startServer,
                              const datetime endServer,
                              double &open, double &high, double &low, double &close) {
   if(AggregateCRTCandleWindow(symbol, startServer, endServer, PERIOD_M1,  open, high, low, close)) return true;
   if(AggregateCRTCandleWindow(symbol, startServer, endServer, PERIOD_M5,  open, high, low, close)) return true;
   if(AggregateCRTCandleWindow(symbol, startServer, endServer, PERIOD_M15, open, high, low, close)) return true;
   return false;
}

datetime CRTAnchorUTCForToday(const datetime nowUTC, const int targetHourUTC) {
   MqlDateTime d;
   TimeToStruct(nowUTC, d);
   d.hour = MathMax(0, MathMin(23, targetHourUTC));
   d.min = 0;
   d.sec = 0;
   return StructToTime(d);
}

//+------------------------------------------------------------------+
//| FETCH CRT KEY CANDLE (anchored window, not broker-grid candle)   |
//+------------------------------------------------------------------+
bool GetCRTCandle(const string symbol, const ENUM_TIMEFRAMES tf, const int targetHourUTC) {
   gCRT_Valid       = false;
   gCRT_High        = 0.0;
   gCRT_Low         = 0.0;
   gCRT_Mid         = 0.0;
   gCRT_Open        = 0.0;
   gCRT_Close       = 0.0;
   gCRT_Time        = 0;
   gCRT_EndTime     = 0;
   gCRT_LiveOpen    = 0.0;
   gCRT_LiveHigh    = 0.0;
   gCRT_LiveLow     = 0.0;
   gCRT_LiveClose   = 0.0;
   gCRT_LiveTime    = 0;
   gCRT_LiveEndTime = 0;
   if(!UseCRTLogic) return false;

   int periodSec = PeriodSeconds(tf);
   if(periodSec <= 0) periodSec = 4 * 60 * 60;

   datetime nowUTC = TimeGMT();
   datetime anchorUTC = CRTAnchorUTCForToday(nowUTC, targetHourUTC);
   while(anchorUTC > nowUTC) anchorUTC = (datetime)(anchorUTC - periodSec);
   while((datetime)(anchorUTC + periodSec) <= nowUTC) anchorUTC = (datetime)(anchorUTC + periodSec);

   datetime liveStartUTC = anchorUTC;
   datetime liveEndUTC   = (datetime)(liveStartUTC + periodSec);
   datetime keyStartUTC  = (datetime)(liveStartUTC - periodSec);
   datetime keyEndUTC    = liveStartUTC;

   int serverGmtOffset = (int)(TimeCurrent() - TimeGMT());
   datetime keyStartServer  = (datetime)(keyStartUTC  + serverGmtOffset);
   datetime keyEndServer    = (datetime)(keyEndUTC    + serverGmtOffset);
   datetime liveStartServer = (datetime)(liveStartUTC + serverGmtOffset);
   datetime liveEndServer   = (datetime)(liveEndUTC   + serverGmtOffset);

   double o=0.0,h=0.0,l=0.0,c=0.0;
   if(!AggregateCRTCandleWindow(symbol, keyStartServer, keyEndServer, o, h, l, c))
      return false;

   gCRT_Open    = o;
   gCRT_High    = h;
   gCRT_Low     = l;
   gCRT_Close   = c;
   gCRT_Mid     = (gCRT_High + gCRT_Low) * 0.5;
   gCRT_Time    = keyStartServer;
   gCRT_EndTime = keyEndServer;
   gCRT_Valid   = true;

   double lo=0.0, lh=0.0, ll=0.0, lc=0.0;
   // Pad end time by 60s so the window always includes the most recent tick.
   if(AggregateCRTCandleWindow(symbol, liveStartServer, TimeCurrent() + 60, lo, lh, ll, lc)) {
      double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
      if(bid > 0.0) {
         lc = bid;
         if(lc > lh) lh = lc;
         if(lc < ll) ll = lc;
      }
      gCRT_LiveOpen    = lo;
      gCRT_LiveHigh    = lh;
      gCRT_LiveLow     = ll;
      gCRT_LiveClose   = lc;
      gCRT_LiveTime    = liveStartServer;
      gCRT_LiveEndTime = liveEndServer;
   }

   return true;
}

bool DetectLiquiditySweep(const double &highs[], const double &lows[], const double &closes[],
                          const int nBars, const int direction,
                          const double swingHigh, const double swingLow) {
   if(nBars < 2 || direction == 0) return false;
   int last = nBars - 1;
   if(direction == 1 && swingLow > 0.0)
      return (lows[last] < swingLow && closes[last] > swingLow);
   if(direction == -1 && swingHigh > 0.0)
      return (highs[last] > swingHigh && closes[last] < swingHigh);
   return false;
}

bool DetectLiquidityRun(const double &highs[], const double &lows[], const double &closes[],
                        const int nBars, const int direction,
                        const double swingHigh, const double swingLow) {
   if(nBars < 2 || direction == 0) return false;
   int last = nBars - 1;
   if(direction == 1 && swingHigh > 0.0)
      return (highs[last] > swingHigh && closes[last] > swingHigh);
   if(direction == -1 && swingLow > 0.0)
      return (lows[last] < swingLow && closes[last] < swingLow);
   return false;
}

bool EqualLiquiditySwept(const double &highs[], const double &lows[], const int nBars, const int direction){
   if(nBars < 20 || direction == 0) return false;

   double h1=0.0, h2=0.0, l1=0.0, l2=0.0;
   int countH=0, countL=0;
   int start = MathMax(2, nBars - 25);

   for(int i=nBars-3; i>=start; i--){
      if(highs[i] > highs[i-1] && highs[i] > highs[i-2] &&
         highs[i] > highs[i+1] && highs[i] > highs[i+2]){
         if(countH==0) h1=highs[i];
         else if(countH==1) h2=highs[i];
         countH++;
      }
      if(lows[i] < lows[i-1] && lows[i] < lows[i-2] &&
         lows[i] < lows[i+1] && lows[i] < lows[i+2]){
         if(countL==0) l1=lows[i];
         else if(countL==1) l2=lows[i];
         countL++;
      }
      if(countH>=2 && countL>=2) break;
   }

   bool equalHigh = (h1>0.0 && h2>0.0 && MathAbs(h1-h2)/h1 < 0.05);
   bool equalLow  = (l1>0.0 && l2>0.0 && MathAbs(l1-l2)/l1 < 0.05);
   int last = nBars - 1;
   if(direction==1  && equalLow  && lows[last]  < l1) return true;
   if(direction==-1 && equalHigh && highs[last] > h1) return true;
   return false;
}

bool BreakoutRetest(const double &highs[], const double &lows[], const double &closes[],
                    const int nBars, const int direction,
                    const double swingHigh, const double swingLow) {
   if(nBars < 5 || direction == 0) return false;
   double level = (direction == 1) ? swingHigh : swingLow;
   if(level <= 0.0) return false;

   int brk = nBars - 3;
   int last = nBars - 1;
   double lastRange = highs[last] - lows[last];
   if(lastRange <= 0.0) return false;

   bool broke = (direction == 1) ? (highs[brk] > level && closes[brk] > level)
                                 : (lows[brk]  < level && closes[brk] < level);
   if(!broke) return false;

   double tol = lastRange * 0.25;
   if(direction == 1)
      return (lows[last] <= level + tol && closes[last] >= level);
   return (highs[last] >= level - tol && closes[last] <= level);
}

bool TrendlineBreak(const double &highs[], const double &lows[], const double &closes[],
                    const int nBars, const int direction) {
   if(nBars < 12 || direction == 0) return false;
   int start = nBars - 10;
   double lineSrc[];
   ArrayResize(lineSrc, nBars);
   for(int i=0;i<nBars;i++) lineSrc[i] = (direction == 1) ? highs[i] : lows[i];

   double slope = LinearSlope(lineSrc,start,10);
   if(direction == 1 && slope >= 0.0) return false;
   if(direction == -1 && slope <= 0.0) return false;

   double sumX=0.0, sumY=0.0;
   for(int i=0;i<10;i++){ sumX += i; sumY += lineSrc[start+i]; }
   double intercept = (sumY - slope * sumX) / 10.0;
   double prevLine = slope * 8.0 + intercept;
   double currLine = slope * 9.0 + intercept;

   if(direction == 1)
      return (closes[nBars-2] <= prevLine && closes[nBars-1] > currLine);
   return (closes[nBars-2] >= prevLine && closes[nBars-1] < currLine);
}

bool DetectCHOCH(const double &closes[], const int nBars, const int direction,
                 const string priorSlope, const double swingHigh, const double swingLow) {
   if(nBars < 2 || direction == 0) return false;
   int last = nBars - 1;
   if(direction == 1 && priorSlope == "down" && swingHigh > 0.0)
      return (closes[last] > swingHigh);
   if(direction == -1 && priorSlope == "up" && swingLow > 0.0)
      return (closes[last] < swingLow);
   return false;
}

bool DetectDoublePattern(const double &highs[], const double &lows[], const int nBars, const bool top) {
   if(nBars < 8) return false;
   double swing1 = 0.0;
   int count = 0;
   int start = MathMax(2, nBars - 60);
   for(int i = nBars - 3; i >= start; i--) {
      bool isSwing = false;
      if(top) isSwing = (highs[i] > highs[i-1] && highs[i] > highs[i-2] &&
                         highs[i] > highs[i+1] && highs[i] > highs[i+2]);
      else    isSwing = (lows[i] < lows[i-1] && lows[i] < lows[i-2] &&
                         lows[i] < lows[i+1] && lows[i] < lows[i+2]);
      if(!isSwing) continue;
      double swing2 = top ? highs[i] : lows[i];
      count++;
      if(count == 1) {
         swing1 = swing2;
         continue;
      }
      if(swing1 > 0.0 && MathAbs(swing1 - swing2) / swing1 <= 0.05)
         return true;
      return false;
   }
   return false;
}

double GetFibonacciLevel(const double &highs[], const double &lows[], const int nBars, const double ratio) {
   if(nBars < 5) return 0.0;
   int cnt = MathMin(20, nBars);
   int start = nBars - cnt;
   int hiIdx = ArrayMaximum(highs, start, cnt);
   int loIdx = ArrayMinimum(lows, start, cnt);
   if(hiIdx < 0 || loIdx < 0) return 0.0;
   double swingHigh = highs[hiIdx];
   double swingLow  = lows[loIdx];
   return swingLow + (swingHigh - swingLow) * ratio;
}

bool DetectOBRetest(const double &highs[], const double &lows[],
                    const double &closes[], const double &opens[],
                    const int direction, const int nBars) {
   if(nBars < 14 || direction == 0) return false;
   int last = nBars - 1;
   for(int i = nBars - 3; i >= 10; i--) {
      double avgBody = 0.0;
      for(int j = i - 10; j < i; j++) avgBody += MathAbs(closes[j] - opens[j]);
      avgBody /= 10.0;
      double impulseBody = MathAbs(closes[i] - opens[i]);
      if(avgBody <= 0.0 || impulseBody < 1.5 * avgBody) continue;

      int ob = i - 1;
      bool aligned = false;
      if(direction == 1)
         aligned = (closes[i] > opens[i] && closes[ob] < opens[ob]);
      else
         aligned = (closes[i] < opens[i] && closes[ob] > opens[ob]);
      if(!aligned) continue;

      bool retested = (lows[last] <= highs[ob] && highs[last] >= lows[ob]);
      bool confirmed = (direction == 1) ? (closes[last] > opens[last]) : (closes[last] < opens[last]);
      return (retested && confirmed);
   }
   return false;
}

double AdaptiveEntryThreshold(const bool goldMode, const double volRatio, const string session) {
   double baseThr = goldMode ? Gold_MinScore : ScoreThreshold;
   double adaptive = baseThr + 10.0 * (volRatio - 1.0) + 8.0 * (GetSessionQuality(session) - 0.5);
   return MathMax(30.0, MathMin(95.0, adaptive));
}
