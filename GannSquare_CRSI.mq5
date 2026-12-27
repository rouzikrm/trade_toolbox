//+------------------------------------------------------------------+
//|  GannSquare_CRSI.mq5                                             |
//|  Gann square (fan + arcs) with 5x5 replicas, smart line          |
//|  activation and alerts, combined with the CyclicParabolicRSI     |
//|  AutoCycle calculation. A line that is tested by a candle while  |
//|  CRSI is near HighBound (resistance) / LowBound (support) is     |
//|  highlighted in its own colour.                                  |
//+------------------------------------------------------------------+
#property version   "1.00"
#property description "Gann square + CRSI (auto cycle): highlights lines tested while CRSI is near its bounds."
#property indicator_chart_window
#property indicator_buffers 25
#property indicator_plots   9

//--- daily range level lines (plots 1-6)
#property indicator_label1  "MidHi"
#property indicator_type1   DRAW_LINE
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2
#property indicator_label2  "MidLow"
#property indicator_type2   DRAW_LINE
#property indicator_style2  STYLE_SOLID
#property indicator_width2  2
#property indicator_label3  "WeakHi"
#property indicator_type3   DRAW_LINE
#property indicator_style3  STYLE_SOLID
#property indicator_width3  2
#property indicator_label4  "WeakLow"
#property indicator_type4   DRAW_LINE
#property indicator_style4  STYLE_SOLID
#property indicator_width4  2
#property indicator_label5  "ULHi"
#property indicator_type5   DRAW_LINE
#property indicator_style5  STYLE_SOLID
#property indicator_width5  2
#property indicator_label6  "ULLow"
#property indicator_type6   DRAW_LINE
#property indicator_style6  STYLE_SOLID
#property indicator_width6  2

enum ENUM_CF
  {
   CF_ANY     = 0,   // Any candle
   CF_BEARISH = 1,   // Bearish only
   CF_BULLISH = 2    // Bullish only
  };

enum ENUM_BOUND_MODE
  {
   BOUND_BANDS  = 0, // Cyclic bands (HighBand / LowBand)
   BOUND_LEVELS = 1  // RSI levels (upper_ / lower_)
  };

enum ENUM_PRICE_SRC
  {
   PS_MANUAL = 0,    // Manual / auto (Start & End price above)
   PS_MID    = 1,    // MidLow - MidHi
   PS_WEAK   = 2,    // WeakLow - WeakHi
   PS_UL     = 3     // ULLow - ULHi
  };

enum ENUM_CCV_MODE
  {
   CCV_BANDS    = 0, // Band rule (CCV candle close vs high / low band)
   CCV_EXTREMUM = 1  // Latest extremum rule (rising / declining vs the last band break)
  };

enum ENUM_FLD_MODE
  {
   FLD_CURRENT    = 0,   // Current cycle: whole line uses one shift
   FLD_HISTORICAL = 1    // Historical: each bar keeps its own shift
  };

enum ENUM_DEG_TEST
  {
   DT_TOUCH = 0,     // Candle range touches the line
   DT_SMART = 1      // Same rules as the smart lines (support / resistance test)
  };

//--- Instance -------------------------------------------------------
input group "Instance (run several copies on the same chart)"
input long     InpMagic       = 0;                    // Magic number (0 = none). Part of every object name; stable across reloads
input string   InpInstance    = "";                   // Instance name (empty = automatic unique id). Use a different name per copy
input int      InpInfoY       = 20;                   // Info text Y position in pixels (use a different value per copy)

//--- Square ---------------------------------------------------------
input group "Square"
input datetime InpAnchorTime  = D'2026.01.01 00:00';  // Anchor candle (start, bottom-left)
input datetime InpEndTime     = D'2026.04.01 00:00';  // End candle (right edge, may be in the future)
input double   InpStartPrice  = 0.0;                  // Start price (0 = Low of anchor candle)
input double   InpEndPrice    = 0.0;                  // End price (0 = highest high anchor..end)
input int      InpArcSegments = 24;                   // Arc smoothness (segments per arc)
input color    InpLineColor   = clrWhite;             // Line colour
input color    InpArcColor    = clrWhite;             // Arc colour
input color    InpBorderColor = clrWhite;             // Border colour
input int      InpLineWidth   = 1;                    // Line width
input double   InpEnclosingBarFraction = 8.0;         // Enclosing Bar Fraction

//--- Daily range levels (price source for the square) ---------------
input group "Daily range levels (price source for the square)"
input ENUM_PRICE_SRC InpPriceSrc = PS_MID;            // Square bottom/top taken from (Manual = Start/End price above)
input bool     ShowLevels   = true;                   // Draw the 6 daily level lines
input double   UserScale    = 1.0;                    // Scale factor (range_open = open * scale)
input double   Exponent     = 2.0;                    // Power applied to (sqrt(range_open) +/- offset)
input int      StartHour    = 3;                      // Anchor candle hour (server time)
input int      StartMinute  = 0;                      // Anchor candle minute
input int      EndHour      = 23;                     // Last drawn hour (server time)
input int      EndMinute    = 30;                     // Last drawn minute
input color    MidColor     = clrDodgerBlue;          // Mid levels color
input color    WeakColor    = clrGold;                // Weak levels color
input color    ULColor      = clrTomato;              // UL levels color
input bool     DebugPrint   = false;                  // Print each day's anchor and levels to the Experts log

//--- Gann degree price projection (one set per replica column) ------
input group "Gann degree price projection (drawn in every replica column)"
input bool     InpDegOn     = true;                   // Draw the degree levels in each column
input double   DegScale     = 1.0;                    // Scale factor (range_open = open * scale)
input double   DegExponent  = 2.0;                    // Power applied to (sqrt(range_open) +/- offset)
input double   DegMidOff    = 0.09;                   // Mid offset   (MidHi / MidLow)
input double   DegWeakOff   = 0.045;                  // Weak offset  (WeakHi / WeakLow)
input double   DegULOff     = 0.18;                   // UL offset    (ULHi / ULLow)
input color    DegMidColor  = clrDodgerBlue;          // Mid levels color
input color    DegWeakColor = clrGold;                // Weak levels color
input color    DegULColor   = clrTomato;              // UL levels color
input int      InpDegWidth  = 2;                      // Degree line width
input bool     InpDegHighlight = true;                // Highlight + arrow when a candle meets a degree line while CRSI is near a bound
input ENUM_DEG_TEST InpDegTest = DT_TOUCH;            // What counts as "candle meets the line"

//--- Replicas -------------------------------------------------------
input group "Replicas"
input bool     InpReplicas       = true;                 // Fill with replicas
input bool     FillReplicas      = false;                // Fill inside replicas
input int      InpGridN          = 5;                    // Replicas per side (5 = 25 squares)
input color    InpRepLineColor   = C'125,125,125';       // Replica line colour
input color    InpRepArcColor    = C'125,125,125';       // Replica arc colour
input int      InpRepLineWidth   = 1;                    // Replica line width

//--- Smart lines ----------------------------------------------------
input group "Smart lines"
input bool     InpSmart       = true;                 // Highlight activated lines
input bool     InpSupOn       = true;                 // Support test: low < line < close
input ENUM_CF  InpSupFilter   = CF_BEARISH;           // Support test candle type
input bool     InpResOn       = true;                 // Resistance test: high > line > close
input ENUM_CF  InpResFilter   = CF_BULLISH;           // Resistance test candle type
input bool     useHighLow     = false;                // Pass the candle's High and Low (instead of Open and Close) to the candle type filter
input color    InpSupColor    = clrLime;              // Support activated colour
input color    InpResColor    = clrRed;               // Resistance activated colour
input color    InpBothColor   = clrYellow;            // Both activated colour
input int      InpHlWidth     = 2;                    // Activated line width

//--- Bias filter ----------------------------------------------------
input group "Bias filter (hides the opposite signals)"
input bool     InpBiasOn   = true;                    // Apply the bias filter
input bool     InpBiasBull = true;                    // Bias: true = BULL (only support / up signals), false = BEAR (only resistance / down signals)

//--- CRSI highlight -------------------------------------------------
input group "CRSI highlight (line tested while CRSI is near a bound)"
input bool            InpRsiOn        = true;            // Highlight lines tested while CRSI is near a bound
input ENUM_BOUND_MODE InpBoundMode    = BOUND_BANDS;     // Bound used (HighBand/LowBand or upper_/lower_)
input double          InpNearDist     = 2.5;             // "Near" = within this distance of the bound
input bool            InpRsiOnly      = false;           // Only highlight lines confirmed by CRSI (hide plain activations)
input color           InpRsiResColor  = clrMagenta;      // Resistance tested + CRSI near HighBound
input color           InpRsiSupColor  = clrAqua;         // Support tested + CRSI near LowBound
input color           InpRsiBothColor = clrOrange;       // Both confirmed
input int             InpRsiHlWidth   = 3;               // Confirmed line width
input bool            InpArrowOn      = true;            // Mark the candle with an arrow where a confirmed test happened
input int             InpArrowWidth   = 2;               // Arrow size (1-5)
input bool            InpShowInfo     = true;            // Show CRSI / bounds text on the chart

//--- R:R box ---------------------------------------------------------
input group "R:R box (drawn with every CRSI-confirmed arrow)"
input bool     InpBoxOn          = true;                 // Draw an R:R box at each confirmed signal (buy box = bull, sell box = bear)
input double   InpBoxStopFrac    = 1.0;                  // Stop distance = this x signal candle range (1.0 = same size as the candle)
input double   InpBoxTpMult      = 2.0;                  // Take-profit distance = this x signal candle range (2.0 = R:R of 1:2)
input int      InpBoxBars        = 3;                    // Box width in candles
input color    InpBoxRewardColor = C'22,101,52';         // Reward zone colour
input color    InpBoxRiskColor   = C'127,29,29';         // Risk zone colour

//--- CRSI engine ----------------------------------------------------
input group "CRSI / dominant cycle (avdomcycle)"
input ENUM_APPLIED_PRICE InpSource      = PRICE_CLOSE; // Source
input bool               InpDetrend     = true;        // Detrend data
input int                InpFastLength  = 1;           // Fast EMA length (fastLength)
input int                InpDetrendLen  = 20;          // Detrend EMA length (domcycle)
input int                InpZigPeriod   = 20;          // ZigZag period (zigperiod)
input int                InpFallback    = 20;          // domcycle used until avdomcycle exists
input int                InpMinCycle    = 4;           // Minimum domcycle
input int                InpMaxCycle    = 200;         // Maximum domcycle
input bool               half_cycle     = false;        // Use half of the domcycle
input bool               quarter_cycle     = false;        // Use half of the domcycle
input int                upper_         = 70;          // RSI upper level
input int                lower_         = 30;          // RSI lower level

//--- CCV (cumulative volume delta with cyclic bands) ------------------
input group "CCV confirmation (cumulative volume delta + cyclic bands)"
input bool                InpCcvOn       = true;         // Require CCV confirmation together with CRSI (arrows, highlights, boxes, alerts)
input ENUM_CCV_MODE       InpCcvMode     = CCV_EXTREMUM; // CCV rule
input ENUM_APPLIED_VOLUME InpCcvVolume   = VOLUME_TICK;  // CCV volume type
input double              InpCcvLevel    = 10.0;         // CCV band level (percent)
input int                 InpCcvMinMem   = 2;            // CCV minimum lookback (bars)

