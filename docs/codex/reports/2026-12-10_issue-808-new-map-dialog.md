# #808 新しい地図の窓が大きさしか聞かない

## 決めたこと（おすすめで進めた）
- 新しい地図の窓に **地図の名前・最初の地形（草地・土の道・砂浜・岩場・雪原・林・水）・最初の高さ** を足した。
- 説明は選んだ内容に合わせて変わる（「全部『土の道・高さ70』の地図を作ります」）。選んだ地形に「自動の物」（草地の木など）が決まっているときは、**最初から少し生えること**と、物モードで消したり固定したりできることを書くようにした（説明と結果がちがう問題）。
- 追加の点検（コメント）：名前を付けずに作った地図は、**保存したファイル名を地図の名前（タブの名前）にする**。

まだ入れていないもの：世界（素材の世界）とひな形（平原・海岸・川・山・城の土台）。ひな形はどんな地形・高さで作るかを決める必要があり、世界は素材ライブラリの切り替えと関わるので、別の Issue で相談する。「自動の物を生やさない」の切り替えは地図ファイルの形式に項目を足す必要があるので、今回は説明で知らせるだけにした。

## 変えたファイル
- `scripts/battle_map.gd`：`blank_dict()` に名前・地形・高さ
- `scripts/editor/editor_main.gd`：`new_tab()`・新しい地図の窓・保存時の名前
- `tests/editor_new_map_dialog.gd`：新しい試験

## 試験
editor_new_map_dialog 6/0、editor_map_tabs 86/0、editor_menu_merge 175/0、editor_empty_workspace 42/0、editor_blank_project_campaign 62/0、editor_recovery_list_ux 18/0、editor_split_view 51/0、editor_symmetry 78/0、editor_modes 172/0 ほか。
editor_bridge_from_empty 17/9 と audit_gimmick_sprite_portability 0/1 は今日の作業より前の本線（a2faa26）でも落ちる。
