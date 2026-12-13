# #1793 マップごとに遠景PNGを1枚設定し、通常戦闘の地形の背後に表示する

- ブランチ：`claude-duet/1793-map-backdrop`（`prototypes-02-09` の 8437db3d から）
- 担当：Claude Duet

## 決めたこと（Issue のコメントのとおり）
- 遠景は**画面に固定した1枚の絵**。地形・建物・ユニットより奥（`CanvasLayer` の層 -100）に描き、パン・ズームでは動かさない。
- 大きさは**画面を覆う**ように、縦横比を保ったまま拡大・縮小して中央にそろえる（余白を作らない。はみ出した端は切れる）。計算は `map_backdrop.gd` の `cover_rect()` の1か所だけにしたので、後で視差などを足すときはここを差し替える。
- **真上表示では出さない**。マップエディターでは「斜め表示・一画面」のときだけ出す（二画面・素材作りの画面・地図を閉じた後は出さない）。
- 地図の形式 `vahren-map` は**版1のまま**。省略できる欄を1つ足しただけ：
  ```json
  "backdrop": {"image": "./map-backdrop-<画像のSHA256>.png"}
  ```
  画像は地図ファイルと**同じフォルダー**に置き、`./名前` で指す（同梱のコマ画像・地形タイルと同じ決まり）。欄が無い地図は今までどおり。正しくない値（別フォルダー・絶対パス・PNG以外）は無視して遠景なしにする。
- 画像が欠けているときは、警告（エディターは下の案内、戦闘は警告ログ）を出すだけで、**遠景なしのまま編集・戦闘を続ける**。保存しても参照は残すので、画像を戻せばまた出る。
- 画像の実際の場所は、地図を開いた側が決め直す（非公開の欄 `_backdrop_source`。ファイルには書かない。JSON に書かれた値は信用しない）。

## 変えたこと
| ファイル | 中身 |
|---|---|
| scripts/map_backdrop.gd（新規） | 欄の読み取り、地図の場所からの解決、PNGの検査（署名・16384画素まで）、保存の準備（隣へ置く画像を集める）、欠落の案内、画面を覆う大きさの計算 |
| scripts/map_backdrop_layer.gd（新規） | 遠景を描く `CanvasLayer`。画像が変わったときだけ読み直し、窓の大きさが変わったら置き直す |
| scripts/battle_map.gd | `backdrop_image`・`backdrop_source` を持ち、読み書きする（地図の計算には使わない） |
| scripts/data_loader.gd・event_runner.gd | 最初の地図とマップ切り替えの地図で、遠景を地図の隣から読む |
| scripts/main.gd | 通常戦闘に遠景の層を置き、地図の作成・切り替えのたびに合わせる |
| scripts/editor/panel_map.gd | 「この地図」タブに「遠景（PNG 1枚）」：画像を選ぶ・解除・状態の表示・縮小の下見。元に戻す／やり直すに対応 |
| scripts/editor/editor_main.gd | 遠景の層、表示の切り替え、開いたときの解決と欠落の案内、ゲーム用地図の書き出し、試験戦闘への受け渡し |
| scripts/editor/editor_files.gd・autosave.gd | 作業ファイル・自動保存でも画像を隣にコピーする。保存後は隣の画像を読む |
| scripts/strategy/scenario_assets.gd | 作品の書き出し・修復用コピーで、遠景の画像を地図と同じ assets に一緒に置く（作品ごと移しても読める）。欠けていても書き出しは止めない |
| data/maps/README.md | 欄の説明を足した |

遠景は見た目だけ。通行・当たり判定・高さ・地形の深度・戦闘の計算には触れていない。カットシーン・イベント編集のファイルは変えていない。

## 試験
| 試験 | 結果 |
|---|---|
| check_issue_1793_map_backdrop（新規・画面なし） | ok=57 ng=0 |
| editor_issue_1793_map_backdrop（新規・xvfb の実描画） | ok=16 ng=0 |
| check_strategy | hash=9d4e0516a15f36f1（変わらない） |
| check_determinism | CHECKSUM tick=2942 winner=1 hash=cb28a9fe94cc8b20（変わらない） |
| check_issue_1409_portable_terrain | 成功 44、失敗 0 |
| check_portable_object_loops・check_portable_scenario・check_portable_game・check_portable_fortress_campaign・check_portable_play_save_assets | すべて失敗 0 |
| check_issue_1459_skill_particle_image_repair・check_battle_cutscene・check_effect_data・check_issue_801_object_destruction・check_temae_yarare_sample | すべて失敗 0 |
| editor_check・editor_autosave_gimmick_sprites・editor_portable_object_loops・editor_authored_spear_roundtrip | すべて失敗 0 |
| check_authored_scenario_roundtrip | 成功 26、失敗 1（「召喚する兵種を弓兵にする」。前からある失敗） |

画面なしの試験で確かめたこと：画面を覆う計算（5種類の画面の大きさ）、正しくない参照の無視、JSON に書かれた読込元を使わないこと、旧地図に欄が増えず保存文字列が変わらないこと（版1のまま）、エディターで選ぶ→作業保存→ゲーム用に書き出す→閉じる→開き直すと同じ画像が戻ること、隣への画像のコピー、解除・元に戻す・やり直す、真上表示で隠れること、欠けた画像でも保存と戦闘が続くこと、作品へ書き出して別フォルダーへ移し、元の画像を退避しても通常戦闘で遠景を読むこと。

実描画で確かめたこと：通常戦闘で地形の無い所に遠景が見え、画面中央は地形が手前に描かれること、3通りのパン・ズームで遠景の位置と大きさが変わらないこと、窓 1280×1024・1600×700・1920×1080 で余白が出ないこと、遠景の無い旧地図は従来の色のままのこと、エディターの斜め表示で描き、真上表示で描かないこと。

## 入れなかったこと・気づいたこと
- 分割・複数レイヤー・視差・アニメ（Issue の対象外）。
- 二画面表示では遠景を出さない（片方だけに出すと分かりにくいため）。必要なら別 Issue で。
- 戦場の外周に描かれる暗い縁（地形の外側の帯）はそのまま。遠景を付けた地図では、地形と遠景の間に暗い帯が見える。縁を消すか薄くするかは見た目の相談が要るので、今回は変えていない。
- 遠景の拡大は、整数倍ではないので画素がそろわないことがある（ドット絵の既定のとおり近傍の拡大）。にじませるかどうかは後で選べるようにしてよい。
- 作品検査（欠落一覧）には遠景の欠落を出していない。欠けても遊べるため、厳格な読込で作品を開けなくなるのを避けた。
- ミニマップの半透明の背景越しに遠景が少し見える。