//--- Alerts ---------------------------------------------------------
//--- FLD --------------------------------------------------------------
input group "FLD - Future Line of Demarcation (shifted by the dominant cycle)"
input bool               InpFldOn         = true;           // Draw the FLD lines
input int                InpFldMAPeriod   = 1;              // MA period (1 = price itself)
input ENUM_MA_METHOD     InpFldMAMethod   = MODE_SMA;       // MA method
input ENUM_APPLIED_PRICE InpFldMAPrice    = PRICE_MEDIAN;   // MA price
input ENUM_FLD_MODE      InpFldMode       = FLD_CURRENT;    // Shift mode
input double             InpFldMult1      = 4.0;            // Line 1: cycle multiplier
input double             InpFldMult2      = 1.0;            // Line 2: cycle multiplier
input double             InpFldMult3      = 2.0;            // Line 3: cycle multiplier
input color              InpFldColor1     = clrDodgerBlue;  // Line 1 color
input color              InpFldColor2     = clrOrange;      // Line 2 color
input color              InpFldColor3     = clrMagenta;     // Line 3 color
input int                InpFldWidth      = 2;              // Line width
input bool               InpFldChartShift = true;           // Turn on chart shift (show the future area)
input bool               InpFldTouchOn    = true;           // Mark where a FLD peak / trough touches a Gann line
input double             InpFldTolMult    = 0.5;           // Touch tolerance = this x average candle range (last 20 candles)
input int                InpFldPivotBars  = 3;              // Bars on each side that define a peak / trough
input bool               InpFldTroughs    = true;           // Also mark troughs (false = peaks only)
input int                InpFldScanBars   = 500;            // How many bars back are scanned for touches
input color              InpFldHitColor   = clrGold;        // Touch marker colour
input bool               InpFldSigHl      = true;           // Highlight touches that are near a CRSI(+CCV) confirmed buy / sell signal
input int                InpFldSigBars    = 3;              // "Near" = within this many bars of the signal candle
input bool               InpFldSigMatch   = false;          // Direction must match (trough near a BUY, peak near a SELL)
input color              InpFldSigBuyCol  = clrLime;        // Touch near a BUY signal
input color              InpFldSigSellCol = clrRed;         // Touch near a SELL signal
input bool               InpFldOnlyNear   = false;          // Show ONLY the touches near a signal (hide the others)
input int                InpFldToggleKey  = 70;             // Key that switches the "only near signals" filter on/off while running (70 = F, 0 = none)
input int                InpFldHitWidth   = 3;              // Touch marker size (1-5)

input group "Alerts (fire when a candle closes and activated a line)"
input bool     InpAlertRes    = true;                 // Alert on resistance activation
input bool     InpAlertSup    = false;                // Alert on support activation
input bool     InpAlertRsi    = true;                 // Alert when the test was confirmed by CRSI near a bound
input bool     InpPopup       = true;                 // Popup alert
input bool     InpPush        = false;                // Push notification to phone
input bool     InpEmail       = false;                // Send e-mail

//--- Geometry ratios (taken from the picture) -----------------------
double g_top[5]    = {0.125, 0.2, 0.25, 1.0 / 3.0, 0.5};
double g_right[5]  = {0.5, 1.0 / 3.0, 0.25, 0.2, 0.125};
double g_radii[10] = {0.20, 0.28, 0.30, 0.40, 0.445, 0.60, 0.63, 0.80, 0.825, 1.00};

string PFX      = "GannSq1_";
string INFO_OBJ = "GannSqInfo_label";
string ARR_PFX  = "GannSqArr_";
string DEG_PFX  = "GannDeg_";
string BOX_PFX  = "GannBox_";
string FLD_PFX  = "GannFld_";

//--- One drawn line / arc. Coordinates are (bars from anchor, price). ---
struct SItem
  {
   int    shape;                 // 0 diagonal, 1 steep fan, 2 shallow fan, 3 arc, 4 horizontal, 5 vertical
   double p;                     // ratio / radius
   double ox, oy, cw, ch;        // cell origin and size
   double xa, ya, xb, yb;        // end points (lines only)
   bool   isArc;
   bool   smart;                 // can be tested against candles
   color  baseCol;
   int    baseW;
   int    state;                 // 1 = support, 2 = resistance, 4 = resistance + CRSI near HighBound, 8 = support + CRSI near LowBound
   string name;
  };

SItem    g_items[];
int      g_n = 0;
MqlRates g_rates[];
int      g_sA = -1;              // shift (bars back) of the anchor candle
double   g_W = 0, g_y0 = 0, g_y1 = 0;
datetime g_lastBar = 0;
bool     g_built = false;
int      g_total = 0;            // rates_total of the last OnCalculate

//--- FLD
double Fld1[], Fld2[], Fld3[];       // plotted lines
double Ma[];                         // moving average of the chosen price
int    g_fldHandle = INVALID_HANDLE;
int    g_fldShift[3] = {0, 0, 0};    // current shift of each line, in bars
datetime g_fldScanBar = 0;            // candle on which the touch scan last ran
uchar    g_sigMark[];                 // per candle (chronological): 1 = confirmed BUY signal, 2 = confirmed SELL signal
bool     g_fldFilter = false;         // "only touches near a signal" filter (starts from InpFldOnlyNear, F key toggles it)

//--- daily range levels
double   MidHiBuf[], MidLowBuf[], WeakHiBuf[], WeakLowBuf[], ULHiBuf[], ULLowBuf[];
datetime g_anchorDay    = 0;     // day (00:00) for which the level anchor is set
double   g_anchorOpen   = 0.0;   // open of the anchor candle
datetime g_lastPrintDay = 0;     // debug: last day printed
long     g_lastKey      = 0;     // debug: last (day, source) printed by PairPrices
string   g_srcText      = "";    // description of the pair currently used by the square
string   g_tag          = "";    // instance name shown in alerts / short name (empty = automatic id)
bool     g_degDone[];            // per replica column: degree levels already drawn

//--- one drawn degree line (for candle tests / highlighting)
struct SDeg
  {
   int    col;                   // replica column
   int    k;                     // 0 MidHi, 1 MidLow, 2 WeakHi, 3 WeakLow, 4 ULHi, 5 ULLow
   double ta, tb;                // column start / end, bars from the anchor
   double price;
   int    state;                 // 4 = resistance + CRSI near HighBound, 8 = support + CRSI near LowBound
   color  baseCol;
   string name;
  };
SDeg     g_deg[];
int      g_degN = 0;

//+------------------------------------------------------------------+
//| CRSI engine (same logic as CyclicParabolicRSI_AutoCycle)         |
//+------------------------------------------------------------------+
#define MAX_ARRAY_SIZE 15

double Src[], EmaF[], EmaS[], Ppo[], Avd[], Crsi[], HiBand[], LoBand[];   // indexed chronologically (0 = oldest)
double CvdAbs[], CcvO[], CcvUp[], CcvDn[], ExtVal[], ExtDir[], ExtKind[];                               // CCV: |rolling delta| (= candle close), candle open, bands

struct Tracker
  {
   bool   has;
   double prev;
  };

struct State
  {
   double  zz[];
   double  zzl[];
   int     dir1;
   bool    hasPrevDir;
   int     lastPivot;
   int     lastPivotDistance;
   Tracker trVal, trPoint, trVal1, trPoint1;
   double  avdomcycle;
  };

State gS;
int   gCommittedTo = -1;

void Unshift(double &a[], double v)
  {
   int n = ArraySize(a);
   ArrayResize(a, n + 1);
   for(int i = n; i > 0; i--) a[i] = a[i - 1];
   a[0] = v;
  }

void Shift(double &a[])
  {
   int n = ArraySize(a);
   if(n == 0) return;
   for(int i = 0; i < n - 1; i++) a[i] = a[i + 1];
   ArrayResize(a, n - 1);
  }

void Pop(double &a[])
  {
   int n = ArraySize(a);
   if(n > 0) ArrayResize(a, n - 1);
  }

double Median(double &a[])
  {
   int n = ArraySize(a);
   if(n == 0) return 0.0;
   double t[];
   ArrayCopy(t, a);
   ArraySort(t);
   if(n % 2 == 1) return t[n / 2];
   return (t[n / 2 - 1] + t[n / 2]) / 2.0;
  }

// Pine ta.change emulation; returns true when the result is "na"
bool Change(Tracker &tr, double x, double &out)
  {
   bool isNa = !tr.has;
   out = isNa ? 0.0 : x - tr.prev;
   tr.prev = x;
   tr.has  = true;
   return isNa;
  }

void ResetState(State &s)
  {
   ArrayFree(s.zz);
   ArrayFree(s.zzl);
   s.dir1 = 0;
   s.hasPrevDir = false;
   s.lastPivot = 0;
   s.lastPivotDistance = 0;
   s.trVal.has = false;    s.trVal.prev = 0;
   s.trPoint.has = false;  s.trPoint.prev = 0;
   s.trVal1.has = false;   s.trVal1.prev = 0;
   s.trPoint1.has = false; s.trPoint1.prev = 0;
   s.avdomcycle = 0.0;
  }

void AddToZigzag(double &a[], double value, int bindex)
  {
   Unshift(a, (double)bindex);
   Unshift(a, value);
   if(ArraySize(a) > MAX_ARRAY_SIZE)
     {
      Pop(a);
      Pop(a);
     }
  }

void UpdateZigzag(double &a[], double value, int bindex, int dir)
  {
   if(ArraySize(a) == 0)
      AddToZigzag(a, value, bindex);
   else if((dir == 1 && value > a[0]) || (dir == -1 && value < a[0]))
     {
      a[0] = value;
      a[1] = (double)bindex;
     }
  }

double PriceOf(int k, const double &o[], const double &h[], const double &l[], const double &c[])
  {
   switch(InpSource)
     {
      case PRICE_OPEN:     return o[k];
      case PRICE_HIGH:     return h[k];
      case PRICE_LOW:      return l[k];
      case PRICE_MEDIAN:   return (h[k] + l[k]) / 2.0;
      case PRICE_TYPICAL:  return (h[k] + l[k] + c[k]) / 3.0;
      case PRICE_WEIGHTED: return (h[k] + l[k] + 2.0 * c[k]) / 4.0;
     }
   return c[k];
  }

// Pine ta.ema: na until 'len' bars, SMA seed, then recursive
void CalcEma(double &e[], int i, int len)
  {
   if(i < len - 1) { e[i] = EMPTY_VALUE; return; }
   if(i == len - 1)
     {
      double s = 0.0;
      for(int k = 0; k < len; k++) s += Src[k];
      e[i] = s / len;
      return;
     }
   double a = 2.0 / (len + 1.0);
   e[i] = a * Src[i] + (1.0 - a) * e[i - 1];
  }

