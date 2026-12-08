# e2e で読める口

ゲームを変えずに、置いたランプの内部の状態を外から読むための口です。どれも
ユーザーのテストプレイ中に使えます（ゲームを変える命令を先に送る必要はありません）。

## 置いた印（`rtr_placed`）

置いた直後に、ゲームスクリプト（`content/rtr_approach_tram.script.lua`）が
ランプを一度だけ建て直し、パラメータに `rtr_placed = 1` を付けます
（`content/road_tunnel_ramp/placed_mark.lua`）。印の付いたランプは、
設定ウィンドウでの建て直しのときに、手前の平らな道路（全幅のランプ）と側道
（中央のランプ）を出しません。印を付けるのは、手前の道路を引き渡すランプ
（`rtr_approach_hand_over` が 1）と中央のランプだけです。

### 読み方 1: `tools/e2e/placed_read.lua`

読むだけの `tf3ctl eval`（GUI の状態）で動く、MOD のコードに頼らない
スクリプトです。`__CONSTRUCTION__` に建設物の id を入れて送ります。

```sh
sed -e 's/__CONSTRUCTION__/12345/' tools/e2e/placed_read.lua > "$SCRATCH/placed.lua"
python3 <Steam>/userdata/<your id>/3493540/local/mods/remote_probe_1/tools/tf3ctl.py \
  --owner <担当> eval --file "$SCRATCH/placed.lua"
```

返る値:

| 項目 | 意味 |
|---|---|
| `fileName` | 建設物のファイル（`road_tunnel_ramp/ramp.con` か `median.con`） |
| `rtr_placed` / `marked` | 印の値と、印が付いているか |
| `rtr_approach_hand_over`, `rtr_street`, `rtr_tram` | 印の要否と建て直しに効くパラメータ |
| `rtr_placed_street` | 中央のランプの印に書いた、設置したときの中央の道（`median.con` だけ。1.3.0 の印と全幅のランプには無い）。設定ウィンドウで中央の道を変えた後も、この値は変わらない |
| `paramsFrom` | 上の値を読んだ所。MOD と同じく `params_native` を先に読み、空なら `params`（`"params_native"` か `"params"`。どちらも空なら無し） |
| `params_rtr_placed` など（`params_` + 上の 5 つ） | 建設物の `params` の同じ値。印の建て直しは `params` から作る（`placed_mark.lua` の `rawParams`）。上の値と食い違ったら、その行を報告に書く |
| `frameRead`, `frozenEdges` | 建設物の位置を読めたか、建設物自身の辺の数 |
| `starts[]` | 建設物の手元の座標で x ≈ 0, z ≈ 0 にある節（下り坂の始まり）ごとに、`node`・`y`・そこにつながる辺の一覧 `edges{edge, frozen, farX}`・`joined` |
| `starts[].joined` | 建設物の辺でない辺のうち、向こうの端が手前（x < −1）にあるもの = 引き渡した手前の道路。建て直しのあとも、ここに辺があれば下り坂と手前の道路はつながっている |

`rtr_placed`・`marked` などは、MOD のスクリプトが印の要否を決めるのと同じ読み方（`approach_tram.lua` の `constructionInfo`: `params_native` を先に、空なら `params`）で読みます。`params` と食い違う場面は見つかっていません【推測】。

### 読み方 2: ログ

印を付けられなかったときだけ、`stdout.txt`（TF3）に 1 行出ます。

```sh
grep -F '[road_tunnel_ramp] placed mark:' <Steam>/userdata/<your id>/3493540/local/crash_dump/stdout.txt
```

### 結果の読み分け

| 読んだもの | 意味 |
|---|---|
| `marked = true`、ログなし | 印の建て直しが通った |
| `marked = false`、ログあり | 印の建て直しが断られた・送れなかった（理由はログの行）。ランプは印なしで、これまでどおり動く（設定ウィンドウの建て直しは通らないことがある） |
| `marked = false`、ログなし | 印を送っていない（印の要らないランプか、建設の知らせが届いていない） |

## ゲームで分かったこと（2026-12-08 E-20261208-rtr130b、build 40456）

