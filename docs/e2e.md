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

### 読み込んだときの印の付け直し（1.3.2）

1.3.0 より前に始めたセーブは、このスクリプトの購読（`onPostBuildProposal` と `rtr_approach_tram` の 2 つ）をセーブに持っていて、1.3.1 までのスクリプトは購読があると何もしなかった。そのため印のイベント `rtr_placed_mark` が購読されず、どのランプにも印が付かなかった。1.3.2 からは次のとおり。

- ゲームスクリプトの Lua の状態ごとに 1 回（`update` はワーカーのスレッドごとの別の Lua の状態で動くので、1 回の読み込みで数回）、最初の `update` で購読を `subscribeToNoEvents` で消してから、3 つを 1 回ずつ購読し直す。消すのと購読し直しは同じ `update` の呼び出しの中なので、何回しても終わりは同じ 3 つ（同じ名前の 2 回目の `subscribeToEvent` の振る舞いは測っていないので、それに頼らない）。消すのが失敗し、購読が残っているときは、購読し直さずに 1 行出し、下の付け直しもしない。
- 購読し直したあと、セーブに 1 回だけ（ゲームスクリプトの state の `placed_scan` が 1 なら済み）、世界の建設物を `api.engine.forEachEntityWithComponent(fn, CONSTRUCTION)` で並べ、この MOD のファイル名のものだけ params を読み、印の要るもの（`placed_mark.needs`）の id を state の `placed_backlog` に入れる。前に印を送ったもの（`placed_mark_tried`。印が残らなかった・断られた）は入れない。
- `placed_backlog` から `update` 1 回に 1 基ずつ、印のリスト `placed_mark_queue` に空きがあるだけ移す。途中で保存して読み込んでも、残りは state にあるので続く。
- 並べられなかったときは 1 行出し、済みの印を付けない（次の読み込みでまた試す）。
- 印の後は、置いたときと同じく、トラム線路の片側処理が続く。

`placed_scan`・`placed_backlog`・`placed_mark_tried` はゲームスクリプトの state にあり、GUI の状態の `tf3ctl eval` からも、`eval --gs`（probe 自身のスクリプトの state で動く）からも読めない。読む口は、下の `placed_scan.lua`（世界の建設物の印を直接読む）とログ（`on load` の行の N と K）。

`placed_scan` が 1 になるのは並べ終えたときで、印が付いたかは見ない。保存すると、そのセーブでは並べ直さない。印のイベントが届かなかったランプは `placed_scan.lua` の `needing` に残るので、e2e はログの N と、数秒後の `needing` が 0 かを合わせて見る。保存せずに読み込み直すと、並べ直す。

ログ（印の要るものが 1 基も無いときは出ない）:

```sh
grep -F -e '[road_tunnel_ramp] placed mark: on load' -e '[road_tunnel_ramp] tram approach: subscri' \
  <Steam>/userdata/<your id>/3493540/local/crash_dump/stdout.txt
```

| 行 | 意味 |
|---|---|
| `placed mark: on load, N without the mark, sent for it one at a time (K not again: ...)` | 印の要るもの N 基を送る。K 基は前に送って印が残らなかったので送らない。セーブに 1 回だけ出る |
| `placed mark: on load, M constructions looked at in S s` | 並べて調べるのに 2 秒以上かかった（建設物の多い世界）。それより速ければ出ない |
| `placed mark: on load, constructions do not list (...)` | ゲームスクリプトの状態では建設物を並べられなかった（`forEachEntityWithComponent` は GUI の状態でしか測っていない）。印の付け直しはしない。ほかは 1.3.1 と同じ。Lua の状態ごとに 1 行 |
| `tram approach: subscriptions not renewed: ...` | 購読を消せず、購読し直さなかった。印の付け直しもしない |
| `tram approach: subscribe failed: ...` | 購読し直しが途中で失敗した。消して、次の `update` でやり直す |

### 読み方 3: `tools/e2e/placed_scan.lua`

読むだけの `tf3ctl eval`（GUI の状態）で、世界のこの MOD の建設物を全部、id の順に並べます。MOD のコードに頼りません。置き換えるものはありません。

```sh
python3 <Steam>/userdata/<your id>/3493540/local/mods/remote_probe_1/tools/tf3ctl.py \
  --owner <担当> eval --file tools/e2e/placed_scan.lua
```

| 項目 | 意味 |
|---|---|
| `listed` / `why` | 建設物を並べられたか。false なら理由 |
| `count`, `marked`, `needing` | この MOD の建設物の数、印の付いた数、印の要る数（`placed_mark.needs` と同じ判定） |
| `items[]` | 1 基ずつ `construction`・`kind`（`ramp` か `median`）・`marked`・`needs`・`why`（要らない理由）・`paramsFrom`・`rtr_approach_hand_over` |

読み込んだ直後（一時停止のまま）と、速度 1 で数秒（印の要る数 + 数回の `update`）動かした後に読む。`needing` が 0 になれば、全部に印が付いた。0 にならないものは、ログの `not again` の数か、印の行（`refused` など）と照らし合わせる。

## 建設メニューの記憶（1.4.0）

建設メニューの設定をセーブごとに覚えます（`content/road_tunnel_ramp/menu_memory.lua`）。
建設メニューがランプか中央のランプの action を作るたびに、GUI のフック
（`content/gui/rtr_grade.script.lua`）が、2 つのウィンドウ（横のウィンドウと下のバー）
の値を GUI のセーブデータ（`api.gui.game.setGuiSaveData`、鍵 `road_tunnel_ramp.menu`）
に書きます。書くのは値が変わったときだけです。セーブを読み込んだ後、またはゲームを
始めた後の最初の action で、そのセーブの値を一度だけウィンドウに戻します
（スライダーの値にいちばん近い数に丸める）。

ランプと中央のランプは多くの鍵（長さ・深さ・`rtr_runout`・`rtr_street`）が同じなので、
選び替えた直後のウィンドウが前の建設物の値のままのことがあります。そのため、
その建設物だけが持つ鍵（ランプ `rtr_count` は下のバー、中央のランプ
`rtr_median_entry` は設定ウィンドウ）がどれかのウィンドウに出て、もう一方の鍵が
どのウィンドウにも無くなるまでは、戻しも書き込みもしません（Unreleased から。
目印が別のウィンドウにあるので、選び替えの途中で片方のウィンドウだけが作り直されると、
両方の鍵が見えることがあるため）。

### 読み方: 読むだけの `eval`

guiUpdate のスクリプト（`content/rtr_menu_memory.script.lua`、登録は
`content/rtr_menu_memory.gs.lua`）が、30 フレームごとにセーブデータを読み、
モジュールの `mirror` に写します。読むだけの `eval` は guiUpdate の状態で動き、
`require` がそのモジュールの読むだけの写しを返すので、次で読めます。

```
tf3ctl.py --owner <担当> eval 'return require("road_tunnel_ramp::/road_tunnel_ramp/menu_memory.lua").mirror'
```

