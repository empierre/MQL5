//+------------------------------------------------------------------+
//|                              RangeFilter_MultiBreakout_v1.44.mq5 |
//|          Copyright 2026, Emmanuel PIERRE                         |
//|      Licensed under GNU Affero General Public License v3.0       |
//|   AGPLv3-Licensed Breakout Engine: Robust Prop Firm Edition      |
//+------------------------------------------------------------------+
#property copyright "Emmanuel PIERRE"
#property link      "https://www.gnu.org/licenses/agpl-3.0.html"
#property version   "1.44"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>

CTrade         trade;
CPositionInfo  posInfo;

//--- Enumerations
enum ENUM_RANGE_MODE       { MODE_PREV_SESSION=0, MODE_H4_HIGH_LOW=1, MODE_ATH_ATL=2, MODE_DONCHIAN=3, MODE_ORB=4 };
enum ENUM_SESSION_TARGET   { SESS_ASIA=0, SESS_LONDON=1, SESS_US=2 };
enum ENUM_REGIME_FILTER    { REGIME_NONE=0, REGIME_ADX=1, REGIME_KAUFMAN_ER=2, REGIME_ADX_RISING=3 };
enum ENUM_ADAPTIVE_ER_MODE { ADAPT_OFF=0, ADAPT_TURBULENCE_ATR=1, ADAPT_BOX_REGIME=2 };
enum ENUM_RISK_BASE        { RISK_BASE_CURRENT_EQUITY=0, RISK_BASE_STARTING_BAL=1, RISK_BASE_CUSTOM_BAL=2 };
enum ENUM_LOT_CALC_METHOD  { LOT_METHOD_FIXED=0, LOT_METHOD_MAX_DD=1 };
enum ENUM_DD_BASE          { DD_BASE_STARTING_BAL=0, DD_BASE_STARTING_EQUITY=1 };

//--- 1. Risk Management & Lot Sizing
input group "=== 1. Risk Management & Lot Sizing ==="
input ulong                InpMagicNumber          = 20261117;
input string               InpTradeComment         = "RF-Breakout v1.44";
input ENUM_LOT_CALC_METHOD InpLotMethod            = LOT_METHOD_MAX_DD;
input ENUM_RISK_BASE       InpRiskBase             = RISK_BASE_STARTING_BAL;
input double               InpCustomBalance        = 25000.0;
input double               InpRiskPercent          = 0.25;
input double               InpFixedLot             = 0.01;
input double               InpMaxLotCap            = 2.0;
input double               InpRR_Ratio             = 3.0;

input double               InpTargetMaxDDPercent   = 9.0;
input bool                 InpEnableDailyDDProt    = true;
input ENUM_DD_BASE         InpDailyDDBase          = DD_BASE_STARTING_EQUITY;
input double               InpMaxDailyDDPercent    = 4.0;

//--- 2. Range Filter (500-Bar) & Regime
input group "=== 2. Range Filter (500-Bar) & Regime ==="
input int                  InpRF_Period            = 29;
input double               InpRF_Multiplier        = 2.5;
input int                  InpRF_WarmupBars        = 500;
input ENUM_TIMEFRAMES      InpRF_TF                = PERIOD_M15;
input bool                 InpAllowBuy             = true;
input bool                 InpAllowSell            = true;

input ENUM_TIMEFRAMES      InpRegime_TF            = PERIOD_H1;
input int                  InpRegime_Period        = 14;
input bool                 InpRequireDirectional   = true;
input bool                 InpRequireDI_OnER       = true;
input double               InpMinMarketATR         = 0.0;

input ENUM_REGIME_FILTER    InpBuyRegime           = REGIME_KAUFMAN_ER;
input ENUM_ADAPTIVE_ER_MODE InpAdaptiveBuyER       = ADAPT_TURBULENCE_ATR;
input double               InpBuy_ER_MidVol        = 0.18;
input double               InpBuy_ER_HighVol       = 0.22;
input double               InpLowVolATR_Thresh     = 3.0;
input double               InpHighVolATR_Thresh    = 5.8;
input double               InpBuy_ADX_Min          = 18.0;