void Step(State &s, int i)
  {
   double p = Ppo[i];
   bool isH = false, isL = false;
   if(p != EMPTY_VALUE && i >= InpZigPeriod - 1)
     {
      bool ok = true;
      isH = true; isL = true;
      for(int k = i - InpZigPeriod + 1; k < i; k++)
        {
         double q = Ppo[k];
         if(q == EMPTY_VALUE) { ok = false; break; }
         if(q > p) isH = false;
         if(q < p) isL = false;
        }
      if(!ok) { isH = false; isL = false; }
     }

   bool bH = isH && p != 0.0;
   bool bL = isL && p != 0.0;

   int  iff1   = (bL && !isH) ? -1 : s.dir1;
   int  newDir = (bH && !isL) ? 1 : iff1;
   bool dirChanged = s.hasPrevDir && newDir != s.dir1;
   s.dir1 = newDir;
   s.hasPrevDir = true;

   if(bH || bL)
     {
      bool haveVal = (s.dir1 == 1) ? isH : isL;
      if(haveVal)
        {
         if(dirChanged) AddToZigzag(s.zz, p, i);
         else           UpdateZigzag(s.zz, p, i, s.dir1);
        }
     }

   if(ArraySize(s.zz) >= 6)
     {
      double val   = s.zz[0];
      int    point = (int)MathRound(s.zz[1]);

      double ch;
      bool cond = !Change(s.trVal, val, ch) && ch != 0.0;
      if(!cond)
         cond = !Change(s.trPoint, (double)point, ch) && ch != 0.0;

      if(cond)
        {
         double val1   = s.zz[2];
         int    point1 = (int)MathRound(s.zz[3]);

         s.lastPivotDistance = point - s.lastPivot;
         s.lastPivot = point1;

         double c1;
         bool inner = !Change(s.trVal1, val1, c1) && c1 == 0.0;
         if(inner)
           {
            double c2;
            inner = !Change(s.trPoint1, (double)point1, c2) && c2 == 0.0;
           }

         if(inner)
           {
            if(ArraySize(s.zzl) > 0) Shift(s.zzl);
           }
         else if(ArraySize(s.zzl) > 0)
            s.lastPivotDistance = point - s.lastPivot;

         Unshift(s.zzl, (double)s.lastPivotDistance);
        }
     }

   if(ArraySize(s.zzl) > MAX_ARRAY_SIZE) Pop(s.zzl);

   s.avdomcycle = 0.0;
   int n = ArraySize(s.zzl);
   if(n > 3)
     {
      double cycles[];
      ArrayResize(cycles, n - 2);
      for(int k = 1; k <= n - 2; k++) cycles[k - 1] = s.zzl[k] + s.zzl[k + 1];
      s.avdomcycle = Median(cycles);
     }
  }

//--- avdomcycle -> integer domcycle used by CRSI (floor, clamped)
int DomCycle(double avd)
  {
   int d = (avd > 0.0) ? (int)MathFloor(avd) : InpFallback;
   d = MathMax(d, MathMax(2, InpMinCycle));
   d = MathMin(d, MathMax(InpMinCycle, InpMaxCycle));
   return d;
  }

// CRSI + cyclic bands for one closed bar
void CrsiBar(const int i, const double &cl[])
  {
   if(i == 0)
     {
      Crsi[0] = 50.0; HiBand[0] = 50.0; LoBand[0] = 50.0;
      return;
     }

   const double vibration = 10.0;
   const double torque    = 2.0 / (vibration + 1.0);
   const int    lag       = (int)((vibration - 1.0) / 2.0);

   int dc = DomCycle(Avd[i]);
   if(half_cycle)
      dc = DomCycle(Avd[i]) / 2;
   if(quarter_cycle)
      dc = DomCycle(Avd[i]) / 4;
   int cyclelen = MathMax(1, dc / 2);
   int memory   = dc * 2;

   double up = 0.0, down = 0.0;
   for(int j = 0; j < cyclelen; j++)
     {
      int idx = i - j - 1;
      if(idx < 0) break;
      double change = cl[i - j] - cl[idx];
      if(change > 0) up += change;
      else           down -= change;
     }
   double rsi_val = (down == 0) ? 100.0 : (up == 0) ? 0.0 : 100.0 - 100.0 / (1.0 + up / down);

   int idxLag = MathMax(0, i - lag);
   Crsi[i] = torque * (2.0 * rsi_val - Crsi[idxLag]) + (1.0 - torque) * Crsi[i - 1];

   double lmax = -1e6, lmin = 1e6;
   for(int j = 0; j < memory; j++)
     {
      int idx = i - j;
      if(idx < 0) break;
      if(Crsi[idx] > lmax) lmax = Crsi[idx];
      if(Crsi[idx] < lmin) lmin = Crsi[idx];
     }
   HiBand[i] = lmax;
   LoBand[i] = lmin;
  }


//+------------------------------------------------------------------+
//| CCV: rolling cumulative volume delta with cyclic bands           |
//| (port of Volume_Cyclic_Bands, closed bars only)                  |
//+------------------------------------------------------------------+
int CcvMemory(const double avd)
  {
   int m = (avd > 0.0) ? (int)MathFloor(avd) : InpDetrendLen;
   return MathMax(MathMax(1, InpCcvMinMem), m);
  }

void CcvBands(const int i, const int memory, double &db, double &ub)
  {
   double t[];
   ArrayResize(t, memory);
   for(int k = 0; k < memory; k++)
      t[k] = CvdAbs[i - k];
   ArraySort(t);                           // ascending

   double lmin  = t[0];
   double lmax  = t[memory - 1];
   double mstep = (lmax - lmin) / 100.0;
   double aperc = InpCcvLevel / 100.0;

   db = 0.0;
   int below = 0;
   for(int q = 0; q <= 100; q++)
     {
      double test = lmin + mstep * q;
      while(below < memory && t[below] < test) below++;
      if((double)below / memory >= aperc) { db = test; break; }
     }

   ub = 0.0;
   int first = memory;
   for(int q = 0; q <= 100; q++)
     {
      double test = lmax - mstep * q;
      while(first > 0 && t[first - 1] >= test) first--;
      if((double)(memory - first) / memory >= aperc) { ub = test; break; }
     }
  }

void CcvBar(const int i, const double &op[], const double &cl[], const long &tv[], const long &rv[])
  {
   CvdAbs[i] = EMPTY_VALUE;
   CcvO[i]   = EMPTY_VALUE;
   CcvUp[i]  = EMPTY_VALUE;
   CcvDn[i]  = EMPTY_VALUE;
   // latest extremum state carries over from the previous bar
   ExtVal[i]  = (i > 0) ? ExtVal[i - 1]  : EMPTY_VALUE;   // CCV value of the latest band break
   ExtDir[i]  = (i > 0) ? ExtDir[i - 1]  : 0.0;           // +1 bullish candle, -1 bearish candle, 0 flat
   ExtKind[i] = (i > 0) ? ExtKind[i - 1] : 0.0;           // +1 above the high band, -1 below the low band

   int memory = CcvMemory(Avd[i]);
   if(i < memory - 1)
      return;

   double sum = 0.0;
   for(int k = i - memory + 1; k <= i; k++)
     {
      double v = (double)(InpCcvVolume == VOLUME_REAL ? rv[k] : tv[k]);
      if(cl[k] > op[k])      sum += v;
      else if(cl[k] < op[k]) sum -= v;
     }
   CvdAbs[i] = MathAbs(sum);
   CcvO[i]   = (i > 0 && CvdAbs[i - 1] != EMPTY_VALUE) ? CvdAbs[i - 1] : CvdAbs[i];

   for(int k = i - memory + 1; k <= i; k++)
      if(CvdAbs[k] == EMPTY_VALUE)
         return;                           // bands need a full window of valid values
   double db, ub;
   CcvBands(i, memory, db, ub);
   CcvDn[i] = db;
   CcvUp[i] = ub;

   // extremum: CCV closed beyond a band -> remember its value and whether the candle was bullish or bearish
   bool above = (CvdAbs[i] > ub);
   bool below = (CvdAbs[i] < db);
   if(above || below)
     {
      ExtVal[i]  = CvdAbs[i];
      ExtDir[i]  = (CvdAbs[i] > CcvO[i]) ? 1.0 : (CvdAbs[i] < CcvO[i]) ? -1.0 : 0.0;
      ExtKind[i] = above ? 1.0 : -1.0;
     }
  }

// CCV confirmation for the closed candle at shift s.
// support (buy):      bearish CCV candle closing over the high band  OR  bullish CCV candle closing under the low band
// resistance (sell):  bullish CCV candle closing over the high band  OR  bearish CCV candle closing under the low band
bool CcvOk(const int s, const bool support)
  {
   if(!InpCcvOn)
      return(true);
   int idx = g_total - 1 - s;
   if(idx < 1 || idx > g_total - 2)
      return(false);
   if(InpCcvMode == CCV_EXTREMUM)
     {
      // compare the signal candle with the latest extremum that happened BEFORE it
      if(idx < 2 || CvdAbs[idx] == EMPTY_VALUE || CcvO[idx] == EMPTY_VALUE || ExtVal[idx - 1] == EMPTY_VALUE)
         return(false);
      double v  = CvdAbs[idx];
      double ex = ExtVal[idx - 1];
      bool up   = (v > ex);                          // rising  vs the extremum
      bool down = (v < ex);                          // declining vs the extremum
      bool bl   = (v > CcvO[idx]);
      bool br   = (v < CcvO[idx]);
      if(support)                                    // buy:  A rising bullish  |  B declining bearish
         return((up && bl) || (down && br));
      return((up && br) || (down && bl));            // sell: A rising bearish  |  B declining bullish
     }
   if(CvdAbs[idx] == EMPTY_VALUE || CcvO[idx] == EMPTY_VALUE || CcvUp[idx] == EMPTY_VALUE || CcvDn[idx] == EMPTY_VALUE)
      return(false);
   double c = CvdAbs[idx];
   bool bull = (c > CcvO[idx]);
   bool bear = (c < CcvO[idx]);
   if(support)
      return((bear && c < CcvUp[idx]) || (bull && c < CcvDn[idx]));
   return((bull && c < CcvUp[idx]) || (bear && c < CcvDn[idx]));
  }

// is CRSI near HighBound (res = true) / LowBound (res = false) on the closed candle at shift s ?
bool RsiNear(const int s, const bool res)
  {
   int idx = g_total - 1 - s;
   if(idx < 1 || idx > g_total - 2)
      return(false);
   if(!CcvOk(s, !res))                  // CCV must confirm as well (res = sell, !res = buy)
      return(false);
   double c = Crsi[idx];
   if(res)
     {
      double hb = (InpBoundMode == BOUND_BANDS) ? HiBand[idx] : (double)upper_;
      return(c >= hb - InpNearDist);
     }
   double lb = (InpBoundMode == BOUND_BANDS) ? LoBand[idx] : (double)lower_;
   return(c <= lb + InpNearDist);
  }

//+------------------------------------------------------------------+
//| Helper rectangle (kept from the original, currently unused)      |
//+------------------------------------------------------------------+
void DrawRetestRectangle(const int s, const double lvl, const int retestType)
  {
   string name = "RetestBox_" + TimeToString(g_rates[s].time, TIME_DATE | TIME_MINUTES);
   if(ObjectFind(0, name) >= 0)
      return;

   datetime time1 = g_rates[s].time;
   datetime time2 = (s > 0) ? g_rates[s - 1].time : time1 + PeriodSeconds() * 240;
   double price1 = g_rates[s].high;
   double price2 = g_rates[s].low;

   ObjectCreate(0, name, OBJ_RECTANGLE, 0, time1, price1, time2, price2);
   color rectColor = (retestType & 1) ? clrDodgerBlue : clrCrimson;
   ObjectSetInteger(0, name, OBJPROP_COLOR, rectColor);
   ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DASH);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
   ObjectSetInteger(0, name, OBJPROP_FILL, true);
  }

bool GetLinePrice(string name, double &price)
  {
   if(ObjectFind(0, name) < 0)
     {
      Print("Object not found: ", name);
      return false;
     }
   return ObjectGetDouble(0, name, OBJPROP_PRICE, 0, price);
  }

bool UpdateHoZones(string line1, string line2)
  {
   double p1, p2;
   if(!GetLinePrice(line1, p1) || !GetLinePrice(line2, p2))
      return false;

   double upper    = MathMax(p1, p2);
   double lower    = MathMin(p1, p2);
   double distance = upper - lower;
   if(distance <= 0) return false;

   double zone  = distance / InpEnclosingBarFraction;
   double price = SymbolInfoDouble(_Symbol, SYMBOL_BID);

   return (price <= lower + zone) || (price >= upper - zone);
  }

