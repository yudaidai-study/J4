//+------------------------------------------------------------------+
//| MA_TrendFollower_USDJPY.mq4                                        |
//| H1トレンド判定 → M5押し目狙い MA順張りEA（2段階利確）            |
//+------------------------------------------------------------------+
#property strict

// パラメータ
input int MA_Period = 20;              // 移動平均線期間
input double RiskPercent = 1.0;        // 1トレード当たりのリスク(%)
input int StopLossPips = 40;           // ストップロス(pips)
input int TakeProfitRatio = 2;         // テイクプロフィット比率 (SL*2 = TP) - TP1用
input bool UseAutoSL = true;           // 自動SL計算を使用するか
input double MinimumLots = 0.01;       // 最小ロット数
input double TP1Ratio = 0.5;           // TP1で決済するロット比率 (50%)

// グローバル変数
double dPoint;
int dDigits;
int gTicketTP1 = 0;                    // TP1用チケット
int gTicketTP2 = 0;                    // TP2用チケット（トレンド追従）
int gLastTrendH1 = 0;                  // 前回のH1トレンド（反転検出用）
int gLastH1BarTime = 0;                // 前回のH1バー時刻（ローソク足確定検出用）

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

   Print("EA初期化: Symbol=", Symbol(), " Digits=", Digits, " dPoint=", dPoint);
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   Print("EA終了処理: reason=", reason);
}

//+------------------------------------------------------------------+
//| Expert tick function                                              |
//+------------------------------------------------------------------+
void OnTick()
{
   // H1でトレンド判定
   double maH1_current = iMA(Symbol(), PERIOD_H1, MA_Period, 0, MODE_SMA, PRICE_CLOSE, 0);
   double maH1_prev = iMA(Symbol(), PERIOD_H1, MA_Period, 0, MODE_SMA, PRICE_CLOSE, 1);
   double closeH1 = iClose(Symbol(), PERIOD_H1, 0);

   // トレンド判定: 上昇トレンド = 1, 下降トレンド = -1, なし = 0
   int trendH1 = 0;
   if (closeH1 > maH1_current && maH1_current > maH1_prev) {
      trendH1 = 1;  // 上昇トレンド
   } else if (closeH1 < maH1_current && maH1_current < maH1_prev) {
      trendH1 = -1; // 下降トレンド
   }

   // H1でトレンドがなければ何もしない
   if (trendH1 == 0) {
      // TP2を無理やり決済する（トレンド消失）
      if (gTicketTP2 > 0) {
         CloseTP2();
      }
      gLastTrendH1 = 0;
      return;
   }

   // TP2の損切り判定：H1ローソク足が確定したときのみ、H1トレンドが反転したか判定
   int currentH1BarTime = iTime(Symbol(), PERIOD_H1, 0);
   if (currentH1BarTime != gLastH1BarTime) {
      gLastH1BarTime = currentH1BarTime;
      CheckTrendReversal(trendH1, maH1_current, maH1_prev);
   }

   // M5でシグナル検出
   double ma5_current = iMA(Symbol(), PERIOD_M5, MA_Period, 0, MODE_SMA, PRICE_CLOSE, 0);
   double ma5_prev = iMA(Symbol(), PERIOD_M5, MA_Period, 0, MODE_SMA, PRICE_CLOSE, 1);
   double close5 = iClose(Symbol(), PERIOD_M5, 0);
   double high5 = iHigh(Symbol(), PERIOD_M5, 0);
   double low5 = iLow(Symbol(), PERIOD_M5, 0);

   // ポジションが既にあるかチェック
   if (gTicketTP1 > 0 || gTicketTP2 > 0) {
      return;
   }

   // 上昇トレンドで M5 の押し目を狙う
   if (trendH1 == 1) {
      // M5が移動平均線の下にあり、かつ回復中 → 買いシグナル
      if (close5 > ma5_current && close5 < ma5_prev && low5 < ma5_current) {
         OpenBuy(ma5_current, trendH1);
      }
   }
   // 下降トレンドで M5 の戻りを狙う
   else if (trendH1 == -1) {
      // M5が移動平均線の上にあり、かつ低下中 → 売りシグナル
      if (close5 < ma5_current && close5 > ma5_prev && high5 > ma5_current) {
         OpenSell(ma5_current, trendH1);
      }
   }

   // 前回のH1トレンドを保存
   gLastTrendH1 = trendH1;
}

