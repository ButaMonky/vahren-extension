# #519 装備の画面の使いやすさ

- 担当：Claude
- 起点：1acb5f7
- ブランチ：claude/equipment-editor-ux

## 変えたこと
- 新しい装備は名前から作る（#496 の効果の画面と同じ流れ）。IDの欄は任意で、空なら自動で決める（英字の名前は小文字と下線、日本語などは枠の名前＋空き番号：weapon_1・armor_1・trinket_1）。IDの欄の見本に自動のIDを出す。
- 左の一覧を広げ、「［武器］見張りの長弓」のように枠と名前で出す。IDはツールチップ。枠ごと（武器→防具→装飾品）にまとめ、その中は名前順。
- 「選んだ装備を消す」の大きなボタンを、一覧の下の小さな「削除…」にし、消す前に確認を出す。人材が使っている装備は従来どおり消さずに知らせる。
- 窓を 1100×720 に広げ、耐性の表が見える範囲を増やした。

保存の形（equipment_defs・persons[].equipment）は変えていない。「人材の初期装備」をデータベース窓の人材のタブへ移すのは #508 で扱う。

## 変えたファイル
- prototypes/09_strategy/scripts/strategy/scenario_equipment_editor.gd
- prototypes/09_strategy/tests/editor_equipment_ux.gd（新規）

## 試験（Linux）
- editor_equipment_ux 13/0（新規）
- editor_scenario_equipment 23/0（画面あり 24/0、画像で確認）

## 未確認
- Windows 実機での見た目。
