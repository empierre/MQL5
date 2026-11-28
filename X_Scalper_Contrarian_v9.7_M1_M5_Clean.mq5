//+------------------------------------------------------------------+
//|                         X_Scalper_Contrarian_v9.7_M1_M5_Clean.mq5
//|                                   X-SCALPER : Contrarian Scalper |
//|      Licensed under GNU Affero General Public License v3.0       |
//|   v9.7: Explicit MODE 1 & MODE 5 Only + OB/iFVG, MSNR & Gann     |
//+------------------------------------------------------------------+
#property copyright "X-SCALPER : Contrarian Scalper"
#property version   "9.70"
#property description "X-SCALPER v9.7 : Purged Modes 2-4 | Explicit MODE 1 & MODE 5 Only + Zone Engines (OB+iFVG, Full Malaysian SNR, Gann Swing+Engulfing)"
#property strict

#include <Trade\Trade.mqh>
CTrade trade;

//====================================================================
// EXPLICIT STRATEGY MODES : ONLY MODE 1 & MODE 5
//====================================================================
enum ENUM_STRATEGY_MODE
{
   MODE_1_PURE_SEPT_NOV      = 0, // MODE 1: Pure Linear Master All-Year (Impulse=2, 320p/260p/75s)
   MODE_5_AUTO_SEASON_HYBRID = 1  // MODE 5: Master Hybrid (Mode 1 Jan-Mar15 & Sep-Dec + ADM 12:43 .SET Mar16-Aug)
};

//====================================================================
// ZONE ENGINES : WHERE MODE 1 / MODE 5 IS ALLOWED TO SCALP
//====================================================================
enum ENUM_ZONE_ENGINE_MODE
{
   ZONE_MODE_0_BASELINE_NO_ZONES    = 0, // 0: Baseline (No Zone Filter - Pure Timing Mode 1 / Mode 5)
   ZONE_MODE_1_OB_AND_IFVG          = 1, // 1: iFVG + Order Blocks (M5/M15 OB + M1/M5 iFVG) -> Scalp in Zone
   ZONE_MODE_2_MALAYSIAN_SNR_FULL   = 2, // 2: Full Malaysian SNR (Fresh + Historical + SBR/RBS + Body Focus) -> Scalp in Zone
   ZONE_MODE_3_GANN_SWING_ENGULFING = 3, // 3: Gann Swing Chart + Engulfing Bounce -> Scalp in Zone
   ZONE_MODE_4_ALL_3_UNIFIED        = 4  // 4: UNIFIED (OB+iFVG OR Malaysian SNR OR Gann+Engulfing) -> Scalp in Zone
};

enum ENUM_SESSION_SCOPE
{
   SCOPE_ALL_DEFAULT            = 0, // 0: Default Mode Schedule
   SCOPE_ASIA_NIGHT_ONLY        = 1, // 1: ASIA NIGHT ONLY (01:15 - 08:00 Server)
   SCOPE_DAY_SESSIONS_ONLY      = 2, // 2: DAY SESSIONS ONLY (08:15 - 22:30 Server, No Asia Night)
   SCOPE_HYBRID_ASIA_AND_US     = 3  // 3: HYBRID ASIA NIGHT + US SESSION ONLY
};

enum ENUM_OFFSET_REFERENCE
{
   OFFSET_FROM_CONFIRM_PRICE = 0, // Offset from Pullback Confirmation Price
   OFFSET_FROM_EXTREME_PEAK  = 1  // Offset from Local High / Low Extreme (Peak Retest)
};

enum ENUM_LOT_MODE
{
   LOT_MODE_FIXED_LOT        = 0, // Fixed Lot (Uses InpLotSize)
   LOT_MODE_FIXED_RISK_USD   = 1, // Fixed Risk in USD (Uses InpFixedRiskUSD)
   LOT_MODE_AUTOMATIC_RISK   = 2  // Automatic Risk % (Scales with Balance/Equity)
};

enum ENUM_RISK_BASE
{
   RISK_BASE_BALANCE         = 0, // Account Balance
   RISK_BASE_EQUITY          = 1, // Account Equity
   RISK_BASE_LOWER_OF_BOTH   = 2  // Lower of Balance or Equity (Conservative)
};

enum ENUM_ACTIVE_REGIME
{
   REGIME_STANDARD_TIMING    = 0, // Standard Zone Match
   REGIME_POCKET_BOOSTER     = 1  // Multi-Zone / HTF Confluence Booster
};

enum ENUM_MSNR_TYPE
{
   MSNR_FRESH_AV             = 0, // Fresh A/V Body Level (Unmitigated)
   MSNR_HISTORICAL_AV        = 1, // Historical Multi-Touch Body Level
   MSNR_SBR_RBS_FLIP         = 2, // SBR (Support Become Res) / RBS (Res Become Sup)
   MSNR_BODY_GAP_MISS        = 3  // Body-to-Wick Gap / Miss Level
};

struct OrderBlockZone
{
   double   top;
   double   bot;
   bool     isBearish;   // true = Bearish Supply OB (for SELL), false = Bullish Demand OB (for BUY)
   bool     isM15;       // true = M15 OB, false = M5 OB
   datetime formedTime;
};

struct MalaysianSNRZone
{
   double         bodyPrice;
   double         wickExtreme;
   bool           isResistance; // true = Resistance (for SELL), false = Support (for BUY)
   bool           isHTF;        // true = H1/H4, false = M15
   ENUM_MSNR_TYPE snrType;
   int            touchCount;
   datetime       formedTime;
};

struct GannSwingZone
{
   double   swingPrice;
   double   bodyEdge;
   bool     isSwingHigh; // true = Gann Swing Peak (Resistance/RBS), false = Gann Swing Trough (Support/SBR)
   bool     isBrokenFlip;// true = Broken Gann level acting as SBR/RBS bounce zone
   bool     isM15;
   datetime formedTime;
};

struct MonthlyStatsRecord
{
   int      year;
   int      month;
   double   startBalance;
   double   endBalance;
   double   peakBalance;
   double   maxBalDD_USD;
   double   maxBalDD_Pct;
   double   peakEquity;
   double   maxEqDD_USD;
   double   maxEqDD_Pct;
   int      totalPositions;
   int      winPositions;
   int      lossPositions;
   int      buyPositions;
   int      sellPositions;
   double   grossProfitUSD;
   double   grossLossUSD;
   double   largestWinUSD;
   double   largestLossUSD;
   int      maxConsecWins;
   int      maxConsecLosses;
   int      curConsecWins;
   int      curConsecLosses;
   long     totalHoldSec;
   int      dailyHaltsCount;
   bool     printedRealtime;
};

//====================================================================
// 0. MASTER STRATEGY ENGINE (MODE 1 vs MODE 5) & ZONE SELECTOR
//====================================================================
input group "=== 0. MASTER STRATEGY (MODE 1 / MODE 5) & ZONE ENGINE ==="
input ENUM_STRATEGY_MODE    InpStrategyMode           = MODE_5_AUTO_SEASON_HYBRID;   // >>> SELECT STRATEGY (0 = MODE 1 All-Year, 1 = MODE 5 Hybrid) <<<
input ENUM_ZONE_ENGINE_MODE InpZoneEngineMode         = ZONE_MODE_1_OB_AND_IFVG;     // >>> SELECT ZONE ENGINE (0=None, 1=OB+iFVG, 2=Full MSNR, 3=Gann+Engulf, 4=All 3) <<<
input ENUM_SESSION_SCOPE    InpSessionScope           = SCOPE_DAY_SESSIONS_ONLY;     // >>> SESSION SCOPE (2=Day Only No Asia, 0=Default, 1=Asia Only) <<<
input bool                  InpAutoAdaptDigits        = true;  // Auto-adapt 2D/3D (1 pt = $0.01 on XAUUSD)
input bool                  InpEnableSell             = true;  // Enable SELL setups
input bool                  InpEnableBuy              = true;  // Enable BUY setups

//====================================================================
// 0A. ZONE ENGINE 1 : ORDER BLOCKS (M5/M15) + iFVG (M1/M5)
//====================================================================
input group "=== 0A. [ZONE ENGINE 1] Order Blocks (M5/M15) + iFVG Settings ==="
input int                   InpOB_LookbackM5          = 48;    // [Order Blocks] M5 Lookback bars (48 bars = 4h)
input int                   InpOB_LookbackM15         = 48;    // [Order Blocks] M15 Lookback bars (48 bars = 12h)
input int                   InpOB_MinDisplacementPts  = 160;   // [Order Blocks] Min displacement after OB candle (160 pts)
input int                   InpOB_ZoneBufferPts       = 30;    // [Order Blocks] Capture buffer around OB Top/Bottom (30 pts)
input int                   InpIFVG_MinGapPts         = 8;     // [iFVG] Min M1/M5 Fair Value Gap / Inversion size (8 pts)
input int                   InpIFVG_LookbackBars      = 12;    // [iFVG] M1 lookback bars for FVG & Inversion (12 bars)
input bool                  InpOB_RequireBothOBAndIFVG= false; // [Engine 1] FALSE = OB Zone OR iFVG | TRUE = Strict OB AND iFVG

//====================================================================
// 0B. ZONE ENGINE 2 : FULL MALAYSIAN SNR (FRESH, HIST, SBR/RBS, BODY)
//====================================================================
input group "=== 0B. [ZONE ENGINE 2] Full Malaysian SNR (Fresh/Hist/SBR/RBS) ==="
input bool                  InpMSNR_UseFreshLevels    = true;  // [Malaysian SNR] Include Fresh Unmitigated A/V Body Levels
input bool                  InpMSNR_UseHistorical     = true;  // [Malaysian SNR] Include Historical Multi-Touch Body Levels
input bool                  InpMSNR_UseSBR_RBS        = true;  // [Malaysian SNR] Include SBR (Sup->Res) & RBS (Res->Sup) Flip Zones!
input bool                  InpMSNR_UseBodyGapMiss    = true;  // [Malaysian SNR] Include Body-to-Wick Gap / Miss Levels
input bool                  InpMSNR_RequireBodyFocus  = true;  // [Malaysian SNR] Body Focus: M1/M5 candle bodies must respect SNR Body!
input int                   InpMSNR_LookbackM15       = 80;    // [Malaysian SNR] M15 Lookback bars (80 bars = 20h)
input int                   InpMSNR_LookbackH1        = 60;    // [Malaysian SNR] H1 Lookback bars (60 bars = 2.5 days)
input int                   InpMSNR_ZoneTolerancePts  = 32;    // [Malaysian SNR] Capture tolerance around Body Level (32 pts)
input int                   InpMSNR_MinSwingReactPts  = 85;    // [Malaysian SNR] Min reaction from A/V vertex to validate SNR (85 pts)

//====================================================================
// 0C. ZONE ENGINE 3 : GANN SWING CHART + ENGULFING BOUNCE
//====================================================================
input group "=== 0C. [ZONE ENGINE 3] Gann Swing Chart + Engulfing Settings ==="
input int                   InpGann_ConsecBars        = 2;     // [Gann Swing] Consecutive HH/HL or LH/LL bars to flip Gann Tendency (2)
input int                   InpGann_LookbackM5        = 60;    // [Gann Swing] M5 bars to build Gann Swing Tops/Bottoms (60 bars)
input int                   InpGann_LookbackM15       = 48;    // [Gann Swing] M15 bars to build Major Gann Swings (48 bars)
input int                   InpGann_ZoneBufferPts     = 35;    // [Gann Swing] Bounce capture zone around Gann Swing Peak/Trough (35p)
input bool                  InpGann_RequireEngulfing  = true;  // [Gann Swing] Require Bullish/Bearish Engulfing (M1 or M5) on Zone Bounce!
input int                   InpGann_MinEngulfBodyPts  = 12;    // [Gann Swing] Min body size of the Engulfing candle (12 pts)

input group "=== 0D. US STABILIZATION DELAYS & RED NEWS DAYS (CPI / PPI / FOMC) ==="
input bool                  InpUseUSMacroSettleDelay  = true;  // Stabilize after 14h30 Paris (08:30 ET) US Macro Releases
input int                   InpUSMacroPreBlockMin     = 2;     // Pause X min BEFORE 14h30 Paris / 08:30 ET (2 min -> 14h28)
input int                   InpUSMacroSettleMinutes   = 15;    // Wait X min AFTER 14h30 Paris / 08:30 ET (15 min -> resumes 14h45!)
input bool                  InpUseUSOpenSettleDelay   = true;  // Stabilize after 15h30 Paris (09:30 ET) Wall Street Cash Open
input int                   InpUSOpenPreBlockMin      = 2;     // Pause X min BEFORE 15h30 Paris / 09:30 ET (2 min -> 15h28)
input int                   InpUSOpenSettleMinutes    = 4;     // Wait X min AFTER 15h30 Paris / 09:30 ET (4 min -> resumes 15h34!)
input bool                  InpAvoidMajorUSRedNewsDays= true;  // >>> Skip Trading on US CPI, PPI & FOMC Days (Works in Tester & Live!) <<<
input bool                  InpAvoidDayBeforeRedNews  = false; // >>> Also Skip the Day BEFORE (J-1) US CPI, PPI & FOMC <<<
input bool                  InpFilterCPI_Days         = true;  // Include US CPI Days in Red News Filter
input bool                  InpFilterPPI_Days         = true;  // Include US PPI Days in Red News Filter
input bool                  InpFilterFOMC_Days        = true;  // Include FOMC (Fed Rate Decision) Days in Red News Filter

//====================================================================
// 1. MODE 1 CORE PARAMETERS (SCALPING INSIDE ACTIVE ZONES)
//====================================================================
input group "=== 1. [MODE 1 & MODE 5] Core Impulse -> Pullback -> Hold -> Retest ==="
input int                   InpMinImpulsePts          = 320;   // [Mode 1 Standard] Minimum impulse amplitude (320 pts)
input bool                  InpAllowZonePocketSetups  = false; // [In Strong Zone] Allow 265p Impulse / 215p Pullback (False = Strict 320p/260p)
input int                   InpZonePocketImpulsePts   = 265;   // [In Strong Zone] Min impulse if Pocket enabled (265p)
input int                   InpZonePocketPullbackPts  = 215;   // [In Strong Zone] Min pullback if Pocket enabled (215p)
input int                   InpImpulseLookbackBars    = 2;     // [Mode 1] Impulse lookback bars (2 = Winning Linear Curve!)
input int                   InpPullbackConfirmPts     = 260;   // [Mode 1 Standard] Required pullback from High/Low (260 pts)
input int                   InpPullbackWindowPts      = 85;    // [Mode 1] Pullback capture window above ConfirmPts (85 pts)
input int                   InpHoldSeconds            = 75;    // [Mode 1] Hold duration without breaking High/Low (75s)
input int                   InpTriggerOffsetPts       = 10;    // [Mode 1] Retest zone offset from extreme (10 pts)
input ENUM_OFFSET_REFERENCE InpOffsetMode             = OFFSET_FROM_EXTREME_PEAK; // [Mode 1] 1 = Offset from Extreme Peak
input bool                  InpRequireRejection       = true;  // [Mode 1] Require confirmed rejection from zone
input int                   InpRejectConfirmPts       = 18;    // [Mode 1] Standard rejection pullback to fire entry (18 pts)
input int                   InpBreakoutCancelPts      = 2;     // [Mode 1] Max breakout tolerance beyond High/Low (2 pts)
input int                   InpMinPeakCushionPts      = 2;     // [Mode 1] Minimum cushion before extreme on retest (2 pts)
input int                   InpTriggerExpireSec       = 80;    // [Mode 1] Armed trigger expiration time (80s)
input int                   InpCooldownAfterSLSec     = 20;    // [Mode 1] Cooldown pause after a loss > $5 (20s)
input bool                  InpM1_UseGoldenHours      = true;  // [Mode 1] Filter out Night Stop-Hunts (01h-08h15) & US Open Shock
input int                   InpM1_StartServerHour     = 8;     // [Mode 1] Golden Hours Start Server Hour (08:15 FTMO)
input int                   InpM1_StartServerMin      = 15;    // [Mode 1] Golden Hours Start Server Minute (15)
input bool                  InpM1_PauseUSOpenShock    = true;  // [Mode 1] Pause during 15:10 - 16:35 Server Time US Open Shock
input bool                  InpM1_UsePeakBreakoutCut  = false; // [Mode 1] FALSE = Winning Linear Config

//====================================================================
// 2. MODE 1 EXIT & STOP LOSS PARAMETERS
//====================================================================
input group "=== 2. [MODE 1 & MODE 5] Stop Loss, Progressive BE & Trailing Stop ==="
input int                   InpStopLossPoints         = 320;   // [Mode 1] Hard Stop Loss for Lot Sizing (320 Points)
input int                   InpTakeProfitPoints       = 1000;  // [Mode 1] Hard Take Profit (1000 Points)
input bool                  InpUseSafetyLock          = true;  // [Mode 1] Enable Safety Lock (+65p -> +18p)
input int                   InpSafetyTriggerPts       = 65;    // [Mode 1] Safety Lock activation profit (65 Points)
input int                   InpSafetyOffsetPts        = 18;    // [Mode 1] Safety Lock locked profit (18 Points)
input bool                  InpUseProgressiveBE       = true;  // [Mode 1] Enable Progressive BE Tiers (L1 / L2 / L3)
input int                   InpBE1TriggerPts          = 60;    // [Mode 1] Tier L1: Activation profit (60 Points)
input int                   InpBE1OffsetPts           = 12;    // [Mode 1] Tier L1: Locked profit (12 Points)
input int                   InpBE2TriggerPts          = 90;    // [Mode 1] Tier L2: Activation profit (90 Points)
input int                   InpBE2OffsetPts           = 55;    // [Mode 1] Tier L2: Locked profit (55 Points)
input bool                  InpM1_UsePartialCloseL2   = false; // [Mode 1] Partial close at L2 (FALSE = Keep 100% lot on winners!)
input double                InpPartialCloseRatio      = 0.30;  // [Mode 1] Partial close ratio if enabled (0.30 = 30%)
input int                   InpBE3TriggerPts          = 90;    // [Mode 1] Tier L3: Activation profit (90 Points)
input int                   InpBE3OffsetPts           = 50;    // [Mode 1] Tier L3: Locked profit (50 Points)
input bool                  InpUseTrailingStop        = true;  // [Mode 1] Enable Autonomous Runner Trailing Stop
input int                   InpTrailStartPts          = 75;    // [Mode 1] Trailing Stop activation profit (75 Points)
input int                   InpTrailingDistPts        = 40;    // [Mode 1] Standard Trailing Stop distance (40 Points)
input int                   InpTrailingStepPts        = 10;    // [Mode 1] Trailing Stop step increment (10 Points)
input bool                  InpUseTightenTrailHighProfit = true; // [Mode 1] Tighten Trailing Distance on Climax Spikes
input int                   InpTightTrailTriggerPts   = 135;   // [Mode 1] Profit threshold to tighten trailing (135 Points)
input int                   InpTightTrailingDistPts   = 22;    // [Mode 1] Tightened Trailing distance on climax (22 Points)
input bool                  InpUseDeepStagnantCut     = true;  // [Mode 1] Deep Stagnant Cut at 90s (-240p, MFE<=35p)
input int                   InpDeepStagnantSec        = 90;    // [Mode 1] Seconds before Deep Stagnant check (90s)
input int                   InpDeepStagnantMaxMFE     = 35;    // [Mode 1] Max MFE for Deep Stagnant Cut (35 pts)
input int                   InpDeepStagnantLossPts    = 240;   // [Mode 1] Loss threshold for Deep Stagnant Cut (240 pts)
input bool                  InpUseStagnantCut         = true;  // [Mode 1] Standard Stagnant Cut at 125s (-95p)
input int                   InpStagnantCutSec         = 125;   // [Mode 1] Max seconds without BE before Stagnant Cut (125s)
input int                   InpStagnantMinLossPts     = 95;    // [Mode 1] Min loss to trigger Stagnant Cut (95 Points)
input int                   InpMaxHoldSeconds         = 0;     // [Mode 1] Global max trade duration (0 = Disabled)
input bool                  InpSkipTimeStopOnBE       = true;  // [Mode 1] Ignore max trade duration if BE is locked

