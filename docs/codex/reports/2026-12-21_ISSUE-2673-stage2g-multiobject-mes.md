# #2673 段階2g 報告：multiobject・mes・テキストの中の <?…?>

- 仕様書：docs/codex/tasks/ISSUE-2673-stage2-script-draw.md（5章 2g）
- 変更：`cutscene_script_control.gd`（multiobject・mes・expand_text・命令数の上限の分け方）、`cutscene_sample.gd`（_sample_text で `<?` を含む本文を展開）
- 新規：試験 `tests/cutscene_script_s2_multi.gd`

## できたこと
- `obj.multiobject(数, 関数)`：0〜4096 個。index・num を変えて関数を呼び、描いていなければ1回描き足す。入れ子は何もしない
- `obj.mes(文字)`・`mes(文字)`：テキストの中で文字を足す（64 KiB まで）
- テキストの物の本文の `<?…?>`：上から順に動かし、変数はかたまりの間で共有（64 個まで）。誤りのかたまり以降は空にし、警告を1回
- 説明書の例の `string.format("%02d", 小数)` が動くよう、`%d` に小数を通す（`string.format(...)` の書き方だけ）

## 命令数の上限
- ふだんは 30万命令で止める。multiobject を呼んだ文だけ 210万まで許す（4096 個を回すため。判断6A）
- 止まらない文が毎コマ 200万命令まで走って重くならないよう、独立レビューの気づきを受けて分けた

## 違い・まだ
- multiobject が返す時間のずらし、個別オブジェクトごとの後のフィルタ効果は使わない
- 本文の展開は `_sample_text` の中だけ。文字送りの長さは展開後の本文で決まり、エディターの文字数の表示は展開前を見る

## 試験（Godot 4.7.2、Linux xvfb）
- cutscene_script_s2_multi（新規）：成功 66 失敗 0
- s2_text 76/0、s2_load 79/0、s2_buffers 90/0、s2_poly 85/0、s2_draw 68/0、control_api 160/0、control_draw 30/0、motion_effects 237/0、unified_band_effects 50/0
- テキスト・台詞・メッセージ窓に関係する既存の試験 約50本：変更前後で結果が同じ
- 独立レビュー：承認（上限の分け方と変数名を直した）