input ENUM_REGIME_FILTER   InpSellRegime           = REGIME_ADX_RISING;
input double               InpSell_ADX_Min         = 20.0;
input double               InpSell_ER_Min          = 0.20;

input bool                 InpUseMacroD1Filter     = true;
input int                  InpMacroD1_SlowEMA      = 100;
input double               InpBelowD1_BuyER_Min    = 0.24;
input double               InpAboveD1_SellADX_Min  = 24.0;

//--- 3. Breakout Box Configuration
input group "=== 3. Breakout Box Configuration ==="
input ENUM_RANGE_MODE      InpRangeMode            = MODE_PREV_SESSION;
input double               InpMaxBreakoutDistATR   = 3.0;
input bool                 InpUseBoxATRFilter      = true;
input double               InpMinBoxATR            = 2.1;
input int                  InpMinBoxPoints         = 0;
input double               InpMaxBoxATR            = 99.0;
input double               InpLowVolMaxBoxATR      = 4.5;
input ENUM_SESSION_TARGET  InpTargetSession        = SESS_ASIA;
input int                  InpAsiaStartHour        = 1;
input int                  InpAsiaEndHour          = 8;
input int                  InpLondonStartHour      = 9;
input int                  InpLondonEndHour        = 16;
input int                  InpUSStartHour          = 15;
input int                  InpUSEndHour            = 22;
input int                  InpH4_LookbackBars      = 3;
input ENUM_TIMEFRAMES      InpATH_TF               = PERIOD_D1;
input int                  InpATH_Bars             = 500;

input int                  InpPriceChannelPeriod   = 20;                     // [TEST 1] Price Channel Period
input ENUM_TIMEFRAMES      InpPriceChannelTF       = PERIOD_M15;             // [TEST 1] Price Channel Time Frame
input double               InpVolatilityFilterMult = 1.5;                    // [TEST 1] Volatility Breakout Filter (Current ATR > Fast ATR * Mult)

input int                  InpEntryDelayMins       = 1;                      // [TEST 2] First trade entry delay (ORB delay)

//--- 4. Trading Windows & Flat Closures
input group "=== 4. Trading Windows & Flat Closures ==="
input bool                 InpUseTradeWindow       = true;
input int                  InpTradeStartHour       = 8;
input int                  InpTradeEndHour         = 19;
input int                  InpCooldownMins         = 1;

input bool                 InpSkipYearEnd          = true;
input int                  InpYearEndStartDay      = 15;
input int                  InpNewYearEndDay        = 6;

input bool                 InpEnableEODFlat        = true;
input int                  InpEODCloseHour         = 20;
input int                  InpEODCloseMinute       = 45;
input bool                 InpEnableFridayFlat     = true;
input int                  InpFridayCloseHour      = 21;
input int                  InpFridayCloseMinute    = 30;
input bool                 InpSwapProtection       = true;
input int                  InpSwapCloseHour        = 23;
input int                  InpSwapCloseMinute      = 55;

//--- 5. NFP, News Filter & Crash Protection
input group "=== 5. NFP, News Filter & Crash Protection ==="
input bool                 InpEnableNFP_Filter       = false;
input bool                 InpAutoGMT                = true;
input int                  InpGMT_OFFSET_Winter      = 2;
input int                  InpGMT_OFFSET_Summer      = 3;
input bool                 InpNFP_CloseOpenTrades    = true;
input bool                 InpNFP_ClosePendingOrders = true;
input int                  InpNFP_MinutesBefore      = 120;
input int                  InpNFP_MinutesAfter       = 120;
input bool                 InpCrashProtection        = false;
input double               InpCrashH1_ATR_Mult       = 4.0;