//====================================================================
// 3. MODE 5 SPRING/SUMMER ADM ENGINE (MAR 16 -> AUG 31 : 12:43 .SET)
//====================================================================
input group "=== 3. [MODE 5 ONLY : MAR16-AUG31] ADM 12:43 Winning .SET ==="
input bool                  InpM5_TradeMatinWindow    = true;  // [Mode 5 Mar-Aug] Trade Matin Window (09h00 - 12h00 Paris)
input bool                  InpM5_TradeUSWindow       = true;  // [Mode 5 Mar-Aug] Trade US Window (15h34 - 18h00 Paris)
input bool                  InpM5_TradeSoirWindow     = true;  // [Mode 5 Mar-Aug] Trade Soir Window (19h00 - 21h30 Paris)
input int                   InpM5_OpenSettleSeconds   = 100;   // [Mode 5 Mar-Aug] Wait 100s after session open
input int                   InpM5_AsiaMinSessionAmp   = 200;   // [Mode 5 Mar-Aug] Min Amplitude from 01:15 Tokyo Open (200 pts)
input int                   InpM5_MatinMinSessionAmp  = 300;   // [Mode 5 Mar-Aug] Min Amplitude from 09h00 open (300 pts)
input int                   InpM5_USMinSessionAmp     = 280;   // [Mode 5 Mar-Aug] Min Amplitude in US/Soir (280 pts)
input int                   InpM5_DynMinPts           = 40;    // [Mode 5 Mar-Aug] Dynamique: sudden spike >= 40 pts MT5
input int                   InpM5_DynMaxSeconds       = 15;    // [Mode 5 Mar-Aug] Dynamique: spike achieved in <= 15 seconds
input int                   InpM5_MatMinReturnPts     = 65;    // [Mode 5 Mar-Aug] Matelas: fast rejection >= 65 pts MT5
input int                   InpM5_MatMaxSeconds       = 10;    // [Mode 5 Mar-Aug] Matelas: rejection achieved in <= 10 seconds
input int                   InpM5_MinHoldBeforeRetest = 13;    // [Mode 5 Mar-Aug] Min seconds Matelas must hold before Retest (13s)
input bool                  InpM5_RequireBuyAbsorption= true;  // [Mode 5 Mar-Aug] Block falling-knife BUYs without W / Green M1 bar
input bool                  InpM5_BlockBullBearFlags  = true;  // [Mode 5 Mar-Aug] Block continuation flags before entry
input int                   InpM5_MinADMScore         = 4;     // [Mode 5 Mar-Aug] Min Score >= 4/6
input int                   InpM5_Retrace1ScorePts    = 65;    // [Mode 5 Mar-Aug] Internal counter-move for 1/2 score (65p MT5)
input int                   InpM5_Retrace2ScorePts    = 130;   // [Mode 5 Mar-Aug] Internal counter-move for 2/2 score (130p MT5)
input int                   InpM5_RetestZoneOffsetPts = 18;    // [Mode 5 Mar-Aug] Retest capture zone from Blocking Point (18 pts MT5)
input int                   InpM5_EntryRejectPts      = 18;    // [Mode 5 Mar-Aug] Confirmed turn/rejection from Retest Peak to enter (18p)
input int                   InpM5_MaxReturnSpeedPts3s = 17;    // [Mode 5 Mar-Aug KEY!] Cancel order if price rushes >17p in 3s!
input int                   InpM5_LevelLockMinutes    = 3;     // [Mode 5 Mar-Aug KEY!] Lock Blocking Level for 3 min after trade
input int                   InpM5_TriggerExpireSec    = 32;    // [Mode 5 Mar-Aug KEY!] Armed ADM Matelas expiration time (32s)
input int                   InpM5_TakeProfitPts       = 45;    // [Mode 5 Mar-Aug KEY!] Fast Scalp Target: 4.5 pips (45 pts MT5)
input int                   InpM5_StopLossLotPts      = 100;   // [Mode 5 Mar-Aug KEY!] Structural SL for Lot Sizing (100 pts)
input int                   InpM5_TrueInvalidBeyondPts= 20;    // [Mode 5 Mar-Aug KEY!] Cut beyond Blocking Point (20p Bid/Ask, after 18s)
input int                   InpM5_FastBETriggerPts    = 28;    // [Mode 5 Mar-Aug KEY!] Lock +8p BE as soon as price reaches +28 pts
input int                   InpM5_FastBEOffsetPts     = 8;     // [Mode 5 Mar-Aug KEY!] Locked profit at +28p trigger (+8 pts)
input int                   InpM5_MaxTradeDurationSec = 30;    // [Mode 5 Mar-Aug KEY!] Stagnant cut at 30s if losing <= -45 pts

//====================================================================
// 4. DYNAMIC LOT SIZING & MACRO FILTERS
//====================================================================
input group "=== 4. Dynamic Lot Sizing & Macro Filters ==="
input ENUM_LOT_MODE         InpLotMode                = LOT_MODE_AUTOMATIC_RISK; // Lot Sizing Mode (0=Fixed, 1=$ Risk, 2=Auto %)
input double                InpLotSize                = 0.10;  // [Fixed Lot] Base Lot Size
input double                InpFixedRiskUSD           = 32.0;  // [Fixed Risk] Risk amount per trade ($ USD)
input ENUM_RISK_BASE        InpAutoRiskBase           = RISK_BASE_EQUITY; // [Automatic Risk] Calculation Base
input double                InpAutoRiskPercent        = 0.38;  // [Automatic Risk] Base Risk % per trade (0.38%)
input double                InpBoosterRiskPercent     = 0.55;  // [Booster Risk] Risk % on Major Zone Confluence (0.55%)
input bool                  InpDeductOpenPosRisk      = false; // Deduct open positions SL risk (FALSE = Full Lot!)
input bool                  InpCapLotByDailyLoss      = false; // Cap lot by remaining daily loss (FALSE = Never shrink to 0.01 lot!)
input double                InpMinAllowedLot          = 0.01;  // Minimum allowed Lot Size cap
input double                InpMaxAllowedLot          = 5.00;  // Maximum allowed Lot Size cap
input bool                  InpBlockStaircase         = true;  // Block consecutive staircase breakouts
input int                   InpStaircaseWindowSec     = 200;   // Staircase memory window (200s)
input bool                  InpUseTrendDriftFilter    = true;  // Block entries against extreme M15 drift
input int                   InpTrendDriftBars         = 15;    // Drift measurement window (15 M1 Bars)
input int                   InpMaxTrendDriftPts       = 780;   // Max allowed M15 drift (780 pts)
input int                   InpMaxAllowedATRPts       = 355;   // Ceiling M1 ATR (355 Points)
input int                   InpATRPeriod              = 14;    // M1 ATR Period (14)
input int                   InpMinATRPoints           = 70;    // Minimum required ATR to trade (70 Points)
input int                   InpMaxSpreadPoints        = 55;    // [Mode 1] Max allowed Spread at Entry (55 Points)
input int                   InpM5SummerMaxSpreadPts   = 42;    // [Mode 5 Mar-Aug] Max allowed Spread at Entry (42 Points)

//====================================================================
// 5. GLOBAL SESSIONS, NEWS & DAILY LIMITS
//====================================================================
input group "=== 5. Sessions, Red News & Daily Loss Limits ==="
input bool     InpAutoDetectBrokerGMT       = false;    // Auto-detect Broker GMT Offset in Live (False in Tester)
input int      InpBrokerGMTOffset           = 2;        // Manual Broker Base Winter GMT Offset (FTMO = 2)
input bool     InpBrokerFollowsUSDST        = true;     // True if Broker switches DST on US Schedule (FTMO = True)
input int      InpReferenceServerGMTOffset  = 2;        // Reference Session Schedule GMT Offset (Default = 2)
input int      InpDailyResetHour            = 0;        // Daily Balance Reset Hour (0 = Midnight)
input bool     InpUseSessionFilter          = true;     // Enable Tokyo / London / US Session Management
input bool     InpTradeTokyoSession         = true;     // Trade Tokyo / Asian Session (01:15 - 08:00 Server)
input int      InpTokyoStartHour            = 1;        // Tokyo Session Start Hour (01:15 Server)
input int      InpTokyoEndHour              = 8;        // Tokyo Session End Hour (08:00 Server)
input bool     InpTradeLondonSession        = true;     // Trade London / European Session (08:00 - 14:30)
input int      InpLondonStartHour           = 8;        // London Session Start Hour
input int      InpLondonEndHour             = 14;       // London Session End Hour
input bool     InpTradeUSSession            = true;     // Trade New York / US Session (14:30 - 21:00)
input int      InpUSStartHour               = 14;       // US Session Start Hour
input int      InpUSEndHour                 = 21;       // US Session End Hour
input bool     InpTradeLateUSSession        = true;     // Trade Late US Session (21:00 - 22:30)
input bool     InpTradeMonday               = true;     // Trade on Monday
input bool     InpTradeTuesday              = true;     // Trade on Tuesday
input bool     InpTradeWednesday            = true;     // Trade on Wednesday
input bool     InpTradeThursday             = true;     // Trade on Thursday
input bool     InpTradeFriday               = true;     // Trade on Friday
input bool     InpBlockRollover             = true;     // Block 22:30 -> 01:15 Rollover & Asian Open
input bool     InpBlockTopOfHour            = true;     // Block xx:58 -> xx:02 Top-of-Hour Transition
input bool     InpUseNewsFilter             = false;    // Enable Live MqlCalendar Intraday Pause (+/- 30 min)
input int      InpNewsBeforeMin             = 30;       // Pause trading X minutes BEFORE Live Red News
input int      InpNewsAfterMin              = 30;       // Pause trading X minutes AFTER Live Red News
input bool     InpUseDailyLossLimit         = true;     // Enable Hard Daily Loss Circuit Breaker
input double   InpMaxDailyLossUSD           = 190.0;    // Max Daily Loss ($190)
input double   InpMaxDailyLossPercent       = 0.0;      // Max Daily Loss in % of Daily Start Balance (0 = Disabled)
input double   InpDailyLossBufferUSD        = 15.0;     // Safety Buffer before Hard Limit ($15)
input bool     InpUseDailyTarget            = false;    // Enable Daily Profit Target Lock
input double   InpDailyTargetUSD            = 100.0;    // Daily Profit Target ($ USD)
input int      InpMaxDailyTrades            = 0;        // Max Trades per Day (0 = Unlimited)

//====================================================================
// 6. DASHBOARD & MONTHLY PERFORMANCE LOGGING
//====================================================================
input group "=== 6. Graphical Dashboard & Monthly Analytics ==="
input bool     InpLogMonthlyStats           = true;     // >>> Print Monthly Performance Breakdown Table in Journal <<<
input bool     InpExportReportToFile        = true;     // Export readable Monthly Table to MQL5\Files\X_Scalper_Monthly_Report.txt
input bool     InpShowDashboard             = false;    // Show Dashboard on Chart
input int      InpPanelX                    = 15;       // Dashboard X Coordinate
input int      InpPanelY                    = 25;       // Dashboard Y Coordinate
input bool     InpLogPositions              = false;    // Log individual trades in Journal
input bool     InpLogDailyReset             = false;    // Log Daily Reset & GMT Diagnostics
input ulong    InpMagicNumber               = 884411;   // EA Magic Number

//====================================================================
// GLOBAL STATE VARIABLES
//====================================================================
double         g_effPoint                   = 0.01;
int            g_digitsScale                = 1;
int            g_atrHandleM1                = INVALID_HANDLE;

int            g_sellStage                  = 0;
double         g_sellRefHigh                = 0.0;
double         g_sellConfirmPrice           = 0.0;
double         g_sellTriggerLine            = 0.0;
double         g_sellPeakDuringRetest       = 0.0;
datetime       g_sellHoldStart              = 0;
datetime       g_sellArmTime                = 0;
datetime       g_lastSellBar                = 0;
int            g_sellSetupRegime            = REGIME_STANDARD_TIMING;
string         g_sellConfluenceTag          = "STD";

int            g_buyStage                   = 0;
double         g_buyRefLow                  = 0.0;
double         g_buyConfirmPrice            = 0.0;
double         g_buyTriggerLine             = 0.0;
double         g_buyTroughDuringRetest      = 0.0;
datetime       g_buyHoldStart               = 0;
datetime       g_buyArmTime                 = 0;
datetime       g_lastBuyBar                 = 0;
int            g_buySetupRegime             = REGIME_STANDARD_TIMING;
string         g_buyConfluenceTag           = "STD";

//--- 1. Order Block Zones Table (M5 & M15)
#define MAX_OB_ZONES 60
OrderBlockZone    g_obZones[MAX_OB_ZONES];
int               g_obCount                 = 0;
datetime          g_lastOBUpdateM5          = 0;

//--- 2. Full Malaysian SNR Zones Table (Fresh, Historical, SBR/RBS, Gap)
#define MAX_MSNR_ZONES 100
MalaysianSNRZone  g_msnrZones[MAX_MSNR_ZONES];
int               g_msnrCount               = 0;
datetime          g_lastMSNRUpdateM15       = 0;

//--- 3. Gann Swing Chart Zones Table (M5 & M15)
#define MAX_GANN_ZONES 60
GannSwingZone     g_gannZones[MAX_GANN_ZONES];
int               g_gannCount               = 0;
datetime          g_lastGannUpdateM5        = 0;

//--- Mode 5 Spring/Summer ADM Tick Ring Buffer & Session Extreme Tracker
#define TICK_RING_SIZE 150
double         g_tickRingBid[TICK_RING_SIZE];
double         g_tickRingAsk[TICK_RING_SIZE];
datetime       g_tickRingTime[TICK_RING_SIZE];
int            g_tickRingIdx                = 0;
int            g_tickRingCount              = 0;

int            g_m5SessionId                = 0;
double         g_m5SessionOpenPrice         = 0.0;
datetime       g_m5SessionStartTime         = 0;
double         g_m5SessionHigh              = 0.0;
double         g_m5SessionLow               = 0.0;
double         g_m5BlockingHigh             = 0.0;
datetime       g_m5BlockingHighTime         = 0;
double         g_m5BlockingLow              = 0.0;
datetime       g_m5BlockingLowTime          = 0;
double         g_m5LockedHighLevel          = 0.0;
datetime       g_m5LockedHighUntil          = 0;
double         g_m5LockedLowLevel           = 0.0;
datetime       g_m5LockedLowUntil           = 0;

double         g_lastBrokenSellHigh         = 0.0;
datetime       g_lastBrokenSellTime         = 0;
double         g_lastBrokenBuyLow           = 0.0;
datetime       g_lastBrokenBuyTime          = 0;

#define MAX_TRACKED_SLOTS 50
ulong          g_trackedTickets[MAX_TRACKED_SLOTS];
double         g_trackedMFE[MAX_TRACKED_SLOTS];
bool           g_trackedPartialDone[MAX_TRACKED_SLOTS];
double         g_trackedInvalidPrice[MAX_TRACKED_SLOTS];
int            g_trackedOriginEngine[MAX_TRACKED_SLOTS]; // 1 = Mode 1 Linear, 5 = Mode 5 Summer ADM

datetime       g_cooldownUntil              = 0;
datetime       g_currentDayDate             = 0;
double         g_dailyStartBalance          = 0.0;
double         g_dailyStartEquity           = 0.0;
int            g_dailyTradesCount           = 0;
bool           g_dailyLocked                = false;
string         g_dailyLockReason            = "";

bool           g_newsBlocked                = false;
string         g_newsEventName              = "";
datetime       g_lastNewsCheck              = 0;
int            g_effectiveGMTOffset         = 2;
int            g_serverToRefShiftSec        = 0;

MonthlyStatsRecord g_monthStats[36];
int            g_monthCount                 = 0;
int            g_curMonthIdx                = -1;

string         PFX                          = "XSC97_";

//====================================================================
// HARDCODED 2025-2026 US CPI / PPI / FOMC DATES (FOR STRATEGY TESTER)
//====================================================================
int g_usCPIDates[] = {
   20250115, 20250212, 20250312, 20250410, 20250513, 20250611, 20250715, 20250812, 20250910, 20251015, 20251113, 20251210,
   20260114, 20260211, 20260311, 20260414, 20260512, 20260610, 20260714, 20260812, 20260911, 20261014, 20261112, 20261210
};

int g_usPPIDates[] = {
   20250114, 20250213, 20250313, 20250411, 20250515, 20250612, 20250716, 20250814, 20250911, 20251016, 20251114, 20251211,
   20260115, 20260212, 20260312, 20260415, 20260514, 20260611, 20260715, 20260813, 20260910, 20261015, 20261113, 20261211
};

int g_usFOMCDates[] = {
   20250129, 20250319, 20250507, 20250618, 20250730, 20250917, 20251029, 20251210,
   20260128, 20260318, 20260429, 20260617, 20260729, 20260916, 20261028, 20261209
};

bool IsSpringSummerRegimeDate(datetime srvTime)
{
   MqlDateTime dt;
   TimeToStruct(srvTime, dt);
   if(dt.mon == 3 && dt.day >= 16) return true;
   if(dt.mon >= 4 && dt.mon <= 8)  return true;
   return false;
}

bool IsUsingMode5SummerADMNow()
{
   if(InpStrategyMode == MODE_5_AUTO_SEASON_HYBRID && IsSpringSummerRegimeDate(GetNormalizedServerTime()))
      return true;
   return false;
}