| 欄 | 中身 |
|---|---|
| `token` | 最後に書いた GUI の状態の印。読み込み・新しいゲームのあとの最初の action で変わる |
| `v` | 形の版（2。1.4 の 1 は、読むときに `constructOpt56` の長さを `rtr_ramp_length` に移す） |
| `ramp` / `median` | 覚えている値。`constructOpt56`（最大勾配の目標 1〜5）・`rtr_ramp_length`（長さ。0 は自動 = auto_length.lua の `M.AUTO`）・`constructOpt78`（深さ）・`rtr_*` |
| `diag.ramp` / `diag.median` | 戻したときの結果。`restored <ウィンドウにあった数> of <覚えていた数>, changed <変えた数>`、または `gave up: no saved key in the windows`（30 回の action のあいだ、どのウィンドウにも鍵が無かった） |
| `error` | セーブデータが読めなかったとき、その文 |

`mirrorReads`（読んだ回数）が増えていなければ、guiUpdate のスクリプトが動いていない
（ログに `menu memory: read port could not start` の行）。

### ログ（`[road_tunnel_ramp] menu memory: …`、それぞれ 1 回だけ）

| 行 | 意味 |
|---|---|
| `cannot load` | モジュールが読めない。記憶は効かず、勾配の行は出る |
| `reading the save data failed` / `writing the save data failed` | GUI のセーブデータが読めない・書けない（action を作る所で API が制限されている、など） |
| `<kind>: no saved key in the menu windows` | 戻すのをあきらめた（`diag` の `gave up`） |
| `<kind>: the menu windows lack rtr_count`（中央は `rtr_median_entry`） | 30 回の action のあいだ、その建設物の鍵がウィンドウに出なかった。記憶は効いていない |
| それ以外の `menu memory:` | フックの中の失敗。action はそのまま返る |

### e2e の手順

1. 新しいゲームで、ランプを選び、長さ・深さ・地下トンネル長などを初期設定から変える。中央のランプでは別の値にする。`mirror` に `ramp` と `median` が別々に出ること。
2. セーブして、別のセーブ（または新しいゲーム）を読み込み、その後で 1 のセーブを読み込む。ランプを選ぶとウィンドウの値が 1 の値に戻り、`diag.ramp` が `restored …` になること。中央のランプも同じ（`diag.median`）。
3. 戻した直後に値を変えると、その値が残る（戻し直さない）こと。
4. ランプと中央のランプを続けて何度か選び替える。値が混ざらない（ランプの値が中央のランプに入らない、その逆も）こと、`mirror` の `ramp` と `median` がそれぞれの値のままであること。
5. 同じゲームの中で、別のセーブを読み込んでから 1 のセーブに戻る（ゲームを再起動しない）。2 と同じく値が戻ること。セーブの読み込みで GUI の Lua の状態が作り直されないと、`token` で読み込みに気づけず戻らないことがある【推測: 未計測】。戻らなかったら、`mirror` の `token` と `diag` を記録する。
6. 落ちない・ログに `menu memory:` の行が無いこと。action の作り直しの中で `changeParam` を呼ぶので、2 の戻す瞬間に固まらないことを確認する【推測: 未計測】。

## 下のバーと設定ウィンドウの分け方（Unreleased）

置きながら何度も試す設定は下のバー（`location = "Toolbar"`）、一度決める設定は設定
ウィンドウにあります。全幅のランプと中央のランプで、同じ鍵は同じ側に同じ順で並びます。
並びの正は単体テストの `MENU_LAYOUT`（`tests/run.lua`）。設定ウィンドウの頭の
道路・トラム線路・架線は、置いたランプの設定のパネル（`settings_panel.lua` の `KEYS`）
と同じ順です。進行方向だけ `displayMode = "Vertical"`（名前をボタンの上に出す）。

| 建設物 | 下のバー | 設定ウィンドウ |
|---|---|---|
| 全幅のランプ | 最大勾配・地下深度・並列車道数・進行方向 | 道路種類・トラム線路・架線・地面の縦断勾配・地面の横断勾配・ランプの長さ・手前の道路の長さ・地下トンネル長・ポータル天蓋の長さ・擁壁の幅・通行区分 |
| 中央のランプ | 最大勾配・地下深度・進行方向 | 入口の道・中央の道・トラム線路・架線・地面の縦断勾配・地面の横断勾配・ランプの長さ・手前の道路の長さ・側道の延長・地下トンネル長・ポータル天蓋の長さ・擁壁の幅・通行区分 |

このコミットで変えたのは順番と置き場所だけで、鍵・選択肢・初期設定は 1.5.0（188126e）と同じです（単体テストで
1.5.0 の値と照らしている）。セーブは値を鍵で持つので、前の版のセーブの読み方は変わりません。

### e2e の項目（ゲームでは未確認【推測】）

どちらも、新しいゲームで建設メニューから選んだ直後の `frame`（`--crop` なし、日本語と英語で
1 回ずつ）で判定します。

| 項目 | 手順 | `frame` で見る所と合格 |
|---|---|---|
| 下のバーの並び（全幅） | 全幅のランプを選ぶ | 画面の左下のバーに、上から最大勾配・地下深度・並列車道数・進行方向。進行方向は名前がボタンの上にあり、2 つのボタンが両方バーの中に収まる（右へはみ出さない）。ほかの 3 つは名前と値が横に並ぶ（ゲームのいつもの形） |
| 下のバーの並び（中央） | 中央のランプを選ぶ | 最大勾配・地下深度・進行方向の 3 つ。並列車道数は無い。進行方向は全幅と同じ形 |
| 設定ウィンドウの並び（全幅） | 全幅のランプを選び、設定ウィンドウを開く | 上の表の順。最大勾配・地下深度・並列車道数・進行方向が設定ウィンドウに無い |
| 設定ウィンドウの並び（中央） | 中央のランプで同じ | 上の表の順。側道の延長が手前の道路の長さのすぐ下にあり、初期設定 3 m |
| 側道の延長 | 中央のランプで側道の延長を 0 m と 20 m にして、同じ所に 1 回ずつ設置する（試験用のセーブだけ） | 0 m では側道が下り坂の始まりで切れ、20 m では手前の道路の脇へ延びる。接続点を越えない（README の中央のランプの「側道」の項） |
| 段送り | 下のバーで O / P と、深さの段送りの鍵を押す（夜間の OS 入力が使えるときだけ。昼は `event` が無いので見送り） | 最大勾配と地下深度だけが動き、並列車道数と進行方向は動かない |
| 選び替え | 全幅 → 中央 → 全幅と続けて選ぶ。それぞれで値を変えてから | `mirror` の `ramp` と `median` が混ざらない。ログに `menu memory:` の行が無い（上の「建設メニューの記憶」の手順 4） |

## 最大勾配の目標と長さの自動（1.5.0）

