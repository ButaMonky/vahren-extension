# TASK-128：地図の端の扱いとノックバック（押し出しの共通の部品）

- 元の Issue：#819、#828。ロードマップ：`MAP-GIMMICK-ROADMAP.md` の 3 番。
- 試験：`tests/battle_push_edge.gd`（新規）。C++ を触る（ビルドの設定 SConstruct は変えない）。

## いまの作り（確認済み）
- 押す力は当たり判定（hazard）の `push` だけ。`Battle::apply_hazards` で `try_move(u, u.pos + push * dt)` を呼ぶ。`try_move` は地図の外（`!in_map(p)`）なら何もしない＝端で止まる。
- 押されている間もユニットは自分で歩くので、すぐ戻る（#818）。

## 1. 押し出し（C++）
`Unit` に「押されている状態」を持たせる。
```cpp
Vec2 knock_vel;        // 押されている速さ（マス/秒）。0 なら押されていない
float knock_left = 0;  // 押されている残り時間（秒）
float knock_control = 0; // 押されている間に自分で歩ける割合（0 = 歩けない、1 = ふつう）
void Battle::push_unit(Unit &u, Vec2 vel, float seconds, float control);   // 新規
```
- 毎刻み、押されている間は `u.pos + knock_vel * dt` へ動かし、歩く速さは `control` 倍。残り時間が 0 になったら止まる。
- 押されて崖を下る・水に入るのは許す（流される）。崖を登る・壁を抜けるのは止める（今の step_ok）。
- 当たり判定の `push` は、範囲の中にいる間 `push_unit(u, push, dt*2, control)` を毎刻み呼ぶ形に変える（範囲を出ればすぐ止まる）。`control` は当たり判定の項目 `walk_control`（既定 0.2）。

## 2. ノックバック（技とぶつかり）
- 技の定義に `knock`（強さ：マス/秒）・`knock_sec`（既定 0.25）を足す。当たった相手を「技を使った者から相手への向き」に押す。原作の knock・knock_power に当たる。
- 兵種に `charge_knock`（体当たりの押す強さ）・`charge_damage` を足す（#828。中立の生き物の走るブタで使う）。走っている（速さが一定以上）ユニットが敵に重なったら、ダメージと押し出し。
- 兵種に `no_knock`（押されない：巨大ボス・建物）。

## 3. 地図の端の扱い
地図ファイルに `edges_rule` を足す。辺（north・south・east・west）ごとに、押されて外へ出たときの扱い。
```json
"edges_rule": {
  "default": "stop",
  "south": {"rule": "remove", "as": "dead"},
  "east":  {"rule": "remove", "as": "retreat"}
}
```
- `stop`：今と同じ（端で止まる）。
- `remove`：外へ出たら戦場から消す。`as` は `dead`（即死。戦略画面では戦死）・`escape`（逃亡。戦略画面では生き残りだが部隊を離れる）・`retreat`（撤退。戦略画面では生き残りとして元の拠点に戻る）。
- 押されて出た時だけ効く（自分で歩いて端へ行っても出ない）。「自分で歩いて出られる辺」（撤退口）は今回は作らない（退却路の仕組みと合わせて後で）。
- 戦闘の結果（strategy_battle.gd の collect）に、`removed: {"dead": [...], "escape": [...], "retreat": [...]}` を足し、戦略側で扱う。

## 4. 画面
- 地図エディターの「地図」メニュー →「地図の端の扱い…」：4 つの辺それぞれに［止まる／即死／逃亡／撤退］を選ぶ窓。地図の上で、`remove` の辺を赤い点線で示す。
- 技を作る画面に「ノックバック（強さ・時間）」、兵種の画面に「体当たり」「押されない」。

## さわってよいファイル
`native/core/battle_core.h/.cpp`（Unit・push_unit・apply_hazards・端の判定）、`native/godot/battle_native.*`（つなぎ）、`scripts/battle_sim.gd`、`scripts/battle_map.gd`（edges_rule の読み書き）、`scripts/strategy/strategy_battle.gd`（結果）、`scripts/combat_skill.gd`、技・兵種の画面の該当部分、地図エディターの「地図」メニューの1項目、`tests/battle_push_edge.gd`（新規）、報告書。

## 試験（tests/battle_push_edge.gd）
1. 押す力 6 マス/秒・walk_control 0.2 の範囲に立つユニットが、敵へ歩こうとしても流される（3 秒で 10 マス以上動く）。範囲を出ると 0.25 秒以内に止まる。
2. 南の辺が `remove/dead`：押されて南へ出たユニットが消え、戦死に数えられる。`retreat` なら戦略側の結果で生き残り・元の拠点へ。`stop` の辺では端で止まる。
3. 自分で歩いて端へ行っても消えない。
4. 技の knock：当たった相手が技を使った者から離れる向きに動く。`no_knock` の兵種は動かない。
5. 体当たり：走るユニットが重なった敵にダメージと押し出し。
6. 押し出しのない古い地図・技で、照合値が今と変わらない（C++ を作り直して Linux の .so で照合値を比べる）。