//+------------------------------------------------------------------+
//| 買い注文を発注（2段階利確）                                       |
//+------------------------------------------------------------------+
void OpenBuy(double maPrice, int trend)
{
   double sl;
   double tp1;
   double lotSize;
   double lotTP1;
   double lotTP2;

   // ストップロスを計算
   if (UseAutoSL) {
      sl = maPrice - (StopLossPips * dPoint);
   } else {
      sl = Bid - (StopLossPips * dPoint);
   }

   // テイクプロフィット1（SL比率）を計算
   tp1 = Ask + (StopLossPips * TakeProfitRatio * dPoint);

   // ロット数を計算（リスク管理）
   lotSize = CalculateLotSize(Bid - sl);
   if (lotSize < MinimumLots) {
      lotSize = MinimumLots;
   }

   // ロットを2分割
   lotTP1 = NormalizeDouble(lotSize * TP1Ratio, 2);
   lotTP2 = NormalizeDouble(lotSize - lotTP1, 2);

   // TP1注文を発注
   gTicketTP1 = OrderSend(Symbol(), OP_BUY, lotTP1, Ask, 3, sl, tp1,
                          "MA_TrendFollower_BUY_TP1", 0, 0, clrGreen);

   if (gTicketTP1 <= 0) {
      Print("買い注文(TP1)失敗: Error=", GetLastError());
      return;
   }
   Print("買い注文(TP1)成功: Ticket=", gTicketTP1, " Lots=", lotTP1, " SL=", DoubleToStr(sl, dDigits), " TP=", DoubleToStr(tp1, dDigits));

   // TP2注文を発注（TPなし、トレンド終了時に決済）
   gTicketTP2 = OrderSend(Symbol(), OP_BUY, lotTP2, Ask, 3, sl, 0,
                          "MA_TrendFollower_BUY_TP2", 0, 0, clrLightBlue);

   if (gTicketTP2 <= 0) {
      Print("買い注文(TP2)失敗: Error=", GetLastError());
      Print("警告: TP1は成功しましたがTP2が失敗しました。ポジション状態が矛盾しています。");
      OrderClose(gTicketTP1, lotTP1, Bid, 3, clrRed);
      gTicketTP1 = 0;
      return;
   }
   Print("買い注文(TP2)成功: Ticket=", gTicketTP2, " Lots=", lotTP2, " SL=", DoubleToStr(sl, dDigits));
}

//+------------------------------------------------------------------+
//| 売り注文を発注（2段階利確）                                       |
//+------------------------------------------------------------------+
void OpenSell(double maPrice, int trend)
{
   double sl;
   double tp1;
   double lotSize;
   double lotTP1;
   double lotTP2;

   // ストップロスを計算
   if (UseAutoSL) {
      sl = maPrice + (StopLossPips * dPoint);
   } else {
      sl = Bid + (StopLossPips * dPoint);
   }

   // テイクプロフィット1（SL比率）を計算
   tp1 = Bid - (StopLossPips * TakeProfitRatio * dPoint);

   // ロット数を計算（リスク管理）
   lotSize = CalculateLotSize(sl - Bid);
   if (lotSize < MinimumLots) {
      lotSize = MinimumLots;
   }

   // ロットを2分割
   lotTP1 = NormalizeDouble(lotSize * TP1Ratio, 2);
   lotTP2 = NormalizeDouble(lotSize - lotTP1, 2);

   // TP1注文を発注
   gTicketTP1 = OrderSend(Symbol(), OP_SELL, lotTP1, Bid, 3, sl, tp1,
                          "MA_TrendFollower_SELL_TP1", 0, 0, clrRed);

   if (gTicketTP1 <= 0) {
      Print("売り注文(TP1)失敗: Error=", GetLastError());
      return;
   }
   Print("売り注文(TP1)成功: Ticket=", gTicketTP1, " Lots=", lotTP1, " SL=", DoubleToStr(sl, dDigits), " TP=", DoubleToStr(tp1, dDigits));

   // TP2注文を発注（TPなし、トレンド終了時に決済）
   gTicketTP2 = OrderSend(Symbol(), OP_SELL, lotTP2, Bid, 3, sl, 0,
                          "MA_TrendFollower_SELL_TP2", 0, 0, clrOrange);

   if (gTicketTP2 <= 0) {
      Print("売り注文(TP2)失敗: Error=", GetLastError());
      Print("警告: TP1は成功しましたがTP2が失敗しました。ポジション状態が矛盾しています。");
      OrderClose(gTicketTP1, lotTP1, Ask, 3, clrRed);
      gTicketTP1 = 0;
      return;
   }
   Print("売り注文(TP2)成功: Ticket=", gTicketTP2, " Lots=", lotTP2, " SL=", DoubleToStr(sl, dDigits));
}

