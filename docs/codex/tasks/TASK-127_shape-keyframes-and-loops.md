# TASK-127：形のキーフレーム（形を描いてつなぐ）と、仕掛けの3つの分け方・ループ

- 元の Issue：#801。ロードマップ：`MAP-GIMMICK-ROADMAP.md` の 2 番。前提：TASK-126（開始条件で天気を読む）。
- 試験：`tests/gimmick_shape_keys.gd`（新規）。

## 作者の決定
- 高さ・地形は「形を何枚か描いてつなぐ」。干潮の形・満潮の形を描き、時間の帯に並べると、その間がなめらかに変わる。
- 仕掛けは「繰り返す（ループ）」と「きっかけで一回」に分ける（天気への反応は TASK-126）。

## 1. 台本のデータ（version 2）
```json
{
  "format": "vahren-gimmick",
  "version": 2,
  "name": "潮の満ち引き",
  "kind": "loop",
  "loop": {"length_sec": 40.0, "offset_sec": 0.0},
  "start": {"type": "battle_start"},
  "tracks": [
    {
      "type": "shape",
      "name": "海岸線",
      "area": [[0, 40], [95, 63]],
      "shapes": [
        {"id": "low",  "name": "干潮", "cells": [[10, 50, 6, "sand"], [11, 50, 6, "sand"]]},
        {"id": "high", "name": "満潮", "cells": [[10, 50, 2, "water"], [11, 50, 2, "water"]]}
      ],
      "keys": [[0.0, "low", "inout"], [15.0, "low", "inout"], [20.0, "high", "inout"], [35.0, "high", "inout"], [40.0, "low"]]
    }
  ]
}
```
- `kind`：`"loop"`（繰り返す）か `"once"`（きっかけで一回）。
- `loop.length_sec`：1 周の長さ。最後のキーの時刻は length_sec と同じにする（同じ形に戻ると継ぎ目なくつながる）。`offset_sec` は戦闘開始時に何秒目から始めるか。
- `start`：`{"type": "battle_start"}`、`{"type": "time", "t": 30}`、`{"type": "condition", "lua": "...", "weather": "rain", "min_strength": 0.5, "area": "", "object": "", "delay_sec": 0}`。ループは `battle_start` か `time` だけ。
- `shape` トラック：
  - `shapes`：形の一覧。`cells` は `[x, y, 高さ, 地形（空文字なら変えない）]`。範囲の外のマスは持たない。形に入っていないマスは、地図のもとの高さ・地形のまま。
  - `keys`：`[秒, 形の id, 次のキーまでの変わり方]`。変わり方は今の EASES（linear・in・out・inout・step）。
  - 間の高さは「前の形の高さ」と「次の形の高さ」を変わり方の割合でつなぐ（小数は四捨五入して整数の高さ）。地形は割合が 0.5 を超えた時に次の形の地形に替える。
  - 歩けるか・水かは、毎刻みに変わったマスだけ C++ に知らせる（今の地形変化の通知 `_slides` と同じ通り道）。

### 古い形式の読み替え（version 1 → 2）
- `start.type == "time"` で lua が無い → `kind: "once"`、`start: {"type":"time","t":...}`。
- `trigger` に lua がある → `kind: "once"`、`start: {"type":"condition","lua":...}`。
- `terrain`（変化後の形を描く）トラック → `shape` トラック。最初の形＝描く前の地図（`id: "before"`）、次の形＝描いた後（`id: "after"`）。キーは `[t0, "before", ease]` と `[t0 + duration + 一番遅いマスの遅れ, "after"]`。マスごとの遅れは `shape` の任意の項目 `delays: {"x,y": 秒}` に入れる（今の土砂崩れの見え方を保つ）。
- `rain`・`screen` トラックは**天気の look** に任せる（TASK-126）。古い台本に残っているものは今まで通り再生する（見た目だけ）。
- `flood` トラックは残す（TASK-129 の「流れ」と組み合わせる）。

## 2. ランナー（計算）
`scripts/gimmick_runner.gd`：
- `kind == "loop"`：戦闘開始（または time）から、`(tick - start) mod length` の位置で形を計算する。何周でも続く。
- `kind == "once"`：今まで通り。
- 形の計算は `scripts/gimmick_shape.gd`（新規）に分ける：
```gdscript
static func cells_at(track: Dictionary, sec: float, base_map) -> Dictionary  # 「x,y」→ [高さ, 地形]
static func changed_cells(prev: Dictionary, now: Dictionary) -> Array[Vector2i]
```
- 沈んだマス（水になったマス）に立っているユニット：歩けないマスになったら、近くの歩けるマスへ押し出す（TASK-128 の押し出しを使う。それまでは今の地形変化と同じ扱い）。

## 3. 形を描く画面（TASK-130 で並べ替えるが、描く仕組みはここで作る）
- `shape` トラックを選ぶと、右に「形」の一覧（干潮・満潮…）。各行に［描く］［写す］［消す］と名前。
- ［描く］を押すと地図がその形になり、上に「形『満潮』を描いています：地形・高さの道具で描いてください　［決定］［やめる］」の帯（今の begin_recording の帯を使う）。決定で、範囲の中の地図との差を `cells` に保存して、地図を元に戻す。
- 形の一覧の上に［＋ 今の地図から形を作る］。
- タイムラインの帯には、キーの位置に形の名前の札を出す（「干潮」「満潮」）。キーをドラッグで動かす、キーを右クリックで形を替える。
- ループの台本では、帯の右端に 1 周の長さの線を出し、ドラッグで長さを変える。

## さわってよいファイル
`scripts/gimmick_runner.gd`、`scripts/gimmick_shape.gd`（新規）、`scripts/editor/gimmick_schema.gd`、`scripts/editor/tool_gimmick.gd`（形の描き方の部分）、`scripts/editor/timeline_view.gd`（札とループの長さ）、`scripts/data_loader.gd`（読み替え）、`tests/gimmick_shape_keys.gd`（新規）、報告書。

## 試験（tests/gimmick_shape_keys.gd）
1. 2 つの形（高さ 6 と 2）を 0 秒・10 秒に置き、5 秒で高さ 4、変わり方 step なら 9.9 秒まで 6。
2. 地形は割合 0.5 を超えた刻みで替わる。歩けるかの通知が、変わったマスだけ C++ に届く。
3. ループ（length 40）：45 秒目は 5 秒目と同じ形。何周しても同じ。offset 10 なら 0 秒目が 10 秒目の形。
4. 満潮で水になったマスにいたユニットが、歩けるマスへ出される（TASK-128 の前は今と同じ扱い）。
5. 古い嵐の谷の台本（terrain トラック）が shape に読み替わり、土砂崩れのマスと遅れが今と同じ結果になる（各マスの高さを 26〜32 秒で比べる）。
6. 画面：形を2枚描いて保存 → 開き直し → 同じ形とキー。描いている間の［やめる］で地図が元に戻る。