bool GetLineTime(string name, long &t)
  {
   if(ObjectFind(0, name) < 0)
     {
      Print("Object not found: ", name);
      return false;
     }
   return ObjectGetInteger(0, name, OBJPROP_TIME, 0, t);
  }

bool UpdateTimeZones(string line1, string line2)
  {
   long t1, t2;
   if(!GetLineTime(line1, t1) || !GetLineTime(line2, t2))
      return false;

   long earlier  = MathMin(t1, t2);
   long later    = MathMax(t1, t2);
   long distance = later - earlier;          // in seconds
   if(distance <= 0) return false;

   double zone = (double)distance / InpEnclosingBarFraction;
   long now = (long)iTime(_Symbol, _Period, 0);

   return (now <= earlier + zone) || (now >= later - zone);
  }

//+------------------------------------------------------------------+
//| helpers                                                          |
//+------------------------------------------------------------------+
bool CandleOK(const ENUM_CF f, const double o, const double c)
  {
   if(f == CF_ANY)
      return(true);
   if(f == CF_BEARISH)
      return(c < o);
   return(c > o);
  }

// candle type filter on the candle at shift s: Open/Close by default, High/Low when useHighLow is set
bool CandleOKAt(const ENUM_CF f, const int s)
  {
   if(useHighLow)
      return(CandleOK(f, g_rates[s].high, g_rates[s].low));
   return(CandleOK(f, g_rates[s].open, g_rates[s].close));
  }

// position of a line inside a unit cell at horizontal fraction u; false if the line does not reach u
bool LevelAt(const int shape, const double p, const double u, double &f)
  {
   switch(shape)
     {
      case 0:
         f = u;
         return(true);
      case 1:
         if(u > p)
            return(false);
         f = u / p;
         return(true);
      case 2:
         f = u * p;
         return(true);
      case 3:
         if(u > p)
            return(false);
         f = MathSqrt(p * p - u * u);
         return(true);
      default:
         f = p;
         return(true);
     }
  }

// first candle at or after time t
int FirstBarAtOrAfter(const datetime t)
  {
   int s = iBarShift(_Symbol, _Period, t, false);
   if(s < 0)
      return(-1);
   if(s > 0 && iTime(_Symbol, _Period, s) < t)
      s--;
   return(s);
  }

// time of a (possibly fractional / negative) bar shift
datetime ShiftToTime(const double s)
  {
   int      ps = PeriodSeconds();
   datetime t0 = iTime(_Symbol, _Period, 0);
   if(s <= 0.0)
      return(t0 + (datetime)MathRound(-s * ps));
   int      lo = (int)MathFloor(s);
   double   fr = s - lo;
   datetime tl = iTime(_Symbol, _Period, lo);
   if(fr <= 0.0)
      return(tl);
   datetime th = iTime(_Symbol, _Period, lo + 1);
   if(th == 0)
      return(tl - (datetime)MathRound(fr * ps));
   return(tl - (datetime)MathRound(fr * (double)(tl - th)));
  }

datetime RelTime(const double t)   // t = bars from anchor
  {
   return(ShiftToTime((double)g_sA - t));
  }

// one rectangle of the R:R box
void MakeBoxRect(const string nm, const datetime t1, const double p1, const datetime t2, const double p2,
                 const color clr, const string tip)
  {
   if(!ObjectCreate(0, nm, OBJ_RECTANGLE, 0, t1, p1, t2, p2))
      return;
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, nm, OBJPROP_FILL, true);
   ObjectSetInteger(0, nm, OBJPROP_BACK, true);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
   ObjectSetString(0, nm, OBJPROP_TOOLTIP, tip);
  }

// R:R box for the signal candle at shift s. Entry = candle close, stop = InpBoxStopFrac x candle range,
// take profit = InpBoxTpMult x candle range. Bull (support) = buy box, bear (resistance) = sell box.
// The box starts on the next candle and is InpBoxBars candles wide.
void MarkBox(const int s, const bool support)
  {
   if(!InpBoxOn || s < 1 || s >= ArraySize(g_rates))
      return;
   double rng = g_rates[s].high - g_rates[s].low;
   if(rng <= 0.0)
      return;
   string key = BOX_PFX + (support ? "B_" : "S_") + IntegerToString((long)g_rates[s].time);
   if(ObjectFind(0, key + "_tp") >= 0)
      return;                                           // already drawn for this candle

   double entry = g_rates[s].close;
   double slD   = rng * InpBoxStopFrac;
   double tpD   = rng * InpBoxTpMult;
   double sl    = support ? entry - slD : entry + slD;
   double tp    = support ? entry + tpD : entry - tpD;
   datetime t1  = ShiftToTime((double)(s - 1));
   datetime t2  = ShiftToTime((double)(s - 1 - MathMax(1, InpBoxBars)));

   string dir  = support ? "BUY" : "SELL";
   string info = dir + "  entry " + DoubleToString(entry, _Digits) + "  SL " + DoubleToString(sl, _Digits) +
                 "  TP " + DoubleToString(tp, _Digits);
   MakeBoxRect(key + "_tp", t1, entry, t2, tp, InpBoxRewardColor, info);
   MakeBoxRect(key + "_sl", t1, entry, t2, sl, InpBoxRiskColor, info);

   string nm = key + "_txt";
   if(ObjectCreate(0, nm, OBJ_TEXT, 0, t1, entry))
     {
      double rr = (slD > 0.0) ? tpD / slD : 0.0;
      ObjectSetString(0, nm, OBJPROP_TEXT, dir + "  R:R " + DoubleToString(rr, 1));
      ObjectSetInteger(0, nm, OBJPROP_COLOR, clrWhite);
      ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 8);
      ObjectSetInteger(0, nm, OBJPROP_ANCHOR, ANCHOR_LEFT_LOWER);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
      ObjectSetString(0, nm, OBJPROP_TOOLTIP, info);
     }
  }

// arrow on the candle at shift s where a CRSI-confirmed test happened
// support (CRSI near LowBound): up arrow under the candle; resistance (CRSI near HighBound): down arrow above it
void MarkArrow(const int s, const bool support, const string what = "Gann")
  {
   int sigIdx = g_total - 1 - s;        // remember the signal candle (used by the FLD touch highlight)
   if(sigIdx >= 0 && sigIdx < ArraySize(g_sigMark))
      g_sigMark[sigIdx] |= (uchar)(support ? 1 : 2);
   MarkBox(s, support);                 // R:R box at the same signal (independent of the arrow switch)
   if(!InpArrowOn)
      return;
   datetime t  = g_rates[s].time;
   string   nm = ARR_PFX + (support ? "S_" : "R_") + IntegerToString((long)t);
   if(ObjectFind(0, nm) >= 0)
      return;
   double price = support ? g_rates[s].low : g_rates[s].high;
   if(!ObjectCreate(0, nm, OBJ_ARROW, 0, t, price))
      return;
   ObjectSetInteger(0, nm, OBJPROP_ARROWCODE, support ? 233 : 234);
   ObjectSetInteger(0, nm, OBJPROP_ANCHOR, support ? ANCHOR_TOP : ANCHOR_BOTTOM);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, support ? InpRsiSupColor : InpRsiResColor);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, MathMax(1, MathMin(5, InpArrowWidth)));
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, nm, OBJPROP_BACK, false);
   ObjectSetString(0, nm, OBJPROP_TOOLTIP, what + (support ? " support tested, CRSI near LowBound"
                                                           : " resistance tested, CRSI near HighBound"));
  }

//+------------------------------------------------------------------+
//| smart-line tests                                                 |
//+------------------------------------------------------------------+
// test candle at bars-from-anchor t against one item.
// returns bit mask: 1 = support, 2 = resistance, 4 = resistance + CRSI near HighBound, 8 = support + CRSI near LowBound
int TestItemBar(const SItem &it, const int t)
  {
   int s = g_sA - t;
   if(s < 1)                       // closed candles only
      return(0);
   double u = (t - it.ox) / it.cw;
   if(u < 0.0 || u > 1.0)
      return(0);
   double f;
   if(!LevelAt(it.shape, it.p, u, f))
      return(0);
   double lvl = it.oy + it.ch * f;
   int r = 0;
   if(InpSupOn && g_rates[s].low < lvl && g_rates[s].close > lvl &&
      CandleOKAt(InpSupFilter, s))
      r |= 1;
   if(InpResOn && g_rates[s].high > lvl && g_rates[s].close < lvl &&
      CandleOKAt(InpResFilter, s))
      r |= 2;

   // bias filter: bull keeps only support tests, bear keeps only resistance tests
   if(InpBiasOn)
     {
      if(InpBiasBull) r &= ~2;
      else            r &= ~1;
     }

   // CRSI confirmation: resistance test near HighBound, support test near LowBound
   if(InpRsiOn)
     {
      if((r & 1) != 0 && RsiNear(s, false)) { r |= 8; MarkArrow(s, true); }
      if((r & 2) != 0 && RsiNear(s, true))  { r |= 4; MarkArrow(s, false); }
      if(InpRsiOnly)
        {
         if((r & 8) == 0) r &= ~1;
         if((r & 4) == 0) r &= ~2;
        }
     }
   return(r);
  }

int ScanItem(const SItem &it)
  {
   if(!InpSmart || !it.smart)
      return(0);
   int tS = (int)MathMax(0.0, MathCeil(it.ox));
   int tE = (int)MathMin(MathFloor(it.ox + it.cw), (double)(g_sA - 1));
   int st = 0;
   for(int t = tS; t <= tE; t++)
     {
      st |= TestItemBar(it, t);
      if(st == 15)
         break;
     }
   return(st);
  }

//+------------------------------------------------------------------+
//| drawing                                                          |
//+------------------------------------------------------------------+
color StateColor(const SItem &it)
  {
   bool rS = ((it.state & 8) != 0);
   bool rR = ((it.state & 4) != 0);
   if(rS && rR)
      return(InpRsiBothColor);
   if(rR)
      return(InpRsiResColor);
   if(rS)
      return(InpRsiSupColor);
   int b = it.state & 3;
   if(b == 3)
      return(InpBothColor);
   if(b == 1)
      return(InpSupColor);
   if(b == 2)
      return(InpResColor);
   return(it.baseCol);
  }

int StateWidth(const SItem &it)
  {
   if(it.state == 0)
      return(it.baseW);
   if((it.state & 12) != 0)
      return(InpRsiHlWidth);
   return(InpHlWidth);
  }

void MakeTrend(const string nm, const double ta, const double pa, const double tb, const double pb,
               const color col, const int w)
  {
   datetime t1 = RelTime(ta);
   datetime t2 = RelTime(tb);
   if(ObjectFind(0, nm) < 0)
      ObjectCreate(0, nm, OBJ_TREND, 0, t1, pa, t2, pb);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, col);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, w);
   ObjectSetInteger(0, nm, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, nm, OBJPROP_RAY_LEFT, false);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, nm, OBJPROP_BACK, false);
  }

void DrawItem(const int i)
  {
   color c = StateColor(g_items[i]);
   int   w = StateWidth(g_items[i]);
   if(!g_items[i].isArc)
     {
      MakeTrend(g_items[i].name, g_items[i].xa, g_items[i].ya, g_items[i].xb, g_items[i].yb, c, w);
      return;
     }
   int    seg = MathMax(4, InpArcSegments);
   double pi2 = M_PI / 2.0;
   for(int k = 0; k < seg; k++)
     {
      double a1 = pi2 * k / seg;
      double a2 = pi2 * (k + 1) / seg;
      double x1 = g_items[i].ox + g_items[i].cw * g_items[i].p * MathCos(a1);
      double y1 = g_items[i].oy + g_items[i].ch * g_items[i].p * MathSin(a1);
      double x2 = g_items[i].ox + g_items[i].cw * g_items[i].p * MathCos(a2);
      double y2 = g_items[i].oy + g_items[i].ch * g_items[i].p * MathSin(a2);
      MakeTrend(g_items[i].name + "_" + IntegerToString(k), x1, y1, x2, y2, c, w);
     }
  }

