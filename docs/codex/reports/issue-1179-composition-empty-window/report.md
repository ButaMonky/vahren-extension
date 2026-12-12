# #1179 入れ子の演出：一度も映らない帯を作品検査で注意する

## 原因
親の帯が子のどこを再生するかは `cutscene_sample.gd` の `_media_time()` で決まり、`_sample_composition()` はその時刻が `0 以上 子の長さ未満` のときだけ描く。繰り返しなしで読み始めが子の長さ以上だと、帯の全区間で何も描かない。作品検査の `Composition.issues()` は参照切れ・循環・上限しか見ておらず、この状態を示していなかった。

## 修正
- `cutscene_composition.gd` に `empty_windows()` を足した。作品の各場面の入れ子の帯を埋め込みの内側までたどり、帯の始まりと終わりでの子の時刻（`_media_time()` と同じ式、分割後の `source_clock` を含む）が子の長さと重ならない帯を示す。繰り返す帯（範囲が正しいもの）は対象外。
- 参照先の場面の中はその場面自身の行で調べ、祖先の帯から同じ欠けを重ねて数えない（三層なら中間の場面の帯だけ）。
- `scenario_project_inspector.gd` で、この結果を**注意**として作品検査に出す。`track_path`・`field: "source_in"`・`time`（帯の頭）を付け、既存の「問題の場所へ」で帯を開ける。
- 保存の検査（`Composition.issues()` と `scenario_authoring.gd`）には入れていない。直している途中の保存は止めない。保存形式は変更なし。

## 試験
- 新規 `tests/check_composition_empty_window.gd`：成功9・失敗0（1.5秒の子を2.0秒から読む帯で注意1件・保存の検査は通る、作品検査では注意として出て帯を開ける、0.5秒から・繰り返す帯は示さない、分割の右半分だけ示す、埋め込みの内側、三層は中間だけ、子を長くすると消えて読み始めは不変）。修正前は `empty_windows()` が無く実行できない。
- 既存：`check_cutscene_composition_refs` 11/0、`check_cutscene_compositions` 23/0、`check_cutscene_composition_loop` 17/0、`check_strategy_project_inspector` 32/0、`check_export_blocks_inspector_errors` 59/0、`editor_cutscene_composition_loop` 15/0、`editor_story_route_inspector` 9/0。
- 未確認：実機の画面で検査の行から帯を開く操作。
