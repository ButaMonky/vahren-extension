# 作業報告｜ISSUE-1422 壊れた音源の検査から入れ子の帯を修復する

- 作業担当 Codex。起点 `c5bf307db8f96b1d786c1b2578a964bf621288e4`、枝 `codex/1422-nested-audio-repair`。
- 仕様書 `docs/codex/tasks/ISSUE-1422-nested-audio-repair.md`、登録 `99ad2a77`。親 #1137、関連 #668・#1160、先行 #1227・#1420。
- 作業場所 `C:/Users/Saito/.codex/worktrees/event-editor-1137-audit/vahren-extension`。

## 確認結果

同じ壊れたWAVを使う同名の子帯が2本ある作品で、従来の作品検査は親の帯を2行指し、素材修復は0行だった。修正後は子帯ごとに1行を表示し、既存の「問題の場所へ」から対象の子帯を選んで差し替える。

| 項目 | 結果 |
|---|---|
| 通常の検査 | 子帯ごとに一行。親タイムラインの帯番号と0.35秒・0.70秒を保持。親が再生する範囲の外にも、配布を止める壊れた音源があれば個別に修復できる。 |
| 素材を選ぶ | 同名で同じファイルを使っていても選んだ子帯だけを直す。古い行と鍵のある行は書き換えず、元の音源を上書きしない。 |
| 配布と移設 | 元ファイルを外した移設先で、2本の子帯が同梱音源で再生状態になった。欠落時の従来案内を維持し、破損時は厳格読込を拒否。編集用読込から一括修復、再配布、厳格な再読込を確認。 |

## 変更したファイル

- `scenario_assets.gd` で通常の演出音源の中身を確認し、修復一覧と厳格読込へ反映。
- `cutscene_timeline_diagnostics.gd` で音源の問題に子帯への経路を渡す。
- `scenario_project_inspector.gd` で素材検査と時刻診断を同じ帯の行にまとめる。
- `prototypes/09_strategy/tests/editor_issue_1422_nested_audio_repair.gd` と本報告書を追加。操作画面、保存形式、台詞音声の修復経路は従来どおり。

## 試験とレビュー

Windows Godot 4.7.2、隔離プロフィール、画面なし・Dummy音声。

```powershell
Godot_v4.7.2-stable_win64_console.exe --headless --audio-driver Dummy --path prototypes/09_strategy --script res://tests/editor_issue_1422_nested_audio_repair.gd
python tools/check_scope.py --spec docs/codex/tasks/ISSUE-1422-nested-audio-repair.md --base 99ad2a77
```

- 専用試験29項目成功、失敗0、標準エラーなし。構文検査成功。
- 関連確認311項目合格。このうち23項目は、旧式の検査窓を探す既存の時間診断試験を一時コピーし、現行の検査パネルを参照させて実施した。旧式の試験ファイルは変更していない。画像破損の既存試験には既知のPNGデコーダー診断が出た。
- 範囲OK 5・NG 0、独立再レビューで取り込み阻害なし。GitHub検査はPRに記録。

## 手で確かめる方法

1. 演出に埋め込んだ場面の別々の音の帯へ試験用WAVを割り当て、同じ場所のWAVを壊す。
2. 作品の検査で子帯の行を選び、「問題の場所へ」から正常な音声に差し替える。
3. もう一方を修復して再検査し、配布先で場面を再生する。

## 残作業

修復後の再生状態を無音環境で確認した。実聴と物理マウスは未確認。既存の取り込み済み本体音源の扱い、台詞の声や戦場内部の音源は今回の対象外。#1137 と #668 の包括受入は継続。
