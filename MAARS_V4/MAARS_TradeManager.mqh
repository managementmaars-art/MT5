//+------------------------------------------------------------------+
//| Extracted include for MAARS_V4.mq5                                |
//| This file is included textually and relies on host EA globals.     |
//+------------------------------------------------------------------+

//+------------------------------------------------------------------+
//| POSITION COUNTING HELPERS                                       |
//+------------------------------------------------------------------+

int CountPositionsBySymbol(const string symbol) {
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--) {
      if(gPos.SelectByIndex(i) && gPos.Symbol() == symbol && gPos.Magic() == MagicNumber)
         count++;
   }
   return count;
}

int CountTotalPositions() {
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--) {
      if(gPos.SelectByIndex(i) && gPos.Magic() == MagicNumber)
         count++;
   }
   return count;
}

// Returns cumulative risk fraction for symbol across open positions (Spec §11.3)
double CumulativeRiskBySymbol(const string symbol, const double balance) {
   double total = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--) {
      if(!gPos.SelectByIndex(i)) continue;
      if(gPos.Symbol() != symbol || gPos.Magic() != MagicNumber) continue;
      double sl  = gPos.StopLoss();
      if(sl == 0) continue;
      double pip = GetPipSize(symbol);
      double stopDist = MathAbs(gPos.PriceOpen() - sl) / pip;
      double pv       = GetPipValue(symbol);
      double risk     = (stopDist * pv * gPos.Volume()) / balance;
      total += risk;
   }
   return total;
}

// Returns true if any existing position in this symbol is opposite direction (no hedging)
bool SamePairDirectionBlocked(const string symbol, const int newDir) {
   for(int i = PositionsTotal() - 1; i >= 0; i--) {
      if(!gPos.SelectByIndex(i)) continue;
      if(gPos.Symbol() != symbol || gPos.Magic() != MagicNumber) continue;
      int existDir = (gPos.PositionType() == POSITION_TYPE_BUY) ? 1 : -1;
      if(existDir != newDir) return true;
   }
   return false;
}

double GetCorrelation(const string sym1, const string sym2, const int bars=50) {
   if(sym1 == sym2) return 1.0;
   int nBars = MathMax(10, bars);
   double c1[], c2[];
   ArraySetAsSeries(c1, true);
   ArraySetAsSeries(c2, true);
   if(CopyClose(sym1, SignalTF, 1, nBars, c1) < nBars) return 0.0;
   if(CopyClose(sym2, SignalTF, 1, nBars, c2) < nBars) return 0.0;

   double mean1=0.0, mean2=0.0;
   for(int i=0;i<nBars;i++) { mean1 += c1[i]; mean2 += c2[i]; }
   mean1 /= nBars; mean2 /= nBars;

   double num=0.0, den1=0.0, den2=0.0;
   for(int i=0;i<nBars;i++) {
      double d1 = c1[i] - mean1;
      double d2 = c2[i] - mean2;
      num  += d1 * d2;
      den1 += d1 * d1;
      den2 += d2 * d2;
   }
   if(den1 <= 0.0 || den2 <= 0.0) return 0.0;
   return num / MathSqrt(den1 * den2);
}

// Correlation block -- corr > 0.80 pairs (Spec §11.4 / Gate 7)
bool IsCorrelationBlocked(const string newSym) {
   if(!EnableCorrelBlock) return false;
   for(int i = PositionsTotal() - 1; i >= 0; i--) {
      if(!gPos.SelectByIndex(i)) continue;
      if(gPos.Magic() != MagicNumber) continue;
      string ex = gPos.Symbol();
      if(ex == newSym) continue; // same-pair handled separately
      bool corr = ((SymbolHas(newSym, "EURUSD") && SymbolHas(ex, "GBPUSD")) ||
                   (SymbolHas(newSym, "GBPUSD") && SymbolHas(ex, "EURUSD")) ||
                   (SymbolHas(newSym, "XAU")    && SymbolHas(ex, "XAG")) ||
                   (SymbolHas(newSym, "XAG")    && SymbolHas(ex, "XAU")));
      if(corr) return true;
      if(DynamicCorrelationBlock) {
         double dc = GetCorrelation(newSym, ex, CorrelationLookbackBars);
         if(MathAbs(dc) >= CorrelationBlockThreshold) {
            PrintFormat("CORRELATION BLOCK | %s vs %s corr=%.2f threshold=%.2f",
                        newSym, ex, dc, CorrelationBlockThreshold);
            return true;
         }
      }
   }
   return false;
}

