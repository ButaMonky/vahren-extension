# 作業報告 #1178 子の編集で影響する親の案内
## 1. まとめ
Claude の旧PR #1567（3f345956）から案内と試験を引き継いだ。
参照の追加・差し替えで上限を超える親を作品順に示す。選択画面は維持する。
参照元を逆引きし、案内用には下見を作らず反復処理で深さと本数を計測する。
## 2. 仕様の結果
4階層・512本までの通常の共有を維持。5階層、513本以上の診断を分離し、重複する表示名にはIDを付けた。通常の帯の追加は受け付け、親への影響を既存の欄に示す。
## 3. 変更ファイル
prototypes/09_strategy の下の以下4件と仕様書・報告書。
- scripts/strategy/cutscene_composition.gd
- scripts/strategy/cutscene_editor.gd
- tests/check_issue_1178_nested_limits.gd
- tests/editor_issue_1178_child_limit_notice.gd
## 4. 公開関数
cutscene_composition.gd の ancestor_limit_notice(project, origin) は、上限超過の親の案内文を返す。問題なしは空文字列。
## 5. 実行した試験と結果
Windows Godot 4.7.2、別デスクトップの描画と非表示、Dummy音声。修正前は計算10件・画面3件が失敗。修正後は計算17件・画面12件成功。関連の check_issue_1175_cycle_route 14、check_cutscene_composition_refs 11、check_cutscene_compositions 23、editor_cutscene_compositions 32成功。計109件。
独立レビューで段階修復を拒否する問題を発見。524→514で再現、修正後は逆方向と計測打ち切りの例も確認。修正に応じ専用試験を再実行。
## 6. 手で確かめる方法
AからB、C、D、Eの順に参照し、別の親もBを使う。EからFを追加すると両方の親が5階層になると分かる。差し替えでは上限内の候補を同じ窓で選び直し、取り消しとやり直しを試す。
## 7. 残り
試験は選択欄と確定ボタンの信号を使用。物理マウスと多数の親を同時表示した際の視認性・応答時間は未確認。
## 8. 判断
計測量が65536本を超える場合は下限を明示する。既に計測を打ち切った草稿は下限の単純比較で修復を拒否しない。再生の上限は従来どおり。
## 9. 気づき
参照先選択の同名候補自体の区別は #1182 に分離。
## 10. コミット
codex/1178-nested-limits、起点ae98e2b4、db464e0f 範囲登録、e5ffb75f 製品と試験、本報告。
