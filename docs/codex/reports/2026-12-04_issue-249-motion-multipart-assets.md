# #249 画像パーツの複数追加・支点合わせ

- 作業者 Codex
- 作業日 2026-12-04
- 元のブランチ `prototypes-02-09`
- 作業枝 `codex/motion-multipart-assets`
- 作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-motion-multipart-assets-249-dec04`
- 開始時のコミット `a7ac9f02c9b007b60d9f16da5ff422628eb6ec7d`
- [Issue #249 と作業範囲](https://github.com/ButaMonky/vahren-extension/issues/249#issuecomment-7387019441)

## 1. まとめ

骨を選んで腕と手の PNG をまとめて取り込み、画像の上で支点を合わせられる。クリックとドラッグで指定した座標は数値欄に反映され、0.01 px 単位で調整できる。異なる寸法の PNG へ差し替えても、骨の親子・武器の発射点・表情画像・メッシュの UV が維持される。画像と作品を移設し、通常戦闘で手前と奥の別画像、骨の発射位置を確認した。

## 2. 仕様の項目ごとの結果

| 項目 | 結果 | 確認した内容 |
|---|---|---|
| 同じ骨へ一括追加 | できた | 骨ツリーと画像一覧に入口がある。取り込んだ画像は一括選択になり、Undo 1 回で消える。 |
| 支点と差し替え | できた | 画像のクリック・ドラッグ・数値を連動させた。キャンセルで履歴を追加せず、適用を Undo すると画像と支点を一緒に戻す。 |
| 骨と別画像を維持 | できた | 12 × 16 px から 128 × 96 px に差し替えた。三段の骨の親子、描く順、奥向き・表情・口の PNG と支点を維持した。 |
| メッシュの位置 | できた | 同じ頂点 UV・三角形を新しい寸法と支点で使う。制作画面と通常戦闘の画素で確認した。 |
| 保存と移設 | できた | PNG を相対パスで同梱し、移したフォルダから読み直した。同梱元 PNG がないと保存エラーを表示し、直前の JSON を保った。 |
| 通常戦闘 | できた | 移設作品の手前と奥をそれぞれ描き、実際に発射した弾の光を元と同じ骨の座標で確認した。 |

## 3. 変更ファイル

| ファイル | 内容 |
|---|---|
| `prototypes/09_strategy/scripts/editor/motion_maker.gd` | PNG の複数選択、同じ骨への追加、画像一覧の更新、支点と差し替えの確定処理 |
| `prototypes/09_strategy/scripts/editor/motion_rig_canvas.gd` | PNG の拡大表示、支点の描画、画素座標のクリックとドラッグ |
| `prototypes/09_strategy/scripts/motion_rig.gd` | 任意の向き別支点の検査と合成。他の画像用の既存の支点も維持 |
| `prototypes/09_strategy/tests/editor_motion_multipart_assets.gd` | 画面操作、保存、メッシュ、通常戦闘の受入 |

## 4. データと関数

`MotionRig.part_image_slot(part, facing)` は、その向きで描く基本 PNG のスロットを返す。奥の PNG がなければ手前を使う。新しい `pivot_near` と `pivot_far` は向きごとの任意の画素座標 `[x, y]`。省略されている作品と、表情・口の画像は従来の `pivot` を使う。呼び出し側から見ると、従来どおり `MotionRig.sample` に渡した向きの `part.pivot` に描画用の支点が入る。

## 5. 試験

Godot 4.7.2、Windows、OpenGL 3、1920 × 1080。個別の APPDATA と LOCALAPPDATA で試験し、OS のポインターは操作していない。試験は一時の PNG と戦闘地図を生成した。旧コードの画面なし試験では、新しい支点の反映と非有限座標の拒否の 2 項目が失敗した。

~~~powershell
./tools/run_tests.ps1 -Tests @('editor_motion_multipart_assets','editor_motion_part_layers','editor_motion_mesh_topology','editor_motion_clip_reuse','editor_projectile_muzzle')
~~~

| 試験 | 結果 |
|---|---|
| `editor_motion_multipart_assets` | 成功 34、失敗 0 |
| `editor_motion_part_layers` | 成功 28、失敗 0 |
| `editor_motion_mesh_topology` | 成功 44、失敗 0 |
| `editor_motion_clip_reuse` | 成功 41、失敗 0 |
| `editor_projectile_muzzle` | 成功 25、失敗 0 |

範囲検査は Issue の許可ファイルを使い、基点 `a7ac9f02` と比較した。

~~~text
結果：OK 5 件、NG 0 件
~~~

## 6. 画面の確認手順

1. 「ボーン・動き」の「組み立て」で、画像を付ける骨を選ぶ。
2. 「骨と絵」の「＋ PNG」か「画像の前後」の「＋ PNG を追加…」から、同じ骨に付ける PNG を複数選ぶ。
3. 画像の一つを選び、「画像を見ながら支点を合わせる…」を開く。画像または X・Y 欄で支点を指定して適用する。
4. 同じ画像の「手前の PNG…」で大きさが違う PNG を選び、肘を重ねたい位置に十字を合わせる。手前向き・奥向きと表情を切り替えて比べる。
5. 「名前を付けて保存…」で新しいフォルダへ保存し、画像と JSON を一緒に移して開く。

## 7. 判断と残り

- 複数追加で読めない PNG があれば一括追加を取り消し、問題のファイル名を表示する。初回追加は各画像の中心、差し替えは元画像の支点の比率を初期値にした。
- 演出で口の PNG が外部で失われた場合の復旧は #234 の範囲。現行の口画像の代替表示は共通支点を使うため、代替先に新しい向き別支点がある場合も共通支点で描く。今回の保存経路は同梱できない画像を通知して止まる。
- この実装は GDScript の変更で、ネイティブと戦闘地図形式の変更はない。

## 8. コミット

- `Add multi-PNG rig imports and per-facing anchors`