//+------------------------------------------------------------------+
//| LOT SIZING (Spec §9.2)                                         |
//+------------------------------------------------------------------+
double SizeLot(const string symbol, const double stopPips,
               const double balance, const double lotMult) {
   double pv = GetPipValue(symbol);
   if(pv <= 0 || stopPips <= 0) return 0;

   double riskPerLot = stopPips * pv;
   double lotTarget  = (BaseRiskPct * balance) / riskPerLot;
   double minTradable = NormalizeVolumeDown(symbol, MathMax(MinLot, SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN)), true);
   if(minTradable <= 0) return 0;
   double lot = NormalizeVolumeDown(symbol, MathMax(lotTarget * lotMult, minTradable), true);
   if(lot <= 0) return 0;

   // Hard ceiling: veto if the smallest tradable lot would exceed MaxRiskPct.
   if((minTradable * riskPerLot / balance) > MaxRiskPct) return 0;
   double vstep = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
   if(vstep <= 0) vstep = 0.01;
   while(lot > minTradable && (lot * riskPerLot / balance) > MaxRiskPct) {
      lot = NormalizeVolumeDown(symbol, lot - vstep, true);
      if(lot <= 0) return 0;
   }
   if((lot * riskPerLot / balance) > MaxRiskPct) return 0;

   return lot;
}

//+------------------------------------------------------------------+
//| TRAIL STATE MANAGEMENT                                          |
//+------------------------------------------------------------------+

void AddTrail(const ulong ticket, const string symbol, const int dir,
              const double entryAsk, const double entryBid,
              const double spreadPips, const double initPeak,
              const double slPrice, const double pip,
              const double trailOverride = 0.0,
              const double entryScore = 0.0) {
   for(int i=0;i<gTrailCount;i++) {
      if(gTrails[i].ticket == ticket) return;
   }
   if(gTrailCount >= MAX_TRAILS) return;
   int g = gTrailCount;
   gTrails[g].ticket       = ticket;
   gTrails[g].symbol       = symbol;
   gTrails[g].direction    = dir;
   gTrails[g].entryAsk     = entryAsk;
   gTrails[g].entryBid     = entryBid;
   gTrails[g].spreadPips   = spreadPips;
   gTrails[g].beTrigPips   = gBETriggerPips;
   gTrails[g].trailPips    = (trailOverride > 0) ? trailOverride : gTrailPips;
   double entryPx          = (dir == 1) ? entryAsk : entryBid;
   gTrails[g].initialRiskPips = (pip > 0.0 && slPrice > 0.0)
                                ? MathAbs(entryPx - slPrice) / pip
                                : 0.0;
   gTrails[g].entryScore   = entryScore;
   gTrails[g].exBiasN      = 0;
   gTrails[g].exEmaN       = 0;
   gTrails[g].trailManual  = false;
   gTrails[g].pip          = pip;
   gTrails[g].peakPrice    = initPeak;
   gTrails[g].mfePrice     = initPeak;   // ledger extremes start at fill
   gTrails[g].maePrice     = initPeak;
   gTrails[g].lastSentSL   = slPrice;
   gTrails[g].beTriggered  = false;
   gTrails[g].barsHeld     = 0;
   gTrails[g].entryBarTime = iTime(symbol, SignalTF, 0);
   gTrailCount++;
}