下のバーの最大勾配（`constructOpt56`、1〜5、初期設定 3。O / P で動く）が目標で、
長さは設定ウィンドウの `rtr_ramp_length`（40〜100 m、0 = 自動が初期設定）。
自動の長さは `grade.lua` の `M.targetLength`: 表の行（`auto_length.lua`、曲率 3）
から 2 m ずつ延ばし、`1.5 × max(深さ, 12.55) ÷ 長さ` が目標
（`M.TARGETS` = 10 / 15 / 20 / 28%）以下になった所。5 は表の行そのもの。
最長 `M.AUTO_MAX` = 400。坂の形はいつも曲率 3（`M.FORM_CURVATURE`）。
新しい形かどうかは `grade.lua` の `M.isNewForm`（`rtr_curvature` も旧 `rtr_length` も
無く、`constructOpt56` が 1〜5、または `constructOpt56` が無く `rtr_ramp_length` がある）。
1.4 以前に設置したランプは `rtr_curvature` を持つので、前の長さと形のまま建つ。
設置した直後の印の建て直しで、`rtr_ramp_length` が組んだ長さ（m）に置き換わる
（`placed_mark.lua`。`constructOpt56` は目標のまま）。

読み方（どれも読むだけ）:

| 読むもの | 方法 | 合格 |
|---|---|---|
| 設置の前の長さ | 配置カーソルの下の勾配の行 | 道 3・深さ 18 m・20% で「Max grade: 19.9% (Auto: 136m)」 |
| 計算だけ | `eval 'local g = require("road_tunnel_ramp::/road_tunnel_ramp/ramp_geometry.lua"); return g.lengthOf({ constructOpt56 = 3, constructOpt78 = 18 }, 3)'` | 136 |
| 設置した後の長さ | 建設物の `params.rtr_ramp_length` と `params.constructOpt56` を `eval` で読む | 長さは行に出た数、`constructOpt56` は選んだ目標（1〜5） |
| スライダーの札 | ランプと中央のランプの下のバー（最大勾配）と設定ウィンドウ（ランプの長さ）。英語と日本語で 1 回ずつ | 「10%」〜「28%」「Shortest」、「10%」〜「28%」「最短」と出る。10%〜28% の間で段を送っても溝の長さとつまみの位置が揺れない（28% と最短の間の 1 段は、札の長さが違うので少し動く）。長さは設定ウィンドウだけで、最後が「自動」 |
| 段送り | 20% で P → 28% → P → 最短 → P で動かない → O で戻る | そのとおりに動き、勾配の行の長さが変わる |
| いちばん長い坂 | 道 3・深さ 25 m・10% で設置する（376 m。1.4 の最長は 118 m） | 設置できる。壁・路面・地形の切り欠きが途中で切れたり浮いたりしない（`frame` の絵で判定） |
| 前の版のランプ | 1.4 で設置したランプのあるセーブで、そのランプの設定ウィンドウから建て直す（試験用のセーブだけ） | 長さ・形が変わらない |
| 前の版のランプ（曲率 1・5） | 1.4 で曲率 1 か 5 で設置したランプに道路をつなぐ・地形を変えるなど、ゲームが自分で建て直す操作をしてから、`eval` でそのランプの params の `rtr_curvature` を読む（試験用のセーブだけ） | `rtr_curvature` が残り、縦の形が変わらない（1.5 の con には rtr_curvature の param が無いので、エンジンがこの値を残すかは未計測） |

## トンネル底の行（1.5.0）

配置カーソルの下、地面の勾配の行の後に 1 行（ランプと中央のランプ）。
「Tunnel floor: elevation 34.0 m (depth 18 m)」「トンネル底: 標高 34.0 m（深さ 18 m）」。
標高は `grade.lua` の `M.tunnelFloor`: 提案の建設物の transf（`[15]` が原点の z、
`[3]`・`[11]` が x 軸・z 軸の z 成分）から、底のトンネルの先（x = 長さ ＋ 地下トンネル長、
深さ `max(深さ, 12.55)` の下）の z。小数 1 桁、深さは整数なら整数で出す。
transf や長さが読めないときは行を出さない（勾配の行・地面の行には影響しない）。

| 読むもの | 方法 | 合格 |
|---|---|---|
| 行 | 平らな地面で、道路の端に吸い付けずに配置カーソルを置く | 標高 ≒ カーソルの地面の高さ − 深さ（`tf3ctl` で地面の高さを読んで比べる）。transf の z と置いた高さが同じかは【推測: 未計測】 |
| 設置した後 | 底のトンネルの先の接続点の高さを `eval` で読む | 行に出た標高と 0.1 m 以内 |
| 13 言語 | 英語と日本語で 1 回ずつ | キーのまま・`{elevation}` のままでない |

## 地面の勾配の自動（Unreleased）

`rtr_ground_along` / `rtr_ground_across` のスライダーの最後の段「Auto」「自動」で、
2 つのスライダーの初期設定（2026-12-11 ユーザーの判断「はい」）。値の形は `content/road_tunnel_ramp/ground_auto.lua`:

- 1000 = 自動で、まだ測っていない（`updateFn` は 0% で建てる）。
- 1000 + 勾配（0.1% 刻み、±20% で切る）= 自動で測った値（1003.7 = +3.7%、996 = −4%）。
- 500 以上を自動と読む（`BAND`）。表の段は −20〜20 と 1000 だけ。スライダーは
  いちばん近い段（1000 = 自動）を出したままになる【推測】。

マウスの下では測らない（ユーザー「マウスカーソルを根拠に計算するのはどうみてもアンチパターン」）。
道路の端に吸い付いたランプは、カーソルの下でなく道路の端に、道路の向きで置かれるため。
前の版は 0.25 秒ごとの `react.onStepTimer` の中でマウスを読んでいたが、そこは Main Pool の
worker で、`api.gui.mouse.getTerrainPosition` と `setGuiSaveData` が
"API is currently restricted" を出した【計測 40460、2026-12-11】。

流れ:

1. ランプか中央のランプの建設の道具を持つと、GUI の状態
   （`content/gui/rtr_grade.script.lua`）が、アクションの `getProposalStringsFn` を包む
   （`watchProposals`。Fn のある 40444 と 40459〜40460。40456 には Fn が無く【ソース】（40457・40458 は資料が無く【推測】で同じ）、
   自動は測らず平らに建つ（`groundwatch` が 1 回出ることがある）。返す行は元の Fn のもので、こちらの行は足さない。
   元の Fn が nil なら `{}`）。この Fn は GUI のスレッドで提案ごとに 1 回呼ばれる
   （引数 `(proposal, proposalData, proposalStringsInput, strings, params)`、返した行は
   スクリプトの行の後ろに足される【ソース】builtin.d.tl 1420〜1422、40459）。
2. 包んだ Fn は、提案の 1 つ目の建設物の `transf` の原点（[13], [14]）と向き
   （atan2([2], [1])）で、勾配の行と同じ標本と当てはめ
   （`rtr_proposal.script.lua` の `measureGround`）で縦断・横断を測り、`ground_auto.observe` に渡す。
   地面の高さは `getBaseHeightAt`（無ければ `getHeightAt`）。
