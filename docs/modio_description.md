# mod.io page text

The in-game uploader has no description field: paste this into the mod.io web page (or send it with the API's Edit Mod). The name and the summary are those of `_metadata/modinfo.json`.

**Summary:** Takes a street down into a road tunnel between retaining walls: the whole width, or only the centre with one-way side streets on top. / 道路を擁壁のあいだから地下へ下ろす。全幅か、中央だけ（側道は地上）。

## English

Two road constructions take a street underground in one placement, between concrete retaining walls with coping and a portal cover. Both are under **Roads > Road Constructions**. The bottom ends in a vanilla car tunnel (10–100 m, 30 m initially) that your own tunnel can connect to.

### Road Tunnel Approach: the whole street goes down

Snap it to the end of a street. It lays a flat approach street, the descent in an open trench, the portal with its cover and the tunnel stub, and cuts the terrain around it. The approach becomes an ordinary street once built, so your roads join it like any street.

- Street type: Small, Medium and Large Street, Small and Medium Country Road, One- and Two-Lane Highway (one-way), or two lanes for motor vehicles only (8 m, no sidewalks; this mod's own street).
- Only the flat approach keeps the sidewalks: the descent into the tunnel has the same lanes with narrow shoulders and no sidewalks, and the retaining walls take that width, so the ramp is no wider.
- Up to three streets side by side (a divided highway or 2+1 with the one-way highways).
- Tram track: none, both outer lanes, or only the right or left lane, with or without catenary, on the approach, the descent and the tunnel stub alike.
- Street type, tram track, catenary and the tunnel type (rock, or concrete from 1970) can be changed after placement in the **Approach settings** panel of the placed ramp's window. Nothing changes until you press **Confirm**, which shows the price: what the game charges for the rebuild, charged once. If the game refuses the rebuild, the panel says why and nothing is charged. Only the ramp itself is rebuilt; the flat approach is an ordinary street once built and keeps its street type; a Tram track change does not lay track there (lay it with the Tram Track Tool).
- Max grade in five steps, from Very gentle (10%) to Very steep (the shortest length the game accepts), and underground depth 13–25 m in 1 m steps, both in the bottom bar: the ramp length then follows by itself (Auto, the shortest length that keeps the grade for the depth, up to 400 m), or pick 40–100 m in the settings window; approach length 6–50 m, retaining wall 1.5 m (with a parapet) or 3.4 m, traffic side and direction.
- Portal cover length 12–24 m (18 m initially; it starts 6 m in front of the portal). The mod setting **Initial portal cover length** picks the value new ramps start on.
- On sloped ground the ramp keeps its flat-ground shape from the height of the point it snaps to, and the ground is cut or filled to it. The steepest grade and length of the settings and the tunnel floor's elevation and depth (to line up your own tunnel) are shown under the build cursor.

### Median Tunnel Approach: only the centre goes down

A tunnel approach across a whole town street leaves no street for houses to front. Here a two-lane centre goes down into the tunnel with the same walls, coping and cover, and a **one-way side street each side stays on the surface**, sidewalk outside, right against the coping. Placed on a four-lane street it is that street's 24 m across.

- Entry street: 2, 4 or 6 lanes (one lane in each side street with 2 and 4, two with 6).
- Centre street: two lanes for motor vehicles only (initial setting), Small Street, Country Road or One-Lane Highway.
- The side streets are as long as the walls and the portal cover together, so they follow the ramp length and depth. **Side street extension** (0–50 m, 3 m initially) runs them on in front of the walls, beside the approach street. Once built they are ordinary streets: the town builds houses on their outer side, none on the wall side. With a highway, a country road or the cars-only street in the centre they are country roads in look (white edge lines, no curb, a flat sidewalk), as the centre is.
- **You draw the fork and the merge yourself.** I wanted this to be one piece that joins a four-lane street cleanly at both ends. I tried every way I could find and the game would not have it. Sorry: this part is yours to draw. Nothing joins the side streets to the road: draw an S-curve from the road out to each side street's near end, and join their far ends back past the portal cover. The street menu has the one-lane side street for this: **Side street (one-way, one sidewalk)**, with the small streets, and **Side street (country, one-way, one sidewalk)**, with the country roads. Draw it the way its traffic runs and its sidewalk is on the right, the outside of the trench with right-hand traffic. (With entry 6 the side streets have two lanes; join them with an ordinary street.)
- Tram track, catenary, the centre street and the tunnel type can be changed after placement, as on the full-width ramp. The centre street can be changed to any street whose walls and copings stay off the side streets; if one would reach them, the panel says so and cannot confirm it. When it is narrowed, the ground freed beside the walls is graded from the copings up to the side streets, and the walls, copings and parapets start 3 m in from where the approach street meets the trench.
- Tram track on the side streets: after placement, the Tram Track Tool can lay a track on the side streets, on the lane next to the sidewalk, with or without catenary. The Tram track setting itself lays none there.
- Retaining wall, max grade, ramp length, approach length (30–50 m, room for the fork), depth, traffic side, traffic direction (highway centre) as on the full-width ramp.

### Notes

- Start a new game with this mod.
- Removing it from a save with placed ramps gives a warning: the ramps, the median's side streets, the streets with a tram track and the cars-only street are this mod's constructions and street types.
- Checked in the game with test tools: placing both constructions, cars on the centre and the side streets, the side streets' length, and the fork and the merge drawn with the menu's side street, and changing the settings of a placed ramp.

Credits: the ramp's shape (the descent's curve, the portal position, the retaining walls, their top, the portal cover and the terrain cut) follows Railway Tunnel Approach by Enivia (mod.io 6497196), rescaled for roads. Thank you, Enivia. The code and the wall meshes are this mod's own; the walls use the base game's light concrete.

License: MIT. Source code: https://github.com/hummer98/tpf3-road-tunnel-approach

## 日本語

道路を、コンクリートの擁壁・笠石・ポータル天蓋のあいだから地下へ下ろす建設物が2つ入っています。どちらも建設メニューの **道路 > 道路建設** にあります。底はバニラの自動車用トンネル（10〜100 m、初期設定 30 m）で終わり、自分で敷いたトンネルをつなげられます。

### 道路地下進入路：道路の全幅を下ろす

道路の端に接続して設置します。手前の平らな道路、掘り割りの下り坂、ポータルと天蓋、トンネルの端を建て、まわりの地形を掘り下げます。手前の道路は建設後ふつうの道路になるので、ほかの道路と同じようにつなげられます。

- 道路種類：街道（小・中・大）、田舎道（小・中）、一方通行の1車線・2車線高速道路、歩道なしの2車線の車専用（8 m。この MOD の道路）。
- 歩道が残るのは手前の平らな道路だけです。トンネルへの下り坂は、同じ車線に細い路肩が付いた歩道のない道路になり、その幅は擁壁にあてるので、ランプの幅は広がりません。
- 3本まで並べられます（一方通行の高速道路で、上下線のそろった道路や 2+1）。
- トラム線路：なし・各方向の外側の車線・右か左の車線だけ。架線のあり・なし。手前の道路・下り坂・底のトンネルの全部に通します。
- 道路種類・トラム線路・架線・トンネルの種類（岩、または 1970 年からコンクリート）は、設置した後でも、設置したランプのウィンドウの **進入路の設定** で変えられます。**確定** を押すまで何も変わらず、ボタンに費用が出ます（ゲームが建て直しにかける費用で、その額を 1 回だけ払います）。ゲームが建て直しを断ったときは、理由を出し、費用はかかりません。建て直すのはランプだけです。手前の平らな道路は建設後ふつうの道路で、道路の種類は残ります。トラム線路の設定を変えても手前の道路には線路が付かないので、トラム線路ツールで敷いてください。
- 最大勾配（非常にゆるい 10% から非常に急（ゲームが受け付ける最短の長さ）までの5段階）と地下深度 13〜25 m（1 m 刻み）を下のバーで選ぶと、ランプの長さが自動で決まります（深さに対してその勾配に収まる最短の長さ、最長 400 m）。設定ウィンドウで 40〜100 m を選ぶこともできます。手前の道路の長さ 6〜50 m、擁壁 1.5 m（壁高欄付き）か 3.4 m、通行区分、進行方向。
- ポータル天蓋の長さ 12〜24 m（初期設定 18 m。天蓋は坑口の 6 m 手前から始まります）。MOD の設定「天蓋の長さの初期値」で、新しく設置するときの値を選べます。
- 傾斜地でも、吸い付いた位置の高さから平らな地面と同じ形で建て、地面をそこまで削るか盛ります。いまの設定での最大勾配と長さ、トンネル底の標高と深さ（自分のトンネルの高さ合わせに）を、配置カーソルの下に出します。

### 道路中央の地下進入路：中央だけを下ろす

道路の全幅を地下へ下ろすと、建物が面する道がなくなります。こちらは2車線の中央の道だけを同じ擁壁・笠石・天蓋のあいだから地下へ下ろし、**両側に一方通行の側道を地上に残します**（歩道は外側、笠石のすぐ脇）。4車線の道に設置すると、全体の幅はその道と同じ 24 m です。

- 入口の道：2・4・6 車線（2 と 4 では側道が各1車線、6 では各2車線）。
- 中央の道：2車線の車専用（初期設定）、街道（小）、田舎道（小）、1車線高速道路。
- 側道は擁壁とポータル天蓋を合わせた長さで建ち、ランプの長さ・深さに合わせて伸び縮みします。建設後はふつうの道路になり、町は側道の外側に建物を建てます。擁壁の側には建ちません。中央が高速道路・田舎道・車専用のときは、中央と同じ田舎道の見た目（白い路肩の線、縁石なし、平らな歩道）になります。
- **分かれ目と合流は自分で引きます。**本当は、4車線の道の前後にそのままきれいにつながる、ひとまとまりの形にしたかったのですが、どうやってもできませんでした。すみませんが、ここは自分で引いてください。 側道はどこにもつながっていません。道路から各側道の手前の端へ S 字に道を引き、天蓋の先で遠い端どうしを道路に戻してください。そのための1車線の側道が、道路のメニューにあります：「街道（小）」の並びの **側道（片側歩道の一方通行）** と、「田舎道」の並びの **側道（田舎道・片側歩道の一方通行）**。車の進む向きに引くと歩道が右に来て、右側通行では掘り割りの外側になります（入口 6 の側道は2車線なので、ふつうの道路でつないでください）。
- トラム線路・架線・中央の道・トンネルの種類は、全幅のものと同じく、設置した後でも変えられます。中央の道は、擁壁と笠石が側道にぶつからない道なら、どれにでも変えられます。側道にぶつかる道を選んだときは、パネルが理由を出し、確定できません。狭めると、擁壁の脇に空いた地面は、笠石の脇から側道の高さまでならし、擁壁・笠石・壁高欄は手前の道路との継ぎ目から 3 m 奥で始まります。
- 側道のトラム線路：設置した後で、トラム線路ツールで側道に線路を敷けます。線路は歩道の隣の車線に付き、架線のあり・なしを選べます。トラム線路の設定では、側道に線路は付きません。
- 擁壁・最大勾配・ランプの長さ・手前の道路の長さ（30〜50 m。分かれ目を引く余地）・地下深度・通行区分・進行方向（中央が高速道路のとき）は、全幅のものと同じです。

### 注意

- 新しいゲームで始めてください。
- ランプを設置したセーブからこの MOD を外すと警告が出ます。ランプ、中央の地下進入路の側道、トラムの線路付きの道路、車専用の道路は、この MOD の建設物と道路だからです。
- ゲームで（試験用のツールで）確認したもの：2つの建設物を設置できること、中央と側道を車が通ること、側道の長さ、メニューの側道で分かれ目と合流を引けること、設置したランプの設定の変更。

クレジット：ランプの形（降り方の曲線、ポータルの位置、擁壁、笠石、ポータル天蓋、地形の掘り下げ）は Enivia さんの Railway Tunnel Approach（mod.io 6497196）にならって道路向けに作り直しました。Enivia さん、ありがとうございます。コードと擁壁のメッシュはこの MOD のもので、擁壁の素材はバニラの明るいコンクリートを使います。

ライセンス：MIT。ソースコード：https://github.com/hummer98/tpf3-road-tunnel-approach
