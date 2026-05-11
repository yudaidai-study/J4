//+------------------------------------------------------------------+
//| MA_TrendFollower_USDJPY.mq4                                        |
//| M15トレンド判定 → M5押し目狙い 移動平均線順張りEA                |
//+------------------------------------------------------------------+
#property strict

// パラメータ
input int MA_Period = 20;              // 移動平均線期間
input double RiskPercent = 1.0;        // 1トレード当たりのリスク(%)
input int StopLossPips = 40;           // ストップロス(pips) - 自動計算も可
input int TakeProfitRatio = 2;         // テイクプロフィット比率 (SL*2 = TP)
input bool UseAutoSL = true;           // 自動SL計算を使用するか
input double MinimumLots = 0.01;       // 最小ロット数

// グローバル変数
double dPoint;
int dDigits;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   // 小数点以下の桁数を取得
   if (Digits % 2 == 1) {
      dPoint = 0.0001;
      dDigits = 5;
   } else {
      dPoint = 0.01;
      dDigits = 4;
   }

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
}

//+------------------------------------------------------------------+
//| Expert tick function                                              |
//+------------------------------------------------------------------+
void OnTick()
{
   // M15でトレンド判定
   double ma15_current = iMA(Symbol(), PERIOD_M15, MA_Period, 0, MODE_SMA, PRICE_CLOSE, 0);
   double ma15_prev = iMA(Symbol(), PERIOD_M15, MA_Period, 0, MODE_SMA, PRICE_CLOSE, 1);
   double close15 = iClose(Symbol(), PERIOD_M15, 0);

   // トレンド判定: 上昇トレンド = 1, 下降トレンド = -1, なし = 0
   int trend = 0;
   if (close15 > ma15_current && ma15_current > ma15_prev) {
      trend = 1;  // 上昇トレンド
   } else if (close15 < ma15_current && ma15_current < ma15_prev) {
      trend = -1; // 下降トレンド
   }

   // トレンドがなければ何もしない
   if (trend == 0) return;

   // M5でシグナル検出
   double ma5_current = iMA(Symbol(), PERIOD_M5, MA_Period, 0, MODE_SMA, PRICE_CLOSE, 0);
   double ma5_prev = iMA(Symbol(), PERIOD_M5, MA_Period, 0, MODE_SMA, PRICE_CLOSE, 1);
   double close5 = iClose(Symbol(), PERIOD_M5, 0);
   double high5 = iHigh(Symbol(), PERIOD_M5, 0);
   double low5 = iLow(Symbol(), PERIOD_M5, 0);

   // ポジションが既にあるかチェック
   if (CountOrders() > 0) return;

   // 上昇トレンドで M5 の押し目を狙う
   if (trend == 1) {
      // M5が移動平均線の下にあり、かつ回復中 → 買いシグナル
      if (close5 > ma5_current && close5 < ma5_prev && low5 < ma5_current) {
         OpenBuy(ma5_current);
      }
   }
   // 下降トレンドで M5 の戻りを狙う
   else if (trend == -1) {
      // M5が移動平均線の上にあり、かつ低下中 → 売りシグナル
      if (close5 < ma5_current && close5 > ma5_prev && high5 > ma5_current) {
         OpenSell(ma5_current);
      }
   }
}

//+------------------------------------------------------------------+
//| 買い注文を発注                                                   |
//+------------------------------------------------------------------+
void OpenBuy(double maPrice)
{
   double sl, tp, lotSize;
   int ticket;

   // ストップロスを計算
   if (UseAutoSL) {
      sl = maPrice - (StopLossPips * dPoint);
   } else {
      sl = Bid - (StopLossPips * dPoint);
   }

   // テイクプロフィットを計算
   tp = Ask + (StopLossPips * TakeProfitRatio * dPoint);

   // ロット数を計算（リスク管理）
   lotSize = CalculateLotSize(Bid - sl);
   if (lotSize < MinimumLots) lotSize = MinimumLots;

   // 注文発注
   ticket = OrderSend(Symbol(), OP_BUY, lotSize, Ask, 3, sl, tp,
                      "MA_TrendFollower_BUY", 0, 0, clrGreen);

   if (ticket > 0) {
      Print("買い注文成功: Ticket=", ticket, " Lots=", lotSize, " SL=", sl, " TP=", tp);
   } else {
      Print("買い注文失敗: ", GetLastError());
   }
}

//+------------------------------------------------------------------+
//| 売り注文を発注                                                   |
//+------------------------------------------------------------------+
void OpenSell(double maPrice)
{
   double sl, tp, lotSize;
   int ticket;

   // ストップロスを計算
   if (UseAutoSL) {
      sl = maPrice + (StopLossPips * dPoint);
   } else {
      sl = Ask + (StopLossPips * dPoint);
   }

   // テイクプロフィットを計算
   tp = Bid - (StopLossPips * TakeProfitRatio * dPoint);

   // ロット数を計算（リスク管理）
   lotSize = CalculateLotSize(sl - Bid);
   if (lotSize < MinimumLots) lotSize = MinimumLots;

   // 注文発注
   ticket = OrderSend(Symbol(), OP_SELL, lotSize, Bid, 3, sl, tp,
                      "MA_TrendFollower_SELL", 0, 0, clrRed);

   if (ticket > 0) {
      Print("売り注文成功: Ticket=", ticket, " Lots=", lotSize, " SL=", sl, " TP=", tp);
   } else {
      Print("売り注文失敗: ", GetLastError());
   }
}

//+------------------------------------------------------------------+
//| リスク1%に基づくロット数を計算                                    |
//+------------------------------------------------------------------+
double CalculateLotSize(double slPips)
{
   double riskAmount = AccountBalance() * (RiskPercent / 100.0);
   double pipValue = MarketInfo(Symbol(), MODE_TICKVALUE);
   double lotSize = riskAmount / (slPips / dPoint / pipValue);

   // ロット数の丸め（通常0.01単位）
   lotSize = NormalizeDouble(lotSize, 2);

   // 最大ロットをチェック
   double maxLots = MarketInfo(Symbol(), MODE_MAXLOT);
   double minLots = MarketInfo(Symbol(), MODE_MINLOT);

   if (lotSize > maxLots) lotSize = maxLots;
   if (lotSize < minLots) lotSize = minLots;

   return lotSize;
}

//+------------------------------------------------------------------+
//| 現在のポジション数をカウント                                       |
//+------------------------------------------------------------------+
int CountOrders()
{
   int count = 0;
   for (int i = OrdersTotal() - 1; i >= 0; i--) {
      if (OrderSelect(i, SELECT_BY_POS) && OrderSymbol() == Symbol()) {
         if (OrderType() == OP_BUY || OrderType() == OP_SELL) {
            count++;
         }
      }
   }
   return count;
}