void StyleItem(const int i)
  {
   color c = StateColor(g_items[i]);
   int   w = StateWidth(g_items[i]);
   if(!g_items[i].isArc)
     {
      ObjectSetInteger(0, g_items[i].name, OBJPROP_COLOR, c);
      ObjectSetInteger(0, g_items[i].name, OBJPROP_WIDTH, w);
      return;
     }
   int seg = MathMax(4, InpArcSegments);
   for(int k = 0; k < seg; k++)
     {
      string nm = g_items[i].name + "_" + IntegerToString(k);
      ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
      ObjectSetInteger(0, nm, OBJPROP_WIDTH, w);
     }
  }

//+------------------------------------------------------------------+
//| item construction                                                |
//+------------------------------------------------------------------+
string AddItem(const int shape, const double p, const double ox, const double oy, const double cw, const double ch,
               const double xa, const double ya, const double xb, const double yb,
               const bool isArc, const bool smart, const color col, const int w)
  {
   ArrayResize(g_items, g_n + 1);
   g_items[g_n].shape   = shape;
   g_items[g_n].p       = p;
   g_items[g_n].ox      = ox;
   g_items[g_n].oy      = oy;
   g_items[g_n].cw      = cw;
   g_items[g_n].ch      = ch;
   g_items[g_n].xa      = xa;
   g_items[g_n].ya      = ya;
   g_items[g_n].xb      = xb;
   g_items[g_n].yb      = yb;
   g_items[g_n].isArc   = isArc;
   g_items[g_n].smart   = smart;
   g_items[g_n].baseCol = col;
   g_items[g_n].baseW   = w;
   g_items[g_n].state   = 0;
   g_items[g_n].name    = PFX + IntegerToString(g_n);
   g_n++;

   return PFX + IntegerToString(g_n);
  }

// diagonal + fan lines + arcs of one cell
void AddCell(const double ox, const double oy, const double cw, const double ch,
             const color lineCol, const color arcCol, const int w)
  {
   AddItem(0, 0.0, ox, oy, cw, ch, ox, oy, ox + cw, oy + ch, false, true, lineCol, w);
   for(int i = 0; i < 5; i++)
      AddItem(1, g_top[i], ox, oy, cw, ch, ox, oy, ox + cw * g_top[i], oy + ch, false, true, lineCol, w);
   for(int i = 0; i < 5; i++)
      AddItem(2, g_right[i], ox, oy, cw, ch, ox, oy, ox + cw, oy + ch * g_right[i], false, true, lineCol, w);
   for(int i = 0; i < 10; i++)
      AddItem(3, g_radii[i], ox, oy, cw, ch, 0, 0, 0, 0, true, true, arcCol, w);
  }

void BuildItems()
  {
   g_n = 0;
   ArrayResize(g_items, 0);
   double W = g_W, H = g_y1 - g_y0;

   // border: horizontal edges are real price levels, vertical edges are only drawn
   AddItem(4, 0.0, 0, g_y0, W, H, 0, g_y0, W, g_y0, false, true,  InpBorderColor, InpLineWidth);
   AddItem(4, 1.0, 0, g_y0, W, H, 0, g_y1, W, g_y1, false, true,  InpBorderColor, InpLineWidth);
   AddItem(5, 0.0, 0, g_y0, W, H, 0, g_y0, 0, g_y1, false, false, InpBorderColor, InpLineWidth);
   AddItem(5, 0.0, 0, g_y0, W, H, W, g_y0, W, g_y1, false, false, InpBorderColor, InpLineWidth);

   // main square
   AddCell(0, g_y0, W, H, InpLineColor, InpArcColor, InpLineWidth);

   if(InpReplicas)
     {
      int    N  = MathMax(2, InpGridN);
      double cw = W / N, ch = H / N;
      for(int c = 1; c < N; c++)
        {
         AddItem(5, 0.0, 0, g_y0, W, H, cw * c, g_y0, cw * c, g_y1, false, false, InpRepLineColor, InpRepLineWidth);
         AddItem(4, (double)c / N, 0, g_y0, W, H, 0, g_y0 + ch * c, W, g_y0 + ch * c, false, true, InpRepLineColor, InpRepLineWidth);
        }
      if(FillReplicas)
        {
         for(int cx = 0; cx < N; cx++)
            for(int cy = 0; cy < N; cy++)
               AddCell(cw * cx, g_y0 + ch * cy, cw, ch, InpRepLineColor, InpRepArcColor, InpRepLineWidth);
        }
     }
  }

//+------------------------------------------------------------------+
//| Gann degree price projection: one set of 6 levels per column     |
//+------------------------------------------------------------------+
// test the candle at bars-from-anchor t against one degree line. Only CRSI-confirmed results are returned:
// 4 = resistance (candle meets the line) + CRSI near HighBound, 8 = support + CRSI near LowBound.
// Confirmed candles also get an arrow.
int TestDegBar(const SDeg &d, const int t)
  {
   if(!InpDegHighlight || !InpRsiOn)
      return(0);
   int s = g_sA - t;
   if(s < 1 || s >= ArraySize(g_rates))             // closed candles only
      return(0);
   if(t < d.ta - 1e-9 || t > d.tb + 1e-9)           // candle must lie inside the column
      return(0);

   double lvl = d.price;
   int r = 0;
   if(InpDegTest == DT_TOUCH)
     {
      if(g_rates[s].low <= lvl && g_rates[s].high >= lvl)
         r = 3;
     }
   else
     {
      if(InpSupOn && g_rates[s].low < lvl && g_rates[s].close > lvl &&
         CandleOKAt(InpSupFilter, s))
         r |= 1;
      if(InpResOn && g_rates[s].high > lvl && g_rates[s].close < lvl &&
         CandleOKAt(InpResFilter, s))
         r |= 2;
     }

   // bias filter: bull keeps only the support side (CRSI near LowBound), bear only the resistance side
   if(InpBiasOn)
     {
      if(InpBiasBull) r &= ~2;
      else            r &= ~1;
     }

   int out = 0;
   if((r & 1) != 0 && RsiNear(s, false)) { out |= 8; MarkArrow(s, true,  "Gann degree"); }
   if((r & 2) != 0 && RsiNear(s, true))  { out |= 4; MarkArrow(s, false, "Gann degree"); }
   return(out);
  }

void StyleDeg(const int i)
  {
   bool rS = ((g_deg[i].state & 8) != 0);
   bool rR = ((g_deg[i].state & 4) != 0);
   color c;
   if(rS && rR)  c = InpRsiBothColor;
   else if(rR)   c = InpRsiResColor;
   else if(rS)   c = InpRsiSupColor;
   else          return;
   ObjectSetInteger(0, g_deg[i].name, OBJPROP_COLOR, c);
   ObjectSetInteger(0, g_deg[i].name, OBJPROP_WIDTH, InpRsiHlWidth);
  }

// every closed candle inside the column, once, when the line is created
void ScanDeg(const int i)
  {
   int tS = (int)MathMax(0.0, MathCeil(g_deg[i].ta - 1e-9));
   int tE = (int)MathMin(MathFloor(g_deg[i].tb + 1e-9), (double)(g_sA - 1));
   int st = 0;
   for(int t = tS; t <= tE; t++)
      st |= TestDegBar(g_deg[i], t);
   g_deg[i].state = st;
   if(st != 0)
      StyleDeg(i);
  }

// on a new candle: test the candle that just closed against every degree line
void IncrementalDegUpdate()
  {
   if(!InpDegHighlight)
      return;
   int t = g_sA - 1;
   for(int i = 0; i < g_degN; i++)
     {
      int add = TestDegBar(g_deg[i], t);
      if((g_deg[i].state | add) != g_deg[i].state)
        {
         g_deg[i].state |= add;
         StyleDeg(i);
        }
     }
  }

// degree level = (sqrt(open * DegScale) +/- offset) ^ DegExponent / DegScale
double DegLevel(const double anchorOpen, const double off, const bool upper)
  {
   double sq = MathSqrt(anchorOpen * DegScale);
   double v  = upper ? sq + off : sq - off;
   if(v <= 0.0)
      return(EMPTY_VALUE);
   return(MathPow(v, DegExponent) / DegScale);
  }

// horizontal line of one level across one column (ta..tb are bars from the anchor)
void DegLine(const int col, const int k, const string tag, const double ta, const double tb,
             const double price, const color clr)
  {
   if(price == EMPTY_VALUE)
      return;
   string nm = DEG_PFX + IntegerToString(col) + "_" + IntegerToString(k);
   MakeTrend(nm, ta, price, tb, price, clr, InpDegWidth);
   ObjectSetString(0, nm, OBJPROP_TOOLTIP, "Column " + IntegerToString(col + 1) + " " + tag + " " + DoubleToString(price, _Digits));

   // remember the line so candles can be tested against it
   ArrayResize(g_deg, g_degN + 1);
   g_deg[g_degN].col     = col;
   g_deg[g_degN].k       = k;
   g_deg[g_degN].ta      = ta;
   g_deg[g_degN].tb      = tb;
   g_deg[g_degN].price   = price;
   g_deg[g_degN].state   = 0;
   g_deg[g_degN].baseCol = clr;
   g_deg[g_degN].name    = nm;
   g_degN++;
  }

// Every replica column is anchored on the open of its first candle; its levels
// are (sqrt(open * DegScale) +/- offset) ^ DegExponent / DegScale, drawn only inside that column.
// A column whose first candle has not formed yet is drawn when that candle appears.
void DrawDegrees()
  {
   if(!InpDegOn || g_W <= 0.0)
      return;
   int    N  = InpReplicas ? MathMax(2, InpGridN) : 1;
   double cw = g_W / N;
   if(ArraySize(g_degDone) != N)
     {
      ArrayResize(g_degDone, N);
      ArrayInitialize(g_degDone, false);
     }

   for(int c = 0; c < N; c++)
     {
      if(g_degDone[c])
         continue;
      double ta = cw * c;                              // column start / end, bars from the anchor
      double tb = cw * (c + 1);
      int    tS = (int)MathCeil(ta - 1e-9);            // first candle at or after the column start
      int    s  = g_sA - tS;
      if(s < 0 || s >= ArraySize(g_rates))
         continue;                                     // column has not started yet
      double ao = g_rates[s].open;
      if(ao <= 0.0)
         continue;

      int firstDeg = g_degN;
      DegLine(c, 0, "MidHi",   ta, tb, DegLevel(ao, DegMidOff,  true),  DegMidColor);
      DegLine(c, 1, "MidLow",  ta, tb, DegLevel(ao, DegMidOff,  false), DegMidColor);
      DegLine(c, 2, "WeakHi",  ta, tb, DegLevel(ao, DegWeakOff, true),  DegWeakColor);
      DegLine(c, 3, "WeakLow", ta, tb, DegLevel(ao, DegWeakOff, false), DegWeakColor);
      DegLine(c, 4, "ULHi",    ta, tb, DegLevel(ao, DegULOff,   true),  DegULColor);
      DegLine(c, 5, "ULLow",   ta, tb, DegLevel(ao, DegULOff,   false), DegULColor);
      for(int d = firstDeg; d < g_degN; d++)           // candles already inside this column
         ScanDeg(d);
      g_degDone[c] = true;

      if(DebugPrint)
         PrintFormat("Gann degree column %d: %s open=%.5f midHi=%.5f midLow=%.5f weakHi=%.5f weakLow=%.5f ulHi=%.5f ulLow=%.5f",
                     c + 1, TimeToString(g_rates[s].time), ao,
                     DegLevel(ao, DegMidOff, true),  DegLevel(ao, DegMidOff, false),
                     DegLevel(ao, DegWeakOff, true), DegLevel(ao, DegWeakOff, false),
                     DegLevel(ao, DegULOff, true),   DegLevel(ao, DegULOff, false));
     }
  }