3. 0.25 秒ごとの `react.onStepTimer` は、`react.enqueueJoin` で 1 歩を積むだけ
   （積んだ歩が走るまで次は積まない。8 回の tick（約 2 秒）走らなければ、捨てられたとみて積み直し、
   `ground auto: a queued step did not run, queued again` を 1 回出す）。積んだ歩はメインのスレッドで走り
   （construction.tl 4369 が同じ使い方【ソース】）、`ground_auto.step` が最後の測った値を読む。
4. 自動の段のキーだけ、値が 0.1% 以上変わったときに `changeParam` で 1000 + 勾配を
   書く（同じ値は送り直さない）。書いた値が 3 回続けて読み戻せないとき（送った値が毎回ちがっても数える）は
   送るのをやめ、理由に `not kept` を残す（手で段を選び直すと数え直す）。送った後に
   `constructionSetSuppressCallout` を出す。記録は `setGuiSaveData` で書く（どれもメインのスレッド）。
5. 配置カーソルの下の「地面の勾配」の行は、同じ位置で測った地面の後ろに、
   params が持つ値（建てる勾配）を「(Auto: along +6.0%, across -4.0%)」と足す。
   測った値を書いても、標本は長さと手前の道路の長さだけで決まり、高さは提案の削りを含まない
   `getBaseHeightAt` なので、同じ `transf` の提案は同じ値を測り、送り直しは起きない【ソース】。
6. 設置したランプの params には測った値（1003.7 など）が残り、建て直しても
   同じ勾配のまま。建設メニューの記憶は 500 以上を 1000 に戻して覚える
   （別の場所で前の勾配を使わない）。
7. ランプでない道具に持ち替えたとき、ランプの種類が変わったとき（ランプ ↔ 中央のランプ）は、
   最後に測った値を捨てる（次のランプの提案を測るまで送らない）。同じ種類の描き直し
   （`changeParam` のたびに起きる【ソース】construction.tl 1891、40460）では捨てない。

### 読み方（読むだけ）

GUI の状態の `eval` で、最後に書いた記録を読む。ゲームを変える命令を先に送る必要は無い。
GUI のセーブデータ `road_tunnel_ramp.ground` に書くのは、`auto`・`sentAlong`・`sentAcross`・`reason` の
どれかが変わったときだけ書く（坂の地面では、カーソルを動かすと送る値が変わるので、最大で 1 秒に 4 回書く。
平らな所や送る値が同じ間は書かない）。書くときは、そのときの
最新の `src`・`x`・`y`・`angle`・`along`・`across`・`steps`・`sends`・`measures` も一緒に書く。guiUpdate の
`rtr_menu_memory.script.lua` が 30 フレームごとに `mirror` へ写す。測る側（メニューの
状態）と `mirror`（guiUpdate の状態）は別の Lua の状態なので、間はセーブデータだけで
つながる。そのため数の項目は「最後に書いたとき」の値で、送る値が変わらないままカーソルを動かしても変わらない:

```sh
python3 <Steam>/userdata/<your id>/3493540/local/mods/remote_probe_1/tools/tf3ctl.py \
  --owner <担当> eval 'return require("road_tunnel_ramp::/road_tunnel_ramp/ground_auto.lua").mirror'
```

| 項目 | 意味 |
|---|---|
| `auto` | 自動の段のキーの数（0〜2） |
| `src` | 測った値の出どころ。`proposal`（提案の `transf`）。まだ 1 度も測っていない歩・自動でない歩では無い |
| `x`, `y` | 最後に書いたときの、提案の建設物の原点（`transf` の [13], [14]） |
| `angle` | 同じく向き（atan2([2], [1])、ラジアン） |
| `along`, `across` | 同じく測った勾配（%） |
| `sentAlong`, `sentAcross` | 最後に `changeParam` で書いた値（1003.7 など。書いた後の記録にも残る） |
| `steps`, `sends`, `measures` | 最後に書いたときの、歩の回数・送った回数・提案を測った回数の合計（道具を持ち直してもゲームの起動からの数のまま） |
| `reason` | 送らなかった理由（下）。送れたときは無い |
| `error` | セーブデータが読めなかったときの文 |

`reason`:

| 値 | 意味 |
|---|---|
| `not auto` | 2 つとも数の段（自動でない） |
| `no measurement: none yet` | 自動だが、この道具でまだ提案を測っていない |
| `no measurement: no proposal` | 置く物が無い（カーソルが地図の外・UI の上） |
| `no measurement: notransf` / `no measurement: badtransf: <i>` | 提案の `transf` が読めない／その要素が数でない |
| `no measurement: height failed: …` | 地面の高さの API がエラーを出した |
| `no measurement: no fit` / `no measurement: no params` / `no measurement: no grade` | 高さが数でない／ランプの params が読めない／grade.lua が読めない |
| `height unreadable` | 測った勾配が数でない |
| `not kept: <キー> read back … after 3 sends of …` | GUI の `changeParam` が表に無い値を受けず、段の値に戻した（下の「後ろの手」） |
| `changeParam failed: …` | `changeParam` がエラーを出した |

ログ（`grep -F '[road_tunnel_ramp]'`。どれも種類ごとに 1 回だけ）:

| 行 | 意味 |
|---|---|
| `ground auto: first measurement from the proposal: along=<a> across=<c>` | 提案から初めて測れた（正常。ゲームの起動から 1 回） |
| `ground auto: no measurement from the proposal: <理由>` | 測れなかった（理由は上の `no measurement:` の後ろ。`no proposal` は出さない） |
| `ground auto: enqueueJoin failed: …` | 歩をメインのスレッドに積めない |
| `ground auto: step failed: …` | 歩がエラーを出した（次の歩は積み直す） |
| `ground auto: a queued step did not run, queued again` | 積んだ歩が 8 回の tick の間走らなかった（react がまとめて捨てたなど）。積み直した |
| `ground auto: measuring the proposal failed: …` / `ground auto: getProposalStringsFn not readable: …` | 包んだ Fn の中のエラー／Fn を読めない |
| `ground auto: cannot load: …`、`ground auto: <フックのエラー>`、`ground auto: read port could not start`、提案のスクリプトの `cannot load …ground_auto.lua` | 読み込み・組み込みの失敗 |
| `ground line: proposal transf not readable, line skipped` / `ground line: transf[<i>] is not a number, line skipped` / `ground line failed: …` | 勾配の行の側の同じ失敗 |

