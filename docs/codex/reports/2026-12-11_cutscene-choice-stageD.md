# 演出の選択画面 段階D（プリセット）報告 2026-12-11

## やったこと
- 新規 `scripts/strategy/cutscene_choice_presets.gd`：8種（vertical_list・horizontal_row・grid・character_select・window_list・yes_no・cards・ring）の置き方を作る。`layout(名前, 項目数)`＝配置の計算、`problem(帯, 名前)`＝検査（0個・25個以上・知らない名前）、`apply(帯, 名前)`＝帯をその場で並べ直す（問題があれば何も変えず文を返す）。
- 右パネル（`cutscene_editor.gd`）：先頭に「プリセット（見本の置き方）」の選択（`ChoicePreset`）と「この形に並べ直す」（`ChoiceArrange`）。選ぶだけでは並べ直さず名前（`properties.preset`）だけ変わる。並べ直しは1回の操作として元に戻す・やり直せる。
- 保存の形は変えていない（choice 帯のデータのまま）。変えるのは各項目の `looks`（x・y・scale・色・補間・時間は既定へ）・`plate` の幅と高さ・`text_dx/dy`、帯の `title_x/title_y/detail/preset` だけ。数・文字・値・行き先・絵・説明は不変。
- キャラ選択の顔画像：仕様どおり「絵は変えない」ので画像は入れていない（板と文字のみ）。新しい画像なし。

## 仕様との違い（判断した点）
1. 項目が多くて4章の式どおりだと画面から出る場合（横並び n≥7、縦リスト n≥12 など）は、間隔を詰めて収める（式が収まる数では式どおり）。板の幅・高さも間隔に合わせて小さくなる。窓の中は y=820 から下端1040までに詰める。
2. window_list の「左揃え」：文字の揃えを選ぶ項目が選択画面に無く、保存形も変えないため左揃えにしていない（中央揃えのまま、板なし）。必要なら別途設計が要る。
3. yes_no：項目が1個なら既存の項目を残して「いいえ」を足す（既存の文字が空なら先頭を「はい」にする）。3個以上は 400 間隔で中央に並べる。
4. 他のプリセットの `text_dy` は 0 に戻す（キャラ選択の100が残らないように）。
5. 並べ直しは見た目の補間と時間も既定へ戻す（仕様の「既定の補間を一括で」に従う）。

## 試験
- `tests/check_cutscene_choice_presets.gd`：54 成功・0 失敗（式どおり n=1・2・5・12、8種×1〜24個が検査を通り位置が画面内、文字・値・行き先の不変、べき等、上限超えは無変更）。
- `tests/editor_cutscene_choice_presets.gd`：9 成功・0 失敗（選ぶだけでは動かない→並べ直し→1つ動かす→元に戻す2回で元の配置→やり直し）。
- 既存の演出・選択画面の試験の結果は下記。
- 選択画面の既存6本（check/editor の band・looks・play）全合格（21・24・25・13・18・30）。
- `check_cutscene_*`・`editor_cutscene_*`・`check_scenario_event*`・`check_battle_cutscene*` の全127本を回した範囲：新たに落ちた物は無し。headless（画面なし）の環境で元から落ちる物（editor_cutscene_history・audio_pan・emission_shapes・camera_path・camera_shake・check_cutscene_gpu_* 2本）は、変更前のコミットで同じ失敗数を確認。実描画・個人設定が要る物（object_guide・particle_browser・particle_collision・particle_presets・particle_sprites・property_panel・surface_reuse）は画面なしで失敗する性質のメッセージ。
- 200〜280秒で終わらず打ち切った物（masks・mouths・particle_blend・particle_bursts・particle_variation・region_grayscale・ripple_pixels・timeline_diagnostics・track_audition・track_order・waveform）は未確認。選択画面とは別の機能で、変更箇所（右パネルの choice 節）に触れない。