//+------------------------------------------------------------------+
//| リスク1%に基づくロット数を計算                                    |
//+------------------------------------------------------------------+
double CalculateLotSize(double slPriceDiff)
{
   double riskAmount;
   double pipValue;
   double lotSize;
   double maxLots;
   double minLots;

   riskAmount = AccountBalance() * (RiskPercent / 100.0);
   pipValue = MarketInfo(Symbol(), MODE_TICKVALUE);

   // pipValueが0の場合の対策
   if (pipValue == 0) {
      pipValue = 0.01;  // デフォルト値
   }

   lotSize = riskAmount / (slPriceDiff / dPoint / pipValue);

   // ロット数の丸め（通常0.01単位）
   lotSize = NormalizeDouble(lotSize, 2);

   // 最大ロットをチェック
   maxLots = MarketInfo(Symbol(), MODE_MAXLOT);
   minLots = MarketInfo(Symbol(), MODE_MINLOT);

   if (maxLots == 0) maxLots = 100;  // デフォルト
   if (minLots == 0) minLots = 0.01; // デフォルト

   if (lotSize > maxLots) lotSize = maxLots;
   if (lotSize < minLots) lotSize = minLots;

   return lotSize;
}

//+------------------------------------------------------------------+
//| H1トレンド反転を検出してTP2を決済                                 |
//+------------------------------------------------------------------+
void CheckTrendReversal(int currentTrend, double maH1_current, double maH1_prev)
{
   // 前回のトレンドと違う方向になった → トレンド反転
   if (gLastTrendH1 != 0 && gLastTrendH1 != currentTrend) {
      if (gTicketTP2 > 0) {
         CloseTP2();
      }
   }
   // またはMA20が反転シグナル（現在足でMA20が方向を変えた）
   else if (gTicketTP2 > 0 && gLastTrendH1 == currentTrend) {
      // MA20の傾きが反転したかチェック
      if ((gLastTrendH1 == 1 && maH1_current < maH1_prev) ||
          (gLastTrendH1 == -1 && maH1_current > maH1_prev)) {
         CloseTP2();
      }
   }
}

//+------------------------------------------------------------------+
//| TP2ポジションを決済                                              |
//+------------------------------------------------------------------+
void CloseTP2()
{
   double closePrice;
   double openLots;
   double closeLots;
   bool result;

   if (gTicketTP2 <= 0) return;

   if (!OrderSelect(gTicketTP2, SELECT_BY_TICKET)) {
      Print("TP2チケットが見つかりません: ", gTicketTP2);
      gTicketTP2 = 0;
      return;
   }

   openLots = OrderOpenLots();
   closePrice = (OrderType() == OP_BUY) ? Bid : Ask;
   result = OrderClose(gTicketTP2, openLots, closePrice, 3, clrYellow);

   if (result) {
      if (!OrderSelect(gTicketTP2, SELECT_BY_TICKET)) {
         Print("TP2決済成功: Ticket=", gTicketTP2, " CloseLots=", DoubleToStr(openLots, 2), " Profit=", OrderProfit());
      } else {
         closeLots = OrderClosedLots();
         if (closeLots < openLots) {
            Print("TP2決済(部分約定): Ticket=", gTicketTP2, " OpenLots=", DoubleToStr(openLots, 2), " CloseLots=", DoubleToStr(closeLots, 2), " Profit=", OrderProfit());
         } else {
            Print("TP2決済成功: Ticket=", gTicketTP2, " Lots=", DoubleToStr(openLots, 2), " Profit=", OrderProfit());
         }
      }
      gTicketTP2 = 0;
   } else {
      Print("TP2決済失敗: Ticket=", gTicketTP2, " Error=", GetLastError());
   }
}