int TrailIndexByTicket(const ulong ticket){
   for(int i=0;i<gTrailCount;i++)
      if(gTrails[i].ticket == ticket) return i;
   return -1;
}

double EMA20ClosedForSymbol(const string symbol, const ENUM_TIMEFRAMES tf){
   MqlRates r[];
   ArraySetAsSeries(r,true);
   int n = CopyRates(symbol, tf, 1, 25, r);
   if(n < 20) return 0.0;
   double closes[];
   ArrayResize(closes,n);
   for(int i=0;i<n;i++) closes[i] = r[n-1-i].close;
   return CalcEMA(closes,20);
}

int M15BiasForSymbol(const string symbol, const double pip){
   MqlRates r[];
   ArraySetAsSeries(r,true);
   if(CopyRates(symbol, PERIOD_M15, 0, 25, r) < 23) return 0;
   double k=2.0/21.0, eN=r[19].close, e3=r[22].close;
   for(int i=18;i>=0;i--) eN = r[i].close*k + eN*(1.0-k);
   for(int i=21;i>=3;i--) e3 = r[i].close*k + e3*(1.0-k);
   double slp = (pip>0.0) ? (eN-e3)/pip : 0.0;
   return (slp>0.3) ? 1 : (slp<-0.3) ? -1 : 0;
}

void RemoveTrail(const int idx) {
   if(idx < 0 || idx >= gTrailCount) return;
   gClosedCache[gClosedHead].ticket    = gTrails[idx].ticket;
   gClosedCache[gClosedHead].direction = gTrails[idx].direction;
   gClosedCache[gClosedHead].entryPx   = (gTrails[idx].direction == 1) ? gTrails[idx].entryAsk : gTrails[idx].entryBid;
   gClosedCache[gClosedHead].peakPx    = gTrails[idx].peakPrice;
   gClosedCache[gClosedHead].mfePx     = gTrails[idx].mfePrice;
   gClosedCache[gClosedHead].maePx     = gTrails[idx].maePrice;
   gClosedCache[gClosedHead].spreadPips= gTrails[idx].spreadPips;
   gClosedCache[gClosedHead].barsHeld  = gTrails[idx].barsHeld;
   gClosedCache[gClosedHead].entryScore= gTrails[idx].entryScore;
   gClosedHead = (gClosedHead + 1) % MAX_CLOSED_CACHE;
   for(int i = idx; i < gTrailCount - 1; i++) gTrails[i] = gTrails[i+1];
   gTrailCount--;
}

//+------------------------------------------------------------------+
//| Gate-based exit check — returns true if the original entry       |
//| thesis has collapsed. Called every tick for each open position.  |
//+------------------------------------------------------------------+
// Returns "" to HOLD, otherwise the reason string for a thesis-invalidation exit.
// Directional conditions only, confirmed on CLOSED bars (counters updated once
// per new M5 bar in ManageTrails) -- entry housekeeping gates (spread, same-pair,
// margin, max-positions) are deliberately EXCLUDED: several fail by the mere
// existence of the open trade and would self-liquidate every position.
string GateExitReason(const int idx) {
   if(!GateBasedExitEnabled) return "";
   if(gTrails[idx].barsHeld < GateExitMinBars) return "";

   // ---- 1. M15 bias opposes the trade, confirmed ----
   if(ExitOnBiasFlip && gTrails[idx].exBiasN >= ExitConfirmBars)
      return StringFormat("M15 bias flip x%d bars", gTrails[idx].exBiasN);

   // ---- 2. Price lost EMA20 alignment, confirmed ----
   if(ExitOnEMALoss && gTrails[idx].exEmaN >= ExitConfirmBars)
      return StringFormat("EMA20 alignment lost x%d bars", gTrails[idx].exEmaN);

   // ---- 3. Score collapse vs entry (large structural drop) ----
   if(gCSc > 0 && gTrails[idx].entryScore > 0 &&
      gCSc < gTrails[idx].entryScore - GateExitScoreDrop)
      return StringFormat("score collapse %.0f -> %.0f", gTrails[idx].entryScore, gCSc);

   // ---- 4. LEGACY (default OFF): regime / ATR-spike closes ----
   if(ExitOnRegimeChange) {
      if(gCRegime == "ranging" || gCRegime == "volatile") return "regime: "+gCRegime;
      if(UseGoldMode(gTrails[idx].symbol) && gATRSpikeActive) return "ATR spike";
   }
   return "";
}

