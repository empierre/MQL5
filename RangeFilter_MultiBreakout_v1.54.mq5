//+------------------------------------------------------------------+
//|                              RangeFilter_MultiBreakout_v1.54.mq5 |
//|          Copyright 2026, Emmanuel PIERRE                         |
//|      Licensed under GNU Affero General Public License v3.0       |
//|   AGPLv3-Licensed Breakout Engine: Robust Prop Firm Edition      |
//+------------------------------------------------------------------+
#property copyright "Emmanuel PIERRE"
#property link      "https://www.gnu.org/licenses/agpl-3.0.html"
#property version   "1.54"
#property strict

#include <Trade\\Trade.mqh>
#include <Trade\\PositionInfo.mqh>

CTrade         trade;
CPositionInfo  posInfo;

//--- Enumerations
//+------------------------------------------------------------------+
//| Box construction mode                                            |
//+------------------------------------------------------------------+
enum ENUM_RANGE_MODE
  {
   MODE_PREV_SESSION=0,        // 0 - Previous session box
   MODE_H4_HIGH_LOW=1,         // 1 - Recent H4 high / low
   MODE_ATH_ATL=2,             // 2 - All-time high / low
   MODE_DONCHIAN=3,            // 3 - Donchian channel
   MODE_ORB=4                  // 4 - Opening range breakout
  };
//+------------------------------------------------------------------+
//| Session used for the box                                         |
//+------------------------------------------------------------------+
enum ENUM_SESSION_TARGET
  {
   SESS_ASIA=0,                // 0 - Asia
   SESS_LONDON=1,              // 1 - London
   SESS_US=2                   // 2 - US
  };
//+------------------------------------------------------------------+
//| Market regime filter                                             |
//+------------------------------------------------------------------+
enum ENUM_REGIME_FILTER
  {
   REGIME_NONE=0,              // 0 - No filter
   REGIME_ADX=1,               // 1 - ADX above minimum
   REGIME_KAUFMAN_ER=2,        // 2 - Kaufman efficiency ratio
   REGIME_ADX_RISING=3         // 3 - ADX rising
  };
//+------------------------------------------------------------------+
//| Adaptive ER threshold mode                                       |
//+------------------------------------------------------------------+
enum ENUM_ADAPTIVE_ER_MODE
  {
   ADAPT_OFF=0,                // 0 - Off
   ADAPT_TURBULENCE_ATR=1,     // 1 - Volatility (ATR) based
   ADAPT_BOX_REGIME=2          // 2 - Box size based
  };
//+------------------------------------------------------------------+
//| Capital used for risk                                            |
//+------------------------------------------------------------------+
enum ENUM_RISK_BASE
  {
   RISK_BASE_CURRENT_EQUITY=0, // 0 - Current equity
   RISK_BASE_STARTING_BAL=1,   // 1 - Day start balance
   RISK_BASE_CUSTOM_BAL=2      // 2 - Custom balance
  };
//+------------------------------------------------------------------+
//| Lot sizing method                                                |
//+------------------------------------------------------------------+
enum ENUM_LOT_CALC_METHOD
  {
   LOT_METHOD_FIXED=0,         // 0 - Fixed lot
   LOT_METHOD_MAX_DD=1         // 1 - Risk percent of capital
  };
//+------------------------------------------------------------------+
//| Daily drawdown reference                                         |
//+------------------------------------------------------------------+
enum ENUM_DD_BASE
  {
   DD_BASE_STARTING_BAL=0,     // 0 - Day start balance
   DD_BASE_STARTING_EQUITY=1   // 1 - Day start equity
  };
//+------------------------------------------------------------------+
//| Fake breakout check                                              |
//+------------------------------------------------------------------+
enum ENUM_FAKEBO_LEVEL
  {
   FAKEBO_OFF=0,               // 0 - Off
   FAKEBO_LOW=1,               // 1 - Low (M5)
   FAKEBO_MEDIUM=2,            // 2 - Medium (M5 + M15)
   FAKEBO_HIGH=3               // 3 - High (M5 + M15 + H1)
  };
//+------------------------------------------------------------------+
//| Entry mode                                                       |
//+------------------------------------------------------------------+
enum ENUM_ENTRY_MODE
  {
   ENTRY_CLOSE=0,              // 0 - Bar close beyond the box
   ENTRY_VIRTUAL_STOP=1,       // 1 - Virtual stop order
   ENTRY_PULLBACK_FIB=2        // 2 - Fibonacci pullback
  };
//+------------------------------------------------------------------+
//| Box price source                                                 |
//+------------------------------------------------------------------+
enum ENUM_BOX_SOURCE
  {
   BOX_WICKS=0,                // 0 - Wicks (high / low)
   BOX_BODIES=1                // 1 - Bodies (open / close)
  };
//+------------------------------------------------------------------+
//| Timeframe                                                        |
//+------------------------------------------------------------------+
enum ENUM_BOX_TF
  {
   BTF_M15=0,                  // 0 - M15
   BTF_M30=1,                  // 1 - M30
   BTF_H1=2,                   // 2 - H1
   BTF_H4=3                    // 3 - H4
  };
//+------------------------------------------------------------------+
//| Relation rule                                                    |
//+------------------------------------------------------------------+
enum ENUM_REL_RULE
  {
   REL_IGNORE=0,               // 0 - Ignore
   REL_REQUIRE=1,              // 1 - Require
   REL_EXCLUDE=2               // 2 - Exclude
  };
//+------------------------------------------------------------------+
//| Box / previous day overlap                                       |
//+------------------------------------------------------------------+
enum ENUM_OVERLAP_BAND
  {
   OVL_OFF=0,                  // 0 - Off
   OVL_LOW=1,                  // 1 - Low
   OVL_MID=2,                  // 2 - Medium
   OVL_FULL=3                  // 3 - Full
  };
//+------------------------------------------------------------------+
//| Pullback impulse origin                                          |
//+------------------------------------------------------------------+
enum ENUM_PB_ANCHOR
  {
   PB_ANCHOR_BOX_OPPOSITE=0,   // 0 - Opposite box edge
   PB_ANCHOR_BOX_EDGE=1,       // 1 - Breakout box edge
   PB_ANCHOR_DAY_EXTREME=2     // 2 - Day extreme
  };
//+------------------------------------------------------------------+
//| Fake breakout reference                                          |
//+------------------------------------------------------------------+
enum ENUM_FAKEBO_REF
  {
   FAKEBO_REF_ENTRY=0,         // 0 - Entry price
   FAKEBO_REF_BOX=1            // 1 - Box edge
  };

//--- 1. Risk Management & Lot Sizing
input group "=== 1. Risk Management & Lot Sizing ==="
input ulong                InpMagicNumber          = 20261117;             // Magic number
input string               InpTradeComment         = "RF-Breakout v1.54";  // Order comment
input ENUM_LOT_CALC_METHOD InpLotMethod            = LOT_METHOD_MAX_DD;    // Lot sizing method
input ENUM_RISK_BASE       InpRiskBase             = RISK_BASE_STARTING_BAL;// Capital used for risk
input double               InpCustomBalance        = 25000.0;              // Custom balance ($)
input double               InpRiskPercent          = 0.25;                 // Risk per trade (%)
input double               InpFixedLot             = 0.01;                 // Fixed lot
input double               InpMaxLotCap            = 2.0;                  // Maximum lot
input double               InpRR_Ratio             = 3.0;                  // Reward/risk ratio (TP = SL x ratio)

input double               InpTargetMaxDDPercent   = 9.0;                  // Max drawdown from peak (%) - stops the EA
input bool                 InpEnableDailyDDProt    = true;                 // Enable daily drawdown protection
input ENUM_DD_BASE         InpDailyDDBase          = DD_BASE_STARTING_EQUITY;// Daily drawdown reference
input double               InpMaxDailyDDPercent    = 4.0;                  // Max daily drawdown (%)

//--- 2. Range Filter (500-Bar) & Regime
input group "=== 2. Range Filter (500-Bar) & Regime ==="
input int                  InpRF_Period            = 29;                   // Range Filter: ATR period
input double               InpRF_Multiplier        = 2.5;                  // Range Filter: multiplier
input int                  InpRF_WarmupBars        = 500;                  // Range Filter: warm-up bars
input ENUM_TIMEFRAMES      InpRF_TF                = PERIOD_M15;           // Range Filter / signal timeframe
input bool                 InpAllowBuy             = true;                 // Allow buys
input bool                 InpAllowSell            = true;                 // Allow sells

input ENUM_TIMEFRAMES      InpRegime_TF            = PERIOD_H1;            // Regime: timeframe
input int                  InpRegime_Period        = 14;                   // Regime: ADX / ER period
input bool                 InpRequireDirectional   = true;                 // Regime: require directional DI
input bool                 InpRequireDI_OnER       = true;                 // Regime: require DI in ER mode
input double               InpMinMarketATR         = 0.0;                  // Minimum market ATR (0 = off)

input ENUM_REGIME_FILTER    InpBuyRegime           = REGIME_KAUFMAN_ER;    // Buy regime filter
input ENUM_ADAPTIVE_ER_MODE InpAdaptiveBuyER       = ADAPT_TURBULENCE_ATR; // Adaptive buy ER mode
input double               InpBuy_ER_MidVol        = 0.18;                 // Buy ER threshold - mid volatility
input double               InpBuy_ER_HighVol       = 0.22;                 // Buy ER threshold - high volatility
input double               InpLowVolATR_Thresh     = 3.0;                  // Low volatility ATR threshold
input double               InpHighVolATR_Thresh    = 5.8;                  // High volatility ATR threshold
input double               InpBuy_ADX_Min          = 18.0;                 // Buy: minimum ADX

input ENUM_REGIME_FILTER   InpSellRegime           = REGIME_ADX_RISING;    // Sell regime filter
input double               InpSell_ADX_Min         = 20.0;                 // Sell: minimum ADX
input double               InpSell_ER_Min          = 0.20;                 // Sell: minimum ER

input bool                 InpUseMacroD1Filter     = true;                 // Use D1 EMA macro filter
input int                  InpMacroD1_SlowEMA      = 100;                  // D1 slow EMA period
input double               InpBelowD1_BuyER_Min    = 0.24;                 // Below D1 EMA: minimum buy ER
input double               InpAboveD1_SellADX_Min  = 24.0;                 // Above D1 EMA: minimum sell ADX

//--- 3. Breakout Box Configuration
input group "=== 3. Breakout Box Configuration ==="
input ENUM_RANGE_MODE      InpRangeMode            = MODE_PREV_SESSION;    // Box mode
input double               InpMaxBreakoutDistATR   = 3.0;                  // Max breakout distance (x ATR)
input bool                 InpUseBoxATRFilter      = true;                 // Filter box size in ATR
input double               InpMinBoxATR            = 2.1;                  // Minimum box size (x ATR)
input int                  InpMinBoxPoints         = 0;                    // Minimum box size (points, 0 = off)
input double               InpMaxBoxATR            = 99.0;                 // Maximum box size (x ATR)
input double               InpLowVolMaxBoxATR      = 4.5;                  // Max box size in low volatility (x ATR)
input ENUM_SESSION_TARGET  InpTargetSession        = SESS_ASIA;            // Session used for the box
input int                  InpAsiaStartHour        = 1;                    // Asia start hour (server)
input int                  InpAsiaEndHour          = 8;                    // Asia end hour (server)
input int                  InpLondonStartHour      = 9;                    // London start hour (server)
input int                  InpLondonEndHour        = 16;                   // London end hour (server)
input int                  InpUSStartHour          = 15;                   // US start hour (server)
input int                  InpUSEndHour            = 22;                   // US end hour (server)
input int                  InpH4_LookbackBars      = 3;                    // H4 box: lookback bars
input ENUM_TIMEFRAMES      InpATH_TF               = PERIOD_D1;            // ATH box: timeframe
input int                  InpATH_Bars             = 500;                  // ATH box: bars

input int                  InpPriceChannelPeriod   = 20;                     // [TEST 1] Price Channel Period
input ENUM_TIMEFRAMES      InpPriceChannelTF       = PERIOD_M15;             // [TEST 1] Price Channel Time Frame
input double               InpVolatilityFilterMult = 1.5;                    // [TEST 1] Volatility Breakout Filter (Current ATR > Fast ATR * Mult)

input int                  InpEntryDelayMins       = 1;                      // [TEST 2] First trade entry delay (ORB delay)

//--- 4. Trading Windows & Flat Closures
input group "=== 4. Trading Windows & Flat Closures ==="
input bool                 InpUseTradeWindow       = true;                 // Restrict entries to trading window
input int                  InpTradeStartHour       = 8;                    // Trading window start hour
input int                  InpTradeEndHour         = 19;                   // Trading window end hour
input int                  InpCooldownMins         = 1;                    // Cooldown between trades (min)

input bool                 InpSkipYearEnd          = true;                 // Skip year-end holidays
input int                  InpYearEndStartDay      = 15;                   // December pause start day
input int                  InpNewYearEndDay        = 6;                    // January resume day

input bool                 InpEnableEODFlat        = true;                 // Close all at end of day
input int                  InpEODCloseHour         = 20;                   // End-of-day close hour
input int                  InpEODCloseMinute       = 45;                   // End-of-day close minute
input bool                 InpEnableFridayFlat     = true;                 // Close all on Friday
input int                  InpFridayCloseHour      = 21;                   // Friday close hour
input int                  InpFridayCloseMinute    = 30;                   // Friday close minute
input bool                 InpSwapProtection       = true;                 // Close before swap time
input int                  InpSwapCloseHour        = 23;                   // Swap close hour
input int                  InpSwapCloseMinute      = 55;                   // Swap close minute

//--- 5. NFP, News Filter & Crash Protection
input group "=== 5. NFP, News Filter & Crash Protection ==="
input bool                 InpEnableNFP_Filter       = false;              // Enable NFP filter
input bool                 InpAutoGMT                = true;               // Automatic GMT offset
input int                  InpGMT_OFFSET_Winter      = 2;                  // Server GMT offset - winter
input int                  InpGMT_OFFSET_Summer      = 3;                  // Server GMT offset - summer
input bool                 InpNFP_CloseOpenTrades    = true;               // NFP: close open positions
input bool                 InpNFP_ClosePendingOrders = true;               // NFP: delete pending orders
input int                  InpNFP_MinutesBefore      = 120;                // NFP: minutes before
input int                  InpNFP_MinutesAfter       = 120;                // NFP: minutes after
input bool                 InpCrashProtection        = false;              // Enable crash protection
input double               InpCrashH1_ATR_Mult       = 4.0;                // Crash: H1 candle size (x ATR)
//--- v1.46: US CPI filter (8:30 New York time)
input bool                 InpEnableCPI_Filter       = false;   // [v1.46] US CPI filter
input bool                 InpCPI_CloseOpenTrades    = true;    // [v1.46] Close open positions before CPI
input int                  InpCPI_MinutesBefore      = 100;     // [v1.46] Minutes before release
input int                  InpCPI_MinutesAfter       = 60;      // [v1.46] Minutes after release
input int                  InpNewsServerMinusET      = 7;       // [v1.46] Server time minus New York time (FTMO = 7)

//--- 6. Advanced Trailing & Exit Strategies
input group "=== 6. Advanced Trailing & Exit Strategies ==="
input bool                 InpUseBufferATR         = false;                // Breakout buffer in ATR (else points)
input int                  InpBufferPoints         = 30;                   // Breakout buffer (points)
input double               InpBufferATR            = 0.20;                 // Breakout buffer (x ATR)

