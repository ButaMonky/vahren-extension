# 作業報告：#1635 シーンリストの右保持中のホイール

- Dot、2026-12-16 04:14:39開始、04:27:52検証終了（JST）。作業場所：`%TEMP%/dot-1635-scene-right-wheel-20261216-0414/repo`（専用clone）。
- `prototypes-02-09` の `c30355e857a5a1b4e894b3a08e237ec18d024411` → `dot/1635-scene-right-wheel`。PR：本報告を含む同名ブランチから提出、取り込みは別。
- [再現](https://github.com/ButaMonky/vahren-extension/issues/1635#issuecomment-7741964384)／[担当](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7746754280)。作者の明示承認（04:12 JST）は専用仕様書1枚の新設と局所修正。独立査読で仕様書・製品・試験と修正前後の判定を照合し、重大・中程度の指摘なし。

## 1. まとめ

右ボタンを押したまま一覧をホイールで送ると、離した時に別のシーンを開いていました。
シーンリストは縦ホイールでその右押下を取り消します。上下端で一覧が動かないときも同じです。
次の右クリックは今指している行に効きます。作品の保存形式や見た目は変えていません。

## 2. 仕様ごとの結果

|条件|結果|
|---|---|
|1. 誤遷移・メニューを防ぐ|中央・上端・下端・1pxの微動で元の編集面、1.25秒、選択、履歴、未保存状態、作品内容が変わらず、メニューなし。|
|2. 送りと押し直し|右ドラッグで3行、続けてホイールで計6行。1px動かしても維持。通常の右クリックをやり直すと送り先が開く。|
|3. 既存操作を保つ|ホイール単独、右ドラッグだけの場合と、下記の既存試験で確認。|
|4. 検証|専用試験は論理サイズ1920×1080・1366×768で各7ケース。物理マウス・AviUtl2実機は未判定。|

## 3–4. 変更・公開関数

- 新規 `docs/codex/tasks/ISSUE-1635-scene-right-wheel.md`：条件と変更範囲。
- 変更 `prototypes/09_strategy/scripts/strategy/cutscene_list_panel.gd`：縦ホイール押下時に右押下の開始位置を破棄する対象にシーンを追加。マーク情報の解除は従来どおりマーク一覧だけ。
- 新規 `prototypes/09_strategy/tests/editor_issue_1635_scene_right_wheel.gd`：シーンリストへの合成入力。
- 新規 `docs/codex/reports/2026-12-16_ISSUE-1635-scene-right-wheel.md`：本報告。公開関数の追加なし。

## 5. 実行した試験

Godot 4.7.2、別コピー、音声Dummy。構文は `--headless --check-only`。描画は通常画面とは別のWindowsデスクトップで `--windowed --display-driver windows --rendering-method gl_compatibility --rendering-driver opengl3 --max-fps 60`、各 `--script res://tests/<試験名>.gd`。画面入力はGodotへの合成イベント。

|試験|成功|失敗|終了|
|---|---:|---:|---:|
|editor_issue_1635_scene_right_wheel（修正前）|112|28|1|
|editor_issue_1635_scene_right_wheel（修正後）|146|0|0|
|editor_issue_1635_scene_order|48|0|0|
|editor_issue_1635_object_frame|48|0|0|
|editor_issue_1636_mark_drag|97|0|0|
|修正後の合計|339|0|全4本0|

修正前は中央・両端・微動でメニューと編集面の切替、ドラッグ後にホイールを回して少し動かすと送りの巻き戻しを検出。修正前は中央で元の編集面を離れたため、押し直しの追加3判定×2解像度に到達しない。試験は前後で同一（`09bcf980`）。失敗数は不具合数ではない。

初回 `--headless --import` 終了0、LuaDefaultObjectMetatable の警告1件。製品と専用試験の `--headless --check-only` と上記の各実行は標準エラーなし。描画試験中に前面化・入力デスクトップ切替は検出せず。

`python tools/check_scope.py --spec docs/codex/tasks/ISSUE-1635-scene-right-wheel.md --base origin/prototypes-02-09`：OK 3件、NG 1件。唯一のNGは保護対象 `docs/codex/tasks/**` の作者承認済み新規仕様書。検査器を変更せず、別途ファイル名と変更種別を照合し、新規3・変更1のみ、範囲外0。 `git diff --check` に問題なし。

## 6. 手で確かめる方法

1. 独立シーンを一覧が縦に送れる数だけ用意し、Rootで帯を選択して時刻を少し動かす。
2. 一覧の独立シーンの行で右ボタンを押したまま下ホイールを1回回して離す。3行送られ、Rootのままメニューが出ないことを確認する。
3. 上端で上送り、下端で下送りを試す。右ドラッグしてから回し、少し動かしても送りが戻らないことを確かめる。
4. 押し直して普通に右クリックすると、その行のシーンに移りメニューが出ることを確認する。

## 7–9. 未確認・判断・範囲外

- AviUtl2実機での同じ複合入力と物理マウスは未確認。専用試験が見る履歴は編集ラベルと適用位置。通常右クリックのシーン遷移は従来動作として維持。
- 他のパネルやシーン切替そのものは変更なし。#1635 全体の完了やマージを意味しない。

## 10. コミット

- `33d39eb` #1635 シーン一覧で右保持中にホイールを回した後の誤遷移を防ぐ
- 本報告の追加は別コミット。