string GetActiveEngineDescription()
{
   string sMode = (InpStrategyMode == MODE_1_PURE_SEPT_NOV)
                  ? "MODE 1 (Pure Linear Master All-Year)"
                  : "MODE 5 (Master Hybrid: M1 Win/Aut + ADM 12:43 Spr/Sum)";

   string zMode = "";
   if(InpZoneEngineMode == ZONE_MODE_0_BASELINE_NO_ZONES)         zMode = " + [ZONE 0: No Zones]";
   else if(InpZoneEngineMode == ZONE_MODE_1_OB_AND_IFVG)          zMode = " + [ZONE 1: OB M5/M15 + iFVG]";
   else if(InpZoneEngineMode == ZONE_MODE_2_MALAYSIAN_SNR_FULL)   zMode = " + [ZONE 2: Full Malaysian SNR]";
   else if(InpZoneEngineMode == ZONE_MODE_3_GANN_SWING_ENGULFING) zMode = " + [ZONE 3: Gann Swing + Engulfing]";
   else                                                           zMode = " + [ZONE 4: Unified OB/MSNR/Gann]";

   return sMode + zMode;
}

//+------------------------------------------------------------------+
//|==================================================================|
//| ZONE ENGINE 1 : ORDER BLOCKS (M5 & M15) + iFVG (M1 & M5)         |
//|==================================================================|
//+------------------------------------------------------------------+
void AddOrderBlockZone(double top, double bot, bool isBearish, bool isM15, datetime t)
{
   if(top <= bot || g_obCount >= MAX_OB_ZONES) return;
   for(int i = 0; i < g_obCount; i++)
   {
      if(g_obZones[i].isBearish == isBearish &&
         MathAbs(g_obZones[i].top - top) <= 18.0 * g_effPoint)
      {
         if(isM15) g_obZones[i].isM15 = true;
         return;
      }
   }
   g_obZones[g_obCount].top        = top;
   g_obZones[g_obCount].bot        = bot;
   g_obZones[g_obCount].isBearish  = isBearish;
   g_obZones[g_obCount].isM15      = isM15;
   g_obZones[g_obCount].formedTime = t;
   g_obCount++;
}

void UpdateOrderBlockZones()
{
   MqlRates m5[];
   ArraySetAsSeries(m5, true);
   int needM5 = MathMax(15, InpOB_LookbackM5 + 5);
   if(CopyRates(_Symbol, PERIOD_M5, 0, needM5, m5) < needM5) return;

   if(m5[0].time == g_lastOBUpdateM5) return;
   g_lastOBUpdateM5 = m5[0].time;

   g_obCount = 0;
   double minDisp = InpOB_MinDisplacementPts * g_effPoint;

   MqlRates m15[];
   ArraySetAsSeries(m15, true);
   int needM15 = MathMax(15, InpOB_LookbackM15 + 5);
   if(CopyRates(_Symbol, PERIOD_M15, 0, needM15, m15) >= needM15)
   {
      for(int i = 3; i <= InpOB_LookbackM15 && g_obCount < MAX_OB_ZONES; i++)
      {
         if(m15[i].close >= m15[i].open)
         {
            double dropAfter = m15[i].high - MathMin(m15[i - 1].low, m15[i - 2].low);
            bool fvgCreated  = (m15[i - 2].high < m15[i].low + 10.0 * g_effPoint);
            if(dropAfter >= minDisp * 1.15 && (m15[i - 1].close < m15[i].low || fvgCreated))
            {
               double obTop = m15[i].high;
               double obBot = MathMin(m15[i].open, m15[i].close);
               if(obTop - obBot < 25.0 * g_effPoint) obBot = obTop - 25.0 * g_effPoint;

               bool broken = false;
               for(int k = i - 2; k >= 1; k--)
                  if(m15[k].close > obTop + 15.0 * g_effPoint) { broken = true; break; }
               if(!broken)
                  AddOrderBlockZone(obTop, obBot, true, true, m15[i].time);
            }
         }
         if(m15[i].close <= m15[i].open)
         {
            double rallyAfter = MathMax(m15[i - 1].high, m15[i - 2].high) - m15[i].low;
            bool fvgCreated   = (m15[i - 2].low > m15[i].high - 10.0 * g_effPoint);
            if(rallyAfter >= minDisp * 1.15 && (m15[i - 1].close > m15[i].high || fvgCreated))
            {
               double obBot = m15[i].low;
               double obTop = MathMax(m15[i].open, m15[i].close);
               if(obTop - obBot < 25.0 * g_effPoint) obTop = obBot + 25.0 * g_effPoint;

               bool broken = false;
               for(int k = i - 2; k >= 1; k--)
                  if(m15[k].close < obBot - 15.0 * g_effPoint) { broken = true; break; }
               if(!broken)
                  AddOrderBlockZone(obTop, obBot, false, true, m15[i].time);
            }
         }
      }
   }

   for(int i = 3; i <= InpOB_LookbackM5 && g_obCount < MAX_OB_ZONES; i++)
   {
      if(m5[i].close >= m5[i].open)
      {
         double dropAfter = m5[i].high - MathMin(m5[i - 1].low, m5[i - 2].low);
         if(dropAfter >= minDisp && m5[i - 1].close < m5[i].low)
         {
            double obTop = m5[i].high;
            double obBot = MathMin(m5[i].open, m5[i].close);
            if(obTop - obBot < 20.0 * g_effPoint) obBot = obTop - 20.0 * g_effPoint;

            bool broken = false;
            for(int k = i - 2; k >= 1; k--)
               if(m5[k].close > obTop + 12.0 * g_effPoint) { broken = true; break; }
            if(!broken)
               AddOrderBlockZone(obTop, obBot, true, false, m5[i].time);
            else
               AddOrderBlockZone(obTop, obBot, false, false, m5[i].time);
         }
      }
      if(m5[i].close <= m5[i].open)
      {
         double rallyAfter = MathMax(m5[i - 1].high, m5[i - 2].high) - m5[i].low;
         if(rallyAfter >= minDisp && m5[i - 1].close > m5[i].high)
         {
            double obBot = m5[i].low;
            double obTop = MathMax(m5[i].open, m5[i].close);
            if(obTop - obBot < 20.0 * g_effPoint) obTop = obBot + 20.0 * g_effPoint;

            bool broken = false;
            for(int k = i - 2; k >= 1; k--)
               if(m5[k].close < obBot - 12.0 * g_effPoint) { broken = true; break; }
            if(!broken)
               AddOrderBlockZone(obTop, obBot, false, false, m5[i].time);
            else
               AddOrderBlockZone(obTop, obBot, true, false, m5[i].time);
         }
      }
   }
}

bool CheckM1M5_iFVG(bool isSellSetup, double extremePrice, double curPrice)
{
   int need = MathMax(8, InpIFVG_LookbackBars + 3);
   MqlRates m1[];
   ArraySetAsSeries(m1, true);
   if(CopyRates(_Symbol, PERIOD_M1, 0, need, m1) < need) return false;

   double minGap = InpIFVG_MinGapPts * g_effPoint;

   if(isSellSetup)
   {
      for(int k = 1; k <= InpIFVG_LookbackBars; k++)
      {
         double bullTop = m1[k].low;
         double bullBot = m1[k + 2].high;
         if(bullTop - bullBot >= minGap && (extremePrice - bullTop) <= 160.0 * g_effPoint)
         {
            if(curPrice <= bullTop + 20.0 * g_effPoint && (curPrice < bullBot + 10.0 * g_effPoint || m1[1].close < m1[1].open))
               return true;
         }
         if(k <= 5 && (m1[k + 2].low - m1[k].high) >= minGap)
            return true;
      }
   }
   else
   {
      for(int k = 1; k <= InpIFVG_LookbackBars; k++)
      {
         double bearTop = m1[k + 2].low;
         double bearBot = m1[k].high;
         if(bearTop - bearBot >= minGap && (bearBot - extremePrice) <= 160.0 * g_effPoint)
         {
            if(curPrice >= bearBot - 20.0 * g_effPoint && (curPrice > bearTop - 10.0 * g_effPoint || m1[1].close > m1[1].open))
               return true;
         }
         if(k <= 5 && (m1[k].low - m1[k + 2].high) >= minGap)
            return true;
      }
   }
   return false;
}

bool IsInsideOBAndIFVGZone(bool isSellSetup, double extremePrice, double curPrice, bool &isMajorZoneOut)
{
   isMajorZoneOut = false;
   double buf = InpOB_ZoneBufferPts * g_effPoint;
   bool inOB  = false;

   for(int i = 0; i < g_obCount; i++)
   {
      if(g_obZones[i].isBearish != isSellSetup) continue;
      if(extremePrice >= (g_obZones[i].bot - buf) && extremePrice <= (g_obZones[i].top + buf))
      {
         inOB = true;
         if(g_obZones[i].isM15) isMajorZoneOut = true;
         break;
      }
   }

   bool hasIFVG = CheckM1M5_iFVG(isSellSetup, extremePrice, curPrice);
   if(inOB && hasIFVG) isMajorZoneOut = true;

   if(InpOB_RequireBothOBAndIFVG)
      return (inOB && hasIFVG);
   return (inOB || hasIFVG);
}

//+------------------------------------------------------------------+
//|==================================================================|
//| ZONE ENGINE 2 : FULL MALAYSIAN SNR (FRESH, HIST, SBR/RBS, BODY)  |
//|==================================================================|
//+------------------------------------------------------------------+
void AddMalaysianSNRZone(double bodyPrice, double wickExt, bool isRes, bool isHTF, ENUM_MSNR_TYPE sType, int touches, datetime t)
{
   if(bodyPrice <= 0.0 || g_msnrCount >= MAX_MSNR_ZONES) return;
   for(int i = 0; i < g_msnrCount; i++)
   {
      if(g_msnrZones[i].isResistance == isRes &&
         MathAbs(g_msnrZones[i].bodyPrice - bodyPrice) <= 14.0 * g_effPoint)
      {
         if(isHTF) g_msnrZones[i].isHTF = true;
         if(touches > g_msnrZones[i].touchCount) g_msnrZones[i].touchCount = touches;
         return;
      }
   }

   g_msnrZones[g_msnrCount].bodyPrice    = bodyPrice;
   g_msnrZones[g_msnrCount].wickExtreme  = wickExt;
   g_msnrZones[g_msnrCount].isResistance = isRes;
   g_msnrZones[g_msnrCount].isHTF        = isHTF;
   g_msnrZones[g_msnrCount].snrType      = sType;
   g_msnrZones[g_msnrCount].touchCount   = touches;
   g_msnrZones[g_msnrCount].formedTime   = t;
   g_msnrCount++;
}

void ScanTimeframeForMalaysianSNR(ENUM_TIMEFRAMES tf, int lookbackBars, bool isHTF, double minReactDist)
{
   MqlRates r[];
   ArraySetAsSeries(r, true);
   int need = MathMax(15, lookbackBars + 5);
   if(CopyRates(_Symbol, tf, 0, need, r) < need) return;

   double tol = 18.0 * g_effPoint;

   for(int i = 2; i <= lookbackBars && g_msnrCount < MAX_MSNR_ZONES; i++)
   {
      bool bullPrev = (r[i].close > r[i].open);
      bool bearNext = (r[i - 1].close < r[i - 1].open);

      if(bullPrev && bearNext)
      {
         double aBody = r[i].close;
         double aWick = MathMax(r[i].high, r[i - 1].high);
         double maxDrop = 0.0;
         int    retestTouches = 0;
         bool   brokenUpward  = false;
         bool   respectedAsRBS = false;

         for(int k = i - 1; k >= 1; k--)
         {
            if(aBody - r[k].low > maxDrop) maxDrop = aBody - r[k].low;
            if(k < i - 1 && maxDrop >= minReactDist)
            {
               double barBodyHigh = MathMax(r[k].open, r[k].close);
               if(barBodyHigh > aBody + tol)
                  brokenUpward = true;
               else if(!brokenUpward && r[k].high >= aBody - tol && barBodyHigh <= aBody + tol)
                  retestTouches++;
               else if(brokenUpward && r[k].low <= aBody + tol && MathMin(r[k].open, r[k].close) >= aBody - tol)
                  respectedAsRBS = true;
            }
         }

         if(maxDrop >= minReactDist)
         {
            if(!brokenUpward && retestTouches == 0 && InpMSNR_UseFreshLevels)
               AddMalaysianSNRZone(aBody, aWick, true, isHTF, MSNR_FRESH_AV, 0, r[i - 1].time);
            else if(!brokenUpward && retestTouches >= 1 && InpMSNR_UseHistorical)
               AddMalaysianSNRZone(aBody, aWick, true, isHTF, MSNR_HISTORICAL_AV, retestTouches, r[i - 1].time);
            else if(brokenUpward && InpMSNR_UseSBR_RBS && r[1].close > aBody)
               AddMalaysianSNRZone(aBody, aWick, false, isHTF || respectedAsRBS, MSNR_SBR_RBS_FLIP, 1, r[i - 1].time);

            if(InpMSNR_UseBodyGapMiss && !brokenUpward && (aWick - aBody) >= 22.0 * g_effPoint)
               AddMalaysianSNRZone((aBody + aWick) * 0.5, aWick, true, isHTF, MSNR_BODY_GAP_MISS, 0, r[i - 1].time);
         }
      }

      bool bearPrev = (r[i].close < r[i].open);
      bool bullNext = (r[i - 1].close > r[i - 1].open);

      if(bearPrev && bullNext)
      {
         double vBody = r[i].close;
         double vWick = MathMin(r[i].low, r[i - 1].low);
         double maxRally = 0.0;
         int    retestTouches = 0;
         bool   brokenDownward = false;
         bool   respectedAsSBR = false;

         for(int k = i - 1; k >= 1; k--)
         {
            if(r[k].high - vBody > maxRally) maxRally = r[k].high - vBody;
            if(k < i - 1 && maxRally >= minReactDist)
            {
               double barBodyLow = MathMin(r[k].open, r[k].close);
               if(barBodyLow < vBody - tol)
                  brokenDownward = true;
               else if(!brokenDownward && r[k].low <= vBody + tol && barBodyLow >= vBody - tol)
                  retestTouches++;
               else if(brokenDownward && r[k].high >= vBody - tol && MathMax(r[k].open, r[k].close) <= vBody + tol)
                  respectedAsSBR = true;
            }
         }

         if(maxRally >= minReactDist)
         {
            if(!brokenDownward && retestTouches == 0 && InpMSNR_UseFreshLevels)
               AddMalaysianSNRZone(vBody, vWick, false, isHTF, MSNR_FRESH_AV, 0, r[i - 1].time);
            else if(!brokenDownward && retestTouches >= 1 && InpMSNR_UseHistorical)
               AddMalaysianSNRZone(vBody, vWick, false, isHTF, MSNR_HISTORICAL_AV, retestTouches, r[i - 1].time);
            else if(brokenDownward && InpMSNR_UseSBR_RBS && r[1].close < vBody)
               AddMalaysianSNRZone(vBody, vWick, true, isHTF || respectedAsSBR, MSNR_SBR_RBS_FLIP, 1, r[i - 1].time);

            if(InpMSNR_UseBodyGapMiss && !brokenDownward && (vBody - vWick) >= 22.0 * g_effPoint)
               AddMalaysianSNRZone((vBody + vWick) * 0.5, vWick, false, isHTF, MSNR_BODY_GAP_MISS, 0, r[i - 1].time);
         }
      }
   }
}

void UpdateFullMalaysianSNRZones()
{
   MqlRates m15[];
   ArraySetAsSeries(m15, true);
   if(CopyRates(_Symbol, PERIOD_M15, 0, 5, m15) < 5) return;
   if(m15[0].time == g_lastMSNRUpdateM15) return;
   g_lastMSNRUpdateM15 = m15[0].time;

   g_msnrCount = 0;
   double minReact = InpMSNR_MinSwingReactPts * g_effPoint;

   ScanTimeframeForMalaysianSNR(PERIOD_H4, 30, true, minReact * 1.4);
   ScanTimeframeForMalaysianSNR(PERIOD_H1, InpMSNR_LookbackH1, true, minReact);
   ScanTimeframeForMalaysianSNR(PERIOD_M15, InpMSNR_LookbackM15, false, minReact * 0.75);
}

bool IsInsideFullMalaysianSNRZone(bool isSellSetup, double extremePrice, double curPrice, bool &isMajorZoneOut)
{
   isMajorZoneOut = false;
   double tol = InpMSNR_ZoneTolerancePts * g_effPoint;

   MqlRates m1[];
   ArraySetAsSeries(m1, true);
   bool hasM1 = (CopyRates(_Symbol, PERIOD_M1, 0, 3, m1) >= 3);

   for(int i = 0; i < g_msnrCount; i++)
   {
      if(g_msnrZones[i].isResistance != isSellSetup) continue;

      double bPrice = g_msnrZones[i].bodyPrice;
      double wPrice = g_msnrZones[i].wickExtreme;
      double zoneHi = MathMax(bPrice, wPrice) + tol;
      double zoneLo = MathMin(bPrice, wPrice) - tol;

      if(extremePrice >= zoneLo && extremePrice <= zoneHi)
      {
         if(InpMSNR_RequireBodyFocus && hasM1)
         {
            if(isSellSetup && m1[1].close > zoneHi + 10.0 * g_effPoint) continue;
            if(!isSellSetup && m1[1].close < zoneLo - 10.0 * g_effPoint) continue;
         }

         if(g_msnrZones[i].isHTF || g_msnrZones[i].snrType == MSNR_FRESH_AV || g_msnrZones[i].snrType == MSNR_SBR_RBS_FLIP)
            isMajorZoneOut = true;
         return true;
      }
   }
   return false;
}

//+------------------------------------------------------------------+
//|==================================================================|
//| ZONE ENGINE 3 : GANN SWING CHART + ENGULFING BOUNCE              |
//|==================================================================|
//+------------------------------------------------------------------+
void AddGannSwingZone(double swingPrice, double bodyEdge, bool isSwingHigh, bool isBrokenFlip, bool isM15, datetime t)
{
   if(swingPrice <= 0.0 || g_gannCount >= MAX_GANN_ZONES) return;
   for(int i = 0; i < g_gannCount; i++)
   {
      if(g_gannZones[i].isSwingHigh == isSwingHigh &&
         MathAbs(g_gannZones[i].swingPrice - swingPrice) <= 16.0 * g_effPoint)
      {
         if(isM15) g_gannZones[i].isM15 = true;
         return;
      }
   }
   g_gannZones[g_gannCount].swingPrice   = swingPrice;
   g_gannZones[g_gannCount].bodyEdge     = bodyEdge;
   g_gannZones[g_gannCount].isSwingHigh  = isSwingHigh;
   g_gannZones[g_gannCount].isBrokenFlip = isBrokenFlip;
   g_gannZones[g_gannCount].isM15        = isM15;
   g_gannZones[g_gannCount].formedTime   = t;
   g_gannCount++;
}

