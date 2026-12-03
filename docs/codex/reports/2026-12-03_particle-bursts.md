# 指定したコマで粒子を一斉に出す

[仕様とPRの引き継ぎ先　Issue #263](https://github.com/ButaMonky/vahren-extension/issues/263)

## できるようになったこと

演出エディターで粒子の帯を選び、「素材と時間」の「一斉発生」にコマと個数を登録する。橋が崩れる瞬間のように隣り合うコマに異なる個数を置いたり、鐘の合図に合わせて一定間隔で繰り返したりできる。

![鐘を0コマ、橋の崩落を10・11コマに設定した下見](2026-12-03_particle-bursts.png)

| 項目 | 確認結果 |
| --- | --- |
| 追加・更新・削除 | 順不同に登録してもコマ順に並ぶ。既存の行を選び、個数を変更・削除できた |
| 発生・寿命・繰り返し | 0コマに鐘2個、10・11コマに崩落4個・3個を設定。10コマ直前は0個、11コマは7個、30コマは次の鐘2個だった |
| シークと保存 | 画面付き試験で正再生・逆シーク・保存し直した台本の直接シークの画素が一致。帯を分割しても出生時刻・座標・散り方が一致した |
| 負荷と上限 | 1周期の登録合計は256個まで。寿命の長い粒が複数周期にまたがる場合、一斉発生分は新しいものから最大256個を表示 |
| 従来の作品 | 追加項目がないときは従来の連続発生。設定欄を開くだけではデータが変わらず、両方式を同時に使える |

## 実装

- `scripts/strategy/cutscene_particle_bursts.gd` の `valid(emitter)` で予定を検査し、`living(emitter, age)` で再生位置に残る粒の出生コマと番号を返す。
- `scripts/strategy/cutscene_sample.gd` で、一斉発生にも出生時の位置キー、種による散り方、重力、寿命、衝突を適用する。
- `scripts/strategy/cutscene_particle_burst_editor.gd` と `cutscene_editor.gd` に入力欄を追加。周期に入らないコマや合計上限を超える変更はその場で理由を表示する。
- 専用試験は `tests/check_cutscene_particle_bursts.gd` と `tests/editor_cutscene_particle_bursts.gd`。上記のパスは `prototypes/09_strategy/` からの相対パス。

## 試験

Windows、Godot 4.7.2。各試験を `--path prototypes/09_strategy --script res://tests/<試験名>.gd` で実行。計算の試験はヘッドレス、画面の試験はCompatibility描画を使用した。

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| check_cutscene_particle_bursts | 31 | 0 |
| editor_cutscene_particle_bursts（画像出力あり） | 9 | 0 |
| check_cutscene_particle_cache | 13 | 0 |
| check_cutscene_particle_collision | 45 | 0 |
| check_gimmick_particle_scrub | 40 | 0 |
| check_cutscene_trim | 33 | 0 |
| editor_cutscene_particles | 35 | 0 |
| editor_cutscene_particle_collision | 26 | 0 |
| 合計 | 232 | 0 |

戦闘計算と地図形式の変更はなく、戦闘の照合値7本は対象外。専用の計算試験は実装前に発生コマ・個数・周期の確認で失敗した。画面試験は表示倍率に合わせてキャンバスを切り出し、粒子の見た目を比較した。

Issue #263 の範囲を転記し、`tools/check_scope.py` で起点コミットとの差分を照合した。結果は「OK 8 件、NG 0 件」。

## 画面で試す手順

1. イベントの演出画面で「粒子」の帯を追加し、「素材と時間」を開く。
2. 「毎秒の連続発生も使う」を外し、繰り返す間隔を30にする。0・10・11コマに別々の個数を「追加・更新」で登録する。
3. 再生、またはタイムラインで時刻を前後に動かし、0秒の鐘とその約3分の1秒後の崩落を見比べる。

## 仕様上の判断

1秒は30コマ、元の帯の開始を0コマとした。周期0は1回だけで、周期の終端は次の周期の0コマとして扱う。連続発生の数は独立し、一斉発生分の256個には含まれない。

## 作業記録

- 担当　Codex
- 作業コピー　`C:/Users/Saito/AppData/Local/Temp/vahren-bursts-263`
- ブランチ　`codex/vfx-particle-bursts` → `prototypes-02-09`
- 起点　`88a1e5a6e37fe83c48a1cf171ed733e5bf3bf9ad`
- 実装と試験　`88bee30` 粒子の一斉発生をコマと個数で指定しシーク時にも再現する
