# 報告：#487 改行と .import・.uid の扱い
- 担当：Claude。起点 `fde748c42b997a288163e8b554554d86adde1b23`、枝 `claude/git-line-endings`。
- 変更：`.gitattributes`、新規 `tools/check_godot_meta.py`・`tools/test_check_godot_meta.py`、新規 `docs/git-line-endings.md`、この報告書。ゲームのコードとデータは変えていない。

## したこと
1. `.gitattributes`：Godot のファイル（.gd・.gdshader・.tscn・.tres・.godot・.import・.uid・.gdextension・.cfg）と、データ・文書・コード（.json・.md・.py・.c/.h/.cpp など）を `text eol=lf`。`.bat` は `-text`（今の CRLF のまま）。絵・音・.dll・.so などは `binary`。
   - `git add --renormalize .` で、`.gitattributes` 以外に変わるファイルが無いことを確かめた（今のリポジトリはもともと LF。CRLF は .bat の2本だけ）。
2. `tools/check_godot_meta.py`：.uid・.import の入れ忘れ、元のファイルが無い残り物、作業コピーにあって git に入っていない物、リポジトリの中の CRLF を調べる。`--since <時点>` でその後に足した・変えたファイルだけ調べて、問題があれば終了コード 1（PR の前に使う）。全体を見るときは引数なし（一覧だけ）か `--strict`。
   - .gdignore のあるフォルダー、Godot のプロジェクトの外、古い試作（01〜03）の絵の .import は調べない。
3. `docs/git-line-endings.md`：決まりと、PC で取り込みが止まったときの手順（エディターを閉じる → `git restore -- "*.import"` → `git clean -n／-f -- "*.uid" "*.import"` → pull）。

## 試験
- `python3 tools/test_check_godot_meta.py`：4/4 成功（作り物のファイル一覧で、入れ忘れ・対象だけ・作業コピーの入れ忘れ・古い試作の除外）。
- `python3 tools/check_godot_meta.py --since origin/prototypes-02-09`（この枝）：調べたファイル 0 件、問題 0 件（.gitattributes とツールと文書は対象外の種類）。
- `git clean -n -- "*.uid" "*.import"` で、手順の書き方どおりに一覧が出ることを確かめた。

