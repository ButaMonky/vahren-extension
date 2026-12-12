# 作業報告　#1252・#1193・#1192・#1218・#1245 演出タイムラインの入力

- 担当 Claude。2026-12-12。
- 起点 `a977650`（prototypes-02-09）、枝 `claude/timeline-input-1245-1252-1218-1193-1192`。
- Linux の Godot 4.7.2（xvfb の画面つき、OpenGL・音なし）で試験した。物理マウスと目視の確認はしていない。

## 結果

| Issue | 結果 | 主な変更 |
| --- | --- | --- |
| #1252 | 直した | 再生位置の入力の読み方を `cutscene_time_units.gd` の `parse_position` に移し、数字の途中の単位・空白を消さない |
| #1193 | 直した | クリック待ちの重複で拒否したとき、ぶつかった待ちの時刻と名前を目印の欄の下とタイムラインの上に出す |
| #1192 | 直した | 演出の長さを短くできないとき、最短値と原因（帯・クリック待ち・止めない目印）を長さの欄の下に出し、原因の位置へ移れる |
| #1218 | 直した | Shift 付きの帯のドラッグで、端の近くの目印・クリック待ちに目盛りより先に吸着する |
| #1245 | 本線で直っていた | 試験だけ追加。#1456 で、ドラッグ中の帯を行番号ではなく帯IDから求めるようになっていた |

## 何が悪かったか・どう直したか

- **#1252**：`seek_text` が入力全体から全角空白と「秒」を消してから読んでいたため、「1秒2」「1　2」が12秒になり、「1秒2コマ」は12コマになった。新しい `Units.parse_position` は前後の空白（半角・全角）と、末尾の単位の前の空白だけを取り、数字の途中に単位・空白があれば読まない。そのときは「数字の途中にある単位や空白は読めません。」と形の例を出し、欄の文字は残す。「1.2秒」「1:02」「62f」「62コマ」は従来どおり。「1秒2コマ」の明示的な読み取りは作らず、拒否にした（新しい書き方を増やさない、いちばん小さい安全な扱い）。
- **#1193**：重複の説明が［種類］欄のツールチップだけにあった。`_show_stop_conflict` で、ツールチップに加えて目印の欄の下（`TimelineMarkerNotice`）と、タイムラインのすぐ上の案内（`StoryTrackStatus`）に「2.000秒には『一つ目』のクリック待ちがあります。同じ時刻にクリック待ちは1つだけ置けます。」を出す。時刻欄・ドラッグ・種類の変更の3つの経路で同じ。次の有効な移動・種類の変更で消える（タイムラインの案内は、この理由を出していたときだけ消す）。重複の判定（時刻の完全一致）、普通の目印を待ちに重ねられること、履歴は変えていない。理由の文は新しい `cutscene_timeline_limits.gd` で作る。
- **#1192**：長さは最短値に戻るが理由が出なかった。`Limits.duration_limit` で最短値と、その時刻で終わる帯・目印を集め、長さの欄のすぐ下（`StoryShotLengthNotice`）に「4.00秒にはできません。帯「遅い字幕」が8.00秒まで、クリック待ち『離れた待ち』が8.00秒にあるため、8.00秒より短くできません（帯や目印は消していません）。」のように出す。帯・クリック待ち・再生を止めない目印を分け、同じ時刻のものは全部（4件以上は「ほか N件」）。非表示・鍵付きの帯も含む。［原因の位置へ移る］（`StoryShotLengthReveal`）は、目印ならそれを選び、帯ならその行が見える所まで縦に送って、再生位置をその時刻へ移す。帯の選択・表示設定・鍵は変えない。最短値に戻す既存の動きは変えていない。
- **#1218**：Shift の吸着先が目盛りだけだった。新しい `cutscene_marker_snap.gd` の `nearest` で、動かしている端（帯全体なら開始と終了の両方）から8px以内の目印を探し、あれば目盛りより先にその時刻へ合わせる。端の伸縮は目印の時刻をそのまま入れるので、6.137秒の待ちにも0.01秒刻みで丸まらずに合う。同じ距離なら早い時刻・小さい番号の順で選び、結果が揺れない。目印に吸着しているあいだは、その時刻に水色の線と「目印『扉』（6.130秒）に吸着」／「クリック待ち『…』に吸着」を出し、目盛りへの吸着と見分けられる。目印が遠ければ今までどおり目盛り、Alt では吸着なし。となりの物に止められて目印に届かないときは吸着の表示を消す。帯のツールチップにも目印への吸着を書き足した。
- **#1245**：Issue の手順（上段A 1〜3秒・下段B 4〜6秒、Aを1秒右へドラッグ中に Ctrl+↓）を試験にした。今の本線では、時間が重ならない2本は Ctrl+↓ でAがBの段へ移るだけで配列の番号が変わらないため、手順どおりでは差が出ない。番号が入れ替わる「重なる帯」の場合も足し、#1456 の取り込み前の `cutscene_editor.gd` に差し替えると「Bが1秒ずれ、Aは動かない」（Issue と同じ症状）で2件失敗し、起点 `a977650` では全部成功することを確かめた。製品の変更はしていない。