void BuildGannSwingsOnTimeframe(ENUM_TIMEFRAMES tf, int lookbackBars, bool isM15)
{
   MqlRates r[];
   ArraySetAsSeries(r, true);
   int need = MathMax(20, lookbackBars + 6);
   if(CopyRates(_Symbol, tf, 0, need, r) < need) return;

   int    dir        = 0;
   double extremeHi  = r[lookbackBars].high;
   double bodyHi     = MathMax(r[lookbackBars].open, r[lookbackBars].close);
   datetime timeHi   = r[lookbackBars].time;

   double extremeLo  = r[lookbackBars].low;
   double bodyLo     = MathMin(r[lookbackBars].open, r[lookbackBars].close);
   datetime timeLo   = r[lookbackBars].time;

   int consecUp   = 0;
   int consecDown = 0;

   for(int i = lookbackBars - 1; i >= 1; i--)
   {
      bool isInsideBar = (r[i].high <= r[i + 1].high && r[i].low >= r[i + 1].low);
      if(isInsideBar) continue;

      bool higherHigh = (r[i].high > r[i + 1].high);
      bool higherLow  = (r[i].low  > r[i + 1].low);
      bool lowerLow   = (r[i].low  < r[i + 1].low);
      bool lowerHigh  = (r[i].high < r[i + 1].high);

      if(higherHigh && higherLow) { consecUp++; consecDown = 0; }
      else if(lowerLow && lowerHigh) { consecDown++; consecUp = 0; }

      if(dir >= 0)
      {
         if(r[i].high >= extremeHi)
         {
            extremeHi = r[i].high;
            bodyHi    = MathMax(r[i].open, r[i].close);
            timeHi    = r[i].time;
         }
         if(consecDown >= InpGann_ConsecBars || (extremeHi - r[i].low) >= 160.0 * g_effPoint)
         {
            bool brokenLater = (r[1].close > extremeHi + 15.0 * g_effPoint);
            if(!brokenLater)
               AddGannSwingZone(extremeHi, bodyHi, true, false, isM15, timeHi);
            else
               AddGannSwingZone(extremeHi, bodyHi, false, true, isM15, timeHi);

            dir       = -1;
            extremeLo = r[i].low;
            bodyLo    = MathMin(r[i].open, r[i].close);
            timeLo    = r[i].time;
         }
      }
      else if(dir <= 0)
      {
         if(r[i].low <= extremeLo)
         {
            extremeLo = r[i].low;
            bodyLo    = MathMin(r[i].open, r[i].close);
            timeLo    = r[i].time;
         }
         if(consecUp >= InpGann_ConsecBars || (r[i].high - extremeLo) >= 160.0 * g_effPoint)
         {
            bool brokenLater = (r[1].close < extremeLo - 15.0 * g_effPoint);
            if(!brokenLater)
               AddGannSwingZone(extremeLo, bodyLo, false, false, isM15, timeLo);
            else
               AddGannSwingZone(extremeLo, bodyLo, true, true, isM15, timeLo);

            dir       = 1;
            extremeHi = r[i].high;
            bodyHi    = MathMax(r[i].open, r[i].close);
            timeHi    = r[i].time;
         }
      }
   }
}

void UpdateGannSwingZones()
{
   MqlRates m5[];
   ArraySetAsSeries(m5, true);
   if(CopyRates(_Symbol, PERIOD_M5, 0, 5, m5) < 5) return;
   if(m5[0].time == g_lastGannUpdateM5) return;
   g_lastGannUpdateM5 = m5[0].time;

   g_gannCount = 0;
   BuildGannSwingsOnTimeframe(PERIOD_M15, InpGann_LookbackM15, true);
   BuildGannSwingsOnTimeframe(PERIOD_M5,  InpGann_LookbackM5,  false);
}

bool CheckEngulfingOrPinbarBounce_M1M5(bool isSellSetup)
{
   if(!InpGann_RequireEngulfing) return true;

   MqlRates m1[];
   ArraySetAsSeries(m1, true);
   if(CopyRates(_Symbol, PERIOD_M1, 0, 6, m1) < 6) return false;

   double minBody = InpGann_MinEngulfBodyPts * g_effPoint;

   for(int i = 0; i <= 3; i++)
   {
      if(isSellSetup)
      {
         double bearBody  = m1[i].open - m1[i].close;
         double prevBull  = MathMax(0.0, m1[i + 1].close - m1[i + 1].open);
         double upperWick = m1[i].high - MathMax(m1[i].open, m1[i].close);
         if(bearBody >= minBody && (bearBody >= prevBull * 0.90 || m1[i].close <= m1[i + 1].open))
            return true;
         if(upperWick >= minBody * 1.8)
            return true;
      }
      else
      {
         double bullBody  = m1[i].close - m1[i].open;
         double prevBear  = MathMax(0.0, m1[i + 1].open - m1[i + 1].close);
         double lowerWick = MathMin(m1[i].open, m1[i].close) - m1[i].low;
         if(bullBody >= minBody && (bullBody >= prevBear * 0.90 || m1[i].close >= m1[i + 1].open))
            return true;
         if(lowerWick >= minBody * 1.8)
            return true;
      }
   }

   MqlRates m5[];
   ArraySetAsSeries(m5, true);
   if(CopyRates(_Symbol, PERIOD_M5, 0, 3, m5) >= 3)
   {
      if(isSellSetup && (m5[1].open - m5[1].close) >= minBody * 1.5 && m5[1].close <= m5[2].open) return true;
      if(!isSellSetup && (m5[1].close - m5[1].open) >= minBody * 1.5 && m5[1].close >= m5[2].open) return true;
   }

   return false;
}

bool IsInsideGannSwingAndEngulfingZone(bool isSellSetup, double extremePrice, bool &isMajorZoneOut)
{
   isMajorZoneOut = false;
   double buf = InpGann_ZoneBufferPts * g_effPoint;
   bool inGannZone = false;

   for(int i = 0; i < g_gannCount; i++)
   {
      if(g_gannZones[i].isSwingHigh != isSellSetup) continue;
      double zTop = MathMax(g_gannZones[i].swingPrice, g_gannZones[i].bodyEdge) + buf;
      double zBot = MathMin(g_gannZones[i].swingPrice, g_gannZones[i].bodyEdge) - buf;

      if(extremePrice >= zBot && extremePrice <= zTop)
      {
         inGannZone = true;
         if(g_gannZones[i].isM15 || g_gannZones[i].isBrokenFlip) isMajorZoneOut = true;
         break;
      }
   }

   if(!inGannZone) return false;
   return CheckEngulfingOrPinbarBounce_M1M5(isSellSetup);
}

//+------------------------------------------------------------------+
//| Master Zone Dispatcher (Evaluates Zone Engine 0, 1, 2, 3, 4)     |
//+------------------------------------------------------------------+
bool CheckMasterZonePermission(bool isSellSetup, double extremePrice, double curPrice, bool &isMajorConfluenceOut, string &zoneTagOut)
{
   isMajorConfluenceOut = false;
   zoneTagOut           = "M1_BASE";

   if(InpZoneEngineMode == ZONE_MODE_0_BASELINE_NO_ZONES)
      return true;

   bool m1 = false, m2 = false, m3 = false;
   bool ok1 = false, ok2 = false, ok3 = false;

   if(InpZoneEngineMode == ZONE_MODE_1_OB_AND_IFVG || InpZoneEngineMode == ZONE_MODE_4_ALL_3_UNIFIED)
      ok1 = IsInsideOBAndIFVGZone(isSellSetup, extremePrice, curPrice, m1);

   if(InpZoneEngineMode == ZONE_MODE_2_MALAYSIAN_SNR_FULL || InpZoneEngineMode == ZONE_MODE_4_ALL_3_UNIFIED)
      ok2 = IsInsideFullMalaysianSNRZone(isSellSetup, extremePrice, curPrice, m2);

   if(InpZoneEngineMode == ZONE_MODE_3_GANN_SWING_ENGULFING || InpZoneEngineMode == ZONE_MODE_4_ALL_3_UNIFIED)
      ok3 = IsInsideGannSwingAndEngulfingZone(isSellSetup, extremePrice, m3);

   if(InpZoneEngineMode == ZONE_MODE_1_OB_AND_IFVG)
   {
      isMajorConfluenceOut = m1;
      zoneTagOut           = "Z1_OB_IFVG";
      return ok1;
   }
   if(InpZoneEngineMode == ZONE_MODE_2_MALAYSIAN_SNR_FULL)
   {
      isMajorConfluenceOut = m2;
      zoneTagOut           = "Z2_MSNR";
      return ok2;
   }
   if(InpZoneEngineMode == ZONE_MODE_3_GANN_SWING_ENGULFING)
   {
      isMajorConfluenceOut = m3;
      zoneTagOut           = "Z3_GANN_ENG";
      return ok3;
   }

   int matchCount = (ok1 ? 1 : 0) + (ok2 ? 1 : 0) + (ok3 ? 1 : 0);
   if(matchCount == 0) return false;

   isMajorConfluenceOut = (matchCount >= 2 || m1 || m2 || m3);
   if(matchCount >= 2) zoneTagOut = "Z4_MULTI_BST";
   else if(ok2)        zoneTagOut = "Z4_MSNR";
   else if(ok1)        zoneTagOut = "Z4_OB_IFVG";
   else                zoneTagOut = "Z4_GANN";
   return true;
}

//+------------------------------------------------------------------+
//| Exact US & EU Daylight Saving Time (DST) & Timezone Converters   |
//+------------------------------------------------------------------+
bool IsDateInUSDST(datetime dt)
{
   MqlDateTime tm;
   TimeToStruct(dt, tm);
   if(tm.mon < 3 || tm.mon > 11) return false;
   if(tm.mon > 3 && tm.mon < 11) return true;
   int prevSun = tm.day - tm.day_of_week;
   if(tm.mon == 3)  return (prevSun >= 8);
   if(tm.mon == 11) return (prevSun < 1);
   return false;
}

bool IsDateInEUDST(datetime dt)
{
   MqlDateTime tm;
   TimeToStruct(dt, tm);
   if(tm.mon < 3 || tm.mon > 10) return false;
   if(tm.mon > 3 && tm.mon < 10) return true;
   int prevSun = tm.day - tm.day_of_week;
   return (prevSun >= 25);
}

void UpdateEffectiveGMTOffset()
{
   if(InpAutoDetectBrokerGMT && !MQLInfoInteger(MQL_TESTER))
   {
      datetime srv = TimeCurrent();
      datetime gmt = TimeGMT();
      if(srv > 0 && gmt > 0)
      {
         double diffHours = (double)((long)srv - (long)gmt) / 3600.0;
         g_effectiveGMTOffset = (int)MathRound(diffHours);
      }
      else g_effectiveGMTOffset = InpBrokerGMTOffset;
   }
   else
   {
      int dstAdd = (InpBrokerFollowsUSDST && IsDateInUSDST(TimeCurrent())) ? 1 : 0;
      g_effectiveGMTOffset = InpBrokerGMTOffset + dstAdd;
   }
   int dstRef = (InpBrokerFollowsUSDST && IsDateInUSDST(TimeCurrent())) ? 1 : 0;
   int targetRefOffset = InpReferenceServerGMTOffset + dstRef;
   g_serverToRefShiftSec = (targetRefOffset - g_effectiveGMTOffset) * 3600;
}

datetime GetNormalizedServerTime()
{
   return (TimeCurrent() + g_serverToRefShiftSec);
}

datetime GetTrueParisTime()
{
   datetime utc = TimeCurrent() - g_effectiveGMTOffset * 3600;
   int euOffset = IsDateInEUDST(utc) ? 2 : 1;
   return utc + euOffset * 3600;
}

datetime GetTrueNewYorkTime()
{
   datetime utc = TimeCurrent() - g_effectiveGMTOffset * 3600;
   int nyOffset = IsDateInUSDST(utc) ? -4 : -5;
   return utc + nyOffset * 3600;
}

//+------------------------------------------------------------------+
//| Check if a Date is a Major US Red News Day (CPI, PPI, FOMC)      |
//+------------------------------------------------------------------+
bool IsDateInArray(int yyyymmdd, const int &arr[])
{
   int sz = ArraySize(arr);
   for(int i = 0; i < sz; i++)
      if(arr[i] == yyyymmdd) return true;
   return false;
}

bool IsSingleDateMajorUSRedNews(datetime checkTime)
{
   MqlDateTime dt;
   TimeToStruct(checkTime, dt);
   int ymd = dt.year * 10000 + dt.mon * 100 + dt.day;

   if(InpFilterCPI_Days  && IsDateInArray(ymd, g_usCPIDates))  return true;
   if(InpFilterPPI_Days  && IsDateInArray(ymd, g_usPPIDates))  return true;
   if(InpFilterFOMC_Days && IsDateInArray(ymd, g_usFOMCDates)) return true;

   if(!MQLInfoInteger(MQL_TESTER))
   {
      MqlDateTime dStart = dt, dEnd = dt;
      dStart.hour = 0;  dStart.min = 0;  dStart.sec = 0;
      dEnd.hour   = 23; dEnd.min   = 59; dEnd.sec   = 59;
      MqlCalendarValue vals[];
      if(CalendarValueHistory(vals, StructToTime(dStart), StructToTime(dEnd), NULL, "USD") > 0)
      {
         for(int i = 0; i < ArraySize(vals); i++)
         {
            MqlCalendarEvent ev;
            if(CalendarEventById(vals[i].event_id, ev) && ev.importance == CALENDAR_IMPORTANCE_HIGH)
            {
               string nm = ev.name;
               StringToUpper(nm);
               if(InpFilterCPI_Days  && (StringFind(nm, "CPI") >= 0 || StringFind(nm, "CONSUMER PRICE") >= 0)) return true;
               if(InpFilterPPI_Days  && (StringFind(nm, "PPI") >= 0 || StringFind(nm, "PRODUCER PRICE") >= 0)) return true;
               if(InpFilterFOMC_Days && (StringFind(nm, "FOMC") >= 0 || StringFind(nm, "FED INTEREST RATE") >= 0 || StringFind(nm, "FEDERAL FUNDS") >= 0)) return true;
            }
         }
      }
   }
   return false;
}

