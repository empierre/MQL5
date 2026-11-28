//+------------------------------------------------------------------+
//|                                       Nexus_Breakout_v1.80.mq5 |
//|          Copyright 2026, Emmanuel PIERRE                         |
//|      Licensed under GNU Affero General Public License v3.0       |
//|   Nexus Breakout: session box breakout engine for prop firms     |
//|   Market build: validated engines only (box, ORB, reversion)     |
//+------------------------------------------------------------------+
#property copyright "Emmanuel PIERRE"
#property link      "https://www.gnu.org/licenses/agpl-3.0.html"
#define  EA_VERSION "1.80"
#property version   EA_VERSION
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
   MODE_ORB=4,                 // 4 - Opening range breakout
   MODE_DAILY_VOL=5            // 5 - Daily volatility envelope (open D1 +/- k x ATR D1)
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
//| Account mode: the three risk profiles of the EA                  |
//+------------------------------------------------------------------+
enum ENUM_ACCOUNT_MODE
  {
   ACCOUNT_STANDARD=0,         // 0 - Standard (outside a challenge: funded or personal account)
   ACCOUNT_CHALLENGE=1,        // 1 - Challenge (higher risk, stop at target)
   ACCOUNT_RISKY=2,            // 2 - Risky (much higher risk, deep drawdowns possible)
   ACCOUNT_CHALLENGE_DYNAMIC=3 // 3 - Challenge dynamic (risk raised once a profit cushion is made)
  };
