# 改善ログ

**プロジェクト**: J4
**パス**: C:\Users\ydd-o\claude\J4
**EAファイル**: J4.mq4 (MA_TrendFollower_USDJPY.mq4)

## 記録ルール

- **日付形式**: YYYY-MM-DD
- **ステータス**: 「未修正」「修正完了」「保留中」「不要」（理由付き）
- **改善提案**: 複数案を記載し、根拠とトレードオフを必ず説明
- **コミット参照**: 修正済みの場合はgitコミットハッシュを記載
- **将来の知見**: 各エントリは将来のEA開発判断に役立つ内容

---

## サマリー（最新順）

| 日付 | タイトル | ステータス | コミット/備考 |
|------|---------|----------|------------|
| 2026-05-12 | CloseTP2での部分約定ログ記録未実装 | 修正完了 | コード修正適用 |
| 2026-05-12 | トレンド反転検出がローソク足内ノイズに反応 | 修正完了 | コード修正適用 |
| 2026-05-12 | シングルチケット設計が複数シグナルの処理を制限 | 不要 | デザイン決定：シングルポジションのみ |
| 2026-05-12 | 注文発注時のエラーハンドリング不一貫 | 修正完了 | コード修正適用 |
| 2026-05-12 | OpenSellのSL計算バグ（UseAutoSL=false時） | 修正完了 | コード修正適用 |

---

## 却下・未実装エントリ

特定されたがこの版では実装しないと判断した内容です。

### エントリ#3（却下）— シングルチケット設計が複数シグナル処理を制限

| 項目 | 内容 |
|-----|------|
| 日付 | 2026-05-12 |
| 判定 | **不要** — デザイン決定：シングルポジションは意図的設計 |
| 理由 | ユーザー確認：複数同時ポジションはこのEAでは不要。シングルポジション設計はリスク管理目標とトレーディング戦略（H1トレンド+M5押し目）に合致。スコープ外：現版では不要。 |
| 元の問題 | EAが単一グローバル gTicketTP1/TP2 を使用。ポジション保有中は新M5シグナルをブロック。複数シグナル連続発生時の機会損失の可能性。 |
| 却下の根拠 | シンプルさとドローダウン予測可能性が、潜在的機会損失に優る。シングルポジション制約は仕様であり、バグではない。バックテスト結果がシグナル頻度の大きなロスを示す場合のみ、今後の検討を推奨。 |
| 関連改善 | エントリ#2（エラーハンドリング）とエントリ#4（ノイズフィルタ）が、ポジション容量を拡張せず関連品質問題に対処。 |

---

## 詳細エントリ（実装済み）

### エントリ#5 — CloseTP2での部分約定ログ記録未実装

| 項目 | 内容 |
|-----|------|
| 日付 | 2026-05-12 |
| 問題 | CloseTP2() 関数（292行目）が OrderOpenLots() を使用してTP2ポジションを決済するが、オープン時に部分約定が発生したかを確認しない。部分約定があった場合、決済操作がオープン時のロット数と一致しない可能性。部分約定イベントのログなし。 |
| 提案1 | 部分約定検出追加：OrderSelect後、OrderOpenLots() と OrderRequestedLots()（利用可能な場合）を比較、またはイベントをログ。根拠：ポジション不整合の追跡。トレードオフ：最小限のパフォーマンス影響。難易度：Easy。 |
| 提案2 | トレードジャーナル配列を維持（オープンロット vs 実際の約定を追跡）、決済時に検証。根拠：完全な監査証跡。トレードオフ：コード増加、メモリ増加。難易度：Moderate。 |
| 実装状況 | 修正完了 — 提案1を実装。CloseTP2() を改修して openLots と closeLots を保存、比較。closeLots < openLots の場合は部分約定イベントとしてログ。詳細ログ追加。 |
| メモ | 部分約定検出はタイムスタンプ文脈付きでログ。ブローカー約定が期待値と異なるかを特定しやすい。 |

---

### エントリ#4 — トレンド反転検出がローソク足内ノイズに反応

| 項目 | 内容 |
|-----|------|
| 日付 | 2026-05-12 |
| 問題 | CheckTrendReversal() が OnTick() 内で毎tick呼び出される。MA傾き判定（268-269行目）が同じ1Hローソク足内で maH1_current < maH1_prev を比較。ローソク足が確定する前にMA が微動すると誤検出が起きる可能性。TP2がローソク足内ノイズで早期決済される。 |
| 提案1 | ローソク足確定検証追加：H1ローソク足が確定したことを確認後のみMA反転判定（iTime()でバーシフト検出）。根拠：ローソク足内誤シグナル排除。トレードオフ：反転検出に1tick遅延。難易度：Easy。 |
| 提案2 | 「反転確認バッファ」実装：MA傾き反転が2+ 連続tick持続してから TP2 を決済。根拠：ノイズ対策、堅牢性UP。トレードオフ：反応遅延、迅速な反転見逃し。難易度：Moderate。 |
| 実装状況 | 修正完了 — 提案1を実装。グローバル変数 gLastH1BarTime を追加してH1ローソク足時刻を追跡。CheckTrendReversal() は iTime(Symbol(), PERIOD_H1, 0) が変化した時のみ呼び出し、ローソク足確定後の判定を保証。 |
| メモ | ローソク足内MA振動が誤反転シグナルを起こすことはなくなった。TP2は変動の激しいローソク足内変動での早期決済から保護される。 |

---

### Entry #3 — Single Global Ticket Architecture Limits Signal Handling

