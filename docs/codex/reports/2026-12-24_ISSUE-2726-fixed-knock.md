# #2726 城門への吹き飛ばしで当たり判定だけが移動し、地図の門とずれる

## 原因
原作式の技の吹き飛ばし（`native/core/battle_classic.cpp` の `knock` と `Battle::advance_classic_knocks`）は、動かない物（城門・家などの fixed）も
ふつうの兵と同じく予約して動かしていた。描画と地図の門は固定の座標を使うため、C++ の当たり判定だけが動いてずれた。

## 直し方
- `knock`：相手が動かない物なら吹き飛ばしの予約をしない（乱数も引かない）。当たり・体力の減り・発光・後続の部品は今までどおり。
- `advance_classic_knocks`：動かない物に予約が残っていても動かさずに消す（古い途中保存のため）。
- 原作も壁は通常の兵の吹き飛ばしの予約を通らない（Issue の調査より）。保存形式は変えていない。
- 同梱の `bin/libbattle.linux.x86_64.so` と `bin/libbattle.windows.x86_64.dll` を組み直した（Linux、mingw-w64）。

## 試験
- 新しい C++ 試験 `native/core_tests/issue_2726_fixed_knock_test.cpp` 7/7（修正前は2件失敗）：ふつうの兵は吹き飛ぶ（対照）、動かない物は当たって
  体力が同じだけ減るが動かない（押す・引き寄せる）、吹き飛ばしの無い弾と同じ体力。
- `core_tests/run_all.sh`：成功 33・失敗 1（classic_battle_test の「召喚：check があれば…」は変更前からの既知の失敗）。
- Godot（Linux、組み直した .so）：check_issue_1892_classic_knock 21/0、check_issue_2017_visual_parts 19/0、check_durable_map_switch 37/0、
  check_checkpoint_objects 16/0、check_issue_801_object_destruction 31/0、check_classic_afterhit 16/0、check_classic_numeric_units 成功。

## 残り
- Windows の実画面、実際の城の地図で自然に吹き飛ばしの技を使う場面は確かめていない。
- 突撃（charge）・押し出し（slide）など、吹き飛ばし以外で動かない物が動く道は今回見ていない（Issue の範囲外）。