//--- 6. Advanced Trailing & Exit Strategies
input group "=== 6. Advanced Trailing & Exit Strategies ==="
input bool                 InpUseBufferATR         = false;
input int                  InpBufferPoints         = 30;
input double               InpBufferATR            = 0.20;

input int                  InpMaxTradesPerBox      = 1;
input double               InpMinSL_ATR            = 1.0;
input double               InpMaxSL_ATR            = 3.0;

input bool                 InpPercentagePipsMode   = false;                  // [TEST 3] Percentage Pips Mode (1 pip = 0.0001 * Price)
input bool                 InpUseFiboTP            = false;                  // [TEST 3] Fibonacci TP Close
input double               InpFiboTP1_Level        = 1.618;                  // [TEST 3] Fibo Extension Level for Partial Close
input double               InpFiboTP1_ClosePct     = 50.0;                   // [TEST 3] Percentage of volume to close at Fibo TP1

input bool                 InpUseMagicTrailSL      = false;
input int                  InpMagicTrailPoints     = 125;
input bool                 InpUseTrailingTP        = false;
input int                  InpTrailingTP_TriggerPts = 100;
input int                  InpTrailingTP_DistPts   = 100;

input bool                 InpUseTrailingBE        = true;
input double               InpBE_ATR_Mult          = 0.15;
input bool                 InpUseTrailingStop      = true;
input double               InpTrailATR_Mult        = 2.0;
input double               InpTrailStepATR         = 0.25;

input bool                 InpUseVirtualExpiration = false;
input int                  InpVirtualExpMinutes    = 240;

//--- 7. Dynamic Slippage & News Spike Execution Shield
input group "=== 7. Dynamic Slippage & Spike Shield ==="
input bool                 InpUseDynamicSlippage   = true;
input int                  InpBaseSlippagePts      = 20;
input int                  InpMaxSlippagePts       = 50;
input double               InpSlippageATR_Ratio    = 0.08;
input bool                 InpBlockSpikeEntry      = true;
input double               InpMaxWickRatio         = 0.55;
input double               InpMaxSpreadToATR_Pct   = 12.0;
input int                  InpMaxSpreadPoints      = 65;
input double               InpMaxCandleATR         = 2.2;

//--- 8. Adaptive Multi-Level Scaling (Continuation Pyramiding)
input group "=== 8. Adaptive Multi-Level Scaling (Pyramid) ==="
input bool                 InpEnableAdaptiveGrid   = true;
input int                  InpMaxGridLevels        = 2;
input double               InpGridStepATR          = 0.40;
input double               InpGridLotMult          = 1.00;
input bool                 InpUnifyBasketTP        = true;
input bool                 InpStrictFIFO           = true;                   // FIFO-compliant trading mode

//--- 9. Cyan Dashboard & Telemetry Logs
input group "=== 9. Dashboard ==="
input bool                 InpShowDashboard        = true;
input bool                 InpDrawBreakoutBox      = true;
input bool                 InpEnableSummaryLogs    = true;
input bool                 InpEnableMonthlyLogs    = false;
input int                  InpDashX                = 12;
input int                  InpDashY                = 24;