input int                  InpMaxTradesPerBox      = 1;                    // Max trades per box
input double               InpMinSL_ATR            = 1.0;                  // Minimum stop (x ATR)
input double               InpMaxSL_ATR            = 3.0;                  // Maximum stop (x ATR)

input bool                 InpPercentagePipsMode   = false;                  // [TEST 3] Percentage Pips Mode (1 pip = 0.0001 * Price)
input bool                 InpUseFiboTP            = false;                  // [TEST 3] Fibonacci TP Close
input double               InpFiboTP1_Level        = 1.618;                  // [TEST 3] Fibo Extension Level for Partial Close
input double               InpFiboTP1_ClosePct     = 50.0;                   // [TEST 3] Percentage of volume to close at Fibo TP1

input bool                 InpUseMagicTrailSL      = false;                // Use fixed-distance trailing stop
input int                  InpMagicTrailPoints     = 125;                  // Fixed trailing distance (points)
input bool                 InpUseTrailingTP        = false;                // Use trailing take profit
input int                  InpTrailingTP_TriggerPts = 100;                 // Trailing TP trigger (points)
input int                  InpTrailingTP_DistPts   = 100;                  // Trailing TP distance (points)

input bool                 InpUseTrailingBE        = true;                 // Move stop to break-even at 1R
input double               InpBE_ATR_Mult          = 0.15;                 // Break-even offset (x ATR)
input bool                 InpUseTrailingStop      = true;                 // Use ATR trailing stop from 1.5R
input double               InpTrailATR_Mult        = 2.0;                  // Trailing distance (x ATR)
input double               InpTrailStepATR         = 0.25;                 // Trailing step (x ATR)

//--- v1.46: fake breakout filter (exit if the entry bar closes against the trade)
input ENUM_FAKEBO_LEVEL    InpFakeBOLevel          = FAKEBO_OFF;       // [v1.46] Fake breakout: OFF / Low=M5 / Medium=M5+M15 / High=+H1
input ENUM_FAKEBO_REF      InpFakeBORef            = FAKEBO_REF_ENTRY; // [v1.46] Reference: entry price or box edge
input double               InpFakeBOTolATR         = 0.0;              // [v1.46] Tolerance (x ATR) before cutting
input bool                 InpFakeBOBeforeBEOnly   = true;             // [v1.46] Only while the stop is not at break-even

//--- v1.47: virtual stop orders (held by the EA, invisible to the broker)
input ENUM_ENTRY_MODE      InpEntryMode            = ENTRY_CLOSE;      // [v1.47] Entry: 0 = M15 close beyond box / 1 = virtual stop / 2 = Fibonacci pullback
input double               InpVirtSL_ATR           = 1.5;              // [v1.47] Virtual-mode stop (x M15 ATR), independent of box size
input double               InpVirtMaxChaseATR      = 0.30;             // [v1.47] No entry if price is already beyond the level by more than X ATR
input bool                 InpVirtDrawLevels       = true;             // [v1.47] Draw virtual levels on chart
//--- v1.48: Fibonacci pullback entry after the breakout (InpEntryMode = 2)
input ENUM_PB_ANCHOR       InpPBAnchor             = PB_ANCHOR_BOX_OPPOSITE; // [v1.48] Impulse origin: 0 = opposite box edge / 1 = broken edge / 2 = day extreme
input double               InpPBEntryFib           = 0.50;             // [v1.48] Entry level (impulse retracement: 0.382 / 0.5 / 0.618)
input double               InpPBStopFib            = 0.786;            // [v1.48] Stop (retracement: 0.786; 1.0 = impulse origin)
input double               InpPBTargetExt          = 1.272;            // [v1.48] Target (extension from origin: 1.0 = back to extreme / 1.272 / 1.618)
input int                  InpPBMaxBars            = 8;                // [v1.48] Cancel if not filled after N M15 bars
//--- v1.49: session box construction and breakout confirmation
input ENUM_BOX_SOURCE      InpBoxSource            = BOX_WICKS;        // [v1.49] Box: 0 = wicks (high / low) / 1 = bodies (open / close)
input double               InpBoxExpandPct         = 0.0;              // [v1.49] Expand (+) or shrink (-) the box by X % of its height on each side
input ENUM_BOX_TF          InpBoxTF                = BTF_M15;          // [v1.49] Bars used to build the box: M15 / M30 / H1 / H4
input ENUM_BOX_TF          InpConfirmTF            = BTF_M15;          // [v1.49] Close that confirms the breakout: M15 / M30 / H1 / H4
//--- v1.50: relations between the Asia box (A) and other boxes: previous day (D), last 3 H4 bars (H4), previous week (W)
input ENUM_REL_RULE        InpRelDayBreak          = REL_IGNORE;       // [v1.50] Cross: entry is also beyond previous day (D)  0 ignore / 1 require / 2 exclude
input ENUM_REL_RULE        InpRelH4Break           = REL_IGNORE;       // [v1.50] Cross: entry is also beyond the H4 box       0 / 1 / 2
input ENUM_OVERLAP_BAND    InpRelOverlapBand       = OVL_OFF;          // [v1.50] Overlap of A with D: 0 off / 1 below 50 % / 2 50-99 % / 3 100 % (A inside D)
input double               InpRelObstacleR         = 0.0;              // [v1.50] Obstacle: reject if a D / H4 / W edge lies less than X R ahead of entry (0 = off)
input ENUM_REL_RULE        InpRelBounce            = REL_IGNORE;       // [v1.50] Bounce on a D or H4 edge before the breakout       0 / 1 / 2
input int                  InpRelBounceBars        = 8;                // [v1.50] Bounce: number of M15 bars checked before entry
input double               InpRelBounceTolATR      = 0.10;             // [v1.50] Bounce: tolerance around the edge (x ATR)
//--- v1.51: risk scaling depending on whether the Asia box lies inside the previous day
input double               InpRiskMultInside       = 1.0;              // [v1.51] Risk multiplier when A lies fully inside D (previous day)
input double               InpRiskMultOther        = 1.0;              // [v1.51] Risk multiplier otherwise

input bool                 InpUseVirtualExpiration = false;                // Close positions after a delay
input int                  InpVirtualExpMinutes    = 240;                  // Position lifetime (min)

//--- 7. Dynamic Slippage & News Spike Execution Shield
input group "=== 7. Dynamic Slippage & Spike Shield ==="
input bool                 InpUseDynamicSlippage   = true;                 // Dynamic slippage
input int                  InpBaseSlippagePts      = 20;                   // Base slippage (points)
input int                  InpMaxSlippagePts       = 50;                   // Max slippage (points)
input double               InpSlippageATR_Ratio    = 0.08;                 // Slippage as ATR ratio
input bool                 InpBlockSpikeEntry      = true;                 // Block entries on news spike candles
input double               InpMaxWickRatio         = 0.55;                 // Max wick ratio of signal candle
input double               InpMaxSpreadToATR_Pct   = 12.0;                 // Max spread (% of ATR)
input int                  InpMaxSpreadPoints      = 65;                   // Max spread (points)
input double               InpMaxCandleATR         = 2.2;                  // Max signal candle size (x ATR)

//--- 8. Adaptive Multi-Level Scaling (Continuation Pyramiding)
input group "=== 8. Adaptive Multi-Level Scaling (Pyramid) ==="
input bool                 InpEnableAdaptiveGrid   = true;                 // Enable adaptive grid
input int                  InpMaxGridLevels        = 2;                    // Grid: max levels
input double               InpGridStepATR          = 0.40;                 // Grid: step (x ATR)
input double               InpGridLotMult          = 1.00;                 // Grid: lot multiplier
input bool                 InpUnifyBasketTP        = true;                 // Grid: common basket TP
input bool                 InpStrictFIFO           = true;                   // FIFO-compliant trading mode

//--- 9. Cyan Dashboard & Telemetry Logs
input group "=== 9. Dashboard ==="
input bool                 InpShowDashboard        = true;                 // Show dashboard
input bool                 InpDrawBreakoutBox      = true;                 // Draw box on chart
input bool                 InpEnableSummaryLogs    = true;                 // Yearly summary in journal
input bool                 InpEnableMonthlyLogs    = false;                // Monthly summary in journal
input int                  InpDashX                = 12;                   // Dashboard X position
input int                  InpDashY                = 24;                   // Dashboard Y position

//--- Global Variables
int      hATR_RF;
int      hATR_Fast      = INVALID_HANDLE; // Dedicated handle for fast ATR (Donchian test 1)
int      hATR_H1        = INVALID_HANDLE;
int      hADX_Regime    = INVALID_HANDLE;
int      hEMA_D1_Slow   = INVALID_HANDLE;
datetime lastBarTime    = 0;
datetime lastManageM1   = 0;
int      g_fakeBOCloses  = 0;      // v1.46
bool     g_virtBuyArmed  = false;  // v1.47
bool     g_virtSellArmed = false;  // v1.47
double   g_virtBuyLevel  = 0.0;    // v1.47
double   g_virtSellLevel = 0.0;    // v1.47
double   g_virtATR       = 0.0;    // v1.47: ATR of the bar that armed the levels
double   g_virtBuffer    = 0.0;    // v1.47
int      g_virtEntries   = 0;      // v1.47
int      g_insideTrades = 0, g_otherTrades = 0;   // v1.51
int      g_relRejects[5];          // v1.50: rejections per rule (D cross, H4 cross, overlap, obstacle, bounce)
bool     g_pbActive      = false;  // v1.48: waiting for a pullback
int      g_pbSide        = 0;
double   g_pbAnchor      = 0.0;    // impulse origin
double   g_pbExtreme     = 0.0;    // impulse extreme (updated while waiting)
double   g_pbEntry       = 0.0, g_pbSL = 0.0, g_pbTP = 0.0;
double   g_pbATR         = 0.0, g_pbBuffer = 0.0;
datetime g_pbSetupTime   = 0;
double   g_pbBoxHigh     = 0.0, g_pbBoxLow = 0.0;
int      g_pbSetups      = 0, g_pbEntries = 0, g_pbTimeouts = 0;
double   g_forcedTPPrice = 0.0;    // v1.48: forced target for the next entry
double   g_fakeBOPnL     = 0.0;    // v1.46: P&L of positions cut by the filter
int      g_cpiPauses     = 0;      // v1.46
datetime g_lastCPIDay    = 0;      // v1.46
datetime lastTradeTime  = 0;
datetime lastDashUpdate = 0;

double   tradedBoxHigh   = 0;
double   tradedBoxLow    = 0;
int      tradesOnCurrBox = 0;
double   initialBalance  = 0;
double   dailyStartRef   = 0;
double   dailyStartEqu   = 0;
double   dailyClosedPnL  = 0;
int      dailyTradesCnt  = 0;
int      lastDayOfYear   = -1;
bool     globalStopHit   = false;
double   g_maxPeakEquity = 0.0;

int      currentBasketSide   = 0;
int      currentGridLevel    = 0;
double   lastLevelEntryPrice = 0.0;
double   primarySLPrice      = 0.0;
double   primarySLDist       = 0.0;
double   primaryLotSize      = 0.0;
int      lastAppliedSlippage = 20;

bool     g_dashVisible     = true;
bool     g_isOptimization  = false;
string   g_engineState     = "READY";
double   g_lastATR         = 0.0;
double   g_lastBoxATR      = 0.0;
double   g_lastDynER       = 0.18;
double   g_lastDynADX      = 20.0;
double   g_liveER          = 0.0;
double   g_liveADX         = 0.0;
bool     g_d1Bullish       = true;
int      g_lastRFDir       = 0;

// Telemetry counters
double   lastEntryBoxATR   = 0;
int      lastEntrySide     = 0;
int      lastEntryYear     = 0;
datetime lastEntryTime     = 0;

double   pnlBuy = 0, pnlSell = 0;
int      cntBuy = 0, cntSell = 0;
int      cntWins = 0, cntLosses = 0;
ulong    totalHoldSeconds = 0;

double   pnlYear[10];
int      cntYear[10];
double   pnlMonth[10][12];
int      cntMonth[10][12];
double   pnlSmallBox = 0, pnlMidBox = 0, pnlLargeBox = 0;
int      cntSmallBox = 0, cntMidBox = 0, cntLargeBox = 0;

struct BreakoutBox
{
   double   high;
   double   low;
   bool     valid;
   string   label;
   datetime endTime;
};
BreakoutBox g_currentBox = {0, 0, false, "ASIA", 0};

#define DASH_PREFIX "RF_DASH_"

//+------------------------------------------------------------------+
//| Forward Declarations                                             |
//+------------------------------------------------------------------+
void UpdateDailyReference();
void CheckSessionAndSwapExits();
void CheckVirtualExpirations();
void ManageOpenPositions();
void CheckAdaptiveGridScaling();
void UpdateDashboardUI();
void RefreshLiveTelemetry();
bool IsNFPDisturbanceNear();
bool IsCPIWindow();
bool PassBoxRelations(int side, const BreakoutBox &box, double entry, double slDist, double atr);
ENUM_TIMEFRAMES BoxTFToPeriod(ENUM_BOX_TF tf);
void CheckFakeBreakout();
bool IsStockCrashCondition();
bool CheckMarketStabilization();
bool IsInsideTradingHours();
int  CountOpenPositions();
void DrawBoxOnChart(BreakoutBox &box);
bool CheckRiskLimits(const BreakoutBox &box);
bool CalculateRangeFilter(int shift, double &filt, double &upper, double &lower, int &dir);
double GetDynamicBuyERThreshold(double currentATR, double boxSizeATR);
void UpdateDynamicSlippage(double currentATR);
bool IsNewsSpikeCandle(int side, double currentATR);
bool CheckSideRegime(int side, ENUM_REGIME_FILTER mode, double minADX, double minER);
double CalculateLotSize(double slDistancePrice);
double LossPerLot(double slDistancePrice);
double NormalizeLot(double lots);
void MoveAllPositionsSL(double newSL);
void CloseAllPositions(string reason="");
void CreateDashboardUI();
void SetDashText(string name, string text, color col = clrNONE);
void CreateDashRect(string name, int x, int y, int w, int h, color bgCol, color brdCol);
void CreateDashLabel(string name, int x, int y, string text, int fontSize, color col, string fontName = "Consolas");
void CheckBreakoutEntry(int side, const BreakoutBox &box, double buffer, double currentATR, const MqlDateTime &dtNow, double forcedSLDist);
void CheckVirtualTrigger();
void ArmPullback(int side, const BreakoutBox &box, double buffer, double currentATR);
void UpdatePullbackLevels();
void CheckPullbackTrigger();
void CancelPullback(string why);
void DrawVirtualLevels();
int  GetGMTOffset();
bool IsYearEndHoliday();


