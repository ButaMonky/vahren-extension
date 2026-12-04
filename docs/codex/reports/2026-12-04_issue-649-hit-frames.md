# #649 技の判定を1コマずつ調べる

戦略地図の「データ」から「技を作る…」を開き、槍・追尾弾・範囲技・設置技のいずれかを選ぶ。「判定を重ねる」で始点と判定の輪を表示する。「前のコマ」「次のコマ」で発動前後を往復できる。黄色はそのコマに判定があることを表す。槍は区間中に一度だけ命中する。

![二連の追尾弾の2発目が命中する10コマ目。左に技一覧、中央に発射点・爆風の範囲とコマ送り、右に速さ・距離・半径の設定](images/2026-12-04_issue-649-hit-frames.png)

## 確認した戦闘の刻み

静止した敵に対し、同じ技定義を既存の `BattleNative` に登録し、発動開始を0コマとして敵の体力と飛行中の弾の座標を取得した。下見を進めて戻し、表示切替前後のシナリオ文書と変更通知も照合した。

| 設定 | 実戦と照合した結果 |
|---|---|
| 槍・0.21〜0.22秒 | 6コマ目は溜め。動作の指定が0.22秒でも7コマ目に当たり、8コマ目に終了 |
| 槍・0.25〜0.40秒 | 判定区間は8〜12コマ。静止した敵の体力が減るのは初回の8コマ目 |
| 追尾弾・射程3、速さ12、0.10秒間隔で2発 | 到達は7、10コマ目。先発の着弾時も後発の位置を表示し、次のコマに爆風が残らない |
| 追尾弾・射程2.35、速さ6 | 戦闘と同じ単精度で各コマを積算し11コマ目に到達。飛距離が足りない例では全コマ非命中 |
| 範囲技・溜め0.21秒、間隔0.20秒 | 7、13コマ目に判定 |
| 設置技・持続0.51秒、間隔0.21秒 | 0、7、13コマ目に判定 |

追尾弾の下見は (4.5, 5.5) から右へ発射し、最大射程に半径0.35マスの静止した敵を置いた例。実戦では敵の移動、当たり半径、初期座標で飛行経路と到達時刻が変わる。

## 試験

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| 専用試験、ヘッドレス | 49 | 0 |
| 同じ制作メニュー、Windows OpenGL互換・1920×1080、PNG出力込み | 50 | 0 |
| 既存の槍・踏み込み・追尾弾・爆風・連射・着弾後の技・範囲技・設置技の8本 | 146 | 0 |
| 変更範囲検査 | 5 | 0 |

修正前の専用試験では短い槍の境界と4種の操作欄で6件失敗。追尾弾の境界例を追加した段階でも、実戦11コマ目に対して下見が10コマ目と出て失敗を再現した。既存の槍試験は0.26秒から0.27秒へ移し、実戦の最初の判定である8コマ目を検査する。

```powershell
& $godot --headless --path prototypes/09_strategy --script res://tests/check_skill_hit_frames.gd
& $godot --windowed --resolution 1920x1080 --rendering-method gl_compatibility --path prototypes/09_strategy --script res://tests/check_skill_hit_frames.gd
```

描画時に `VAHREN_SKILL_HIT_FRAMES_CAPTURE` でPNGの絶対保存先を指定する。検査では制作メニュー、技一覧、チェックボタンと前後ボタンの信号を使った。

## 作業記録

- 起点 `prototypes-02-09` の `eb0f7955c6db5d56ffde54b6b0e5f5d32ad1b1dd`。担当 Codex、作業枝 `codex/skill-hit-frames`。
- 作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-dec04-skill-hit-frames`。[対象 Issue #649](https://github.com/ButaMonky/vahren-extension/issues/649)
- 実装 `e8b643d` 槍と追尾弾の戦闘コマに合わせて技の判定範囲を下見する。

```scope
allow: prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd
allow: prototypes/09_strategy/tests/check_skill_hit_frames.gd
allow: prototypes/09_strategy/tests/check_combat_skill_editor.gd
```
