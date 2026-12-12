# 前から失敗していた試験2本の調査（2026-12-12）

## editor_cutscene_timeline_pointer（失敗6件）：試験の見本データが古い

**原因**：試験の見本の帯は種類が `text` で、キーを `"keys": {"text": [...]}` に打っていた。本体ではテキストの文（`text`）にキーを打てない決まりがある（`cutscene_sample.gd` の `TEXT_NO_KEY` と `_text_object_problem()`）。帯をドラッグすると `KeyTools.translate_bands()` がこの決まりで止め、「「text」にはキーを打てません」と出して帯を動かさなかった。帯の移動・取り消し・やり直し・吸着・左端の6件が、すべてこの1つの原因で失敗していた。本体のドラッグの処理は正しく動いている。

**直し方**：見本のキーを、テキストの帯でもキーを打てる不透明度（`opacity`）に替えた。確かめる中身（帯と一緒にキーも1秒動く、など）は変えていない。

**結果**：成功30・失敗0（画面付き・画面なしの両方）。本線のままでは画面付きでも成功24・失敗6。

## editor_cutscene_compositions（時間切れ）：失敗ではなく、画面なしで回したため

**原因**：この試験は描いた絵の画素を読むので、`RenderingServer.frame_post_draw` を待つ。画面なし（`--headless`）では描画が起きず、この合図が来ないので止まって見えた。公式の手順（`tools/run_tests.ps1`）は `editor_` で始まる試験を画面付き（`--windowed --rendering-driver opengl3`、Linux では xvfb）で回す。

**結果**：公式と同じ画面付きで成功32・失敗0。本体も試験も直す所はない。

## 同じ回で画面付きで確かめた試験

`editor_cutscene_marker_drag_escape` 9/0、`editor_cutscene_key_paste_other_shot` 9/0、`editor_cutscene_band_drag_escape` 8/0、`editor_cutscene_key_tools` 26/0、`editor_cutscene_toolbar` 40/0、`editor_cutscene_composition_loop` 15/0。