//+------------------------------------------------------------------+
//| Expert initialization: indicator handles, counters, dashboard    |
//+------------------------------------------------------------------+
int OnInit()
{
   //--- 1. Trade object settings
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(InpBaseSlippagePts);
   lastAppliedSlippage = InpBaseSlippagePts;

   //--- 2. Reset statistics counters
   ArrayInitialize(pnlYear, 0.0);
   ArrayInitialize(g_relRejects, 0);
   ArrayInitialize(cntYear, 0);
   ArrayInitialize(pnlMonth, 0.0);
   ArrayInitialize(cntMonth, 0);
   
   //--- 3. Create indicator handles
   hATR_RF = iATR(_Symbol, InpRF_TF, InpRF_Period);
   if(hATR_RF == INVALID_HANDLE) return(INIT_FAILED);

   hATR_Fast = iATR(_Symbol, InpPriceChannelTF, 5);
   if(hATR_Fast == INVALID_HANDLE) return(INIT_FAILED);

   hATR_H1 = iATR(_Symbol, PERIOD_H1, 14);
   if(hATR_H1 == INVALID_HANDLE) return(INIT_FAILED);

   hADX_Regime = iADX(_Symbol, InpRegime_TF, InpRegime_Period);
   if(hADX_Regime == INVALID_HANDLE) return(INIT_FAILED);

   if(InpUseMacroD1Filter)
   {
      hEMA_D1_Slow = iMA(_Symbol, PERIOD_D1, InpMacroD1_SlowEMA, 0, MODE_EMA, PRICE_CLOSE);
      if(hEMA_D1_Slow == INVALID_HANDLE) return(INIT_FAILED);
   }

   //--- 4. Account references and dashboard
   initialBalance   = AccountInfoDouble(ACCOUNT_BALANCE);
   dailyStartRef    = initialBalance;
   dailyStartEqu    = AccountInfoDouble(ACCOUNT_EQUITY);
   g_maxPeakEquity  = AccountInfoDouble(ACCOUNT_EQUITY);
   g_isOptimization = (bool)MQLInfoInteger(MQL_OPTIMIZATION);
   g_dashVisible    = (InpShowDashboard && !g_isOptimization);

   if(g_dashVisible)
   {
      RefreshLiveTelemetry();
      CreateDashboardUI();
      UpdateDashboardUI();
   }

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom optimization criterion                                    |
//+------------------------------------------------------------------+
double OnTester()
{
   double netProfit = TesterStatistics(STAT_PROFIT);
   double pf        = TesterStatistics(STAT_PROFIT_FACTOR);
   double maxDDPct  = TesterStatistics(STAT_EQUITY_DDREL_PERCENT);
   double trades    = TesterStatistics(STAT_TRADES);
   if(trades < 50 || netProfit <= 0.0) return 0.0;
   double ddFactor  = MathMax(0.10, 1.0 - (maxDDPct / 100.0));
   return MathMax(0.0, netProfit * MathMin(pf, 3.5) * ddFactor);
}

//+------------------------------------------------------------------+
//| Expert deinitialization: release handles, print statistics       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   IndicatorRelease(hATR_RF);
   if(hATR_Fast != INVALID_HANDLE)    IndicatorRelease(hATR_Fast);
   if(hATR_H1 != INVALID_HANDLE)      IndicatorRelease(hATR_H1);
   if(hADX_Regime != INVALID_HANDLE)  IndicatorRelease(hADX_Regime);
   if(hEMA_D1_Slow != INVALID_HANDLE) IndicatorRelease(hEMA_D1_Slow);
   ObjectsDeleteAll(0, "RF_BOX_");
   ObjectsDeleteAll(0, "RF_VIRT_");
   ObjectsDeleteAll(0, DASH_PREFIX);

   if(InpEnableSummaryLogs)
   {
      int totalTr = cntBuy + cntSell;
      double winRate = (totalTr > 0) ? ((double)cntWins / totalTr) * 100.0 : 0.0;
      Print("=== DIAGNOSTIC REPORT: RANGEFILTER_MULTIBREAKOUT v1.54 ===");
      PrintFormat("OVERALL      -> Total: %d trades | Net: %.2f $ | WinRate: %.1f%% (%d W / %d L)",
                  totalTr, pnlBuy + pnlSell, winRate, cntWins, cntLosses);
      PrintFormat("v1.46        -> Fake breakouts cut: %d (P&L at exit %.2f $) | CPI pause days: %d",
                  g_fakeBOCloses, g_fakeBOPnL, g_cpiPauses);
      PrintFormat("v1.47        -> Entry mode: %s | virtual stop entries: %d",
                  InpEntryMode == ENTRY_VIRTUAL_STOP ? "virtual stop" : (InpEntryMode == ENTRY_PULLBACK_FIB ? "Fibonacci pullback" : "M15 close"), g_virtEntries);
      PrintFormat("v1.51        -> Trades with box inside previous day: %d | other: %d (counted only if a multiplier differs from 1)",
                  g_insideTrades, g_otherTrades);
      PrintFormat("v1.50        -> Rejections per rule: D cross %d | H4 cross %d | overlap %d | obstacle %d | bounce %d",
                  g_relRejects[0], g_relRejects[1], g_relRejects[2], g_relRejects[3], g_relRejects[4]);
      PrintFormat("v1.49        -> Box: %s, expanded by %.1f %% | bars %s | confirmation %s",
                  InpBoxSource == BOX_BODIES ? "bodies" : "wicks", InpBoxExpandPct,
                  EnumToString(BoxTFToPeriod(InpBoxTF)), EnumToString(BoxTFToPeriod(InpConfirmTF)));
      PrintFormat("v1.48        -> Pullbacks armed: %d | filled: %d (%.0f %%) | expired: %d",
                  g_pbSetups, g_pbEntries, g_pbSetups > 0 ? 100.0 * g_pbEntries / g_pbSetups : 0.0, g_pbTimeouts);
   }
}

//+------------------------------------------------------------------+
//| Chart events: dashboard [X] button                               |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id == CHARTEVENT_OBJECT_CLICK && sparam == DASH_PREFIX + "BTN_CLOSE")
   {
      g_dashVisible = false;
      ObjectsDeleteAll(0, DASH_PREFIX);
      ChartRedraw(0);
   }
}

//+------------------------------------------------------------------+
//| Trade transactions: closed-deal statistics                       |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction &trans, const MqlTradeRequest &request, const MqlTradeResult &result)
{
   if(trans.type == TRADE_TRANSACTION_DEAL_ADD)
   {
      ulong dealTicket = trans.deal;
      if(HistoryDealSelect(dealTicket))
      {
         if(HistoryDealGetInteger(dealTicket, DEAL_MAGIC) == (long)InpMagicNumber &&
            HistoryDealGetInteger(dealTicket, DEAL_ENTRY) == DEAL_ENTRY_OUT)
         {
            double net = HistoryDealGetDouble(dealTicket, DEAL_PROFIT)
                       + HistoryDealGetDouble(dealTicket, DEAL_SWAP)
                       + HistoryDealGetDouble(dealTicket, DEAL_COMMISSION);

            if(lastEntrySide == 1)       { pnlBuy  += net; cntBuy++; }
            else if(lastEntrySide == -1) { pnlSell += net; cntSell++; }

            if(net >= 0.0) cntWins++;
            else           cntLosses++;

            dailyClosedPnL += net;
            datetime exitTime = (datetime)HistoryDealGetInteger(dealTicket, DEAL_TIME);
            if(lastEntryTime > 0 && exitTime >= lastEntryTime)
               totalHoldSeconds += (ulong)(exitTime - lastEntryTime);
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Reset daily references on a new day                              |
//+------------------------------------------------------------------+
void UpdateDailyReference()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   if(dt.day_of_year != lastDayOfYear)
   {
      lastDayOfYear  = dt.day_of_year;
      dailyStartRef  = AccountInfoDouble(ACCOUNT_BALANCE);
      dailyStartEqu  = AccountInfoDouble(ACCOUNT_EQUITY);
      dailyClosedPnL = 0.0;
      dailyTradesCnt = 0;
   }
}

//+------------------------------------------------------------------+
//| Server GMT offset (winter / summer)                              |
//+------------------------------------------------------------------+
int GetGMTOffset()
{
   if(InpAutoGMT && !MQLInfoInteger(MQL_TESTER))
   {
      datetime serverTime = TimeCurrent();
      datetime gmtTime    = TimeGMT();
      return (int)MathRound((double)(serverTime - gmtTime) / 3600.0);
   }
   else
   {
      MqlDateTime dt;
      TimeToStruct(TimeCurrent(), dt);
      if(dt.mon >= 4 && dt.mon <= 10) return InpGMT_OFFSET_Summer;
      else                            return InpGMT_OFFSET_Winter;
   }
}

//+------------------------------------------------------------------+
//| True during the year-end holiday pause                           |
//+------------------------------------------------------------------+
bool IsYearEndHoliday()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   if((dt.mon == 12 && dt.day >= InpYearEndStartDay) || (dt.mon == 1 && dt.day <= InpNewYearEndDay))
      return true;
   return false;
}

//+------------------------------------------------------------------+
//| True inside the NFP window                                       |
//+------------------------------------------------------------------+
bool IsNFPDisturbanceNear()
{
   if(!InpEnableNFP_Filter) return false;
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   if(dt.day > 7 || dt.day_of_week != 5) return false;
   
   int currentOffset = GetGMTOffset();
   int nfpHour = 13 + currentOffset;
   
   datetime currentTime = TimeCurrent();
   datetime startOfDay = currentTime - (dt.hour * 3600 + dt.min * 60 + dt.sec);
   datetime nfpTime = startOfDay + nfpHour * 3600 + 30 * 60;
   
   return (currentTime >= nfpTime - (InpNFP_MinutesBefore * 60) && currentTime <= nfpTime + (InpNFP_MinutesAfter * 60));
}

//+------------------------------------------------------------------+
//| v1.46: US CPI release dates (source: BLS)                        |
//| Update every year. Release at 8:30 New York time.                |
//+------------------------------------------------------------------+
int g_cpiDates[] =
{
   20200114,20200213,20200311,20200410,20200512,20200610,20200714,20200812,20200911,20201013,20201112,20201210,
   20210113,20210210,20210310,20210413,20210512,20210610,20210713,20210811,20210914,20211013,20211110,20211210,
   20220112,20220210,20220310,20220412,20220511,20220610,20220713,20220810,20220913,20221013,20221110,20221213,
   20230112,20230214,20230314,20230412,20230510,20230613,20230712,20230810,20230913,20231012,20231114,20231212,
   20240111,20240213,20240312,20240410,20240515,20240612,20240711,20240814,20240911,20241010,20241113,20241211,
   20250115,20250212,20250312,20250410,20250513,20250611,20250715,20250812,20250911,20251024,20251218,
   20260113,20260213,20260311,20260410,20260512,20260610,20260714,20260812,20260911,20261014,20261110,20261210,
   20270113,20270211,20270310,20270413,20270512,20270610,20270714,20270811,20270914,20271014,20271110,20271210
};

//+------------------------------------------------------------------+
//| True inside the US CPI window                                    |
//+------------------------------------------------------------------+
bool IsCPIWindow()
{
   if(!InpEnableCPI_Filter) return false;
   MqlDateTime dt;
   datetime now = TimeCurrent();
   TimeToStruct(now, dt);
   int key = dt.year * 10000 + dt.mon * 100 + dt.day;
   bool found = false;
   for(int i = 0; i < ArraySize(g_cpiDates); i++)
      if(g_cpiDates[i] == key) { found = true; break; }
   if(!found) return false;

   datetime dayStart = now - (dt.hour * 3600 + dt.min * 60 + dt.sec);
   datetime cpiTime  = dayStart + (8 + InpNewsServerMinusET) * 3600 + 30 * 60;
   bool inWin = (now >= cpiTime - InpCPI_MinutesBefore * 60 && now <= cpiTime + InpCPI_MinutesAfter * 60);
   if(inWin && g_lastCPIDay != dayStart) { g_lastCPIDay = dayStart; g_cpiPauses++; }
   return inWin;
}

//+------------------------------------------------------------------+
//| Close a trade when the breakout fails                            |
//+------------------------------------------------------------------+
void CheckFakeBreakout()
{
   if(InpFakeBOLevel == FAKEBO_OFF) return;

   ENUM_TIMEFRAMES tfs[3] = { PERIOD_M5, PERIOD_M15, PERIOD_H1 };
   int nTF = (int)InpFakeBOLevel;

   double atr[];
   ArraySetAsSeries(atr, true);
   double tol = 0.0;
   if(InpFakeBOTolATR > 0.0 && CopyBuffer(hATR_RF, 0, 1, 1, atr) > 0) tol = atr[0] * InpFakeBOTolATR;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!posInfo.SelectByIndex(i) || posInfo.Magic() != InpMagicNumber || posInfo.Symbol() != _Symbol) continue;

      bool   isBuy = (posInfo.PositionType() == POSITION_TYPE_BUY);
      double openP = posInfo.PriceOpen();
      double sl    = posInfo.StopLoss();

      // Stop already at break-even or better: breakout validated
      if(InpFakeBOBeforeBEOnly && sl > 0.0)
      {
         if(isBuy  && sl >= openP) continue;
         if(!isBuy && sl <= openP) continue;
      }

      double ref = openP;
      if(InpFakeBORef == FAKEBO_REF_BOX)
      {
         if(isBuy  && tradedBoxHigh > 0.0) ref = tradedBoxHigh;
         if(!isBuy && tradedBoxLow  > 0.0) ref = tradedBoxLow;
      }

      datetime openTime = posInfo.Time();
      for(int k = 0; k < nTF; k++)
      {
         int shift = iBarShift(_Symbol, tfs[k], openTime, false);
         if(shift < 1) continue;                       // entry bar not closed yet
         double cl = iClose(_Symbol, tfs[k], shift);
         if(cl <= 0.0) continue;

         bool fake = isBuy ? (cl < ref - tol) : (cl > ref + tol);
         if(!fake) continue;

         double pnl = posInfo.Profit() + posInfo.Swap();
         ulong  tk  = posInfo.Ticket();
         if(trade.PositionClose(tk))
         {
            g_fakeBOCloses++;
            g_fakeBOPnL += pnl;
            if(!g_isOptimization)
               PrintFormat("FAKE BREAKOUT | %s | %s closed at %.2f against reference %.2f | exit at %.2f $",
                           isBuy ? "buy" : "sell", EnumToString(tfs[k]), cl, ref, pnl);
         }
         break;
      }
   }
}

//+------------------------------------------------------------------+
//| True when an abnormal H1 candle is detected                      |
//+------------------------------------------------------------------+
bool IsStockCrashCondition()
{
   if(!InpCrashProtection) return false;
   double atrH1[];
   ArraySetAsSeries(atrH1, true);
   if(CopyBuffer(hATR_H1, 0, 1, 1, atrH1) <= 0 || atrH1[0] <= 0) return false;

   double curH1Range = iHigh(_Symbol, PERIOD_H1, 0) - iLow(_Symbol, PERIOD_H1, 0);
   double prevH1Range = iHigh(_Symbol, PERIOD_H1, 1) - iLow(_Symbol, PERIOD_H1, 1);
   if(curH1Range > atrH1[0] * InpCrashH1_ATR_Mult || prevH1Range > atrH1[0] * InpCrashH1_ATR_Mult)
      return true;

   return false;
}

//+------------------------------------------------------------------+
//| Close positions older than the allowed lifetime                  |
//+------------------------------------------------------------------+
void CheckVirtualExpirations()
{
   if(!InpUseVirtualExpiration) return;
   datetime now = TimeCurrent();
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong ticket = OrderGetTicket(i);
      if(OrderGetInteger(ORDER_MAGIC) == (long)InpMagicNumber && OrderGetString(ORDER_SYMBOL) == _Symbol)
      {
         datetime setupTime = (datetime)OrderGetInteger(ORDER_TIME_SETUP);
         if(now - setupTime >= InpVirtualExpMinutes * 60)
            trade.OrderDelete(ticket);
      }
   }
}