- 印の建て直しは、事前に `makeProposalData` に聞けない。`createProposalReplaceConstruction` が返すのは Proposal で、`makeProposalData` は SimpleProposal しか受けず `bad argument #2 to '?' (SimpleProposal expected, got Proposal)` を出す（この回の MOD はこれを「断られた」と読み、印が 1 基も付かなかった。いまは聞かずに送り、成否は命令の callback で見る）【計測】。
- 同じ置き換え（`rtr_placed = 1` を足した params）を `makeWorldBuildProposalCmd(p, nil, false, false)` で送ると、4 基とも通った（success、critical なし）。`playerInitiated = false` の置き換えで、所持金は変わらない（9,549,497 のまま）。いずれも手で送った【再現】。
- 宣言していない `rtr_placed` のパラメータは、建て直しの後も残り、その後の設定ウィンドウと同じ置き換えも全部通った【再現】。
- 証拠: ~/tf3_research/mod_keeper/rtr130b_20261208/REPORT.md（所持金は項目 4）と data/（`mark_tpl.lua` が手で送った型）

## ゲームでは未確認のこと（【推測】）

| こと | 読むもの |
|---|---|
| MOD のスクリプトが送る印の建て直しが通る（手で送った同じ置き換えは通った） | `marked`、ログの行が無いこと |
| 建て直しで、引き渡した手前の道路と側道が消えずに残る | `starts[].joined` に辺があること、側道が残っていること（`frame`） |
| 下り坂の端の節が、残った手前の道路の節につながる | `starts[].joined` |
| 印の建て直しの callback が呼ばれ、そこから印の後のトラムの片側処理が予約される（印の建て直しの建設の知らせは playerInitiated が false で、スクリプトが読まない） | `rtr_tram` が 3（右）か 4（左）のランプで、手前の道路のトラム線路が選んだ側だけになること |
| 印の建て直し（`playerInitiated = false`）が土ぼこりを出さない | `frame` |
| 印の建て直しが断られたとき（事前に聞かずに送る）、ゲームの画面にエラーが出ない | 断られたランプで `frame`、ログの「the replacement refused」の行 |
| 命令の callback の中からの state の書き込みが効く | 印が付いたとき・断られたときのどちらも、`rtr_tram` が 3 か 4 のランプで線路が選んだ側だけになること |
| 設定ウィンドウでの建て直しが通る（印の付いたランプ。全幅のランプは道路の種類、中央のランプはトラム線路と架線を変える） | 建て直しの後に `placed_read.lua` で `marked` が true のままで、`starts[].joined` に辺があること。建て直しが断られたときはゲームの画面にエラーが出る（`frame`）。建て直しは、設定ウィンドウと同じ形の置き換え（params を写して上書き → createProposalReplaceConstruction → makeWorldBuildProposalCmd(p,nil,false,true)。gui/gui/construction/construction.tl 1281–1296、build 40456）を `eval` で送って起こす（rtr130 の e2e と同じ送り方。~/tf3_research/mod_keeper/rtr130_20261208/REPORT.md）。その前後をこの表の口で読む |
| トラム線路の設定を変えた後の、手前の道路の線路 | `approach_lanes.lua` に手前の道路の辺（`starts[].joined`）と建設物の id を入れ、レーンごとの `TRAM` / `ELECTRIC_TRAM` を読む。README のとおり、なし→線路では線路は増えず、線路→なしでは残り、右か左にして両側に線路が残っていれば反対側だけ外れる |
| 中央のランプで、中央の道を側道にぶつからない道に変えると、擁壁ごと建て直り、側道と擁壁の間の地面が側道の高さのまま。狭めたときは、擁壁・笠石・壁高欄が手前の道路との継ぎ目から 3 m 奥で始まる。側道にぶつかる道を選ぶと建て直しは設置したときの中央のままで、ログに 1 行出る。設定ウィンドウの中央の道の表示は、選んだ値のまま残る（updateFn は保存される params を直せない【ソース】） | `placed_read.lua` の `rtr_street` と `rtr_placed_street`、建設物の辺の種類（中央の道の種類）、`frame`（擁壁・地面・傾斜地の手前の擁壁が手前の道路の脇のまま。狭めたときは継ぎ目から 3 m の範囲に擁壁・笠石・壁高欄が無いこと）、`grep -F '[road_tunnel_ramp] median: centre street'` の行 |
| 設定ウィンドウでの建て直しの後も、中央のランプの側道の地面と、プレイヤーがトラム線路ツールで敷いた側道の線路が残る | 中央のランプの側道の辺を `approach_lanes.lua` で建て直しの前後に読み、`TRAM` / `ELECTRIC_TRAM` が同じこと。地面は `frame`（印の建て直しは設置の直後に自動で走るので、ツールで敷くのはその後になる） |
