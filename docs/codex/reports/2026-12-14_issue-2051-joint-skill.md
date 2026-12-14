# #2051 joint_skill の部品が次の部品を出さない

## 困っていたこと
joint_skill のつなぎの部品から next3 などで広がる演出（大きくなる輪や画面いっぱいの色）を出す技で、その演出が1つも出なかった。手元の移植データでは、全 2517 技のうち 1246 技（5549 部品）が joint_skill を使っている。

## 調べたこと（原作、静的解析）
- joint_skill の読み込み（0x59F6CD〜0x59F767）：on なら +0x244 を立てると同時に、next_last（+0x26E）を 1、damage（+0x24C）を −3 にする。center を書いていなければ center（+0x2B8）も 1 にする。
- damage（0x59AA9A）・next_last（0x59C2CB）より後で読むので、書いた値より勝つ。
- つまり joint_skill の部品は「当たりを調べず、消えるときに次の部品を全部出す」つなぎの部品。

## 直したこと
- `scripts/classic_skill.gd`：`_native_joint` を足し、joint_skill が on なら next_last を立て、damage を −3 にする。欄の説明も直した。center は Ex の弾がもともと中心から出すので渡さない。
- 同じ所で、真偽の欄（bom・next_last など）を `_on` で読むようにした。以前は `== true` で比べていたので、"on" の文字が来ると止まっていた（データは true なので結果は変わらない）。
- `docs/codex/tasks/CLASSIC-SKILL.md` §2.24 に読み込みの決まりを書いた。

## 確かめたこと
- 新しい試験 `tests/check_issue_2051_joint_skill.gd`：6 成功（直す前は 4 失敗。輪の数が 0 だった）。
- check_determinism（cb28a9fe94cc8b20 のまま）、check_classic_skill 171、check_classic_missile 20、check_classic_line 19、check_classic_cancel 12、check_issue_2049_slide_speed 5、check_issue_2034_death_skill 6、check_issue_2017_visual_parts 16：成功。
- 手元の移植データで、時間停止の技を撃たせて画面を写した。直す前は広がる輪が出ず、直した後は戦場いっぱいに広がる輪と暗くなる幕が出た。

## 残り
- 大きく広げた弾の絵が、ドットのまま拡大されて四角く見える（戦闘の絵は全体で「近い点」の拡大）。原作は滑らかに広がっていた可能性が高い。直すには、大きく広げる弾だけ別の描き方にする必要がある（表示の決め事なので別の Issue で相談する）。