診断の行（`grep -F 'ground auto diag:'`。原因の切り分け用、`ground_auto.lua` の `M.diag`・`M.diagNote`）:
状態が前の行と変わったときだけ 1 行、`note timer set` / `note step skipped` も含めて 40 行で
`stopped after 40 lines` を出して止まる（ゲームを起動し直すと数え直し）。
頭は `auto=<n> reason=<理由> write=<ok|failed: …> restricted=<呼び出し>`。
比べる状態は、カーソルを動かしても変わらないものだけ（auto・reason・restricted・write と、キーごとの
`kind`・窓・Auto か・選択肢・エラー文）。その歩で送ったか・`curIsTarget`・`backIsTarget`・`resends`・
数（value・cp・cur・back・target、測った勾配・位置）・`calloutErr` は `values` 以降に出すだけで、
カーソルを動かすだけでは行は出ない。
`kind`: `tracking`（追従している）／`missed`（前に送った値が次の歩で消えていた）／`gaveUp`（3 回で
あきらめた）／`callFailed`（changeParam が例外）／`backOff`（送った直後に別の値を読んだ = changeParam が
何もせずに戻った）／`hand`（Auto でない）／`none`（どの窓にもキーが無い）。
読み方:
- `kind=callFailed`・`reason=changeParam failed:`・`callErr=` → (a) changeParam の例外
- `kind=missed` → `kind=gaveUp`・`reason=not kept:` → (b) メニューが値を保たない。
  送った直後の `backIsTarget` は保たれたかの証拠にならない（changeParam は getParamByKey が読む欄を
  その場で書く）。保たれたかは次の歩の `cur`（`kind=missed`）で見る
- `auto=0 reason=not auto` と `kind=hand`・`n=`・`last=`・`cpAuto=`、または `kind=none`・`findErr=`
  → (c) step が自動を見ていない。窓に getCurrentParams があるのに `cp=-` なら、そのキーはアクションに渡っていない（Hidden）
- `restricted=<呼び出し>`（terrain height・<key>.changeParam・<key>.getParamByKey・
  setGuiSaveData など）と `write=failed:` → (d) その呼び出しが断られた。callout の抑止の失敗は
  `values` の `calloutErr=`
- `reason=no measurement: none yet` が続く → 包んだ Fn が呼ばれていない（ログの first measurement も出ない）
- `note timer set` が出て step の行が 1 行も出ない → タイマーが発火していないか、積んだ歩が走っていない。
  `note step skipped: no ramp action` → 歩は走ったが、ランプの道具を持っていない

### (A) 手動ゲーム内確認

e2e でできない理由: 建設の道具を持つのも、カーソルを地図の上で動かすのも、
`build-tool`（aom-probe だけ）とクリックが要る。(B) が通れば (A) は要らない。

1. 斜面のある地図を読み込む（山の斜面か川岸。台帳 ~/tf3_research/aom_testmaps/LEDGER.md の傾斜地のセーブ）。
2. 道路のメニューから Road Tunnel Ramp（全幅）を選ぶ（新しいセーブで初めて開く）。建設メニューの
   2 つの地面の勾配が「自動」（英語では「Auto」）になっていること。ツールチップに自動の説明があること。
3. 斜面の上でカーソルをゆっくり動かす。配置カーソルの下の行が
   「地面の勾配: 縦断 +x%、横断 +y%（自動: 縦断 +x%、横断 +y%）」になり、
   止めて 1 秒以内に 2 組の値がそろうこと。
4. 道路の端に吸い付かせて、同じく 1 秒以内に 2 組の値がそろうこと（吸い付いた位置と向きで測る）。
5. そのまま設置する。擁壁・笠石・ポータル天蓋が斜面に沿い、下り側で浮かないこと。
   同じ場所に縦断・横断を 0% にして建てたときより、地面とのずれが小さいこと。
6. 測っている間の建設メニューの地面の勾配のスライダーの表示が何か（「自動」のままか、
   ほかの段か）を見る（設置後の設定ウィンドウには地面の勾配は出ない: postConstructionModifiable
   でない）。設置したランプの設定ウィンドウで道路の種類を変えて建て直しても、
   擁壁と笠石が斜面に沿ったまま（0% の形に戻らない）こと。
7. 地面の勾配の片方を 5% にして動かし、もう片方だけ値が変わること。
8. 中央のランプで 2〜5 を繰り返す。
9. その間の eval（上の 1 行）を 2〜3 回打ち、`src = "proposal"`、`reason` が無く、`sends` と
   `measures` が増え、`along` / `across` が行の値と合うこと。

### (B) aom-probe の e2e（build-tool）

試験用の地図（傾斜地）で、aom-probe が占有のゲームで行う:

1. `tf3ctl build-tool --res road_tunnel_ramp/ramp.con --menu road`（`--template` は
   メニューの札の番号。要らなければ付けない）で道具を持つ。
2. `pointer 0.5,0.5` → 3 秒待つ → eval で `mirror` を読む。
   合格: `auto = 2`、`src = "proposal"`、`reason` が無い、`measures > 0`、`sends > 0`、
   `sentAlong` / `sentAcross` が 1000 ± 20 の中で `1000 + along`・`1000 + across` を 0.1 に丸めた値。
   ログに `ground auto: first measurement from the proposal` が 1 行あり、
   `enqueueJoin failed`・`step failed`・`queued again`・`restricted=` が無いこと。
3. `pointer` を勾配のちがう斜面の別の点（0.4,0.5 と 0.6,0.5 など）に動かし、同じく読む。
   合格: 点ごとに `sentAlong` / `sentAcross` が変わり、そのとき `x`, `y`, `along`, `across` も
   変わり、`sends` が増える（勾配が 0.1% の丸めで同じ点どうしでは、記録は書き直されない）。
   回転を 0 以外（π/2 と π/4。回転の変え方は aom-probe に聞く）にして同じ点で読み、
   `angle` がその回転になり、`along` / `across` が配置カーソルの下の行の初めの値と合うこと。
4. `frame --out <png>` で配置カーソルの下の行に「(Auto: …)」が出て、`along` / `across`
   と同じ数であること。
5. 道路の端に吸い付く点に `pointer` → 読む。`x`, `y`, `angle` が吸い付いた位置と道路の向き
   （カーソルの点でなく）で、`sentAlong` / `sentAcross` が行の初めの値と合うこと。
6. 平らな所で `pointer` → 読む。`along`, `across` が 0 に近く、`sentAlong` が 1000 前後。
7. 中央のランプ（`road_tunnel_ramp/median.con`）で 2〜4。
8. `build-tool --close`。設置まで見るなら、(A) の 5（クリックが要る）。

結果で決めること:

| 見たもの | 決めること |
|---|---|
| `reason` に `not kept` が出る | GUI の `changeParam` が表に無い値を受けない。後ろの手（0.1% 刻みの表）に切り替える |
| 2〜5 が合う | このまま出す |
| `reason = no measurement: none yet` のまま・`measures = 0` | 包んだ `getProposalStringsFn` が呼ばれていない。包む所（getActionParams のフック）を考え直す |
| `restricted=` か `enqueueJoin failed` が出る | メインのスレッドでも断られる。書く所を考え直す |
| 設置したランプの勾配が `sentAlong` と違う（`placed_read.lua` の params、建設物の `params.rtr_ground_along`） | 設置の命令が params を写していない。後ろの手 |