//+------------------------------------------------------------------+
//| Number of positions opened by this EA                            |
//+------------------------------------------------------------------+
int CountOpenPositions()
{
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(posInfo.SelectByIndex(i) && posInfo.Magic() == InpMagicNumber && posInfo.Symbol() == _Symbol)
         count++;
   }
   return count;
}

//+------------------------------------------------------------------+
//| Close all positions and pending orders of this EA                |
//+------------------------------------------------------------------+
void CloseAllPositions(string reason="")
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(posInfo.SelectByIndex(i) && posInfo.Magic() == InpMagicNumber && posInfo.Symbol() == _Symbol)
         trade.PositionClose(posInfo.Ticket());
   }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong ticket = OrderGetTicket(i);
      if(OrderGetInteger(ORDER_MAGIC) == (long)InpMagicNumber && OrderGetString(ORDER_SYMBOL) == _Symbol)
         trade.OrderDelete(ticket);
   }
   currentGridLevel  = 0;
   currentBasketSide = 0;
}

//+------------------------------------------------------------------+
//| Drawdown limits and per-box trade quota                          |
//+------------------------------------------------------------------+
bool CheckRiskLimits(const BreakoutBox &box)
{
   //--- 1. Max drawdown from equity peak: stop the EA
   double curEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   if(curEquity > g_maxPeakEquity) g_maxPeakEquity = curEquity;

   if(InpTargetMaxDDPercent > 0.0 && g_maxPeakEquity > 0)
   {
      double totalDD = ((g_maxPeakEquity - curEquity) / g_maxPeakEquity) * 100.0;
      if(totalDD >= InpTargetMaxDDPercent)
      {
         globalStopHit = true;
         g_engineState = "STOPPED (Target Max DD)";
         CloseAllPositions();
         return false;
      }
   }

   //--- 2. Daily drawdown: pause for the day
   if(InpEnableDailyDDProt)
   {
      double dailyRef   = (InpDailyDDBase == DD_BASE_STARTING_BAL) ? dailyStartRef : dailyStartEqu;
      double currentVal = (InpDailyDDBase == DD_BASE_STARTING_BAL) ? AccountInfoDouble(ACCOUNT_BALANCE) : curEquity;
      
      if(dailyRef > 0 && ((dailyRef - currentVal) / dailyRef) * 100.0 >= InpMaxDailyDDPercent)
      {
         g_engineState = "PAUSED (Daily DD Limit)";
         CloseAllPositions(); 
         return false;
      }
   }

   //--- 3. New box: reset the trade quota
   if(MathAbs(box.high - tradedBoxHigh) > _Point || MathAbs(box.low - tradedBoxLow) > _Point)
   {
      tradedBoxHigh   = box.high;
      tradedBoxLow    = box.low;
      tradesOnCurrBox = 0;
   }

   //--- 4. Box quota already used
   if(tradesOnCurrBox >= InpMaxTradesPerBox)
   {
      g_engineState = "LOCKED (Box Quota Used)";
      return false;
   }

   return true;
}

//+------------------------------------------------------------------+
//| End-of-day, Friday and swap exits                                |
//+------------------------------------------------------------------+
void CheckSessionAndSwapExits()
{
   if(InpEnableNFP_Filter && IsNFPDisturbanceNear())
   {
      if(InpNFP_CloseOpenTrades) CloseAllPositions();
      return;
   }

   if(InpEnableCPI_Filter && IsCPIWindow())
   {
      if(InpCPI_CloseOpenTrades && CountOpenPositions() > 0) CloseAllPositions("CPI");
   }

   int openCnt = CountOpenPositions();
   if(openCnt == 0)
   {
      currentGridLevel  = 0;
      currentBasketSide = 0;
      return;
   }

   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);

   if(InpEnableFridayFlat && dt.day_of_week == 5 &&
      (dt.hour > InpFridayCloseHour || (dt.hour == InpFridayCloseHour && dt.min >= InpFridayCloseMinute)))
   {
      CloseAllPositions();
      g_engineState = "FRIDAY FLAT EXECUTED";
      return;
   }

   if(InpEnableEODFlat && (dt.hour > InpEODCloseHour || (dt.hour == InpEODCloseHour && dt.min >= InpEODCloseMinute)))
   {
      CloseAllPositions();
      g_engineState = "EOD FLAT EXECUTED";
      return;
   }

   if(InpSwapProtection && dt.hour == InpSwapCloseHour && dt.min >= InpSwapCloseMinute)
   {
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         if(posInfo.SelectByIndex(i) && posInfo.Magic() == InpMagicNumber && posInfo.Symbol() == _Symbol)
         {
            if(posInfo.Swap() < 0.0) trade.PositionClose(posInfo.Ticket());
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Adjust allowed slippage to volatility                            |
//+------------------------------------------------------------------+
void UpdateDynamicSlippage(double currentATR)
{
   if(!InpUseDynamicSlippage || currentATR <= 0.0)
   {
      lastAppliedSlippage = InpBaseSlippagePts;
      trade.SetDeviationInPoints(InpBaseSlippagePts);
      return;
   }
   double atrPoints = currentATR / _Point;
   int dynSlip = (int)MathRound(atrPoints * InpSlippageATR_Ratio);
   dynSlip = MathMax(InpBaseSlippagePts, MathMin(InpMaxSlippagePts, dynSlip));
   lastAppliedSlippage = dynSlip;
   trade.SetDeviationInPoints((ulong)dynSlip);
}

//+------------------------------------------------------------------+
//| Move the stop of every position                                  |
//+------------------------------------------------------------------+
void MoveAllPositionsSL(double newSL)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(posInfo.SelectByIndex(i) && posInfo.Magic() == InpMagicNumber && posInfo.Symbol() == _Symbol)
      {
         trade.PositionModify(posInfo.Ticket(), NormalizeDouble(newSL, _Digits), posInfo.TakeProfit());
      }
   }
}

//+------------------------------------------------------------------+
//| Add grid levels to the basket                                    |
//+------------------------------------------------------------------+
void CheckAdaptiveGridScaling()
{
   if(!InpEnableAdaptiveGrid || InpMaxGridLevels <= 1) return;
   if(currentGridLevel < 1 || currentGridLevel >= InpMaxGridLevels) return;

   int openCnt = CountOpenPositions();
   if(openCnt == 0) return;

   double curEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   double dailyRef = (InpDailyDDBase == DD_BASE_STARTING_BAL) ? dailyStartRef : dailyStartEqu;
   if(InpEnableDailyDDProt && dailyRef > 0 && ((dailyRef - curEquity) / dailyRef) * 100.0 >= InpMaxDailyDDPercent) return;

   double atrBuf[];
   ArraySetAsSeries(atrBuf, true);
   if(CopyBuffer(hATR_RF, 0, 1, 1, atrBuf) <= 0 || atrBuf[0] <= 0) return;
   double currentATR = atrBuf[0];

   UpdateDynamicSlippage(currentATR);

   if(currentBasketSide == 1)
   {
      double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      if(bid >= lastLevelEntryPrice + primarySLDist)
      {
         double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
         double lots = NormalizeLot(primaryLotSize * InpGridLotMult);
         if(lots <= 0.0) return;
         double tp = ask + (primarySLDist * InpRR_Ratio);
         
         if(trade.Buy(lots, _Symbol, ask, NormalizeDouble(primarySLPrice, _Digits), NormalizeDouble(tp, _Digits), InpTradeComment + "_Pyr"))
         {
            currentGridLevel++;
            lastLevelEntryPrice = ask;
            MoveAllPositionsSL(primarySLPrice);
         }
      }
   }
   else if(currentBasketSide == -1)
   {
      double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      if(ask <= lastLevelEntryPrice - primarySLDist)
      {
         double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
         double lots = NormalizeLot(primaryLotSize * InpGridLotMult);
         if(lots <= 0.0) return;
         double tp = bid - (primarySLDist * InpRR_Ratio);
         
         if(trade.Sell(lots, _Symbol, bid, NormalizeDouble(primarySLPrice, _Digits), NormalizeDouble(tp, _Digits), InpTradeComment + "_Pyr"))
         {
            currentGridLevel++;
            lastLevelEntryPrice = bid;
            MoveAllPositionsSL(primarySLPrice);
         }
      }
   }
}

//+------------------------------------------------------------------+
//| True when the signal candle looks like a news spike              |
//+------------------------------------------------------------------+
bool IsNewsSpikeCandle(int side, double currentATR)
{
   if(!InpBlockSpikeEntry) return false;
   double spreadPrice = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) * _Point;
   if(currentATR > 0.0 && (spreadPrice / currentATR) * 100.0 > InpMaxSpreadToATR_Pct) return true;

   double high1  = iHigh(_Symbol, InpRF_TF, 1);
   double low1   = iLow(_Symbol, InpRF_TF, 1);
   double open1  = iOpen(_Symbol, InpRF_TF, 1);
   double close1 = iClose(_Symbol, InpRF_TF, 1);
   double range1 = high1 - low1;
   if(range1 <= 0.0) return false;

   double upperWick = high1 - MathMax(open1, close1);
   double lowerWick = MathMin(open1, close1) - low1;

   if(side == 1  && (upperWick / range1) > InpMaxWickRatio) return true;
   if(side == -1 && (lowerWick / range1) > InpMaxWickRatio) return true;
   return false;
}

//+------------------------------------------------------------------+
//| Round a lot to the broker volume step and limits                 |
//+------------------------------------------------------------------+
double NormalizeLot(double lots)
{
   double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot  = MathMin(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX), InpMaxLotCap);
   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(lotStep <= 0.0) lotStep = minLot;
   if(lotStep <= 0.0 || lots <= 0.0) return 0.0;

   lots = MathFloor(lots / lotStep + 1e-9) * lotStep;
   if(lots < minLot) return 0.0;
   lots = MathMin(maxLot, lots);

   int volDigits = (int)MathMax(0, MathCeil(-MathLog10(lotStep) - 1e-9));
   return NormalizeDouble(lots, volDigits);
}

//+------------------------------------------------------------------+
//| Money lost per lot for a given stop distance                     |
//+------------------------------------------------------------------+
double LossPerLot(double slDistancePrice)
{
   double price = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(price <= 0.0 || slDistancePrice <= 0.0) return 0.0;
   double pnl = 0.0;
   if(!OrderCalcProfit(ORDER_TYPE_BUY, _Symbol, 1.0, price, price - slDistancePrice, pnl))
      return 0.0;
   return MathAbs(pnl);
}

//+------------------------------------------------------------------+
//| Lot size from risk percent and stop distance                     |
//+------------------------------------------------------------------+
double CalculateLotSize(double slDistancePrice)
{
   //--- 1. Fixed lot mode
   if(InpLotMethod == LOT_METHOD_FIXED || InpRiskPercent <= 0) return InpFixedLot;

   //--- 2. Capital used as risk base
   double baseCapital = AccountInfoDouble(ACCOUNT_BALANCE);
   if(InpRiskBase == RISK_BASE_CURRENT_EQUITY)      baseCapital = AccountInfoDouble(ACCOUNT_EQUITY);
   else if(InpRiskBase == RISK_BASE_STARTING_BAL)   baseCapital = dailyStartRef;
   else if(InpRiskBase == RISK_BASE_CUSTOM_BAL)     baseCapital = InpCustomBalance;

   if(baseCapital <= 0) baseCapital = AccountInfoDouble(ACCOUNT_BALANCE);

   //--- 3. Money at risk and loss per lot
   double riskMoney  = baseCapital * (InpRiskPercent / 100.0);
   double lossPerLot = LossPerLot(slDistancePrice);
   if(riskMoney <= 0.0 || lossPerLot <= 0.0)
   {
      PrintFormat("LOT | cannot compute (stop=%.5f, loss/lot=%.2f): trade rejected", slDistancePrice, lossPerLot);
      return 0.0;
   }

   //--- 4. Lot rounding, minimum lot guard
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double lots   = NormalizeLot(riskMoney / lossPerLot);

   // Never round up to the minimum lot if that exceeds 1.5x the intended risk
   if(lots <= 0.0)
   {
      if(minLot * lossPerLot > riskMoney * 1.5)
      {
         PrintFormat("LOT | minimum lot %.2f = %.2f $ risk > 1.5 x %.2f $: trade rejected",
                     minLot, minLot * lossPerLot, riskMoney);
         return 0.0;
      }
      lots = NormalizeLot(minLot);
   }

   PrintFormat("LOT | stop=%.5f | loss/lot=%.2f $ | target risk=%.2f $ | lots=%.2f | actual risk=%.2f $",
               slDistancePrice, lossPerLot, riskMoney, lots, lots * lossPerLot);
   return lots;
}

//+------------------------------------------------------------------+
//| Buy ER threshold adapted to volatility                           |
//+------------------------------------------------------------------+
double GetDynamicBuyERThreshold(double currentATR, double boxSizeATR)
{
   if(InpAdaptiveBuyER == ADAPT_OFF) return InpBuy_ER_HighVol;
   if(InpAdaptiveBuyER == ADAPT_TURBULENCE_ATR) return (currentATR >= InpHighVolATR_Thresh) ? InpBuy_ER_HighVol : InpBuy_ER_MidVol;
   if(InpAdaptiveBuyER == ADAPT_BOX_REGIME) return (boxSizeATR <= 4.5) ? InpBuy_ER_MidVol : InpBuy_ER_HighVol;
   return InpBuy_ER_HighVol;
}

//+------------------------------------------------------------------+
//| Apply a relation rule (ignore / require / reject)                |
//+------------------------------------------------------------------+
bool RuleOK(ENUM_REL_RULE rule, bool cond)
{
   if(rule == REL_REQUIRE) return cond;
   if(rule == REL_EXCLUDE) return !cond;
   return true;
}