// Manage BE-lock and trailing stops for all tracked positions (Spec §8)
void ManageTrails() {
   datetime curBarTime = iTime(_Symbol, SignalTF, 0);
   bool     isNewBar   = (curBarTime != gLastTrailBarTime);
   if(isNewBar) gLastTrailBarTime = curBarTime;

   for(int i = gTrailCount - 1; i >= 0; i--) {
      if(!gPos.SelectByTicket(gTrails[i].ticket)) { RemoveTrail(i); continue; }

      // Hysteresis counters -- sampled once per CLOSED M5 bar, never on ticks
      if(isNewBar && GateBasedExitEnabled && gTrails[i].barsHeld >= GateExitMinBars) {
         int _xd = gTrails[i].direction;
         int _m15 = (gTrails[i].symbol == _Symbol) ? gBias[2] : M15BiasForSymbol(gTrails[i].symbol, gTrails[i].pip);
         if(ExitOnBiasFlip && _m15 != 0 && _m15 == -_xd) gTrails[i].exBiasN++;
         else                                                    gTrails[i].exBiasN = 0;
         double _xc1 = iClose(gTrails[i].symbol, SignalTF, 1);   // last CLOSED bar
         double _ema = (gTrails[i].symbol == _Symbol) ? gCEMA : EMA20ClosedForSymbol(gTrails[i].symbol, SignalTF);
         bool _xLoss = (_xd == 1) ? (_xc1 < _ema) : (_xc1 > _ema);
         if(ExitOnEMALoss && _xc1 > 0 && _xLoss) gTrails[i].exEmaN++;
         else                                    gTrails[i].exEmaN = 0;
      }

      // Trail ratchet -- may only TIGHTEN as ATR contracts (never widens);
      // entry-time geometry stays the anchor, manual panel values are respected.
      // Use the trail's OWN symbol ATR, not the chart symbol's gCATR.
      if(isNewBar && TrailTightenLive && !gTrails[i].trailManual) {
         double _symATR = 0.0;
         if(gTrails[i].symbol == _Symbol) {
            _symATR = gCATR;
         } else {
            MqlRates _tr[];
            ArraySetAsSeries(_tr, true);
            if(CopyRates(gTrails[i].symbol, SignalTF, 1, 16, _tr) >= 15) {
               double _th[14], _tl[14], _tp[14];
               int _tn = ArraySize(_tr);
               for(int _j=0; _j<14; _j++) {
                  _th[_j] = _tr[_tn-14+_j].high;
                  _tl[_j] = _tr[_tn-14+_j].low;
                  _tp[_j] = _tr[_tn-15+_j].close;
               }
               double _tv = CalcMeanTrueRange(_th, _tl, _tp);
               _symATR = (gTrails[i].pip > 0.0) ? _tv / gTrails[i].pip : 0.0;
            }
         }
         if(_symATR > 0.0) {
            double _lt = MathMax(TrailMinPips, TrailATRMult * _symATR);
            if(_lt < gTrails[i].trailPips) gTrails[i].trailPips = _lt;
         }
      }

      // *** THESIS-INVALIDATION EXIT CHECK ***
      string _xWhy = GateExitReason(i);
      if(_xWhy != "") {
         if(gTrade.PositionClose(gTrails[i].ticket)) {
            PrintFormat("GATE EXIT | %s t=%I64u | reason=%s | entryScore=%.1f currScore=%.1f regime=%s",
                        (gTrails[i].direction==1?"BUY":"SELL"),
                        gTrails[i].ticket, _xWhy, gTrails[i].entryScore, gCSc, gCRegime);
            RemoveTrail(i);   // only after a CONFIRMED close -- never orphan a live position
         } else {
            PrintFormat("GATE EXIT FAILED | t=%I64u ret=%s -- trail kept, will retry",
                        gTrails[i].ticket, gTrade.ResultRetcodeDescription());
         }
         continue;
      }

      // Increment bar counter on each new M5 bar (skip the entry bar itself)
      if(isNewBar && curBarTime != gTrails[i].entryBarTime)
         gTrails[i].barsHeld++;

      double bid   = SymbolInfoDouble(gTrails[i].symbol, SYMBOL_BID);
      double ask   = SymbolInfoDouble(gTrails[i].symbol, SYMBOL_ASK);
      double curSL = gPos.StopLoss();
      double curTP = gPos.TakeProfit();
      double pip   = gTrails[i].pip;
      int    digs  = (int)SymbolInfoInteger(gTrails[i].symbol, SYMBOL_DIGITS);
      double modFloorPips = BrokerModifyFloorPips(gTrails[i].symbol, pip);

      // Ledger-only MFE/MAE extremes (tick-accurate; independent of trail logic)
      if(gTrails[i].direction == 1) {          // BUY measured at bid
         if(bid > gTrails[i].mfePrice) gTrails[i].mfePrice = bid;
         if(bid < gTrails[i].maePrice) gTrails[i].maePrice = bid;
      } else {                                 // SELL measured at ask
         if(ask < gTrails[i].mfePrice) gTrails[i].mfePrice = ask;
         if(ask > gTrails[i].maePrice) gTrails[i].maePrice = ask;
      }

      int minHoldBars = (UseGoldMode(gTrails[i].symbol) ? 3 : 1);
      if(gTrails[i].direction == 1) { // BUY -- profit measured at bid
         double profit = bid - gTrails[i].entryAsk;

         // BE-lock trigger (Spec §8.2)
         double beTrigPrice = gTrails[i].beTrigPips * pip + gTrails[i].spreadPips * pip;
         if(!gTrails[i].beTriggered && profit >= beTrigPrice) {
            double _sp   = gTrails[i].spreadPips;
            double _be_p = gTrails[i].beTrigPips;
            double _lock = MathMax(MathMin(_sp + gBELockMargin, _be_p - 0.5), 0.5);
            double beSL  = MathMin(gTrails[i].entryAsk + _lock * pip,
                                    bid - modFloorPips * pip);
            beSL = NormalizeDouble(beSL, digs);
            double initialSL = gTrails[i].lastSentSL;
            if(initialSL > 0.0 && beSL < initialSL) beSL = initialSL;
            if(beSL > curSL) {
               if(beSL <= gTrails[i].entryAsk) {
                  PrintFormat("BE_LOCK WAIT | BUY t=%I64u | broker floor %.1fp leaves no profit lock yet",
                              gTrails[i].ticket, modFloorPips);
               } else if(gTrade.PositionModify(gTrails[i].ticket, beSL, curTP)) {
                  gTrails[i].beTriggered = true;
                  gTrails[i].lastSentSL = beSL;
                  PrintFormat("TRAIL_SET | BUY t=%I64u | trail=%.1fp (dynamic)",
                              gTrails[i].ticket, gTrails[i].trailPips);
                  PrintFormat("BE_LOCK | BUY t=%I64u | profit=%.1fp beTrig=%.1fp lock=%.2fp beSL=%.5f prevSL=%.5f",
                              gTrails[i].ticket, profit/pip, beTrigPrice/pip, _lock, beSL, curSL);
               } else {
                  PrintFormat("BE_LOCK FAILED | BUY t=%I64u | beSL=%.5f ret=%s",
                              gTrails[i].ticket, beSL, gTrade.ResultRetcodeDescription());
               }
            } else {
               gTrails[i].beTriggered = true;
            }
         }

         // Trail phase (Spec §8.3) — bar-based peak, tick-aware SL placement
         double mfePipsForGate = (pip > 0.0) ? (gTrails[i].mfePrice - gTrails[i].entryAsk) / pip : 0.0;
         bool mfeGateOK = (!TrailMFEGateEnabled || gTrails[i].initialRiskPips <= 0.0 ||
                           mfePipsForGate >= gTrails[i].initialRiskPips * MathMax(0.1, TrailMFE_R));
         bool trailReady = (gTrails[i].beTriggered && gTrails[i].barsHeld >= minHoldBars &&
                            profit >= (gTrails[i].trailPips + 2.0) * pip && mfeGateOK);
         if(!trailReady && gTrails[i].beTriggered && gTrails[i].barsHeld >= minHoldBars)
            PrintFormat("TRAIL WAIT | BUY t=%I64u | profit=%.1fp req=%.1fp mfe=%.1fp/%s",
                        gTrails[i].ticket, profit/pip, gTrails[i].trailPips+2.0, mfePipsForGate,
                        TrailMFEGateEnabled ? DoubleToString(gTrails[i].initialRiskPips*MathMax(0.1,TrailMFE_R),1) : "off");
         if(trailReady) {
            if(isNewBar) {
               double barHigh = iHigh(gTrails[i].symbol, SignalTF, 1);
               if(barHigh > gTrails[i].peakPrice) gTrails[i].peakPrice = barHigh;
            }
            double rawSL = gTrails[i].peakPrice - gTrails[i].trailPips * pip;
            double maxValidSL = bid - modFloorPips * pip;
            if(rawSL <= maxValidSL) {
               double newSL = NormalizeDouble(rawSL, digs);
               if(newSL > curSL && (newSL - gTrails[i].lastSentSL) >= 0.5 * pip) {
                  if(gTrade.PositionModify(gTrails[i].ticket, newSL, curTP))
                     gTrails[i].lastSentSL = newSL;
                  else
                     PrintFormat("TRAIL MODIFY FAILED | BUY t=%I64u | sl=%.5f ret=%s",
                                 gTrails[i].ticket, newSL, gTrade.ResultRetcodeDescription());
               }
            }
         }

      } else { // SELL -- profit measured at ask
         double profit = gTrails[i].entryBid - ask;

         // BE-lock trigger (Spec §8.2)
         double beTrigPrice = gTrails[i].beTrigPips * pip + gTrails[i].spreadPips * pip;
         if(!gTrails[i].beTriggered && profit >= beTrigPrice) {
            double _sp   = gTrails[i].spreadPips;
            double _be_p = gTrails[i].beTrigPips;
            double _lock = MathMax(MathMin(_sp + gBELockMargin, _be_p - 0.5), 0.5);
            double beSL  = MathMax(gTrails[i].entryBid - _lock * pip,
                                    ask + modFloorPips * pip);
            beSL = NormalizeDouble(beSL, digs);
            double initialSL = gTrails[i].lastSentSL;
            if(initialSL > 0.0 && beSL > initialSL) beSL = initialSL;
            // For SELL, beSL moves below entry (into profit); always < initial SL
            if(curSL == 0 || beSL < curSL) {
               if(beSL >= gTrails[i].entryBid) {
                  PrintFormat("BE_LOCK WAIT | SELL t=%I64u | broker floor %.1fp leaves no profit lock yet",
                              gTrails[i].ticket, modFloorPips);
               } else if(gTrade.PositionModify(gTrails[i].ticket, beSL, curTP)) {
                  gTrails[i].beTriggered = true;
                  gTrails[i].lastSentSL = beSL;
                  PrintFormat("TRAIL_SET | SELL t=%I64u | trail=%.1fp (dynamic)",
                              gTrails[i].ticket, gTrails[i].trailPips);
                  PrintFormat("BE_LOCK | SELL t=%I64u | profit=%.1fp beTrig=%.1fp lock=%.2fp beSL=%.5f prevSL=%.5f",
                              gTrails[i].ticket, profit/pip, beTrigPrice/pip, _lock, beSL, curSL);
               } else {
                  PrintFormat("BE_LOCK FAILED | SELL t=%I64u | beSL=%.5f ret=%s",
                              gTrails[i].ticket, beSL, gTrade.ResultRetcodeDescription());
               }
            } else {
               gTrails[i].beTriggered = true;
            }
         }

         // Trail phase (Spec §8.3) — bar-based peak, tick-aware SL placement
         double mfePipsForGate = (pip > 0.0) ? (gTrails[i].entryBid - gTrails[i].mfePrice) / pip : 0.0;
         bool mfeGateOK = (!TrailMFEGateEnabled || gTrails[i].initialRiskPips <= 0.0 ||
                           mfePipsForGate >= gTrails[i].initialRiskPips * MathMax(0.1, TrailMFE_R));
         bool trailReady = (gTrails[i].beTriggered && gTrails[i].barsHeld >= minHoldBars &&
                            profit >= (gTrails[i].trailPips + 2.0) * pip && mfeGateOK);
         if(!trailReady && gTrails[i].beTriggered && gTrails[i].barsHeld >= minHoldBars)
            PrintFormat("TRAIL WAIT | SELL t=%I64u | profit=%.1fp req=%.1fp mfe=%.1fp/%s",
                        gTrails[i].ticket, profit/pip, gTrails[i].trailPips+2.0, mfePipsForGate,
                        TrailMFEGateEnabled ? DoubleToString(gTrails[i].initialRiskPips*MathMax(0.1,TrailMFE_R),1) : "off");
         if(trailReady) {
            if(isNewBar) {
               double barLow = iLow(gTrails[i].symbol, SignalTF, 1);
               if(barLow < gTrails[i].peakPrice) gTrails[i].peakPrice = barLow;
            }
            double rawSL = gTrails[i].peakPrice + gTrails[i].trailPips * pip;
            double minValidSL = ask + modFloorPips * pip;
            if(rawSL >= minValidSL) {
               double newSL = NormalizeDouble(rawSL, digs);
               if((curSL == 0 || newSL < curSL) && (gTrails[i].lastSentSL - newSL) >= 0.5 * pip) {
                  if(gTrade.PositionModify(gTrails[i].ticket, newSL, curTP))
                     gTrails[i].lastSentSL = newSL;
                  else
                     PrintFormat("TRAIL MODIFY FAILED | SELL t=%I64u | sl=%.5f ret=%s",
                                 gTrails[i].ticket, newSL, gTrade.ResultRetcodeDescription());
               }
            }
         }
      }
   }
}