void Rebuild()
  {
   ArrayInitialize(g_sigMark, 0);       // signals are re-recorded by the scans below
   ObjectsDeleteAll(0, PFX);
   ObjectsDeleteAll(0, ARR_PFX);          // arrows are re-created by the scan below
   ObjectsDeleteAll(0, DEG_PFX);          // degree levels are re-created by DrawDegrees()
   ObjectsDeleteAll(0, BOX_PFX);          // R:R boxes are re-created by the scans
   ArrayResize(g_degDone, 0);
   g_degN = 0;
   ArrayResize(g_deg, 0);
   BuildItems();
   for(int i = 0; i < g_n; i++)
     {
      g_items[i].state = ScanItem(g_items[i]);
      DrawItem(i);
     }
  }

// on a new candle: test the candle that just closed, restyle lines that became activated
void IncrementalUpdate()
  {
   if(!InpSmart)
      return;
   int t = g_sA - 1;
   for(int i = 0; i < g_n; i++)
     {
      if(!g_items[i].smart)
         continue;
      int add = TestItemBar(g_items[i], t);
      if((g_items[i].state | add) != g_items[i].state)
        {
         g_items[i].state |= add;
         StyleItem(i);
        }
     }
  }

//+------------------------------------------------------------------+
//| alerts                                                           |
//+------------------------------------------------------------------+
void Notify(const string text)
  {
   string msg = (g_tag != "") ? "[" + g_tag + "] " + text : text;
   if(InpPopup)
      Alert(msg);
   if(InpPush)
      SendNotification(msg);
   if(InpEmail)
      SendMail("Gann Square", msg);
  }

void CheckAlerts()
  {
   int t = g_sA - 1;
   int nS = 0, nR = 0, nSC = 0, nRC = 0;
   for(int i = 0; i < g_n; i++)
     {
      if(!g_items[i].smart)
         continue;
      int h = TestItemBar(g_items[i], t);
      if((h & 1) != 0)
         nS++;
      if((h & 2) != 0)
         nR++;
      if((h & 8) != 0)
         nSC++;
      if((h & 4) != 0)
         nRC++;
     }
   // degree lines tested by the candle that just closed (counted in the CRSI-confirmed alert)
   for(int i = 0; i < g_degN; i++)
     {
      int h = TestDegBar(g_deg[i], t);
      if((h & 8) != 0)
         nSC++;
      if((h & 4) != 0)
         nRC++;
     }
   string tf = StringSubstr(EnumToString((ENUM_TIMEFRAMES)_Period), 7);
   string cl = DoubleToString(g_rates[1].close, _Digits);
   if(InpAlertRes && nR > 0)
      Notify(StringFormat("Gann resistance activated on %s (%s) - close %s - %d line(s)", _Symbol, tf, cl, nR));
   if(InpAlertSup && nS > 0)
      Notify(StringFormat("Gann support activated on %s (%s) - close %s - %d line(s)", _Symbol, tf, cl, nS));
   if(InpAlertRsi && InpRsiOn && (nRC > 0 || nSC > 0))
      Notify(StringFormat("Gann line tested with CRSI near bound on %s (%s) - close %s - resistance/HighBound: %d, support/LowBound: %d",
                          _Symbol, tf, cl, nRC, nSC));
  }