bool IsBlockedByMajorUSRedNewsDay(datetime srvTime)
{
   if(!InpAvoidMajorUSRedNewsDays) return false;
   if(IsSingleDateMajorUSRedNews(srvTime)) return true;
   if(InpAvoidDayBeforeRedNews)
   {
      if(IsSingleDateMajorUSRedNews(srvTime + 86400)) return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Check US 14h30 Macro (+15m) & 15h30 Cash Open (+4m) Settle Delays|
//+------------------------------------------------------------------+
bool IsInUSStabilizationPause()
{
   datetime nyTime = GetTrueNewYorkTime();
   MqlDateTime ny;
   TimeToStruct(nyTime, ny);
   int nyMinOfDay = ny.hour * 60 + ny.min;

   if(InpUseUSMacroSettleDelay)
   {
      int macroMin = 8 * 60 + 30;
      if(nyMinOfDay >= (macroMin - InpUSMacroPreBlockMin) &&
         nyMinOfDay <  (macroMin + InpUSMacroSettleMinutes))
         return true;
   }

   if(InpUseUSOpenSettleDelay)
   {
      int openMin = 9 * 60 + 30;
      if(nyMinOfDay >= (openMin - InpUSOpenPreBlockMin) &&
         nyMinOfDay <  (openMin + InpUSOpenSettleMinutes))
         return true;
   }

   return false;
}

//+------------------------------------------------------------------+
//| Structural & Retracement Helpers                                 |
//+------------------------------------------------------------------+
int GetImpulseRetracementScore_0To2(bool isUpImpulse, int score1Pts, int score2Pts)
{
   MqlRates m1[];
   ArraySetAsSeries(m1, true);
   if(CopyRates(_Symbol, PERIOD_M1, 0, 12, m1) < 12) return 0;

   double maxCounterMovePts = 0.0;
   int oppositeBars = 0;

   for(int i = 1; i <= 8; i++)
   {
      if(isUpImpulse)
      {
         if(m1[i].close < m1[i].open)
         {
            oppositeBars++;
            double drop = (m1[i].high - m1[i].low) / g_effPoint;
            if(drop > maxCounterMovePts) maxCounterMovePts = drop;
         }
      }
      else
      {
         if(m1[i].close > m1[i].open)
         {
            oppositeBars++;
            double bounce = (m1[i].high - m1[i].low) / g_effPoint;
            if(bounce > maxCounterMovePts) maxCounterMovePts = bounce;
         }
      }
   }

   if(oppositeBars == 0) return 0;
   if(maxCounterMovePts >= score2Pts) return 2;
   if(maxCounterMovePts >= score1Pts) return 1;
   return 0;
}

bool IsContinuationFlagForming_M1(bool isSellSetup)
{
   MqlRates m1[];
   ArraySetAsSeries(m1, true);
   if(CopyRates(_Symbol, PERIOD_M1, 0, 4, m1) < 4) return false;

   if(isSellSetup)
   {
      bool twoBullBars = (m1[1].close > m1[1].open + 12.0 * g_effPoint &&
                          m1[2].close > m1[2].open + 12.0 * g_effPoint &&
                          m1[1].close > m1[2].close &&
                          m1[1].low   > m1[2].low);
      double body0  = (m1[0].close - m1[0].open) / g_effPoint;
      double uWick0 = (m1[0].high - m1[0].close) / g_effPoint;
      bool runawayBar0 = (body0 >= 65.0 && uWick0 <= 8.0);
      return (twoBullBars || runawayBar0);
   }
   else
   {
      bool twoBearBars = (m1[1].open > m1[1].close + 12.0 * g_effPoint &&
                          m1[2].open > m1[2].close + 12.0 * g_effPoint &&
                          m1[1].close < m1[2].close &&
                          m1[1].high  < m1[2].high);
      double body0  = (m1[0].open - m1[0].close) / g_effPoint;
      double lWick0 = (m1[0].close - m1[0].low) / g_effPoint;
      bool runawayBar0 = (body0 >= 65.0 && lWick0 <= 8.0);
      return (twoBearBars || runawayBar0);
   }
}

bool IsBuyAbsorptionConfirmed_M1(double refLow, double retestTrough)
{
   MqlRates m1[];
   ArraySetAsSeries(m1, true);
   if(CopyRates(_Symbol, PERIOD_M1, 0, 4, m1) < 4) return false;

   bool hasHigherLowW = (retestTrough >= refLow + 6.0 * g_effPoint);
   bool greenBar1     = (m1[1].close > m1[1].open + 5.0 * g_effPoint);
   double lowerWick1  = (MathMin(m1[1].open, m1[1].close) - m1[1].low) / g_effPoint;
   bool strongWick1   = (lowerWick1 >= 30.0);

   double redBody1 = (m1[1].open - m1[1].close) / g_effPoint;
   if(redBody1 >= 90.0 && lowerWick1 < 20.0) return false;

   return (hasHigherLowW || greenBar1 || strongWick1);
}

bool CheckWickMattressAndInverse(bool isSell, double extremePrice)
{
   MqlRates m1[];
   ArraySetAsSeries(m1, true);
   if(CopyRates(_Symbol, PERIOD_M1, 0, 10, m1) < 10) return false;

   MqlRates m5[];
   ArraySetAsSeries(m5, true);
   if(CopyRates(_Symbol, PERIOD_M5, 0, 5, m5) < 5) return false;

   int wickCount = 0;
   bool hasInverseCandle = false;

   if(isSell)
   {
      for(int i = 0; i <= 6; i++)
      {
         double upperWickPts = (m1[i].high - MathMax(m1[i].open, m1[i].close)) / g_effPoint;
         if(upperWickPts >= 22.0 && (extremePrice - m1[i].high) / g_effPoint <= 65.0)
            wickCount++;
         if(i <= 3 && m1[i].close < m1[i].open && (m1[i].open - m1[i].close) / g_effPoint >= 15.0)
            hasInverseCandle = true;
      }
      double m5UpperWick1 = (m5[1].high - MathMax(m5[1].open, m5[1].close)) / g_effPoint;
      if(m5UpperWick1 >= 28.0) wickCount++;
   }
   else
   {
      for(int i = 0; i <= 6; i++)
      {
         double lowerWickPts = (MathMin(m1[i].open, m1[i].close) - m1[i].low) / g_effPoint;
         if(lowerWickPts >= 22.0 && (m1[i].low - extremePrice) / g_effPoint <= 65.0)
            wickCount++;
         if(i <= 3 && m1[i].close > m1[i].open && (m1[i].close - m1[i].open) / g_effPoint >= 15.0)
            hasInverseCandle = true;
      }
      double m5LowerWick1 = (MathMin(m5[1].open, m5[1].close) - m5[1].low) / g_effPoint;
      if(m5LowerWick1 >= 28.0) wickCount++;
   }

   return (wickCount >= 2 && hasInverseCandle);
}

//+------------------------------------------------------------------+
//| Monthly Analytics Engine                                         |
//+------------------------------------------------------------------+
int GetOrCreateMonthSlot(datetime dt)
{
   MqlDateTime tm;
   TimeToStruct(dt, tm);
   for(int i = 0; i < g_monthCount; i++)
      if(g_monthStats[i].year == tm.year && g_monthStats[i].month == tm.mon) return i;
   if(g_monthCount >= 36) return g_monthCount - 1;

   int idx = g_monthCount++;
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   if(idx > 0 && g_monthStats[idx - 1].endBalance > 0.0) bal = g_monthStats[idx - 1].endBalance;

   g_monthStats[idx].year            = tm.year;
   g_monthStats[idx].month           = tm.mon;
   g_monthStats[idx].startBalance    = bal;
   g_monthStats[idx].endBalance      = bal;
   g_monthStats[idx].peakBalance     = bal;
   g_monthStats[idx].maxBalDD_USD    = 0.0;
   g_monthStats[idx].maxBalDD_Pct    = 0.0;
   g_monthStats[idx].peakEquity      = eq;
   g_monthStats[idx].maxEqDD_USD     = 0.0;
   g_monthStats[idx].maxEqDD_Pct     = 0.0;
   g_monthStats[idx].totalPositions  = 0;
   g_monthStats[idx].winPositions    = 0;
   g_monthStats[idx].lossPositions   = 0;
   g_monthStats[idx].buyPositions    = 0;
   g_monthStats[idx].sellPositions   = 0;
   g_monthStats[idx].grossProfitUSD  = 0.0;
   g_monthStats[idx].grossLossUSD    = 0.0;
   g_monthStats[idx].largestWinUSD   = 0.0;
   g_monthStats[idx].largestLossUSD  = 0.0;
   g_monthStats[idx].maxConsecWins   = 0;
   g_monthStats[idx].maxConsecLosses = 0;
   g_monthStats[idx].curConsecWins   = 0;
   g_monthStats[idx].curConsecLosses = 0;
   g_monthStats[idx].totalHoldSec    = 0;
   g_monthStats[idx].dailyHaltsCount = 0;
   g_monthStats[idx].printedRealtime = false;
   return idx;
}

string FormatSingleMonthLine(int idx, string tag)
{
   MonthlyStatsRecord m = g_monthStats[idx];
   double netPnL  = m.grossProfitUSD + m.grossLossUSD;
   double retPct  = (m.startBalance > 0.0) ? (netPnL / m.startBalance) * 100.0 : 0.0;
   double winRate = (m.totalPositions > 0) ? ((double)m.winPositions / (double)m.totalPositions) * 100.0 : 0.0;
   double pf      = (MathAbs(m.grossLossUSD) > 0.01) ? (m.grossProfitUSD / MathAbs(m.grossLossUSD)) : (m.grossProfitUSD > 0 ? 99.9 : 0.0);
   double avgWin  = (m.winPositions > 0) ? (m.grossProfitUSD / m.winPositions) : 0.0;
   double avgLoss = (m.lossPositions > 0) ? (m.grossLossUSD / m.lossPositions) : 0.0;
   long   avgHold = (m.totalPositions > 0) ? (m.totalHoldSec / m.totalPositions) : 0;

   return StringFormat("[%s %04d-%02d] Start:$%.2f -> End:$%.2f | Net:%s$%.2f (%+.2f%%) | PF:%.2f | Pos:%d (W:%d / L:%d = %.1f%% | B:%d S:%d) | AvgW:+$%.2f AvgL:$%.2f | MaxW:+$%.2f MaxL:$%.2f | Streak W/L:%d/%d | AvgHold:%lds | MaxEqDD:$%.2f (%.2f%%) | Halts:%d",
                       tag, m.year, m.month, m.startBalance, m.endBalance,
                       (netPnL >= 0.0 ? "+" : ""), netPnL, retPct, pf,
                       m.totalPositions, m.winPositions, m.lossPositions, winRate,
                       m.buyPositions, m.sellPositions,
                       avgWin, avgLoss, m.largestWinUSD, m.largestLossUSD,
                       m.maxConsecWins, m.maxConsecLosses, avgHold,
                       m.maxEqDD_USD, m.maxEqDD_Pct, m.dailyHaltsCount);
}

void PrintSingleMonthLine(int idx, string tag)
{
   if(!InpLogMonthlyStats || idx < 0 || idx >= g_monthCount) return;
   Print(FormatSingleMonthLine(idx, tag));
}

void UpdateMonthlyEquityTracking(datetime now)
{
   if(!InpLogMonthlyStats) return;
   int idx = GetOrCreateMonthSlot(now);
   if(g_curMonthIdx != -1 && g_curMonthIdx != idx && !g_monthStats[g_curMonthIdx].printedRealtime)
   {
      PrintSingleMonthLine(g_curMonthIdx, "BILAN MENSUEL");
      g_monthStats[g_curMonthIdx].printedRealtime = true;
   }
   g_curMonthIdx = idx;

   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   g_monthStats[idx].endBalance = bal;

   if(bal > g_monthStats[idx].peakBalance) g_monthStats[idx].peakBalance = bal;
   double balDD = g_monthStats[idx].peakBalance - bal;
   if(balDD > g_monthStats[idx].maxBalDD_USD)
   {
      g_monthStats[idx].maxBalDD_USD = balDD;
      g_monthStats[idx].maxBalDD_Pct = (g_monthStats[idx].peakBalance > 0.0) ? (balDD / g_monthStats[idx].peakBalance) * 100.0 : 0.0;
   }

   if(eq > g_monthStats[idx].peakEquity) g_monthStats[idx].peakEquity = eq;
   double eqDD = g_monthStats[idx].peakEquity - eq;
   if(eqDD > g_monthStats[idx].maxEqDD_USD)
   {
      g_monthStats[idx].maxEqDD_USD = eqDD;
      g_monthStats[idx].maxEqDD_Pct = (g_monthStats[idx].peakEquity > 0.0) ? (eqDD / g_monthStats[idx].peakEquity) * 100.0 : 0.0;
   }
}

void RecordPositionInMonthlyStats(long posId, datetime closeTime)
{
   if(!HistorySelectByPosition(posId)) return;
   int deals = HistoryDealsTotal();
   double totalNet = 0.0;
   datetime openTime = 0;
   long posType = -1;

   for(int i = 0; i < deals; i++)
   {
      ulong dTicket = HistoryDealGetTicket(i);
      if(dTicket == 0) continue;
      if(HistoryDealGetInteger(dTicket, DEAL_MAGIC) != (long)InpMagicNumber) continue;
      long entry = HistoryDealGetInteger(dTicket, DEAL_ENTRY);
      if(entry == DEAL_ENTRY_IN)
      {
         openTime = (datetime)HistoryDealGetInteger(dTicket, DEAL_TIME);
         posType  = HistoryDealGetInteger(dTicket, DEAL_TYPE);
      }
      else if(entry == DEAL_ENTRY_OUT || entry == DEAL_ENTRY_OUT_BY)
      {
         totalNet += HistoryDealGetDouble(dTicket, DEAL_PROFIT)
                   + HistoryDealGetDouble(dTicket, DEAL_COMMISSION)
                   + HistoryDealGetDouble(dTicket, DEAL_SWAP);
      }
   }

   int idx = GetOrCreateMonthSlot(closeTime);
   g_monthStats[idx].totalPositions++;
   if(posType == DEAL_TYPE_BUY)  g_monthStats[idx].buyPositions++;
   if(posType == DEAL_TYPE_SELL) g_monthStats[idx].sellPositions++;

   if(openTime > 0 && closeTime >= openTime)
      g_monthStats[idx].totalHoldSec += (long)(closeTime - openTime);

   if(totalNet >= 0.0)
   {
      g_monthStats[idx].winPositions++;
      g_monthStats[idx].grossProfitUSD += totalNet;
      if(totalNet > g_monthStats[idx].largestWinUSD) g_monthStats[idx].largestWinUSD = totalNet;
      g_monthStats[idx].curConsecWins++;
      g_monthStats[idx].curConsecLosses = 0;
      if(g_monthStats[idx].curConsecWins > g_monthStats[idx].maxConsecWins)
         g_monthStats[idx].maxConsecWins = g_monthStats[idx].curConsecWins;
   }
   else
   {
      g_monthStats[idx].lossPositions++;
      g_monthStats[idx].grossLossUSD += totalNet;
      if(totalNet < g_monthStats[idx].largestLossUSD) g_monthStats[idx].largestLossUSD = totalNet;
      g_monthStats[idx].curConsecLosses++;
      g_monthStats[idx].curConsecWins = 0;
      if(g_monthStats[idx].curConsecLosses > g_monthStats[idx].maxConsecLosses)
         g_monthStats[idx].maxConsecLosses = g_monthStats[idx].curConsecLosses;
   }
   g_monthStats[idx].endBalance = AccountInfoDouble(ACCOUNT_BALANCE);
}

void PrintFullMonthlyReportTable()
{
   if(!InpLogMonthlyStats || g_monthCount <= 0) return;
   string sep = "==========================================================================================================================================================";
   string hdr = StringFormat("=== [TABLEAU RECAPITULATIF MENSUEL COMPLET] %s ===", GetActiveEngineDescription());
   Print(sep);
   Print(hdr);
   Print(sep);
   for(int i = 0; i < g_monthCount; i++)
      PrintSingleMonthLine(i, "MOIS");
   Print(sep);

   if(InpExportReportToFile)
   {
      int h = FileOpen("X_Scalper_Monthly_Report.txt", FILE_WRITE | FILE_TXT | FILE_ANSI);
      if(h != INVALID_HANDLE)
      {
         FileWriteString(h, sep + "\r\n" + hdr + "\r\n" + sep + "\r\n");
         for(int i = 0; i < g_monthCount; i++)
            FileWriteString(h, FormatSingleMonthLine(i, "MOIS") + "\r\n");
         FileWriteString(h, sep + "\r\n");
         FileClose(h);
      }
   }
}

//+------------------------------------------------------------------+
//| Tracked Position Slot Management                                 |
//+------------------------------------------------------------------+
bool IsPositionStillOpenByIdOrTicket(ulong ticketOrId)
{
   if(ticketOrId == 0) return false;
   if(PositionSelectByTicket(ticketOrId)) return true;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(PositionSelectByTicket(tk) &&
         (tk == ticketOrId || (ulong)PositionGetInteger(POSITION_IDENTIFIER) == ticketOrId))
         return true;
   }
   return false;
}

void PurgeStaleTrackedSlots()
{
   for(int i = 0; i < MAX_TRACKED_SLOTS; i++)
   {
      if(g_trackedTickets[i] != 0 && !IsPositionStillOpenByIdOrTicket(g_trackedTickets[i]))
      {
         g_trackedTickets[i]      = 0;
         g_trackedMFE[i]          = 0.0;
         g_trackedPartialDone[i]  = false;
         g_trackedInvalidPrice[i] = 0.0;
         g_trackedOriginEngine[i] = -1;
      }
   }
}

int GetTrackedIndex(ulong ticket, bool createIfMissing = true)
{
   for(int i = 0; i < MAX_TRACKED_SLOTS; i++)
      if(g_trackedTickets[i] == ticket) return i;
   if(!createIfMissing) return -1;

   for(int i = 0; i < MAX_TRACKED_SLOTS; i++)
   {
      if(g_trackedTickets[i] == 0)
      {
         g_trackedTickets[i]      = ticket;
         g_trackedMFE[i]          = 0.0;
         g_trackedPartialDone[i]  = false;
         g_trackedInvalidPrice[i] = 0.0;
         g_trackedOriginEngine[i] = IsUsingMode5SummerADMNow() ? 5 : 1;
         return i;
      }
   }

   PurgeStaleTrackedSlots();
   for(int i = 0; i < MAX_TRACKED_SLOTS; i++)
   {
      if(g_trackedTickets[i] == 0)
      {
         g_trackedTickets[i]      = ticket;
         g_trackedMFE[i]          = 0.0;
         g_trackedPartialDone[i]  = false;
         g_trackedInvalidPrice[i] = 0.0;
         g_trackedOriginEngine[i] = IsUsingMode5SummerADMNow() ? 5 : 1;
         return i;
      }
   }

   g_trackedTickets[0]      = ticket;
   g_trackedMFE[0]          = 0.0;
   g_trackedPartialDone[0]  = false;
   g_trackedInvalidPrice[0] = 0.0;
   g_trackedOriginEngine[0] = IsUsingMode5SummerADMNow() ? 5 : 1;
   return 0;
}

void ReleaseTrackedTicket(ulong ticket)
{
   if(ticket == 0) return;
   for(int i = 0; i < MAX_TRACKED_SLOTS; i++)
   {
      if(g_trackedTickets[i] == ticket)
      {
         g_trackedTickets[i]      = 0;
         g_trackedMFE[i]          = 0.0;
         g_trackedPartialDone[i]  = false;
         g_trackedInvalidPrice[i] = 0.0;
         g_trackedOriginEngine[i] = -1;
      }
   }
}

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(30);
   trade.SetTypeFillingBySymbol(_Symbol);

   g_effPoint    = _Point;
   g_digitsScale = 1;
   if(InpAutoAdaptDigits && _Digits == 3)
   {
      g_effPoint    = _Point * 10.0;
      g_digitsScale = 10;
   }

   g_atrHandleM1 = iATR(_Symbol, PERIOD_M1, InpATRPeriod);
   if(g_atrHandleM1 == INVALID_HANDLE) return(INIT_FAILED);

   ArrayInitialize(g_trackedTickets, 0);
   ArrayInitialize(g_trackedMFE, 0.0);
   ArrayInitialize(g_trackedPartialDone, false);
   ArrayInitialize(g_trackedInvalidPrice, 0.0);
   ArrayInitialize(g_trackedOriginEngine, -1);

   ArrayInitialize(g_tickRingBid, 0.0);
   ArrayInitialize(g_tickRingAsk, 0.0);
   ArrayInitialize(g_tickRingTime, 0);
   g_tickRingIdx   = 0;
   g_tickRingCount = 0;

   g_obCount           = 0;
   g_lastOBUpdateM5    = 0;
   g_msnrCount         = 0;
   g_lastMSNRUpdateM15 = 0;
   g_gannCount         = 0;
   g_lastGannUpdateM5  = 0;

   UpdateEffectiveGMTOffset();
   InitDailyTracker();

   g_monthCount  = 0;
   g_curMonthIdx = -1;
   UpdateMonthlyEquityTracking(TimeCurrent());

   EventSetTimer(1);
   PrintFormat("=== X-SCALPER v9.7 M1_M5_Clean Initialized | %s ===", GetActiveEngineDescription());
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   PrintFullMonthlyReportTable();
   EventKillTimer();
   if(g_atrHandleM1 != INVALID_HANDLE) IndicatorRelease(g_atrHandleM1);
   ObjectsDeleteAll(0, PFX);
}

void OnTimer()
{
   CheckNewsFilter();
}

//+------------------------------------------------------------------+
//| Tick Ring Buffer for Sub-15s ADM Dynamics & Return Speed Shield  |
//+------------------------------------------------------------------+
void RecordLiveTickInRing()
{
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick)) return;
   g_tickRingBid[g_tickRingIdx]  = tick.bid;
   g_tickRingAsk[g_tickRingIdx]  = tick.ask;
   g_tickRingTime[g_tickRingIdx] = TimeCurrent();
   g_tickRingIdx = (g_tickRingIdx + 1) % TICK_RING_SIZE;
   if(g_tickRingCount < TICK_RING_SIZE) g_tickRingCount++;
}