//--- Global Variables
int      hATR_RF;
int      hATR_H1        = INVALID_HANDLE;
int      hADX_Regime    = INVALID_HANDLE;
int      hEMA_D1_Slow   = INVALID_HANDLE;
datetime lastBarTime    = 0;
datetime lastManageM1   = 0;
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
   double high;
   double low;
   bool   valid;
   string label;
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
bool IsStockCrashCondition();
bool CheckMarketStabilization();
bool IsInsideTradingHours();
int CountOpenPositions();
// Les fonctions qui renvoient une BreakoutBox ne sont pas pre-declarees :
// MQL5 lirait "BreakoutBox F();" comme une variable. Elles sont definies plus bas.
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
void CheckBreakoutEntry(int side, const BreakoutBox &box, double buffer, double currentATR, const MqlDateTime &dtNow);
int GetGMTOffset();
bool IsYearEndHoliday();

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(InpBaseSlippagePts);
   lastAppliedSlippage = InpBaseSlippagePts;

   ArrayInitialize(pnlYear, 0.0);
   ArrayInitialize(cntYear, 0);
   ArrayInitialize(pnlMonth, 0.0);
   ArrayInitialize(cntMonth, 0);
   
   hATR_RF = iATR(_Symbol, InpRF_TF, InpRF_Period);
   if(hATR_RF == INVALID_HANDLE) return(INIT_FAILED);

   hATR_H1 = iATR(_Symbol, PERIOD_H1, 14);
   if(hATR_H1 == INVALID_HANDLE) return(INIT_FAILED);

   hADX_Regime = iADX(_Symbol, InpRegime_TF, InpRegime_Period);
   if(hADX_Regime == INVALID_HANDLE) return(INIT_FAILED);

   if(InpUseMacroD1Filter)
   {
      hEMA_D1_Slow = iMA(_Symbol, PERIOD_D1, InpMacroD1_SlowEMA, 0, MODE_EMA, PRICE_CLOSE);
      if(hEMA_D1_Slow == INVALID_HANDLE) return(INIT_FAILED);
   }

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
//| Custom Optimization Criterion                                    |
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
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   IndicatorRelease(hATR_RF);
   if(hATR_H1 != INVALID_HANDLE)      IndicatorRelease(hATR_H1);
   if(hADX_Regime != INVALID_HANDLE)  IndicatorRelease(hADX_Regime);
   if(hEMA_D1_Slow != INVALID_HANDLE) IndicatorRelease(hEMA_D1_Slow);
   ObjectsDeleteAll(0, "RF_BOX_");
   ObjectsDeleteAll(0, DASH_PREFIX);

   if(InpEnableSummaryLogs)
   {
      int totalTr = cntBuy + cntSell;
      double winRate = (totalTr > 0) ? ((double)cntWins / totalTr) * 100.0 : 0.0;
      Print("=== DIAGNOSTIC REPORT: RANGEFILTER_MULTIBREAKOUT v1.44 ===");
      PrintFormat("OVERALL      -> Total: %d trades | Net: %.2f $ | WinRate: %.1f%% (%d W / %d L)",
                  totalTr, pnlBuy + pnlSell, winRate, cntWins, cntLosses);
   }
}

//+------------------------------------------------------------------+
//| ChartEvent listener for interactive [X] dashboard button         |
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
//| Trade transaction listener for closed position telemetry         |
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
//| Utility & Core Functions                                         |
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

bool IsYearEndHoliday()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   if((dt.mon == 12 && dt.day >= InpYearEndStartDay) || (dt.mon == 1 && dt.day <= InpNewYearEndDay))
      return true;
   return false;
}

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

bool CheckRiskLimits(const BreakoutBox &box)
{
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

   if(MathAbs(box.high - tradedBoxHigh) > _Point || MathAbs(box.low - tradedBoxLow) > _Point)
   {
      tradedBoxHigh   = box.high;
      tradedBoxLow    = box.low;
      tradesOnCurrBox = 0;
   }

   if(tradesOnCurrBox >= InpMaxTradesPerBox)
   {
      g_engineState = "LOCKED (Box Quota Used)";
      return false;
   }

   return true;
}

void CloseAllPositions(string reason)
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