//+------------------------------------------------------------------+
//| info text                                                        |
//+------------------------------------------------------------------+
void ShowInfo(const int last)   // last = index of the newest closed bar
  {
   if(!InpShowInfo)
     {
      ObjectDelete(0, INFO_OBJ);
      return;
     }
   if(last < 1) return;
   double hb = (InpBoundMode == BOUND_BANDS) ? HiBand[last] : (double)upper_;
   double lb = (InpBoundMode == BOUND_BANDS) ? LoBand[last] : (double)lower_;
   string txt = "CRSI " + DoubleToString(Crsi[last], 1) + "  |  " +
                (InpBoundMode == BOUND_BANDS ? "HighBand " : "Upper ") + DoubleToString(hb, 1) + "  |  " +
                (InpBoundMode == BOUND_BANDS ? "LowBand "  : "Lower ") + DoubleToString(lb, 1) + "  |  avdomcycle " +
                (Avd[last] > 0.0 ? DoubleToString(Avd[last], 1) : "n/a");
   if(Crsi[last] >= hb - InpNearDist)      txt += "  ->  near HIGH bound";
   else if(Crsi[last] <= lb + InpNearDist) txt += "  ->  near LOW bound";

   if(InpCcvOn)
     {
      if(CvdAbs[last] != EMPTY_VALUE && CcvUp[last] != EMPTY_VALUE && CcvDn[last] != EMPTY_VALUE)
         txt += "  |  CCV " + DoubleToString(CvdAbs[last], 0) + " (" + (CvdAbs[last] > CcvO[last] ? "bull" : CvdAbs[last] < CcvO[last] ? "bear" : "flat") +
                ")  hi " + DoubleToString(CcvUp[last], 0) + "  lo " + DoubleToString(CcvDn[last], 0);
      else
         txt += "  |  CCV n/a";
      if(InpCcvMode == CCV_EXTREMUM)
        {
         if(ExtVal[last] != EMPTY_VALUE)
            txt += "  |  last extremum " + DoubleToString(ExtVal[last], 0) + " (" + (ExtDir[last] > 0 ? "bull" : ExtDir[last] < 0 ? "bear" : "flat") +
                   ", " + (ExtKind[last] > 0 ? "above high band" : "below low band") + ")";
         else
            txt += "  |  last extremum n/a";
        }
     }
   if(InpFldOn && InpFldTouchOn)
      txt += g_fldFilter ? "  |  FLD touches: near signals only" : "  |  FLD touches: all";
   if(InpFldOn)
      txt += "  |  FLD shift " + IntegerToString(g_fldShift[0]) + " / " + IntegerToString(g_fldShift[1]) + " / " + IntegerToString(g_fldShift[2]) + " bars";
   if(InpBiasOn)
      txt += InpBiasBull ? "  |  bias: BULL" : "  |  bias: BEAR";
   if(g_srcText != "")
      txt += "  |  square: " + g_srcText;

   if(ObjectFind(0, INFO_OBJ) < 0)
     {
      ObjectCreate(0, INFO_OBJ, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, INFO_OBJ, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, INFO_OBJ, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
      ObjectSetInteger(0, INFO_OBJ, OBJPROP_XDISTANCE, 10);
      ObjectSetInteger(0, INFO_OBJ, OBJPROP_YDISTANCE, InpInfoY);
      ObjectSetInteger(0, INFO_OBJ, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, INFO_OBJ, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, INFO_OBJ, OBJPROP_FONTSIZE, 10);
      ObjectSetInteger(0, INFO_OBJ, OBJPROP_COLOR, clrGold);
      ObjectSetString(0, INFO_OBJ, OBJPROP_FONT, "Arial");
     }
   ObjectSetString(0, INFO_OBJ, OBJPROP_TEXT, txt);
  }

//+------------------------------------------------------------------+
//| main update (runs once per new candle)                           |
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
//| daily range levels                                               |
//+------------------------------------------------------------------+
// level = (sqrt(open * scale) +/- offset) ^ Exponent / scale
double LevelPrice(const double anchorOpen, const double off, const bool upper)
  {
   double sq = MathSqrt(anchorOpen * UserScale);
   double v  = upper ? sq + off : sq - off;
   if(v <= 0.0)
      return(EMPTY_VALUE);
   return(MathPow(v, Exponent) / UserScale);
  }

// first candle at or after time t on timeframe tf
int FirstBarAtOrAfterTF(const ENUM_TIMEFRAMES tf, const datetime t)
  {
   int s = iBarShift(_Symbol, tf, t, false);
   if(s < 0)
      return(-1);
   if(s > 0 && iTime(_Symbol, tf, s) < t)
      s--;
   return(s);
  }

// bottom / top of the selected pair, from the anchor candle's day
bool PairPrices(double &y0, double &y1)
  {
   // intraday charts use their own candles; D1 and above use H1 to find the anchor candle
   ENUM_TIMEFRAMES tf = (PeriodSeconds() < 86400) ? _Period : PERIOD_H1;
   datetime day      = InpAnchorTime - (InpAnchorTime % 86400);
   int      startSec = StartHour * 3600 + StartMinute * 60;
   int      endSec   = EndHour   * 3600 + EndMinute   * 60;
   datetime tStart   = day + startSec;

   int s = FirstBarAtOrAfterTF(tf, tStart);
   if(s < 0)
      return(false);
   datetime tb = iTime(_Symbol, tf, s);
   if(tb < tStart || tb > day + endSec)
     {
      if(DebugPrint)
         Print("Daily levels: no anchor candle between ", TimeToString(tStart), " and ", TimeToString(day + endSec));
      return(false);
     }
   double ao = iOpen(_Symbol, tf, s);
   if(ao <= 0.0)
      return(false);

   double off;
   string nm;
   if(InpPriceSrc == PS_MID)        { off = 0.618;         nm = "Mid"; }
   else if(InpPriceSrc == PS_WEAK)  { off = 0.382;         nm = "Weak"; }
   else                             { off = 0.618 + 0.382; nm = "UL"; }

   y0 = LevelPrice(ao, off, false);
   y1 = LevelPrice(ao, off, true);
   if(y0 == EMPTY_VALUE || y1 == EMPTY_VALUE)
      return(false);

   g_srcText = nm + "Low " + DoubleToString(y0, _Digits) + " - " + nm + "Hi " + DoubleToString(y1, _Digits);
   long key = (long)day * 10 + (long)InpPriceSrc;
   if(DebugPrint && key != g_lastKey)
     {
      g_lastKey = key;
      PrintFormat("%s square: anchor open=%.5f  %s", TimeToString(day, TIME_DATE), ao, g_srcText);
     }
   return(true);
  }

bool ComputeGeometry(int &sA, int &sEnd, double &y0, double &y1)
  {
   datetime t0 = iTime(_Symbol, _Period, 0);
   if(t0 == 0 || InpAnchorTime > t0)
      return(false);
   sA = FirstBarAtOrAfter(InpAnchorTime);
   if(sA < 1)
      return(false);
   int ps = PeriodSeconds();
   if(InpEndTime > t0)
      sEnd = -(int)MathRound((double)(InpEndTime - t0) / ps);   // future end: estimated from the timeframe
   else
      sEnd = FirstBarAtOrAfter(InpEndTime);
   if(sEnd >= sA)
      sEnd = sA - 1;

   // bottom / top of the square taken from one of the daily level pairs
   if(InpPriceSrc != PS_MANUAL)
     {
      if(!PairPrices(y0, y1))
         return(false);
      return(MathAbs(y1 - y0) >= _Point);
     }
   g_srcText = "";

   y0 = (InpStartPrice != 0.0) ? InpStartPrice : iLow(_Symbol, _Period, sA);
   if(InpEndPrice != 0.0)
      y1 = InpEndPrice;
   else
     {
      int first = MathMax(sEnd, 1);
      int cnt   = sA - first + 1;
      if(cnt < 1)
         return(false);
      int idx = iHighest(_Symbol, _Period, MODE_HIGH, cnt, first);
      if(idx < 0)
         return(false);
      y1 = iHigh(_Symbol, _Period, idx);
     }
   if(MathAbs(y1 - y0) < _Point)
      return(false);
   return(true);
  }

void Update()
  {
   datetime t0 = iTime(_Symbol, _Period, 0);
   if(t0 == 0)
      return;
   bool newBar = (t0 != g_lastBar);
   if(g_built && !newBar)
      return;

   int sA, sEnd;
   double y0, y1;
   if(!ComputeGeometry(sA, sEnd, y0, y1))
      return;
   if(CopyRates(_Symbol, _Period, 0, sA + 2, g_rates) < sA + 1)
      return;                                   // history not loaded yet, retry on next tick

   double W = (double)(sA - sEnd);
   bool first = !g_built;
   bool geomChanged = first || MathAbs(W - g_W) > 0.5 ||
                      MathAbs(y0 - g_y0) > _Point / 2.0 || MathAbs(y1 - g_y1) > _Point / 2.0;
   g_sA = sA;
   if(geomChanged)
     {
      g_W = W;
      g_y0 = y0;
      g_y1 = y1;
      Rebuild();
      g_built = true;
     }
   else
      IncrementalUpdate();

   DrawDegrees();                       // draws the columns whose first candle has formed
   IncrementalDegUpdate();              // test the candle that just closed against the degree lines

   if(!first && newBar)
      CheckAlerts();

   g_lastBar = t0;
   ChartRedraw();
  }

//+------------------------------------------------------------------+
//| FLD (port of FLD_Dominant_Cycle)                                 |
//+------------------------------------------------------------------+
// cycle length -> shift in bars (0 = no cycle yet)
int ShiftBars(const double cycle, const double mult)
  {
   if(cycle <= 0.0 || mult <= 0.0)
      return(0);
   return(MathMax(1, (int)MathRound(cycle * mult)));
  }

// buffer index i is displayed at bar t = i + nNow (PLOT_SHIFT)
void FillLine(double &buf[], const int from, const int last, const int nNow, const double mult)
  {
   for(int i = from; i <= last; i++)
     {
      int j = i;                       // MA bar shown by this element
      if(nNow == 0)
         j = -1;
      else if(InpFldMode == FLD_HISTORICAL)
        {
         int t = i + nNow;
         if(t <= last)
           {
            // shift that was known when bar t opened
            int n = (t > 0) ? ShiftBars(Avd[t - 1], mult) : 0;
            j = (n > 0) ? t - n : -1;
           }
        }
      buf[i] = (j >= 0) ? Ma[j] : EMPTY_VALUE;
     }
  }

void FldUpdate(const int rates_total, const int prev_calculated)
  {
   if(!InpFldOn || g_fldHandle == INVALID_HANDLE)
      return;
   if(BarsCalculated(g_fldHandle) < rates_total)
      return;                          // moving average not ready yet, try again on the next call
   int toCopy = (prev_calculated <= 0) ? rates_total : rates_total - prev_calculated + 1;
   if(CopyBuffer(g_fldHandle, 0, 0, toCopy, Ma) != toCopy)
      return;

   int    last = rates_total - 1;
   double mult[3];
   mult[0] = InpFldMult1; mult[1] = InpFldMult2; mult[2] = InpFldMult3;
   bool redraw[3];
   // shifts come from the last CLOSED bar, so they only change on a new bar
   for(int k = 0; k < 3; k++)
     {
      int n = ShiftBars(gS.avdomcycle, mult[k]);
      redraw[k] = (prev_calculated != rates_total) || (n != g_fldShift[k]);
      g_fldShift[k] = n;
      PlotIndexSetInteger(6 + k, PLOT_SHIFT, n);
     }
   FillLine(Fld1, redraw[0] ? 0 : last, last, g_fldShift[0], InpFldMult1);
   FillLine(Fld2, redraw[1] ? 0 : last, last, g_fldShift[1], InpFldMult2);
   FillLine(Fld3, redraw[2] ? 0 : last, last, g_fldShift[2], InpFldMult3);
  }

//+------------------------------------------------------------------+
//| FLD peak / trough touching a Gann line                           |
//+------------------------------------------------------------------+
// Closest Gann line (square lines and arcs, degree lines, daily levels) to price v at chart bar d.
// d is a chart bar index (0 = oldest, g_total-1 = forming candle, larger = future).
bool FldFindTouch(const int d, const double v, const double tol, string &what)
  {
   int    last = g_total - 1;
   int    t    = d - (last - g_sA);            // bars from the anchor candle
   if(t < 0 || t > (int)MathRound(g_W))         // only extrema that fall inside the square's time span are marked
      return(false);
   datetime tm = ShiftToTime((double)(last - d));   // date/time where the marker would be drawn
   if(tm < InpAnchorTime || tm > InpEndTime)        // strictly between the square's start and end date
      return(false);
   double best = tol + 1e-12;
   bool   hit  = false;
   string shp[5] = {"diagonal", "steep fan", "shallow fan", "arc", "horizontal"};

   // Gann square: fans, arcs, horizontals
   for(int i = 0; i < g_n; i++)
     {
      if(g_items[i].shape == 5 || g_items[i].cw <= 0.0)
         continue;
      double u = (t - g_items[i].ox) / g_items[i].cw;
      if(u < 0.0 || u > 1.0)
         continue;
      double f;
      if(!LevelAt(g_items[i].shape, g_items[i].p, u, f))
         continue;
      double lvl = g_items[i].oy + g_items[i].ch * f;
      double dist = MathAbs(lvl - v);
      if(dist < best)
        {
         best = dist;
         hit  = true;
         what = "Gann square " + shp[MathMax(0, MathMin(4, g_items[i].shape))] + " " + DoubleToString(lvl, _Digits);
        }
     }

   // degree price projection lines (one set per replica column)
   string dn[6] = {"MidHi", "MidLow", "WeakHi", "WeakLow", "ULHi", "ULLow"};
   for(int j = 0; j < g_degN; j++)
     {
      if(t < g_deg[j].ta - 1e-9 || t > g_deg[j].tb + 1e-9)
         continue;
      double dist = MathAbs(g_deg[j].price - v);
      if(dist < best)
        {
         best = dist;
         hit  = true;
         what = "degree " + dn[g_deg[j].k] + " (column " + IntegerToString(g_deg[j].col + 1) + ") " + DoubleToString(g_deg[j].price, _Digits);
        }
     }

   // daily range levels (future bars use the last bar's levels)
   if(ShowLevels)
     {
      int di = MathMin(d, last);
      if(di >= 0)
        {
         double lv[6];
         lv[0] = MidHiBuf[di]; lv[1] = MidLowBuf[di]; lv[2] = WeakHiBuf[di];
         lv[3] = WeakLowBuf[di]; lv[4] = ULHiBuf[di]; lv[5] = ULLowBuf[di];
         for(int q = 0; q < 6; q++)
           {
            if(lv[q] == EMPTY_VALUE || lv[q] == 0.0)
               continue;
            double dist = MathAbs(lv[q] - v);
            if(dist < best)
              {
               best = dist;
               hit  = true;
               what = "daily " + dn[q] + " " + DoubleToString(lv[q], _Digits);
              }
           }
        }
     }
   return(hit);
  }

// confirmed signals close to chart bar d: 1 = BUY, 2 = SELL (0 = none). peak: used when the direction must match.
int FldNearSignal(const int d, const bool peak)
  {
   int n  = ArraySize(g_sigMark);
   int w  = MathMax(0, InpFldSigBars);
   int m  = 0;
   for(int q = MathMax(0, d - w); q <= d + w && q < n; q++)
      m |= (int)g_sigMark[q];
   if(InpFldSigMatch)
     {
      if(peak)  m &= 2;                // peak  -> only a SELL signal counts
      else      m &= 1;                // trough -> only a BUY signal counts
     }
   return(m);
  }

void FldMark(const int k, const int d, const double v, const bool peak, const string what, const int nearMask)
  {
   int      last = g_total - 1;
   string   nm   = FLD_PFX + IntegerToString(k) + "_" + IntegerToString(d);
   datetime tt   = ShiftToTime((double)(last - d));
   if(!ObjectCreate(0, nm, OBJ_ARROW, 0, tt, v))
      return;
   color c = InpFldHitColor;
   int   w = MathMax(1, MathMin(5, InpFldHitWidth));
   string sig = "";
   if(nearMask != 0)
     {
      sig = (nearMask == 3) ? " | nearMask CRSI BUY and SELL signals" : (nearMask == 1) ? " | nearMask CRSI BUY signal" : " | nearMask CRSI SELL signal";
      if(InpFldSigHl)
        {
         if(nearMask == 1)      c = InpFldSigBuyCol;
         else if(nearMask == 2) c = InpFldSigSellCol;
         w = MathMin(5, w + 1);
        }
     }
   ObjectSetInteger(0, nm, OBJPROP_ARROWCODE, 108);                 // filled circle
   ObjectSetInteger(0, nm, OBJPROP_ANCHOR, ANCHOR_CENTER);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, w);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, nm, OBJPROP_BACK, false);
   double mu = (k == 0) ? InpFldMult1 : (k == 1) ? InpFldMult2 : InpFldMult3;
   ObjectSetString(0, nm, OBJPROP_TOOLTIP, "FLD " + DoubleToString(mu, 1) + "x " + (peak ? "peak" : "trough") +
                   " " + DoubleToString(v, _Digits) + " touches " + what + sig);
  }

void FldTouchLine(const int k, const double &buf[], const int last, const int w, const int from, const int to, const double tol)
  {
   int nNow = g_fldShift[k];
   if(nNow <= 0)
      return;
   for(int i = from; i <= to; i++)
     {
      double v = buf[i];
      if(v == EMPTY_VALUE)
         continue;
      bool peak = true, trough = true;
      for(int q = 1; q <= w && (peak || trough); q++)
        {
         double a = buf[i - q], b = buf[i + q];
         if(a == EMPTY_VALUE || b == EMPTY_VALUE)
           {
            peak = false;
            trough = false;
            break;
           }
         if(!(v > a && v >= b)) peak = false;
         if(!(v < a && v <= b)) trough = false;
        }
      if(!InpFldTroughs)
         trough = false;
      if(!peak && !trough)
         continue;
      string what;
      if(!FldFindTouch(i + nNow, v, tol, what))
         continue;
      int nearMask = FldNearSignal(i + nNow, peak);
      if(g_fldFilter && nearMask == 0)
         continue;                                  // filter: keep only touches nearMask a confirmed signal
      FldMark(k, i + nNow, v, peak, what, nearMask);
     }
  }

// re-scans the FLD lines once per candle and marks every peak / trough that touches a Gann line
void FldTouchScan()
  {
   ObjectsDeleteAll(0, FLD_PFX);
   if(!InpFldOn || !InpFldTouchOn || !g_built || g_sA < 1 || g_total < 10)
      return;

   double sum = 0.0;
   int    cnt = 0;
   for(int s = 1; s <= 20 && s < ArraySize(g_rates); s++)
     {
      sum += g_rates[s].high - g_rates[s].low;
      cnt++;
     }
   double tol = (cnt > 0 ? sum / cnt : 0.0) * InpFldTolMult;
   if(tol <= 0.0)
      tol = _Point;

   int last = g_total - 1;
   int w    = MathMax(1, InpFldPivotBars);
   int from = MathMax(w, last - MathMax(10, InpFldScanBars));
   int to   = last - 1 - w;                          // closed candles only
   if(to < from)
      return;
   FldTouchLine(0, Fld1, last, w, from, to, tol);
   FldTouchLine(1, Fld2, last, w, from, to, tol);
   FldTouchLine(2, Fld3, last, w, from, to, tol);
  }