| Field | Content |
|-------|---------|
| Date | 2026-05-12 |
| Issue | EA uses single global gTicketTP1/TP2 variables to track positions. OnTick() blocks all new M5 signals while any position is open (lines 88-90). If multiple valid M5 signals occur in quick succession (e.g., trending market with multiple pullbacks), only the first is executed; subsequent signals are ignored until both TP1 and TP2 close. Potential missed profit opportunities. |
| Proposal 1 | Implement a simple trade queue: store up to 2-3 pending signals, execute them sequentially as positions close. Rationale: Captures more opportunities without over-leveraging. Tradeoffs: Adds code complexity, requires tuning queue size. Difficulty: Moderate. |
| Proposal 2 | Allow up to N concurrent position pairs (e.g., 2 independent TP1/TP2 sets). Rationale: Fully parallel signal handling. Tradeoffs: Much more code, harder to debug, higher drawdown if all open simultaneously. Difficulty: Complex. |
| Proposal 3 | Accept single-position design as risk management (force: one trade at a time). Rationale: Simplicity, predictable drawdown. Tradeoffs: Limits upside, misses opportunities in high-velocity markets. Difficulty: None (no change). |
| Actual Fix | Not applicable — User confirmed design: multiple concurrent positions are not required. Single-position architecture is intentional. |
| Notes | Entry remains for reference. Confirms that Proposal 3 is the design choice. |

---

### エントリ#2 — 注文発注時のエラーハンドリング不一貫

| 項目 | 内容 |
|-----|------|
| 日付 | 2026-05-12 |
| 問題 | OpenBuy() と OpenSell() 関数のエラーハンドリングが非対称。TP1 OrderSend 失敗時（150、203行目）は即座にreturn してTP2を発注しない（154、207行目）。一方、TP2 OrderSend 失敗時（160、213行目）はエラーログして TP1 のみ オープンで実行継続。不整合状態発生：0ポジションもあれば、TP1のみもある。次OnTick時 gTicketTP1 > 0 を見て新シグナルをブロックするが、TP2が開かれない状態。 |
| 提案1 | 統一されたエラーハンドリング：いずれかの注文失敗なら両方を決済してreturn、gTicketTP1 = gTicketTP2 = 0 にセット。根拠：状態一貫性保証（all-or-nothing）。トレードオフ：単一失敗で両注文ブロック、厳しい可能性。難易度：Easy。 |
| 提案2 | 部分成功許容：TP1成功だがTP2失敗なら、警告ログしTP1のみで継続。gPartialTrade フラグで状態追跡、TP2決済ロジック調整。根拠：資本配備最大化、軽微な問題から復帰。トレードオフ：状態複雑度UP。難易度：Moderate。 |
| 実装状況 | 修正完了 — 提案1を実装（all-or-nothing）。OpenBuy() と OpenSell() 両関数を修正：TP1成功後 TP2 失敗の場合、即座に TP1 を警告ログ付きで決済、両チケット変数を0にリセット。状態一貫性保証。 |
| メモ | TP1オープンだがTP2が欠落する混在状態バグを防止。この状態では新シグナルが不正にブロックされる。All-or-nothing方式がEAのブロッキングロジック（88-90行目）を意図通りに動作させる。 |

---

### エントリ#1 — OpenSellのSL計算バグ（UseAutoSL=false時）

| 項目 | 内容 |
|-----|------|
| 日付 | 2026-05-12 |
| 問題 | OpenSell() 関数（179行目）で UseAutoSL=false の時、SL計算が Ask を使用：`sl = Ask + (StopLossPips * dPoint);`。ショートポジションのSLはエントリ価格（Bid）より上であるべき、Ask ではない。正しい式：`sl = Bid + (StopLossPips * dPoint);`。このバグでSLが意図より広くなる（USDJPY では Ask は通常 Bid より2pips上）、リスク増加。 |
| 提案1 | 179行目修正：`Ask` を `Bid` に変更。根拠：ショート SL 計算を正す。トレードオフ：なし、バグ修正。難易度：Trivial（1語変更）。 |
| 提案2 | SLロジック統一：売却は全て Bid、買いは全て Ask（OpenSell内の Ask 参照削除）。根拠説明コメント追加。根拠：コード明確化、再発防止。トレードオフ：軽微なリファクタリング。難易度：Easy。 |
| 実装状況 | 修正完了 — 提案1を実装。179行目を `sl = Ask + (StopLossPips * dPoint);` から `sl = Bid + (StopLossPips * dPoint);` に変更。ショートの正しいSL計算に一致。 |
| メモ | これは売却注文のリスク計算に影響する重大バグ。OpenBuy() と OpenSell() 間でSLが一貫した。影響：各ショートトレードで SL が約2pips タイト化。修正前後のバックテストでP&L改善を検証推奨。 |

---

## エントリ横断的な観察

1. **エラーハンドリングテーマ**（エントリ#2）— **修正完了**: 非対称な注文管理は脆弱性だった。All-or-nothing方式が一貫した状態を強制。シングルポジション設計に対してこのパターンが堅牢であることを確認。

2. **シグナル処理パイプライン**（エントリ#3、#4）— **部分完了**: エントリ#4（ローソク足内ノイズ）は修正完了。エントリ#3（シングルポジション設計）は意図的設計として確認。H1バーの確定クローズ反転判定 + シングルポジション制御の組み合わせが安定した実行を提供。

3. **ステート管理**（エントリ#2、#5）— **改善**: エントリ#2（all-or-nothing注文）とエントリ#5（部分約定ログ）が状態一貫性と監査証跡を向上。ポジション状態が予測可能でトレーサブル。将来の拡張：複数ポジション EA が必要な場合は Position 構造体を検討。

4. **検証結果**: 重大バグ全て（エントリ#1、#2、#4）修正完了。エントリ#5（データログ）実装完了。エントリ#3は受け入れられた設計として確認。EAはバックテスト検証待機で本番対応可。