// Re-adopt positions already open (e.g. after the EA is reloaded) so they show
// in the POS tab and keep getting trail-managed instead of being orphaned.
void AdoptExistingPositions(){
   for(int i=PositionsTotal()-1; i>=0; i--){
      if(!gPos.SelectByIndex(i))        continue;
      if(gPos.Magic() != MagicNumber)   continue;
      if(gPos.Symbol() != _Symbol)      continue;
      ulong tk = gPos.Ticket();
      bool have=false; for(int j=0;j<gTrailCount;j++) if(gTrails[j].ticket==tk){ have=true; break; }
      if(have) continue;
      string sym = gPos.Symbol();
      int    dir = (gPos.PositionType()==POSITION_TYPE_BUY)?1:-1;
      double open= gPos.PriceOpen();
      double sl  = gPos.StopLoss();
      double pip = GetPipSize(sym);
      AddTrail(tk, sym, dir, open, open, 0.0, open, (sl>0?sl:open), pip);
      int idx=gTrailCount-1;
      if(idx>=0 && sl>0){
         double slp=(dir==1)?(sl-open)/pip:(open-sl)/pip;
         if(slp>=0) gTrails[idx].beTriggered=true;
      }
   }
   if(gTrailCount>0) Print("MAARS V4: adopted ",gTrailCount," existing position(s) into tracking.");
}