//+------------------------------------------------------------------+
//| Relation filters between the box and D1 / H4 levels              |
//+------------------------------------------------------------------+
bool PassBoxRelations(int side, const BreakoutBox &box, double entry, double slDist, double atr)
{
   bool anyRule = (InpRelDayBreak != REL_IGNORE || InpRelH4Break != REL_IGNORE || InpRelOverlapBand != OVL_OFF ||
                   InpRelObstacleR > 0.0 || InpRelBounce != REL_IGNORE);
   if(!anyRule) return true;

   double dayHigh = iHigh(_Symbol, PERIOD_D1, 1), dayLow = iLow(_Symbol, PERIOD_D1, 1);       // previous day
   double weekHigh = iHigh(_Symbol, PERIOD_W1, 1), weekLow = iLow(_Symbol, PERIOD_W1, 1);       // semaine precedente
   int h4HighIdx = iHighest(_Symbol, PERIOD_H4, MODE_HIGH, InpH4_LookbackBars, 1);
   int h4LowIdx = iLowest (_Symbol, PERIOD_H4, MODE_LOW,  InpH4_LookbackBars, 1);
   double h4High = (h4HighIdx >= 0) ? iHigh(_Symbol, PERIOD_H4, h4HighIdx) : 0.0;
   double h4Low = (h4LowIdx >= 0) ? iLow (_Symbol, PERIOD_H4, h4LowIdx) : 0.0;
   if(dayHigh <= 0.0 || dayLow <= 0.0 || h4High <= 0.0 || h4Low <= 0.0) return true;

   // 1. Previous-day cross
   bool beyondJ = (side == 1) ? (entry > dayHigh) : (entry < dayLow);
   if(!RuleOK(InpRelDayBreak, beyondJ)) { g_relRejects[0]++; return false; }

   // 2. H4 box cross
   bool beyondH4 = (side == 1) ? (entry > h4High) : (entry < h4Low);
   if(!RuleOK(InpRelH4Break, beyondH4)) { g_relRejects[1]++; return false; }

   // 3. Overlap of A with D (share of A's height inside D)
   if(InpRelOverlapBand != OVL_OFF)
   {
      double boxHeight = box.high - box.low;
      double overlap = MathMax(0.0, MathMin(box.high, dayHigh) - MathMax(box.low, dayLow));
      double pct = (boxHeight > 0.0) ? 100.0 * overlap / boxHeight : 0.0;
      bool ok = (InpRelOverlapBand == OVL_LOW)  ? (pct < 50.0) :
                (InpRelOverlapBand == OVL_MID)  ? (pct >= 50.0 && pct < 99.999) :
                                                  (pct >= 99.999);
      if(!ok) { g_relRejects[2]++; return false; }
   }

   // 4. Obstacle: nearest edge ahead of entry
   if(InpRelObstacleR > 0.0 && slDist > 0.0)
   {
      double aheadLevels[6] = { dayHigh, dayLow, h4High, h4Low, weekHigh, weekLow };
      double nearest = DBL_MAX;
      for(int k = 0; k < 6; k++)
      {
         if(aheadLevels[k] <= 0.0) continue;
         double d = (side == 1) ? aheadLevels[k] - entry : entry - aheadLevels[k];
         if(d > 0.0 && d < nearest) nearest = d;
      }
      if(nearest < DBL_MAX && nearest / slDist < InpRelObstacleR) { g_relRejects[3]++; return false; }
   }

   // 5. Bounce: a recent bar touched a D / H4 edge behind entry and closed on the right side
   if(InpRelBounce != REL_IGNORE)
   {
      double tol = atr * InpRelBounceTolATR;
      double backLevels[4] = { dayHigh, dayLow, h4High, h4Low };
      bool bounced = false;
      for(int b = 1; b <= InpRelBounceBars && !bounced; b++)
      {
         double lo = iLow(_Symbol, InpRF_TF, b), hi = iHigh(_Symbol, InpRF_TF, b), cl = iClose(_Symbol, InpRF_TF, b);
         for(int k = 0; k < 4 && !bounced; k++)
         {
            double L = backLevels[k];
            if(side == 1  && L < entry && lo <= L + tol && cl > L) bounced = true;
            if(side == -1 && L > entry && hi >= L - tol && cl < L) bounced = true;
         }
      }
      if(!RuleOK(InpRelBounce, bounced)) { g_relRejects[4]++; return false; }
   }
   return true;
}

//+------------------------------------------------------------------+
//| Convert a box timeframe to ENUM_TIMEFRAMES                       |
//+------------------------------------------------------------------+
ENUM_TIMEFRAMES BoxTFToPeriod(ENUM_BOX_TF tf)
{
   switch(tf)
   {
      case BTF_M30: return PERIOD_M30;
      case BTF_H1:  return PERIOD_H1;
      case BTF_H4:  return PERIOD_H4;
   }
   return PERIOD_M15;
}

//+------------------------------------------------------------------+
//| Build the session box (Asia, London or US)                       |
//+------------------------------------------------------------------+
BreakoutBox GetSessionBox()
{
   BreakoutBox box = {0, DBL_MAX, false, "SESSION", 0};
   int startH = InpAsiaStartHour, endH = InpAsiaEndHour;

   if(InpTargetSession == SESS_LONDON) { startH = InpLondonStartHour; endH = InpLondonEndHour; box.label = "LONDON"; }
   else if(InpTargetSession == SESS_US)  { startH = InpUSStartHour;     endH = InpUSEndHour;     box.label = "US"; }
   else box.label = "ASIA";

   if(startH < 0 || endH > 24 || startH >= endH) return box;   // sessions crossing midnight not supported

   ENUM_TIMEFRAMES tf = BoxTFToPeriod(InpBoxTF);                // v1.49
   int    ps      = PeriodSeconds(tf);
   datetime now   = TimeCurrent();
   int bars       = iBars(_Symbol, tf);
   int limit      = MathMin(bars - 1, (86400 / ps) * 5);        // jusqu'a 5 jours (week-ends)
   datetime refDay = 0;

   for(int i = 1; i <= limit; i++)
   {
      datetime t = iTime(_Symbol, tf, i);
      if(t <= 0) break;
      MqlDateTime dt;
      TimeToStruct(t, dt);
      datetime day = t - (dt.hour * 3600 + dt.min * 60 + dt.sec);

      if(refDay != 0 && day < refDay) break;                    // reference session fully read

      datetime sessionStart = day + startH * 3600;
      datetime sessionEnd   = day + endH * 3600;
      bool inSession = (t < sessionEnd && t + ps > sessionStart); // bar overlaps the session
      if(!inSession) continue;

      if(now < sessionEnd || t + ps > now) continue;            // session or bar not finished yet

      if(refDay == 0) refDay = day;                             // last complete session
      if(day != refDay) continue;

      double h, l;
      if(InpBoxSource == BOX_BODIES)
      {
         double o = iOpen(_Symbol, tf, i), c = iClose(_Symbol, tf, i);
         h = MathMax(o, c);
         l = MathMin(o, c);
      }
      else
      {
         h = iHigh(_Symbol, tf, i);
         l = iLow(_Symbol, tf, i);
      }
      if(h > box.high) box.high = h;
      if(l < box.low)  box.low  = l;
      box.valid   = true;
      box.endTime = sessionEnd;
   }
   if(!box.valid) { box.high = 0; box.low = 0; return box; }

   if(InpBoxExpandPct != 0.0)                                   // v1.49: margin as % of height
   {
      double ext = (box.high - box.low) * InpBoxExpandPct / 100.0;
      box.high += ext;
      box.low  -= ext;
      if(box.high <= box.low) { box.valid = false; box.high = 0; box.low = 0; }
   }
   return box;
}

//+------------------------------------------------------------------+
//| Build the box from recent H4 bars                                |
//+------------------------------------------------------------------+
BreakoutBox GetH4Box()
{
   BreakoutBox box = {0, 0, false, "H4_RANGE", 0};
   int idxHigh = iHighest(_Symbol, PERIOD_H4, MODE_HIGH, InpH4_LookbackBars, 1);
   int idxLow  = iLowest(_Symbol, PERIOD_H4, MODE_LOW, InpH4_LookbackBars, 1);

   if(idxHigh != -1 && idxLow != -1)
   {
      box.high  = iHigh(_Symbol, PERIOD_H4, idxHigh);
      box.low   = iLow(_Symbol, PERIOD_H4, idxLow);
      box.valid = true;
   }
   return box;
}

//+------------------------------------------------------------------+
//| Build the all-time-high box                                      |
//+------------------------------------------------------------------+
BreakoutBox GetATHBox()
{
   BreakoutBox box = {0, 0, false, "ATH_ATL", 0};
   int avail = iBars(_Symbol, InpATH_TF);
   int count = MathMin(avail - 1, InpATH_Bars);
   if(count < 10) return box;

   int idxHigh = iHighest(_Symbol, InpATH_TF, MODE_HIGH, count, 1);
   int idxLow  = iLowest(_Symbol, InpATH_TF, MODE_LOW, count, 1);

   if(idxHigh != -1 && idxLow != -1)
   {
      box.high  = iHigh(_Symbol, InpATH_TF, idxHigh);
      box.low   = iLow(_Symbol, InpATH_TF, idxLow);
      box.valid = true;
   }
   return box;
}

//+------------------------------------------------------------------+
//| Build the Donchian channel box                                   |
//+------------------------------------------------------------------+
BreakoutBox GetDonchianBox()
{
   BreakoutBox box = {0, 0, false, "DONCHIAN", 0};
   int avail = iBars(_Symbol, InpPriceChannelTF);
   int count = MathMin(avail - 1, InpPriceChannelPeriod);
   if(count < 5) return box;
   
   int idxHigh = iHighest(_Symbol, InpPriceChannelTF, MODE_HIGH, count, 1);
   int idxLow  = iLowest(_Symbol, InpPriceChannelTF, MODE_LOW, count, 1);
   
   if(idxHigh != -1 && idxLow != -1)
   {
      box.high = iHigh(_Symbol, InpPriceChannelTF, idxHigh);
      box.low  = iLow(_Symbol, InpPriceChannelTF, idxLow);
      box.valid = true;
   }
   return box;
}

//+------------------------------------------------------------------+
//| Build the opening range box                                      |
//+------------------------------------------------------------------+
BreakoutBox GetORBBox()
{
   BreakoutBox box = {0, DBL_MAX, false, "ORB_BOX", 0};
   int startH = InpUSStartHour; 
   int endH   = InpUSEndHour;
   MqlDateTime dtNow;
   TimeToStruct(TimeCurrent(), dtNow);
   
   // Wait for the ORB window to end before validating the box
   bool currentlyInORB = (startH < endH) ? (dtNow.hour >= startH && dtNow.hour < endH)
                                         : (dtNow.hour >= startH || dtNow.hour < endH);
   if(currentlyInORB || dtNow.hour < endH) return box;

   int bars  = iBars(_Symbol, PERIOD_M1);
   int limit = MathMin(bars - 1, 1440);
   bool inTarget = false;
   datetime latestBarTime = 0;
   
   for(int i = 1; i <= limit; i++)
   {
      datetime t = iTime(_Symbol, PERIOD_M1, i);
      MqlDateTime dt;
      TimeToStruct(t, dt);
      if(dt.day_of_year != dtNow.day_of_year) break;
      
      bool isORBTime = (startH < endH) ? (dt.hour >= startH && dt.hour < endH)
                                       : (dt.hour >= startH || dt.hour < endH);
      if(isORBTime)
      {
         inTarget = true;
         double h = iHigh(_Symbol, PERIOD_M1, i);
         double l = iLow(_Symbol, PERIOD_M1, i);
         if(h > box.high) box.high = h;
         if(l < box.low)  box.low  = l;
         if(t > latestBarTime) latestBarTime = t + 60; // Exact end of the ORB box
         box.valid = true;
      }
      else if(inTarget && !isORBTime) break;
   }
   box.endTime = latestBarTime;
   return box;
}

//+------------------------------------------------------------------+
//| Return the box for the selected mode                             |
//+------------------------------------------------------------------+
BreakoutBox GetActiveBreakoutBox()
{
   switch(InpRangeMode)
   {
      case MODE_PREV_SESSION: return GetSessionBox();
      case MODE_H4_HIGH_LOW:  return GetH4Box();
      case MODE_ATH_ATL:      return GetATHBox();
      case MODE_DONCHIAN:     return GetDonchianBox();
      case MODE_ORB:          return GetORBBox();
   }
   BreakoutBox empty = {0, 0, false, "", 0};
   return empty;
}

//+------------------------------------------------------------------+
//| Refresh the values shown on the dashboard                        |
//+------------------------------------------------------------------+
void RefreshLiveTelemetry()
{
   g_currentBox = GetActiveBreakoutBox();
   double atrBuf[];
   ArraySetAsSeries(atrBuf, true);
   if(CopyBuffer(hATR_RF, 0, 1, 1, atrBuf) > 0 && atrBuf[0] > 0)
   {
      g_lastATR    = atrBuf[0];
      g_lastBoxATR = g_currentBox.valid ? (g_currentBox.high - g_currentBox.low) / g_lastATR : 0.0;
   }

   double adx[];
   ArraySetAsSeries(adx, true);
   if(CopyBuffer(hADX_Regime, 0, 1, 1, adx) > 0) g_liveADX = adx[0];

   int n = InpRegime_Period;
   double closes[];
   ArraySetAsSeries(closes, true);
   if(CopyClose(_Symbol, InpRegime_TF, 1, n + 1, closes) >= n + 1)
   {
      double sumNoise = 0;
      for(int i = 0; i < n; i++) sumNoise += MathAbs(closes[i] - closes[i + 1]);
      if(sumNoise > 0) g_liveER = (closes[0] - closes[n]) / sumNoise;
   }

   if(InpUseMacroD1Filter && hEMA_D1_Slow != INVALID_HANDLE)
   {
      double emaSlow[];
      ArraySetAsSeries(emaSlow, true);
      if(CopyBuffer(hEMA_D1_Slow, 0, 1, 1, emaSlow) > 0)
         g_d1Bullish = (iClose(_Symbol, PERIOD_D1, 1) >= emaSlow[0]);
   }
}

//+------------------------------------------------------------------+
//| Regime filter (ADX / ER) for one side                            |
//+------------------------------------------------------------------+
bool CheckSideRegime(int side, ENUM_REGIME_FILTER mode, double minADX, double minER)
{
   if(mode == REGIME_NONE) return true;
   if(mode == REGIME_ADX || mode == REGIME_ADX_RISING)
   {
      double adx[], plusDI[], minusDI[];
      ArraySetAsSeries(adx, true); ArraySetAsSeries(plusDI, true); ArraySetAsSeries(minusDI, true);
      if(CopyBuffer(hADX_Regime, 0, 1, 2, adx) < 2)     return false;
      if(CopyBuffer(hADX_Regime, 1, 1, 2, plusDI) < 2)  return false;
      if(CopyBuffer(hADX_Regime, 2, 1, 2, minusDI) < 2) return false;

      if(InpRequireDirectional)
      {
         if(side == 1  && plusDI[0] <= minusDI[0]) return false;
         if(side == -1 && minusDI[0] <= plusDI[0]) return false;
      }
      if(mode == REGIME_ADX) return (adx[0] >= minADX);
      else                   return (adx[0] >= minADX && adx[0] > adx[1]);
   }
   if(mode == REGIME_KAUFMAN_ER)
   {
      int n = InpRegime_Period;
      double closes[];
      ArraySetAsSeries(closes, true);
      if(CopyClose(_Symbol, InpRegime_TF, 1, n + 1, closes) < n + 1) return false;

      double signedChange = closes[0] - closes[n];
      if(InpRequireDirectional)
      {
         if(side == 1  && signedChange <= 0) return false;
         if(side == -1 && signedChange >= 0) return false;
      }
      if(InpRequireDI_OnER)
      {
         double plusDI[], minusDI[];
         ArraySetAsSeries(plusDI, true); ArraySetAsSeries(minusDI, true);
         if(CopyBuffer(hADX_Regime, 1, 1, 1, plusDI) < 1)  return false;
         if(CopyBuffer(hADX_Regime, 2, 1, 1, minusDI) < 1) return false;

         if(side == 1  && plusDI[0] <= minusDI[0]) return false;
         if(side == -1 && minusDI[0] <= plusDI[0]) return false;
      }

      double sumNoise = 0;
      for(int i = 0; i < n; i++) sumNoise += MathAbs(closes[i] - closes[i + 1]);
      if(sumNoise <= 0) return false;
      double er = MathAbs(signedChange) / sumNoise;
      return (er >= minER);
   }
   return true;
}