//+------------------------------------------------------------------+
//| Entry mode                                                       |
//+------------------------------------------------------------------+
enum ENUM_ENTRY_MODE
  {
   ENTRY_CLOSE=0,              // 0 - Bar close beyond the box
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
//| Pullback impulse origin                                          |
//+------------------------------------------------------------------+
enum ENUM_PB_ANCHOR
  {
   PB_ANCHOR_BOX_OPPOSITE=0,   // 0 - Opposite box edge
   PB_ANCHOR_BOX_EDGE=1,       // 1 - Breakout box edge
   PB_ANCHOR_DAY_EXTREME=2     // 2 - Day extreme
  };

//+------------------------------------------------------------------+
//| Symbol preset                                                    |
//+------------------------------------------------------------------+
enum ENUM_SYMBOL_PRESET
  {
   PRESET_AUTO=0,              // 0 - Automatic (detected from symbol name)
   PRESET_CUSTOM=1,            // 1 - Custom (use the inputs below)
   PRESET_XAUUSD=2,            // 2 - XAUUSD (gold)
   PRESET_US30=3               // 3 - US30 (Dow Jones)
  };

//+------------------------------------------------------------------+
//| Trading strategy                                                 |
//+------------------------------------------------------------------+
enum ENUM_STRATEGY
  {
   STRATEGY_BOX_BREAKOUT=0,    // 0 - Session box breakout
   STRATEGY_VOL_IMPULSE=1,     // 1 - Volatility impulse (advanced, not validated)
   STRATEGY_MEAN_REVERSION=2,  // 2 - Mean reversion on large candles (US30)
   STRATEGY_NOISE_AREA=3,      // 3 - Intraday momentum out of the noise area (US indices)
   STRATEGY_GAP_FADE=4,        // 4 - Fade of the cash open gap (US indices)
   STRATEGY_TREND_PULLBACK=5,  // 5 - Pullback in a strong trend (Holy Grail)
   STRATEGY_IBS=6,             // 6 - Internal bar strength mean reversion (US indices)
   STRATEGY_CALENDAR=7,        // 7 - Calendar effects: turn of the month, turnaround Tuesday
   STRATEGY_LAST_HALF_HOUR=8   // 8 - First half-hour return predicts the last half-hour (US indices)
  };
//+------------------------------------------------------------------+
//| Handling of very large session boxes                             |
//+------------------------------------------------------------------+
enum ENUM_LARGE_BOX_MODE
  {
   LARGE_BOX_KEEP=0,           // 0 - Keep the full box
   LARGE_BOX_FIBO_ZONE=1       // 1 - Reduce to a Fibonacci zone on the session close side
  };
//+------------------------------------------------------------------+
//| Dashboard corner                                                 |
//+------------------------------------------------------------------+
enum ENUM_DASH_CORNER
  {
   DASH_LEFT_UPPER=0,          // 0 - Left upper chart corner
   DASH_RIGHT_UPPER=1,         // 1 - Right upper chart corner
   DASH_LEFT_LOWER=2,          // 2 - Left lower chart corner
   DASH_RIGHT_LOWER=3          // 3 - Right lower chart corner
  };
//+------------------------------------------------------------------+
//| Dashboard colour theme                                           |
//+------------------------------------------------------------------+
enum ENUM_DASH_THEME
  {
   THEME_NEXUS=0,              // 0 - Nexus (black and amber)
   THEME_CLASSIC=1,            // 1 - Classic (navy and cyan)
   THEME_LIGHT=2,              // 2 - Light (white and black)
   THEME_CUSTOM=3              // 3 - Custom (colours below)
  };

//+------------------------------------------------------------------+
//| Time reference for the schedule inputs                           |
//+------------------------------------------------------------------+
enum ENUM_TIME_REFERENCE
  {
   TIME_SERVER=0,              // 0 - Broker server time
   TIME_GMT2_GMT3=1            // 1 - GMT+2 winter / GMT+3 summer (FTMO and most brokers)
  };

//--- 0. General
input group "=== 0. General ==="
input ulong                InpMagicNumber          = 20261117;             // Magic number
input string               InpTradeComment         = "Nexus Breakout";  // Order comment
input bool                 InpShowDashboard        = true;                 // Show the dashboard on the chart

//--- 1. Symbol Preset & Broker Symbols
input group "=== 1. Symbol Preset & Broker Symbols ==="
input ENUM_SYMBOL_PRESET   InpPreset               = PRESET_AUTO;          // Preset (Auto = by symbol, Custom = inputs below)
input string               InpGoldSymbols          = "XAUUSD,GOLD";        // Gold symbol names (comma separated)
input string               InpUS30Symbols          = "US30,DJ30,WS30,DJI,DOW";// US30 symbol names (comma separated)

//--- 1b. Broker Time
input group "=== 1b. Broker Time ==="
input ENUM_TIME_REFERENCE  InpTimeReference        = TIME_GMT2_GMT3;       // Time zone of all hours below
input bool                 InpAutoGMT                = true;               // Live: detect broker GMT offset
input int                  InpGMT_OFFSET_Winter      = 2;                  // Broker GMT offset, winter (tester / auto off)
input int                  InpGMT_OFFSET_Summer      = 3;                  // Broker GMT offset, summer (tester / auto off)

//--- 2. Risk & Lot Sizing
input group "=== 2. Risk & Lot Sizing ==="
input ENUM_LOT_CALC_METHOD InpLotMethod            = LOT_METHOD_MAX_DD;    // Lot sizing method
input ENUM_RISK_BASE       InpRiskBase             = RISK_BASE_STARTING_BAL;// Capital for risk % (risk mode only)
input double               InpCustomBalance        = 25000.0;              // Custom balance $ (if capital = Custom)
input double               InpRiskPercent          = 0.25;                 // Risk per trade % (risk mode only)
input double               InpFixedLot             = 0.01;                 // Fixed lot (fixed lot mode only)
input double               InpMaxLotCap            = 2.0;                  // Maximum lot per order (cap on the computed lot)
input double               InpRR_Ratio             = 3.0;                  // Take profit = stop distance x this ratio

//--- 3. Prop Firm Drawdown Limits
input group "=== 3. Prop Firm Drawdown Limits ==="
input double               InpTargetMaxDDPercent   = 9.0;                  // Max DD from peak % - stops EA (0 = off)
input bool                 InpEnableDailyDDProt    = true;                 // Daily DD protection (pause until next day)
input ENUM_DD_BASE         InpDailyDDBase          = DD_BASE_STARTING_EQUITY;// Daily DD reference (start balance / equity)
input double               InpMaxDailyDDPercent    = 4.0;                  // Max daily DD % (if daily protection on)

//--- 3b. Account mode (standard / challenge / risky / challenge dynamic)
input group "=== 3b. Account Mode ==="
input ENUM_ACCOUNT_MODE    InpAccountMode          = ACCOUNT_STANDARD;     // Account mode (Standard / Challenge / Risky / Challenge dynamic)
input double               InpChallengeRiskMult    = 1.25;                 // Challenge: risk per trade x this factor
input double               InpChallengeTargetPct   = 10.0;                 // Challenge: profit target % - close all and stop (0 = off)
input double               InpChallengeStartBal    = 0.0;                  // Challenge: account start balance $ (0 = balance at first start)
input double               InpRiskyRiskMult        = 2.0;                  // Risky: risk per trade x this factor
input double               InpBoostAtPct           = 3.0;                  // Challenge dynamic: profit % that switches to boosted risk (phase 2: 1.5)
input double               InpBoostRiskMult        = 2.0;                  // Challenge dynamic: risk factor once boosted
input double               InpBoostOffPct          = 0.0;                  // Challenge dynamic: back to challenge risk below this profit %
input bool                 InpDDScaleRisk          = true;                 // Challenge dynamic: cut risk with the room left under the start balance
input double               InpChallengeMaxLossPct  = 10.0;                 // Challenge dynamic: prop firm max loss % of start balance
input double               InpDDScaleMinMult       = 0.5;                  // Challenge dynamic: lowest risk factor when risk is cut

//--- 4b. Volatility impulse strategy
input group "=== 4b. Strategy (Box / Reversion / Impulse) ==="
enum ENUM_MARKET_STRATEGY
  {
   MKT_BOX_BREAKOUT=0,         // 0 - Session box / opening range breakout
   MKT_MEAN_REVERSION=2        // 2 - Mean reversion on large candles
  };
input ENUM_MARKET_STRATEGY InpMarketStrategy = MKT_BOX_BREAKOUT;  // Strategy (one per chart, use a distinct magic)
#define InpStrategy ((ENUM_STRATEGY)InpMarketStrategy)
input ENUM_TIMEFRAMES      InpVolTF                = PERIOD_M5;            // Impulse: candle timeframe
input ENUM_TIMEFRAMES      InpVolATRTF             = PERIOD_H1;            // Impulse: ATR timeframe
input int                  InpVolATRPeriod         = 45;                   // Impulse: ATR period
input double               InpVolDevFactor         = 2.0;                  // Impulse: candle range above X ATR
input int                  InpVolMinSizePts        = 0;                    // Impulse: min candle range, points (0 = off)
input double               InpVolSL_ATR            = 2.0;                  // Impulse: stop distance (x ATR)
input double               InpVolRR                = 2.0;                  // Impulse: take profit = stop x ratio
const bool                 InpRevUseRSI            = false;                // Reversion: RSI must confirm the excess
const ENUM_TIMEFRAMES      InpRevRSI_TF            = PERIOD_M15;           // Reversion RSI: timeframe
const int                  InpRevRSI_Period        = 2;                    // Reversion RSI: period
const double               InpRevRSI_Level         = 10.0;                 // Reversion RSI: buy below X, sell above 100 - X

//--- 4d. Noise area intraday momentum
//--- (Market build: hidden experimental engine) "=== 4d. Noise Area Momentum ==="
const int                  InpNA_OpenHour          = 16;                   // Noise area: cash session open hour (server)
const int                  InpNA_OpenMinute        = 30;                   // Noise area: cash session open minute (server)
const int                  InpNA_ExitHour          = 22;                   // Noise area: forced exit hour (server)
const int                  InpNA_ExitMinute        = 55;                   // Noise area: forced exit minute (server)
const int                  InpNA_Lookback          = 14;                   // Noise area: days used for the average move
const double               InpNA_BandMult          = 1.0;                  // Noise area: band width x the average move
const int                  InpNA_CheckMinutes      = 30;                   // Noise area: signal checked every X minutes
const int                  InpNA_ExitMode          = 1;                    // Noise area exit: 0 = opposite band, 1 = band or VWAP
const int                  InpNA_MaxTrades         = 3;                    // Noise area: max trades per day
//--- (Market build: hidden experimental engine) "=== Gap fade (strategy 4) ==="
const int                  InpGF_OpenHour          = 16;                   // Gap fade: cash open hour (server)
const int                  InpGF_OpenMinute        = 30;                   // Gap fade: cash open minute (server)
const int                  InpGF_RefHour           = 23;                   // Gap fade: previous close time, hour (server, previous day)
const int                  InpGF_RefMinute         = 0;                    // Gap fade: previous close time, minute
const int                  InpGF_EntryDelayMin     = 1;                    // Gap fade: minutes after the open before entry
const int                  InpGF_ATRPeriod         = 14;                   // Gap fade: D1 ATR period used to size the gap
const double               InpGF_MinGapATR         = 0.25;                 // Gap fade: min gap (x ATR D1)
const double               InpGF_MaxGapATR         = 0.80;                 // Gap fade: max gap (x ATR D1)
const double               InpGF_FillPct           = 1.00;                 // Gap fade: target = this share of the gap filled
const double               InpGF_SL_ATR            = 0.50;                 // Gap fade: stop distance (x ATR D1)
const int                  InpGF_ExitHour          = 22;                   // Gap fade: forced exit hour (server)
const int                  InpGF_ExitMinute        = 45;                   // Gap fade: forced exit minute (server)
const bool                 InpGF_Invert            = false;                // Gap fade: true = gap-and-go (trade with the gap)
const double               InpGF_GoRR              = 2.0;                  // Gap-and-go: take profit = stop x this ratio
//--- (Market build: hidden experimental engine) "=== Trend pullback / Holy Grail (strategy 5) ==="
const double               InpHG_ADXMin            = 28.0;                 // Holy Grail: min ADX H1 (trend strength)
const int                  InpHG_ERPeriod          = 10;                   // Holy Grail: efficiency ratio period (H1 bars)
const double               InpHG_ERMin             = 0.30;                 // Holy Grail: min efficiency ratio H1
const int                  InpHG_D1EMA             = 100;                  // Holy Grail: D1 EMA period for the trend side
const int                  InpHG_PullbackEMA       = 20;                   // Holy Grail: pullback EMA period (signal timeframe)
const double               InpHG_RSILow            = 15.0;                 // Holy Grail: RSI(2) below = buy pullback (above 100-x = sell)
const int                  InpHG_ArmBars           = 4;                    // Holy Grail: bars to wait for the trigger after a pullback
const double               InpHG_SLBufferATR       = 0.20;                 // Holy Grail: stop beyond the pullback extreme (x ATR)
const double               InpHG_RR                = 2.0;                  // Holy Grail: target in multiples of the stop
const int                  InpHG_MaxTrades         = 2;                    // Holy Grail: max trades per day
//--- (Market build: hidden experimental engine) "=== Internal bar strength (strategy 6) ==="
const int                  InpIBS_EntryHour        = 22;                   // IBS: decision hour, server (-1 = at each new D1 bar)
const int                  InpIBS_EntryMinute      = 45;                   // IBS: decision minute
const double               InpIBS_Low              = 0.15;                 // IBS: buy below this value (close near the low)
const double               InpIBS_High             = 0.85;                 // IBS: sell above this value (close near the high)
const bool                 InpIBS_AllowShort       = false;                // IBS: also trade the short side
const int                  InpIBS_TrendEMA         = 200;                  // IBS: D1 EMA trend filter (0 = off)
const int                  InpIBS_MaxBars          = 5;                    // IBS: max holding time in D1 bars
const double               InpIBS_SL_ATR           = 2.0;                  // IBS: protective stop (x ATR D1)
//--- (Market build: hidden experimental engine) "=== Calendar effects (strategy 7) ==="
const bool                 InpTOM_Enable           = true;                 // Turn of the month: buy before month end
const int                  InpTOM_DaysBefore       = 2;                    // Turn of the month: entry on the Nth last trading day
const int                  InpTOM_DaysAfter        = 3;                    // Turn of the month: exit on the Nth trading day of the new month
const bool                 InpTT_Enable            = false;                // Turnaround Tuesday: buy Tuesday after a down Monday
const double               InpTT_MinDropATR        = 0.5;                  // Turnaround Tuesday: min Monday drop (x ATR D1)
const int                  InpCal_EntryHour        = 22;                   // Calendar: entry / exit hour (server)
const int                  InpCal_EntryMinute      = 45;                   // Calendar: entry / exit minute
const int                  InpCal_TTOpenHour       = 16;                   // Turnaround Tuesday: entry hour (cash open, server)
const int                  InpCal_TTOpenMinute     = 30;                   // Turnaround Tuesday: entry minute
const double               InpCal_SL_ATR           = 2.0;                  // Calendar: protective stop (x ATR D1)
//--- (Market build: hidden experimental engine) "=== First / last half-hour momentum (strategy 8) ==="
const int                  InpIM_OpenHour          = 16;                   // Half-hour: cash open hour (server)
const int                  InpIM_OpenMinute        = 30;                   // Half-hour: cash open minute (server)
const int                  InpIM_MeasureMin        = 30;                   // Half-hour: length of the first window (minutes)
const int                  InpIM_RefMode           = 0;                    // Half-hour: 0 = move from the open, 1 = from the previous close
const int                  InpIM_RefHour           = 23;                   // Half-hour: previous close time, hour (previous day)
const int                  InpIM_EntryHour         = 22;                   // Half-hour: entry hour (server)
const int                  InpIM_EntryMinute       = 30;                   // Half-hour: entry minute
const int                  InpIM_ExitHour          = 22;                   // Half-hour: exit hour (server)
const int                  InpIM_ExitMinute        = 58;                   // Half-hour: exit minute
const double               InpIM_MinMoveATR        = 0.35;                 // Half-hour: min first-window move (x ATR H1)
const double               InpIM_SL_ATR            = 1.5;                  // Half-hour: protective stop (x ATR of the signal timeframe)
const int                  InpVolMaxTradesPerDay   = 3;                    // Impulse: max trades per day
const bool                 InpVolFollowRF          = false;                // Impulse: only in Range Filter direction
const bool                 InpVolReverse           = false;                // Impulse: trade against the candle (mean reversion)

//--- 4c. Market regime filter
input group "=== 4c. Market Regime Filter ==="
input bool                 InpUseVolRegime         = false;                // Trade only in volatile regimes (all strategies)
input int                  InpVolRegimeATRPeriod   = 14;                   // Regime: daily ATR period
input int                  InpVolRegimeAvgDays     = 100;                  // Regime: days for the ATR average
input double               InpVolRegimeMinRatio    = 1.0;                  // Regime: min daily ATR / its average
const double               InpMaxPrevRangeATR      = 0.0;                  // Exhaustion: skip the day if yesterday range > X ATR D1 (0 = off)

//--- 4. Direction, Range Filter & Regime
input group "=== 4. Direction, Range Filter & Regime ==="
input bool                 InpAllowBuy             = true;                 // Allow BUY trades
input bool                 InpAllowSell            = true;                 // Allow SELL trades

input int                  InpRF_Period            = 29;                   // Range Filter: ATR period
input double               InpRF_Multiplier        = 2.5;                  // Range Filter: band width multiplier
input int                  InpRF_WarmupBars        = 500;                  // Range Filter: bars used to initialise the filter
input ENUM_TIMEFRAMES      InpRF_TF                = PERIOD_M15;           // Signal timeframe (Range Filter and breakout bars)

input ENUM_TIMEFRAMES      InpRegime_TF            = PERIOD_H1;            // Regime filter: timeframe of ADX / efficiency ratio
input int                  InpRegime_Period        = 14;                   // Regime filter: ADX / efficiency ratio period
input bool                 InpRequireDirectional   = true;                 // Regime: trend direction must match trade
input bool                 InpRequireDI_OnER       = true;                 // Regime ER: DI must also match trade
input double               InpMinMarketATR         = 0.0;                  // Pause if ATR below (price units, 0 = off)

input ENUM_REGIME_FILTER    InpBuyRegime           = REGIME_KAUFMAN_ER;    // BUY regime filter
input ENUM_ADAPTIVE_ER_MODE InpAdaptiveBuyER       = ADAPT_TURBULENCE_ATR; // BUY ER threshold mode (ER regime only)
input double               InpBuy_ER_MidVol        = 0.18;                 // BUY min ER, normal volatility
input double               InpBuy_ER_HighVol       = 0.22;                 // BUY min ER, high volatility (or mode Off)
input double               InpLowVolATR_Thresh     = 3.0;                  // ATR below = low volatility
input double               InpHighVolATR_Thresh    = 5.8;                  // ATR above = high volatility
input double               InpBuy_ADX_Min          = 18.0;                 // BUY min ADX (ADX regimes only)

input ENUM_REGIME_FILTER   InpSellRegime           = REGIME_ADX_RISING;    // SELL regime filter
input double               InpSell_ADX_Min         = 20.0;                 // SELL min ADX (ADX regimes only)
input double               InpSell_ER_Min          = 0.20;                 // SELL min ER (ER regime only)

input bool                 InpUseMacroD1Filter     = true;                 // D1 EMA filter (stricter against D1 trend)
input int                  InpMacroD1_SlowEMA      = 100;                  // D1 EMA period - D1 filter only
input double               InpBelowD1_BuyER_Min    = 0.24;                 // BUY min ER below D1 EMA (D1 filter only)
input double               InpAboveD1_SellADX_Min  = 24.0;                 // SELL min ADX above D1 EMA (D1 filter only)

//--- 5. Breakout Box & Stops
input group "=== 5. Breakout Box & Stops ==="
input double               InpMaxBreakoutDistATR   = 3.0;                  // Skip if close is > X ATR beyond box
input bool                 InpUseBufferATR         = false;                // Breakout buffer in ATR (true) or in points (false)
input int                  InpBufferPoints         = 30;                   // Breakout buffer, points (if not ATR)
input double               InpBufferATR            = 0.20;                 // Breakout buffer (x ATR) - when buffer in ATR is true
input int                  InpMaxTradesPerBox      = 1;                    // Max trades per box
input bool                 InpAllowReverseBreakout = false;                // After the quota: one more trade, opposite side only
input bool                 InpUseRoundFilter       = false;                // Box: breakout must also cross a round number
input double               InpRoundStep            = 0.0;                  // Round number step in price units (e.g. 10 gold, 100 US30)
input bool                 InpRoundTPAdjust        = false;                // Box: move the target just before a nearby round number
input double               InpRoundTPZoneR         = 0.3;                  // Round TP: adjust if the round level is within X R of the target
input double               InpMinSL_ATR            = 1.0;                  // Min stop distance (x ATR)
input double               InpMaxSL_ATR            = 3.0;                  // Max stop distance (x ATR)
input bool                 InpUseBoxATRFilter      = true;                 // Filter box height in ATR (min / max below)
input double               InpMinBoxATR            = 2.1;                  // Min box height (x ATR) - box filter only
input int                  InpMinBoxPoints         = 0;                    // Min box height, points (0 = off)
input double               InpMaxBoxATR            = 99.0;                 // Max box height (x ATR) - box filter only
input double               InpLowVolMaxBoxATR      = 4.5;                  // Max box height in low volatility (x ATR)
input ENUM_LARGE_BOX_MODE  InpLargeBoxMode         = LARGE_BOX_KEEP;       // Large box handling
input double               InpLargeBoxATR          = 6.0;                  // Large box: height above X ATR
input double               InpLargeBoxFib          = 0.382;                // Large box: zone kept (fraction of height)
input int                  InpAsiaStartHour        = 1;                    // Asia box start hour (time zone set in Broker Time)
input int                  InpAsiaEndHour          = 8;                    // Asia box end hour (time zone set in Broker Time)
input ENUM_BOX_SOURCE      InpBoxSource            = BOX_WICKS;            // Box built on wicks (high / low) or candle bodies
input double               InpBoxExpandPct         = 10.0;                 // Box widen (+) / narrow (-), % of height
input ENUM_BOX_TF          InpBoxTF                = BTF_M15;              // Timeframe of the bars used to build the box
input ENUM_BOX_TF          InpConfirmTF            = BTF_H1;               // Breakout confirmation timeframe

//--- 6. Trading Hours & Flat Closures
input group "=== 6. Trading Hours & Flat Closures ==="
input bool                 InpUseTradeWindow       = true;                 // Only open trades inside the trading window
input int                  InpTradeStartHour       = 8;                    // Trading window start hour (if window on)
input int                  InpTradeEndHour         = 19;                   // Trading window end hour (if window on)
input int                  InpCooldownMins         = 60;                   // Minimum minutes between two entries

input bool                 InpSkipYearEnd          = true;                 // Pause and close all during year-end holidays
input int                  InpYearEndStartDay      = 15;                   // December day the holiday pause starts
input int                  InpNewYearEndDay        = 6;                    // January day trading resumes

input bool                 InpEnableEODFlat        = true;                 // Close all positions at the end of each day
input int                  InpEODCloseHour         = 20;                   // End-of-day close hour (if EOD close on)
input int                  InpEODCloseMinute       = 45;                   // End-of-day close minute
input bool                 InpEnableFridayFlat     = true;                 // Close all positions on Friday evening
input int                  InpFridayCloseHour      = 21;                   // Friday close hour (if Friday close on)
input int                  InpFridayCloseMinute    = 30;                   // Friday close minute

//--- 7. Swap Protection (broker server time)
input group "=== 7. Swap Protection (broker server time) ==="
input bool                 InpSwapProtection       = true;                 // Close all before the daily swap time
input int                  InpSwapCloseHour        = 23;                   // Swap close hour (broker server time, usually 23)
input int                  InpSwapCloseMinute      = 55;                   // Swap close minute

//--- 8. News Filters - common
input group "=== 8. News Filters - Common ==="
input bool                 InpUseLiveCalendar      = true;                 // Live: use MT5 economic calendar
input int                  InpNewsServerMinusET      = -1;                 // Server minus New York hours (-1 = auto)

//--- 8a. CPI filter
input group "=== 8a. US CPI Filter (8:30 New York) ==="
input bool                 InpEnableCPI_Filter       = true;               // US CPI filter
input bool                 InpCPI_CloseOpenTrades    = true;               // CPI: close open positions when the window starts
input int                  InpCPI_MinutesBefore      = 100;                // CPI window: minutes before release
input int                  InpCPI_MinutesAfter       = 60;                 // CPI window: minutes after release
input bool                 InpSkipCPIDays            = true;               // No new trade on US CPI days
input bool                 InpSkipFOMCDays           = true;               // No new trade on FOMC decision days
input int                  InpNewsDaysBefore         = 0;                  // CPI / FOMC: also skip N trading days before
input int                  InpNewsDaysAfter          = 0;                  // CPI / FOMC: also skip N trading days after

//--- 8b. NFP filter
input group "=== 8b. US NFP Filter (8:30 New York) ==="
input bool                 InpEnableNFP_Filter       = false;              // US NFP filter (Non-Farm Payrolls)
input bool                 InpNFP_CloseOpenTrades    = true;               // NFP: close open positions when the window starts
input int                  InpNFP_MinutesBefore      = 120;                // NFP window: minutes before release
input int                  InpNFP_MinutesAfter       = 120;                // NFP window: minutes after release

//--- 9. Trailing & Exits
input group "=== 9. Trailing & Exits ==="


input bool                 InpUseTrailingBE        = true;                 // Move stop to break-even once profit reaches 1R
const int                  InpMaxBarsNoBE          = 0;                    // Time barrier: close after N signal bars without break-even (0 = off)
input double               InpBE_ATR_Mult          = 0.15;                 // Break-even offset beyond entry (x ATR)
input bool                 InpUseTrailingStop      = true;                 // ATR trailing stop once profit reaches 1.5R
input double               InpTrailATR_Mult        = 2.0;                  // Trailing distance (x ATR) - trailing stop only
input double               InpTrailStepATR         = 0.25;                 // Minimum stop move (x ATR) - trailing stop only
const bool                 InpUseCKStop            = false;                // Chande Kroll trailing stop (replaces the ATR trailing)
const ENUM_TIMEFRAMES      InpCK_TF                = PERIOD_H1;            // Chande Kroll: timeframe
const int                  InpCK_P                 = 10;                   // Chande Kroll: ATR and extreme period (p)
const double               InpCK_X                 = 1.0;                  // Chande Kroll: ATR multiplier (x)
const int                  InpCK_Q                 = 9;                    // Chande Kroll: smoothing period (q)
const double               InpCK_StartR            = 1.0;                  // Chande Kroll: start once profit reaches X R


//--- 10. Slippage, Spread & Spike Shield
input group "=== 10. Slippage, Spread & Spike Shield ==="
input bool                 InpUseDynamicSlippage   = true;                 // Dynamic slippage (follows volatility)
input int                  InpBaseSlippagePts      = 20;                   // Allowed slippage (points) - base value
input int                  InpMaxSlippagePts       = 50;                   // Max slippage, points (dynamic only)
input double               InpSlippageATR_Ratio    = 0.08;                 // Slippage = ATR x ratio (dynamic only)
input bool                 InpBlockSpikeEntry      = true;                 // Skip signal candles that look like news spikes
input double               InpMaxWickRatio         = 0.55;                 // Spike: max wick / candle ratio
input double               InpMaxSpreadToATR_Pct   = 12.0;                 // Skip signal if spread exceeds this % of ATR
input int                  InpMaxSpreadPoints      = 65;                   // Max spread, points (min 8 % of ATR)
input double               InpMaxCandleATR         = 2.2;                  // Spike: max signal candle size (x ATR)

//--- 11. Pyramid (Adaptive Grid)
input group "=== 11. Pyramid (Adaptive Grid) ==="
input bool                 InpEnableAdaptiveGrid   = true;                 // Pyramid: add position in profit
input int                  InpMaxGridLevels        = 2;                    // Pyramid: max number of positions - pyramid only
input double               InpGridStepATR          = 0.40;                 // Pyramid: step between entries (x ATR)
input double               InpGridLotMult          = 1.00;                 // Pyramid: lot multiplier per level
const bool                 InpGridLockBE           = false;                // Pyramid: basket stop at L1 break-even when a level is added
input bool                 InpUnifyBasketTP        = true;                 // Pyramid: same TP for all positions
input bool                 InpStrictFIFO           = true;                 // Manage positions in FIFO order (US brokers)

//--- 12. Dashboard & Logs
input group "=== 12. Dashboard & Logs ==="
input ENUM_DASH_THEME      InpDashTheme            = THEME_NEXUS;          // Dashboard colour theme
input ENUM_DASH_CORNER     InpDashCorner           = DASH_LEFT_UPPER;      // Dashboard corner
input int                  InpDashX                = 12;                   // Dashboard X distance from edge (px)
input int                  InpDashY                = 24;                   // Dashboard Y distance from edge (px)
input string               InpDashFont             = "Consolas";           // Dashboard font (fixed width recommended)
input color                InpColBackground        = C'14,14,14';          // Custom theme: background
input color                InpColBorder            = C'255,184,0';         // Custom theme: borders
input color                InpColAccent            = C'255,200,40';        // Custom theme: titles and values
input color                InpColMuted             = C'165,165,165';       // Custom theme: labels
input color                InpColPositive          = C'70,215,120';        // Custom theme: gains / OK states
input color                InpColNegative          = C'255,95,60';         // Custom theme: losses / alerts
input color                InpColButton            = C'40,40,40';          // Custom theme: close button
input bool                 InpEnableSummaryLogs    = true;                 // Print a yearly summary in the journal at the end
input bool                 InpEnableMonthlyLogs    = false;                // Print a monthly summary in the journal at the end

//--- 12b. Box on chart
input group "=== 12b. Box Drawing on Chart ==="
input bool                 InpDrawBreakoutBox      = true;                 // Draw session boxes and breakout levels
input color                InpBoxFillColor         = C'60,60,60';          // Box colour
input color                InpBoxHighColor         = C'70,215,120';        // BUY breakout level colour (box high)
input color                InpBoxLowColor          = C'255,95,60';         // SELL breakout level colour (box low)
input int                  InpBoxHistoryDays       = 30;                   // Days of boxes kept on the chart

//--- 13. Advanced (expert users)
input group "=== 13. Advanced (expert users) ==="
input ENUM_RANGE_MODE      InpRangeMode            = MODE_PREV_SESSION;    // Box mode - presets use Previous session
input int                  InpH4_LookbackBars      = 3;                    // H4 box: number of H4 bars - H4 mode only
input ENUM_TIMEFRAMES      InpATH_TF               = PERIOD_D1;            // ATH box: timeframe - ATH mode only
input int                  InpATH_Bars             = 500;                  // ATH box: bars scanned - ATH mode only
input int                  InpPriceChannelPeriod   = 20;                   // Donchian: channel period - Donchian mode only
input ENUM_TIMEFRAMES      InpPriceChannelTF       = PERIOD_M15;           // Donchian: channel timeframe - Donchian mode only
input double               InpDailyVolMult         = 0.30;                 // Daily vol: band = open D1 +/- this x ATR D1 - daily vol mode only
input int                  InpDailyVolATRPeriod    = 14;                   // Daily vol: ATR D1 period - daily vol mode only
input double               InpVolatilityFilterMult = 1.0;                  // Donchian: min ATR / fast ATR ratio
input int                  InpEntryDelayMins       = 1;                    // ORB: entry delay after box (min)
input int                  InpORBStartMin          = 0;                    // ORB: box start minute (with US start hour)
input int                  InpORBMinutes           = 0;                    // ORB: box length in minutes (0 = US start/end hours)
input ENUM_SESSION_TARGET  InpTargetSession        = SESS_ASIA;            // Session for the box (session mode)
input int                  InpLondonStartHour      = 9;                    // London box start hour (server) - London session only
input int                  InpLondonEndHour        = 16;                   // London box end hour (server) - London session only
input int                  InpUSStartHour          = 15;                   // US box start hour (server) - US session only
input int                  InpUSEndHour            = 22;                   // US box end hour (server) - US session only
input bool                 InpCrashProtection        = false;              // Pause after an abnormally large H1 candle
input double               InpCrashH1_ATR_Mult       = 4.0;                // Crash: H1 candle size (x H1 ATR)
input bool                 InpPercentagePipsMode   = false;                // Stop distance in % of price (not recommended)
input bool                 InpUseFiboTP            = false;                // Close part of the position at a Fibonacci extension
input double               InpFiboTP1_Level        = 2.022;                // Partial close level (x initial risk)
input double               InpFiboTP1_ClosePct     = 50.0;                 // Partial close volume (%) - partial close only
input bool                 InpUseMagicTrailSL      = false;                // Fixed-distance trailing stop
input int                  InpMagicTrailPoints     = 125;                  // Fixed trailing distance (points)
input bool                 InpUseTrailingTP        = false;                // Move the take profit with price
input int                  InpTrailingTP_TriggerPts = 100;                 // Trailing TP: start after X points
input int                  InpTrailingTP_DistPts   = 100;                  // Trailing TP: distance from price (points)
input bool                 InpUseVirtualExpiration = false;                // Close positions after a maximum lifetime
input int                  InpVirtualExpMinutes    = 240;                  // Position lifetime (minutes) - lifetime close only
input ENUM_ENTRY_MODE      InpEntryMode            = ENTRY_CLOSE;          // Entry mode (close or Fibonacci pullback)
input ENUM_PB_ANCHOR       InpPBAnchor             = PB_ANCHOR_DAY_EXTREME;// Pullback: impulse origin - pullback mode only
input double               InpPBEntryFib           = 0.50;                 // Pullback: entry retracement
input double               InpPBStopFib            = 1.0;                  // Pullback: stop retracement (1.0 = origin)
input double               InpPBTargetExt          = 1.0;                  // Pullback: target extension
input int                  InpPBMaxBars            = 8;                    // Pullback: cancel after N bars
input bool                 InpPBDrawLevels         = true;                 // Pullback: draw levels

//--- 14. Strategy Tester Only
input group "=== 14. Strategy Tester Only ==="
input int                  InpTestExtraCostPts     = 0;                    // Tester: extra cost per trade, points

//--- Global Variables
//--- values set from the preset in OnInit()
double   g_maxLotCap      = InpMaxLotCap;
ENUM_ADAPTIVE_ER_MODE g_adaptiveBuyER = InpAdaptiveBuyER;
double   g_buyERMidVol    = InpBuy_ER_MidVol;
bool     g_useBufferATR   = InpUseBufferATR;
int      g_maxSpreadPoints= InpMaxSpreadPoints;
bool     g_enableGrid     = InpEnableAdaptiveGrid;
string   g_presetName     = "Custom";
//--- Candle strategy values (validated defaults unless preset = Custom)
bool     g_candleStrategy = false;                // impulse or reversion engine active
bool     g_noiseStrategy  = false;                // noise area momentum engine active
datetime g_naLastCheck    = 0;                    // last noise area check time
bool     g_gapStrategy    = false;                // gap fade engine active
bool     g_hgStrategy     = false;                // trend pullback engine active
datetime g_gfLastDay      = 0;                    // gap fade: day already handled
datetime g_hgLastBar      = 0;                    // Holy Grail: last signal bar processed
int      g_hgArmSide      = 0;                    // Holy Grail: armed side (1 buy, -1 sell, 0 none)
int      g_hgArmLeft      = 0;                    // Holy Grail: bars left for the trigger
double   g_hgArmExtreme   = 0.0;                  // Holy Grail: pullback extreme for the stop
int      hGF_ATR          = INVALID_HANDLE;       // gap fade: D1 ATR
int      hHG_ADX          = INVALID_HANDLE;       // Holy Grail: ADX H1
int      hHG_EMA_D1       = INVALID_HANDLE;       // Holy Grail: D1 EMA
int      hHG_EMA          = INVALID_HANDLE;       // Holy Grail: pullback EMA
int      hHG_RSI          = INVALID_HANDLE;       // Holy Grail: RSI(2)
bool     g_ibsStrategy    = false;                // IBS engine active
bool     g_calStrategy    = false;                // calendar engine active
int      hD1_ATR          = INVALID_HANDLE;       // IBS / calendar: D1 ATR
int      hIBS_EMA         = INVALID_HANDLE;       // IBS: D1 trend EMA
datetime g_ibsLastCheck   = 0;                    // IBS: last decision time
datetime g_calLastCheck   = 0;                    // calendar: last decision time
datetime g_calTTLastDay   = 0;                    // calendar: last Tuesday handled
int      g_calTradeKind   = 0;                    // calendar: 1 = turn of month, 2 = turnaround Tuesday
datetime g_engineEntryDay = 0;                    // IBS: day of the entry (for the holding count)
bool     g_imStrategy     = false;                // half-hour momentum engine active
datetime g_imLastDay      = 0;                    // half-hour: day already handled
int      hExhATR_D1       = INVALID_HANDLE;       // exhaustion filter: D1 ATR
int      hIM_ATR_H1       = INVALID_HANDLE;       // half-hour: ATR H1
double   g_volDevFactor   = 2.0;                  // candle range threshold in ATR
double   g_volStopATR     = 2.0;                  // stop distance in ATR
double   g_volRewardRatio = 2.0;                  // take profit = stop x ratio
bool     g_volReverse     = false;                // trade against the candle
string   g_candleLabel    = "IMPULSE";            // engine name for logs and dashboard
//--- diagnostic counters printed at the end of a test
int      g_largeBoxCuts = 0;
int      g_signalsSeen = 0, g_rejectLot = 0, g_rejectMargin = 0, g_rejectVolume = 0, g_rejectStops = 0, g_rejectTradeOff = 0;
//--- dashboard colours, set from the theme in OnInit()
color    g_colBackground  = C'14,14,14';
color    g_colBorder      = C'255,184,0';
color    g_colAccent      = C'255,200,40';
color    g_colMuted       = C'165,165,165';
color    g_colPositive    = C'70,215,120';
color    g_colNegative    = C'255,95,60';
color    g_colButton      = C'40,40,40';
int      hATR_RF;
int      hATR_Fast      = INVALID_HANDLE; // Dedicated handle for fast ATR (Donchian test 1)
int      hATR_H1        = INVALID_HANDLE;
int      hADX_Regime    = INVALID_HANDLE;
int      hEMA_D1_Slow   = INVALID_HANDLE;
int      hRegimeATR_D1  = INVALID_HANDLE; // daily ATR for the market regime filter
int      hDailyVolATR   = INVALID_HANDLE; // daily ATR for the daily volatility envelope box
double   g_regimeRatio  = 0.0;            // last daily ATR / average ATR
datetime lastBarTime    = 0;
datetime lastManageM1   = 0;
bool     g_pbActive      = false;  // waiting for a pullback
int      g_pbSide        = 0;
double   g_pbAnchor      = 0.0;    // impulse origin
double   g_pbExtreme     = 0.0;    // impulse extreme (updated while waiting)
double   g_pbEntry       = 0.0, g_pbSL = 0.0, g_pbTP = 0.0;
double   g_pbATR         = 0.0, g_pbBuffer = 0.0;
datetime g_pbSetupTime   = 0;
double   g_pbBoxHigh     = 0.0, g_pbBoxLow = 0.0;
int      g_pbSetups      = 0, g_pbEntries = 0, g_pbTimeouts = 0;
double   g_forcedTPPrice = 0.0;    // forced target for the next entry
int      g_cpiPauses     = 0;
datetime g_lastCPIDay    = 0;
datetime lastTradeTime  = 0;
datetime lastDashUpdate = 0;

double   tradedBoxHigh   = 0;
double   tradedBoxLow    = 0;
int      tradesOnCurrBox = 0;
int      g_boxLastSide      = 0;               // side of the last trade on the current box
bool     g_boxReverseUsed   = false;           // reverse breakout already taken on this box
int      g_restoredBoxSide  = 0;               // side of today's last entry found at restart
double   initialBalance  = 0;
double   dailyStartRef   = 0;
int      hVolATR         = INVALID_HANDLE;
int      hCK_ATR         = INVALID_HANDLE;   // ATR of the Chande Kroll stop
int      hRevRSI         = INVALID_HANDLE;   // RSI confirming a mean-reversion entry
datetime g_lastVolBar    = 0;
int      g_volSignals    = 0;
double   dailyStartEqu   = 0;
double   dailyClosedPnL  = 0;
int      dailyTradesCnt  = 0;
int      lastDayOfYear   = -1;
bool     globalStopHit   = false;
bool     g_targetReached = false;   // challenge profit target reached: no new trade
bool     g_boostActive   = false;   // challenge dynamic: boosted risk in use
double   g_maxPeakEquity = 0.0;
int      g_restoredBoxTrades = 0;               // trades of today found at restart (box quota)
bool     g_historyReady      = false;           // all indicators fully calculated
bool     g_historyLogged     = false;           // "loading history" message printed once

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
void ApplySymbolPreset();
void RunVolatilityImpulse();
void OpenImpulseTrade(int side, double slDist);
void RunNoiseArea();
bool NA_PriceAt(datetime t, double &price, bool useOpen);
double NA_AverageMove(datetime todayOpen, int minutesFromOpen);
double NA_SessionVWAP(datetime sessionOpen);
void OpenNoiseTrade(int side, double slDist);
void RunGapFade();
void RunTrendPullback();
bool OpenEngineTrade(int side, double slDist, double tpDist);
double HG_EfficiencyRatio();
void RunIBS();
void RunCalendar();
void RunLastHalfHour();
void CheckTimeBarrier();
bool IsExhaustedDay();
int  TradingDaysLeftInMonth(datetime t);
int  TradingDayOfMonth(datetime t);
bool RoundLevelCrossed(int side, double boxEdge, double price);
double RoundAdjustedTP(int side, double entry, double tp, double slDist);
bool IsInsideFreezeLevel(ulong ticket);
bool SafeModify(ulong ticket, double sl, double tp);
bool SafeClose(ulong ticket);
bool SafeClosePartial(ulong ticket, double volume);
string NextNewsText();
bool SymbolMatchesList(string symbolUpper, string list);
int  ReferenceShiftHours();
datetime ReferenceTime();
bool CalendarEventWindow(string keyword, int minutesBefore, int minutesAfter, bool &available);
void ApplyDashboardTheme();
int  SundayOfMonth(int year, int month, int n);
bool IsEuropeanSummerTime(datetime t);
bool IsUSDaylightTime(datetime t);
int  ServerMinusNewYork();
bool IsOrderFeasible(ENUM_ORDER_TYPE type, double lots, double price, double sl, double tp);
void CheckSessionAndSwapExits();
void CheckVirtualExpirations();
void ManageOpenPositions();
bool GetChandeKrollStops(double &longStop, double &shortStop);
bool ReversionRSIConfirms(int side);
void CheckAdaptiveGridScaling();
void UpdateDashboardUI();
void RefreshLiveTelemetry();
bool IsNFPDisturbanceNear();
bool IsCPIWindow();
bool IsSkippedNewsDay();
void RefreshCandleStrategyPanel();
bool DateInList(const int &list[], int key);
bool CalendarHasEventOn(datetime dayStart, string codeA, string codeB);
bool IsNewsDay(datetime dayStart);
datetime ShiftTradingDays(datetime dayStart, int shift);
ENUM_TIMEFRAMES BoxTFToPeriod(ENUM_BOX_TF tf);
bool IsStockCrashCondition();
bool CheckMarketStabilization();
bool IsInsideTradingHours();
int  CountOpenPositions();
void DrawBoxOnChart(BreakoutBox &box);
void DrawChartObject(string name, ENUM_OBJECT type, datetime t1, double p1, datetime t2, double p2, color col, ENUM_LINE_STYLE style, bool fill);
bool CheckRiskLimits(const BreakoutBox &box);
bool CheckAccountDrawdown();
bool IndicatorsReady();
bool IsVolatileRegime();
bool HandleReady(int handle, int barsNeeded);
string StateKey(string name);
void SaveState();
void RestoreState();
bool CalculateRangeFilter(int shift, double &filt, double &upper, double &lower, int &dir);
double GetDynamicBuyERThreshold(double currentATR, double boxSizeATR);
void UpdateDynamicSlippage(double currentATR);
bool IsNewsSpikeCandle(int side, double currentATR);
bool CheckSideRegime(int side, ENUM_REGIME_FILTER mode, double minADX, double minER);
double CalculateLotSize(double slDistancePrice);
double AccountRiskMultiplier();
bool   ChallengeTargetReached();
bool   IsChallengeMode();
double ChallengeProfitPct();
double LossPerLot(double slDistancePrice);
double NormalizeLot(double lots);
void MoveAllPositionsSL(double newSL);
void CloseAllPositions(string reason="");
void CreateDashboardUI();
void SetDashText(string name, string text, color col = clrNONE);
void CreateDashRect(string name, int x, int y, int w, int h, color bgCol, color brdCol);
void CreateDashLabel(string name, int x, int y, string text, int fontSize, color col, string fontName = "");
void CheckBreakoutEntry(int side, const BreakoutBox &box, double buffer, double currentATR, const MqlDateTime &dtNow, double forcedSLDist);
void ArmPullback(int side, const BreakoutBox &box, double buffer, double currentATR);
void UpdatePullbackLevels();
void CheckPullbackTrigger();
void CancelPullback(string why);
int  GetGMTOffset();
bool IsYearEndHoliday();

//+------------------------------------------------------------------+
//| Expert initialization: indicator handles, counters, dashboard    |
//+------------------------------------------------------------------+
int OnInit()
{
   //--- 1. Symbol preset and dashboard theme
   ApplySymbolPreset();
   ApplyDashboardTheme();

   //--- 2. Trade object settings
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetTypeFillingBySymbol(_Symbol);                    // FOK / IOC / Return as allowed by the broker
   trade.SetDeviationInPoints(InpBaseSlippagePts);
   lastAppliedSlippage = InpBaseSlippagePts;

   //--- 3. Reset statistics counters
   ArrayInitialize(pnlYear, 0.0);
   ArrayInitialize(cntYear, 0);
   ArrayInitialize(pnlMonth, 0.0);
   ArrayInitialize(cntMonth, 0);
   
   //--- 4. Create indicator handles
   hATR_RF = iATR(_Symbol, InpRF_TF, InpRF_Period);
   if(g_candleStrategy)
   {
      hVolATR = iATR(_Symbol, InpVolATRTF, InpVolATRPeriod);
      if(hVolATR == INVALID_HANDLE) return(INIT_FAILED);
      if(InpRevUseRSI)
      {
         hRevRSI = iRSI(_Symbol, InpRevRSI_TF, InpRevRSI_Period, PRICE_CLOSE);
         if(hRevRSI == INVALID_HANDLE) return(INIT_FAILED);
      }
   }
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

   if(InpMaxPrevRangeATR > 0.0)
   {
      hExhATR_D1 = iATR(_Symbol, PERIOD_D1, 14);
      if(hExhATR_D1 == INVALID_HANDLE) return(INIT_FAILED);
   }

   if(InpUseVolRegime)
   {
      hRegimeATR_D1 = iATR(_Symbol, PERIOD_D1, InpVolRegimeATRPeriod);
      if(hRegimeATR_D1 == INVALID_HANDLE) return(INIT_FAILED);
   }

   //--- 4a. Handles of the gap fade and trend pullback engines
   if(InpStrategy == STRATEGY_GAP_FADE)
   {
      hGF_ATR = iATR(_Symbol, PERIOD_D1, InpGF_ATRPeriod);
      if(hGF_ATR == INVALID_HANDLE) return(INIT_FAILED);
   }
   if(InpStrategy == STRATEGY_TREND_PULLBACK)
   {
      hHG_ADX    = iADX(_Symbol, PERIOD_H1, 14);
      hHG_EMA_D1 = iMA(_Symbol, PERIOD_D1, InpHG_D1EMA, 0, MODE_EMA, PRICE_CLOSE);
      hHG_EMA    = iMA(_Symbol, InpRF_TF, InpHG_PullbackEMA, 0, MODE_EMA, PRICE_CLOSE);
      hHG_RSI    = iRSI(_Symbol, InpRF_TF, 2, PRICE_CLOSE);
      if(hHG_ADX == INVALID_HANDLE || hHG_EMA_D1 == INVALID_HANDLE ||
         hHG_EMA == INVALID_HANDLE || hHG_RSI == INVALID_HANDLE) return(INIT_FAILED);
   }

   if(InpStrategy == STRATEGY_IBS || InpStrategy == STRATEGY_CALENDAR)
   {
      hD1_ATR = iATR(_Symbol, PERIOD_D1, 14);
      if(hD1_ATR == INVALID_HANDLE) return(INIT_FAILED);
      if(InpStrategy == STRATEGY_IBS && InpIBS_TrendEMA > 0)
      {
         hIBS_EMA = iMA(_Symbol, PERIOD_D1, InpIBS_TrendEMA, 0, MODE_EMA, PRICE_CLOSE);
         if(hIBS_EMA == INVALID_HANDLE) return(INIT_FAILED);
      }
   }

   if(InpStrategy == STRATEGY_LAST_HALF_HOUR)
   {
      hIM_ATR_H1 = iATR(_Symbol, PERIOD_H1, 14);
      if(hIM_ATR_H1 == INVALID_HANDLE) return(INIT_FAILED);
   }

   //--- 4b. Daily volatility envelope box
   if(InpRangeMode == MODE_DAILY_VOL)
   {
      hDailyVolATR = iATR(_Symbol, PERIOD_D1, InpDailyVolATRPeriod);
      if(hDailyVolATR == INVALID_HANDLE) return(INIT_FAILED);
   }

   //--- 4c. Chande Kroll trailing stop
   if(InpUseCKStop)
   {
      hCK_ATR = iATR(_Symbol, InpCK_TF, InpCK_P);
      if(hCK_ATR == INVALID_HANDLE) return(INIT_FAILED);
   }

   //--- 5. Account references and dashboard
   initialBalance   = AccountInfoDouble(ACCOUNT_BALANCE);
   dailyStartRef    = initialBalance;
   dailyStartEqu    = AccountInfoDouble(ACCOUNT_EQUITY);
   g_maxPeakEquity  = AccountInfoDouble(ACCOUNT_EQUITY);
   RestoreState();                                         // restart / VPS migration recovery
   PrintFormat("ACCOUNT MODE | %s | risk factor x%.2f",
               EnumToString(InpAccountMode), AccountRiskMultiplier());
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
   if(hVolATR != INVALID_HANDLE) IndicatorRelease(hVolATR);
   if(hCK_ATR != INVALID_HANDLE) IndicatorRelease(hCK_ATR);
   if(hRevRSI != INVALID_HANDLE) IndicatorRelease(hRevRSI);
   if(hATR_Fast != INVALID_HANDLE)    IndicatorRelease(hATR_Fast);
   if(hATR_H1 != INVALID_HANDLE)      IndicatorRelease(hATR_H1);
   if(hADX_Regime != INVALID_HANDLE)  IndicatorRelease(hADX_Regime);
   if(hEMA_D1_Slow != INVALID_HANDLE) IndicatorRelease(hEMA_D1_Slow);
   if(hRegimeATR_D1 != INVALID_HANDLE) IndicatorRelease(hRegimeATR_D1);
   if(hDailyVolATR != INVALID_HANDLE)  IndicatorRelease(hDailyVolATR);
   if(hGF_ATR != INVALID_HANDLE)       IndicatorRelease(hGF_ATR);
   if(hHG_ADX != INVALID_HANDLE)       IndicatorRelease(hHG_ADX);
   if(hHG_EMA_D1 != INVALID_HANDLE)    IndicatorRelease(hHG_EMA_D1);
   if(hHG_EMA != INVALID_HANDLE)       IndicatorRelease(hHG_EMA);
   if(hHG_RSI != INVALID_HANDLE)       IndicatorRelease(hHG_RSI);
   if(hD1_ATR != INVALID_HANDLE)       IndicatorRelease(hD1_ATR);
   if(hIBS_EMA != INVALID_HANDLE)      IndicatorRelease(hIBS_EMA);
   if(hIM_ATR_H1 != INVALID_HANDLE)    IndicatorRelease(hIM_ATR_H1);
   if(hExhATR_D1 != INVALID_HANDLE)    IndicatorRelease(hExhATR_D1);
   ObjectsDeleteAll(0, "NX_BOX_");
   ObjectsDeleteAll(0, "RF_VIRT_");
   ObjectsDeleteAll(0, DASH_PREFIX);

   if(InpEnableSummaryLogs)
   {
      int totalTr = cntBuy + cntSell;
      double winRate = (totalTr > 0) ? ((double)cntWins / totalTr) * 100.0 : 0.0;
      Print("=== DIAGNOSTIC REPORT: NEXUS BREAKOUT ===");
      PrintFormat("OVERALL      -> Total: %d trades | Net: %.2f $ | WinRate: %.1f%% (%d W / %d L)",
                  totalTr, pnlBuy + pnlSell, winRate, cntWins, cntLosses);
      PrintFormat("CPI filter   -> CPI pause days: %d", g_cpiPauses);
      PrintFormat("Large boxes  -> reduced to Fibonacci zone: %d bar checks", g_largeBoxCuts);
      PrintFormat("Impulse      -> candles above threshold: %d", g_volSignals);
      PrintFormat("Entries      -> signals %d | rejected: lot %d, margin %d, volume %d, stops %d, trading off %d | last state: %s",
                  g_signalsSeen, g_rejectLot, g_rejectMargin, g_rejectVolume, g_rejectStops, g_rejectTradeOff, g_engineState);
      PrintFormat("Entry mode   -> %s", InpEntryMode == ENTRY_PULLBACK_FIB ? "Fibonacci pullback" : "bar close");
      PrintFormat("Box setup    -> Box: %s, expanded by %.1f %% | bars %s | confirmation %s",
                  InpBoxSource == BOX_BODIES ? "bodies" : "wicks", InpBoxExpandPct,
                  EnumToString(BoxTFToPeriod(InpBoxTF)), EnumToString(BoxTFToPeriod(InpConfirmTF)));
      PrintFormat("Pullbacks    -> Pullbacks armed: %d | filled: %d (%.0f %%) | expired: %d",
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

   //--- chart resized: move a dashboard anchored to the right or bottom
   if(id == CHARTEVENT_CHART_CHANGE && g_dashVisible && InpDashCorner != DASH_LEFT_UPPER)
   {
      CreateDashboardUI();
      UpdateDashboardUI();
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

            /*--- Side of the closed position: an OUT sell deal closes a buy ---*/
            long outType = HistoryDealGetInteger(dealTicket, DEAL_TYPE);
            int  posSide = (outType == DEAL_TYPE_SELL) ? 1 : -1;
            if(posSide == 1) { pnlBuy  += net; cntBuy++; }
            else             { pnlSell += net; cntSell++; }

            if(net >= 0.0) cntWins++;
            else           cntLosses++;

            dailyClosedPnL += net;
            /*--- Holding time from the real entry deal of this position ---*/
            datetime exitTime = (datetime)HistoryDealGetInteger(dealTicket, DEAL_TIME);
            long     posId    = HistoryDealGetInteger(dealTicket, DEAL_POSITION_ID);
            datetime inTime   = 0;
            if(HistorySelectByPosition(posId))
            {
               for(int k = 0; k < HistoryDealsTotal(); k++)
               {
                  ulong d = HistoryDealGetTicket(k);
                  if(HistoryDealGetInteger(d, DEAL_ENTRY) == DEAL_ENTRY_IN)
                  { inTime = (datetime)HistoryDealGetInteger(d, DEAL_TIME); break; }
               }
            }
            if(inTime > 0 && exitTime >= inTime)
               totalHoldSeconds += (ulong)(exitTime - inTime);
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
      SaveState();
   }
}

//+------------------------------------------------------------------+
//| Apply the symbol preset to the preset-driven values              |
//+------------------------------------------------------------------+
void ApplySymbolPreset()
{
   //--- 1. Resolve the preset (automatic detection from the symbol name)
   ENUM_SYMBOL_PRESET preset = InpPreset;
   if(preset == PRESET_AUTO)
   {
      string name = _Symbol;
      StringToUpper(name);
      if(SymbolMatchesList(name, InpGoldSymbols))
         preset = PRESET_XAUUSD;
      else if(SymbolMatchesList(name, InpUS30Symbols))
         preset = PRESET_US30;
      else
         preset = PRESET_CUSTOM;
   }

   //--- 2. Set the values that differ between symbols
   if(preset == PRESET_XAUUSD)
   {
      g_presetName      = "XAUUSD";
      g_maxLotCap       = 2.0;
      g_adaptiveBuyER   = ADAPT_TURBULENCE_ATR;
      g_buyERMidVol     = 0.18;
      g_useBufferATR    = false;
      g_maxSpreadPoints = 65;
      g_enableGrid      = true;
   }
   else if(preset == PRESET_US30)
   {
      g_presetName      = "US30";
      g_maxLotCap       = 2.0;
      g_adaptiveBuyER   = ADAPT_OFF;
      g_buyERMidVol     = 0.20;
      g_useBufferATR    = true;
      g_maxSpreadPoints = 100000;
      g_enableGrid      = false;
   }
   else
      g_presetName = "Custom";

   /*
      Candle strategies: mean reversion uses the walk-forward validated
      values (2.0 ATR candle, 2.0 ATR stop, 2.0 reward) unless Custom
   */
   g_candleStrategy = (InpStrategy == STRATEGY_VOL_IMPULSE || InpStrategy == STRATEGY_MEAN_REVERSION);
   g_noiseStrategy  = (InpStrategy == STRATEGY_NOISE_AREA);
   g_gapStrategy    = (InpStrategy == STRATEGY_GAP_FADE);
   g_hgStrategy     = (InpStrategy == STRATEGY_TREND_PULLBACK);
   g_ibsStrategy    = (InpStrategy == STRATEGY_IBS);
   g_calStrategy    = (InpStrategy == STRATEGY_CALENDAR);
   g_imStrategy     = (InpStrategy == STRATEGY_LAST_HALF_HOUR);
   g_volDevFactor   = InpVolDevFactor;
   g_volStopATR     = InpVolSL_ATR;
   g_volRewardRatio = InpVolRR;
   g_volReverse     = InpVolReverse;
   g_candleLabel    = "IMPULSE";
   if(InpStrategy == STRATEGY_MEAN_REVERSION)
   {
      g_volReverse  = true;
      g_candleLabel = "REVERSION";
      if(preset != PRESET_CUSTOM)
      {
         g_volDevFactor   = 2.0;
         g_volStopATR     = 2.0;
         g_volRewardRatio = 2.0;
      }
      string chartName = _Symbol;
      StringToUpper(chartName);
      bool validated = SymbolMatchesList(chartName, InpUS30Symbols)
                       || StringFind(chartName, "AUDUSD") >= 0 || StringFind(chartName, "NZDUSD") >= 0;
      if(!validated)
         PrintFormat("Warning: mean reversion is validated on US30, AUDUSD and NZDUSD only (chart %s)", _Symbol);
   }

   //--- 3. Warn when the preset does not match the chart symbol
   PrintFormat("Preset: %s on %s", g_presetName, _Symbol);
}

//+------------------------------------------------------------------+
//| Set the dashboard colours from the selected theme                |
//+------------------------------------------------------------------+
void ApplyDashboardTheme()
{
   if(InpDashTheme == THEME_CLASSIC)
   {
      g_colBackground = C'8,14,20';     g_colBorder   = C'0,195,215';
      g_colAccent     = C'0,230,245';   g_colMuted    = C'145,165,180';
      g_colPositive   = C'0,230,100';   g_colNegative = C'255,75,75';
      g_colButton     = C'20,35,45';
   }
   else if(InpDashTheme == THEME_LIGHT)
   {
      g_colBackground = C'250,248,242'; g_colBorder   = C'20,20,20';
      g_colAccent     = C'20,20,20';    g_colMuted    = C'110,110,110';
      g_colPositive   = C'0,140,70';    g_colNegative = C'210,50,30';
      g_colButton     = C'225,222,215';
   }
   else if(InpDashTheme == THEME_CUSTOM)
   {
      g_colBackground = InpColBackground; g_colBorder   = InpColBorder;
      g_colAccent     = InpColAccent;     g_colMuted    = InpColMuted;
      g_colPositive   = InpColPositive;   g_colNegative = InpColNegative;
      g_colButton     = InpColButton;
   }
   //--- THEME_NEXUS keeps the default black and amber values
}

//+------------------------------------------------------------------+
//| True when the symbol contains one of the comma separated names   |
//+------------------------------------------------------------------+
bool SymbolMatchesList(string symbolUpper, string list)
{
   string names[];
   int count = StringSplit(list, ',', names);
   for(int i = 0; i < count; i++)
   {
      string item = names[i];
      StringTrimLeft(item);
      StringTrimRight(item);
      StringToUpper(item);
      if(StringLen(item) > 0 && StringFind(symbolUpper, item) >= 0) return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Broker time minus reference time, in hours                       |
//+------------------------------------------------------------------+
int ReferenceShiftHours()
{
   if(InpTimeReference == TIME_SERVER) return 0;
   int referenceOffset = IsEuropeanSummerTime(TimeCurrent()) ? 3 : 2;
   return GetGMTOffset() - referenceOffset;
}

//+------------------------------------------------------------------+
//| Current time expressed in the reference time zone                |
//+------------------------------------------------------------------+
datetime ReferenceTime()
{
   return TimeCurrent() - ReferenceShiftHours() * 3600;
}

//+------------------------------------------------------------------+
//| High impact US event from the MT5 calendar near the current time |
//+------------------------------------------------------------------+
bool CalendarEventWindow(string keyword, int minutesBefore, int minutesAfter, bool &available)
{
   available = false;
   if(!InpUseLiveCalendar || MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_OPTIMIZATION)) return false;

   //--- 1. Read US events of the surrounding hours
   datetime now = TimeTradeServer();
   MqlCalendarValue values[];
   ResetLastError();
   int count = CalendarValueHistory(values, now - 86400, now + 86400, "US", "USD");
   if(count < 0) return false;
   available = true;

   //--- 2. Keep high impact events whose name contains the keyword
   for(int i = 0; i < count; i++)
   {
      MqlCalendarEvent ev;
      if(!CalendarEventById(values[i].event_id, ev)) continue;
      if(ev.importance != CALENDAR_IMPORTANCE_HIGH) continue;
      string code = ev.event_code;                                // language independent
      string key  = keyword;
      StringToLower(code);
      StringToLower(key);
      StringReplace(key, " ", "-");
      if(StringFind(ev.name, keyword) < 0 && StringFind(code, key) < 0) continue;

      //--- 3. Inside the window around the release
      if(now >= values[i].time - minutesBefore * 60 && now <= values[i].time + minutesAfter * 60)
         return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| True when the price is inside the broker freeze zone of SL / TP  |
//+------------------------------------------------------------------+
bool IsInsideFreezeLevel(ulong ticket)
{
   if(!PositionSelectByTicket(ticket)) return true;
   double freeze = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL) * _Point;
   if(freeze <= 0.0) return false;

   //--- distance from the closing price to the current stop and target
   bool   isBuy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
   double price = isBuy ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double sl    = PositionGetDouble(POSITION_SL);
   double tp    = PositionGetDouble(POSITION_TP);
   if(sl > 0.0 && MathAbs(price - sl) <= freeze) return true;
   if(tp > 0.0 && MathAbs(price - tp) <= freeze) return true;
   return false;
}

//+------------------------------------------------------------------+
//| Modify SL / TP only when valid and different from current values |
//+------------------------------------------------------------------+
bool SafeModify(ulong ticket, double sl, double tp)
{
   if(!PositionSelectByTicket(ticket)) return false;

   //--- 1. Skip when nothing changes
   sl = (sl > 0.0) ? NormalizeDouble(sl, _Digits) : 0.0;
   tp = (tp > 0.0) ? NormalizeDouble(tp, _Digits) : 0.0;
   double curSL = PositionGetDouble(POSITION_SL);
   double curTP = PositionGetDouble(POSITION_TP);
   if(MathAbs(sl - curSL) < _Point / 2.0 && MathAbs(tp - curTP) < _Point / 2.0) return true;

   //--- 2. Respect the minimum stop distance and the freeze zone
   bool   isBuy   = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
   double price   = isBuy ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double minDist = MathMax(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL),
                            SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL)) * _Point;
   if(sl > 0.0 && (isBuy ? (price - sl) : (sl - price)) <= minDist) return false;
   if(tp > 0.0 && (isBuy ? (tp - price) : (price - tp)) <= minDist) return false;
   if(IsInsideFreezeLevel(ticket)) return false;

   //--- 3. Send the modification
   return trade.PositionModify(ticket, sl, tp);
}

//+------------------------------------------------------------------+
//| Close a position unless the broker freeze zone forbids it        |
//+------------------------------------------------------------------+
bool SafeClose(ulong ticket)
{
   if(IsInsideFreezeLevel(ticket)) return false;   // SL / TP about to be hit: let the broker close it
   return trade.PositionClose(ticket);
}

//+------------------------------------------------------------------+
//| Partial close unless the broker freeze zone forbids it           |
//+------------------------------------------------------------------+
bool SafeClosePartial(ulong ticket, double volume)
{
   if(IsInsideFreezeLevel(ticket)) return false;
   return trade.PositionClosePartial(ticket, volume);
}

//+------------------------------------------------------------------+
//| Nth Sunday of a month (n = -1 for the last Sunday)               |
//+------------------------------------------------------------------+
int SundayOfMonth(int year, int month, int n)
{
   MqlDateTime first;
   ZeroMemory(first);
   first.year = year; first.mon = month; first.day = 1;
   datetime t = StructToTime(first);
   TimeToStruct(t, first);
   int firstSunday = 1 + (7 - first.day_of_week) % 7;
   if(n > 0) return firstSunday + 7 * (n - 1);

   //--- last Sunday: step forward while still in the month
   int day = firstSunday;
   int daysInMonth = (month == 2) ? ((year % 4 == 0) ? 29 : 28) : ((month == 4 || month == 6 || month == 9 || month == 11) ? 30 : 31);
   while(day + 7 <= daysInMonth) day += 7;
   return day;
}

//+------------------------------------------------------------------+
//| True during European summer time (last Sunday Mar - Oct)         |
//+------------------------------------------------------------------+
bool IsEuropeanSummerTime(datetime t)
{
   MqlDateTime dt;
   TimeToStruct(t, dt);
   if(dt.mon < 3 || dt.mon > 10) return false;
   if(dt.mon > 3 && dt.mon < 10)  return true;
   int change = SundayOfMonth(dt.year, dt.mon, -1);
   return (dt.mon == 3) ? (dt.day >= change) : (dt.day < change);
}

//+------------------------------------------------------------------+
//| True during US daylight time (2nd Sunday Mar - 1st Sunday Nov)   |
//+------------------------------------------------------------------+
bool IsUSDaylightTime(datetime t)
{
   MqlDateTime dt;
   TimeToStruct(t, dt);
   if(dt.mon < 3 || dt.mon > 11) return false;
   if(dt.mon > 3 && dt.mon < 11)  return true;
   if(dt.mon == 3)  return dt.day >= SundayOfMonth(dt.year, 3, 2);
   return dt.day < SundayOfMonth(dt.year, 11, 1);
}

//+------------------------------------------------------------------+
//| Server time minus New York time, in hours                        |
//+------------------------------------------------------------------+
int ServerMinusNewYork()
{
   if(InpNewsServerMinusET >= 0) return InpNewsServerMinusET;
   int newYorkOffset = IsUSDaylightTime(TimeCurrent()) ? -4 : -5;
   return GetGMTOffset() - newYorkOffset;
}

//+------------------------------------------------------------------+
//| Check that an order can be sent (mode, volume, stops, margin)   |
//+------------------------------------------------------------------+
bool IsOrderFeasible(ENUM_ORDER_TYPE type, double lots, double price, double sl, double tp)
{
   //--- 1. Trading allowed on the account and the symbol
   if(!MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_TRADE_ALLOWED)) { g_rejectTradeOff++; return false; }
   long mode = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE);
   if(mode == SYMBOL_TRADE_MODE_DISABLED || mode == SYMBOL_TRADE_MODE_CLOSEONLY) { g_rejectTradeOff++; return false; }
   if(type == ORDER_TYPE_BUY  && mode == SYMBOL_TRADE_MODE_SHORTONLY) return false;
   if(type == ORDER_TYPE_SELL && mode == SYMBOL_TRADE_MODE_LONGONLY)  return false;

   //--- 2. Volume within the broker limits and on the volume step
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double step   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(lots < minLot - 1e-8 || lots > maxLot + 1e-8) { g_rejectVolume++; return false; }
   if(step > 0.0 && MathAbs(lots / step - MathRound(lots / step)) > 1e-6) { g_rejectVolume++; return false; }

   //--- 3. Stop loss and take profit beyond the minimum stops level
   double minStop = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   if(minStop > 0.0)
   {
      if(sl > 0.0 && MathAbs(price - sl) < minStop) { g_rejectStops++; return false; }
      if(tp > 0.0 && MathAbs(price - tp) < minStop) { g_rejectStops++; return false; }
   }

   //--- 4. Enough free margin
   double margin = 0.0;
   if(!OrderCalcMargin(type, _Symbol, lots, price, margin)) { g_rejectMargin++; return false; }
   if(margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
   {
      g_rejectMargin++;
      PrintFormat("ORDER | not enough free margin: %.2f required, %.2f available", margin, AccountInfoDouble(ACCOUNT_MARGIN_FREE));
      return false;
   }
   return true;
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
      return IsEuropeanSummerTime(TimeCurrent()) ? InpGMT_OFFSET_Summer : InpGMT_OFFSET_Winter;
   }
}

//+------------------------------------------------------------------+
//| True during the year-end holiday pause                           |
//+------------------------------------------------------------------+
bool IsYearEndHoliday()
{
   MqlDateTime dt;
   TimeToStruct(ReferenceTime(), dt);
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

   //--- 1. Live: MT5 economic calendar
   bool available = false;
   bool inWindow  = CalendarEventWindow("Nonfarm Payrolls", InpNFP_MinutesBefore, InpNFP_MinutesAfter, available);
   if(available) return inWindow;

   //--- 2. Tester or no calendar: first Friday of the month, 8:30 New York
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   if(dt.day > 7 || dt.day_of_week != 5) return false;
   
   int nfpHour = 8 + ServerMinusNewYork();

   datetime currentTime = TimeCurrent();
   datetime startOfDay = currentTime - (dt.hour * 3600 + dt.min * 60 + dt.sec);
   datetime nfpTime = startOfDay + nfpHour * 3600 + 30 * 60;
   
   return (currentTime >= nfpTime - (InpNFP_MinutesBefore * 60) && currentTime <= nfpTime + (InpNFP_MinutesAfter * 60));
}

//+------------------------------------------------------------------+
//| US CPI release dates (source: BLS)                               |
//| Update every year. Release at 8:30 New York time.                |
//+------------------------------------------------------------------+
int g_cpiDates[] =
{
   20170118,20170215,20170315,20170414,20170512,20170614,20170714,20170811,20170914,20171013,20171115,20171213,
   20180112,20180214,20180313,20180411,20180510,20180612,20180712,20180810,20180913,20181011,20181114,20181212,
   20190111,20190213,20190312,20190410,20190510,20190612,20190711,20190813,20190912,20191010,20191113,20191211,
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
//| FOMC decision / press conference days (MT5 calendar export)      |
//| Live trading also reads the MT5 calendar                         |
//+------------------------------------------------------------------+
int g_fomcDates[] =
{
   20170315,20170614,20170920,20171213,
   20180321,20180613,20180926,20181219,
   20190130,20190320,20190501,20190619,20190731,20190918,20191030,20191211,
   20200129,20200303,20200316,20200429,20200610,20200729,20200916,20201105,20201216,
   20210127,20210317,20210428,20210616,20210728,20210922,20211103,20211215,
   20220126,20220316,20220504,20220615,20220727,20220921,20221102,20221214,
   20230201,20230322,20230503,20230614,20230726,20230920,20231101,20231213,
   20240131,20240320,20240501,20240612,20240731,20240918,20241107,20241218,
   20250129,20250319,20250507,20250618,20250730,20250917,20251029,20251210,
   20260128,20260318,20260429,20260617,20260729,20260916,20261028,20261209
};

//+------------------------------------------------------------------+
//| Next CPI / NFP release shown on the dashboard                    |
//+------------------------------------------------------------------+
string NextNewsText()
{
   //--- 1. Refresh at most once per minute
   static datetime lastCheck = 0;
   static string   cached    = "--";
   datetime now = TimeCurrent();
   if(now - lastCheck < 60) return cached;
   lastCheck = now;

   if(!InpEnableCPI_Filter && !InpEnableNFP_Filter) { cached = "News filters off"; return cached; }

   string   bestName = "";
   datetime bestTime = 0;

   //--- 2. Live: next high impact event from the MT5 calendar
   if(InpUseLiveCalendar && !MQLInfoInteger(MQL_TESTER))
   {
      MqlCalendarValue values[];
      int count = CalendarValueHistory(values, now, now + 40 * 86400, "US", "USD");
      for(int i = 0; i < count; i++)
      {
         MqlCalendarEvent ev;
         if(!CalendarEventById(values[i].event_id, ev) || ev.importance != CALENDAR_IMPORTANCE_HIGH) continue;
         string name = "";
         if(InpEnableCPI_Filter && StringFind(ev.name, "CPI") >= 0)              name = "CPI";
         if(InpEnableNFP_Filter && StringFind(ev.name, "Nonfarm Payrolls") >= 0) name = "NFP";
         if(name == "" || values[i].time < now) continue;
         if(bestTime == 0 || values[i].time < bestTime) { bestTime = values[i].time; bestName = name; }
      }
   }

   //--- 3. Tester or no calendar: built-in dates at 8:30 New York
   if(bestTime == 0)
   {
      MqlDateTime dt;
      TimeToStruct(now, dt);
      datetime today = now - (dt.hour * 3600 + dt.min * 60 + dt.sec);
      int releaseSec = (8 + ServerMinusNewYork()) * 3600 + 30 * 60;

      if(InpEnableCPI_Filter)
         for(int i = 0; i < ArraySize(g_cpiDates); i++)
         {
            int d = g_cpiDates[i];
            MqlDateTime cd;
            ZeroMemory(cd);
            cd.year = d / 10000; cd.mon = (d / 100) % 100; cd.day = d % 100;
            datetime t = StructToTime(cd) + releaseSec;
            if(t >= now) { bestTime = t; bestName = "CPI"; break; }
         }

      if(InpEnableNFP_Filter)
         for(int m = 0; m < 2; m++)
         {
            int year = dt.year, mon = dt.mon + m;
            if(mon > 12) { mon -= 12; year++; }
            MqlDateTime nd;
            ZeroMemory(nd);
            nd.year = year; nd.mon = mon; nd.day = SundayOfMonth(year, mon, 1) + 5;   // first Friday
            if(nd.day > 7) nd.day -= 7;
            datetime t = StructToTime(nd) + releaseSec;
            if(t >= now && (bestTime == 0 || t < bestTime)) { bestTime = t; bestName = "NFP"; break; }
         }
   }

   //--- 4. Format "NFP, 2026.12.04 15:30"
   cached = (bestTime == 0) ? "None scheduled" : bestName + ", " + TimeToString(bestTime, TIME_DATE|TIME_MINUTES);
   return cached;
}

//+------------------------------------------------------------------+
//| True inside the US CPI window                                    |
//+------------------------------------------------------------------+
bool IsCPIWindow()
{
   if(!InpEnableCPI_Filter) return false;

   //--- 1. Live: MT5 economic calendar
   bool available = false;
   bool inWindow  = CalendarEventWindow("CPI", InpCPI_MinutesBefore, InpCPI_MinutesAfter, available);
   if(available) return inWindow;

   //--- 2. Tester or no calendar: built-in BLS dates, 8:30 New York
   MqlDateTime dt;
   datetime now = TimeCurrent();
   TimeToStruct(now, dt);
   int key = dt.year * 10000 + dt.mon * 100 + dt.day;
   bool found = false;
   for(int i = 0; i < ArraySize(g_cpiDates); i++)
      if(g_cpiDates[i] == key) { found = true; break; }
   if(!found) return false;

   datetime dayStart = now - (dt.hour * 3600 + dt.min * 60 + dt.sec);
   datetime cpiTime  = dayStart + (8 + ServerMinusNewYork()) * 3600 + 30 * 60;
   bool inWin = (now >= cpiTime - InpCPI_MinutesBefore * 60 && now <= cpiTime + InpCPI_MinutesAfter * 60);
   if(inWin && g_lastCPIDay != dayStart) { g_lastCPIDay = dayStart; g_cpiPauses++; }
   return inWin;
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
         SafeClose(posInfo.Ticket());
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
   //--- 1-2. Account drawdown limits (shared with the candle strategies)
   if(!CheckAccountDrawdown()) return false;

   //--- 3. New box: reset the trade quota (keeps today's trades after a restart)
   if(MathAbs(box.high - tradedBoxHigh) > _Point || MathAbs(box.low - tradedBoxLow) > _Point)
   {
      tradedBoxHigh   = box.high;
      tradedBoxLow    = box.low;
      tradesOnCurrBox = g_restoredBoxTrades;
      g_boxLastSide   = g_restoredBoxSide;
      g_boxReverseUsed = (g_restoredBoxTrades > InpMaxTradesPerBox);
      g_restoredBoxTrades = 0;
      g_restoredBoxSide   = 0;
   }

   //--- 4. Box quota already used (a reverse breakout may still be allowed)
   if(tradesOnCurrBox >= InpMaxTradesPerBox)
   {
      if(InpAllowReverseBreakout && !g_boxReverseUsed && g_boxLastSide != 0)
      {
         g_engineState = (g_boxLastSide == 1) ? "REVERSE ONLY (SELL)" : "REVERSE ONLY (BUY)";
         return true;
      }
      g_engineState = "LOCKED (Box Quota Used)";
      return false;
   }
   return true;
}

//+------------------------------------------------------------------+
//| Max DD from peak and daily DD limits, saved across restarts      |
//+------------------------------------------------------------------+
bool CheckAccountDrawdown()
{
   //--- 0. Challenge profit target: close everything and stop trading
   if(ChallengeTargetReached())
   {
      if(!g_targetReached)
      {
         g_targetReached = true;
         PrintFormat("CHALLENGE | target %.1f %% reached (equity %.2f): positions closed, no new trade",
                     InpChallengeTargetPct, AccountInfoDouble(ACCOUNT_EQUITY));
      }
      g_engineState = "STOPPED (Challenge target reached)";
      CloseAllPositions();
      return false;
   }

   //--- 1. Max drawdown from equity peak: stop the EA
   double curEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   if(curEquity > g_maxPeakEquity) { g_maxPeakEquity = curEquity; SaveState(); }

   if(InpTargetMaxDDPercent > 0.0 && g_maxPeakEquity > 0)
   {
      double totalDD = ((g_maxPeakEquity - curEquity) / g_maxPeakEquity) * 100.0;
      if(totalDD >= InpTargetMaxDDPercent)
      {
         globalStopHit = true;
         SaveState();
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

   //--- Friday and end-of-day closes use the reference time, swap uses server time
   MqlDateTime dt, server;
   TimeToStruct(ReferenceTime(), dt);
   TimeToStruct(TimeCurrent(), server);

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

   if(InpSwapProtection && server.hour == InpSwapCloseHour && server.min >= InpSwapCloseMinute)
   {
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         if(posInfo.SelectByIndex(i) && posInfo.Magic() == InpMagicNumber && posInfo.Symbol() == _Symbol)
         {
            if(posInfo.Swap() < 0.0) SafeClose(posInfo.Ticket());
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
         SafeModify(posInfo.Ticket(), NormalizeDouble(newSL, _Digits), posInfo.TakeProfit());
      }
   }
}

//+------------------------------------------------------------------+
//| Stop applied to the whole basket when a pyramid level is added   |
//| Default: initial stop of L1. With InpGridLockBE: L1 break-even   |
//+------------------------------------------------------------------+
double GridBasketStop(int side, double atr)
{
   if(!InpGridLockBE || primarySLDist <= 0.0) return primarySLPrice;

   /*--- L1 entry price rebuilt from its initial stop and stop distance ---*/
   double l1Open   = primarySLPrice + side * primarySLDist;
   double spread   = SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double beOffset = MathMax(atr * InpBE_ATR_Mult, spread * 1.5);
   return l1Open + side * beOffset;
}

//+------------------------------------------------------------------+
//| Add grid levels to the basket                                    |
//| New level fires at +1 initial risk from the previous level       |
//| Basket stop chosen by GridBasketStop()                           |
//+------------------------------------------------------------------+
void CheckAdaptiveGridScaling()
{
   if(!g_enableGrid || InpMaxGridLevels <= 1) return;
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
         
         double basketSL = GridBasketStop(1, currentATR);
         if(IsOrderFeasible(ORDER_TYPE_BUY, lots, ask, basketSL, tp) &&
            trade.Buy(lots, _Symbol, ask, NormalizeDouble(basketSL, _Digits), NormalizeDouble(tp, _Digits), InpTradeComment + "_Pyr"))
         {
            currentGridLevel++;
            lastLevelEntryPrice = ask;
            MoveAllPositionsSL(basketSL);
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
         
         double basketSL = GridBasketStop(-1, currentATR);
         if(IsOrderFeasible(ORDER_TYPE_SELL, lots, bid, basketSL, tp) &&
            trade.Sell(lots, _Symbol, bid, NormalizeDouble(basketSL, _Digits), NormalizeDouble(tp, _Digits), InpTradeComment + "_Pyr"))
         {
            currentGridLevel++;
            lastLevelEntryPrice = bid;
            MoveAllPositionsSL(basketSL);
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
   double maxLot  = MathMin(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX), g_maxLotCap);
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
//| Challenge or Challenge dynamic mode in use                       |
//| (both stop at the profit target)                                 |
//+------------------------------------------------------------------+
bool IsChallengeMode()
{
   return (InpAccountMode == ACCOUNT_CHALLENGE || InpAccountMode == ACCOUNT_CHALLENGE_DYNAMIC);
}

//+------------------------------------------------------------------+
//| Closed profit of the challenge in % of its start balance         |
//| (balance, not equity, so open trades do not flip the boost)      |
//+------------------------------------------------------------------+
double ChallengeProfitPct()
{
   /*
      Start balance: the input when set, otherwise the balance saved
      at the first start (kept across restarts by SaveState)
   */
   double startBal = (InpChallengeStartBal > 0.0) ? InpChallengeStartBal : initialBalance;
   if(startBal <= 0.0) return 0.0;
   return (AccountInfoDouble(ACCOUNT_BALANCE) / startBal - 1.0) * 100.0;
}

//+------------------------------------------------------------------+
//| Risk factor of the account mode                                  |
//| (Standard = 1, the other modes use their own factor)             |
//+------------------------------------------------------------------+
double AccountRiskMultiplier()
{
   if(InpAccountMode == ACCOUNT_CHALLENGE && InpChallengeRiskMult > 0.0) return InpChallengeRiskMult;
   if(InpAccountMode == ACCOUNT_RISKY     && InpRiskyRiskMult     > 0.0) return InpRiskyRiskMult;

   if(InpAccountMode == ACCOUNT_CHALLENGE_DYNAMIC)
   {
      /*
         Boost with hysteresis: on at InpBoostAtPct of profit,
         off again only when profit falls under InpBoostOffPct
      */
      double profitPct = ChallengeProfitPct();
      bool   wasActive = g_boostActive;
      if(InpBoostAtPct > 0.0 && profitPct >= InpBoostAtPct) g_boostActive = true;
      if(profitPct < InpBoostOffPct)                         g_boostActive = false;
      if(g_boostActive != wasActive)
         PrintFormat("CHALLENGE | profit %.2f %% : risk %s (x%.2f)", profitPct,
                     g_boostActive ? "boosted" : "back to normal",
                     g_boostActive ? InpBoostRiskMult : InpChallengeRiskMult);

      double mult = (g_boostActive && InpBoostRiskMult > 0.0) ? InpBoostRiskMult
                  : ((InpChallengeRiskMult > 0.0) ? InpChallengeRiskMult : 1.0);

      /*
         Below the start balance: risk shrinks with the room left before
         the max loss limit (full room = full factor, never under the floor)
      */
      if(InpDDScaleRisk && profitPct < 0.0 && InpChallengeMaxLossPct > 0.0)
      {
         double room = 1.0 + profitPct / InpChallengeMaxLossPct;   // 1 at start, 0 at the limit
         mult = MathMax(InpDDScaleMinMult, mult * MathMax(0.0, room));
      }
      return mult;
   }
   return 1.0;
}

//+------------------------------------------------------------------+
//| Challenge modes: account equity reached the profit target        |
//| (measured on the whole account, so every chart stops together)   |
//+------------------------------------------------------------------+
bool ChallengeTargetReached()
{
   if(!IsChallengeMode() || InpChallengeTargetPct <= 0.0) return false;

   double startBal = (InpChallengeStartBal > 0.0) ? InpChallengeStartBal : initialBalance;
   if(startBal <= 0.0) return false;
   return (AccountInfoDouble(ACCOUNT_EQUITY) >= startBal * (1.0 + InpChallengeTargetPct / 100.0));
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
   double riskMoney  = baseCapital * (InpRiskPercent / 100.0) * AccountRiskMultiplier();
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
   if(g_adaptiveBuyER == ADAPT_OFF) return InpBuy_ER_HighVol;
   if(g_adaptiveBuyER == ADAPT_TURBULENCE_ATR) return (currentATR >= InpHighVolATR_Thresh) ? InpBuy_ER_HighVol : g_buyERMidVol;
   if(g_adaptiveBuyER == ADAPT_BOX_REGIME) return (boxSizeATR <= 4.5) ? g_buyERMidVol : InpBuy_ER_HighVol;
   return InpBuy_ER_HighVol;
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

   ENUM_TIMEFRAMES tf = BoxTFToPeriod(InpBoxTF);
   int    ps      = PeriodSeconds(tf);
   datetime now   = TimeCurrent();
   int bars       = iBars(_Symbol, tf);
   int limit      = MathMin(bars - 1, (86400 / ps) * 5);        // up to 5 days back (weekends)
   datetime refDay = 0;
   int shift      = ReferenceShiftHours() * 3600;               // broker time minus reference time

   for(int i = 1; i <= limit; i++)
   {
      datetime t = iTime(_Symbol, tf, i);
      if(t <= 0) break;
      MqlDateTime dt;
      TimeToStruct(t - shift, dt);                              // bar time in the reference zone
      datetime day = (t - shift) - (dt.hour * 3600 + dt.min * 60 + dt.sec);

      if(refDay != 0 && day < refDay) break;                    // reference session fully read

      datetime sessionStart = day + startH * 3600 + shift;      // back to broker time
      datetime sessionEnd   = day + endH * 3600 + shift;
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

   if(InpBoxExpandPct != 0.0)                                   // margin as % of height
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
   int count = MathMin(avail - 2, InpPriceChannelPeriod);
   if(count < 5) return box;
   
   /*
      Channel built on the bars BEFORE the signal bar (shift 2 and older):
      the signal bar (shift 1) must be able to close outside the channel
   */
   int idxHigh = iHighest(_Symbol, InpPriceChannelTF, MODE_HIGH, count, 2);
   int idxLow  = iLowest(_Symbol, InpPriceChannelTF, MODE_LOW, count, 2);
   
   if(idxHigh != -1 && idxLow != -1)
   {
      box.high = iHigh(_Symbol, InpPriceChannelTF, idxHigh);
      box.low  = iLow(_Symbol, InpPriceChannelTF, idxLow);
      box.valid = true;
   }
   return box;
}

//+------------------------------------------------------------------+
//| Build the daily volatility envelope box                          |
//| (today's D1 open +/- InpDailyVolMult x previous ATR D1)          |
//+------------------------------------------------------------------+
BreakoutBox GetDailyVolBox()
{
   BreakoutBox box = {0, 0, false, "DAILY_VOL", 0};
   if(hDailyVolATR == INVALID_HANDLE) return box;

   /*
      ATR of the last closed daily bar, so the band is fixed for the
      whole day and the box quota works once per day
   */
   double atrD1[];
   ArraySetAsSeries(atrD1, true);
   if(CopyBuffer(hDailyVolATR, 0, 1, 1, atrD1) < 1 || atrD1[0] <= 0.0) return box;

   double openD1 = iOpen(_Symbol, PERIOD_D1, 0);
   if(openD1 <= 0.0) return box;

   box.high    = openD1 + InpDailyVolMult * atrD1[0];
   box.low     = openD1 - InpDailyVolMult * atrD1[0];
   box.endTime = 0;                                 // no session rectangle to draw
   box.valid   = true;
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

   /*--- Minute-precise opening range: [start hour:minute, + InpORBMinutes) ---*/
   if(InpORBMinutes > 0)
   {
      datetime dayStart = TimeCurrent() - (dtNow.hour * 3600 + dtNow.min * 60 + dtNow.sec);
      datetime orbStart = dayStart + startH * 3600 + InpORBStartMin * 60;
      datetime orbEnd   = orbStart + InpORBMinutes * 60;
      if(TimeCurrent() < orbEnd) return box;

      int first = iBarShift(_Symbol, PERIOD_M1, orbStart, false);
      int last  = iBarShift(_Symbol, PERIOD_M1, orbEnd - 1, false);
      if(first < 0 || last < 0) return box;
      for(int i = first; i >= last && i >= 0; i--)
      {
         datetime t = iTime(_Symbol, PERIOD_M1, i);
         if(t < orbStart || t >= orbEnd) continue;
         double h = iHigh(_Symbol, PERIOD_M1, i);
         double l = iLow(_Symbol, PERIOD_M1, i);
         if(h > box.high) box.high = h;
         if(l < box.low)  box.low  = l;
         box.valid = true;
      }
      box.endTime = orbEnd;
      return box;
   }
   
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
      case MODE_DAILY_VOL:    return GetDailyVolBox();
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
//| Chande Kroll stop lines on the chosen timeframe                  |
//| Returns false when the ATR or the price history is not ready     |
//+------------------------------------------------------------------+
bool GetChandeKrollStops(double &longStop, double &shortStop)
{
   /*
      First stops on each closed bar i (1..q):
        long  = highest high (p) - x * ATR(p)
        short = lowest low  (p) + x * ATR(p)
      Final lines: lowest long first stop and highest short first stop over q bars
   */
   double atr[];
   ArraySetAsSeries(atr, true);
   if(CopyBuffer(hCK_ATR, 0, 1, InpCK_Q, atr) < InpCK_Q) return false;

   longStop  = DBL_MAX;
   shortStop = -DBL_MAX;
   for(int i = 1; i <= InpCK_Q; i++)
   {
      int idxH = iHighest(_Symbol, InpCK_TF, MODE_HIGH, InpCK_P, i);
      int idxL = iLowest(_Symbol, InpCK_TF, MODE_LOW, InpCK_P, i);
      if(idxH < 0 || idxL < 0) return false;
      double firstLong  = iHigh(_Symbol, InpCK_TF, idxH) - InpCK_X * atr[i - 1];
      double firstShort = iLow(_Symbol, InpCK_TF, idxL)  + InpCK_X * atr[i - 1];
      longStop  = MathMin(longStop, firstLong);
      shortStop = MathMax(shortStop, firstShort);
   }
   return (longStop < DBL_MAX && shortStop > -DBL_MAX);
}

//+------------------------------------------------------------------+
//| Reversion RSI filter: the RSI must show the same excess           |
//| (buy after a selloff only if RSI is low, sell only if it is high) |
//+------------------------------------------------------------------+
bool ReversionRSIConfirms(int side)
{
   if(!InpRevUseRSI || hRevRSI == INVALID_HANDLE) return true;
   double rsi[];
   ArraySetAsSeries(rsi, true);
   if(CopyBuffer(hRevRSI, 0, 1, 1, rsi) <= 0) return false;
   if(side == 1)  return (rsi[0] <= InpRevRSI_Level);
   if(side == -1) return (rsi[0] >= 100.0 - InpRevRSI_Level);
   return false;
}

//+------------------------------------------------------------------+
//| Break-even, trailing stop, Chande Kroll and partial exits         |
//| (run once per minute on the positions of this magic)              |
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
   double ckLong = 0.0, ckShort = 0.0;
   bool   ckOk   = (InpUseCKStop && GetChandeKrollStops(ckLong, ckShort));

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
                        SafeClosePartial(posInfo.Ticket(), closeVol);
                }
            }

            if(InpUseMagicTrailSL)
            {
               double mSL = NormalizeDouble(bid - mTrailDist, _Digits);
               if(mSL > sl + (_Point * 10)) SafeModify(posInfo.Ticket(), mSL, tp);
            }
            else
            {
               if(InpUseTrailingTP && bid > openP + tTPTrigger)
               {
                  double newTP = NormalizeDouble(bid + tTPDist, _Digits);
                  if(newTP > bid + spreadDist && (tp == 0.0 || newTP < tp))
                     SafeModify(posInfo.Ticket(), sl, newTP);
               }
               if(InpUseTrailingBE && sl < openP && bid >= openP + initialRisk)
               {
                  double targetBE = NormalizeDouble(openP + beOffset, _Digits);
                  if(bid > targetBE + spreadDist) SafeModify(posInfo.Ticket(), targetBE, tp);
               }
               else if(InpUseCKStop)
               {
                  /*
                     Chande Kroll: follow the long stop line once the trade
                     reached the start profit, never move the stop back
                  */
                  if(ckOk && bid >= openP + initialRisk * InpCK_StartR)
                  {
                     double newSL = NormalizeDouble(ckLong, _Digits);
                     if(newSL > sl + trailStep && newSL < bid - spreadDist) SafeModify(posInfo.Ticket(), newSL, tp);
                  }
               }
               else if(InpUseTrailingStop && bid >= openP + (initialRisk * 1.5))
               {
                  double newSL = NormalizeDouble(bid - atr[0] * InpTrailATR_Mult, _Digits);
                  if(newSL > sl + trailStep) SafeModify(posInfo.Ticket(), newSL, tp);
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
                        SafeClosePartial(posInfo.Ticket(), closeVol);
                }
            }

            if(InpUseMagicTrailSL)
            {
               double mSL = NormalizeDouble(ask + mTrailDist, _Digits);
               if(sl == 0.0 || mSL < sl - (_Point * 10)) SafeModify(posInfo.Ticket(), mSL, tp);
            }
            else
            {
               if(InpUseTrailingTP && ask < openP - tTPTrigger)
               {
                  double newTP = NormalizeDouble(ask - tTPDist, _Digits);
                  if(newTP < ask - spreadDist && (tp == 0.0 || newTP > tp))
                     SafeModify(posInfo.Ticket(), sl, newTP);
               }
               if(InpUseTrailingBE && sl > openP && ask <= openP - initialRisk)
               {
                  double targetBE = NormalizeDouble(openP - beOffset, _Digits);
                  if(ask < targetBE - spreadDist) SafeModify(posInfo.Ticket(), targetBE, tp);
               }
               else if(InpUseCKStop)
               {
                  // Chande Kroll short stop line, same rules mirrored
                  if(ckOk && ask <= openP - initialRisk * InpCK_StartR)
                  {
                     double newSL = NormalizeDouble(ckShort, _Digits);
                     if((sl == 0.0 || newSL < sl - trailStep) && newSL > ask + spreadDist) SafeModify(posInfo.Ticket(), newSL, tp);
                  }
               }
               else if(InpUseTrailingStop && ask <= openP - (initialRisk * 1.5))
               {
                  double newSL = NormalizeDouble(ask + atr[0] * InpTrailATR_Mult, _Digits);
                  if(sl == 0.0 || newSL < sl - trailStep) SafeModify(posInfo.Ticket(), newSL, tp);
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
      if(InpUseTrailingBE || InpUseTrailingStop || InpUseTrailingTP || InpUseMagicTrailSL || InpUseFiboTP || InpUseCKStop)
         ManageOpenPositions();
      if(g_enableGrid)
         CheckAdaptiveGridScaling();
      if(InpMaxBarsNoBE > 0)
         CheckTimeBarrier();
   }

   //--- 4. Dashboard refresh
   if(g_dashVisible && TimeCurrent() != lastDashUpdate)
   {
      lastDashUpdate = TimeCurrent();
      UpdateDashboardUI();
   }

   /*
      History gate: no new entry until every indicator has its full
      history (VPS migration, fresh chart, data still downloading)
   */
   if(!g_historyReady)
   {
      g_historyReady = IndicatorsReady();
      if(!g_historyReady)
      {
         g_engineState = "WAIT (Loading history)";
         if(!g_historyLogged) { Print("Waiting for full indicator history before trading"); g_historyLogged = true; }
         return;
      }
      Print("Indicator history ready: trading enabled");
   }

   if(InpEntryMode == ENTRY_PULLBACK_FIB && g_pbActive)
      CheckPullbackTrigger();                                   // every tick

   //--- 4b. Volatility impulse strategy has its own bar clock and entry
   if(g_noiseStrategy)  { RunNoiseArea(); return; }
   if(g_gapStrategy)    { RunGapFade(); return; }
   if(g_hgStrategy)     { RunTrendPullback(); return; }
   if(g_ibsStrategy)    { RunIBS(); return; }
   if(g_calStrategy)    { RunCalendar(); return; }
   if(g_imStrategy)     { RunLastHalfHour(); return; }
   if(g_candleStrategy) { RunVolatilityImpulse(); return; }

   //--- 5. Continue only on a new signal bar
   datetime currentBar = iTime(_Symbol, InpRF_TF, 0);
   if(currentBar == lastBarTime) return;
   lastBarTime = currentBar;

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

   if(IsSkippedNewsDay())
   {
      g_engineState = "PAUSED (CPI / FOMC day)";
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
      g_engineState = StringFormat("ACTIVE (L%d/%d Open)", currentGridLevel, g_enableGrid ? InpMaxGridLevels : 1);
      return;
   }

   //--- 7b. Market regime: skip quiet markets
   if(!IsVolatileRegime())
   {
      g_engineState = StringFormat("SLEEP (Quiet regime %.2f)", g_regimeRatio);
      return;
   }

   //--- 7c. Exhaustion: skip the day after an oversized daily range
   if(IsExhaustedDay())
   {
      g_engineState = "SLEEP (Exhaustion: large previous day)";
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

   /*--- Donchian volatility filter: reuse the persistent fast ATR handle.
         Both ATRs are read on the channel timeframe so the comparison stays
         consistent when InpRF_TF differs from InpPriceChannelTF. ---*/
   if(InpRangeMode == MODE_DONCHIAN && InpVolatilityFilterMult > 0.0)
   {
      double fastAtrBuf[];
      ArraySetAsSeries(fastAtrBuf, true);
      double slowATR = currentATR;
      if(InpPriceChannelTF != InpRF_TF)
      {
         double slowBuf[];
         ArraySetAsSeries(slowBuf, true);
         int hSlow = iATR(_Symbol, InpPriceChannelTF, InpRF_Period);
         if(hSlow != INVALID_HANDLE && CopyBuffer(hSlow, 0, 1, 1, slowBuf) > 0) slowATR = slowBuf[0];
         if(hSlow != INVALID_HANDLE) IndicatorRelease(hSlow);
      }
      if(CopyBuffer(hATR_Fast, 0, 1, 1, fastAtrBuf) > 0 &&
         slowATR <= fastAtrBuf[0] * InpVolatilityFilterMult)
      {
         g_engineState = "PAUSED (Volatility Filter)";
         return;
      }
   }

   if(InpMinMarketATR > 0.0 && currentATR < InpMinMarketATR)
   {
      g_engineState = "PAUSED (Low Market ATR)";
      return;
   }

   //--- 9b. Large box: keep only the Fibonacci zone where the session ended
   if(InpLargeBoxMode == LARGE_BOX_FIBO_ZONE && (box.high - box.low) > InpLargeBoxATR * currentATR && box.endTime > 0)
   {
      double height   = box.high - box.low;
      int    lastBar  = iBarShift(_Symbol, PERIOD_M15, box.endTime - 1);
      double lastClose = (lastBar >= 0) ? iClose(_Symbol, PERIOD_M15, lastBar) : (box.high + box.low) / 2.0;

      //--- session ended in the lower half: keep the bottom zone, otherwise the top zone
      if(lastClose < box.low + height / 2.0)
         box.high = box.low + height * InpLargeBoxFib;
      else
         box.low  = box.high - height * InpLargeBoxFib;

      g_currentBox = box;
      g_largeBoxCuts++;
      if(InpDrawBreakoutBox && !g_isOptimization) DrawBoxOnChart(box);
   }

   //--- 10. Box size filter in ATR
   double boxSizeATR = (box.high - box.low) / currentATR;
   g_lastBoxATR = boxSizeATR;
   double effectiveMaxBox = (g_adaptiveBuyER == ADAPT_TURBULENCE_ATR && currentATR < InpLowVolATR_Thresh)
                            ? InpLowVolMaxBoxATR : InpMaxBoxATR;

   if(InpUseBoxATRFilter && (boxSizeATR < InpMinBoxATR || boxSizeATR > effectiveMaxBox))
   {
      g_engineState = StringFormat("SKIP (Box %.1fx ATR)", boxSizeATR);
      return;
   }

   g_engineState = "READY (Monitoring Box)";

   //--- 11. Breakout zones
   double close1 = iClose(_Symbol, InpRF_TF, 1);
   double buffer = g_useBufferATR ? (currentATR * InpBufferATR) : (InpBufferPoints * _Point);

   // breakout confirmed by the close of the selected timeframe (M15 by default)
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
      // breakout validated as in close mode, but entry waits for the pullback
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

   if(!g_isOptimization && InpPBDrawLevels)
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
   if(IsSkippedNewsDay()) { CancelPullback("news day"); return; }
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
//| Compute stop, target and lot, then send the order                |
//+------------------------------------------------------------------+
void CheckBreakoutEntry(int side, const BreakoutBox &box, double buffer, double currentATR, const MqlDateTime &dtNow, double forcedSLDist)
{
      //--- 0. Quota used: only the reverse breakout (opposite side) may pass
      bool reverseEntry = (tradesOnCurrBox >= InpMaxTradesPerBox);
      if(reverseEntry && !(InpAllowReverseBreakout && !g_boxReverseUsed && side == -g_boxLastSide)) return;
      g_signalsSeen++;

      //--- 1. Entry price and stop distance clamped in ATR
      double entry  = (side == 1) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double rawSL  = (side == 1) ? box.low - buffer : box.high + buffer;
      double slDist = MathAbs(entry - rawSL);

      //--- 1b. Optional round number filter: the breakout must cross a round level
      if(InpUseRoundFilter && !RoundLevelCrossed(side, (side == 1) ? box.high : box.low, entry))
      {
         g_engineState = "WAIT (no round level crossed)";
         return;
      }

      double minDist = currentATR * InpMinSL_ATR;
      double maxDist = currentATR * InpMaxSL_ATR;
      slDist = MathMax(minDist, MathMin(maxDist, slDist));
      if(forcedSLDist > 0.0) slDist = forcedSLDist;          // stop imposed by the pullback mode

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
      if(forcedSLDist > 0.0 && g_forcedTPPrice > 0.0) tp = g_forcedTPPrice;   // Fibonacci target
      g_forcedTPPrice = 0.0;
      if(InpRoundTPAdjust) tp = RoundAdjustedTP(side, entry, tp, slDist);    // take profit before the round level
      double lots = CalculateLotSize(slDist);
      if(lots <= 0.0) { g_rejectLot++; g_engineState = "LOT REJECTED (risk)"; return; }

      //--- 4. Tester stress: worse fill on both exits (extra cost per trade)
      if(InpTestExtraCostPts > 0 && MQLInfoInteger(MQL_TESTER))
      {
         double cost = InpTestExtraCostPts * _Point;
         sl -= side * cost;
         tp -= side * cost;
      }

      //--- 5. Broker constraints
      ENUM_ORDER_TYPE orderType = (side == 1) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
      if(!IsOrderFeasible(orderType, lots, entry, sl, tp)) { g_engineState = "ORDER NOT FEASIBLE"; return; }

      //--- 6. Send the order and record the entry
      bool traded = false;
      if(side == 1) traded = trade.Buy(lots, _Symbol, entry, NormalizeDouble(sl, _Digits), NormalizeDouble(tp, _Digits), InpTradeComment);
      else          traded = trade.Sell(lots, _Symbol, entry, NormalizeDouble(sl, _Digits), NormalizeDouble(tp, _Digits), InpTradeComment);

      if(traded)
      {
         lastTradeTime       = TimeCurrent();
         lastEntryTime       = TimeCurrent();
         tradesOnCurrBox++;
         dailyTradesCnt++;
         if(reverseEntry) g_boxReverseUsed = true;
         g_boxLastSide       = side;
         lastEntryBoxATR     = g_lastBoxATR;
         lastEntrySide       = side;
         lastEntryYear       = dtNow.year;
         currentBasketSide   = side;
         currentGridLevel    = 1;
         lastLevelEntryPrice = entry;
         primarySLPrice      = sl;
         primarySLDist       = slDist;
         primaryLotSize      = lots;
         g_engineState       = (side == 1) ? "LONG BREAKOUT ACTIVE" : "SHORT BREAKOUT ACTIVE";
      }
}

//+------------------------------------------------------------------+
//| Volatility impulse: enter in the direction of a large candle     |
//+------------------------------------------------------------------+
void RunVolatilityImpulse()
{
   //--- 1. Work once per closed impulse candle
   datetime bar = iTime(_Symbol, InpVolTF, 0);
   if(bar == g_lastVolBar) return;
   g_lastVolBar = bar;
   if(g_dashVisible) RefreshLiveTelemetry();

   //--- 2. Same protections as the box strategy
   if(InpEnableNFP_Filter && IsNFPDisturbanceNear()) { g_engineState = "PAUSED (NFP Window)"; return; }
   if(IsCPIWindow())                                 { g_engineState = "PAUSED (CPI Window)"; return; }
   if(IsSkippedNewsDay())                            { g_engineState = "PAUSED (CPI / FOMC day)"; return; }
   if(IsStockCrashCondition())                       { g_engineState = "PAUSED (Crash Shield)"; return; }
   if(!CheckMarketStabilization())                   { g_engineState = "WAIT (Spread / Cooldown)"; return; }
   if(InpUseTradeWindow && !IsInsideTradingHours())  { g_engineState = "SLEEP (Outside Hours)"; return; }
   if(CountOpenPositions() > 0)                      { g_engineState = g_candleLabel + " TRADE OPEN"; return; }
   if(!CheckAccountDrawdown())                       return;
   if(!IsVolatileRegime())                           { g_engineState = StringFormat("SLEEP (Quiet regime %.2f)", g_regimeRatio); return; }
   if(dailyTradesCnt >= InpVolMaxTradesPerDay)       { g_engineState = "DONE (Daily quota)"; return; }

   //--- 3. Last closed candle against the ATR
   double atrBuf[];
   ArraySetAsSeries(atrBuf, true);
   if(CopyBuffer(hVolATR, 0, 1, 1, atrBuf) <= 0 || atrBuf[0] <= 0.0) return;
   double atr   = atrBuf[0];
   double high1 = iHigh(_Symbol, InpVolTF, 1);
   double low1  = iLow(_Symbol, InpVolTF, 1);
   double open1 = iOpen(_Symbol, InpVolTF, 1);
   double close1 = iClose(_Symbol, InpVolTF, 1);
   double range = high1 - low1;
   g_lastATR = atr;
   g_engineState = StringFormat("READY (%s > %.1f ATR)", g_candleLabel, g_volDevFactor);
   if(range < g_volDevFactor * atr) return;
   if(InpVolMinSizePts > 0 && range < InpVolMinSizePts * _Point) return;
   g_volSignals++;

   //--- 4. Direction of the candle (reversed in mean reversion mode), optional Range Filter agreement
   int side = (close1 > open1) ? 1 : (close1 < open1 ? -1 : 0);
   if(side == 0) return;
   if(g_volReverse) side = -side;
   if(side == 1  && !InpAllowBuy)  return;
   if(side == -1 && !InpAllowSell) return;
   if(InpVolFollowRF)
   {
      double rfLine = 0, rfUp = 0, rfLow = 0;
      int    rfDir  = 0;
      if(!CalculateRangeFilter(1, rfLine, rfUp, rfLow, rfDir) || rfDir != side) return;
   }

   //--- 4b. Optional RSI confirmation of the excess (mean reversion only)
   if(g_volReverse && !ReversionRSIConfirms(side)) { g_engineState = "WAIT (RSI does not confirm)"; return; }

   //--- 5. Stop in ATR, then the common order routine
   OpenImpulseTrade(side, g_volStopATR * atr);
}

//+------------------------------------------------------------------+
//| Size, check and send an impulse trade                            |
//+------------------------------------------------------------------+
void OpenImpulseTrade(int side, double slDist)
{
   //--- 1. Prices and lot from the risk settings
   double entry = (side == 1) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double sl    = entry - side * slDist;
   double tp    = entry + side * slDist * g_volRewardRatio;
   double lots  = CalculateLotSize(slDist);
   if(lots <= 0.0) { g_rejectLot++; g_engineState = "LOT REJECTED (risk)"; return; }
   g_signalsSeen++;

   //--- 2. Tester stress cost and broker constraints
   if(InpTestExtraCostPts > 0 && MQLInfoInteger(MQL_TESTER))
   {
      double cost = InpTestExtraCostPts * _Point;
      sl -= side * cost;
      tp -= side * cost;
   }
   ENUM_ORDER_TYPE orderType = (side == 1) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(!IsOrderFeasible(orderType, lots, entry, sl, tp)) { g_engineState = "ORDER NOT FEASIBLE"; return; }

   //--- 3. Send and record, so break-even and trailing apply as usual
   bool traded = (side == 1) ? trade.Buy(lots, _Symbol, entry, NormalizeDouble(sl, _Digits), NormalizeDouble(tp, _Digits), InpTradeComment)
                             : trade.Sell(lots, _Symbol, entry, NormalizeDouble(sl, _Digits), NormalizeDouble(tp, _Digits), InpTradeComment);
   if(!traded) return;
   lastTradeTime       = TimeCurrent();
   lastEntryTime       = TimeCurrent();
   dailyTradesCnt++;
   lastEntrySide       = side;
   currentBasketSide   = side;
   currentGridLevel    = 1;
   lastLevelEntryPrice = entry;
   primarySLPrice      = sl;
   primarySLDist       = slDist;
   primaryLotSize      = lots;
   g_engineState       = ((side == 1) ? "LONG " : "SHORT ") + g_candleLabel + " ACTIVE";
}

//+------------------------------------------------------------------+
//| Round number filter: a multiple of InpRoundStep lies between the |
//| box edge and the entry price (where stop orders cluster)         |
//+------------------------------------------------------------------+
bool RoundLevelCrossed(int side, double boxEdge, double price)
{
   if(InpRoundStep <= 0.0) return true;
   double lo = MathMin(boxEdge, price);
   double hi = MathMax(boxEdge, price);
   double firstLevel = MathCeil(lo / InpRoundStep) * InpRoundStep;
   return (firstLevel <= hi);
}

//+------------------------------------------------------------------+
//| Target placed just before a nearby round number                  |
//| (take-profit orders cluster on round levels and price reverses)  |
//+------------------------------------------------------------------+
double RoundAdjustedTP(int side, double entry, double tp, double slDist)
{
   if(InpRoundStep <= 0.0 || tp <= 0.0) return tp;
   double margin = 2.0 * SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) * _Point;
   double zone   = InpRoundTPZoneR * slDist;

   /*
      Buy: last round level at or below the target; if the target is only
      slightly beyond it, aim just under the level (sell: mirrored)
   */
   if(side == 1)
   {
      double level = MathFloor(tp / InpRoundStep) * InpRoundStep;
      if(level > entry + slDist && tp - level <= zone) return level - margin;
   }
   else
   {
      double level = MathCeil(tp / InpRoundStep) * InpRoundStep;
      if(level < entry - slDist && level - tp <= zone) return level + margin;
   }
   return tp;
}

//+------------------------------------------------------------------+
//| Price of the M1 bar that contains time t                         |
//| (open of the bar if useOpen, otherwise close of the bar before t) |
//+------------------------------------------------------------------+
bool NA_PriceAt(datetime t, double &price, bool useOpen)
{
   datetime ref = useOpen ? t : t - 60;
   int shift = iBarShift(_Symbol, PERIOD_M1, ref, false);
   if(shift < 0) return false;
   datetime barTime = iTime(_Symbol, PERIOD_M1, shift);
   if(barTime == 0 || MathAbs((long)(barTime - ref)) > 600) return false;   // no bar near this time
   price = useOpen ? iOpen(_Symbol, PERIOD_M1, shift) : iClose(_Symbol, PERIOD_M1, shift);
   return (price > 0.0);
}

//+------------------------------------------------------------------+
//| Average absolute move from the session open, at the same minute  |
//| of the session, over the previous InpNA_Lookback trading days    |
//+------------------------------------------------------------------+
double NA_AverageMove(datetime todayOpen, int minutesFromOpen)
{
   double sum   = 0.0;
   int    count = 0;
   for(int d = 1; d <= InpNA_Lookback * 3 && count < InpNA_Lookback; d++)
   {
      datetime dayOpen = todayOpen - d * 86400;
      MqlDateTime dt;
      TimeToStruct(dayOpen, dt);
      if(dt.day_of_week == 0 || dt.day_of_week == 6) continue;   // weekend

      double openPx, nowPx;
      if(!NA_PriceAt(dayOpen, openPx, true)) continue;
      if(!NA_PriceAt(dayOpen + minutesFromOpen * 60, nowPx, false)) continue;
      sum += MathAbs(nowPx / openPx - 1.0);
      count++;
   }
   return (count >= InpNA_Lookback / 2) ? sum / count : 0.0;
}

//+------------------------------------------------------------------+
//| Session VWAP from the open, weighted by tick volume (M1 bars)    |
//| Returns 0 when no bar is available yet                           |
//+------------------------------------------------------------------+
double NA_SessionVWAP(datetime sessionOpen)
{
   int first = iBarShift(_Symbol, PERIOD_M1, sessionOpen, false);
   if(first < 1) return 0.0;
   double pv = 0.0, vol = 0.0;
   for(int i = first; i >= 1; i--)
   {
      double typical = (iHigh(_Symbol, PERIOD_M1, i) + iLow(_Symbol, PERIOD_M1, i) + iClose(_Symbol, PERIOD_M1, i)) / 3.0;
      double v = (double)iVolume(_Symbol, PERIOD_M1, i);
      pv  += typical * v;
      vol += v;
   }
   return (vol > 0.0) ? pv / vol : 0.0;
}

//+------------------------------------------------------------------+
//| Noise area momentum (Zarattini et al. 2024): trade the breakout  |
//| of the band built from the average intraday move, flat at close  |
//+------------------------------------------------------------------+
void RunNoiseArea()
{
   //--- 1. Session times of today (server time)
   datetime now = TimeCurrent();
   MqlDateTime dt;
   TimeToStruct(now, dt);
   dt.hour = InpNA_OpenHour; dt.min = InpNA_OpenMinute; dt.sec = 0;
   datetime sessionOpen = StructToTime(dt);
   dt.hour = InpNA_ExitHour; dt.min = InpNA_ExitMinute;
   datetime sessionExit = StructToTime(dt);

   //--- 2. Forced exit near the close: never hold overnight
   if(now >= sessionExit)
   {
      if(CountOpenPositions() > 0) CloseAllPositions("Noise area: session close");
      g_engineState = "NOISE AREA: closed for the day";
      return;
   }
   if(now < sessionOpen + InpNA_CheckMinutes * 60) { g_engineState = "NOISE AREA: waiting for the session"; return; }

   //--- 3. Work only once per check slot (every InpNA_CheckMinutes)
   int slotSec = MathMax(1, InpNA_CheckMinutes) * 60;
   datetime slot = sessionOpen + ((now - sessionOpen) / slotSec) * slotSec;
   if(slot == g_naLastCheck) return;
   g_naLastCheck = slot;
   int minutesFromOpen = (int)((slot - sessionOpen) / 60);

   //--- 4. Bands: open and previous close, widened by the average move
   double openPx, prevClose, price;
   if(!NA_PriceAt(sessionOpen, openPx, true)) return;
   if(!NA_PriceAt(sessionExit - 86400 * ((dt.day_of_week == 1) ? 3 : 1), prevClose, false)) prevClose = openPx;
   if(!NA_PriceAt(slot, price, false)) return;
   double sigma = NA_AverageMove(sessionOpen, minutesFromOpen);
   if(sigma <= 0.0) { g_engineState = "NOISE AREA: history too short"; return; }
   double upper = MathMax(openPx, prevClose) * (1.0 + InpNA_BandMult * sigma);
   double lower = MathMin(openPx, prevClose) * (1.0 - InpNA_BandMult * sigma);
   double vwap  = (InpNA_ExitMode == 1) ? NA_SessionVWAP(sessionOpen) : 0.0;

   //--- 5. Exit an open position when price falls back (band or VWAP)
   if(CountOpenPositions() > 0)
   {
      int side = currentBasketSide;
      bool exitNow = false;
      if(side == 1)
         exitNow = (InpNA_ExitMode == 1 && vwap > 0.0) ? (price < MathMax(upper, vwap)) : (price < lower);
      else
         exitNow = (InpNA_ExitMode == 1 && vwap > 0.0) ? (price > MathMin(lower, vwap)) : (price > upper);
      if(!exitNow) { g_engineState = (side == 1) ? "NOISE AREA LONG" : "NOISE AREA SHORT"; return; }
      CloseAllPositions("Noise area: back inside");
   }

   //--- 6. Same protections as the other engines, then the entry signal
   if(InpEnableNFP_Filter && IsNFPDisturbanceNear()) { g_engineState = "PAUSED (NFP Window)"; return; }
   if(IsCPIWindow())                                 { g_engineState = "PAUSED (CPI Window)"; return; }
   if(IsSkippedNewsDay())                            { g_engineState = "PAUSED (CPI / FOMC day)"; return; }
   if(!CheckMarketStabilization())                   { g_engineState = "WAIT (Spread / Cooldown)"; return; }
   if(!CheckAccountDrawdown())                       return;
   if(dailyTradesCnt >= InpNA_MaxTrades)             { g_engineState = "DONE (Daily quota)"; return; }

   g_engineState = StringFormat("NOISE AREA: %.2f / %.2f", lower, upper);
   if(price > upper && InpAllowBuy)       OpenNoiseTrade(1,  price - lower);
   else if(price < lower && InpAllowSell) OpenNoiseTrade(-1, upper - price);
}

//+------------------------------------------------------------------+
//| Size, check and send a noise area trade                          |
//| (stop at the opposite band, no fixed target, exit by the engine)  |
//+------------------------------------------------------------------+
void OpenNoiseTrade(int side, double slDist)
{
   if(slDist <= 0.0) return;
   double entry = (side == 1) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double sl    = entry - side * slDist;
   double lots  = CalculateLotSize(slDist);
   if(lots <= 0.0) { g_rejectLot++; g_engineState = "LOT REJECTED (risk)"; return; }
   g_signalsSeen++;

   ENUM_ORDER_TYPE orderType = (side == 1) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(!IsOrderFeasible(orderType, lots, entry, sl, 0.0)) { g_engineState = "ORDER NOT FEASIBLE"; return; }

   bool traded = (side == 1) ? trade.Buy(lots, _Symbol, entry, NormalizeDouble(sl, _Digits), 0.0, InpTradeComment)
                             : trade.Sell(lots, _Symbol, entry, NormalizeDouble(sl, _Digits), 0.0, InpTradeComment);
   if(!traded) return;
   lastTradeTime     = TimeCurrent();
   lastEntryTime     = TimeCurrent();
   dailyTradesCnt++;
   lastEntrySide     = side;
   currentBasketSide = side;
   currentGridLevel  = 1;
   primarySLPrice    = sl;
   primarySLDist     = slDist;
   primaryLotSize    = lots;
}

//+------------------------------------------------------------------+
//| Gap fade: at the cash open, trade the gap back toward the        |
//| previous close when the gap is moderate (in D1 ATR)              |
//+------------------------------------------------------------------+
void RunGapFade()
{
   //--- 1. Session times of today (server time)
   datetime now = TimeCurrent();
   MqlDateTime dt;
   TimeToStruct(now, dt);
   dt.hour = InpGF_OpenHour; dt.min = InpGF_OpenMinute; dt.sec = 0;
   datetime sessionOpen = StructToTime(dt);
   dt.hour = InpGF_ExitHour; dt.min = InpGF_ExitMinute;
   datetime sessionExit = StructToTime(dt);

   //--- 2. Forced exit: the gap trade never stays overnight
   if(now >= sessionExit)
   {
      if(CountOpenPositions() > 0) CloseAllPositions("Gap fade: time exit");
      g_engineState = "GAP FADE: closed for the day";
      return;
   }
   if(CountOpenPositions() > 0) { g_engineState = (currentBasketSide == 1) ? "GAP FADE LONG" : "GAP FADE SHORT"; return; }

   //--- 3. One decision per day, right after the open
   datetime entryTime = sessionOpen + InpGF_EntryDelayMin * 60;
   if(now < entryTime)                { g_engineState = "GAP FADE: waiting for the open"; return; }
   if(g_gfLastDay == sessionOpen)     return;
   if(now > entryTime + 15 * 60)      { g_gfLastDay = sessionOpen; g_engineState = "GAP FADE: entry window missed"; return; }
   g_gfLastDay = sessionOpen;

   //--- 4. Gap = open price - previous close, sized in D1 ATR
   MqlDateTime dr;
   TimeToStruct(sessionOpen, dr);
   int back = (dr.day_of_week == 1) ? 3 : 1;                  // Monday: Friday close
   dr.hour = InpGF_RefHour; dr.min = InpGF_RefMinute; dr.sec = 0;
   datetime refTime = StructToTime(dr) - back * 86400;
   double openPx, prevClose;
   if(!NA_PriceAt(sessionOpen, openPx, true))   { g_engineState = "GAP FADE: no open price"; return; }
   if(!NA_PriceAt(refTime, prevClose, false))   { g_engineState = "GAP FADE: no previous close"; return; }
   double atrD1[];
   ArraySetAsSeries(atrD1, true);
   if(CopyBuffer(hGF_ATR, 0, 1, 1, atrD1) <= 0 || atrD1[0] <= 0.0) return;
   double gap    = openPx - prevClose;
   double gapATR = MathAbs(gap) / atrD1[0];
   if(gapATR < InpGF_MinGapATR || gapATR > InpGF_MaxGapATR)
   {
      g_engineState = StringFormat("GAP FADE: gap %.2f ATR out of range", gapATR);
      return;
   }

   //--- 5. Same protections as the other engines
   if(InpEnableNFP_Filter && IsNFPDisturbanceNear()) { g_engineState = "PAUSED (NFP Window)"; return; }
   if(IsCPIWindow())                                 { g_engineState = "PAUSED (CPI Window)"; return; }
   if(IsSkippedNewsDay())                            { g_engineState = "PAUSED (CPI / FOMC day)"; return; }
   if(!CheckMarketStabilization())                   { g_engineState = "WAIT (Spread / Cooldown)"; return; }
   if(!CheckAccountDrawdown())                       return;

   //--- 6. Direction: fade back toward the previous close, or go with the gap
   double slDist = InpGF_SL_ATR * atrD1[0];
   if(InpGF_Invert)
   {
      /* Gap-and-go: trade in the direction of the gap,
         stop in D1 ATR, target = stop x InpGF_GoRR,
         forced exit at InpGF_ExitHour as for the fade */
      int goSide = (gap > 0.0) ? 1 : -1;
      if((goSide == 1 && !InpAllowBuy) || (goSide == -1 && !InpAllowSell)) return;
      OpenEngineTrade(goSide, slDist, slDist * InpGF_GoRR);
      return;
   }
   int side = (gap > 0.0) ? -1 : 1;
   if((side == 1 && !InpAllowBuy) || (side == -1 && !InpAllowSell)) return;
   double entry  = (side == 1) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double target = openPx - gap * InpGF_FillPct;
   double tpDist = side * (target - entry);
   if(tpDist <= 0.0) { g_engineState = "GAP FADE: gap already filled"; return; }
   OpenEngineTrade(side, slDist, tpDist);
}

//+------------------------------------------------------------------+
//| Efficiency ratio on H1 closes: net move / sum of bar moves       |
//| 1 = straight trend, 0 = pure noise                                |
//+------------------------------------------------------------------+
double HG_EfficiencyRatio()
{
   int n = MathMax(2, InpHG_ERPeriod);
   double net = MathAbs(iClose(_Symbol, PERIOD_H1, 1) - iClose(_Symbol, PERIOD_H1, 1 + n));
   double path = 0.0;
   for(int i = 1; i <= n; i++)
      path += MathAbs(iClose(_Symbol, PERIOD_H1, i) - iClose(_Symbol, PERIOD_H1, i + 1));
   return (path > 0.0) ? net / path : 0.0;
}

//+------------------------------------------------------------------+
//| Holy Grail (L. Raschke): in a strong trend, wait for a pullback  |
//| to the EMA with a short-term excess, enter on the resumption     |
//+------------------------------------------------------------------+
void RunTrendPullback()
{
   //--- 1. One evaluation per closed signal bar
   datetime bar = iTime(_Symbol, InpRF_TF, 0);
   if(bar == g_hgLastBar) return;
   g_hgLastBar = bar;

   if(!HandleReady(hHG_ADX, 30) || !HandleReady(hHG_EMA_D1, InpHG_D1EMA + 2) ||
      !HandleReady(hHG_EMA, InpHG_PullbackEMA + 2) || !HandleReady(hHG_RSI, 5)) return;

   double adx[], pdi[], mdi[], emaD1[], ema[], rsi[];
   ArraySetAsSeries(ema, true);
   ArraySetAsSeries(rsi, true);
   if(CopyBuffer(hHG_ADX, 0, 1, 1, adx) < 1 || CopyBuffer(hHG_ADX, 1, 1, 1, pdi) < 1 ||
      CopyBuffer(hHG_ADX, 2, 1, 1, mdi) < 1 || CopyBuffer(hHG_EMA_D1, 0, 1, 1, emaD1) < 1 ||
      CopyBuffer(hHG_EMA, 0, 1, 2, ema) < 2 || CopyBuffer(hHG_RSI, 0, 1, 1, rsi) < 1) return;
   double atrBuf[];
   ArraySetAsSeries(atrBuf, true);
   if(CopyBuffer(hATR_RF, 0, 1, 1, atrBuf) <= 0 || atrBuf[0] <= 0.0) return;
   double atr = atrBuf[0];

   //--- 2. Trend filter: strong H1 trend, aligned with the D1 EMA
   double er      = HG_EfficiencyRatio();
   double closeD1 = iClose(_Symbol, PERIOD_D1, 1);
   int trendSide  = 0;
   if(adx[0] >= InpHG_ADXMin && er >= InpHG_ERMin)
   {
      if(pdi[0] > mdi[0] && closeD1 > emaD1[0]) trendSide = 1;
      if(mdi[0] > pdi[0] && closeD1 < emaD1[0]) trendSide = -1;
   }

   double open1  = iOpen(_Symbol, InpRF_TF, 1);
   double close1 = iClose(_Symbol, InpRF_TF, 1);
   double high1  = iHigh(_Symbol, InpRF_TF, 1);
   double low1   = iLow(_Symbol, InpRF_TF, 1);
   double high2  = iHigh(_Symbol, InpRF_TF, 2);
   double low2   = iLow(_Symbol, InpRF_TF, 2);

   //--- 3. Trigger: armed pullback, bar closes beyond the previous bar
   if(g_hgArmSide != 0 && CountOpenPositions() == 0)
   {
      if(g_hgArmSide == 1) g_hgArmExtreme = MathMin(g_hgArmExtreme, low1);
      else                 g_hgArmExtreme = MathMax(g_hgArmExtreme, high1);
      bool trigger = (g_hgArmSide == 1) ? (close1 > open1 && close1 > high2)
                                        : (close1 < open1 && close1 < low2);
      if(trigger && trendSide == g_hgArmSide)
      {
         bool allowed = !(InpUseTradeWindow && !IsInsideTradingHours())
                        && !(InpEnableNFP_Filter && IsNFPDisturbanceNear())
                        && !IsCPIWindow() && !IsSkippedNewsDay()
                        && CheckMarketStabilization() && CheckAccountDrawdown()
                        && dailyTradesCnt < InpHG_MaxTrades
                        && ((g_hgArmSide == 1 && InpAllowBuy) || (g_hgArmSide == -1 && InpAllowSell));
         if(allowed)
         {
            int side = g_hgArmSide;
            double entry  = (side == 1) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
            double stop   = g_hgArmExtreme - side * InpHG_SLBufferATR * atr;
            double slDist = MathMax(side * (entry - stop), 0.5 * atr);
            OpenEngineTrade(side, slDist, slDist * InpHG_RR);
         }
         g_hgArmSide = 0;
      }
      else if(--g_hgArmLeft <= 0) g_hgArmSide = 0;
   }

   //--- 4. Arm: pullback touching the EMA with an RSI(2) excess
   if(g_hgArmSide == 0 && trendSide != 0)
   {
      bool buyPB  = (trendSide == 1)  && low1  <= ema[0] && rsi[0] <= InpHG_RSILow;
      bool sellPB = (trendSide == -1) && high1 >= ema[0] && rsi[0] >= 100.0 - InpHG_RSILow;
      if(buyPB || sellPB)
      {
         g_hgArmSide    = trendSide;
         g_hgArmLeft    = MathMax(1, InpHG_ArmBars);
         g_hgArmExtreme = (trendSide == 1) ? low1 : high1;
      }
   }

   if(CountOpenPositions() > 0)  g_engineState = (currentBasketSide == 1) ? "HOLY GRAIL LONG" : "HOLY GRAIL SHORT";
   else if(g_hgArmSide != 0)     g_engineState = StringFormat("HOLY GRAIL: pullback armed (%s)", g_hgArmSide == 1 ? "buy" : "sell");
   else                          g_engineState = StringFormat("HOLY GRAIL: ADX %.1f ER %.2f", adx[0], er);
}

//+------------------------------------------------------------------+
//| Internal bar strength: buy a D1 close near the low in an up      |
//| trend, exit on a close above the previous high or after N bars   |
//+------------------------------------------------------------------+
void RunIBS()
{
   /*--- 1. Decision time: fixed server time (near the cash close)
         or each new D1 bar; bar 0 is today's bar at that moment ---*/
   datetime now = TimeCurrent();
   MqlDateTime dt;
   TimeToStruct(now, dt);
   datetime decision;
   int sh = 0;                                        // shift of the bar being judged
   if(InpIBS_EntryHour >= 0)
   {
      dt.hour = InpIBS_EntryHour; dt.min = InpIBS_EntryMinute; dt.sec = 0;
      decision = StructToTime(dt);
      if(now < decision || now > decision + 30 * 60) return;
   }
   else
   {
      decision = iTime(_Symbol, PERIOD_D1, 0);
      sh = 1;
   }
   if(decision == g_ibsLastCheck) return;
   g_ibsLastCheck = decision;
   if(dt.day_of_week == 0 || dt.day_of_week == 6) return;

   double hi  = iHigh(_Symbol, PERIOD_D1, sh);
   double lo  = iLow(_Symbol, PERIOD_D1, sh);
   double cl  = (sh == 0) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : iClose(_Symbol, PERIOD_D1, sh);
   double hiPrev = iHigh(_Symbol, PERIOD_D1, sh + 1);
   double loPrev = iLow(_Symbol, PERIOD_D1, sh + 1);
   if(hi <= lo) return;
   double ibs = (cl - lo) / (hi - lo);

   //--- 2. Exit: close beyond the previous bar extreme, or time stop
   if(CountOpenPositions() > 0)
   {
      int side = currentBasketSide;
      int held = (g_engineEntryDay > 0) ? iBarShift(_Symbol, PERIOD_D1, g_engineEntryDay, false) : 0;
      bool exitNow = (side == 1) ? (cl > hiPrev) : (cl < loPrev);
      if(exitNow || held >= InpIBS_MaxBars)
         CloseAllPositions(exitNow ? "IBS: target close" : "IBS: time stop");
      else
      {
         g_engineState = StringFormat("IBS %s (day %d)", side == 1 ? "LONG" : "SHORT", held);
         return;
      }
   }

   //--- 3. Trend filter on the D1 EMA (previous closed bar)
   int trend = 0;
   if(InpIBS_TrendEMA > 0)
   {
      double ema[];
      if(CopyBuffer(hIBS_EMA, 0, 1, 1, ema) < 1) return;
      trend = (iClose(_Symbol, PERIOD_D1, 1) > ema[0]) ? 1 : -1;
   }
   double atr[];
   if(CopyBuffer(hD1_ATR, 0, 1, 1, atr) < 1 || atr[0] <= 0.0) return;
   if(!CheckAccountDrawdown()) return;

   //--- 4. Entry: extreme close in the direction of the trend
   int side = 0;
   if(ibs <= InpIBS_Low && trend >= 0 && InpAllowBuy)                            side = 1;
   else if(ibs >= InpIBS_High && trend <= 0 && InpIBS_AllowShort && InpAllowSell) side = -1;
   g_engineState = StringFormat("IBS %.2f (trend %d)", ibs, trend);
   if(side == 0) return;

   double slDist = InpIBS_SL_ATR * atr[0];
   if(OpenEngineTrade(side, slDist, slDist * 10.0))   // far target: exit managed by the engine
      g_engineEntryDay = iTime(_Symbol, PERIOD_D1, 0);
}

//+------------------------------------------------------------------+
//| Number of trading days (Mon-Fri) left in the month after t       |
//+------------------------------------------------------------------+
int TradingDaysLeftInMonth(datetime t)
{
   MqlDateTime d;
   TimeToStruct(t, d);
   int month = d.mon, left = 0;
   datetime x = t;
   for(int i = 0; i < 10; i++)
   {
      x += 86400;
      MqlDateTime dx;
      TimeToStruct(x, dx);
      if(dx.mon != month) break;
      if(dx.day_of_week >= 1 && dx.day_of_week <= 5) left++;
   }
   return left;
}

//+------------------------------------------------------------------+
//| Rank of day t among the trading days (Mon-Fri) of its month      |
//+------------------------------------------------------------------+
int TradingDayOfMonth(datetime t)
{
   MqlDateTime d;
   TimeToStruct(t, d);
   int rank = 0;
   for(int day = 1; day <= d.day; day++)
   {
      MqlDateTime dx = d;
      dx.day = day; dx.hour = 12; dx.min = 0; dx.sec = 0;
      MqlDateTime chk;
      TimeToStruct(StructToTime(dx), chk);
      if(chk.day_of_week >= 1 && chk.day_of_week <= 5) rank++;
   }
   return rank;
}

//+------------------------------------------------------------------+
//| Calendar effects: long the turn of the month (US indices) and    |
//| optionally the turnaround Tuesday after a down Monday            |
//+------------------------------------------------------------------+
void RunCalendar()
{
   datetime now = TimeCurrent();
   MqlDateTime dt;
   TimeToStruct(now, dt);
   if(dt.day_of_week == 0 || dt.day_of_week == 6) return;
   double atr[];
   if(CopyBuffer(hD1_ATR, 0, 1, 1, atr) < 1 || atr[0] <= 0.0) return;

   //--- 1. Turnaround Tuesday: entry at the cash open
   if(InpTT_Enable && dt.day_of_week == 2 && CountOpenPositions() == 0)
   {
      MqlDateTime o = dt;
      o.hour = InpCal_TTOpenHour; o.min = InpCal_TTOpenMinute; o.sec = 0;
      datetime openT = StructToTime(o);
      if(now >= openT && now < openT + 15 * 60 && g_calTTLastDay != openT)
      {
         g_calTTLastDay = openT;
         double monClose = iClose(_Symbol, PERIOD_D1, 1);   // Monday
         double friClose = iClose(_Symbol, PERIOD_D1, 2);   // Friday
         if(friClose - monClose >= InpTT_MinDropATR * atr[0] && CheckAccountDrawdown() && InpAllowBuy)
         {
            double slDist = InpCal_SL_ATR * atr[0];
            if(OpenEngineTrade(1, slDist, slDist * 10.0)) g_calTradeKind = 2;
         }
      }
   }

   //--- 2. Daily decision near the close (entries and exits)
   MqlDateTime c = dt;
   c.hour = InpCal_EntryHour; c.min = InpCal_EntryMinute; c.sec = 0;
   datetime decision = StructToTime(c);
   if(now < decision || now > decision + 30 * 60 || decision == g_calLastCheck)
   {
      if(CountOpenPositions() > 0) g_engineState = (g_calTradeKind == 1) ? "CALENDAR: turn of month LONG" : "CALENDAR: Tuesday LONG";
      return;
   }
   g_calLastCheck = decision;

   if(CountOpenPositions() > 0)
   {
      if(g_calTradeKind == 2)
         CloseAllPositions("Turnaround Tuesday: day close");
      else if(dt.day <= 15 && TradingDayOfMonth(now) >= InpTOM_DaysAfter)
         CloseAllPositions("Turn of month: exit");
      return;
   }

   if(InpTOM_Enable && dt.day > 15 && TradingDaysLeftInMonth(now) == InpTOM_DaysBefore - 1
      && CheckAccountDrawdown() && InpAllowBuy)
   {
      double slDist = InpCal_SL_ATR * atr[0];
      if(OpenEngineTrade(1, slDist, slDist * 10.0)) g_calTradeKind = 1;
   }
   g_engineState = StringFormat("CALENDAR: %d trading days left", TradingDaysLeftInMonth(now));
}

//+------------------------------------------------------------------+
//| First / last half-hour momentum (Gao et al. 2018): the move of   |
//| the first half-hour sets the side of the last half-hour trade    |
//+------------------------------------------------------------------+
void RunLastHalfHour()
{
   //--- 1. Times of today (server)
   datetime now = TimeCurrent();
   MqlDateTime dt;
   TimeToStruct(now, dt);
   if(dt.day_of_week == 0 || dt.day_of_week == 6) return;
   MqlDateTime t = dt;
   t.sec = 0;
   t.hour = InpIM_OpenHour;  t.min = InpIM_OpenMinute;  datetime sessionOpen = StructToTime(t);
   t.hour = InpIM_EntryHour; t.min = InpIM_EntryMinute; datetime entryTime   = StructToTime(t);
   t.hour = InpIM_ExitHour;  t.min = InpIM_ExitMinute;  datetime exitTime    = StructToTime(t);

   //--- 2. Time exit: never hold past the last half-hour
   if(CountOpenPositions() > 0)
   {
      if(now >= exitTime) CloseAllPositions("Half-hour: session close");
      else g_engineState = (currentBasketSide == 1) ? "HALF-HOUR LONG" : "HALF-HOUR SHORT";
      return;
   }

   //--- 3. One decision per day, in the minutes after the entry time
   if(now < entryTime || now >= exitTime)   { g_engineState = "HALF-HOUR: waiting"; return; }
   if(g_imLastDay == sessionOpen)           return;
   if(now > entryTime + 5 * 60)             { g_imLastDay = sessionOpen; return; }
   g_imLastDay = sessionOpen;

   //--- 4. Move of the first window, from the open or the previous close
   double openPx, endPx, refPx;
   if(!NA_PriceAt(sessionOpen, openPx, true))                              return;
   if(!NA_PriceAt(sessionOpen + InpIM_MeasureMin * 60, endPx, false))      return;
   refPx = openPx;
   if(InpIM_RefMode == 1)
   {
      MqlDateTime r;
      TimeToStruct(sessionOpen, r);
      int back = (r.day_of_week == 1) ? 3 : 1;
      r.hour = InpIM_RefHour; r.min = 0; r.sec = 0;
      if(!NA_PriceAt(StructToTime(r) - back * 86400, refPx, false)) return;
   }
   double atrH1[], atrSig[];
   if(CopyBuffer(hIM_ATR_H1, 0, 1, 1, atrH1) < 1 || atrH1[0] <= 0.0) return;
   if(CopyBuffer(hATR_RF, 0, 1, 1, atrSig) < 1 || atrSig[0] <= 0.0)  return;
   double move = endPx - refPx;
   if(MathAbs(move) < InpIM_MinMoveATR * atrH1[0])
   {
      g_engineState = StringFormat("HALF-HOUR: move %.2f ATR too small", MathAbs(move) / atrH1[0]);
      return;
   }

   //--- 5. Same protections, then trade in the direction of the first window
   if(IsSkippedNewsDay())               { g_engineState = "PAUSED (CPI / FOMC day)"; return; }
   if(!CheckMarketStabilization())      { g_engineState = "WAIT (Spread / Cooldown)"; return; }
   if(!CheckAccountDrawdown())          return;
   int side = (move > 0.0) ? 1 : -1;
   if((side == 1 && !InpAllowBuy) || (side == -1 && !InpAllowSell)) return;
   double slDist = InpIM_SL_ATR * atrSig[0];
   OpenEngineTrade(side, slDist, slDist * 10.0);    // far target: exit at the session close
}

//+------------------------------------------------------------------+
//| Time barrier: close a position that has not reached break-even   |
//| after InpMaxBarsNoBE bars of the signal timeframe                |
//+------------------------------------------------------------------+
void CheckTimeBarrier()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!posInfo.SelectByIndex(i) || posInfo.Magic() != InpMagicNumber || posInfo.Symbol() != _Symbol) continue;

      /*--- Break-even reached: the stop is at or beyond the entry price ---*/
      double openP = posInfo.PriceOpen();
      double sl    = posInfo.StopLoss();
      bool isBuy   = (posInfo.PositionType() == POSITION_TYPE_BUY);
      bool atBE    = (sl > 0.0) && (isBuy ? (sl >= openP) : (sl <= openP));
      if(atBE) continue;

      int bars = iBarShift(_Symbol, InpRF_TF, posInfo.Time(), false);
      if(bars >= InpMaxBarsNoBE)
      {
         PrintFormat("Time barrier: closing #%I64u after %d bars without break-even", posInfo.Ticket(), bars);
         SafeClose(posInfo.Ticket());
      }
   }
}

//+------------------------------------------------------------------+
//| Exhaustion filter: yesterday's range compared with the D1 ATR    |
//| measured before it (true = skip new box entries today)           |
//+------------------------------------------------------------------+
bool IsExhaustedDay()
{
   if(InpMaxPrevRangeATR <= 0.0 || hExhATR_D1 == INVALID_HANDLE) return false;
   double atr[];
   if(CopyBuffer(hExhATR_D1, 0, 2, 1, atr) < 1 || atr[0] <= 0.0) return false;   // ATR up to the day before yesterday
   double range = iHigh(_Symbol, PERIOD_D1, 1) - iLow(_Symbol, PERIOD_D1, 1);
   return (range > InpMaxPrevRangeATR * atr[0]);
}

//+------------------------------------------------------------------+
//| Size, check and send a trade for the gap / trend engines         |
//| (fixed stop and target, risk sized on the stop distance)         |
//+------------------------------------------------------------------+
bool OpenEngineTrade(int side, double slDist, double tpDist)
{
   if(slDist <= 0.0 || tpDist <= 0.0) return false;
   double entry = (side == 1) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double sl    = entry - side * slDist;
   double tp    = entry + side * tpDist;
   double lots  = CalculateLotSize(slDist);
   if(lots <= 0.0) { g_rejectLot++; g_engineState = "LOT REJECTED (risk)"; return false; }
   g_signalsSeen++;

   ENUM_ORDER_TYPE orderType = (side == 1) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(!IsOrderFeasible(orderType, lots, entry, sl, tp)) { g_engineState = "ORDER NOT FEASIBLE"; return false; }

   bool traded = (side == 1) ? trade.Buy(lots, _Symbol, entry, NormalizeDouble(sl, _Digits), NormalizeDouble(tp, _Digits), InpTradeComment)
                             : trade.Sell(lots, _Symbol, entry, NormalizeDouble(sl, _Digits), NormalizeDouble(tp, _Digits), InpTradeComment);
   if(!traded) return false;
   lastTradeTime     = TimeCurrent();
   lastEntryTime     = TimeCurrent();
   dailyTradesCnt++;
   lastEntrySide     = side;
   currentBasketSide = side;
   currentGridLevel  = 1;
   primarySLPrice    = sl;
   primarySLDist     = slDist;
   primaryLotSize    = lots;
   return true;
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
void CreateDashLabel(string name, int x, int y, string text, int fontSize, color col, string fontName = "")
{
   string obj = DASH_PREFIX + name;
   if(fontName == "") fontName = InpDashFont;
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

   //--- position from the selected corner (objects stay anchored top-left)
   int w    = 420;
   int h    = 496;
   int chartW = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int chartH = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   bool right = (InpDashCorner == DASH_RIGHT_UPPER || InpDashCorner == DASH_RIGHT_LOWER);
   bool lower = (InpDashCorner == DASH_LEFT_LOWER  || InpDashCorner == DASH_RIGHT_LOWER);
   int x    = right ? MathMax(0, chartW - w - InpDashX) : InpDashX;
   int y    = lower ? MathMax(0, chartH - h - InpDashY) : InpDashY;
   int colV = x + 150;

   //--- colours from the selected theme
   color bgDark   = g_colBackground;
   color brdCyan  = g_colBorder;
   color colCyan  = g_colAccent;
   color colMuted = g_colMuted;
   color colLime  = g_colPositive;

   CreateDashRect("BG_MAIN", x, y,       w, 496, bgDark, brdCyan);
   CreateDashRect("BOX_HDR", x, y,       w, 44,  bgDark, brdCyan);
   CreateDashRect("BOX_PRF", x, y + 43,  w, 104,  bgDark, brdCyan);
   CreateDashRect("BOX_RSK", x, y + 146, w, 90,  bgDark, brdCyan);
   CreateDashRect("BOX_POS", x, y + 235, w, 62,  bgDark, brdCyan);
   CreateDashRect("BOX_BOX", x, y + 296, w, 141, bgDark, brdCyan);
   CreateDashRect("BOX_NEWS", x, y + 436, w, 32, bgDark, brdCyan);
   CreateDashRect("BOX_FTR", x, y + 467, w, 27,  bgDark, brdCyan);

   CreateDashRect("BTN_CLOSE_BG", x + w - 24, y + 6, 18, 16, g_colButton, colMuted);
   CreateDashLabel("BTN_CLOSE",   x + w - 15, y + 14, "X", 9, colLime);
   ObjectSetInteger(0, DASH_PREFIX + "BTN_CLOSE", OBJPROP_ANCHOR, ANCHOR_CENTER);

   CreateDashLabel("LBL_TITLE", x + 10,  y + 5,  "Nexus Breakout V" + EA_VERSION, 11, colCyan);
   CreateDashLabel("LBL_SUB",   x + 10,  y + 24, "Prop Firm & NFP Edition", 8, colCyan);

   CreateDashLabel("SEC_PRF",      x + 10, y + 49,  "DAILY PERFORMANCE", 8, colCyan);
   CreateDashLabel("LBL_TDY_PNL",  x + 10, y + 67,  "Today P&L", 8, colMuted);
   CreateDashLabel("VAL_TDY_PNL",  colV,   y + 67,  "+USD0.00 (+0.00%)", 8, colLime);
   CreateDashLabel("LBL_TOT_PNL",  x + 10, y + 85,  "EA Total Profit", 8, colMuted);
   CreateDashLabel("VAL_TOT_PNL",  colV,   y + 85,  "+USD0.00", 8, colLime);
   CreateDashLabel("LBL_WIN_LOSS", x + 10, y + 103, "Win / Loss (%)", 8, colMuted);
   CreateDashLabel("VAL_WIN_LOSS", colV,   y + 103, "0 W / 0 L (0.0%)", 8, colCyan);
   CreateDashLabel("LBL_AVG_TIME", x + 10, y + 123, "Avg Trade Time", 8, colMuted);
   CreateDashLabel("VAL_AVG_TIME", colV,   y + 123, "--", 8, colMuted);

   CreateDashLabel("LBL_DD",       x + 10, y + 154, "Daily Drawdown", 8, colMuted);
   CreateDashLabel("VAL_DD",       colV,   y + 154, "0.00% / 4.0% (-USD0)", 8, colCyan);
   CreateDashLabel("LBL_TARGET",   x + 10, y + 172, "Grid / Slip", 8, colMuted);
   CreateDashLabel("VAL_TARGET",   colV,   y + 172, "L1/3 | Slip 20p", 8, colCyan);
   CreateDashLabel("LBL_DTRADES",  x + 10, y + 190, "Daily Trades", 8, colMuted);
   CreateDashLabel("VAL_DTRADES",  colV,   y + 190, "0 (Max 1/box)", 8, colCyan);
   CreateDashLabel("LBL_RSTATUS",  x + 10, y + 208, "Risk Status", 8, colMuted);
   CreateDashLabel("VAL_RSTATUS",  colV,   y + 208, "SAFE", 8, colLime);

   CreateDashLabel("SEC_POS",      x + 10, y + 241, "OPEN POSITIONS", 8, colCyan);
   CreateDashLabel("LBL_OPEN_CNT", x + 10, y + 259, "Trades open", 8, colMuted);
   CreateDashLabel("VAL_OPEN_CNT", colV,   y + 259, "0", 8, colCyan);
   CreateDashLabel("LBL_FLT_PNL",  x + 10, y + 277, "Floating P&L", 8, colMuted);
   CreateDashLabel("VAL_FLT_PNL",  colV,   y + 277, "--", 8, colMuted);

   CreateDashLabel("SEC_BOX",      x + 10, y + 302, "SESSION BOX & REGIME STATUS", 8, colCyan);
   CreateDashLabel("LBL_STATE",    x + 10, y + 323, "Engine State", 8, colMuted);
   CreateDashLabel("VAL_STATE",    colV,   y + 323, "READY", 8, colCyan);
   CreateDashLabel("LBL_BOX_RNG",  x + 10, y + 345, "Asia Box Range", 8, colMuted);
   CreateDashLabel("VAL_BOX_RNG",  colV,   y + 345, "-- / --", 8, colCyan);
   CreateDashLabel("LBL_BOX_ATR",  x + 10, y + 367, "Box / M15 ATR", 8, colMuted);
   CreateDashLabel("VAL_BOX_ATR",  colV, y + 367, "$0.0 (0.0x) | ATR $0.00", 8, colCyan);
   CreateDashLabel("LBL_REGIME",   x + 10, y + 389, "H1 ER / SellADX", 8, colMuted);
   CreateDashLabel("VAL_REGIME",   colV,   y + 389, "ER: 0.00(>=0.18) ADX:0.0(>=20)", 8, colCyan);
   CreateDashLabel("LBL_MACRO",    x + 10, y + 411, "RF Dir / D1 EMA", 8, colMuted);
   CreateDashLabel("VAL_MACRO",    colV,   y + 411, "RF: NEUTRAL | D1 EMA: BULL", 8, colCyan);

   CreateDashLabel("LBL_NEWS",     x + 10, y + 445, "Next News", 8, colMuted);
   CreateDashLabel("VAL_NEWS",     colV,   y + 445, NextNewsText(), 8, colCyan);

   CreateDashLabel("VAL_FOOTER_T", x + 10,  y + 474, TimeToString(TimeCurrent(), TIME_DATE|TIME_MINUTES), 8, colCyan);
   CreateDashLabel("VAL_FOOTER_M", x + w - 10, y + 474, "MAGIC #" + IntegerToString(InpMagicNumber), 8, colCyan);
   ObjectSetInteger(0, DASH_PREFIX + "VAL_FOOTER_M", OBJPROP_ANCHOR, ANCHOR_RIGHT_UPPER);

   ChartRedraw(0);
}

//+------------------------------------------------------------------+
//| Update the dashboard texts                                       |
//+------------------------------------------------------------------+
void UpdateDashboardUI()
{
   if(!g_dashVisible) return;

   color colCyan  = g_colAccent;
   color colMuted = g_colMuted;
   color colLime  = g_colPositive;
   color colRed   = g_colNegative;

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

   int maxLvls = g_enableGrid ? InpMaxGridLevels : 1;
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

   /*
      Candle strategies (reversion / impulse) do not use the box:
      show the trigger, the last candle and the day status instead
   */
   if(g_candleStrategy)
   {
      RefreshCandleStrategyPanel();
      SetDashText("VAL_FOOTER_T", TimeToString(TimeCurrent(), TIME_DATE|TIME_MINUTES), colCyan);
      SetDashText("VAL_NEWS", NextNewsText());
      ChartRedraw(0);
      return;
   }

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
   SetDashText("VAL_NEWS", NextNewsText());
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
   double maxAllowedSpread = MathMax((double)g_maxSpreadPoints, (atr[0] / _Point) * 0.08);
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
   TimeToStruct(ReferenceTime(), dt);
   if(InpTradeStartHour < InpTradeEndHour)
      return (dt.hour >= InpTradeStartHour && dt.hour < InpTradeEndHour);
   return (dt.hour >= InpTradeStartHour || dt.hour < InpTradeEndHour);
}

//+------------------------------------------------------------------+
//| Draw the box on the chart                                        |
//+------------------------------------------------------------------+
void DrawBoxOnChart(BreakoutBox &box)
{
   //--- 1. Session start from the box end and the session length
   int startH = InpAsiaStartHour, endH = InpAsiaEndHour;
   if(box.label == "LONDON")  { startH = InpLondonStartHour; endH = InpLondonEndHour; }
   else if(box.label == "US") { startH = InpUSStartHour;     endH = InpUSEndHour; }
   if(box.endTime <= 0 || endH <= startH) return;
   datetime boxStart = box.endTime - (endH - startH) * 3600;

   //--- 2. Breakout levels run until the end of the trading window
   datetime levelEnd = boxStart - startH * 3600 + InpTradeEndHour * 3600;
   if(levelEnd <= box.endTime) levelEnd = box.endTime + 6 * 3600;

   //--- 3. Box rectangle and the two levels, one set per day
   string tag = "NX_BOX_" + TimeToString(boxStart, TIME_DATE);
   DrawChartObject(tag + "_RECT", OBJ_RECTANGLE, boxStart, box.high, box.endTime, box.low, InpBoxFillColor, STYLE_SOLID, true);
   DrawChartObject(tag + "_HIGH", OBJ_TREND, box.endTime, box.high, levelEnd, box.high, InpBoxHighColor, STYLE_DASH, false);
   DrawChartObject(tag + "_LOW",  OBJ_TREND, box.endTime, box.low,  levelEnd, box.low,  InpBoxLowColor,  STYLE_DASH, false);

   //--- 4. Remove boxes older than the history limit
   datetime limit = TimeCurrent() - InpBoxHistoryDays * 86400;
   for(int i = ObjectsTotal(0, 0, -1) - 1; i >= 0; i--)
   {
      string name = ObjectName(0, i, 0, -1);
      if(StringFind(name, "NX_BOX_") == 0 && (datetime)ObjectGetInteger(0, name, OBJPROP_TIME, 0) < limit)
         ObjectDelete(0, name);
   }
}

//+------------------------------------------------------------------+
//| Create or move a chart rectangle / trend line                    |
//+------------------------------------------------------------------+
void DrawChartObject(string name, ENUM_OBJECT type, datetime t1, double p1, datetime t2, double p2, color col, ENUM_LINE_STYLE style, bool fill)
{
   if(ObjectFind(0, name) < 0) ObjectCreate(0, name, type, 0, t1, p1, t2, p2);
   ObjectMove(0, name, 0, t1, p1);
   ObjectMove(0, name, 1, t2, p2);
   ObjectSetInteger(0, name, OBJPROP_COLOR, col);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, name, OBJPROP_FILL, fill);
   ObjectSetInteger(0, name, OBJPROP_BACK, fill);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
}

//+------------------------------------------------------------------+
//| True when every indicator handle has its full history           |
//| (checked once at start, then trading is enabled)                 |
//+------------------------------------------------------------------+
bool IndicatorsReady()
{
   //--- 1. Range Filter warm-up on the signal timeframe
   if(!HandleReady(hATR_RF, InpRF_Period + InpRF_WarmupBars)) return false;

   //--- 2. Filters and the candle strategy ATR
   if(!HandleReady(hATR_Fast, 6))                              return false;
   if(!HandleReady(hATR_H1, 15))                               return false;
   if(!HandleReady(hADX_Regime, 2 * InpRegime_Period + 1))     return false;
   if(hEMA_D1_Slow != INVALID_HANDLE && !HandleReady(hEMA_D1_Slow, InpMacroD1_SlowEMA + 1)) return false;
   if(g_candleStrategy && !HandleReady(hVolATR, InpVolATRPeriod + 1)) return false;
   if(!HandleReady(hCK_ATR, InpCK_P + InpCK_Q + 2))           return false;
   if(!HandleReady(hRevRSI, InpRevRSI_Period + 2))            return false;
   if(!HandleReady(hRegimeATR_D1, InpVolRegimeATRPeriod + InpVolRegimeAvgDays + 1)) return false;
   if(!HandleReady(hDailyVolATR, InpDailyVolATRPeriod + 2))   return false;
   return true;
}

//+------------------------------------------------------------------+
//| One indicator handle is calculated on at least barsNeeded bars   |
//| (an invalid handle is treated as not used)                       |
//+------------------------------------------------------------------+
bool HandleReady(int handle, int barsNeeded)
{
   if(handle == INVALID_HANDLE) return true;

   /*
      The strategy tester only recalculates an indicator when its buffer
      is read: request the last value so that BarsCalculated follows the
      new bars (otherwise a handle never read stays stuck at its first count)
   */
   double probe[];
   CopyBuffer(handle, 0, 0, 1, probe);
   return (BarsCalculated(handle) >= barsNeeded);
}

//+------------------------------------------------------------------+
//| Terminal global variable name for one saved value               |
//| (unique per account, symbol and magic number)                    |
//+------------------------------------------------------------------+
string StateKey(string name)
{
   return StringFormat("NX_%I64d_%s_%I64u_%s", AccountInfoInteger(ACCOUNT_LOGIN), _Symbol, InpMagicNumber, name);
}

//+------------------------------------------------------------------+
//| Save the risk references that must survive a restart             |
//| (not used in the strategy tester)                                |
//+------------------------------------------------------------------+
void SaveState()
{
   if(MQLInfoInteger(MQL_TESTER)) return;
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   GlobalVariableSet(StateKey("Day"),        dt.year * 1000 + dt.day_of_year);
   GlobalVariableSet(StateKey("DayBalance"), dailyStartRef);
   GlobalVariableSet(StateKey("DayEquity"),  dailyStartEqu);
   GlobalVariableSet(StateKey("Peak"),       g_maxPeakEquity);
   GlobalVariableSet(StateKey("StartBal"),   initialBalance);
   GlobalVariableSet(StateKey("Stopped"),    globalStopHit ? 1.0 : 0.0);
}

//+------------------------------------------------------------------+
//| Rebuild the EA state after a restart or a VPS migration          |
//| from saved values, today's history and the open positions        |
//+------------------------------------------------------------------+
void RestoreState()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   bool tester = (bool)MQLInfoInteger(MQL_TESTER);

   /*
      1. Saved risk references: starting balance, equity peak, max DD
         stop and, for the same day, the daily DD reference
   */
   if(!tester && GlobalVariableCheck(StateKey("Peak")))
   {
      initialBalance  = GlobalVariableGet(StateKey("StartBal"));
      g_maxPeakEquity = MathMax(g_maxPeakEquity, GlobalVariableGet(StateKey("Peak")));
      globalStopHit   = (GlobalVariableGet(StateKey("Stopped")) > 0.5);
      if((int)GlobalVariableGet(StateKey("Day")) == dt.year * 1000 + dt.day_of_year)
      {
         dailyStartRef = GlobalVariableGet(StateKey("DayBalance"));
         dailyStartEqu = GlobalVariableGet(StateKey("DayEquity"));
         lastDayOfYear = dt.day_of_year;
      }
      if(globalStopHit) g_engineState = "STOPPED (Target Max DD)";
   }

   /*
      2. Today's deals of this EA: trade count, closed P&L, last entry
   */
   dt.hour = 0; dt.min = 0; dt.sec = 0;
   datetime dayStart = StructToTime(dt);
   int restoredEntries = 0;
   if(!tester && HistorySelect(dayStart, TimeCurrent() + 60))
   {
      double closedPnL = 0.0;
      for(int i = 0; i < HistoryDealsTotal(); i++)
      {
         ulong ticket = HistoryDealGetTicket(i);
         if(HistoryDealGetInteger(ticket, DEAL_MAGIC) != (long)InpMagicNumber) continue;
         if(HistoryDealGetString(ticket, DEAL_SYMBOL) != _Symbol)               continue;
         long entry = HistoryDealGetInteger(ticket, DEAL_ENTRY);
         if(entry == DEAL_ENTRY_IN)
         {
            restoredEntries++;
            datetime t = (datetime)HistoryDealGetInteger(ticket, DEAL_TIME);
            if(t > lastTradeTime)
            {
               lastTradeTime     = t;
               lastEntryTime     = t;
               g_restoredBoxSide = (HistoryDealGetInteger(ticket, DEAL_TYPE) == DEAL_TYPE_BUY) ? 1 : -1;
            }
         }
         else if(entry == DEAL_ENTRY_OUT)
            closedPnL += HistoryDealGetDouble(ticket, DEAL_PROFIT) + HistoryDealGetDouble(ticket, DEAL_SWAP)
                       + HistoryDealGetDouble(ticket, DEAL_COMMISSION);
      }
      if(restoredEntries > 0 || closedPnL != 0.0)
      {
         dailyTradesCnt      = restoredEntries;
         dailyClosedPnL      = closedPnL;
         g_restoredBoxTrades = restoredEntries;
      }
   }

   /*
      3. Open positions of this EA: basket side, grid level and the
         primary stop used by the grid and the trailing logic
   */
   int      openCount  = 0;
   datetime firstOpen  = 0;
   datetime lastOpen   = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!posInfo.SelectByIndex(i) || posInfo.Magic() != InpMagicNumber || posInfo.Symbol() != _Symbol) continue;
      openCount++;
      int side = (posInfo.PositionType() == POSITION_TYPE_BUY) ? 1 : -1;
      currentBasketSide = side;
      lastEntrySide     = side;
      if(firstOpen == 0 || posInfo.Time() < firstOpen)
      {
         firstOpen      = posInfo.Time();
         primarySLPrice = posInfo.StopLoss();
         primarySLDist  = (posInfo.StopLoss() > 0) ? MathAbs(posInfo.PriceOpen() - posInfo.StopLoss()) : 0.0;
         primaryLotSize = posInfo.Volume();
      }
      if(posInfo.Time() >= lastOpen)
      {
         lastOpen            = posInfo.Time();
         lastLevelEntryPrice = posInfo.PriceOpen();
      }
   }
   currentGridLevel = openCount;

   //--- 4. Report and save the current references
   if(!tester)
   {
      PrintFormat("State restored: %d open position(s), %d trade(s) today, closed P&L %.2f, peak equity %.2f%s",
                  openCount, dailyTradesCnt, dailyClosedPnL, g_maxPeakEquity, globalStopHit ? ", MAX DD STOP ACTIVE" : "");
      SaveState();
   }
}

//+------------------------------------------------------------------+
//| Market regime: last closed daily ATR against its average         |
//| True when the filter is off or the market is volatile enough     |
//+------------------------------------------------------------------+
bool IsVolatileRegime()
{
   if(!InpUseVolRegime || hRegimeATR_D1 == INVALID_HANDLE) return true;

   /*
      Daily ATR of yesterday versus the mean of the previous N days
   */
   double atr[];
   ArraySetAsSeries(atr, true);
   int needed = InpVolRegimeAvgDays + 1;
   if(CopyBuffer(hRegimeATR_D1, 0, 1, needed, atr) < needed) return false;

   double sum = 0.0;
   for(int i = 1; i < needed; i++) sum += atr[i];
   double average = sum / InpVolRegimeAvgDays;
   if(average <= 0.0) return false;

   g_regimeRatio = atr[0] / average;
   return (g_regimeRatio >= InpVolRegimeMinRatio);
}

//+------------------------------------------------------------------+
//| True on US CPI or FOMC days when the matching option is on       |
//| (built-in dates, plus the live MT5 calendar outside the tester)  |
//+------------------------------------------------------------------+
bool IsSkippedNewsDay()
{
   if(!InpSkipCPIDays && !InpSkipFOMCDays) return false;

   //--- 1. Cache the answer for the current server day
   static int  cachedKey    = 0;
   static bool cachedResult = false;
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   int key = dt.year * 10000 + dt.mon * 100 + dt.day;
   if(key == cachedKey) return cachedResult;

   /*
      2. Today is skipped when a CPI / FOMC day falls between
         N trading days after today and N trading days before today
   */
   datetime today = TimeCurrent() - (dt.hour * 3600 + dt.min * 60 + dt.sec);
   bool skip = false;
   for(int shift = -MathMax(0, InpNewsDaysAfter); shift <= MathMax(0, InpNewsDaysBefore) && !skip; shift++)
      skip = IsNewsDay(ShiftTradingDays(today, shift));

   cachedKey    = key;
   cachedResult = skip;
   if(skip) PrintFormat("CPI / FOMC day window %d: no new trade today", key);
   return skip;
}

//+------------------------------------------------------------------+
//| True when the yyyymmdd key is in the date list                   |
//| (lists are short: a linear scan is enough)                       |
//+------------------------------------------------------------------+
bool DateInList(const int &list[], int key)
{
   for(int i = 0; i < ArraySize(list); i++)
      if(list[i] == key) return true;
   return false;
}

//+------------------------------------------------------------------+
//| True when the day is a CPI or FOMC day for the active options    |
//| (built-in dates, plus the live MT5 calendar outside the tester)  |
//+------------------------------------------------------------------+
bool IsNewsDay(datetime dayStart)
{
   MqlDateTime dt;
   TimeToStruct(dayStart, dt);
   int key = dt.year * 10000 + dt.mon * 100 + dt.day;
   if(InpSkipCPIDays  && DateInList(g_cpiDates, key))  return true;
   if(InpSkipFOMCDays && DateInList(g_fomcDates, key)) return true;

   if(!InpUseLiveCalendar || MQLInfoInteger(MQL_TESTER)) return false;
   if(InpSkipCPIDays  && CalendarHasEventOn(dayStart, "cpi", ""))                       return true;
   if(InpSkipFOMCDays && CalendarHasEventOn(dayStart, "fomc", "interest-rate-decision")) return true;
   return false;
}

//+------------------------------------------------------------------+
//| Move a day start by N trading days (weekends skipped)            |
//| Negative shift goes back in time                                 |
//+------------------------------------------------------------------+
datetime ShiftTradingDays(datetime dayStart, int shift)
{
   datetime day  = dayStart;
   int      step = (shift >= 0) ? 1 : -1;
   for(int moved = 0; moved < MathAbs(shift); )
   {
      day += step * 86400;
      MqlDateTime dt;
      TimeToStruct(day, dt);
      if(dt.day_of_week != 0 && dt.day_of_week != 6) moved++;
   }
   return day;
}

//+------------------------------------------------------------------+
//| True when a high impact US event of that day has a code with     |
//| codeA or codeB (event codes do not depend on terminal language)  |
//+------------------------------------------------------------------+
bool CalendarHasEventOn(datetime dayStart, string codeA, string codeB)
{
   MqlCalendarValue values[];
   int count = CalendarValueHistory(values, dayStart, dayStart + 86400, "US", "USD");
   for(int i = 0; i < count; i++)
   {
      MqlCalendarEvent ev;
      if(!CalendarEventById(values[i].event_id, ev) || ev.importance != CALENDAR_IMPORTANCE_HIGH) continue;
      string code = ev.event_code;
      StringToLower(code);
      if(StringFind(code, codeA) >= 0) return true;
      if(codeB != "" && StringFind(code, codeB) >= 0) return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Dashboard block of the candle strategies (reversion / impulse)   |
//| Trigger size, last candle size, daily trades and news day        |
//+------------------------------------------------------------------+
void RefreshCandleStrategyPanel()
{
   color colCyan  = g_colAccent;               // same palette as the main dashboard
   color colMuted = g_colMuted;
   color colLime  = g_colPositive;
   color colRed   = g_colNegative;

   //--- 1. Section and row titles for this strategy
   SetDashText("SEC_BOX",     g_candleLabel + " STATUS", colCyan);
   SetDashText("LBL_BOX_RNG", "Trigger size", colMuted);
   SetDashText("LBL_BOX_ATR", "Last candle", colMuted);
   SetDashText("LBL_REGIME",  "Trades today", colMuted);
   SetDashText("LBL_MACRO",   "CPI/FOMC day", colMuted);

   /*
      2. Trigger = candle range threshold in ATR, compared with the
         last closed candle of the signal timeframe
   */
   double atr[];
   ArraySetAsSeries(atr, true);
   double atrValue = (hVolATR != INVALID_HANDLE && CopyBuffer(hVolATR, 0, 1, 1, atr) > 0) ? atr[0] : 0.0;
   double trigger  = atrValue * g_volDevFactor;
   double range    = iHigh(_Symbol, InpVolTF, 1) - iLow(_Symbol, InpVolTF, 1);

   if(trigger > 0.0)
   {
      SetDashText("VAL_BOX_RNG", StringFormat("%.1f (%.1f x ATR %.1f)", trigger, g_volDevFactor, atrValue), colCyan);
      SetDashText("VAL_BOX_ATR", StringFormat("%.1f (%.2fx trigger)", range, range / trigger), (range >= trigger) ? colLime : colMuted);
   }
   else
   {
      SetDashText("VAL_BOX_RNG", "--", colMuted);
      SetDashText("VAL_BOX_ATR", "--", colMuted);
   }

   //--- 3. Daily quota and skipped news day
   SetDashText("VAL_REGIME", StringFormat("%d / %d", dailyTradesCnt, InpVolMaxTradesPerDay),
               (dailyTradesCnt >= InpVolMaxTradesPerDay) ? colRed : colCyan);
   bool newsDay = IsSkippedNewsDay();
   SetDashText("VAL_MACRO", newsDay ? "YES - no new trade" : "No", newsDay ? colRed : colLime);
}
