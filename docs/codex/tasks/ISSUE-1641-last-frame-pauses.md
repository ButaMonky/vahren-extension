# ISSUE-1641 最後のフレームのメニューで再生を止める

範囲承認: #1641 comment-7882752312 / #228 comment-7882752647。
既存の先頭メニューと同じpauseを、上部［編集］→［移動］→［最後のフレームに移動］だけで使う。最後の表示コマの計算、Endキーの場面境界、普通の停止は不変。作品、選択、履歴、再生以外の操作、現用を変更しない。
既存の独立Windowsメニュー試験で二幅の停止中と再生中、先頭・End・普通停止、履歴不変を対照比較する。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/tests/editor_issue_1641_main_menu.gd
```