void CheckSessionAndSwapExits()
{
   if(InpEnableNFP_Filter && IsNFPDisturbanceNear())
   {
      if(InpNFP_CloseOpenTrades) CloseAllPositions();
      return;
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
//| Arrondit un volume au pas du symbole. Renvoie 0 si < lot minimum  |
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
//| Perte en $ pour 1 lot si le stop est touche (OrderCalcProfit)     |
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
//| Taille de lot. Renvoie 0 si le trade doit etre refuse.            |
//+------------------------------------------------------------------+
double CalculateLotSize(double slDistancePrice)
{
   if(InpLotMethod == LOT_METHOD_FIXED || InpRiskPercent <= 0) return InpFixedLot;

   double baseCapital = AccountInfoDouble(ACCOUNT_BALANCE);
   if(InpRiskBase == RISK_BASE_CURRENT_EQUITY)      baseCapital = AccountInfoDouble(ACCOUNT_EQUITY);
   else if(InpRiskBase == RISK_BASE_STARTING_BAL)   baseCapital = dailyStartRef;
   else if(InpRiskBase == RISK_BASE_CUSTOM_BAL)     baseCapital = InpCustomBalance;

   if(baseCapital <= 0) baseCapital = AccountInfoDouble(ACCOUNT_BALANCE);

   double riskMoney  = baseCapital * (InpRiskPercent / 100.0);
   double lossPerLot = LossPerLot(slDistancePrice);
   if(riskMoney <= 0.0 || lossPerLot <= 0.0)
   {
      PrintFormat("LOT | calcul impossible (stop=%.5f, perte/lot=%.2f) : trade refuse", slDistancePrice, lossPerLot);
      return 0.0;
   }

   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double lots   = NormalizeLot(riskMoney / lossPerLot);

   // Ne jamais arrondir au lot minimum si cela depasse 1,5 fois le risque prevu
   if(lots <= 0.0)
   {
      if(minLot * lossPerLot > riskMoney * 1.5)
      {
         PrintFormat("LOT | lot minimum %.2f = %.2f $ de risque > 1,5 x %.2f $ : trade refuse",
                     minLot, minLot * lossPerLot, riskMoney);
         return 0.0;
      }
      lots = NormalizeLot(minLot);
   }

   PrintFormat("LOT | stop=%.5f | perte/lot=%.2f $ | risque vise=%.2f $ | lots=%.2f | risque reel=%.2f $",
               slDistancePrice, lossPerLot, riskMoney, lots, lots * lossPerLot);
   return lots;
}

double GetDynamicBuyERThreshold(double currentATR, double boxSizeATR)
{
   if(InpAdaptiveBuyER == ADAPT_OFF) return InpBuy_ER_HighVol;
   if(InpAdaptiveBuyER == ADAPT_TURBULENCE_ATR) return (currentATR >= InpHighVolATR_Thresh) ? InpBuy_ER_HighVol : InpBuy_ER_MidVol;
   if(InpAdaptiveBuyER == ADAPT_BOX_REGIME) return (boxSizeATR <= 4.5) ? InpBuy_ER_MidVol : InpBuy_ER_HighVol;
   return InpBuy_ER_HighVol;
}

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
//| Manage Exits (Trailing TP, Standard Trailing)                    |
//+------------------------------------------------------------------+
void ManageOpenPositions()
{
   double atr[];
   ArraySetAsSeries(atr, true);
   if(CopyBuffer(hATR_RF, 0, 1, 1, atr) <= 0 || atr[0] <= 0) return;

   double spreadDist = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) * _Point;
   double beOffset   = MathMax(atr[0] * InpBE_ATR_Mult, spreadDist * 1.5);
   double trailStep  = atr[0] * InpTrailStepATR;
   double tTPTrigger = InpTrailingTP_TriggerPts * _Point;
   double tTPDist    = InpTrailingTP_DistPts * _Point;
   double mTrailDist = InpMagicTrailPoints * _Point;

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
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   if(InpSkipYearEnd && IsYearEndHoliday())
   {
      if(CountOpenPositions() > 0 || OrdersTotal() > 0) CloseAllPositions();
      g_engineState = "PAUSED (Year-End Holiday)";
      return;
   }

   UpdateDailyReference();
   CheckSessionAndSwapExits();
   CheckVirtualExpirations();

   if(globalStopHit) return;

   datetime curM1 = iTime(_Symbol, PERIOD_M1, 0);
   if(curM1 != lastManageM1)
   {
      lastManageM1 = curM1;
      if(InpUseTrailingBE || InpUseTrailingStop || InpUseTrailingTP || InpUseMagicTrailSL || InpUseFiboTP)
         ManageOpenPositions();
      if(InpEnableAdaptiveGrid)
         CheckAdaptiveGridScaling();
   }

   if(g_dashVisible && TimeCurrent() != lastDashUpdate)
   {
      lastDashUpdate = TimeCurrent();
      UpdateDashboardUI();
   }

   datetime currentBar = iTime(_Symbol, InpRF_TF, 0);
   if(currentBar == lastBarTime) return;
   lastBarTime = currentBar;

   if(g_dashVisible) RefreshLiveTelemetry();

   if(InpEnableNFP_Filter && IsNFPDisturbanceNear())
   {
      g_engineState = "PAUSED (NFP Window)";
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
   if(CountOpenPositions() > 0)
   {
      g_engineState = StringFormat("ACTIVE (L%d/%d Open)", currentGridLevel, InpEnableAdaptiveGrid ? InpMaxGridLevels : 1);
      return;
   }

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

   double close1 = iClose(_Symbol, InpRF_TF, 1);
   double buffer = InpUseBufferATR ? (currentATR * InpBufferATR) : (InpBufferPoints * _Point);

   double maxBreakDist = currentATR * InpMaxBreakoutDistATR;
   bool validZoneBuy   = (close1 > (box.high + buffer)) && ((close1 - box.high) <= maxBreakDist);
   bool validZoneSell  = (close1 < (box.low  - buffer)) && ((box.low - close1)  <= maxBreakDist);

   MqlDateTime dtNow;
   TimeToStruct(TimeCurrent(), dtNow);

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

   if(InpAllowBuy && validZoneBuy && rf_dir == 1 && close1 > rf_upper &&
      !IsNewsSpikeCandle(1, currentATR) &&
      CheckSideRegime(1, InpBuyRegime, InpBuy_ADX_Min, dynamicBuyER))
   {
      CheckBreakoutEntry(1, box, buffer, currentATR, dtNow);
   }
   else if(InpAllowSell && validZoneSell && rf_dir == -1 && close1 < rf_lower &&
           !IsNewsSpikeCandle(-1, currentATR) &&
           CheckSideRegime(-1, InpSellRegime, dynamicSellADX, InpSell_ER_Min))
   {
      CheckBreakoutEntry(-1, box, buffer, currentATR, dtNow);
   }
}

void CheckBreakoutEntry(int side, const BreakoutBox &box, double buffer, double currentATR, const MqlDateTime &dtNow)
{
      double entry  = (side == 1) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double rawSL  = (side == 1) ? box.low - buffer : box.high + buffer;
      double slDist = MathAbs(entry - rawSL);

      double minDist = currentATR * InpMinSL_ATR;
      double maxDist = currentATR * InpMaxSL_ATR;
      slDist = MathMax(minDist, MathMin(maxDist, slDist));

      if(InpPercentagePipsMode)
      {
          double pips = slDist / _Point / 10.0;
          double pctDist = entry * (pips * 0.0001); 
          slDist = pctDist;
      }

      double sl   = (side == 1) ? entry - slDist : entry + slDist;
      double tp   = (side == 1) ? entry + (slDist * InpRR_Ratio) : entry - (slDist * InpRR_Ratio);
      double lots = CalculateLotSize(slDist);
      if(lots <= 0.0) { g_engineState = "LOT REFUSE (risque)"; return; }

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
         g_engineState       = (side == 1) ? "LONG BREAKOUT ACTIVE" : "SHORT BREAKOUT ACTIVE";
      }
}

//+------------------------------------------------------------------+
//| Dashboard UI Methods                                             |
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

void CreateDashLabel(string name, int x, int y, string text, int fontSize, color col, string fontName)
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

void SetDashText(string name, string text, color col)
{
   string obj = DASH_PREFIX + name;
   ObjectSetString(0, obj, OBJPROP_TEXT, text);
   if(col != clrNONE) ObjectSetInteger(0, obj, OBJPROP_COLOR, col);
}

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
   CreateDashLabel("LBL_SUB",   x + 10,  y + 24, "Prop Firm & NFP Edition (v1.44)", 8, colCyan);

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
//| 500-Bar Warmup Range Filter Calculation                          |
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
//| Breakout Box Mode Router & Session Box Builders                  |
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

BreakoutBox GetSessionBox()
{
   BreakoutBox box = {0, DBL_MAX, false, "SESSION", 0};
   int startH = InpAsiaStartHour, endH = InpAsiaEndHour;
   
   if(InpTargetSession == SESS_LONDON) { startH = InpLondonStartHour; endH = InpLondonEndHour; box.label = "LONDON"; }
   else if(InpTargetSession == SESS_US)  { startH = InpUSStartHour;     endH = InpUSEndHour;     box.label = "US"; }
   else box.label = "ASIA";

   MqlDateTime dtNow;
   TimeToStruct(TimeCurrent(), dtNow);
   
   int bars = iBars(_Symbol, PERIOD_M15);
   int limit = MathMin(bars - 1, 192);
   bool inTarget = false;
   
   for(int i = 1; i <= limit; i++)
   {
      datetime t = iTime(_Symbol, PERIOD_M15, i);
      MqlDateTime dt;
      TimeToStruct(t, dt);
      
      bool isSessionHour = (startH < endH) ? (dt.hour >= startH && dt.hour < endH)
                                           : (dt.hour >= startH || dt.hour < endH);
                                           
      if(isSessionHour && dtNow.hour != dt.hour)
      {
         inTarget = true;
         double h = iHigh(_Symbol, PERIOD_M15, i);
         double l = iLow(_Symbol, PERIOD_M15, i);
         if(h > box.high) box.high = h;
         if(l < box.low)  box.low  = l;
         box.valid = true;
      }
      else if(inTarget && !isSessionHour) break;
   }
   return box;
}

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

BreakoutBox GetORBBox()
{
   BreakoutBox box = {0, DBL_MAX, false, "ORB_BOX", 0};
   int startH = InpUSStartHour; 
   int endH = InpUSEndHour;
   MqlDateTime dtNow;
   TimeToStruct(TimeCurrent(), dtNow);
   
   // Construire la boîte ORB uniquement sur la durée de la session
   int bars = iBars(_Symbol, PERIOD_M1);
   int limit = MathMin(bars - 1, 1440);
   bool inTarget = false;
   
   for(int i = 1; i <= limit; i++)
   {
      datetime t = iTime(_Symbol, PERIOD_M1, i);
      MqlDateTime dt;
      TimeToStruct(t, dt);
      
      bool isORBTime = (startH < endH) ? (dt.hour >= startH && dt.hour < endH) : (dt.hour >= startH || dt.hour < endH);
      
      if(isORBTime && dtNow.day_of_year == dt.day_of_year)
      {
         inTarget = true;
         double h = iHigh(_Symbol, PERIOD_M1, i);
         double l = iLow(_Symbol, PERIOD_M1, i);
         if(h > box.high) box.high = h;
         if(l < box.low)  box.low  = l;
         box.valid = true;
         box.endTime = t; 
      }
      else if(inTarget && !isORBTime) break;
   }
   return box;
}

//+------------------------------------------------------------------+
//| Market Stabilization & Trading Window Filters                    |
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

bool IsInsideTradingHours()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   if(InpTradeStartHour < InpTradeEndHour)
      return (dt.hour >= InpTradeStartHour && dt.hour < InpTradeEndHour);
   return (dt.hour >= InpTradeStartHour || dt.hour < InpTradeEndHour);
}

//+------------------------------------------------------------------+
//| Draw Breakout Box Horizontal Lines on Chart                      |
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