double GetMaxMoveInLastSeconds(int secondsWindow, bool measureUpward)
{
   if(g_tickRingCount < 2) return 0.0;
   datetime now = TimeCurrent();
   int lastIdx = (g_tickRingIdx - 1 + TICK_RING_SIZE) % TICK_RING_SIZE;
   double curPrice = measureUpward ? g_tickRingBid[lastIdx] : g_tickRingAsk[lastIdx];

   double extremePast = curPrice;
   for(int k = 1; k < g_tickRingCount; k++)
   {
      int idx = (lastIdx - k + TICK_RING_SIZE) % TICK_RING_SIZE;
      if(now - g_tickRingTime[idx] > secondsWindow) break;
      if(measureUpward)
      {
         if(g_tickRingBid[idx] < extremePast) extremePast = g_tickRingBid[idx];
      }
      else
      {
         if(g_tickRingAsk[idx] > extremePast) extremePast = g_tickRingAsk[idx];
      }
   }
   return MathAbs(curPrice - extremePast) / g_effPoint;
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   RecordLiveTickInRing();
   UpdateEffectiveGMTOffset();
   CheckDailyReset();
   UpdateMonthlyEquityTracking(TimeCurrent());
   CheckDailyLimits();

   ManagePositions_Mode5SummerADM();
   ManagePositions_Mode1();

   if(g_dailyLocked) return;
   if(InpMaxDailyTrades > 0 && g_dailyTradesCount >= InpMaxDailyTrades) return;
   if(TimeCurrent() < g_cooldownUntil) return;

   if(!IsSessionAllowed())
   {
      ResetAllSetups();
      return;
   }
   if(InpUseNewsFilter && g_newsBlocked)
   {
      ResetAllSetups();
      return;
   }

   double atrPts = GetATRPts();
   if(atrPts > 0.0 && (atrPts < InpMinATRPoints || atrPts > InpMaxAllowedATRPts))
   {
      if(atrPts > InpMaxAllowedATRPts) ResetAllSetups();
      return;
   }

   if(CountOpenPositions() > 0) return;

   //--- Update Active Zone Engines
   if(InpZoneEngineMode == ZONE_MODE_1_OB_AND_IFVG || InpZoneEngineMode == ZONE_MODE_4_ALL_3_UNIFIED)
      UpdateOrderBlockZones();
   if(InpZoneEngineMode == ZONE_MODE_2_MALAYSIAN_SNR_FULL || InpZoneEngineMode == ZONE_MODE_4_ALL_3_UNIFIED)
      UpdateFullMalaysianSNRZones();
   if(InpZoneEngineMode == ZONE_MODE_3_GANN_SWING_ENGULFING || InpZoneEngineMode == ZONE_MODE_4_ALL_3_UNIFIED)
      UpdateGannSwingZones();

   //--- Execute Explicit Mode 1 or Mode 5
   if(IsUsingMode5SummerADMNow())
      ProcessMode5_SummerADM(atrPts);
   else
      ProcessMode1_LinearScalper();
}