## 今の状態（作業用の環境、起点 fde748c42b997a288163e8b554554d86adde1b23、`python3 tools/check_godot_meta.py`）
- 問題 815 件：.uid が入っていない 442、.import が入っていない 37、元のファイルが無い .uid 7、作業コピーにあって git に入っていない 329（作業用の環境で画面なしの Godot が作った物）。
- .uid が入っていない場所の内訳：
```
    360 .uid が入っていない: prototypes/09_strategy/tests
     54 .uid が入っていない: prototypes/09_strategy/scripts
      7 .uid が入っていない: prototypes/09_strategy/shaders
      7 .uid が入っていない: prototypes/03_isometric/scripts
      7 .uid が入っていない: prototypes/02_tiles/scripts
      1 .uid が入っていない: prototypes/08_editor/tests
      1 .uid が入っていない: prototypes/08_editor/scripts
      1 .uid が入っていない: prototypes/07_disaster/tests
      1 .uid が入っていない: prototypes/07_disaster/scripts
      1 .uid が入っていない: prototypes/03_isometric/tests
      1 .uid が入っていない: prototypes/02_tiles/tests
      1 .uid が入っていない: docs/codex/reports/vfx-effekseer-evaluation/probe.gd
```
- .import が入っていない・元のファイルが無い .uid：
```
.import が入っていない: docs/codex/reports/vfx-effekseer-evaluation/effects/textures/fire.png
.import が入っていない: docs/codex/reports/vfx-effekseer-evaluation/effects/textures/flash.png
.import が入っていない: docs/codex/reports/vfx-effekseer-evaluation/effects/textures/smoke.png
元のファイルが無い.uid（消し忘れ）: prototypes/05_army/shaders/depth_test.gdshader.uid
元のファイルが無い.uid（消し忘れ）: prototypes/05_army/tests/bench_baseline.gd.uid
元のファイルが無い.uid（消し忘れ）: prototypes/06_native/shaders/sprite_depth.gdshader.uid
.import が入っていない: prototypes/07_disaster/assets/sounds/rain_loop.wav
.import が入っていない: prototypes/07_disaster/assets/sounds/rumble.wav
.import が入っていない: prototypes/07_disaster/assets/sounds/thunder.wav
.import が入っていない: prototypes/07_disaster/assets/sounds/water_rush.wav
元のファイルが無い.uid（消し忘れ）: prototypes/07_disaster/shaders/sprite_depth.gdshader.uid
元のファイルが無い.uid（消し忘れ）: prototypes/08_editor/shaders/sprite_depth.gdshader.uid
.import が入っていない: prototypes/09_strategy/art/codex_v1/preview/grassland/comparison.png
.import が入っていない: prototypes/09_strategy/art/codex_v1/preview/grassland/grassland_01.png
.import が入っていない: prototypes/09_strategy/art/codex_v1/preview/grassland/grassland_01_field.png
.import が入っていない: prototypes/09_strategy/art/codex_v1/preview/grassland/grassland_02.png
.import が入っていない: prototypes/09_strategy/art/codex_v1/preview/grassland/grassland_02_field.png
.import が入っていない: prototypes/09_strategy/art/codex_v1/preview/grassland/grassland_03.png
.import が入っていない: prototypes/09_strategy/art/codex_v1/preview/grassland/grassland_03_field.png
.import が入っていない: prototypes/09_strategy/art/codex_v1/preview/grassland/grassland_04.png
.import が入っていない: prototypes/09_strategy/art/codex_v1/preview/grassland/grassland_04_field.png
.import が入っていない: prototypes/09_strategy/art/codex_v1/preview/grassland/grassland_05.png
.import が入っていない: prototypes/09_strategy/art/codex_v1/preview/grassland/grassland_05_field.png
.import が入っていない: prototypes/09_strategy/art/codex_v1/preview/grassland/grassland_06.png
.import が入っていない: prototypes/09_strategy/art/codex_v1/preview/grassland/grassland_06_field.png
.import が入っていない: prototypes/09_strategy/art/codex_v1/preview/grassland/grassland_07.png
.import が入っていない: prototypes/09_strategy/art/codex_v1/preview/grassland/grassland_07_field.png
.import が入っていない: prototypes/09_strategy/art/codex_v1/preview/grassland/grassland_08.png
.import が入っていない: prototypes/09_strategy/art/codex_v1/preview/grassland/grassland_08_field.png
.import が入っていない: prototypes/09_strategy/art/codex_v1/preview/grassland/grassland_09.png
.import が入っていない: prototypes/09_strategy/art/codex_v1/preview/grassland/grassland_09_field.png
.import が入っていない: prototypes/09_strategy/art/codex_v1/preview/grassland/grassland_10.png
.import が入っていない: prototypes/09_strategy/art/codex_v1/preview/grassland/grassland_10_field.png
.import が入っていない: prototypes/09_strategy/art/codex_v1/preview/grassland/grassland_gallery.png
.import が入っていない: prototypes/09_strategy/data/strategy/art/watergate-night.png
.import が入っていない: prototypes/09_strategy/data/strategy/assets/harbor_lantern_keeper.png
.import が入っていない: prototypes/09_strategy/data/strategy/assets/returning_tide_chart.png
.import が入っていない: prototypes/09_strategy/data/strategy/assets/returning_tide_keep_before.png
.import が入っていない: prototypes/09_strategy/data/strategy/assets/returning_tide_keep_rise.png
.import が入っていない: prototypes/09_strategy/library/deciduous_candidate/tree.png
元のファイルが無い.uid（消し忘れ）: prototypes/09_strategy/shaders/sprite_depth.gdshader.uid
元のファイルが無い.uid（消し忘れ）: prototypes/09_strategy/tests/_audio_raw.gd.uid
.import が入っていない: prototypes/09_strategy/tests/fixtures/town_building_candidates/building.png
.import が入っていない: prototypes/09_strategy/tests/fixtures/town_building_candidates/house.png
```
- 気づいたこと：`data/strategy/assets/` などの絵は、実行中にパスで読む作品の素材かもしれない（その場合 .import は要らないので、フォルダーに .gdignore を置くか、確認の対象から外す）。

## 確認できないこと・残り（作者と相談）
- 今ある 442 件の .uid と 37 件の .import をまとめて入れるか。背番号（uid）は PC の Godot で作られた物を正にしたいので、**PC で Godot のエディターを開いてできた物を入れる**のがよい（作業用の環境で作るとちがう背番号になり、PC とぶつかる）。
- 元のファイルが無い .uid 7 件を消すか。
- Windows の PC での `git add --renormalize .` の結果（PC の作業コピーでは .import に CRLF の物が混ざっている可能性があり、一度だけ差分が出るかもしれない。出たらそのままコミットしてよい）。