### 後ろの手（0.1% 刻みの表）

`changeParam` が表に無い値を受けないときは、スライダーの表を −20.0〜+20.0% の
0.1% 刻み（401 段）＋自動にし、測った値はいちばん近い段の番号で送る。
変えるのは `ground_auto.lua` の `encode` / `decode`（と `ramp.con.lua` / `median.con.lua`
の表を作る行）だけで、測る所・送る所・記録はそのまま。手で選ぶスライダーが細かく
なりすぎるのが欠点（段送りで 1% 動かすのに 10 回）。

### ゲームでは未確認のこと（【推測】）

| こと | 読むもの |
|---|---|
| GUI の `changeParam` が表に無い値（1003.7）をそのまま params に残す（建設の命令で送った表に無い値は `updateFn` に届いた【計測、rta150】） | `reason` に `not kept` が無いこと |
| 包んだ `getProposalStringsFn` が、40460 の GUI で提案ごとに呼ばれる（40459 のソースでは呼ばれる【ソース】builtin.d.tl 1420〜1422） | `measures` が増えること、ログの first measurement |
| `react.enqueueJoin` で積んだ歩では `changeParam`・`setGuiSaveData`・`getParamByKey` が断られない | 診断の行に `restricted=` と `write=failed:` が無いこと |
| 提案の 1 つ目の建設物の `transf` が、置くランプの原点と向き（吸い付いたときも） | (B) の 5、置いた後の建設物の `transf` |
| 送った後に情報のコールアウトが出ない（2 つのスライダーは location が無く、`changeParam` が `constructionOpenCalloutFromParams` を出す【ソース】construction.tl 1862〜、40459。送った後に `constructionSetSuppressCallout` を出している） | (A) の 3 でカーソルを動かす間、建設メニューの横に何もちらつかないこと。(B) の 3 の後の `frame` |
| 設置したランプを設定ウィンドウで建て直しても、params の 1003.7 が 1000（0%）に丸められない | 道路の種類を変える建て直しの前後で、建設物の `params.rtr_ground_along` と形（`frame`） |
| `react.onStepTimer` が、建設の道具の描画ごとに登録し直しても 0.25 秒ごとに 1 回動く | `steps` の増え方（1 秒に 4 前後） |
| 自動のスライダーが測った値（1003.7）を受けた後も「自動」を出す | (A) の 2 と 6、`frame` |

## 設定のパネルとトンネルの種類（Unreleased）

設置したランプ・中央のランプのウィンドウ（バニラの建設物のウィンドウ、
`EmptyConstructionEowExtensionPoint` のプラグイン `content/gui/rtr_settings.res.lua` →
`rtr_settings.script.lua`）に「進入路の設定」のカードを出す。道路種類（中央の道）・
トラム線路・架線・トンネル（`rtr_tunnel`: 1 岩 = `tunnel_a_car`、2 コンクリート =
`tunnel_b_car`、1970 年から）を選び、**確定** で `createProposalReplaceConstruction`
→ `makeWorldBuildProposalCmd` を 1 回送る。選んだだけでは何も送らない。
.con の params から `postConstructionModifiable` を外したので、バニラの設定の一覧には出ない。

費用（`settings_panel.lua` の `price` / `toBook`、2026-12-13 ユーザー「A: ボタンに、ゲームが取る額を出す」）:
ボタンの額は、ゲームの見積もり。下書きが変わったとき（変更があるときだけ）、送る前の評価と同じ
SimpleProposal（`constructionsToRemove` = 今のランプ、`constructionsToAdd` = 変えた params）を
`makeProposalData` に渡し、その `costs` を出す（rta150r の評価の `costs` は、rta150v の本当の送信の
`costs`・残高の減りと 3→5 = 12,234、6→7 = 14,364 で一致した【計測】）。エンジンに聞くのは、値を選んだとき（onValueChange）と確定（onClick・試験用イベント）の中だけで、
描画（レシピの本体）は、その答えを覚えたもの（建設物・年・params ごとに最後の 1 件、nil も覚える）を読むだけ
（レシピの本体はメインスレッドで走らず、エンジンの API で落ちると pcall で止まらないため。TF3ナレッジ gui.md）。
覚えたものが無いときは式の額を出す。確定では聞き直し、その額でお金を確かめ、その額を `期待額`（`last.expected`）にする。
クリックしたボタンの額と聞き直した額が違うときは送らずに止め（`last.ok = false`、`last.shown` = ボタンの額、
`last.expected` = 新しい額、案内 `rtr_settings_price_changed`）、新しい額をボタンに出す。次のクリックで送る。評価が `send` でない（断る組み合わせ）・`costs` が
読めない・0 未満・評価の口が無い・例外のときは、今までの式の額（`max(0, 新しい値段 − 今の値段) + 手数料`、
手数料は今の値段の 10%。値段が設定で変わらないので、いまは手数料だけ）を出す（`source = formula`）。
ゲームの 0（トラム・架線・トンネルの変更。rta150r）は 0 として出し、そのまま確定できる。
建て直しが通ったあと、`期待額 − max(提案の costs, 残高の減り)` を（0 未満にせず）
建設・道路の行に `makeJournalBookAssetCmd` で記帳する。ゲームの見積もりのときは、ふつう 0（ゲームが取った）。
本当の送信と見積もりは、同じ Context（プレイヤーと撤去の払い戻し refundableEntities）を持つ。それでもゲームが少なく取ったときは
その差を記帳し、ボタンの額 = 払った額にする（見積もりにも同じ払い戻しを付けるので、ふつうは差が出ない）。式の額のときは、式の額とゲームが取った額の大きい方を払う（ゲームが置き換えに取らない版では式の額を全部記帳する。取る版＝40460 では、ゲームの額がボタンの式の額を上回りうる）。
お金が無限（残高 nil）なら記帳しない。
断られたときは記帳せず、選んだ値（下書き）を残し、ゲームの理由の文をカードに出す。

### 読み方（読むだけ）

カードが、対象・下書き・最後の確定の結果が変わったときだけ GUI のセーブデータ
`road_tunnel_ramp.settings` に書き、guiUpdate の `rtr_menu_memory.script.lua` が
30 フレームごとに `mirror` へ写す。ゲームを変える命令を先に送る必要は無い:

```sh
python3 <Steam>/userdata/<your id>/3493540/local/mods/remote_probe_1/tools/tf3ctl.py \
  --owner <担当> eval 'return require("road_tunnel_ramp::/road_tunnel_ramp/settings_panel.lua").mirror'
```

