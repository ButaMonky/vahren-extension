# TASK-131：技で戦闘の地図を切り替える（ホワイトアウト）

- 元の Issue：#824。ロードマップ：`MAP-GIMMICK-ROADMAP.md` の 6 番。
- 試験：`tests/battle_skill_map_switch.gd`（新規）。

## 作者の要望（2026-12-04）
戦闘中、ボスが技を使うと画面が白くホワイトアウトしてステージが変わる（例：神の城へ移る）。

## いまの作り（確認済み）
- 地図の切り替えは `event_runner.gd` の `switch_map`（mode keep／arrive、effect white、delay）。見本 `data/stage_god.json`。
- きっかけは `time` と `squad_hp_below` だけ。作者の画面（戦略地図の拠点）は「開始から何秒・切替先」だけ。

## 作るもの
### 1. 技の効果「地図を切り替える」
```json
{"type": "switch_map", "map": "maps/god_castle.json", "mode": "keep", "effect": {"kind": "white", "in_sec": 0.6, "hold_sec": 0.8, "out_sec": 1.0}, "once": true}
```
- 技を使った瞬間に切り替えを予約する。白くなりきった時（in_sec の後）に地図を替え、hold_sec の間は計算を止め、out_sec で戻る。
- `once: true` なら、その戦闘で同じ技による切り替えは1回だけ（2 回目からは効果なし）。
- `mode`：keep（位置そのまま）／arrive（切替先の到着区域へ並べ直す）。
- `effect.kind`：white（ホワイトアウト）／black（暗転）／none。

### 2. きっかけを増やす（event_runner.gd）
- `{"type": "skill_used", "person": "人材ID", "skill": "技ID"}`（person か skill のどちらかだけでもよい）
- `{"type": "unit_dead", "person": "人材ID"}`
- `{"type": "area_entered", "area": "区域名", "team": 0}`
- 既存の time・squad_hp_below はそのまま。

### 3. Lua
技の Lua に `switch_map(path, mode, effect_kind)` を足す（条件つきで切り替え。once は効果と同じ扱い）。

### 4. 画面
- 技を作る画面に「地図を切り替える」：切替先の地図［選ぶ…］、位置［そのまま／到着区域へ］、演出［ホワイトアウト／暗転／なし］と 3 つの秒数、□ 1 回だけ。
- 戦略地図の拠点の「戦闘中に地図を切り替える」に、きっかけの種類（時刻・部隊の体力・技・人材が倒れた・区域）と演出を足す。

## さわってよいファイル
`scripts/event_runner.gd`、`scripts/battle_sim.gd`（技からの予約・計算を止める）、`scripts/combat_skill.gd`、`scripts/skill_cast_lua.gd`、戦闘画面の演出（白くする所）、技を作る画面の該当部分、`scripts/strategy/strategy_map_editor.gd` の `_battle_switch_settings`、`scripts/strategy/strategy_battle.gd`、`tests/battle_skill_map_switch.gd`（新規）、報告書。

## 試験（tests/battle_skill_map_switch.gd）
1. ボスが効果 switch_map の技を使う → in_sec 後に地図が god_castle に替わる。部隊は残る（keep なら位置そのまま、arrive なら到着区域）。
2. hold_sec の間は刻みが進んでもユニットが動かない。
3. once：同じ技をもう一度使っても切り替わらない。
4. きっかけ skill_used・unit_dead・area_entered で切り替わる。
5. 画面：技の画面で設定 → 保存 → 開き直しで同じ。戦略地図の拠点のきっかけを「技」にすると、戦闘の設定に skill_used が入る。
6. 古い stage_god.json（squad_hp_below）が今まで通り動く。
