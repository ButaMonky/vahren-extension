# 作業報告｜ISSUE-801 物の破壊条件の下見と試験戦闘を照合

- 作業担当 Codex。起点 `16c54016c2441db97dc2df66c1f4269d3132ee8c`、枝 `codex/801-object-destruction-preview-acceptance`。
- 仕様書 `docs/codex/tasks/ISSUE-801-object-destruction-preview.md`、登録 `c36c17a1`。関連 #801、#1160、先行 #1417・#1418。
- 作業場所 `C:/Users/Saito/.codex/worktrees/event-editor-1137-audit/vahren-extension`。

## 結果

同じ地図に、物の破壊を待つ台本と、時刻で始まる台本を置いて比較した。

| 操作 | 確認結果 |
|---|---|
| 個別下見 | 物が壊れていなくても選んだ台本を再生し、その台本の段差だけが出る。 |
| 全体下見 | 条件付き台本は名前とともに待機表示され、時刻指定の段差だけが出る。巻き戻すと段差が戻る。 |
| 試験戦闘 | 下見中に「試験戦闘」を選ぶと、下見前の地図の内容と台本が試験戦闘のシーンに届く。別の物の破壊では待機し、選んだ物の破壊を読んだ6刻み後に一度だけ発動する。 |
| 作業保存 | 試戦・下見の破壊や段差を編集元に混ぜず、作業ファイルの再読込後も元の地形と開始条件を保持する。 |

## 変更したファイル

- `prototypes/09_strategy/tests/check_issue_801_object_destruction_preview.gd` に専用試験を追加。
- 本報告書を追加。正式仕様は別コミットで登録。製品コード・既存試験・公開関数に差分なし。

## 試験とレビュー

Windows Godot 4.7.2。試験専用プロフィールで画面なし・Dummy音声を使用。作者画面の操作から試戦用に実際に作られた一時地図と起動引数を取得し、表示を開かない別のGodotで通常の試戦シーンを動かした。

```powershell
Godot_v4.7.2-stable_win64_console.exe --headless --audio-driver Dummy --path prototypes/09_strategy --script res://tests/check_issue_801_object_destruction_preview.gd
python tools/check_scope.py --spec docs/codex/tasks/ISSUE-801-object-destruction-preview.md --base c36c17a1
```

- 構文検査成功、専用試験23件成功、失敗0を2回。範囲OK 2、NG 0。独立レビューで対象の配置が実際に存在することも確認するよう修正。GitHub検査結果はPRに記録。
- 既存試験は変更なし。

## 手で確かめる方法

1. 名前付きの耐久物と、段差を作る台本を同じ地図に置き、その物の破壊を開始条件にする。
2. 個別下見で台本を再生し、「戦闘全体の下見」に切り替えて待機表示を確認する。
3. 「試験戦闘」で対象を破壊し、段差が出たあと作業地図を開き直して元の地形を確かめる。

## 残作業と判断

画面の切替と待機表示の文言、地形と条件の状態までを確認した。描画の見え方と実マウスは未確認。#801 の条件を見つけやすくする導線は継続。通常ゲームからのF5再開は #1418 で確認済み。