void OnTradeTransaction(const MqlTradeTransaction& trans,
                        const MqlTradeRequest& request,
                        const MqlTradeResult& result)
{
   if(trans.type == TRADE_TRANSACTION_DEAL_ADD)
   {
      if(HistoryDealSelect(trans.deal))
      {
         long magic = HistoryDealGetInteger(trans.deal, DEAL_MAGIC);
         long entry = HistoryDealGetInteger(trans.deal, DEAL_ENTRY);
         if(magic == (long)InpMagicNumber && (entry == DEAL_ENTRY_OUT || entry == DEAL_ENTRY_OUT_BY))
         {
            double profit = HistoryDealGetDouble(trans.deal, DEAL_PROFIT)
                          + HistoryDealGetDouble(trans.deal, DEAL_COMMISSION)
                          + HistoryDealGetDouble(trans.deal, DEAL_SWAP);
            long posId = HistoryDealGetInteger(trans.deal, DEAL_POSITION_ID);
            datetime dealTime = (datetime)HistoryDealGetInteger(trans.deal, DEAL_TIME);

            if(profit < -5.0)
               g_cooldownUntil = TimeCurrent() + InpCooldownAfterSLSec;

            bool stillOpen = false;
            for(int i = PositionsTotal() - 1; i >= 0; i--)
            {
               ulong tk = PositionGetTicket(i);
               if(PositionSelectByTicket(tk) && PositionGetInteger(POSITION_IDENTIFIER) == posId)
               {
                  stillOpen = true;
                  break;
               }
            }
            if(!stillOpen)
            {
               ReleaseTrackedTicket((ulong)posId);
               if(trans.position > 0) ReleaseTrackedTicket(trans.position);
               RecordPositionInMonthlyStats(posId, dealTime);
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//|==================================================================|
//| EXPLICIT ENGINE 1 : MODE 1 SCALPER (WITH ACTIVE ZONE GATING)     |
//|==================================================================|
//+------------------------------------------------------------------+
void ProcessMode1_LinearScalper()
{
   if(InpM1_UseGoldenHours && InpSessionScope != SCOPE_ASIA_NIGHT_ONLY)
   {
      MqlDateTime dtSrv;
      TimeToStruct(GetNormalizedServerTime(), dtSrv);
      int minOfDay = dtSrv.hour * 60 + dtSrv.min;

      if(InpSessionScope != SCOPE_HYBRID_ASIA_AND_US &&
         minOfDay < (InpM1_StartServerHour * 60 + InpM1_StartServerMin))
      {
         ResetAllSetups();
         return;
      }

      if(InpM1_PauseUSOpenShock && minOfDay >= (15 * 60 + 10) && minOfDay < (16 * 60 + 35))
      {
         ResetAllSetups();
         return;
      }
   }

   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick)) return;

   int lookback = MathMax(1, InpImpulseLookbackBars);
   int barsToCopy = lookback + 3;
   MqlRates rates[];
   ArraySetAsSeries(rates, true);
   if(CopyRates(_Symbol, PERIOD_M1, 0, barsToCopy, rates) < barsToCopy) return;

   datetime bar0Time = rates[0].time;
   double high0 = rates[0].high, low0 = rates[0].low;
   double high1 = rates[1].high, low1 = rates[1].low;

   double windowHigh = high0, windowLow = low0;
   for(int i = 1; i <= lookback; i++)
   {
      if(rates[i].high > windowHigh) windowHigh = rates[i].high;
      if(rates[i].low  < windowLow)  windowLow  = rates[i].low;
   }

   double upMovePts   = (high0 - MathMin(low0, low1)) / g_effPoint;
   double downMovePts = (MathMax(high0, high1) - low0) / g_effPoint;
   if(lookback > 1)
   {
      double multiAmp = (windowHigh - windowLow) / g_effPoint;
      if(high0 >= rates[1].high && multiAmp > upMovePts)   upMovePts   = multiAmp;
      if(low0  <= rates[1].low  && multiAmp > downMovePts) downMovePts = multiAmp;
   }

   double driftPts = GetTrendDriftPts();

   //=================================================================
   // SELL IN ACTIVE ZONE -> SCALP MODE 1
   //=================================================================
   if(InpEnableSell)
   {
      if(g_sellStage == 1)
      {
         if(tick.bid > g_sellRefHigh + InpBreakoutCancelPts * g_effPoint)
         {
            g_lastBrokenSellHigh = g_sellRefHigh;
            g_lastBrokenSellTime = TimeCurrent();
            g_sellStage = 0;
         }
         else if(TimeCurrent() - g_sellHoldStart >= InpHoldSeconds)
         {
            g_sellStage = 2;
            g_sellArmTime = TimeCurrent();
            g_sellPeakDuringRetest = tick.bid;
         }
      }
      else if(g_sellStage == 2)
      {
         if(tick.bid > g_sellRefHigh + InpBreakoutCancelPts * g_effPoint)
         {
            g_lastBrokenSellHigh = g_sellRefHigh;
            g_lastBrokenSellTime = TimeCurrent();
            g_sellStage = 0;
         }
         else if(TimeCurrent() - g_sellArmTime > InpTriggerExpireSec)
         {
            g_sellStage = 0;
         }
         else
         {
            if(tick.bid > g_sellPeakDuringRetest) g_sellPeakDuringRetest = tick.bid;

            if(g_sellPeakDuringRetest >= g_sellTriggerLine &&
               g_sellPeakDuringRetest <= g_sellRefHigh - InpMinPeakCushionPts * g_effPoint)
            {
               double rejectPts = (g_sellPeakDuringRetest - tick.bid) / g_effPoint;
               if(rejectPts >= InpRejectConfirmPts && bar0Time != g_lastSellBar)
               {
                  if(OpenScalpTrade(ORDER_TYPE_SELL, tick.bid, InpStopLossPoints, InpTakeProfitPoints, g_sellConfluenceTag, g_sellSetupRegime, 0.0, 1.0, 1))
                  {
                     g_lastSellBar = bar0Time;
                     g_sellStage = 0;
                     return;
                  }
               }
            }
         }
      }

      if(g_sellStage == 0)
      {
         bool driftBlocked = (InpUseTrendDriftFilter && driftPts > InpMaxTrendDriftPts);
         if(!driftBlocked)
         {
            double refHigh = MathMax(high0, high1);
            if(lookback > 1 && windowHigh > refHigh) refHigh = windowHigh;

            bool isMajorZone = false;
            string zTag      = "M1_LIN";
            bool inActiveZone = CheckMasterZonePermission(true, refHigh, tick.bid, isMajorZone, zTag);

            if(inActiveZone)
            {
               int reqImpPts  = (InpAllowZonePocketSetups && isMajorZone) ? InpZonePocketImpulsePts  : InpMinImpulsePts;
               int reqPullPts = (InpAllowZonePocketSetups && isMajorZone) ? InpZonePocketPullbackPts : InpPullbackConfirmPts;

               if(upMovePts >= reqImpPts)
               {
                  bool staircaseBlocked = false;
                  if(InpBlockStaircase && g_lastBrokenSellTime > 0 &&
                     (TimeCurrent() - g_lastBrokenSellTime) <= InpStaircaseWindowSec &&
                     refHigh > g_lastBrokenSellHigh)
                     staircaseBlocked = true;

                  if(!staircaseBlocked)
                  {
                     double pullbackPts = (refHigh - tick.bid) / g_effPoint;
                     if(pullbackPts >= reqPullPts &&
                        pullbackPts <= (reqPullPts + InpPullbackWindowPts))
                     {
                        g_sellStage            = 1;
                        g_sellRefHigh          = refHigh;
                        g_sellConfirmPrice     = tick.bid;
                        g_sellHoldStart        = TimeCurrent();
                        g_sellPeakDuringRetest = tick.bid;
                        g_sellSetupRegime      = isMajorZone ? REGIME_POCKET_BOOSTER : REGIME_STANDARD_TIMING;
                        g_sellConfluenceTag    = zTag;
                        if(InpOffsetMode == OFFSET_FROM_CONFIRM_PRICE)
                           g_sellTriggerLine = NormalizeDouble(g_sellConfirmPrice + InpTriggerOffsetPts * g_effPoint, _Digits);
                        else
                           g_sellTriggerLine = NormalizeDouble(g_sellRefHigh - InpTriggerOffsetPts * g_effPoint, _Digits);
                     }
                  }
               }
            }
         }
      }
   }

   //=================================================================
   // BUY IN ACTIVE ZONE -> SCALP MODE 1
   //=================================================================
   if(InpEnableBuy)
   {
      if(g_buyStage == 1)
      {
         if(tick.ask < g_buyRefLow - InpBreakoutCancelPts * g_effPoint)
         {
            g_lastBrokenBuyLow  = g_buyRefLow;
            g_lastBrokenBuyTime = TimeCurrent();
            g_buyStage = 0;
         }
         else if(TimeCurrent() - g_buyHoldStart >= InpHoldSeconds)
         {
            g_buyStage = 2;
            g_buyArmTime = TimeCurrent();
            g_buyTroughDuringRetest = tick.ask;
         }
      }
      else if(g_buyStage == 2)
      {
         if(tick.ask < g_buyRefLow - InpBreakoutCancelPts * g_effPoint)
         {
            g_lastBrokenBuyLow  = g_buyRefLow;
            g_lastBrokenBuyTime = TimeCurrent();
            g_buyStage = 0;
         }
         else if(TimeCurrent() - g_buyArmTime > InpTriggerExpireSec)
         {
            g_buyStage = 0;
         }
         else
         {
            if(tick.ask < g_buyTroughDuringRetest || g_buyTroughDuringRetest == 0.0)
               g_buyTroughDuringRetest = tick.ask;

            if(g_buyTroughDuringRetest <= g_buyTriggerLine &&
               g_buyTroughDuringRetest >= g_buyRefLow + InpMinPeakCushionPts * g_effPoint)
            {
               double rejectPts = (tick.ask - g_buyTroughDuringRetest) / g_effPoint;
               if(rejectPts >= InpRejectConfirmPts && bar0Time != g_lastBuyBar)
               {
                  if(OpenScalpTrade(ORDER_TYPE_BUY, tick.ask, InpStopLossPoints, InpTakeProfitPoints, g_buyConfluenceTag, g_buySetupRegime, 0.0, 1.0, 1))
                  {
                     g_lastBuyBar = bar0Time;
                     g_buyStage = 0;
                     return;
                  }
               }
            }
         }
      }

      if(g_buyStage == 0)
      {
         bool driftBlocked = (InpUseTrendDriftFilter && driftPts < -InpMaxTrendDriftPts);
         if(!driftBlocked)
         {
            double refLow = MathMin(low0, low1);
            if(lookback > 1 && windowLow < refLow) refLow = windowLow;

            bool isMajorZone = false;
            string zTag      = "M1_LIN";
            bool inActiveZone = CheckMasterZonePermission(false, refLow, tick.ask, isMajorZone, zTag);

            if(inActiveZone)
            {
               int reqImpPts  = (InpAllowZonePocketSetups && isMajorZone) ? InpZonePocketImpulsePts  : InpMinImpulsePts;
               int reqPullPts = (InpAllowZonePocketSetups && isMajorZone) ? InpZonePocketPullbackPts : InpPullbackConfirmPts;

               if(downMovePts >= reqImpPts)
               {
                  bool staircaseBlocked = false;
                  if(InpBlockStaircase && g_lastBrokenBuyTime > 0 &&
                     (TimeCurrent() - g_lastBrokenBuyTime) <= InpStaircaseWindowSec &&
                     refLow < g_lastBrokenBuyLow)
                     staircaseBlocked = true;

                  if(!staircaseBlocked)
                  {
                     double bouncePts = (tick.ask - refLow) / g_effPoint;
                     if(bouncePts >= reqPullPts &&
                        bouncePts <= (reqPullPts + InpPullbackWindowPts))
                     {
                        g_buyStage              = 1;
                        g_buyRefLow             = refLow;
                        g_buyConfirmPrice       = tick.ask;
                        g_buyHoldStart          = TimeCurrent();
                        g_buyTroughDuringRetest = tick.ask;
                        g_buySetupRegime        = isMajorZone ? REGIME_POCKET_BOOSTER : REGIME_STANDARD_TIMING;
                        g_buyConfluenceTag      = zTag;
                        if(InpOffsetMode == OFFSET_FROM_CONFIRM_PRICE)
                           g_buyTriggerLine = NormalizeDouble(g_buyConfirmPrice - InpTriggerOffsetPts * g_effPoint, _Digits);
                        else
                           g_buyTriggerLine = NormalizeDouble(g_buyRefLow + InpTriggerOffsetPts * g_effPoint, _Digits);
                     }
                  }
               }
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//|==================================================================|
//| EXPLICIT ENGINE 5 (MAR 16 -> AUG 31) : 12:43 .SET + ACTIVE ZONES |
//|==================================================================|
//+------------------------------------------------------------------+
int GetActiveMode5SummerWindowAndOpen(double &sessionOpenOut, datetime &sessionStartOut)
{
   datetime normSrv = GetNormalizedServerTime();
   MqlDateTime srvDt;
   TimeToStruct(normSrv, srvDt);
   int srvMin = srvDt.hour * 60 + srvDt.min;
   bool inAsiaSrv = (srvMin >= (InpTokyoStartHour * 60 + 15) && srvMin < (InpTokyoEndHour * 60));

   datetime parisTime = GetTrueParisTime();
   MqlDateTime dt;
   TimeToStruct(parisTime, dt);
   int minOfDay = dt.hour * 60 + dt.min;

   int winCode = 0;
   datetime targetOpenServerTime = 0;

   if(InpSessionScope == SCOPE_ASIA_NIGHT_ONLY)
   {
      if(!inAsiaSrv) return 0;
      winCode = 4;
      MqlDateTime openSrv = srvDt;
      openSrv.hour = InpTokyoStartHour;
      openSrv.min  = 15;
      openSrv.sec  = 0;
      targetOpenServerTime = StructToTime(openSrv) - g_serverToRefShiftSec;
   }
   else if(InpSessionScope == SCOPE_HYBRID_ASIA_AND_US && inAsiaSrv)
   {
      winCode = 4;
      MqlDateTime openSrv = srvDt;
      openSrv.hour = InpTokyoStartHour;
      openSrv.min  = 15;
      openSrv.sec  = 0;
      targetOpenServerTime = StructToTime(openSrv) - g_serverToRefShiftSec;
   }

   if(winCode == 0)
   {
      int startHourParis = 0, startMinParis = 0;
      int usOpenResumeMin = 15 * 60 + 30 + (InpUseUSOpenSettleDelay ? InpUSOpenSettleMinutes : 0);

      if(InpSessionScope != SCOPE_HYBRID_ASIA_AND_US &&
         InpM5_TradeMatinWindow && minOfDay >= (9 * 60) && minOfDay < (12 * 60))
      {
         winCode = 1; startHourParis = 9; startMinParis = 0;
      }
      else if((InpM5_TradeUSWindow || InpSessionScope == SCOPE_HYBRID_ASIA_AND_US) &&
              minOfDay >= usOpenResumeMin && minOfDay < (18 * 60))
      {
         winCode = 2; startHourParis = 15; startMinParis = 30;
      }
      else if(InpM5_TradeSoirWindow && minOfDay >= (19 * 60) && minOfDay <= (21 * 60 + 30))
      {
         winCode = 3; startHourParis = 19; startMinParis = 0;
      }
      else
      {
         return 0;
      }

      MqlDateTime openDt = dt;
      openDt.hour = startHourParis;
      openDt.min  = startMinParis;
      openDt.sec  = 0;
      long parisToServerSec = (long)TimeCurrent() - (long)parisTime;
      targetOpenServerTime = StructToTime(openDt) + (datetime)parisToServerSec;
   }

   int uniqueSessionId = srvDt.year * 100000 + srvDt.mon * 1000 + srvDt.day * 10 + winCode;
   if(uniqueSessionId != g_m5SessionId)
   {
      g_m5SessionId        = uniqueSessionId;
      g_m5SessionStartTime = targetOpenServerTime;

      int barIdx = iBarShift(_Symbol, PERIOD_M1, targetOpenServerTime, false);
      if(barIdx >= 0)
         g_m5SessionOpenPrice = iOpen(_Symbol, PERIOD_M1, barIdx);
      else
         g_m5SessionOpenPrice = SymbolInfoDouble(_Symbol, SYMBOL_BID);

      g_m5SessionHigh      = g_m5SessionOpenPrice;
      g_m5SessionLow       = g_m5SessionOpenPrice;
      g_m5BlockingHigh     = 0.0;
      g_m5BlockingHighTime = 0;
      g_m5BlockingLow      = 0.0;
      g_m5BlockingLowTime  = 0;
      g_m5LockedHighLevel  = 0.0;
      g_m5LockedHighUntil  = 0;
      g_m5LockedLowLevel   = 0.0;
      g_m5LockedLowUntil   = 0;
   }

   sessionOpenOut  = g_m5SessionOpenPrice;
   sessionStartOut = g_m5SessionStartTime;
   return winCode;
}

void ProcessMode5_SummerADM(double atrPts)
{
   double sessionOpen = 0.0;
   datetime sessionStart = 0;
   int winCode = GetActiveMode5SummerWindowAndOpen(sessionOpen, sessionStart);
   if(winCode == 0 || sessionOpen <= 0.0)
   {
      ResetAllSetups();
      return;
   }

   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick)) return;

   if(tick.bid > g_m5SessionHigh) g_m5SessionHigh = tick.bid;
   if(tick.ask < g_m5SessionLow)  g_m5SessionLow  = tick.ask;

   if(TimeCurrent() - sessionStart < InpM5_OpenSettleSeconds)
      return;

   MqlRates rates[];
   ArraySetAsSeries(rates, true);
   if(CopyRates(_Symbol, PERIOD_M1, 0, 4, rates) < 4) return;
   datetime bar0Time = rates[0].time;

   int reqSessionAmpPts = InpM5_USMinSessionAmp;
   if(winCode == 4)      reqSessionAmpPts = InpM5_AsiaMinSessionAmp;
   else if(winCode == 1) reqSessionAmpPts = InpM5_MatinMinSessionAmp;

   if(InpEnableSell)
   {
      if(g_sellStage == 1)
      {
         if(tick.bid > g_sellRefHigh + InpBreakoutCancelPts * g_effPoint)
         {
            g_lastBrokenSellHigh = g_sellRefHigh;
            g_lastBrokenSellTime = TimeCurrent();
            g_sellStage = 0;
         }
         else if(TimeCurrent() - g_sellHoldStart >= InpM5_MinHoldBeforeRetest)
         {
            g_sellStage            = 2;
            g_sellArmTime          = TimeCurrent();
            g_sellPeakDuringRetest = tick.bid;
         }
      }
      else if(g_sellStage == 2)
      {
         if(tick.bid > g_sellRefHigh + InpBreakoutCancelPts * g_effPoint)
         {
            g_lastBrokenSellHigh = g_sellRefHigh;
            g_lastBrokenSellTime = TimeCurrent();
            g_sellStage = 0;
         }
         else if(TimeCurrent() - g_sellArmTime > InpM5_TriggerExpireSec)
         {
            g_sellStage = 0;
         }
         else
         {
            if(InpM5_MaxReturnSpeedPts3s > 0 && GetMaxMoveInLastSeconds(3, true) > InpM5_MaxReturnSpeedPts3s)
            {
               g_sellStage = 0;
               return;
            }

            if(tick.bid > g_sellPeakDuringRetest) g_sellPeakDuringRetest = tick.bid;

            bool flagBlocked = (InpM5_BlockBullBearFlags && IsContinuationFlagForming_M1(true));

            if(!flagBlocked &&
               g_sellPeakDuringRetest >= g_sellTriggerLine &&
               g_sellPeakDuringRetest <= g_sellRefHigh - 2.0 * g_effPoint)
            {
               double rejectPts = (g_sellPeakDuringRetest - tick.bid) / g_effPoint;
               if(rejectPts >= InpM5_EntryRejectPts && bar0Time != g_lastSellBar)
               {
                  double invalidBidPrice = g_sellRefHigh + InpM5_TrueInvalidBeyondPts * g_effPoint;
                  if(OpenScalpTrade(ORDER_TYPE_SELL, tick.bid, InpM5_StopLossLotPts, InpM5_TakeProfitPts, g_sellConfluenceTag, g_sellSetupRegime, invalidBidPrice, 1.0, 5))
                  {
                     g_lastSellBar        = bar0Time;
                     g_m5LockedHighLevel  = g_sellRefHigh;
                     g_m5LockedHighUntil  = TimeCurrent() + InpM5_LevelLockMinutes * 60;
                     g_sellStage          = 0;
                     g_m5BlockingHigh     = 0.0;
                     g_m5BlockingHighTime = 0;
                     return;
                  }
               }
            }
         }
      }

      if(g_sellStage == 0)
      {
         double ampFromOpenPts = (tick.bid - sessionOpen) / g_effPoint;
         bool atSessionExtreme = (tick.bid >= g_m5SessionHigh - 15.0 * g_effPoint);
         bool levelAlreadyTraded = (TimeCurrent() < g_m5LockedHighUntil && MathAbs(tick.bid - g_m5LockedHighLevel) / g_effPoint <= 45.0);

         if(!levelAlreadyTraded && atSessionExtreme &&
            ampFromOpenPts >= reqSessionAmpPts &&
            GetMaxMoveInLastSeconds(InpM5_DynMaxSeconds, true) >= InpM5_DynMinPts)
         {
            if(tick.bid >= g_m5BlockingHigh)
            {
               g_m5BlockingHigh     = tick.bid;
               g_m5BlockingHighTime = TimeCurrent();
            }
         }

         if(g_m5BlockingHigh > 0.0 && g_m5BlockingHighTime > 0)
         {
            long elapsedSinceBlock = (long)(TimeCurrent() - g_m5BlockingHighTime);
            if(tick.bid > g_m5BlockingHigh + InpBreakoutCancelPts * g_effPoint || elapsedSinceBlock > InpM5_MatMaxSeconds + 3)
            {
               g_m5BlockingHigh     = 0.0;
               g_m5BlockingHighTime = 0;
            }
            else if(elapsedSinceBlock <= InpM5_MatMaxSeconds)
            {
               double returnPts = (g_m5BlockingHigh - tick.bid) / g_effPoint;
               if(returnPts >= InpM5_MatMinReturnPts)
               {
                  bool isMajZone = false;
                  string zTag    = "M5_ADM";
                  bool inZone    = CheckMasterZonePermission(true, g_m5BlockingHigh, tick.bid, isMajZone, zTag);

                  int matScore     = (returnPts >= InpM5_MatMinReturnPts + 25) ? 2 : 1;
                  int zoneScore    = (InpZoneEngineMode == ZONE_MODE_0_BASELINE_NO_ZONES) ? 2 : (inZone ? (isMajZone ? 2 : 1) : 0);
                  int retraceScore = GetImpulseRetracementScore_0To2(true, InpM5_Retrace1ScorePts, InpM5_Retrace2ScorePts);
                  int totalScore   = matScore + zoneScore + retraceScore;

                  bool staircaseBlocked = (InpBlockStaircase && g_lastBrokenSellTime > 0 &&
                                           (TimeCurrent() - g_lastBrokenSellTime) <= InpStaircaseWindowSec &&
                                           g_m5BlockingHigh > g_lastBrokenSellHigh);

                  if(!staircaseBlocked && inZone && totalScore >= InpM5_MinADMScore &&
                     CheckWickMattressAndInverse(true, g_m5BlockingHigh))
                  {
                     g_sellStage            = 1;
                     g_sellRefHigh          = g_m5BlockingHigh;
                     g_sellHoldStart        = TimeCurrent();
                     g_sellPeakDuringRetest = tick.bid;
                     g_sellSetupRegime      = isMajZone ? REGIME_POCKET_BOOSTER : REGIME_STANDARD_TIMING;
                     g_sellConfluenceTag    = "M5_" + zTag;
                     g_sellTriggerLine      = NormalizeDouble(g_sellRefHigh - InpM5_RetestZoneOffsetPts * g_effPoint, _Digits);
                  }
                  g_m5BlockingHigh     = 0.0;
                  g_m5BlockingHighTime = 0;
               }
            }
         }
      }
   }

   if(InpEnableBuy)
   {
      if(g_buyStage == 1)
      {
         if(tick.ask < g_buyRefLow - InpBreakoutCancelPts * g_effPoint)
         {
            g_lastBrokenBuyLow  = g_buyRefLow;
            g_lastBrokenBuyTime = TimeCurrent();
            g_buyStage = 0;
         }
         else if(TimeCurrent() - g_buyHoldStart >= InpM5_MinHoldBeforeRetest)
         {
            g_buyStage              = 2;
            g_buyArmTime            = TimeCurrent();
            g_buyTroughDuringRetest = tick.ask;
         }
      }
      else if(g_buyStage == 2)
      {
         if(tick.ask < g_buyRefLow - InpBreakoutCancelPts * g_effPoint)
         {
            g_lastBrokenBuyLow  = g_buyRefLow;
            g_lastBrokenBuyTime = TimeCurrent();
            g_buyStage = 0;
         }
         else if(TimeCurrent() - g_buyArmTime > InpM5_TriggerExpireSec)
         {
            g_buyStage = 0;
         }
         else
         {
            if(InpM5_MaxReturnSpeedPts3s > 0 && GetMaxMoveInLastSeconds(3, false) > InpM5_MaxReturnSpeedPts3s)
            {
               g_buyStage = 0;
               return;
            }

            if(tick.ask < g_buyTroughDuringRetest || g_buyTroughDuringRetest == 0.0)
               g_buyTroughDuringRetest = tick.ask;

            bool flagBlocked = (InpM5_BlockBullBearFlags && IsContinuationFlagForming_M1(false));
            bool buyAbsorbed = (!InpM5_RequireBuyAbsorption || IsBuyAbsorptionConfirmed_M1(g_buyRefLow, g_buyTroughDuringRetest));

            if(!flagBlocked && buyAbsorbed &&
               g_buyTroughDuringRetest <= g_buyTriggerLine &&
               g_buyTroughDuringRetest >= g_buyRefLow + 2.0 * g_effPoint)
            {
               double rejectPts = (tick.ask - g_buyTroughDuringRetest) / g_effPoint;
               if(rejectPts >= InpM5_EntryRejectPts && bar0Time != g_lastBuyBar)
               {
                  double invalidAskPrice = g_buyRefLow - InpM5_TrueInvalidBeyondPts * g_effPoint;
                  if(OpenScalpTrade(ORDER_TYPE_BUY, tick.ask, InpM5_StopLossLotPts, InpM5_TakeProfitPts, g_buyConfluenceTag, g_buySetupRegime, invalidAskPrice, 1.0, 5))
                  {
                     g_lastBuyBar        = bar0Time;
                     g_m5LockedLowLevel  = g_buyRefLow;
                     g_m5LockedLowUntil  = TimeCurrent() + InpM5_LevelLockMinutes * 60;
                     g_buyStage          = 0;
                     g_m5BlockingLow     = 0.0;
                     g_m5BlockingLowTime = 0;
                     return;
                  }
               }
            }
         }
      }

      if(g_buyStage == 0)
      {
         double ampFromOpenPts = (sessionOpen - tick.ask) / g_effPoint;
         bool atSessionExtreme = (tick.ask <= g_m5SessionLow + 15.0 * g_effPoint);
         bool levelAlreadyTraded = (TimeCurrent() < g_m5LockedLowUntil && MathAbs(tick.ask - g_m5LockedLowLevel) / g_effPoint <= 45.0);

         if(!levelAlreadyTraded && atSessionExtreme &&
            ampFromOpenPts >= reqSessionAmpPts &&
            GetMaxMoveInLastSeconds(InpM5_DynMaxSeconds, false) >= InpM5_DynMinPts)
         {
            if(g_m5BlockingLow == 0.0 || tick.ask <= g_m5BlockingLow)
            {
               g_m5BlockingLow     = tick.ask;
               g_m5BlockingLowTime = TimeCurrent();
            }
         }

         if(g_m5BlockingLow > 0.0 && g_m5BlockingLowTime > 0)
         {
            long elapsedSinceBlock = (long)(TimeCurrent() - g_m5BlockingLowTime);
            if(tick.ask < g_m5BlockingLow - InpBreakoutCancelPts * g_effPoint || elapsedSinceBlock > InpM5_MatMaxSeconds + 3)
            {
               g_m5BlockingLow     = 0.0;
               g_m5BlockingLowTime = 0;
            }
            else if(elapsedSinceBlock <= InpM5_MatMaxSeconds)
            {
               double returnPts = (tick.ask - g_m5BlockingLow) / g_effPoint;
               if(returnPts >= InpM5_MatMinReturnPts)
               {
                  bool isMajZone = false;
                  string zTag    = "M5_ADM";
                  bool inZone    = CheckMasterZonePermission(false, g_m5BlockingLow, tick.ask, isMajZone, zTag);

                  int matScore     = (returnPts >= InpM5_MatMinReturnPts + 25) ? 2 : 1;
                  int zoneScore    = (InpZoneEngineMode == ZONE_MODE_0_BASELINE_NO_ZONES) ? 2 : (inZone ? (isMajZone ? 2 : 1) : 0);
                  int retraceScore = GetImpulseRetracementScore_0To2(false, InpM5_Retrace1ScorePts, InpM5_Retrace2ScorePts);
                  int totalScore   = matScore + zoneScore + retraceScore;

                  bool staircaseBlocked = (InpBlockStaircase && g_lastBrokenBuyTime > 0 &&
                                           (TimeCurrent() - g_lastBrokenBuyTime) <= InpStaircaseWindowSec &&
                                           g_m5BlockingLow < g_lastBrokenBuyLow);

                  if(!staircaseBlocked && inZone && totalScore >= InpM5_MinADMScore &&
                     CheckWickMattressAndInverse(false, g_m5BlockingLow))
                  {
                     g_buyStage              = 1;
                     g_buyRefLow             = g_m5BlockingLow;
                     g_buyHoldStart          = TimeCurrent();
                     g_buyTroughDuringRetest = tick.ask;
                     g_buySetupRegime        = isMajZone ? REGIME_POCKET_BOOSTER : REGIME_STANDARD_TIMING;
                     g_buyConfluenceTag      = "M5_" + zTag;
                     g_buyTriggerLine        = NormalizeDouble(g_buyRefLow + InpM5_RetestZoneOffsetPts * g_effPoint, _Digits);
                  }
                  g_m5BlockingLow     = 0.0;
                  g_m5BlockingLowTime = 0;
               }
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Manage Open Positions for MODE 5 Summer ADM (45p TP + 28p FastBE)|
//+------------------------------------------------------------------+
void ManagePositions_Mode5SummerADM()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;

      int trkIdx = GetTrackedIndex(ticket, true);
      if(g_trackedOriginEngine[trkIdx] != 5) continue;

      double openPrice  = PositionGetDouble(POSITION_PRICE_OPEN);
      double currentSL  = PositionGetDouble(POSITION_SL);
      double currentTP  = PositionGetDouble(POSITION_TP);
      datetime openTime = (datetime)PositionGetInteger(POSITION_TIME);
      long posType      = PositionGetInteger(POSITION_TYPE);

      MqlTick tick;
      if(!SymbolInfoTick(_Symbol, tick)) continue;

      double profitPts = (posType == POSITION_TYPE_BUY)
                         ? (tick.bid - openPrice) / g_effPoint
                         : (openPrice - tick.ask) / g_effPoint;

      if(profitPts > g_trackedMFE[trkIdx]) g_trackedMFE[trkIdx] = profitPts;

      double invalidPrice = g_trackedInvalidPrice[trkIdx];
      long holdSec = (long)(TimeCurrent() - openTime);

      if(invalidPrice > 0.0 && holdSec >= 18)
      {
         if(posType == POSITION_TYPE_SELL && tick.bid >= invalidPrice)
         {
            if(trade.PositionClose(ticket)) ReleaseTrackedTicket(ticket);
            continue;
         }
         if(posType == POSITION_TYPE_BUY && tick.ask <= invalidPrice)
         {
            if(trade.PositionClose(ticket)) ReleaseTrackedTicket(ticket);
            continue;
         }
      }

      if(InpM5_MaxTradeDurationSec > 0 && holdSec >= InpM5_MaxTradeDurationSec && profitPts <= -45.0)
      {
         if(trade.PositionClose(ticket)) ReleaseTrackedTicket(ticket);
         continue;
      }

      if(InpM5_FastBETriggerPts > 0 && profitPts >= InpM5_FastBETriggerPts)
      {
         if(posType == POSITION_TYPE_BUY)
         {
            double lockSL = NormalizeDouble(openPrice + InpM5_FastBEOffsetPts * g_effPoint, _Digits);
            if(lockSL > currentSL + 0.5 * _Point && lockSL < tick.bid - 2.0 * _Point)
               trade.PositionModify(ticket, lockSL, currentTP);
         }
         else if(posType == POSITION_TYPE_SELL)
         {
            double lockSL = NormalizeDouble(openPrice - InpM5_FastBEOffsetPts * g_effPoint, _Digits);
            if((currentSL == 0.0 || lockSL < currentSL - 0.5 * _Point) && lockSL > tick.ask + 2.0 * _Point)
               trade.PositionModify(ticket, lockSL, currentTP);
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Manage Open Positions for MODE 1                                 |
//+------------------------------------------------------------------+
void ManagePositions_Mode1()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;

      int trkIdx = GetTrackedIndex(ticket, true);
      if(g_trackedOriginEngine[trkIdx] == 5) continue;

      double openPrice  = PositionGetDouble(POSITION_PRICE_OPEN);
      double currentSL  = PositionGetDouble(POSITION_SL);
      double currentTP  = PositionGetDouble(POSITION_TP);
      double currentVol = PositionGetDouble(POSITION_VOLUME);
      datetime openTime = (datetime)PositionGetInteger(POSITION_TIME);
      long posType      = PositionGetInteger(POSITION_TYPE);

      MqlTick tick;
      if(!SymbolInfoTick(_Symbol, tick)) continue;

      double profitPts = (posType == POSITION_TYPE_BUY)
                         ? (tick.bid - openPrice) / g_effPoint
                         : (openPrice - tick.ask) / g_effPoint;

      if(profitPts > g_trackedMFE[trkIdx]) g_trackedMFE[trkIdx] = profitPts;
      double peakMFE = g_trackedMFE[trkIdx];

      bool isBELocked = false;
      if(posType == POSITION_TYPE_BUY  && currentSL > openPrice + 0.5 * g_effPoint) isBELocked = true;
      if(posType == POSITION_TYPE_SELL && currentSL > 0.0 && currentSL < openPrice - 0.5 * g_effPoint) isBELocked = true;

      long holdSec = (long)(TimeCurrent() - openTime);

      if(InpUseDeepStagnantCut && !isBELocked &&
         holdSec >= InpDeepStagnantSec &&
         peakMFE <= (double)InpDeepStagnantMaxMFE &&
         profitPts <= -(double)InpDeepStagnantLossPts)
      {
         if(trade.PositionClose(ticket)) ReleaseTrackedTicket(ticket);
         continue;
      }
      if(InpUseStagnantCut && !isBELocked &&
         holdSec >= InpStagnantCutSec &&
         profitPts <= -(double)InpStagnantMinLossPts)
      {
         if(trade.PositionClose(ticket)) ReleaseTrackedTicket(ticket);
         continue;
      }

      if(InpMaxHoldSeconds > 0 && holdSec >= InpMaxHoldSeconds)
      {
         if(!InpSkipTimeStopOnBE || !isBELocked)
         {
            if(trade.PositionClose(ticket)) ReleaseTrackedTicket(ticket);
            continue;
         }
      }

      if(InpM1_UsePartialCloseL2 && !g_trackedPartialDone[trkIdx] && profitPts >= InpBE2TriggerPts)
      {
         double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
         double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
         if(stepLot <= 0.0) stepLot = 0.01;
         if(minLot  <= 0.0) minLot  = 0.01;
         double closeVol = MathFloor((currentVol * InpPartialCloseRatio) / stepLot) * stepLot;
         closeVol = NormalizeDouble(closeVol, 2);
         if(closeVol >= minLot && (currentVol - closeVol) >= minLot)
         {
            if(trade.PositionClosePartial(ticket, closeVol))
            {
               g_trackedPartialDone[trkIdx] = true;
               if(!PositionSelectByTicket(ticket)) continue;
               currentSL = PositionGetDouble(POSITION_SL);
            }
         }
         else g_trackedPartialDone[trkIdx] = true;
      }

      double targetSL = 0.0;
      if(posType == POSITION_TYPE_BUY)
      {
         if(InpUseSafetyLock && profitPts >= InpSafetyTriggerPts)
         {
            double lockSL = NormalizeDouble(openPrice + InpSafetyOffsetPts * g_effPoint, _Digits);
            if(lockSL > targetSL) targetSL = lockSL;
         }
         if(InpUseProgressiveBE)
         {
            if(profitPts >= InpBE1TriggerPts)
            {
               double sl1 = NormalizeDouble(openPrice + InpBE1OffsetPts * g_effPoint, _Digits);
               if(sl1 > targetSL) targetSL = sl1;
            }
            if(profitPts >= InpBE2TriggerPts)
            {
               double sl2 = NormalizeDouble(openPrice + InpBE2OffsetPts * g_effPoint, _Digits);
               if(sl2 > targetSL) targetSL = sl2;
            }
            if(profitPts >= InpBE3TriggerPts)
            {
               double sl3 = NormalizeDouble(openPrice + InpBE3OffsetPts * g_effPoint, _Digits);
               if(sl3 > targetSL) targetSL = sl3;
            }
         }
         if(InpUseTrailingStop && profitPts >= InpTrailStartPts)
         {
            int activeTrailDist = (InpUseTightenTrailHighProfit && profitPts >= InpTightTrailTriggerPts)
                                  ? InpTightTrailingDistPts : InpTrailingDistPts;
            double trailSL = NormalizeDouble(tick.bid - activeTrailDist * g_effPoint, _Digits);
            if(trailSL > currentSL + InpTrailingStepPts * g_effPoint && trailSL > targetSL)
               targetSL = trailSL;
         }
         if(targetSL > currentSL + 0.5 * _Point && targetSL < tick.bid - 2.0 * _Point)
            trade.PositionModify(ticket, targetSL, currentTP);
      }
      else if(posType == POSITION_TYPE_SELL)
      {
         if(InpUseSafetyLock && profitPts >= InpSafetyTriggerPts)
         {
            double lockSL = NormalizeDouble(openPrice - InpSafetyOffsetPts * g_effPoint, _Digits);
            if(targetSL == 0.0 || lockSL < targetSL) targetSL = lockSL;
         }
         if(InpUseProgressiveBE)
         {
            if(profitPts >= InpBE1TriggerPts)
            {
               double sl1 = NormalizeDouble(openPrice - InpBE1OffsetPts * g_effPoint, _Digits);
               if(targetSL == 0.0 || sl1 < targetSL) targetSL = sl1;
            }
            if(profitPts >= InpBE2TriggerPts)
            {
               double sl2 = NormalizeDouble(openPrice - InpBE2OffsetPts * g_effPoint, _Digits);
               if(targetSL == 0.0 || sl2 < targetSL) targetSL = sl2;
            }
            if(profitPts >= InpBE3TriggerPts)
            {
               double sl3 = NormalizeDouble(openPrice - InpBE3OffsetPts * g_effPoint, _Digits);
               if(targetSL == 0.0 || sl3 < targetSL) targetSL = sl3;
            }
         }
         if(InpUseTrailingStop && profitPts >= InpTrailStartPts)
         {
            int activeTrailDist = (InpUseTightenTrailHighProfit && profitPts >= InpTightTrailTriggerPts)
                                  ? InpTightTrailingDistPts : InpTrailingDistPts;
            double trailSL = NormalizeDouble(tick.ask + activeTrailDist * g_effPoint, _Digits);
            if((currentSL == 0.0 || trailSL < currentSL - InpTrailingStepPts * g_effPoint) &&
               (targetSL == 0.0 || trailSL < targetSL))
               targetSL = trailSL;
         }
         if(targetSL > 0.0 && (currentSL == 0.0 || targetSL < currentSL - 0.5 * _Point) && targetSL > tick.ask + 2.0 * _Point)
            trade.PositionModify(ticket, targetSL, currentTP);
      }
   }
}

//+------------------------------------------------------------------+
//| Dynamic Lot Sizing & Order Execution                             |
//+------------------------------------------------------------------+
double GetRiskBaseCapital()
{
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   if(InpAutoRiskBase == RISK_BASE_BALANCE) return bal;
   if(InpAutoRiskBase == RISK_BASE_EQUITY)  return eq;
   return MathMin(bal, eq);
}

double GetOpenPositionsSLRiskUSD()
{
   double totalRiskUSD = 0.0;
   double tickVal  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tickVal <= 0.0 || tickSize <= 0.0) return 0.0;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;

      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double slPrice   = PositionGetDouble(POSITION_SL);
      double vol       = PositionGetDouble(POSITION_VOLUME);
      long   posType   = PositionGetInteger(POSITION_TYPE);
      if(slPrice <= 0.0) continue;

      double slDistPrice = 0.0;
      if(posType == POSITION_TYPE_BUY && slPrice < openPrice)  slDistPrice = openPrice - slPrice;
      if(posType == POSITION_TYPE_SELL && slPrice > openPrice) slDistPrice = slPrice - openPrice;
      if(slDistPrice > 0.0)
         totalRiskUSD += (slDistPrice / tickSize) * tickVal * vol;
   }
   return totalRiskUSD;
}

double CalculateDynamicLot(int slPoints, int activeRegime, double lotScale = 1.0)
{
   double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(minLot <= 0.0)  minLot  = 0.01;
   if(maxLot <= 0.0)  maxLot  = 100.0;
   if(stepLot <= 0.0) stepLot = 0.01;

   double rawLot = InpLotSize * lotScale;
   if(InpLotMode != LOT_MODE_FIXED_LOT && slPoints > 0)
   {
      double riskBudgetUSD = InpFixedRiskUSD * lotScale;
      if(InpLotMode == LOT_MODE_AUTOMATIC_RISK)
      {
         double riskPct = (activeRegime == REGIME_POCKET_BOOSTER) ? InpBoosterRiskPercent : InpAutoRiskPercent;
         riskBudgetUSD  = GetRiskBaseCapital() * (riskPct / 100.0) * lotScale;
      }

      if(InpDeductOpenPosRisk)
      {
         double openRisk = GetOpenPositionsSLRiskUSD();
         double fullBudget = GetRiskBaseCapital() * (InpAutoRiskPercent / 100.0);
         double availBudget = MathMax(0.0, fullBudget - openRisk);
         if(riskBudgetUSD > availBudget) riskBudgetUSD = availBudget;
      }

      if(InpCapLotByDailyLoss && InpUseDailyLossLimit)
      {
         double maxDailyLoss = GetAllowedDailyLossUSD();
         if(maxDailyLoss > 0.0)
         {
            double currentDailyPnL = GetCurrentDailyPnL();
            double remainingDailyAllowance = (maxDailyLoss - InpDailyLossBufferUSD) + currentDailyPnL;
            if(remainingDailyAllowance <= 0.0) return 0.0;
            if(riskBudgetUSD > remainingDailyAllowance) riskBudgetUSD = remainingDailyAllowance;
         }
      }

      double slPriceDist = slPoints * g_effPoint;
      double tickVal     = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
      double tickSize    = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
      if(tickVal > 0.0 && tickSize > 0.0 && slPriceDist > 0.0)
      {
         double lossPer1Lot = (slPriceDist / tickSize) * tickVal;
         if(lossPer1Lot > 0.0) rawLot = riskBudgetUSD / lossPer1Lot;
      }
   }

   double effectiveMin = MathMax(minLot, InpMinAllowedLot);
   double effectiveMax = MathMin(maxLot, InpMaxAllowedLot);
   rawLot = MathFloor(rawLot / stepLot) * stepLot;
   if(rawLot < effectiveMin) rawLot = effectiveMin;
   if(rawLot > effectiveMax) rawLot = effectiveMax;
   return NormalizeDouble(rawLot, 2);
}

bool OpenScalpTrade(ENUM_ORDER_TYPE type, double entryPrice, int slPts, int tpPts, string tag, int activeRegime, double invalidPrice, double lotScale, int originEngine)
{
   int maxAllowedSpread = (originEngine == 5) ? InpM5SummerMaxSpreadPts : InpMaxSpreadPoints;
   if(GetSpreadPts() > maxAllowedSpread) return false;

   double lot = CalculateDynamicLot(slPts, activeRegime, lotScale);
   if(lot <= 0.0) return false;

   double slDist = slPts * g_effPoint;
   double tpDist = tpPts * g_effPoint;
   double sl = 0.0, tp = 0.0;

   if(type == ORDER_TYPE_BUY)
   {
      if(slPts > 0) sl = NormalizeDouble(entryPrice - slDist, _Digits);
      if(tpPts > 0) tp = NormalizeDouble(entryPrice + tpDist, _Digits);
   }
   else
   {
      if(slPts > 0) sl = NormalizeDouble(entryPrice + slDist, _Digits);
      if(tpPts > 0) tp = NormalizeDouble(entryPrice - tpDist, _Digits);
   }

   string comment = "XSC97_" + tag;
   bool res = false;
   if(type == ORDER_TYPE_BUY)
      res = trade.Buy(lot, _Symbol, entryPrice, sl, tp, comment);
   else
      res = trade.Sell(lot, _Symbol, entryPrice, sl, tp, comment);

   if(res && trade.ResultRetcode() == TRADE_RETCODE_DONE)
   {
      g_dailyTradesCount++;
      ulong posTicket = trade.ResultOrder();
      if(posTicket > 0)
      {
         int idx = GetTrackedIndex(posTicket, true);
         g_trackedInvalidPrice[idx] = invalidPrice;
         g_trackedOriginEngine[idx] = originEngine;
      }
      return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Master Session, Scope, US Settle & Red-News Day Gatekeeper       |
//+------------------------------------------------------------------+
bool IsSessionAllowed()
{
   datetime normTime = GetNormalizedServerTime();
   MqlDateTime dt;
   TimeToStruct(normTime, dt);

   if(dt.day_of_week == 0 || dt.day_of_week == 6) return false;
   if(dt.day_of_week == 1 && !InpTradeMonday)    return false;
   if(dt.day_of_week == 2 && !InpTradeTuesday)   return false;
   if(dt.day_of_week == 3 && !InpTradeWednesday) return false;
   if(dt.day_of_week == 4 && !InpTradeThursday)  return false;
   if(dt.day_of_week == 5 && !InpTradeFriday)    return false;

   if(IsBlockedByMajorUSRedNewsDay(normTime))
      return false;

   if(IsInUSStabilizationPause())
      return false;

   int minOfDay = dt.hour * 60 + dt.min;

   if(InpBlockRollover)
   {
      if(minOfDay >= (22 * 60 + 30) || minOfDay < (1 * 60 + 15))
         return false;
   }

   if(InpBlockTopOfHour && !IsUsingMode5SummerADMNow())
   {
      if(dt.min >= 58 || dt.min <= 2)
         return false;
   }

   bool inAsiaWindow   = (minOfDay >= (InpTokyoStartHour * 60 + 15) && minOfDay < (InpTokyoEndHour * 60));
   bool inLondonWindow = (minOfDay >= (InpLondonStartHour * 60)     && minOfDay < (InpLondonEndHour * 60 + 30));
   bool inUSWindow     = (minOfDay >= (InpUSStartHour * 60 + 30)    && minOfDay < (InpUSEndHour * 60));
   bool inLateUSWindow = (minOfDay >= (21 * 60)                     && minOfDay < (22 * 60 + 30));

   if(InpSessionScope == SCOPE_ASIA_NIGHT_ONLY)
      return inAsiaWindow;

   if(InpSessionScope == SCOPE_DAY_SESSIONS_ONLY)
   {
      if(inAsiaWindow) return false;
   }
   else if(InpSessionScope == SCOPE_HYBRID_ASIA_AND_US)
   {
      if(!inAsiaWindow && !inUSWindow && !inLateUSWindow) return false;
   }

   if(IsUsingMode5SummerADMNow())
   {
      double dummyOpen = 0.0;
      datetime dummyStart = 0;
      return (GetActiveMode5SummerWindowAndOpen(dummyOpen, dummyStart) != 0);
   }

   if(!InpUseSessionFilter) return true;

   bool allowTokyo  = (InpTradeTokyoSession  && inAsiaWindow);
   bool allowLondon = (InpTradeLondonSession && inLondonWindow);
   bool allowUS     = (InpTradeUSSession     && inUSWindow);
   bool allowLateUS = (InpTradeLateUSSession && inLateUSWindow);
   return (allowTokyo || allowLondon || allowUS || allowLateUS);
}

void CheckNewsFilter()
{
   if(!InpUseNewsFilter || MQLInfoInteger(MQL_TESTER))
   {
      g_newsBlocked = false;
      return;
   }
   if(TimeCurrent() - g_lastNewsCheck < 15) return;
   g_lastNewsCheck = TimeCurrent();

   MqlCalendarValue values[];
   datetime from = TimeTradeServer() - InpNewsAfterMin * 60;
   datetime to   = TimeTradeServer() + InpNewsBeforeMin * 60;
   g_newsBlocked = false;
   if(CalendarValueHistory(values, from, to, NULL, "USD") > 0)
   {
      for(int i = 0; i < ArraySize(values); i++)
      {
         MqlCalendarEvent ev;
         if(CalendarEventById(values[i].event_id, ev) && ev.importance == CALENDAR_IMPORTANCE_HIGH)
         {
            g_newsBlocked = true;
            g_newsEventName = ev.name;
            CloseAllPositions();
            return;
         }
      }
   }
}

void InitDailyTracker()
{
   datetime normNow = GetNormalizedServerTime() - InpDailyResetHour * 3600;
   MqlDateTime dt;
   TimeToStruct(normNow, dt);
   dt.hour = 0; dt.min = 0; dt.sec = 0;
   g_currentDayDate    = StructToTime(dt);
   g_dailyStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   g_dailyStartEquity  = AccountInfoDouble(ACCOUNT_EQUITY);
   g_dailyTradesCount  = 0;
   g_dailyLocked       = false;
   g_dailyLockReason   = "";
}

void CheckDailyReset()
{
   datetime normNow = GetNormalizedServerTime() - InpDailyResetHour * 3600;
   MqlDateTime dt;
   TimeToStruct(normNow, dt);
   dt.hour = 0; dt.min = 0; dt.sec = 0;
   datetime dayDate = StructToTime(dt);
   if(dayDate != g_currentDayDate)
   {
      g_currentDayDate    = dayDate;
      g_dailyStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
      g_dailyStartEquity  = AccountInfoDouble(ACCOUNT_EQUITY);
      g_dailyTradesCount  = 0;
      g_dailyLocked       = false;
      g_dailyLockReason   = "";
      ResetAllSetups();
   }
}

double GetCurrentDailyPnL()
{
   double balDiff = AccountInfoDouble(ACCOUNT_BALANCE) - g_dailyStartBalance;
   double eqDiff  = AccountInfoDouble(ACCOUNT_EQUITY)  - g_dailyStartBalance;
   return MathMin(balDiff, eqDiff);
}

double GetAllowedDailyLossUSD()
{
   double limitUSD = InpMaxDailyLossUSD;
   if(InpMaxDailyLossPercent > 0.0)
   {
      double pctLimit = g_dailyStartBalance * (InpMaxDailyLossPercent / 100.0);
      if(limitUSD <= 0.0 || pctLimit < limitUSD) limitUSD = pctLimit;
   }
   return limitUSD;
}

void CheckDailyLimits()
{
   if(g_dailyLocked)
   {
      if(CountOpenPositions() > 0) CloseAllPositions();
      return;
   }
   double dailyPnL = GetCurrentDailyPnL();
   if(InpUseDailyLossLimit)
   {
      double maxLoss = GetAllowedDailyLossUSD();
      if(maxLoss > 0.0 && dailyPnL <= -(maxLoss - InpDailyLossBufferUSD))
      {
         g_dailyLocked     = true;
         g_dailyLockReason = "DAILY LOSS BREAKER";
         CloseAllPositions();
         ResetAllSetups();
         int mIdx = GetOrCreateMonthSlot(TimeCurrent());
         g_monthStats[mIdx].dailyHaltsCount++;
         return;
      }
   }

   if(InpUseDailyTarget && InpDailyTargetUSD > 0.0)
   {
      double realizedPnL = AccountInfoDouble(ACCOUNT_BALANCE) - g_dailyStartBalance;
      if(realizedPnL >= InpDailyTargetUSD || dailyPnL >= InpDailyTargetUSD)
      {
         g_dailyLocked     = true;
         g_dailyLockReason = "DAILY TARGET LOCKED";
         CloseAllPositions();
         ResetAllSetups();
      }
   }
}

//+------------------------------------------------------------------+
//| Utility Functions                                                |
//+------------------------------------------------------------------+
void ResetAllSetups()
{
   g_sellStage          = 0;
   g_buyStage           = 0;
   g_m5BlockingHigh     = 0.0;
   g_m5BlockingHighTime = 0;
   g_m5BlockingLow      = 0.0;
   g_m5BlockingLowTime  = 0;
}

int GetSpreadPts()
{
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick)) return 999;
   return (int)MathRound((tick.ask - tick.bid) / g_effPoint);
}

double GetATRPts()
{
   if(g_atrHandleM1 == INVALID_HANDLE) return 0.0;
   double buf[];
   if(CopyBuffer(g_atrHandleM1, 0, 1, 1, buf) <= 0) return 0.0;
   return buf[0] / g_effPoint;
}

double GetTrendDriftPts()
{
   int bars = MathMax(3, InpTrendDriftBars);
   MqlRates rates[];
   ArraySetAsSeries(rates, true);
   if(CopyRates(_Symbol, PERIOD_M1, 0, bars + 1, rates) < bars + 1) return 0.0;
   return (rates[0].close - rates[bars].open) / g_effPoint;
}

int CountOpenPositions()
{
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(PositionSelectByTicket(ticket) &&
         PositionGetString(POSITION_SYMBOL) == _Symbol &&
         PositionGetInteger(POSITION_MAGIC) == InpMagicNumber)
         count++;
   }
   return count;
}

void CloseAllPositions()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(PositionSelectByTicket(ticket) &&
         PositionGetString(POSITION_SYMBOL) == _Symbol &&
         PositionGetInteger(POSITION_MAGIC) == InpMagicNumber)
      {
         trade.PositionClose(ticket);
         ReleaseTrackedTicket(ticket);
      }
   }
}
//+------------------------------------------------------------------+