//+------------------------------------------------------------------+
//| Init / Deinit / Calculate                                        |
//+------------------------------------------------------------------+
int OnInit()
  {
   SetIndexBuffer(6, Fld1, INDICATOR_DATA);
   SetIndexBuffer(7, Fld2, INDICATOR_DATA);
   SetIndexBuffer(8, Fld3, INDICATOR_DATA);
   SetIndexBuffer(9, Src, INDICATOR_CALCULATIONS);
   SetIndexBuffer(10, EmaF, INDICATOR_CALCULATIONS);
   SetIndexBuffer(11, EmaS, INDICATOR_CALCULATIONS);
   SetIndexBuffer(12, Ppo, INDICATOR_CALCULATIONS);
   SetIndexBuffer(13, Avd, INDICATOR_CALCULATIONS);
   SetIndexBuffer(14, Crsi, INDICATOR_CALCULATIONS);
   SetIndexBuffer(15, HiBand, INDICATOR_CALCULATIONS);
   SetIndexBuffer(16, LoBand, INDICATOR_CALCULATIONS);
   SetIndexBuffer(17, CvdAbs, INDICATOR_CALCULATIONS);
   SetIndexBuffer(18, CcvO, INDICATOR_CALCULATIONS);
   SetIndexBuffer(19, CcvUp, INDICATOR_CALCULATIONS);
   SetIndexBuffer(20, CcvDn, INDICATOR_CALCULATIONS);
   SetIndexBuffer(21, ExtVal, INDICATOR_CALCULATIONS);
   SetIndexBuffer(22, ExtDir, INDICATOR_CALCULATIONS);
   SetIndexBuffer(23, ExtKind, INDICATOR_CALCULATIONS);
   SetIndexBuffer(24, Ma, INDICATOR_CALCULATIONS);

   // unique object-name prefixes per instance, so several copies can share one chart
   // (a trailing "_" ends every prefix, so "1" never matches "12"; "_" inside a user name is replaced)
   string id = InpInstance;
   StringTrimLeft(id);
   StringTrimRight(id);
   StringReplace(id, "_", "-");
   g_tag = id;
   string mg = (InpMagic != 0) ? IntegerToString(InpMagic) : "";
   if(g_tag == "" && mg != "")
      g_tag = mg;
   if(id == "")
      id = (mg != "") ? "" : IntegerToString((long)(GetMicrosecondCount() % 100000000));
   if(mg != "")
      id = (id == "") ? "M" + mg : "M" + mg + "-" + id;   // magic number is always part of the id
   PFX      = "GannSq1_"    + id + "_";
   INFO_OBJ = "GannSqInfo_" + id;
   ARR_PFX  = "GannSqArr_"  + id + "_";
   DEG_PFX  = "GannDeg_"    + id + "_";
   BOX_PFX  = "GannBox_"    + id + "_";
   FLD_PFX  = "GannFld_"    + id + "_";

   if(UserScale <= 0.0 || DegScale <= 0.0)
     {
      Print("UserScale and DegScale must be greater than 0");
      return(INIT_PARAMETERS_INCORRECT);
     }

   SetIndexBuffer(0, MidHiBuf,   INDICATOR_DATA);
   SetIndexBuffer(1, MidLowBuf,  INDICATOR_DATA);
   SetIndexBuffer(2, WeakHiBuf,  INDICATOR_DATA);
   SetIndexBuffer(3, WeakLowBuf, INDICATOR_DATA);
   SetIndexBuffer(4, ULHiBuf,    INDICATOR_DATA);
   SetIndexBuffer(5, ULLowBuf,   INDICATOR_DATA);

   color cols[6] = {MidColor, MidColor, WeakColor, WeakColor, ULColor, ULColor};
   for(int p = 0; p < 6; p++)
     {
      PlotIndexSetInteger(p, PLOT_LINE_COLOR, cols[p]);
      PlotIndexSetInteger(p, PLOT_DRAW_TYPE, ShowLevels ? DRAW_LINE : DRAW_NONE);
      PlotIndexSetDouble(p, PLOT_EMPTY_VALUE, EMPTY_VALUE);
     }
   // FLD plots
   color   fcol[3]  = {InpFldColor1, InpFldColor2, InpFldColor3};
   double  fmul[3]  = {InpFldMult1, InpFldMult2, InpFldMult3};
   for(int k = 0; k < 3; k++)
     {
      PlotIndexSetInteger(6 + k, PLOT_DRAW_TYPE, InpFldOn ? DRAW_LINE : DRAW_NONE);
      PlotIndexSetInteger(6 + k, PLOT_LINE_COLOR, fcol[k]);
      PlotIndexSetInteger(6 + k, PLOT_LINE_WIDTH, 3.0);
      PlotIndexSetInteger(6 + k, PLOT_SHIFT, 0);
      PlotIndexSetString(6 + k, PLOT_LABEL, "FLD " + DoubleToString(fmul[k], 1) + "x cycle");
      PlotIndexSetDouble(6 + k, PLOT_EMPTY_VALUE, EMPTY_VALUE);
     }
   if(InpFldOn)
     {
      g_fldHandle = iMA(_Symbol, _Period, MathMax(1, InpFldMAPeriod), 0, InpFldMAMethod, InpFldMAPrice);
      if(g_fldHandle == INVALID_HANDLE)
        {
         Print("FLD: iMA failed, error ", GetLastError());
         return(INIT_FAILED);
        }
      if(InpFldChartShift)
         ChartSetInteger(0, CHART_SHIFT, true);
     }
   ArrayInitialize(g_fldShift, 0);
   g_fldFilter = InpFldOnlyNear;
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);

   ArraySetAsSeries(g_rates, true);
   g_built = false;
   g_lastBar = 0;
   ResetState(gS);
   gCommittedTo = -1;
   IndicatorSetString(INDICATOR_SHORTNAME, (g_tag != "") ? "Gann Square + CRSI [" + g_tag + "]" : "Gann Square + CRSI");
   return(INIT_SUCCEEDED);
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_KEYDOWN && InpFldToggleKey > 0 && lparam == InpFldToggleKey && InpFldOn && InpFldTouchOn)
     {
      g_fldFilter = !g_fldFilter;
      FldTouchScan();
      g_fldScanBar = iTime(_Symbol, _Period, 0);
      ChartRedraw();
     }
  }

void OnDeinit(const int reason)
  {
   if(g_fldHandle != INVALID_HANDLE)
      IndicatorRelease(g_fldHandle);
   ObjectsDeleteAll(0, PFX);
   ObjectsDeleteAll(0, ARR_PFX);
   ObjectsDeleteAll(0, DEG_PFX);
   ObjectsDeleteAll(0, BOX_PFX);
   ObjectsDeleteAll(0, FLD_PFX);
   ObjectDelete(0, INFO_OBJ);
   ChartRedraw();
  }

int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[],
                const double &open[], const double &high[], const double &low[],
                const double &close[], const long &tick_volume[], const long &volume[],
                const int &spread[])
  {
   if(rates_total < 10)
      return(0);

   ArraySetAsSeries(open, false);
   ArraySetAsSeries(high, false);
   ArraySetAsSeries(low, false);
   ArraySetAsSeries(close, false);
   ArraySetAsSeries(tick_volume, false);
   ArraySetAsSeries(volume, false);

   if(prev_calculated <= 0)
     {
      ResetState(gS);
      gCommittedTo = -1;
      g_built = false;                 // history (re)loaded: rebuild the square with fresh CRSI values
      g_fldScanBar = 0;
      ArrayResize(g_sigMark, 0);
      g_anchorDay  = 0;
      g_anchorOpen = 0.0;
     }
   int from = (prev_calculated > 0) ? prev_calculated - 1 : 0;

   //--- cycle engine series
   for(int i = from; i < rates_total; i++)
     {
      Src[i] = PriceOf(i, open, high, low, close);
      CalcEma(EmaF, i, MathMax(1, InpFastLength));
      CalcEma(EmaS, i, MathMax(1, InpDetrendLen));
      if(InpDetrend)
         Ppo[i] = (EmaF[i] != EMPTY_VALUE && EmaS[i] != EMPTY_VALUE && EmaS[i] != 0.0)
                  ? 100.0 * (EmaF[i] - EmaS[i]) / EmaS[i] : EMPTY_VALUE;
      else
         Ppo[i] = Src[i];
     }

   //--- closed bars only: avdomcycle -> CRSI -> bands (the Gann tests only use closed candles)
   for(int i = gCommittedTo + 1; i <= rates_total - 2; i++)
     {
      Step(gS, i);
      Avd[i] = gS.avdomcycle;
      CrsiBar(i, close);
      CcvBar(i, open, close, tick_volume, volume);
     }
   gCommittedTo = rates_total - 2;
   g_total = rates_total;
   {
      int oldN = ArraySize(g_sigMark);
      if(oldN != rates_total)
        {
         ArrayResize(g_sigMark, rates_total, 1000);
         for(int q = oldN; q < rates_total; q++)
            g_sigMark[q] = 0;
        }
   }

   //--- daily range level lines (anchor = open of the first candle at/after StartHour:StartMinute)
   const int lvStartSec = StartHour * 3600 + StartMinute * 60;
   const int lvEndSec   = EndHour   * 3600 + EndMinute   * 60;
   for(int i = from; i < rates_total; i++)
     {
      MidHiBuf[i] = MidLowBuf[i] = WeakHiBuf[i] = WeakLowBuf[i] = ULHiBuf[i] = ULLowBuf[i] = EMPTY_VALUE;
      if(!ShowLevels)
         continue;

      datetime day = time[i] - (time[i] % 86400);
      int      tod = (int)(time[i] % 86400);

      if(day != g_anchorDay)            // new day -> forget previous anchor
        {
         g_anchorDay  = day;
         g_anchorOpen = 0.0;
        }
      if(g_anchorOpen == 0.0 && tod >= lvStartSec && tod <= lvEndSec)
         g_anchorOpen = open[i];
      if(g_anchorOpen == 0.0 || tod < lvStartSec || tod > lvEndSec)
         continue;

      MidHiBuf[i]   = LevelPrice(g_anchorOpen, 0.618, true);
      MidLowBuf[i]  = LevelPrice(g_anchorOpen, 0.618, false);
      WeakHiBuf[i]  = LevelPrice(g_anchorOpen, 0.382, true);
      WeakLowBuf[i] = LevelPrice(g_anchorOpen, 0.382, false);
      ULHiBuf[i]    = LevelPrice(g_anchorOpen, 0.618 + 0.382, true);
      ULLowBuf[i]   = LevelPrice(g_anchorOpen, 0.618 + 0.382, false);

      if(DebugPrint && g_lastPrintDay != day)
        {
         g_lastPrintDay = day;
         PrintFormat("%s anchor=%.5f midHi=%.5f midLow=%.5f weakHi=%.5f weakLow=%.5f ulHi=%.5f ulLow=%.5f",
                     TimeToString(day, TIME_DATE), g_anchorOpen,
                     MidHiBuf[i], MidLowBuf[i], WeakHiBuf[i], WeakLowBuf[i], ULHiBuf[i], ULLowBuf[i]);
        }
     }

   FldUpdate(rates_total, prev_calculated);
   ShowInfo(rates_total - 2);
   Update();
   datetime barNow = iTime(_Symbol, _Period, 0);
   if(g_built && barNow != g_fldScanBar && (g_fldShift[0] + g_fldShift[1] + g_fldShift[2]) > 0)
     {
      FldTouchScan();
      g_fldScanBar = barNow;
      ChartRedraw();
     }
   return(rates_total);
  }
//+------------------------------------------------------------------+