| 項目 | 意味 |
|---|---|
| `entity` | カードを出している建設物の entity id |
| `kind` | `ramp` か `median` |
| `current` | 建っている値（`rtr_street`・`rtr_tram`・`rtr_tram_wire`・`rtr_tunnel`。ビルドと同じ初期値と丸め） |
| `draft` | 選んだがまだ確定していない値（建っている値と違う鍵だけ。空なら変更なし） |
| `writes` | 書いた回数（GUI の状態ができてから） |
| `price` / `source` | いまボタンに出している額と、その出どころ（`engine` ゲームの見積もり、`formula` 式の額、`none` 変更なし） |
| `last.ok` | 最後の確定が通ったか |
| `last.reason` | 通らなかった理由（ゲームの文。送れなかったときはパネルの文と例外の文） |
| `last.expected` / `last.source` | 確定で取ると決めた額（確定のときに聞き直した見積もり）と、その出どころ（`engine` / `formula`） |
| `last.formulaTotal` / `last.diff` / `last.fee` | 式の額と、その内訳（値段の差・手数料）。`source = engine` のときは使っていない |
| `last.oldCost` / `last.newCost` | MOD が計算した前後の値段 |
| `last.engineCost` / `last.engineDelta` | 提案の `costs` と、確定の前後の残高の差（ゲームが建て直しに取った額を見るため） |
| `last.booked` | MOD が記帳した額（二重に取らないよう、ゲームが取った分を引いた残り） |
| `last.entity` / `last.newEntity` | 確定した建設物と、建て直し後の `resultEntities[1]` |
| `last.year` / `last.changed` | 確定の年と、変えた鍵 |
| `last.guard` / `last.collisions` / `last.messages` / `last.critical` / `last.guardError` | 送る前の評価（`makeProposalData`）の判定: `send` 送った、`collision` 衝突の相手あり（`collisions` 件）かつ `errorState.messages` が空でない（`messages` 件。読めなければ相手ありだけで）ので送らなかった、`unbuildable` `errorState.critical` で送らなかった、`unknown` 評価できず今までどおり送った（理由が `guardError`。口の無い版・例外） |
| `error` | セーブデータが読めなかったとき、その文 |

ログ（`[road_tunnel_ramp] settings: …`、それぞれ 1 回だけ）: `read port could not start`（guiUpdate 側）、
`reading the construction failed`、`booking the charge failed`、`the rebuild could not be sent`、
`after the rebuild`、`writing the save data failed`、`the panel's plugin recipe was not registered`。
送る前の評価で断ったときは `settings: refused before sending: <collision|unbuildable>, rtr_street 3->1, entity <id>, collisions <n>, critical <bool>` を、建設物と組み合わせごとに 1 回。道路の種類を変えずに衝突で止めたとき（トラム・トンネルの種類・median）は、幅の文でなく「ゲームが受け付けない組み合わせ」の文を出す（`last.guard` は `collision` のまま）。

### 試験用イベント（確定ボタンの代わり）

確定ボタンは外から押せない（昼の e2e はクリックを送らず、tf3ctl にボタンの口が無い）ので、パネルの `react.onEvent` が試験用のイベントを聞く。値を選んで、確定ボタンと同じ関数（送る前の評価・道路種類の戻し・案内の行・読み出しの口・ログ・本当の送信）を通す。ふだんの遊びでは何も送らないので動かない。

```
tf3ctl window --entity <ランプの id>          # 先にウィンドウを開く（パネルが出ている間だけ聞く）
tf3ctl event road_tunnel_ramp.settings_confirm --param '{"entity":<id>,"rtr_street":1}'
tf3ctl event road_tunnel_ramp.settings_confirm --param '{"entity":<id>,"rtr_street":1,"rtr_tram":2}'
```

- param: `entity`（必須）と、`shown`（省略可。数。クリックしたボタンの額の代わり。確定で聞き直した額と違えば送らずに止まる。省略すると額では止めない）と、`rtr_street`・`rtr_tram`・`rtr_tram_wire`・`rtr_tunnel`（どれも省略可。数）。選ぶ順はパネルの行の順。建っている値を選ぶと、その欄は変更なし（クリックと同じ）。どれも無ければ、いまの下書きのまま確定する。
- 断るもの（何もしない。ログに 1 行）: param が無い・表でない、`entity` が無い、知らない鍵、数でない値、パネルが出さない値（道路種類 9、1969 年までのコンクリート、median の 1・2・3・8 以外）、ランプでない建設物。
- ウィンドウが閉じているとき: 聞くパネルが無いので、何も起きず、ログも出ない【ソース: base の `react.onEvent` はレシピの中でだけ登録できる、gui/main/react.lua 559–569、build 40460】。届いたかは `mirror.writes` と `last` が変わったかで見る。ほかの建設物のウィンドウが開いていても、`entity` が違えば何もしない（断りのログも出さない）。閉じたあと（アンマウントのあと）に登録が外れるかは未確認【推測】: 一度ウィンドウを閉じてから送り、`mirror.writes` が変わらないことを見る。建て直しの最中（`busy`）に送ると、選んだ値は下書きに残る（クリックと同じ）。
- ログ: `settings: test confirm: entity <id>, rtr_street 3->1: <結果>`。結果は `sent`・`stopped before sending: <collision|unbuildable>`・`nothing to confirm (<no change|side_streets|tunnel_year|not enough money>)`・`busy: a rebuild is in flight`・`not sent: <理由>`。断ったときは `settings: test confirm: refused: <理由>`。これらは同じ文でも毎回出る。

### e2e の項目（ゲームでは未確認【推測】）

1. ランプのウィンドウ（ランプ本体と、その下の地下トンネルをクリックしたとき）に「進入路の設定」のカードが出る。バニラの設定の一覧に道路種類・トラム線路・架線が出ない。ウィンドウの下の **設定**（Configure）ボタンはバニラの `empty_construction.tl` が条件なしで出し、`postConstructionModifiable` の params だけを並べるタブ 9 を開くので、いまは空のタブになるはず【ソース】。何が出るかを `frame` で残す（空なら、ボタンの扱いをユーザーと決める）。
2. 値を選ぶだけでは建て直さない: `mirror.draft` に値が入り、ランプの見た目と残高が変わらない。
3. 確定で 1 回だけ建て直す。`last.ok = true`、`last.engineCost`・`last.engineDelta` でゲームが置き換えに費用を取るかを読み、`last.booked` と残高の減りが合わせて `last.expected` になる（二重に取らない。ゲームの見積もりのときは `last.booked` がふつう 0）。`engineDelta` はクリックから応答までの残高の差なので、その間のほかの収支も入る。止めた（速度 0 の）ゲームで測る。
4. 断られる場面（ほかの建設物とぶつかる、など）で、カードに理由が出る、`last.ok = false`・`last.booked = 0`、ランプが元のまま、`draft` が残る。
5. 中央のランプで側道にぶつかる中央の道を選ぶと、ボタンが押せず、理由の行が出る。
6. 1969 年までのゲームでトンネルの行が岩だけ、1970 年からコンクリートが出る。
7. コンクリートのトンネルで、坑口が天蓋の下に収まり、地下トンネルの先に自分のトンネルをつなげる（高さは岩と同じ 10.55 m で計算している）。
8. 建て直しで entity id が変わったとき、開いたままのカードが動くか（閉じる・空になる・新しい id を読む）。`mirror.entity` と `last.newEntity` を記録する。
9. お金が足りないと「資金不足」の行が出てボタンが押せない。お金が無限（urbangames_no_costs）では記帳しない。
10. 送る前の評価で断る（rta150r の表の組み合わせ。印のランプ）: 町・小の 3→1（衝突）・3→7（建設不可）、町・大の 7→3（建設不可）で、確定しても何も送られない（ランプの entity id と残高が変わらない）、道路種類の欄が元に戻る、カードに案内の行が出る（`frame`）、`last.guard` が `collision` / `unbuildable`、ログに `refused before sending` の行。通る組み合わせ（3→5、6→7）は今までどおり建て直し、`last.guard = send`。断ったあと、案内の行が次のフレームでも残っていること（欄が元の値に戻った通知で消えない。2 回 `frame`）。木・建物の近くのランプで通る組み合わせが止められないこと（critical でなく、`last.messages` が 0 なら送る）。median（中央のランプ）でも同じに止まること。断ったあと、ほかの欄（トラムなど）を手で建っている値に戻すと案内の行が消えること。確定はクリックの代わりに下の試験用イベントで送る（ボタンと同じ関数を通る）。イベントで送った置き換えのあと、`last.ok`・`last.booked` が入り、次の送信が `busy` で断られないこと（外から届いたイベントの中で、命令の callback が返るかは未確認【推測】。返らなければ inFlight が残る）。

