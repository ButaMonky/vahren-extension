# 演出のテキスト・窓（段階①）報告

仕様：docs/codex/tasks/CUTSCENE-TEXT-OBJECTS.md の ①。作者の決定（2026-12-11）：物の名前は `text`、dialogue ノードは触らない、旧形式は互換なし（同梱は変換の道具で一度だけ変換）。

## したこと
- 新しい物 `text`（center/left、話し手・声・表情、名前の板、文字送り）と `message_window`（箱だけ）。検査・描画・右パネルの設定・追加メニュー・「会話を演出に複製」。
- `caption` 帯を廃止（コード・画面・試験）。message 帯は②まで残す。
- `tools/convert_cutscene_text.py`（`--check`／`--write`、2回目は変化なし、キー付きの帯は書き換えずに失敗）で、同梱の caption 帯を text へ変換。
- 変換した data：prototypes/09_strategy/data/strategy の7ファイル、ほかに library・vfx の見本の json（caption を含んでいたため。scope 外だが、変換しないと開けなくなる）。
- 画素の確認：変更前のコードで撮った同梱の字幕196コマと、変換後の描画が差0。

## 試験
- 新規：check_cutscene_text_objects（48/48）、editor_cutscene_text_objects（8/8）、tools/test_convert_cutscene_text.py（OK）。
- 既存の caption 前提の試験約50本を text 形式へ書き直し（合格の条件は下げていない。本文・文字送りにキーを打てない前提へ変更したもの：editor_cutscene_caption_style ほか）。
- 演出まわり約125本を実行し、失敗35本を基準（prototypes-02-09）と突き合わせた。34本は基準でも同じ失敗・時間切れ（画面なし実行の問題）、1本（editor_cutscene_legacy_drafts）は本文キーの前提の違いで text 版に直した。
- この環境で基準でも落ちる／終わらない：editor_cutscene_history、property_panel、compositions ほか。