//+------------------------------------------------------------------+
//| Partial close, break-even and trailing management                |
//+------------------------------------------------------------------+
void ManageOpenPositions()
{
   double atr[];
   ArraySetAsSeries(atr, true);
   if(CopyBuffer(hATR_RF, 0, 1, 1, atr) <= 0 || atr[0] <= 0) return;

   //--- 1. Distances used by the management rules
   double spreadDist = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) * _Point;
   double beOffset   = MathMax(atr[0] * InpBE_ATR_Mult, spreadDist * 1.5);
   double trailStep  = atr[0] * InpTrailStepATR;
   double tTPTrigger = InpTrailingTP_TriggerPts * _Point;
   double tTPDist    = InpTrailingTP_DistPts * _Point;
   double mTrailDist = InpMagicTrailPoints * _Point;

   //--- 2. Loop over positions (FIFO order if required)
   for(int i = (InpStrictFIFO ? 0 : PositionsTotal() - 1); 
       (InpStrictFIFO ? (i < PositionsTotal()) : (i >= 0)); 
       (InpStrictFIFO ? i++ : i--))
   {
      if(posInfo.SelectByIndex(i) && posInfo.Magic() == InpMagicNumber && posInfo.Symbol() == _Symbol)
      {
         double openP = posInfo.PriceOpen();
         double sl    = posInfo.StopLoss();
         double tp    = posInfo.TakeProfit();
         if(InpRR_Ratio <= 0) continue;
         
         double initialRisk = (primarySLDist > 0.0) ? primarySLDist : (MathAbs(tp - openP) / InpRR_Ratio);
         
         if(posInfo.PositionType() == POSITION_TYPE_BUY)
         {
            double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
            
            //--- 3. Buy: partial close, then trailing stop / TP / break-even
            if(InpUseFiboTP && bid >= openP + (initialRisk * InpFiboTP1_Level))
            {
                if(posInfo.Volume() == primaryLotSize)
                {
                    double closeVol = NormalizeLot(primaryLotSize * (InpFiboTP1_ClosePct / 100.0));
                    if(closeVol > 0 && closeVol < posInfo.Volume())
                        trade.PositionClosePartial(posInfo.Ticket(), closeVol);
                }
            }

            if(InpUseMagicTrailSL)
            {
               double mSL = NormalizeDouble(bid - mTrailDist, _Digits);
               if(mSL > sl + (_Point * 10)) trade.PositionModify(posInfo.Ticket(), mSL, tp);
            }
            else
            {
               if(InpUseTrailingTP && bid > openP + tTPTrigger)
               {
                  double newTP = NormalizeDouble(bid + tTPDist, _Digits);
                  if(newTP > bid + spreadDist && (tp == 0.0 || newTP < tp))
                     trade.PositionModify(posInfo.Ticket(), sl, newTP);
               }
               if(InpUseTrailingBE && sl < openP && bid >= openP + initialRisk)
               {
                  double targetBE = NormalizeDouble(openP + beOffset, _Digits);
                  if(bid > targetBE + spreadDist) trade.PositionModify(posInfo.Ticket(), targetBE, tp);
               }
               else if(InpUseTrailingStop && bid >= openP + (initialRisk * 1.5))
               {
                  double newSL = NormalizeDouble(bid - atr[0] * InpTrailATR_Mult, _Digits);
                  if(newSL > sl + trailStep) trade.PositionModify(posInfo.Ticket(), newSL, tp);
               }
            }
         }
         else if(posInfo.PositionType() == POSITION_TYPE_SELL)
         {
            double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
            
            //--- 4. Sell: same rules mirrored
            if(InpUseFiboTP && ask <= openP - (initialRisk * InpFiboTP1_Level))
            {
                if(posInfo.Volume() == primaryLotSize)
                {
                    double closeVol = NormalizeLot(primaryLotSize * (InpFiboTP1_ClosePct / 100.0));
                    if(closeVol > 0 && closeVol < posInfo.Volume())
                        trade.PositionClosePartial(posInfo.Ticket(), closeVol);
                }
            }

            if(InpUseMagicTrailSL)
            {
               double mSL = NormalizeDouble(ask + mTrailDist, _Digits);
               if(sl == 0.0 || mSL < sl - (_Point * 10)) trade.PositionModify(posInfo.Ticket(), mSL, tp);
            }
            else
            {
               if(InpUseTrailingTP && ask < openP - tTPTrigger)
               {
                  double newTP = NormalizeDouble(ask - tTPDist, _Digits);
                  if(newTP < ask - spreadDist && (tp == 0.0 || newTP > tp))
                     trade.PositionModify(posInfo.Ticket(), sl, newTP);
               }
               if(InpUseTrailingBE && sl > openP && ask <= openP - initialRisk)
               {
                  double targetBE = NormalizeDouble(openP - beOffset, _Digits);
                  if(ask < targetBE - spreadDist) trade.PositionModify(posInfo.Ticket(), targetBE, tp);
               }
               else if(InpUseTrailingStop && ask <= openP - (initialRisk * 1.5))
               {
                  double newSL = NormalizeDouble(ask + atr[0] * InpTrailATR_Mult, _Digits);
                  if(sl == 0.0 || newSL < sl - trailStep) trade.PositionModify(posInfo.Ticket(), newSL, tp);
               }
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Expert tick function: filters, box, signal, entry                |
//+------------------------------------------------------------------+
void OnTick()
{
   //--- 1. Year-end holiday: flatten and pause
   if(InpSkipYearEnd && IsYearEndHoliday())
   {
      if(CountOpenPositions() > 0 || OrdersTotal() > 0) CloseAllPositions();
      g_engineState = "PAUSED (Year-End Holiday)";
      return;
   }

   //--- 2. Daily references and time-based exits
   UpdateDailyReference();
   CheckSessionAndSwapExits();
   CheckVirtualExpirations();

   if(globalStopHit) return;

   //--- 3. Position management once per minute
   datetime curM1 = iTime(_Symbol, PERIOD_M1, 0);
   if(curM1 != lastManageM1)
   {
      lastManageM1 = curM1;
      if(InpFakeBOLevel != FAKEBO_OFF)
         CheckFakeBreakout();
      if(InpUseTrailingBE || InpUseTrailingStop || InpUseTrailingTP || InpUseMagicTrailSL || InpUseFiboTP)
         ManageOpenPositions();
      if(InpEnableAdaptiveGrid)
         CheckAdaptiveGridScaling();
   }

   //--- 4. Dashboard refresh
   if(g_dashVisible && TimeCurrent() != lastDashUpdate)
   {
      lastDashUpdate = TimeCurrent();
      UpdateDashboardUI();
   }

   if(InpEntryMode == ENTRY_PULLBACK_FIB && g_pbActive)
      CheckPullbackTrigger();                                   // v1.48 : chaque tick

   //--- 5. Continue only on a new signal bar
   datetime currentBar = iTime(_Symbol, InpRF_TF, 0);
   if(currentBar == lastBarTime)
   {
      if(InpEntryMode == ENTRY_VIRTUAL_STOP && (g_virtBuyArmed || g_virtSellArmed))
         CheckVirtualTrigger();
      return;
   }
   lastBarTime = currentBar;
   g_virtBuyArmed  = false;    // v1.47: levels are recomputed (or cancelled) on every bar
   g_virtSellArmed = false;
   DrawVirtualLevels();

   if(g_dashVisible) RefreshLiveTelemetry();

   //--- 6. News, crash, spread and time filters
   if(InpEnableNFP_Filter && IsNFPDisturbanceNear())
   {
      g_engineState = "PAUSED (NFP Window)";
      return;
   }

   if(IsCPIWindow())
   {
      g_engineState = "PAUSED (CPI Window)";
      return;
   }

   if(IsStockCrashCondition())
   {
      g_engineState = "PAUSED (Crash Shield)";
      return;
   }

   if(!CheckMarketStabilization())
   {
      g_engineState = "WAIT (Spread / Cooldown)";
      return;
   }
   if(InpUseTradeWindow && !IsInsideTradingHours())
   {
      g_engineState = "SLEEP (Outside Hours)";
      return;
   }
   //--- 7. One basket at a time
   if(CountOpenPositions() > 0)
   {
      g_engineState = StringFormat("ACTIVE (L%d/%d Open)", currentGridLevel, InpEnableAdaptiveGrid ? InpMaxGridLevels : 1);
      return;
   }

   //--- 8. Build and validate the box
   BreakoutBox box = GetActiveBreakoutBox();
   g_currentBox = box;
   if(!box.valid)
   {
      g_engineState = "BUILDING SESSION BOX";
      return;
   }
   if(InpDrawBreakoutBox && !g_isOptimization) DrawBoxOnChart(box);

   if(InpMinBoxPoints > 0 && (box.high - box.low) < InpMinBoxPoints * _Point)
   {
      g_engineState = "SKIP (Box < Min Points)";
      return;
   }

   if(!CheckRiskLimits(box)) return;

   if(InpRangeMode == MODE_ORB && InpEntryDelayMins > 0)
   {
      datetime now = TimeCurrent();
      if(now < box.endTime + (InpEntryDelayMins * 60))
      {
         g_engineState = "WAITING (ORB Entry Delay)";
         return;
      }
   }

   //--- 9. Range Filter and ATR of the last closed bar
   double rf_line = 0, rf_upper = 0, rf_lower = 0;
   int rf_dir = 0;
   if(!CalculateRangeFilter(1, rf_line, rf_upper, rf_lower, rf_dir)) return;
   g_lastRFDir = rf_dir;

   double atrBuf[];
   ArraySetAsSeries(atrBuf, true);
   if(CopyBuffer(hATR_RF, 0, 1, 1, atrBuf) <= 0) return;
   double currentATR = atrBuf[0];
   if(currentATR <= 0) return;
   g_lastATR = currentATR;

   if(InpRangeMode == MODE_DONCHIAN)
   {
       double fastAtrBuf[];
       ArraySetAsSeries(fastAtrBuf, true);
       int hFastAtr = iATR(_Symbol, InpPriceChannelTF, 5);
       if(CopyBuffer(hFastAtr, 0, 1, 1, fastAtrBuf) > 0)
       {
           if(currentATR <= fastAtrBuf[0] * InpVolatilityFilterMult)
           {
               IndicatorRelease(hFastAtr);
               g_engineState = "PAUSED (Volatility Filter)";
               return; 
           }
       }
       IndicatorRelease(hFastAtr);
   }

   if(InpMinMarketATR > 0.0 && currentATR < InpMinMarketATR)
   {
      g_engineState = "PAUSED (Low Market ATR)";
      return;
   }

   //--- 10. Box size filter in ATR
   double boxSizeATR = (box.high - box.low) / currentATR;
   g_lastBoxATR = boxSizeATR;
   double effectiveMaxBox = (InpAdaptiveBuyER == ADAPT_TURBULENCE_ATR && currentATR < InpLowVolATR_Thresh)
                            ? InpLowVolMaxBoxATR : InpMaxBoxATR;

   if(InpUseBoxATRFilter && (boxSizeATR < InpMinBoxATR || boxSizeATR > effectiveMaxBox))
   {
      g_engineState = StringFormat("SKIP (Box %.1fx ATR)", boxSizeATR);
      return;
   }

   g_engineState = "READY (Monitoring Box)";

   //--- 11. Breakout zones
   double close1 = iClose(_Symbol, InpRF_TF, 1);
   double buffer = InpUseBufferATR ? (currentATR * InpBufferATR) : (InpBufferPoints * _Point);

   // v1.49: breakout confirmed by the close of the selected timeframe (M15 by default)
   double closeC = (InpConfirmTF == BTF_M15) ? close1 : iClose(_Symbol, BoxTFToPeriod(InpConfirmTF), 1);
   double maxBreakDist = currentATR * InpMaxBreakoutDistATR;
   bool validZoneBuy   = (closeC > (box.high + buffer)) && ((closeC - box.high) <= maxBreakDist) && (close1 > box.high);
   bool validZoneSell  = (closeC < (box.low  - buffer)) && ((box.low - closeC)  <= maxBreakDist) && (close1 < box.low);

   MqlDateTime dtNow;
   TimeToStruct(TimeCurrent(), dtNow);

   //--- 12. Regime thresholds (adaptive ER, D1 macro filter)
   double dynamicBuyER   = GetDynamicBuyERThreshold(currentATR, boxSizeATR);
   double dynamicSellADX = InpSell_ADX_Min;

   if(InpUseMacroD1Filter && hEMA_D1_Slow != INVALID_HANDLE)
   {
      double emaSlow[];
      ArraySetAsSeries(emaSlow, true);
      if(CopyBuffer(hEMA_D1_Slow, 0, 1, 1, emaSlow) > 0)
      {
         double d1Close = iClose(_Symbol, PERIOD_D1, 1);
         g_d1Bullish = (d1Close >= emaSlow[0]);
         if(!g_d1Bullish) dynamicBuyER   = MathMax(dynamicBuyER, InpBelowD1_BuyER_Min);
         else             dynamicSellADX = MathMax(dynamicSellADX, InpAboveD1_SellADX_Min);
      }
   }

   g_lastDynER  = dynamicBuyER;
   g_lastDynADX = dynamicSellADX;
   UpdateDynamicSlippage(currentATR);

   //--- 13. Entry according to the selected mode
   if(InpEntryMode == ENTRY_PULLBACK_FIB)
   {
      // v1.48: breakout validated as in close mode, but entry waits for the pullback
      if(InpAllowBuy && validZoneBuy && rf_dir == 1 && close1 > rf_upper &&
         !IsNewsSpikeCandle(1, currentATR) &&
         CheckSideRegime(1, InpBuyRegime, InpBuy_ADX_Min, dynamicBuyER))
      {
         if(!(g_pbActive && g_pbSide == 1)) ArmPullback(1, box, buffer, currentATR);
      }
      else if(InpAllowSell && validZoneSell && rf_dir == -1 && close1 < rf_lower &&
              !IsNewsSpikeCandle(-1, currentATR) &&
              CheckSideRegime(-1, InpSellRegime, dynamicSellADX, InpSell_ER_Min))
      {
         if(!(g_pbActive && g_pbSide == -1)) ArmPullback(-1, box, buffer, currentATR);
      }
      if(g_pbActive)
         g_engineState = StringFormat("PULLBACK | %s | entry %.2f | stop %.2f | target %.2f",
                                      g_pbSide == 1 ? "buy" : "sell", g_pbEntry, g_pbSL, g_pbTP);
      return;
   }

   if(InpEntryMode == ENTRY_VIRTUAL_STOP)
   {
      // v1.47: no entry on the close; virtual levels are armed for the new bar.
      // Filters (Range Filter, regime, news bar) are evaluated on the last closed bar.
      double lvlBuy  = box.high + buffer;
      double lvlSell = box.low  - buffer;
      g_virtATR    = currentATR;
      g_virtBuffer = buffer;
      g_virtBuyArmed  = (InpAllowBuy && rf_dir == 1 && close1 <= lvlBuy + maxBreakDist &&
                         !IsNewsSpikeCandle(1, currentATR) &&
                         CheckSideRegime(1, InpBuyRegime, InpBuy_ADX_Min, dynamicBuyER));
      g_virtSellArmed = (InpAllowSell && rf_dir == -1 && close1 >= lvlSell - maxBreakDist &&
                         !IsNewsSpikeCandle(-1, currentATR) &&
                         CheckSideRegime(-1, InpSellRegime, dynamicSellADX, InpSell_ER_Min));
      g_virtBuyLevel  = lvlBuy;
      g_virtSellLevel = lvlSell;
      g_engineState = StringFormat("VIRTUAL | buy %s %.2f | sell %s %.2f",
                                   g_virtBuyArmed ? "ARMED" : "off", lvlBuy, g_virtSellArmed ? "ARMED" : "off", lvlSell);
      DrawVirtualLevels();
      return;
   }

   if(InpAllowBuy && validZoneBuy && rf_dir == 1 && close1 > rf_upper &&
      !IsNewsSpikeCandle(1, currentATR) &&
      CheckSideRegime(1, InpBuyRegime, InpBuy_ADX_Min, dynamicBuyER))
   {
      CheckBreakoutEntry(1, box, buffer, currentATR, dtNow, 0.0);
   }
   else if(InpAllowSell && validZoneSell && rf_dir == -1 && close1 < rf_lower &&
           !IsNewsSpikeCandle(-1, currentATR) &&
           CheckSideRegime(-1, InpSellRegime, dynamicSellADX, InpSell_ER_Min))
   {
      CheckBreakoutEntry(-1, box, buffer, currentATR, dtNow, 0.0);
   }
}

//+------------------------------------------------------------------+
//| Virtual stop entry trigger (every tick)                          |
//+------------------------------------------------------------------+
void CheckVirtualTrigger()
{
   if(globalStopHit || CountOpenPositions() > 0) { g_virtBuyArmed = false; g_virtSellArmed = false; DrawVirtualLevels(); return; }
   if(InpUseTradeWindow && !IsInsideTradingHours()) return;
   if(InpEnableNFP_Filter && IsNFPDisturbanceNear()) return;
   if(IsCPIWindow()) return;

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double chase = g_virtATR * InpVirtMaxChaseATR;
   int side = 0;
   if(g_virtBuyArmed && ask >= g_virtBuyLevel)
   {
      if(ask <= g_virtBuyLevel + chase) side = 1;
      else { g_virtBuyArmed = false; DrawVirtualLevels(); }      // price ran too far: do not chase
   }
   else if(g_virtSellArmed && bid <= g_virtSellLevel)
   {
      if(bid >= g_virtSellLevel - chase) side = -1;
      else { g_virtSellArmed = false; DrawVirtualLevels(); }
   }
   if(side == 0) return;

   if(!CheckMarketStabilization()) return;                     // spread / cooldown after trade
   if(!CheckRiskLimits(g_currentBox)) { g_virtBuyArmed = false; g_virtSellArmed = false; DrawVirtualLevels(); return; }

   MqlDateTime dtNow;
   TimeToStruct(TimeCurrent(), dtNow);
   double slDist = g_virtATR * InpVirtSL_ATR;
   CheckBreakoutEntry(side, g_currentBox, g_virtBuffer, g_virtATR, dtNow, slDist);
   g_virtBuyArmed  = false;
   g_virtSellArmed = false;
   DrawVirtualLevels();
}

//+------------------------------------------------------------------+
//| Arm the Fibonacci pullback entry after a breakout                |
//+------------------------------------------------------------------+
void ArmPullback(int side, const BreakoutBox &box, double buffer, double currentATR)
{
   // Impulse extreme: highest high (buy) / lowest low (sell) since box end
   int shiftEnd = (box.endTime > 0) ? iBarShift(_Symbol, InpRF_TF, box.endTime, false) : 1;
   int count = MathMax(1, shiftEnd);
   double extreme = (side == 1) ? iHigh(_Symbol, InpRF_TF, iHighest(_Symbol, InpRF_TF, MODE_HIGH, count, 1))
                                : iLow (_Symbol, InpRF_TF, iLowest (_Symbol, InpRF_TF, MODE_LOW,  count, 1));
   double anchor;
   if(InpPBAnchor == PB_ANCHOR_BOX_EDGE)          anchor = (side == 1) ? box.high : box.low;
   else if(InpPBAnchor == PB_ANCHOR_DAY_EXTREME)  anchor = (side == 1) ? iLow(_Symbol, PERIOD_D1, 0) : iHigh(_Symbol, PERIOD_D1, 0);
   else                                           anchor = (side == 1) ? box.low : box.high;
   if(extreme <= 0.0 || anchor <= 0.0) return;
   if(side == 1 && extreme <= anchor) return;
   if(side == -1 && extreme >= anchor) return;

   g_pbActive    = true;
   g_pbSide      = side;
   g_pbAnchor    = anchor;
   g_pbExtreme   = extreme;
   g_pbATR       = currentATR;
   g_pbBuffer    = buffer;
   g_pbSetupTime = iTime(_Symbol, InpRF_TF, 0);
   g_pbBoxHigh   = box.high;
   g_pbBoxLow    = box.low;
   g_pbSetups++;
   UpdatePullbackLevels();
   if(!g_isOptimization)
      PrintFormat("PULLBACK ARMED | %s | origin %.2f | extreme %.2f | entry %.2f | stop %.2f | target %.2f",
                  side == 1 ? "buy" : "sell", g_pbAnchor, g_pbExtreme, g_pbEntry, g_pbSL, g_pbTP);
}

//+------------------------------------------------------------------+
//| Update pullback levels while the impulse extends                 |
//+------------------------------------------------------------------+
void UpdatePullbackLevels()
{
   double range = MathAbs(g_pbExtreme - g_pbAnchor);
   int s = g_pbSide;
   g_pbEntry = g_pbExtreme - s * InpPBEntryFib * range;
   g_pbSL    = (InpPBStopFib >= 1.0) ? g_pbAnchor - s * g_pbBuffer : g_pbExtreme - s * InpPBStopFib * range;
   g_pbTP    = g_pbAnchor + s * InpPBTargetExt * range;

   // Stop clamped between 0.5 ATR and InpMaxSL_ATR
   double slDist = MathAbs(g_pbEntry - g_pbSL);
   double minD = 0.5 * g_pbATR, maxD = InpMaxSL_ATR * g_pbATR;
   if(slDist < minD) g_pbSL = g_pbEntry - s * minD;
   if(slDist > maxD) g_pbSL = g_pbEntry - s * maxD;

   if(!g_isOptimization && InpVirtDrawLevels)
   {
      string nE = "RF_VIRT_PB_ENTRY", nS = "RF_VIRT_PB_SL";
      ObjectDelete(0, nE); ObjectDelete(0, nS);
      ObjectCreate(0, nE, OBJ_HLINE, 0, 0, g_pbEntry);
      ObjectSetInteger(0, nE, OBJPROP_COLOR, s == 1 ? clrLime : clrTomato);
      ObjectSetInteger(0, nE, OBJPROP_STYLE, STYLE_DASH);
      ObjectCreate(0, nS, OBJ_HLINE, 0, 0, g_pbSL);
      ObjectSetInteger(0, nS, OBJPROP_COLOR, clrGray);
      ObjectSetInteger(0, nS, OBJPROP_STYLE, STYLE_DOT);
   }
}

//+------------------------------------------------------------------+
//| Cancel the armed pullback                                        |
//+------------------------------------------------------------------+
void CancelPullback(string why)
{
   if(!g_pbActive) return;
   g_pbActive = false;
   if(why == "timeout") g_pbTimeouts++;
   if(!g_isOptimization)
   {
      ObjectDelete(0, "RF_VIRT_PB_ENTRY");
      ObjectDelete(0, "RF_VIRT_PB_SL");
   }
}

//+------------------------------------------------------------------+
//| Enter when price reaches the pullback level                      |
//+------------------------------------------------------------------+
void CheckPullbackTrigger()
{
   if(globalStopHit || CountOpenPositions() > 0) { CancelPullback("position"); return; }
   if(InpUseTradeWindow && !IsInsideTradingHours()) { CancelPullback("hours"); return; }
   if(iBarShift(_Symbol, InpRF_TF, g_pbSetupTime, false) >= InpPBMaxBars) { CancelPullback("timeout"); return; }

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);

   // Impulse continues: extreme and levels follow (moving orders)
   if(g_pbSide == 1 && bid > g_pbExtreme)       { g_pbExtreme = bid; UpdatePullbackLevels(); return; }
   if(g_pbSide == -1 && ask < g_pbExtreme)      { g_pbExtreme = ask; UpdatePullbackLevels(); return; }

   bool touched = (g_pbSide == 1) ? (ask <= g_pbEntry) : (bid >= g_pbEntry);
   if(!touched) return;

   // Price crossed the whole retracement to the stop without a fill: setup invalid
   if((g_pbSide == 1 && bid <= g_pbSL) || (g_pbSide == -1 && ask >= g_pbSL)) { CancelPullback("invalid"); return; }

   if(InpEnableNFP_Filter && IsNFPDisturbanceNear()) return;
   if(IsCPIWindow()) return;
   if(!CheckMarketStabilization()) return;
   BreakoutBox pbBox = g_currentBox;
   pbBox.high = g_pbBoxHigh;
   pbBox.low  = g_pbBoxLow;
   if(!CheckRiskLimits(pbBox)) { CancelPullback("risk"); return; }

   double price  = (g_pbSide == 1) ? ask : bid;
   double slDist = MathAbs(price - g_pbSL);
   if(slDist <= 0.0) { CancelPullback("invalid"); return; }

   MqlDateTime dtNow;
   TimeToStruct(TimeCurrent(), dtNow);
   g_forcedTPPrice = g_pbTP;
   int before = tradesOnCurrBox;
   CheckBreakoutEntry(g_pbSide, pbBox, g_pbBuffer, g_pbATR, dtNow, slDist);
   if(tradesOnCurrBox > before) g_pbEntries++;
   CancelPullback("filled");
}

//+------------------------------------------------------------------+
//| Draw virtual entry levels on the chart                           |
//+------------------------------------------------------------------+
void DrawVirtualLevels()
{
   if(g_isOptimization || !InpVirtDrawLevels || InpEntryMode != ENTRY_VIRTUAL_STOP) return;
   string nB = "RF_VIRT_BUY", nS = "RF_VIRT_SELL";
   ObjectDelete(0, nB);
   ObjectDelete(0, nS);
   if(g_virtBuyArmed && g_virtBuyLevel > 0.0)
   {
      ObjectCreate(0, nB, OBJ_HLINE, 0, 0, g_virtBuyLevel);
      ObjectSetInteger(0, nB, OBJPROP_COLOR, clrLime);
      ObjectSetInteger(0, nB, OBJPROP_STYLE, STYLE_DASH);
      ObjectSetString(0, nB, OBJPROP_TEXT, "Achat stop virtuel");
   }
   if(g_virtSellArmed && g_virtSellLevel > 0.0)
   {
      ObjectCreate(0, nS, OBJ_HLINE, 0, 0, g_virtSellLevel);
      ObjectSetInteger(0, nS, OBJPROP_COLOR, clrTomato);
      ObjectSetInteger(0, nS, OBJPROP_STYLE, STYLE_DASH);
      ObjectSetString(0, nS, OBJPROP_TEXT, "Vente stop virtuelle");
   }
}

//+------------------------------------------------------------------+
//| Compute stop, target and lot, then send the order                |
//+------------------------------------------------------------------+
void CheckBreakoutEntry(int side, const BreakoutBox &box, double buffer, double currentATR, const MqlDateTime &dtNow, double forcedSLDist)
{
      //--- 1. Entry price and stop distance clamped in ATR
      double entry  = (side == 1) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double rawSL  = (side == 1) ? box.low - buffer : box.high + buffer;
      double slDist = MathAbs(entry - rawSL);

      double minDist = currentATR * InpMinSL_ATR;
      double maxDist = currentATR * InpMaxSL_ATR;
      slDist = MathMax(minDist, MathMin(maxDist, slDist));
      if(forcedSLDist > 0.0) slDist = forcedSLDist;          // v1.47: capped stop of the virtual mode
      if(!PassBoxRelations(side, box, entry, slDist, currentATR)) { g_engineState = "BOX FILTER"; return; }   // v1.50

      //--- 2. Optional percentage-pips conversion
      if(InpPercentagePipsMode)
      {
          double pips = slDist / _Point / 10.0;
          double pctDist = entry * (pips * 0.0001); 
          slDist = pctDist;
      }

      //--- 3. Stop, target and lot size
      double sl   = (side == 1) ? entry - slDist : entry + slDist;
      double tp   = (side == 1) ? entry + (slDist * InpRR_Ratio) : entry - (slDist * InpRR_Ratio);
      if(forcedSLDist > 0.0 && g_forcedTPPrice > 0.0) tp = g_forcedTPPrice;   // v1.48 : objectif Fibonacci
      g_forcedTPPrice = 0.0;
      double lots = CalculateLotSize(slDist);
      // v1.51: risk scaling depending on whether the Asia box lies inside the previous day
      bool insideDay = false;
      if(InpRiskMultInside != 1.0 || InpRiskMultOther != 1.0)
      {
         double dayHigh = iHigh(_Symbol, PERIOD_D1, 1), dayLow = iLow(_Symbol, PERIOD_D1, 1);
         insideDay = (dayHigh > 0.0 && dayLow > 0.0 && box.high <= dayHigh && box.low >= dayLow);
         double mult = insideDay ? InpRiskMultInside : InpRiskMultOther;
         lots = (mult > 0.0) ? NormalizeLot(lots * mult) : 0.0;
      }
      if(lots <= 0.0) { g_engineState = "LOT REJECTED (risk)"; return; }

      //--- 4. Send the order and record the entry
      bool traded = false;
      if(side == 1) traded = trade.Buy(lots, _Symbol, entry, NormalizeDouble(sl, _Digits), NormalizeDouble(tp, _Digits), InpTradeComment);
      else          traded = trade.Sell(lots, _Symbol, entry, NormalizeDouble(sl, _Digits), NormalizeDouble(tp, _Digits), InpTradeComment);

      if(traded)
      {
         lastTradeTime       = TimeCurrent();
         lastEntryTime       = TimeCurrent();
         tradesOnCurrBox++;
         dailyTradesCnt++;
         lastEntryBoxATR     = g_lastBoxATR;
         lastEntrySide       = side;
         lastEntryYear       = dtNow.year;
         currentBasketSide   = side;
         currentGridLevel    = 1;
         lastLevelEntryPrice = entry;
         primarySLPrice      = sl;
         primarySLDist       = slDist;
         primaryLotSize      = lots;
         if(insideDay) g_insideTrades++; else g_otherTrades++;
         if(forcedSLDist > 0.0) g_virtEntries++;
         g_engineState       = (side == 1) ? "LONG BREAKOUT ACTIVE" : "SHORT BREAKOUT ACTIVE";
      }
}

//+------------------------------------------------------------------+
//| Create a dashboard rectangle                                     |
//+------------------------------------------------------------------+
void CreateDashRect(string name, int x, int y, int w, int h, color bgCol, color brdCol)
{
   string obj = DASH_PREFIX + name;
   ObjectCreate(0, obj, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, obj, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, obj, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, obj, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, obj, OBJPROP_BGCOLOR, bgCol);
   ObjectSetInteger(0, obj, OBJPROP_COLOR, brdCol);
   ObjectSetInteger(0, obj, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, obj, OBJPROP_BACK, false);
   ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
}

//+------------------------------------------------------------------+
//| Create a dashboard label                                         |
//+------------------------------------------------------------------+
void CreateDashLabel(string name, int x, int y, string text, int fontSize, color col, string fontName = "Consolas")
{
   string obj = DASH_PREFIX + name;
   ObjectCreate(0, obj, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, obj, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, fontSize);
   ObjectSetInteger(0, obj, OBJPROP_COLOR, col);
   ObjectSetString(0, obj, OBJPROP_FONT, fontName);
   ObjectSetString(0, obj, OBJPROP_TEXT, text);
   ObjectSetInteger(0, obj, OBJPROP_BACK, false);
   ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
}

//+------------------------------------------------------------------+
//| Set a dashboard label text                                       |
//+------------------------------------------------------------------+
void SetDashText(string name, string text, color col = clrNONE)
{
   string obj = DASH_PREFIX + name;
   ObjectSetString(0, obj, OBJPROP_TEXT, text);
   if(col != clrNONE) ObjectSetInteger(0, obj, OBJPROP_COLOR, col);
}

//+------------------------------------------------------------------+
//| Create the dashboard objects                                     |
//+------------------------------------------------------------------+
void CreateDashboardUI()
{
   ObjectsDeleteAll(0, DASH_PREFIX);

   int x    = InpDashX;
   int y    = InpDashY;
   int w    = 340;
   int colV = x + 155;

   color bgDark   = C'8,14,20';
   color brdCyan  = C'0,195,215';
   color colCyan  = C'0,230,245';
   color colMuted = C'145,165,180';
   color colLime  = C'0,230,100';

   CreateDashRect("BG_MAIN", x, y,       w, 491, bgDark, brdCyan);
   CreateDashRect("BOX_HDR", x, y,       w, 44,  bgDark, brdCyan);
   CreateDashRect("BOX_PRF", x, y + 43,  w, 96,  bgDark, brdCyan);
   CreateDashRect("BOX_RSK", x, y + 138, w, 90,  bgDark, brdCyan);
   CreateDashRect("BOX_POS", x, y + 227, w, 62,  bgDark, brdCyan);
   CreateDashRect("BOX_BOX", x, y + 288, w, 175, bgDark, brdCyan);
   CreateDashRect("BOX_FTR", x, y + 462, w, 27,  bgDark, brdCyan);

   CreateDashRect("BTN_CLOSE_BG", x + w - 24, y + 6, 18, 16, C'20,35,45', colMuted);
   CreateDashLabel("BTN_CLOSE",   x + w - 19, y + 6, "X", 9, colLime);

   CreateDashLabel("LBL_TITLE", x + 10,  y + 5,  "RF-BREAKOUT", 11, colCyan);
   CreateDashLabel("LBL_SUB",   x + 10,  y + 24, "Prop Firm & NFP Edition (v1.54)", 8, colCyan);

   CreateDashLabel("SEC_PRF",      x + 10, y + 49,  "DAILY PERFORMANCE", 8, colCyan);
   CreateDashLabel("LBL_TDY_PNL",  x + 10, y + 67,  "Today P&L", 8, colMuted);
   CreateDashLabel("VAL_TDY_PNL",  colV,   y + 67,  "+USD0.00 (+0.00%)", 8, colLime);
   CreateDashLabel("LBL_TOT_PNL",  x + 10, y + 85,  "EA Total Profit", 8, colMuted);
   CreateDashLabel("VAL_TOT_PNL",  colV,   y + 85,  "+USD0.00", 8, colLime);
   CreateDashLabel("LBL_WIN_LOSS", x + 10, y + 103, "Win / Loss (%)", 8, colMuted);
   CreateDashLabel("VAL_WIN_LOSS", colV,   y + 103, "0 W / 0 L (0.0%)", 8, colCyan);
   CreateDashLabel("LBL_AVG_TIME", x + 10, y + 123, "Avg Trade Time", 8, colMuted);
   CreateDashLabel("VAL_AVG_TIME", colV,   y + 123, "--", 8, colMuted);

   CreateDashLabel("LBL_DD",       x + 10, y + 146, "Daily Drawdown", 8, colMuted);
   CreateDashLabel("VAL_DD",       colV,   y + 146, "0.00% / 4.0% (-USD0)", 8, colCyan);
   CreateDashLabel("LBL_TARGET",   x + 10, y + 164, "Grid / Slip", 8, colMuted);
   CreateDashLabel("VAL_TARGET",   colV,   y + 164, "L1/3 | Slip 20p", 8, colCyan);
   CreateDashLabel("LBL_DTRADES",  x + 10, y + 182, "Daily Trades", 8, colMuted);
   CreateDashLabel("VAL_DTRADES",  colV,   y + 182, "0 (Max 1/box)", 8, colCyan);
   CreateDashLabel("LBL_RSTATUS",  x + 10, y + 200, "Risk Status", 8, colMuted);
   CreateDashLabel("VAL_RSTATUS",  colV,   y + 200, "SAFE", 8, colLime);

   CreateDashLabel("SEC_POS",      x + 10, y + 233, "OPEN POSITIONS", 8, colCyan);
   CreateDashLabel("LBL_OPEN_CNT", x + 10, y + 251, "Trades open", 8, colMuted);
   CreateDashLabel("VAL_OPEN_CNT", colV,   y + 251, "0", 8, colCyan);
   CreateDashLabel("LBL_FLT_PNL",  x + 10, y + 269, "Floating P&L", 8, colMuted);
   CreateDashLabel("VAL_FLT_PNL",  colV,   y + 269, "--", 8, colMuted);

   CreateDashLabel("SEC_BOX",      x + 10, y + 294, "SESSION BOX & REGIME STATUS", 8, colCyan);
   CreateDashLabel("LBL_STATE",    x + 10, y + 315, "Engine State", 8, colMuted);
   CreateDashLabel("VAL_STATE",    colV,   y + 315, "READY", 8, colCyan);
   CreateDashLabel("LBL_BOX_RNG",  x + 10, y + 338, "Asia Box Range", 8, colMuted);
   CreateDashLabel("VAL_BOX_RNG",  colV,   y + 338, "-- / --", 8, colCyan);
   CreateDashLabel("LBL_BOX_ATR",  x + 10, y + 361, "Box / M15 ATR", 8, colMuted);
   CreateDashLabel("VAL_BOX_ATR",  x + 10, y + 373, "$0.0 (0.0x) | ATR $0.00", 8, colCyan);
   CreateDashLabel("LBL_REGIME",   x + 10, y + 396, "H1 ER / SellADX", 8, colMuted);
   CreateDashLabel("VAL_REGIME",   colV,   y + 408, "ER: 0.00(>=0.18) ADX:0.0(>=20)", 8, colCyan);
   CreateDashLabel("LBL_MACRO",    x + 10, y + 431, "RF Dir / D1 EMA", 8, colMuted);
   CreateDashLabel("VAL_MACRO",    colV,   y + 443, "RF: NEUTRAL | D1 EMA: BULL", 8, colCyan);

   CreateDashLabel("VAL_FOOTER_T", x + 10,  y + 469, TimeToString(TimeCurrent(), TIME_DATE|TIME_MINUTES), 8, colCyan);
   CreateDashLabel("VAL_FOOTER_M", x + 205, y + 469, "MAGIC #" + IntegerToString(InpMagicNumber), 8, colCyan);

   ChartRedraw(0);
}

//+------------------------------------------------------------------+
//| Update the dashboard texts                                       |
//+------------------------------------------------------------------+
void UpdateDashboardUI()
{
   if(!g_dashVisible) return;

   color colCyan  = C'0,230,245';
   color colMuted = C'145,165,180';
   color colLime  = C'0,230,100';
   color colRed   = C'255,75,75';

   int    openCnt = 0;
   double fltPnL  = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(posInfo.SelectByIndex(i) && posInfo.Magic() == InpMagicNumber && posInfo.Symbol() == _Symbol)
      {
         openCnt++;
         fltPnL += posInfo.Profit() + posInfo.Swap() + posInfo.Commission();
      }
   }

   double todayNet = dailyClosedPnL + fltPnL;
   double todayPct = (dailyStartRef > 0) ? (todayNet / dailyStartRef) * 100.0 : 0.0;
   string signTdy  = (todayNet >= 0.0) ? "+" : "-";
   SetDashText("VAL_TDY_PNL",
               StringFormat("%sUSD%.2f (%s%.2f%%)", signTdy, MathAbs(todayNet), (todayPct >= 0.0 ? "+" : ""), todayPct),
               (todayNet >= 0.0) ? colLime : colRed);

   double totalNet = pnlBuy + pnlSell + fltPnL;
   string signTot  = (totalNet >= 0.0) ? "+" : "-";
   SetDashText("VAL_TOT_PNL",
               StringFormat("%sUSD%.2f", signTot, MathAbs(totalNet)),
               (totalNet >= 0.0) ? colLime : colRed);

   int totalClosed = cntWins + cntLosses;
   double winRate  = (totalClosed > 0) ? ((double)cntWins / totalClosed) * 100.0 : 0.0;
   SetDashText("VAL_WIN_LOSS",
               StringFormat("%d W / %d L (%.1f%%)", cntWins, cntLosses, winRate),
               colCyan);

   if(totalClosed > 0)
   {
      ulong avgMins = (totalHoldSeconds / (ulong)totalClosed) / 60;
      SetDashText("VAL_AVG_TIME", StringFormat("%d h %02d m", avgMins / 60, avgMins % 60), colMuted);
   }
   else SetDashText("VAL_AVG_TIME", "--", colMuted);

   double curMin = MathMin(AccountInfoDouble(ACCOUNT_BALANCE), AccountInfoDouble(ACCOUNT_EQUITY));
   double ddDollars  = MathMax(0.0, dailyStartRef - curMin);
   double ddPct      = (dailyStartRef > 0) ? (ddDollars / dailyStartRef) * 100.0 : 0.0;
   SetDashText("VAL_DD",
               StringFormat("%.2f%% / %.1f%% (-USD%.0f)", ddPct, InpMaxDailyDDPercent, ddDollars),
               (ddPct >= InpMaxDailyDDPercent * 0.75) ? colRed : colCyan);

   int maxLvls = InpEnableAdaptiveGrid ? InpMaxGridLevels : 1;
   SetDashText("VAL_TARGET", StringFormat("L%d/%d | Slip %dp", currentGridLevel, maxLvls, lastAppliedSlippage), colCyan);
   SetDashText("VAL_DTRADES", StringFormat("%d (Box %d/%d)", dailyTradesCnt, tradesOnCurrBox, InpMaxTradesPerBox), colCyan);

   bool isSafe = (ddPct < InpMaxDailyDDPercent) && !globalStopHit;
   SetDashText("VAL_RSTATUS", isSafe ? "SAFE" : "LOCKED", isSafe ? colLime : colRed);

   SetDashText("VAL_OPEN_CNT", IntegerToString(openCnt), colCyan);
   if(openCnt > 0)
   {
      string fSign = (fltPnL >= 0.0) ? "+" : "-";
      SetDashText("VAL_FLT_PNL", StringFormat("%sUSD%.2f", fSign, MathAbs(fltPnL)), (fltPnL >= 0.0) ? colLime : colRed);
   }
   else SetDashText("VAL_FLT_PNL", "--", colMuted);

   SetDashText("VAL_STATE", g_engineState, (openCnt > 0) ? colLime : colRed);

   if(g_currentBox.valid)
   {
      double boxUsd = g_currentBox.high - g_currentBox.low;
      SetDashText("VAL_BOX_RNG", StringFormat("%.1f / %.1f", g_currentBox.low, g_currentBox.high), colCyan);
      SetDashText("VAL_BOX_ATR", StringFormat("$%.1f (%.1fx) | ATR $%.2f", boxUsd, g_lastBoxATR, g_lastATR), (g_lastBoxATR >= InpMinBoxATR) ? colLime : colRed);
   }
   else
   {
      SetDashText("VAL_BOX_RNG", "-- / --", colMuted);
      SetDashText("VAL_BOX_ATR", "--", colMuted);
   }

   SetDashText("VAL_REGIME", StringFormat("ER:%.2f(>=%.2f) ADX:%.0f(>=%.0f)", g_liveER, g_lastDynER, g_liveADX, g_lastDynADX), colMuted);

   string rfTxt = (g_lastRFDir == 1) ? "BULL" : ((g_lastRFDir == -1) ? "BEAR" : "FLAT");
   string d1Txt = g_d1Bullish ? "BULL" : "BEAR";
   SetDashText("VAL_MACRO", StringFormat("RF: %-4s | D1 EMA: %s", rfTxt, d1Txt), g_d1Bullish ? colLime : colRed);

   SetDashText("VAL_FOOTER_T", TimeToString(TimeCurrent(), TIME_DATE|TIME_MINUTES), colCyan);
   ChartRedraw(0);
}

//+------------------------------------------------------------------+
//| Range Filter line, bands and direction at a bar                  |
//+------------------------------------------------------------------+
bool CalculateRangeFilter(int shift, double &filt, double &upper, double &lower, int &dir)
{
   int barsNeeded = MathMax(InpRF_WarmupBars, InpRF_Period * 5) + shift;
   double close[], atr[];
   ArraySetAsSeries(close, true);
   ArraySetAsSeries(atr, true);
   
   if(CopyClose(_Symbol, InpRF_TF, 0, barsNeeded, close) < barsNeeded) return false;
   if(CopyBuffer(hATR_RF, 0, 0, barsNeeded, atr) < barsNeeded) return false;

   double f = close[barsNeeded - 1];
   int trend = 0;

   for(int i = barsNeeded - 2; i >= shift; i--)
   {
      double rng = atr[i] * InpRF_Multiplier;
      double prev_f = f;
      
      if(close[i] > prev_f) f = (close[i] - rng < prev_f) ? prev_f : (close[i] - rng);
      else                  f = (close[i] + rng > prev_f) ? prev_f : (close[i] + rng);
         
      if(f > prev_f)       trend = 1;
      else if(f < prev_f)  trend = -1;
      
      if(i == shift)
      {
         filt  = f;
         upper = f + (rng * 0.25);
         lower = f - (rng * 0.25);
         dir   = trend;
      }
   }
   return true;
}


//+------------------------------------------------------------------+
//| Spread and cooldown checks                                       |
//+------------------------------------------------------------------+
bool CheckMarketStabilization()
{
   if(TimeCurrent() - lastTradeTime < InpCooldownMins * 60) return false;

   double atr[];
   ArraySetAsSeries(atr, true);
   if(CopyBuffer(hATR_RF, 0, 1, 1, atr) <= 0) return false;

   long spread = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   double maxAllowedSpread = MathMax((double)InpMaxSpreadPoints, (atr[0] / _Point) * 0.08);
   if(spread > maxAllowedSpread) return false;
   
   double candleSize = iHigh(_Symbol, InpRF_TF, 1) - iLow(_Symbol, InpRF_TF, 1);
   if(candleSize > atr[0] * InpMaxCandleATR) return false;

   return true;
}

//+------------------------------------------------------------------+
//| True inside the trading window                                   |
//+------------------------------------------------------------------+
bool IsInsideTradingHours()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   if(InpTradeStartHour < InpTradeEndHour)
      return (dt.hour >= InpTradeStartHour && dt.hour < InpTradeEndHour);
   return (dt.hour >= InpTradeStartHour || dt.hour < InpTradeEndHour);
}

//+------------------------------------------------------------------+
//| Draw the box on the chart                                        |
//+------------------------------------------------------------------+
void DrawBoxOnChart(BreakoutBox &box)
{
   ObjectDelete(0, "RF_BOX_HIGH");
   ObjectDelete(0, "RF_BOX_LOW");
   
   ObjectCreate(0, "RF_BOX_HIGH", OBJ_HLINE, 0, 0, box.high);
   ObjectSetInteger(0, "RF_BOX_HIGH", OBJPROP_COLOR, clrDodgerBlue);
   ObjectSetInteger(0, "RF_BOX_HIGH", OBJPROP_STYLE, STYLE_DASH);
   
   ObjectCreate(0, "RF_BOX_LOW", OBJ_HLINE, 0, 0, box.low);
   ObjectSetInteger(0, "RF_BOX_LOW", OBJPROP_COLOR, clrTomato);
   ObjectSetInteger(0, "RF_BOX_LOW", OBJPROP_STYLE, STYLE_DASH);
}