11. ボタンの額 = 残高の減り（3 つ以上の組み合わせ。印の町・小のランプ 3→5、町・中 6→7、トラムの変更 1→2、地下の 4→7 など rta150r の表から）: 値を選んだあと `mirror.price` が `source = engine` で、ボタンの額（`frame`）と同じ。確定（試験用イベント）の前後で、止めた（速度 0 の）ゲームの残高を読み、減った額が `mirror.price`（= `last.expected`）と一致する。`last.booked` は 0（ゲームが少なく取ったときは、その差）。トラムの変更はボタンが 0 で、残高が変わらない。値を選んでから確定までの間、描画のたびにエンジンに聞いていないこと（落ちない・重くならない。ログに評価の行は出ないので、`frame` を何度か撮ってゲームが落ちず、`mirror.price` が変わらないことで見る）。
12. 断る組み合わせ（3→1 など）を選んだとき、ボタンは式の額（`source = formula`）で、確定すると送らずに止まる（10 と同じ）。
13. 断りの案内の行（`rtr_settings_refused_width` / `_unbuildable`）が、文の切れ目（`\n`）で 2 行に分かれ、語の途中で折り返さない（日本語と英語で `frame`）。TextView が `\n` で改行するかは未確認【推測】（バニラの通知の文は `\n` を持つ【ソース】）。
14. ボタンの額と確定の額が違う場面: 値を選んだあと、年をまたぐ・隣に建物を建てるなどで額が変わってから確定すると、送らずに止まり（試験用イベントに `shown` = 選んだときの `mirror.price` を付けて送る。`last.shown` ≠ `last.expected`、案内の行）、ボタンが新しい額になり、もう一度の確定で送られて、残高の減り = 新しい額。作るのが難しければ、印のランプを建てた直後（撤去の払い戻しが効く間）と、しばらく後とで、ボタンの額が変わるか（refundables が見積もりに効くか）を読む。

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
| 1.3.0 より前のセーブを読み込むと、印の付いていないランプに印が付く（購読し直しと、読み込んだときの付け直し） | 読み込んだ直後（一時停止のまま）と速度 1 で数秒後の `placed_scan.lua` の `needing`、ログの `on load` の行が 1 行 |
| ゲームスクリプトの状態で `forEachEntityWithComponent` が建設物を並べる（GUI の状態では並べた） | ログに `constructions do not list` が無いこと |
| `subscribeToNoEvents` のあと同じ `update` で購読し直すと、購読が 3 つになる | 印の付け直しが進むこと（`needing` が減る）。購読そのものは読む口が無い |
| 印の建て直しが断られたとき（事前に聞かずに送る）、ゲームの画面にエラーが出ない | 断られたランプで `frame`、ログの「the replacement refused」の行 |
| 命令の callback の中からの state の書き込みが効く | 印が付いたとき・断られたときのどちらも、`rtr_tram` が 3 か 4 のランプで線路が選んだ側だけになること |
| 設定ウィンドウでの建て直しが通る（印の付いたランプ。全幅のランプは道路の種類、中央のランプはトラム線路と架線を変える） | 建て直しの後に `placed_read.lua` で `marked` が true のままで、`starts[].joined` に辺があること。建て直しが断られたときはゲームの画面にエラーが出る（`frame`）。建て直しは、設定ウィンドウと同じ形の置き換え（params を写して上書き → createProposalReplaceConstruction → makeWorldBuildProposalCmd(p,nil,false,true)。gui/gui/construction/construction.tl 1281–1296、build 40456）を `eval` で送って起こす（rtr130 の e2e と同じ送り方。~/tf3_research/mod_keeper/rtr130_20261208/REPORT.md）。その前後をこの表の口で読む |
| トラム線路の設定を変えた後の、手前の道路の線路 | `approach_lanes.lua` に手前の道路の辺（`starts[].joined`）と建設物の id を入れ、レーンごとの `TRAM` / `ELECTRIC_TRAM` を読む。README のとおり、なし→線路では線路は増えず、線路→なしでは残り、右か左にして両側に線路が残っていれば反対側だけ外れる |
| 中央のランプで、中央の道を側道にぶつからない道に変えると、擁壁ごと建て直し、側道と擁壁の間の地面が側道の高さのまま。狭めたときは、擁壁・笠石・壁高欄が手前の道路との継ぎ目から 3 m 奥で始まる。側道にぶつかる道を選ぶと建て直しは設置したときの中央のままで、ログに 1 行出る。設定ウィンドウの中央の道の表示は、選んだ値のまま残る（updateFn は保存される params を直せない【ソース】） | `placed_read.lua` の `rtr_street` と `rtr_placed_street`、建設物の辺の種類（中央の道の種類）、`frame`（擁壁・地面・傾斜地の手前の擁壁が手前の道路の脇のまま。狭めたときは継ぎ目から 3 m の範囲に擁壁・笠石・壁高欄が無いこと）、`grep -F '[road_tunnel_ramp] median: centre street'` の行 |
| 設定ウィンドウでの建て直しの後も、中央のランプの側道の地面と、プレイヤーがトラム線路ツールで敷いた側道の線路が残る | 中央のランプの側道の辺を `approach_lanes.lua` で建て直しの前後に読み、`TRAM` / `ELECTRIC_TRAM` が同じこと。地面は `frame`（印の建て直しは設置の直後に自動で走るので、ツールで敷くのはその後になる） |
