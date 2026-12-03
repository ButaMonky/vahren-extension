# #506（前半）戦略地図エディターの上書き保存

- 担当：Claude
- 起点：0dcf16b
- ブランチ：claude/strategy-save-menu

## 変えたこと
- 上の帯に「保存」を足した（「開く…」の右）。今のファイルに上書きする。保存先がない・同梱の見本（res://）・欠落素材の修復中は、従来の「名前を付けて保存」の窓を出す。
- Ctrl+S で上書き保存、Ctrl+Shift+S で名前を付けて保存。
- 2段目の右端に、今のファイル名と「＊未保存」の印を出す（0.4秒ごとに確かめる）。

## 後半（未着手）
メニューバー化は、戦略エディターのボタンの文言を押す既存試験が52本あるため、試験側の共通の押し方を先に決めてから別のPRで行う。

## ついでに直したこと
- tests/editor_blank_project_campaign.gd：#502 で技の追加が「技を追加 ▾」の小窓に移ったため、起点で 18/1 で失敗していた。小窓を開いてから「槍突きを追加」を押す1行を足し、62/0。

## 試験（Linux）
- editor_strategy_quick_save 6/0（新規）
- editor_strategy_map_history 19/0（画面あり 20/0）、check_strategy_person_editor 18/0、editor_strategy_person_duplicate 23/0、editor_blank_project_campaign 62/0

## 未確認
- Windows 実機での Ctrl+S（ほかの窓が前にあるときは、その窓の操作が優先される）。