## 変更したファイル

- `prototypes/09_strategy/scripts/strategy/cutscene_editor.gd`：上の各機能の接続だけ（入力の読み方の呼び出し、理由の表示欄、吸着の選択とガイドの描画）。音まわりには触れていない。
- `prototypes/09_strategy/scripts/strategy/cutscene_time_units.gd`：`parse_position`・`_trim_spaces` を追加。
- 新規 `prototypes/09_strategy/scripts/strategy/cutscene_timeline_limits.gd`：`stop_conflict`・`stop_conflict_text`・`duration_limit`・`duration_limit_text`。
- 新規 `prototypes/09_strategy/scripts/strategy/cutscene_marker_snap.gd`：`nearest`・`label`。
- 試験5本（下の表）。

保存形式・作品の再生ルール・Lua に渡す情報は変えていない。

## 試験

| 試験 | 起点（直す前） | 直した後 |
| --- | --- | --- |
| `editor_cutscene_seek_units.gd`（#1252） | 成功10・失敗7 | 成功17・失敗0 |
| `editor_cutscene_stop_conflict_notice.gd`（#1193、ドラッグは座標つきマウス入力） | 成功14・失敗5 | 成功19・失敗0 |
| `editor_cutscene_length_limit_notice.gd`（#1192） | 成功8・失敗7 | 成功17・失敗0 |
| `editor_cutscene_band_marker_snap.gd`（#1218、座標つきマウス入力） | 成功12・失敗5 | 成功17・失敗0 |
| `editor_cutscene_band_drag_reorder.gd`（#1245） | 起点で成功21・失敗0（#1456 前の版では成功19・失敗2） | 成功21・失敗0 |

関係する既存の試験は、すべて起点と同じ結果：`editor_cutscene_seek_number` 12/0、`check_cutscene_time_units` 24/0、`editor_cutscene_time_units` 18/0、`editor_cutscene_markers` 27/0、`editor_cutscene_marker_kinds` 5/0、`editor_cutscene_stop_markers` 11/0、`editor_cutscene_marker_drag_escape` 9/0、`check_cutscene_markers` 19/0、`editor_cutscene_length_ctrl_save` 5/0、`editor_cutscene_property_panel` 27/0、`editor_cutscene_timeline_pointer` 30/0、`editor_cutscene_band_drag_escape` 8/0、`check_issue_1455_band_drag_identity` 13/0、`check_issue_1512_band_translation` 50/0、`editor_cutscene_layers` 19/0、`editor_cutscene_key_tools` 26/0。`editor_cutscene_history` は 51/1 で、失敗の「作品検査の一覧を開く」は起点でも同じく失敗する（この作業とは別）。

gdlint：新しいファイルと試験は問題なし。`cutscene_editor.gd` は起点と同じ9件（既存の行の長さ）のまま。

## 判断したこと・残り

- #1252 の「1秒2コマ」は読まずに拒否した。読みたい場合は別に決める。
- #1218 の吸着距離は8px、Shift のときだけ目印を優先する。ほかの帯・キー・音の波形への整列は扱っていない。
- #1192 の［原因の位置へ移る］は、帯を選ばずに行を見せるだけにした（鍵付きの帯は選べないため、また長さの欄を閉じないため）。
- 試験中に気づいた別件（未調査）：2本のうち1本だけ段（`layer`）を書いた作品を、編集画面で最初に開いた直後、タイムラインの行が空のままだった。両方に書く・両方に書かない場合は出た。今回は試験の作り方で避け、製品は変えていない。
