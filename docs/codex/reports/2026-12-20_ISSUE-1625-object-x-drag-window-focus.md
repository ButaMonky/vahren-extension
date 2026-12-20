# #1625 図形X横棒の埋込み窓離脱

[#1625範囲](https://github.com/ButaMonky/vahren-extension/issues/1625#issuecomment-7884169299)／[#228管理](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7884169690)。基点 `94d15f18385dd1e6748c50058996639f28db76ca`、専用と実装 `5218d9df73d50554e4845cfc0b09ff22a4ba3db6`。色案 #2336 は含めない。

Windows Godot 4.7.2、AMD OpenGL、隔離デスクトップと合成入力。所有Windowのfocus_exited、埋込み子のfocus_entered、子に届くボタン解放、子のEsc Cancelを各1回確認。旧は復帰後も保持され、ボタンなし移動で表示値が200→330、履歴0。候補は復帰で保持が解け、200を維持して履歴1、Undo/Redoで往復。差分0の押下で子へ移った場合のみ終了する確認を含め、同じ専用の旧は意図した2失敗・Exit1、候補は0失敗・Exit0。候補の起動時には既知GLES警告3件、試験中のエラーなし。

通常ドラッグの解放・履歴1・Undo/Redo、同Windowでの焦点移動、別owner/旧操作IDで新しいドラッグが終わらないこと、復帰後の旧解放で追加履歴なし、直接入力Esc、別軸を確認。既存 `editor_cutscene_property_panel.gd` は同じ方法で旧・候補とも44成功・同じ15不一致（X基準値・Xホイール等の既存項目）、判定を変えず新規不一致0。別OS窓、物理マウス、現用版は未確認／未変更。
