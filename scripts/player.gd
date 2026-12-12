extends CharacterBody3D
# プレイヤー: 移動・針投げ・シャボン玉による状態異常のすべて

const FX = preload("res://scripts/fx.gd")
const NeedleScript = preload("res://scripts/needle.gd")
const SkinLoader = preload("res://scripts/skin_loader.gd")
const Motion = preload("res://scripts/motion.gd")
const Clips = preload("res://scripts/clips.gd")
const Fit = preload("res://scripts/fit.gd")
const FaceBook = preload("res://scripts/face_book.gd")
const Lang = preload("res://scripts/lang.gd")
const WaterLook = preload("res://scripts/water_look.gd")

const SPEED := 6.5
const JUMP_V := 8.6
const GRAVITY := 21.0
const MAX_BINDS := 4
const BIND_DUR := 9.0
const LIMB_NAMES := ["右手", "左手", "右足", "左足"]   # limb_t の並び (arm_r, arm_l, leg_r, leg_l)
const DRAIN := 5.0
const CAP_TINT := Color(0.85, 0.95, 1.0)
const STATUS_NAMES := {"heavy": "鈍足", "confuse": "混乱", "float": "浮遊", "blind": "泡視界", "shrink": "縮小", "hiccup": "しゃっくり", "dark": "暗闇", "allure": "泡魅了",
	"sticky": "粘着", "hypno": "催眠", "sleep": "昏睡 (動けない)", "gum": "フーセンガム", "sleepy": "眠気", "doze": "うとうと催眠"}
const STATUS_DUR := {"heavy": 6.0, "confuse": 5.0, "float": 6.0, "blind": 6.0, "shrink": 7.0, "hiccup": 7.0, "dark": 7.0, "allure": 9.0,
	"sticky": 8.0, "hypno": 9.0, "sleep": 2.6, "gum": 18.0, "sleepy": 20.0, "doze": 7.0}
# 時間がたつと別のことが起きる状態 (泡がくっついている時間のオプションでは変えない / 重ねて延ばさない)
const FIXED_STATUS := ["sleep", "gum", "sleepy", "doze"]
# フーセンガムの呪い (偽宝箱から): 口のガムがゆっくりふくらみ、GUM_DUR 秒たつと全身を包みこむ。
#  GUM_POP_AT を超えて大きくなったあとに敵の攻撃を受けると、ガムが割れて呪いが解ける (その攻撃は受けない)
const GUM_POP_AT := 0.45
const GUM_COLOR := Color(1.0, 0.55, 0.78)
const GUM_MAX_R := 0.95        # ふくらみきったときの半径 (プレイヤーの背丈ほど)
const NOSE_MAX_R := 0.95       # 鼻ちょうちんも同じ
const GUM_CAP_POWER := 22.0
# 眠気 (泡羊の眠気シャボン): SLEEPY_NEED 個を、最初の 1 個から STATUS_DUR["sleepy"] 秒のうちに受けると、
#  強化された催眠「うとうと催眠」になる。鼻ちょうちんがゆっくりふくらみ、うとうと催眠が終わると大きな鼻ちょうちんに取りこまれる
const SLEEPY_NEED := 3
const DOZE_SLOW := 0.7         # うとうと催眠中の歩く速さ
const DOZE_CAP_POWER := 24.0
const ALLURE_DRAIN := 2.6      # 泡魅了中に閉じ込められると、気力の減りがこの倍率になる
const ALLURE_EXTEND := 2.0     # 泡魅了中に受けた、ほかの泡の効果 (状態異常・手錠・足かせ) の時間の倍率
const EXTEND_CAP := 30.0       # 延ばした効果時間の上限 (秒)。オプションで最初から長くしてあるときは、そのまま
const HYPNO_DECAY := 2.6       # 催眠中に閉じ込められると、連打ゲージの戻りがこの倍率で速くなる
const PULL_IMMUNE := 3.5       # シャボン玉から抜け出したあと、竜巻や噴出孔に吸い込まれない時間
const NEEDLE_MAX := 4          # 一度に連続で投げられる針の数
const REMEDY_MAX := 3          # 「泡ほどきの香水」を持てる数
const NEEDLE_REGEN := 0.8      # 針が1本戻るまでの秒数
const FACE_SPEED := 4.5        # 表情が移り変わる速さ (1 秒あたり)
const BLINK_GAP := [2.2, 5.0]  # まばたきの間隔 (秒)
const BLINK_LEN := 0.16        # まばたき 1 回の長さ
const STATUS_MSG := {
	"heavy": "青い泡がまとわりつく… 体が重い!【鈍足】",
	"confuse": "ピンクの泡がはじけた… 方向感覚がおかしい!【混乱】",
	"float": "緑の泡に包まれて体がふわりと浮いた… 足もとがふわふわ滑る!【浮遊】",
	"blind": "頭がシャボン玉にすっぽり覆われた!【泡視界】",
	"shrink": "紫の泡で体が縮んでしまった! 針も小さくなって、効きが弱い…【縮小】",
	"hiccup": "赤い泡を吸いこんだ… ひっく! 勝手に体が跳ねる!【しゃっくり】",
	"dark": "黒い泡がはじけて、あたりが真っ暗に!【暗闇】",
	"allure": "甘い香りの泡… 頭がぼうっとする… シャボン玉に包まれると気力がどんどん減る!【泡魅了】",
	"sticky": "とろりとした泡が手足と体にぺたりと貼りついた… ダッシュもジャンプも鈍い!【粘着】",
	"hypno": "藤色の泡がはじけて、まぶたが重い… 閉じ込められると抜け出しにくい!【催眠】",
	"sleep": "催眠ガスを吸いこんでしまった… 体が動かない…!【昏睡】",
	"gum": "口にフーセンガムがべったり貼りついた! 少しずつふくらんでいく… 【フーセンガム】",
	"doze": "まぶたがとろんと落ちてきた… 鼻ちょうちんがふくらんでいく…【うとうと催眠】",
}
# 浮遊: 当たり判定は床につけたまま、見た目だけをゆっくり浮き沈みさせる (床の罠は普通に踏む)
# 連打のゲージ (閉じ込め以外: 丸呑み・挟まれ・足とり) は、時間がかかるほど 1 回の連打が効きにくくなる (1 秒あたり MASH_FADE ずつ。下限 MASH_MIN)
const MASH_FADE := 0.07
const MASH_MIN := 0.3
const TOUCH_MASH := 1.6          # スマホは指で叩くので、パソコンほど速く連打できない。1 回の効きめをこの倍にする
const HAND_SLOW := 2.0           # 利き手だけが泡に包まれているとき、針の連射の間隔と投げる動きの長さにかける倍率 (オプション "handed")
const FLY_V := 7.0              # ギャラリーの空中飛行の上り下りの速さ
const POOL_SPRING := 14.5         # 泡だまりの上でジャンプすると、床まで届くバネ (ギャラリーの「戻さない」)
const FLOAT_G := 4.0           # 浮遊中の重力 (跳んでも落ちても、ゆっくり)
const FLOAT_ACCEL := 5.0       # 浮遊中の加速 (床でもつるつる滑る)
const FLOAT_LEGS_G := 2.4      # 浮遊 + 足の泡玉: 落ちていくときだけ、もっとゆっくり (跳ぶ高さは変わらない)
# 踏ん張りのきかなさ。「いまの最高速から止まるまでの秒数」で決める (遅く歩いていても、同じ時間だけ滑る)
const FOOT_STOP := 0.35        # 足の泡玉: 止まるとき少しだけ滑る
const FOOT_FLOAT_STOP := 2.1   # 足の泡玉 + 浮遊: 長く滑る (およそ 3m。手もグローブならおよそ 2m)
const FOOT_FLOAT_START := 0.9  # 同じく、最高速になるまでの秒数 (動き出しももたつく)
const HEAVY_FLOAT_STOP := 0.3  # 鈍足 + 浮遊: 体が重いので、浮いていてもすぐ止まれる
const HEAVY_FLOAT_LIFT := 0.4  # 鈍足のときの浮き上がりの高さ (いつもの何倍か)
const DRAIN_PCT_MAX := 500     # オプションの「閉じ込め中の気力の減り」の上限 (%)
const SWALLOW_MASH := 0.12     # 巨大泡スライムの中で連打すると、1回ごとに吐き出されるのが早まる秒数
const SWALLOW_MIN := 2.0       # どれだけ連打しても、この秒数は中にいる
const FLOAT_LOW := 0.15        # 見た目が床から浮く高さ (いちばん低いとき)
const FLOAT_HIGH := 0.45       # 同じく、いちばん高いとき
const FLOAT_PERIOD := 3.0      # 浮き沈み 1 回の秒数
const STICK_FOREVER := 999       # オプションの「泡がくっついている時間」がこれ以上なら消えない
const FOREVER_T := 1.0e9
const OPT_STD := {"stick_time": 0, "film": 1, "drain_pct": 100, "stack": 0, "slime_hold": 0, "meter": 0, "water_look": 0,
	"squeeze_time": 0, "squeeze_input": 0, "drop_style": 0, "slime_ring": 0, "wall_wait": 8}
const CRAMP_SPEED := 1.8         # 泡壁の細道を横歩きする速さ
# ふわふわ運ばれる (転がされる以外で、泡に包まれて元の場所へ戻るとき)
const DRIFT_START := 1.1         # この秒数をかけて、ふんわり動き出す
const DRIFT_BRAKE := 2.2         # 着く場所のこれだけ手前から、そっと速さを落とす (m)
const DRIFT_FADE := 1.6          # 出発と到着のこの距離の間は、揺れを小さくする (m)
const DRIFT_SWAY := 0.24         # 左右の揺れ (m)
const DRIFT_BOB := 0.22          # 上下の揺れ (m)
const DRIFT_FOLLOW := 7.0        # 小さいほど、ゆったり遅れてついていく
const DRIFT_SETTLE := 0.9        # 着いたあと、ふわっと落ち着くまでの長くても秒数
const SWALLOW_POWER := 14.0      # 自動で吐き出さない設定のとき、中から抜け出すのに必要な連打の量 (膜のかたさで変わる)
const CONFUSE_Y := 1.96            # 混乱の泡が回る高さ
const CONFUSE_MARK_T := 2.4        # 「?」1 つぶんの周期 (秒)
const RING_Y := 0.9              # 浮遊の浮き輪の高さ (標準の体の腰。モデルでは足の付け根に合わせる)
const BATH_CLING := 2.4          # 泡風呂の中を歩くと、この秒数ごとに泡がひとつくっつく
const STRUGGLE_ACTIONS := ["jump", "attack", "move_l", "move_r", "move_f", "move_b"]
const CAM_MIN := 1.4             # マウスホイールで寄れる一番近い距離
const CAM_MAX := 12.0            # 一番遠い距離

# 待機・歩き・もがきの動きは motion.gd の表 (オプションの「モーションの設定」で変えられる。いまの値は motion)

var game
var hp := 100.0
var max_hp := 100.0
var keys := 0
var charms := 1
var remedies := 0                # 持っている「泡ほどきの香水」の数
var remedy_wait := 0.0           # 置き直された直後は香水を受けつけない (ポーズの R が、そのまま伝わらないように)
var invuln := 0.0
var frozen := false

var captured := false
var cap_strength := 0.0
var cap_base := 0.0
var cap_progress := 0.0
var cap_time := 0.0
var cap_drift := Vector3.ZERO
var cap_drift_t := 0.0
var cap_pulse := 0.0
var squeak_cd := 0.0
# 運ばれる泡 / 帰還の泡
var carry_path: Array = []
var carry_speed := 6.0
var carry_after := 10.0
var carry_roll := false
var carry_base := Vector3.ZERO    # ふわふわ運ばれるとき、揺れを足す前の位置 (道のりの上)
var carry_t := 0.0                # 運ばれはじめてからの秒数
var carry_gone := 0.0             # 進んだ道のり
var carry_settle := 0.0
var return_t := 0.0
var return_max := 0.0

var limb_t: Array[float] = [0.0, 0.0, 0.0, 0.0]   # 泡の手錠・足かせの残り時間 (右手, 左手, 右足, 左足)
var status: Dictionary = {}
var pull_immune := 0.0          # 竜巻・噴出孔の吸い込みを受けない残り時間
var gas_immune := 0.0
var sticky_cd := 0.0
var land_stick := 0.0           # 粘着: 着地したあと足がねばつく時間
var snare_age := 0.0             # 足とりにあってからの秒数 (長いほど連打が効きにくい)
var snare_t := 0.0              # 触手に足をとらえられている残り時間 (ほとんど動けない。連打でほどける)
var snare_by = null             # とらえている触手 (pit_tentacle.gd)
var land_msg_cd := 0.0
var pad_v := 0.0                # 跳ねるシャボン玉に乗ったときの跳ね上がり
var first_person := false
var foam_t := 0.0
var needle_cd := 0.0
var tiny_msg_cd := 0.0          # 小さな針が弾かれたときの説明を、続けて出さないための時間
var needles := NEEDLE_MAX
var needle_regen := 0.0
var dash_cd := 0.0
var dash_t := 0.0
var dash_dir := Vector3.ZERO
var knock_t := 0.0
var hic_t := 1.0
var float_t := 0.0              # 浮遊の浮き沈みの時間
var float_blend := 0.0          # 浮遊の見た目の効き具合 (0〜1。かかる・切れるときになめらかに)
var float_y := 0.0              # 見た目が浮いている高さ
var yaw := 0.0
var pitch := -0.3
var face_yaw := 0.0
var walk_phase := 0.0
var throw_t := 0.0
var throw_len := 0.2            # いまの投げる動きの全体の長さ (throw_t はこれから 0 へ減る)
var size_scale := 1.0
var swallowed := false          # 巨大泡スライムの中にいる (captured も true になる)
var swallower: Node3D = null
var swallow_t := 0.0            # 吐き出されるまでの残り秒
var swallow_total := 1.0
var ride = null                  # 巡回の回廊のシャボン玉に転がされている (bubble_loop.gd。captured も true になる)
var squeeze = null               # 膜に挟まれている (squeeze.gd。captured も true になる)
var cramped = null               # 泡壁の細道を横歩き中 (squeeze_way.gd。cramp_axis の向きにだけ進める)
var cramp_axis := Vector3.FORWARD
var cramp_center := Vector3.ZERO
var lie_blend := 0.0             # 押し倒されて寝ている度合い (0〜1)
var bath_t := 0.0
var splash_t := 0.0
var photo_hidden := false        # 撮影: 自分の体を隠す
var heavy_bits: Array = []       # 鈍足: 足にまとわりつく細かい泡
var heavy_floor: Array = []      # 鈍足: 足もとの床の細かい泡
var heavy_drop_t := 0.0
var float_ring: Node3D           # 浮遊: 胴を一周する浮き輪の泡
var ring_k := 0.0
var ring_h := RING_Y
var cling: Array = []            # 脱出したあと、しばらく体に残る小さな泡 (見た目だけ) [{node, life, size}]
var air_t := 0.0
var last_safe := Vector3.ZERO
var ext_vel := Vector3.ZERO     # 風・吸い込みなど外からの力 (毎フレーム足される)
var spread_t := 0.0             # 散弾針の残り時間
var shield := 0                 # 泡の盾 (シャボン玉を1回はじく)
var ramp_msg_cd := 0.0
var shield_bubble: MeshInstance3D

var cam_pivot: Node3D
var cam_arm: SpringArm3D
var camera: Camera3D
var tilt: Node3D
var model: Node3D
var arm_l: Node3D
var arm_r: Node3D
var leg_l: Node3D
var leg_r: Node3D
# モデル (skins) 用の関節。標準の体には見た目がない
var joints: Dictionary = {}     # "elbow_r" "elbow_l" "knee_r" "knee_l" "spine" "head" -> Node3D
var cam_dist := 5.0
var cap_bubble: MeshInstance3D
var cap_mat: ShaderMaterial
var cap_tint := CAP_TINT        # いまの閉じ込めの泡の色 (水の泡の見た目のときは、描くときに水色にする)
var cap_tint_amount := 0.12
var water: Node3D               # 水の泡の見た目 (water_look.gd)
var bind_bubbles: Array = []
var leg_ball: MeshInstance3D
var sticky_bits: Array = []
var hypno_ring: Node3D
var confuse_fx: Node3D           # 混乱: 頭の上をくるくる回る小さな泡
var confuse_marks: Array = []    # 混乱: ときどき出ては消える「?」
var confuse_bubs: Array = []     # 混乱: 回る小さな泡 (泡のあわせ方の、1 つ 1 つの調整用)
var fit_extra_nodes: Dictionary = {}   # 泡のあわせ方で足した泡 {泡の種類: [MeshInstance3D]}
var fit_look_sig := ""                 # 色と足した泡の、いまの状態 (変わったら作り直す)
var confuse_t := 0.0
var ban_free := false            # いま受ける泡は、出禁の設定を受けない (見本の泡・撮影用)
var fly_mode := false             # 空中飛行 (F3。ギャラリーと、部屋づくりの「試しに遊ぶ」だけ。重力なし・穴の上でも落ちない)
var pin_at := Vector3.INF         # 包まれたまま、宙のこの点にとどめられる (アルラウネの天井の花の中。連打で割れば抜けられる)
var air_hold_y := INF             # 穴の上で包まれて浮かんでいる高さ (ゲームオーバーの姿・空中飛行)
var ending_hold := false          # ゲームオーバーの部屋: いまの包まれ方からは抜け出せない (もがくと揺れるだけ)
var swept := false                # 泡の大塔の天井に包まれた: てっぺんへ戻るまで抜け出せない
var sweep_hp := 0.0
var sleep_bubbles: Array = []
var head_bubble: MeshInstance3D
var gum_bubble: MeshInstance3D     # フーセンガム: 口からふくらむ泡
var nose_bubble: MeshInstance3D    # うとうと催眠: 鼻ちょうちん
var gum_total := 1.0               # ガムをつけられたときの、包まれるまでの秒数
var doze_total := 1.0
var doze_asleep := false           # 鼻ちょうちんに包まれて眠っている (もがくと起きる。表情だけ)
var sleepy_n := 0                  # 受けた眠気の数
var gum_t := 0.0                   # ふくらむ音の間隔
var allure_ring: Node3D
var lantern: OmniLight3D
# 好きなキャラクターのモデル (skins フォルダ)
var body_meshes: Array = []
var skin_root: Node3D
var skin_base := Vector3.ZERO     # スキンをつけたときの位置 (モーション設定の「中心の位置」のずれは、これに足す)
var skin_info: Dictionary = {}    # 画面に出る姿の足もとの中心と身長 (skin_box_info() が測って覚える)
var pin_cam := 0.0                # 天井の花に閉じ込められている間、カメラを花より下げる割合
var hip_local := Vector3.INF      # 腰の骨の位置 (skin_root の中。浮き輪の高さに使う)
var skin_sk: Skeleton3D
var skin_rig: Array = []
var skin_path := ""
var face: RefCounted = null     # 表情を動かすしくみ (face_rig.gd。表情のないモデルは null)
var face_set: Dictionary = {}   # このキャラクターの表情の設定 (face_book.gd)
var face_now: Dictionary = {}   # いま反映している表情
var face_override = null        # 表情の設定画面のプレビュー用: これがあれば、場面に関係なくこの表情にする
var situation_override := ""    # 場面を決め打ちする (ゲームオーバーの部屋・設定画面)
var blink_wait := 3.0
var blink_t := 0.0
var clips: Dictionary = Clips.empty_set()       # いまのキャラクターの、タイムラインの動き (clips.gd)
var clip_body := Vector3.ZERO                  # クリップの、体全体の傾きと高さ (使っている間だけ 0 でなくなる)
var clip_lift := 0.0
var motion: Dictionary = Motion.defaults()   # いまのキャラクターの動き (motion.gd)
var fit: Dictionary = Fit.defaults()         # いまのキャラクターの、モデルの大きさと泡のあわせ方 (fit.gd)


func _ready() -> void:
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(46.0)
	collision_mask = 1 | 2 | 4   # 2: 魔女の置く泡の壁など / 4: 泡の大塔のすり抜け足場 (どちらもカメラはすり抜ける)
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.7
	col.shape = cap
	col.position.y = 0.85
	add_child(col)
	_build_model()
	_build_camera()


# ---- 泡のあわせ方 (fit.gd): 泡の大きさ・位置・動きの係数 ----

func fsz(group: String) -> float:
	return float(fit["groups"][group]["size"])


func fmv(group: String) -> float:
	return float(fit["groups"][group]["move"])


# 標準の位置からのずれ (その部品がある空間の向き。モデルは -Z が正面)。side = 左右にある泡は、左が -1
func fpos(group: String, side: float = 1.0) -> Vector3:
	var g: Dictionary = fit["groups"][group]
	return Vector3(float(g["x"]) * side, float(g["y"]), -float(g["z"]))


# ---- 泡のあわせ方: 1 つ 1 つの泡の調整・色・足した泡 (fit.gd) ----

# 1 つ 1 つ調整できる泡の部品 (番号は Fit.PART_COUNT)
func fit_part_nodes(group: String) -> Array:
	match group:
		"wrist":
			return [bind_bubbles[0], bind_bubbles[1]]
		"ankle":
			return [bind_bubbles[2], bind_bubbles[3]]
		"legball":
			return [leg_ball]
		"sticky":
			return sticky_bits
		"heavy":
			return heavy_bits + heavy_floor
		"hypno":
			return hypno_ring.get_children()
		"confuse":
			return confuse_bubs
		"sleep":
			return sleep_bubbles
	return []


# 色を変える対象 (種類ぜんぶの泡)
func _fit_group_roots(group: String) -> Array:
	match group:
		"ring":
			return [float_ring]
		"head":
			return [head_bubble]
		"confuse":
			return [confuse_fx]
		"hypno":
			return [hypno_ring]
		"allure":
			return [allure_ring]
		"gum":
			return [gum_bubble]
		"nose":
			return [nose_bubble]
		"cap":
			return [cap_bubble]
	return fit_part_nodes(group)


# その種類の泡が、いま体についているか (足した泡も、そのときだけ出す)
func _fit_group_on(group: String) -> bool:
	var list := _fit_group_roots(group)
	if group == "wrist" or group == "ankle":
		for n in list:
			if (n as Node3D).visible:
				return true
		return false
	return not list.is_empty() and (list[0] as Node3D).visible


# 足した泡の見た目 (種類) と、つける先
const FIT_EXTRA_KIND := {"wrist": "bind", "wristb": "bind", "ankle": "bind", "legball": "bind", "sticky": "sticky", "heavy": "heavy", "ring": "float", "head": "blind",
	"confuse": "confuse", "hypno": "hypno", "allure": "allure", "sleep": "hypno", "gum": "gum", "nose": "sleepy", "cap": "capture"}


func _fit_extra_parent(group: String, at: String) -> Node3D:
	match at:
		"arm_r":
			return arm_r
		"arm_l":
			return arm_l
		"leg_r":
			return leg_r
		"leg_l":
			return leg_l
	if group == "cap":
		return self
	if group == "gum" or group == "nose":
		return tilt
	return model


# 泡のノードの色を変える (null なら元の色にもどす)。子の泡も含める
func _tint_bubbles(root: Node, c) -> void:
	var list: Array = []
	if root is MeshInstance3D:
		list.append(root)
	list.append_array(root.find_children("*", "MeshInstance3D", true, false))
	for mi in list:
		var m = (mi as MeshInstance3D).material_override
		if not (m is ShaderMaterial):
			continue
		var cur = (m as ShaderMaterial).get_shader_parameter("tint")
		if not (cur is Color):
			continue
		if not (mi as Node).has_meta("tint0"):
			(mi as Node).set_meta("tint0", cur)
		(m as ShaderMaterial).set_shader_parameter("tint", (mi as Node).get_meta("tint0") if c == null else c)


func _apply_fit_look(delta: float) -> void:
	# 色と足した泡は、設定が変わったときだけ作り直す
	var sig := Fit.look_sig(fit)
	if sig != fit_look_sig:
		fit_look_sig = sig
		for grp in fit_extra_nodes:
			for n in fit_extra_nodes[grp]:
				if is_instance_valid(n):
					(n as Node).queue_free()
		fit_extra_nodes.clear()
		for group in Fit.GROUPS:
			var g: Dictionary = fit["groups"][group]
			var gc = Fit.color_of(String(g["color"]))
			if group != "cap":
				for root in _fit_group_roots(group):
					_tint_bubbles(root, gc)
			var parts: Dictionary = g["parts"]
			var nodes := fit_part_nodes(group)
			for i in nodes.size():
				var pd = parts.get(str(i))
				var pc = Fit.color_of(String(pd["color"])) if pd != null else null
				if pc != null or pd != null:
					_tint_bubbles(nodes[i], pc if pc != null else gc)
			var made: Array = []
			for ex in g["extras"]:
				var b := FX.kind_bubble(FIT_EXTRA_KIND[group], 0.1)
				b.visible = false
				b.set_meta("r0", 1.0)
				var ec = Fit.color_of(String(ex["color"]))
				if ec != null or gc != null:
					_tint_bubbles(b, ec if ec != null else gc)
				var par := _fit_extra_parent(group, String(ex["at"]))
				par.add_child(b)
				made.append(b)
			if not made.is_empty():
				fit_extra_nodes[group] = made
	var tt := Time.get_ticks_msec() * 0.001
	for group in Fit.GROUPS:
		var g: Dictionary = fit["groups"][group]
		# 閉じ込めの泡の色は、閉じ込められるたびに決まるので、そのつど上書きする
		if group == "cap" and captured:
			var cc = Fit.color_of(String(g["color"]))
			if cc != null:
				cap_mat.set_shader_parameter("tint", cc)
		var parts: Dictionary = g["parts"]
		if group in Fit.PART_COUNT:
			var nodes := fit_part_nodes(group)
			var fixed: bool = group == "hypno" or group == "confuse"
			for i in nodes.size():
				var n: Node3D = nodes[i]
				if fixed and not n.has_meta("fit_base"):
					n.set_meta("fit_base", [n.position, n.scale])
				var pd = parts.get(str(i))
				if fixed:
					var base: Array = n.get_meta("fit_base")
					n.position = base[0] + (Vector3(pd["x"], pd["y"], -float(pd["z"])) if pd != null else Vector3.ZERO)
					n.scale = base[1] * (float(pd["size"]) if pd != null else 1.0)
				elif pd != null and n.visible:
					n.position += Vector3(pd["x"], pd["y"], -float(pd["z"]))
					n.scale *= float(pd["size"])
				if pd != null and pd["hide"]:
					n.visible = false
		# 足した泡
		var extras: Array = g["extras"]
		if fit_extra_nodes.has(group):
			var on := _fit_group_on(group)
			var mv := fmv(group)
			var nodes2: Array = fit_extra_nodes[group]
			for i in mini(nodes2.size(), extras.size()):
				var b: MeshInstance3D = nodes2[i]
				b.visible = on
				if on:
					var ex: Dictionary = extras[i]
					b.position = Vector3(ex["x"], ex["y"], -float(ex["z"]))
					b.scale = Vector3.ONE * float(ex["r"]) * fsz(group) * (1.0 + sin(tt * 3.1 * mv + i * 1.7) * 0.06 * mv)


# 閉じ込めの泡の半径
func cap_r() -> float:
	return 1.3 * fsz("cap")


func _cap_at(y: float) -> Vector3:
	var o := fpos("cap")
	return Vector3(o.x, y + o.y, o.z)


func _build_model() -> void:
	var skin := FX.mat(Color(1.0, 0.86, 0.76), 0.7)
	var tunic := FX.mat(Color(0.22, 0.62, 0.78), 0.7)
	var tunic2 := FX.mat(Color(0.16, 0.45, 0.62), 0.7)
	var hair := FX.mat(Color(0.5, 0.28, 0.16), 0.6)
	var dark := FX.mat(Color(0.2, 0.17, 0.22), 0.8)
	var red := FX.mat(Color(0.9, 0.25, 0.3), 0.7)
	var brown := FX.mat(Color(0.4, 0.26, 0.15), 0.8)
	var eye := FX.mat(Color(0.08, 0.06, 0.12), 0.3)

	tilt = Node3D.new()
	tilt.position.y = 0.95
	add_child(tilt)
	model = Node3D.new()
	model.position.y = -0.95
	tilt.add_child(model)

	FX.mesh(model, FX.capsule(0.23, 0.72), tunic, Vector3(0, 1.03, 0))
	FX.mesh(model, FX.cyl(0.22, 0.32, 0.3, 12), tunic2, Vector3(0, 0.72, 0))
	FX.mesh(model, FX.cyl(0.245, 0.245, 0.07, 12), brown, Vector3(0, 0.88, 0))
	FX.mesh(model, FX.sphere(0.23), skin, Vector3(0, 1.56, 0))
	FX.mesh(model, FX.sphere(0.245), hair, Vector3(0, 1.6, 0.045))
	FX.mesh(model, FX.sphere(0.11), hair, Vector3(0, 1.52, 0.28))
	FX.mesh(model, FX.sphere(0.035, 8), eye, Vector3(0.085, 1.57, -0.205))
	FX.mesh(model, FX.sphere(0.035, 8), eye, Vector3(-0.085, 1.57, -0.205))
	FX.mesh(model, FX.torus(0.15, 0.25), red, Vector3(0, 1.36, 0), Vector3.ZERO, Vector3(1, 0.8, 1))
	FX.mesh(model, FX.box(Vector3(0.5, 0.75, 0.04)), red, Vector3(0, 0.98, 0.27), Vector3(0.15, 0, 0))

	arm_r = _limb(Vector3(0.31, 1.3, 0), 0.075, 0.55, tunic, skin, false)
	arm_l = _limb(Vector3(-0.31, 1.3, 0), 0.075, 0.55, tunic, skin, false)
	leg_r = _limb(Vector3(0.12, 0.72, 0), 0.095, 0.7, dark, brown, true)
	leg_l = _limb(Vector3(-0.12, 0.72, 0), 0.095, 0.7, dark, brown, true)
	# ここまでが標準の体 (モデルを読み込んだら隠す)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		body_meshes.append(mi)

	for jn in ["elbow_r", "elbow_l", "knee_r", "knee_l", "spine", "head"]:
		var j := Node3D.new()
		j.name = jn
		model.add_child(j)
		joints[jn] = j
	# 泡の手錠・足かせ (手首・足首にくっつく水色の泡)
	for limb in [arm_r, arm_l, leg_r, leg_l]:
		var is_leg: bool = limb == leg_r or limb == leg_l
		var b := FX.kind_bubble("bind", 0.24)
		b.position = Vector3(0, -0.62 if is_leg else -0.52, 0)
		b.visible = false
		b.set_meta("fit_pos", b.position)
		limb.add_child(b)
		bind_bubbles.append(b)
		# 粘着: ひじ・ひざと手首・足首に、クリーム色のねばつく泡がぺたりと貼りつく
		for k in 2:
			var sb := FX.kind_bubble("sticky", 0.15 if k == 0 else 0.19)
			sb.position = Vector3(0.03 if k == 0 else -0.02, (-0.32 if k == 0 else -0.6) if is_leg else (-0.26 if k == 0 else -0.5), 0.02)
			sb.visible = false
			sb.set_meta("fit_pos", sb.position)
			limb.add_child(sb)
			sticky_bits.append(sb)
	# 粘着: 胴にもいくつか
	for sp in [Vector3(0.12, 1.12, -0.2), Vector3(-0.14, 0.86, -0.22), Vector3(0.05, 1.0, 0.24)]:
		var tb := FX.kind_bubble("sticky", 0.17)
		tb.position = sp
		tb.visible = false
		tb.set_meta("fit_pos", tb.position)
		model.add_child(tb)
		sticky_bits.append(tb)
	# 両足の足かせ: 足だけ大きな泡玉に包まれる
	leg_ball = FX.kind_bubble("bind", 0.46)
	leg_ball.position = Vector3(0, 0.28, 0)
	leg_ball.visible = false
	leg_ball.set_meta("fit_pos", leg_ball.position)
	model.add_child(leg_ball)

	# 混乱: 頭の上を小さな泡がくるくる回り、ときどき「?」がぽわんと出て消える
	confuse_fx = Node3D.new()
	confuse_fx.position = Vector3(0, CONFUSE_Y, 0)
	confuse_fx.visible = false
	model.add_child(confuse_fx)
	var spinner := Node3D.new()
	spinner.rotation = Vector3(0.16, 0, 0.1)    # 少し傾けた輪で回す
	confuse_fx.add_child(spinner)
	for i in 3:
		var holder := Node3D.new()
		var ang := TAU * i / 3.0
		holder.position = Vector3(cos(ang) * 0.27, 0, sin(ang) * 0.27)
		spinner.add_child(holder)
		var cb := FX.kind_bubble("confuse", 0.065)
		holder.add_child(cb)
		confuse_bubs.append(cb)
		# 泡のあいだに、小さなきらめき
		var twinkle := Node3D.new()
		twinkle.position = Vector3(cos(ang + PI / 3.0) * 0.27, 0.03, sin(ang + PI / 3.0) * 0.27)
		spinner.add_child(twinkle)
		var tm := FX.mat(Color(1.0, 0.93, 0.55), 0.4, 0.0, 2.2)
		FX.mesh(twinkle, FX.box(Vector3(0.07, 0.014, 0.014)), tm)
		FX.mesh(twinkle, FX.box(Vector3(0.014, 0.07, 0.014)), tm)
	confuse_marks.clear()
	for i in 2:
		var q := Label3D.new()
		q.text = "?"
		q.font = FX.ui_font()
		q.font_size = 96
		q.pixel_size = 0.0028
		q.outline_size = 18
		q.modulate = Color(1.0, 0.72, 0.9, 0.0)
		q.outline_modulate = Color(0.35, 0.08, 0.28, 0.0)
		q.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		confuse_fx.add_child(q)
		confuse_marks.append(q)

	# 催眠: 頭のまわりを藤色の泡がゆっくり回る
	hypno_ring = Node3D.new()
	hypno_ring.position = Vector3(0, 1.62, 0)
	hypno_ring.visible = false
	model.add_child(hypno_ring)
	for i in 3:
		var a := TAU * i / 3.0
		var hb := FX.kind_bubble("hypno", 0.075)
		hb.position = Vector3(cos(a) * 0.32, 0, sin(a) * 0.32)
		hypno_ring.add_child(hb)
	# 昏睡: 頭の上からぷくぷく浮かぶ泡
	for i in 3:
		var zb := FX.kind_bubble("hypno", 0.06 + 0.03 * i)
		zb.visible = false
		model.add_child(zb)
		sleep_bubbles.append(zb)

	# 鈍足: 足首のまわりと足もとに、青い細かい泡がびっしり
	for limb in [leg_r, leg_l]:
		for i in 14:
			var a := i * 2.4
			var rr := 0.1 + 0.032 * (i % 3)
			var hb := _heavy_bubble(0.038 + 0.017 * ((i * 7) % 4))
			hb.position = Vector3(cos(a) * rr, -0.42 - 0.024 * i, sin(a) * rr - 0.02)
			hb.visible = false
			hb.set_meta("r", hb.scale.x)
			hb.set_meta("fit_pos", hb.position)
			limb.add_child(hb)
			heavy_bits.append(hb)
	for i in 18:
		var a := TAU * i / 18.0 + (i % 2) * 0.2
		var rr := 0.24 + 0.09 * ((i * 5) % 3)
		var fb := _heavy_bubble(0.045 + 0.022 * ((i * 3) % 4))
		fb.position = Vector3(cos(a) * rr, 0.06 + 0.03 * (i % 3), sin(a) * rr)
		fb.visible = false
		fb.set_meta("r", fb.scale.x)
		fb.set_meta("fit_pos", fb.position)
		model.add_child(fb)
		heavy_floor.append(fb)

	# 浮遊: 胴をぐるりと一周する、浮き輪のような大きな泡 (モデルによっては体にめり込む)
	float_ring = Node3D.new()
	float_ring.position = Vector3(0, RING_Y, 0)
	float_ring.visible = false
	model.add_child(float_ring)
	var tm := FX.torus(0.28, 0.76)
	tm.rings = 48
	tm.ring_segments = 24
	var rmat := FX.bubble_mat(FX.kind_color("float"), 0.5, 0.014)
	rmat.set_shader_parameter("alpha_base", 0.16)
	FX.mesh(float_ring, tm, rmat)
	for i in 5:
		var a := TAU * i / 5.0 + 0.5
		var gb := FX.kind_bubble("float", 0.06 + 0.02 * (i % 3))
		gb.position = Vector3(cos(a) * 0.56, 0.22, sin(a) * 0.56)
		float_ring.add_child(gb)

	head_bubble = FX.kind_bubble("blind", 0.4)
	head_bubble.position = Vector3(0, 1.57, 0)
	head_bubble.visible = false
	model.add_child(head_bubble)

	# 口のフーセンガム / 鼻ちょうちん (どちらも、顔の前にふくらむ。大きさは毎フレーム決める)
	gum_bubble = FX.kind_bubble("gum", 1.0)
	gum_bubble.visible = false
	tilt.add_child(gum_bubble)
	nose_bubble = FX.kind_bubble("sleepy", 1.0)
	nose_bubble.visible = false
	tilt.add_child(nose_bubble)

	# 泡魅了: 頭のまわりを桃色の小さな泡がくるくる回る
	allure_ring = Node3D.new()
	allure_ring.position = Vector3(0, 1.85, 0)
	allure_ring.visible = false
	model.add_child(allure_ring)
	for i in 4:
		var a := TAU * i / 4.0
		var hb := FX.kind_bubble("allure", 0.09)
		hb.position = Vector3(cos(a) * 0.38, sin(a * 2.0) * 0.06, sin(a) * 0.38)
		allure_ring.add_child(hb)

	cap_bubble = FX.bubble(1.3, CAP_TINT, 0.12, 0.035)
	cap_mat = cap_bubble.material_override
	cap_mat.set_shader_parameter("alpha_base", 0.1)
	cap_bubble.position.y = 0.95
	cap_bubble.visible = false
	add_child(cap_bubble)

	water = WaterLook.new()
	water.player = self
	water.game = game
	add_child(water)

	shield_bubble = FX.bubble(1.05, Color(1.0, 0.85, 0.4), 0.4, 0.03)
	FX.set_hard(shield_bubble.material_override)
	shield_bubble.material_override.set_shader_parameter("alpha_mul", 0.45)
	shield_bubble.position.y = 0.95
	shield_bubble.visible = false
	add_child(shield_bubble)

	lantern = OmniLight3D.new()
	lantern.light_color = Color(1.0, 0.92, 0.8)
	lantern.light_energy = 0.9
	lantern.omni_range = 9.0
	lantern.shadow_enabled = false
	lantern.position = Vector3(0, 2.3, 0)
	add_child(lantern)


# 鈍足の細かい泡 (小さくても青く見えるように、色を濃いめに)
func _heavy_bubble(r: float) -> MeshInstance3D:
	var b := FX.kind_bubble("heavy", r)
	var m: ShaderMaterial = b.material_override
	m.set_shader_parameter("tint_amount", 0.86)
	m.set_shader_parameter("alpha_base", 0.24)
	return b


func _limb(pos: Vector3, r: float, length: float, mat_a: Material, mat_b: Material, is_leg: bool) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	model.add_child(pivot)
	FX.mesh(pivot, FX.capsule(r, length), mat_a, Vector3(0, -length * 0.5 + r * 0.5, 0))
	if is_leg:
		FX.mesh(pivot, FX.box(Vector3(0.2, 0.15, 0.32)), mat_b, Vector3(0, -length + 0.06, -0.05))
	else:
		FX.mesh(pivot, FX.sphere(0.085, 10), mat_b, Vector3(0, -length + 0.02, 0))
	return pivot


func _build_camera() -> void:
	cam_pivot = Node3D.new()
	cam_pivot.top_level = true
	add_child(cam_pivot)
	cam_arm = SpringArm3D.new()
	cam_arm.spring_length = 5.0
	cam_arm.margin = 0.2
	var sh := SphereShape3D.new()
	sh.radius = 0.25
	cam_arm.shape = sh
	cam_arm.add_excluded_object(get_rid())
	cam_arm.process_mode = Node.PROCESS_MODE_ALWAYS
	cam_pivot.add_child(cam_arm)
	camera = Camera3D.new()
	camera.fov = 72.0
	camera.far = 150.0
	cam_arm.add_child(camera)
	camera.current = true


# 撮影でカメラを動かしている間は、キャラクターは操作を受けつけない
func locked() -> bool:
	return game != null and game.get("photo") != null and game.photo.blocks_player()


func _just(action: String) -> bool:
	# 撮影でカメラを動かしている間の R は、カメラの傾きを戻すキー (香水は使わない)
	if action == "remedy" and game != null and game.get("photo") != null and game.photo.cam_mode != game.photo.CAM_PLAYER:
		return false
	return not locked() and Input.is_action_just_pressed(action)


# いまの画面が一人称か (撮影用のカメラを使っている間は、一人称にしていても体が見える)
func view_fp() -> bool:
	return first_person and not _photo_cam()


func _photo_cam() -> bool:
	return game != null and game.get("photo") != null and game.photo.cam_active()


func _input(event: InputEvent) -> void:
	if game != null and game.get("photo") != null and game.photo.takes_mouse():
		return
	if game != null and (game.get("options_open") or game.get("list_open") or game.get("rooms_open")):
		return
	# マウスホイール: 三人称のとき、プレイヤーを中心にカメラを寄せる / 引く
	if event is InputEventMouseButton and event.pressed and not first_person:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam_dist = maxf(CAM_MIN, cam_dist * 0.88)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam_dist = minf(CAM_MAX, cam_dist / 0.88)
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * 0.0028
		if first_person:
			pitch = clampf(pitch - event.relative.y * 0.0028, -1.4, 1.3)
		else:
			pitch = clampf(pitch - event.relative.y * 0.0028, -1.25, 0.5)


func has_status(k: String) -> bool:
	return status.has(k)


func bind_count() -> int:
	var n := 0
	for v in limb_t:
		if v > 0.0:
			n += 1
	return n


func legs_bound() -> bool:
	return limb_t[2] > 0.0 and limb_t[3] > 0.0


func arms_bound() -> bool:
	return limb_t[0] > 0.0 and limb_t[1] > 0.0


# 利き手の番号 (limb_t の並び。0 右手 / 1 左手)。両利きは -1
func dominant_limb() -> int:
	return _opt("handed") - 1


# 利き手だけが泡に包まれている (もう片方の手は空いている)。両利きなら、いつも false
func dominant_bound() -> bool:
	var d := dominant_limb()
	return d >= 0 and limb_t[d] > 0.0 and not arms_bound()


# 針を投げる手の番号 (0 右手 / 1 左手)。利き手が包まれているときは、空いているほうの手で投げる
func throw_limb() -> int:
	var d := dominant_limb()
	if d < 0:
		return 0
	return 1 - d if dominant_bound() else d


func gimmick() -> String:
	return String(game.get("gimmick")) if game != null and game.get("gimmick") != null else ""


func speed_mult() -> float:
	var m := 1.0 - 0.12 * bind_count()
	if legs_bound():
		m *= 0.6   # 足の泡玉を引きずって歩く
	if has_status("heavy"):
		m *= 0.5
	if has_status("shrink"):
		m *= 0.75
	if has_status("doze"):
		m *= DOZE_SLOW
	if land_stick > 0.0:
		m *= 0.3
	if snare_t > 0.0:
		return 0.1   # 足を触手にからめとられている
	return maxf(m, 0.15)


# 足の泡玉・浮遊・鈍足の組み合わせで、踏ん張りのきき方を変える (accel = ふだんの加速・減速)
#  braking: 速さを落とす向き / top: いまの最高速
func grip_accel(accel: float, braking: bool, top: float, on_floor: bool = true) -> float:
	var floating := has_status("float")
	if floating and has_status("heavy"):
		# 体が重いので、浮いていても (足の泡玉があっても) すぐ止まれる
		return maxf(accel, top / HEAVY_FLOAT_STOP) if braking and on_floor else accel
	if has_status("heavy") or not legs_bound():
		return accel
	# 足の泡玉: 軽くて踏ん張れない
	if floating:
		return minf(accel, top / (FOOT_FLOAT_STOP if braking else FOOT_FLOAT_START))
	if braking and on_floor:
		return minf(accel, top / FOOT_STOP)
	return accel


# 一人称 / 三人称 の切り替え
func toggle_view() -> void:
	first_person = not first_person
	pitch = clampf(pitch, -1.25, 0.5)
	if first_person:
		pitch = 0.0
	game.notice("一人称視点に切り替えた (V で戻す)" if first_person else "三人称視点に切り替えた (V で一人称)", 2.0)


# 跳ねるシャボン玉に乗った
func bounce_up(v: float) -> void:
	pad_v = maxf(pad_v, v)


# 粘着泡の残りを踏んだ
func touch_sticky_residue() -> void:
	if frozen or captured or invuln > 0.0 or sticky_cd > 0.0 or _banned("sticky"):
		return
	sticky_cd = 0.5
	if has_status("sticky"):
		status["sticky"] = maxf(float(status["sticky"]), 4.0)
		return
	apply_status("sticky", stick_dur(5.0))
	game.message("床に残った泡の膜を踏んでしまった… ねばねばが足にからみつく!【粘着】")


# 催眠泡のガスを吸い込んだ
func inhale_hypno_gas() -> void:
	if frozen or spared() or invuln > 0.0 or gas_immune > 0.0 or has_status("sleep") or _banned("hypno"):
		return
	gas_immune = 5.5
	status["sleep"] = STATUS_DUR["sleep"]
	dash_t = 0.0
	game.sfx.play("debuff", -2.0)
	game.message(STATUS_MSG["sleep"])


# アルラウネの花粉のガス: 吸うと催眠。長くいると (asleep)、眠ってしまう
func breathe_pollen(asleep: bool) -> void:
	if frozen or spared() or invuln > 0.0 or _banned("hypno"):
		return
	if not has_status("hypno"):
		apply_status("hypno")
		game.message("甘い花粉を吸いこんで、まぶたが重い…【催眠】 長くいると眠ってしまう!")
	if asleep:
		inhale_hypno_gas()


# 効果時間 d を延ばす。泡魅了中は ALLURE_EXTEND 倍。mult はほかの延ばし方 (寄せ集まる泡など) の倍率。
#  消えない設定 (FOREVER_T) や、もともと上限より長いものは変えない
func extend_dur(d: float, mult: float = 1.0) -> float:
	var m := mult * (ALLURE_EXTEND if has_status("allure") else 1.0)
	if m <= 1.0 or d >= FOREVER_T * 0.5:
		return d
	return maxf(d, minf(d * m, EXTEND_CAP))


func drain_mult() -> float:
	return (ALLURE_DRAIN if has_status("allure") else 1.0) * _opt_drain()


# ---- オプション (main.gd の opts) ----

func _opt(k: String) -> int:
	return int(game.opt(k)) if game != null and game.has_method("opt") else int(OPT_STD.get(k, 0))


# 泡がくっついている時間: オプションが 0 なら泡ごとの標準の長さ、999 なら消えない
func stick_dur(base: float) -> float:
	var s := _opt("stick_time")
	if s <= 0:
		return base
	if s >= STICK_FOREVER:
		return FOREVER_T
	return float(s)


# オプションの「泡効果の累積」
func stacks() -> bool:
	return _opt("stack") == 1


func _opt_drain() -> float:
	return clampi(_opt("drain_pct"), 0, DRAIN_PCT_MAX) / 100.0


# 水の泡の見た目 (呼び方が「酸素」で、見た目がオフでないとき)
func water_bubble() -> bool:
	return _opt("meter") == 1 and _opt("water_look") != 2


# 閉じ込めの泡の色と、中の水
func _update_water(delta: float) -> void:
	if captured and not swallowed:
		var tint := cap_tint
		var amount := cap_tint_amount
		# 帰還や泡魅了など、色で見分ける泡はそのままの色にする
		if water_bubble() and cap_tint == CAP_TINT:
			tint = Color(0.35, 0.75, 1.0)
			amount = 0.42
		cap_mat.set_shader_parameter("tint", tint)
		cap_mat.set_shader_parameter("tint_amount", amount)
	var on: bool = water_bubble() and captured and not swallowed and squeeze == null and cap_bubble.visible
	if on:
		var want: float = WaterLook.LEVEL_HEAD
		match _opt("water_look"):
			1: want = WaterLook.LEVEL_WAIST
			3: want = WaterLook.LEVEL_FULL
		if water.level != want:
			water.set_level(want)
	water.update(delta, on, cap_bubble.position.y, cap_bubble.scale.x, cap_pulse)


func _opt_film() -> float:
	return [0.6, 1.0, 1.5, 2.2][clampi(_opt("film"), 0, 3)]


func is_carried() -> bool:
	return captured and not carry_path.is_empty()


func push(v: Vector3) -> void:
	ext_vel += v


# ---- オプション「つかまっている間の敵の攻撃」(0 ひかえる / 1 受けていない効果で / 2 おかまいなし) ----
func onslaught() -> int:
	return int(game.opt("onslaught")) if game != null else 0


# 敵が手を止める相手か (ふつうは、泡の中の相手は攻撃しない)
func spared() -> bool:
	return captured and onslaught() == 0


# その泡の効果を、もう受けているか
func holds(kind: String) -> bool:
	match kind:
		"capture", "return":
			return captured
		"bind":
			return bind_count() >= MAX_BINDS
		"sleepy":
			return has_status("doze") or has_status("sleep")
		"bounce", "rainbow":
			return false
		_:
			return has_status(kind)


# 泡の盾: シャボン玉を1回だけはじく
func _use_shield() -> bool:
	if gum_big() and not captured:
		_pop_gum()
		return true
	if shield <= 0:
		return false
	shield -= 1
	invuln = maxf(invuln, 0.8)
	FX.pop(game.level, global_position + Vector3(0, 0.95, 0), Color(1.0, 0.85, 0.4), 1.2)
	game.sfx.play("clink")
	game.message(tr("泡の盾がシャボン玉をはじき返した!") + ("" if shield > 0 else "  " + tr("(盾が消えた)")))
	return true


# ---- 毎フレーム ----

func _physics_process(delta: float) -> void:
	if frozen:
		return
	_tick(delta)
	if captured:
		_captured_move(delta)
	else:
		_free_move(delta)
		# 穴に落ちた → 泡だまりに取り込まれて手前に戻される
		if global_position.y < -1.4 and not captured and not (fly_active() or pool_rests()):
			game.level.on_player_fall(self)
	ext_vel = Vector3.ZERO
	if ending_hold:
		hp = max_hp
	if swept:
		hp = sweep_hp      # 塔の天井に包まれて戻る間は、気力は減らない (減るのは追いつかれた瞬間のぶんだけ)
	if hp <= 0.0:
		hp = 0.0
		game.on_player_defeated()


func _process(delta: float) -> void:
	_animate(delta)
	_pose_skin()
	_update_face(delta)
	update_camera(delta)


# タイトル画面など、止まっている間に見た目だけ更新する
func refresh_pose(delta: float) -> void:
	_animate(delta)
	_pose_skin()
	_update_face(delta)


# ---- 好きなキャラクターのモデル ----

# いまのキャラクターで、その関節が動くか
func joint_driven(j: String) -> bool:
	if skin_path == "":
		return j in SkinLoader.LIMBS     # 標準の体は腕と足だけ
	for r in skin_rig:
		if r["limb"] == j:
			return true
	return false


# 関節の名前から、動かすノード
func _joint_node(j: String) -> Node3D:
	match j:
		"arm_r":
			return arm_r
		"arm_l":
			return arm_l
		"leg_r":
			return leg_r
		"leg_l":
			return leg_l
	return joints.get(j)


# ---- 表情 ----

# 設定に出てくる表情 (とまばたき) を、先にメッシュへ用意しておく
func face_ready() -> void:
	if face == null:
		return
	var use: Array = FaceBook.used_names(face_set)
	var b: String = face.blink_name()
	if b != "":
		use.append(b)
	face.prepare(use)


# いまの場面 (表情の設定の場面の名前)
func face_situation() -> String:
	if situation_override != "":
		return situation_override
	if swallowed:
		return "swallow"
	if squeeze != null:
		return "squeeze"
	# 鼻ちょうちんに包まれたあとは、もがくまでねむり (1 回でももがけば起きて、ふつうの泡の中の表情)
	if doze_asleep and captured:
		return "sleep"
	var base := "normal"
	if has_status("sleep"):
		base = "sleep"
	elif captured:
		base = "bubble"
	elif bind_count() > 0 or not status.is_empty():
		base = "status"
	for s in _face_overlays(base):
		if FaceBook.has_set(face_set, s):
			return s
	return base


# 状態異常の表情の候補 (先のものが優先)。昏睡 (ねむり) のときは、うとうと催眠だけ
func _face_overlays(base: String) -> Array:
	var out: Array = []
	if has_status("doze"):
		out.append("doze")
	if base == "sleep":
		return out
	var h := float(status.get("hypno", 0.0))
	var a := float(status.get("allure", 0.0))
	if h > 0.0 or a > 0.0:
		if h >= a:
			out.append_array(["hypno", "allure"] if a > 0.0 else ["hypno"])
		else:
			out.append_array(["allure", "hypno"] if h > 0.0 else ["allure"])
	if has_status("sleepy"):
		out.append("sleepy")
	return out


# いま向かう表情 (まばたきは入れない)
func face_target() -> Dictionary:
	if face_override != null:
		return face_override
	return FaceBook.weights_for(face_set, face_situation())


func _update_face(delta: float) -> void:
	if face == null:
		return
	var want: Dictionary = face_target()
	var step := delta * FACE_SPEED
	var changed := false
	var next: Dictionary = {}
	for nm in want:
		next[nm] = move_toward(float(face_now.get(nm, 0.0)), float(want[nm]), step)
		changed = changed or absf(float(next[nm]) - float(face_now.get(nm, -1.0))) > 0.0005
	for nm in face_now:
		if not next.has(nm):
			var v := move_toward(float(face_now[nm]), 0.0, step)
			changed = true
			if v > 0.0005:
				next[nm] = v
	face_now = next
	# まばたき (目を閉じ気味の表情のときや、眠っているときはしない)
	var lid := 0.0
	var bn: String = face.blink_name()
	if bn != "" and bool(face_set.get("blink", true)) and face_override == null and not has_status("sleep"):
		if blink_t > 0.0:
			blink_t = maxf(0.0, blink_t - delta)
			lid = sin(PI * (1.0 - blink_t / BLINK_LEN))
			changed = true
		else:
			blink_wait -= delta
			if blink_wait <= 0.0:
				blink_wait = randf_range(BLINK_GAP[0], BLINK_GAP[1])
				blink_t = BLINK_LEN
	if not changed and face.weights.size() > 0:
		return
	var out := face_now.duplicate()
	if lid > 0.0:
		out[bn] = maxf(float(out.get(bn, 0.0)), lid)
	if out.is_empty() and face.weights.is_empty():
		return
	face.set_weights(out)


# すぐにその表情にする (分身・撮影)
func set_face_now(w: Dictionary) -> void:
	if face == null:
		return
	face_now = w.duplicate()
	face.set_weights(face_now)


# ---- モーション設定のプレビュー用の人形 (motion_editor.gd) ----

func setup_as_doll() -> void:
	set_process(false)
	set_physics_process(false)
	set_process_input(false)
	camera.current = false
	lantern.light_energy = 0.35


# 「泡のあわせ方」の画面のプレビュー用: 選んだ泡の種類だけが体についたようすにする。
#  progress は、ガム・鼻ちょうちんのふくらみ具合 (0〜1)。そのあと毎フレーム _animate_bubbles を呼べば動く
func preview_group(group: String, progress: float = 0.8) -> void:
	status.clear()
	limb_t = [0.0, 0.0, 0.0, 0.0]
	captured = group == "cap"
	match group:
		"wrist":
			limb_t = [9.0, 9.0, 0.0, 0.0]
		"ankle":
			limb_t = [0.0, 0.0, 9.0, 0.0]
		"legball":
			limb_t = [0.0, 0.0, 9.0, 9.0]
		"wristb":
			limb_t = [9.0, 9.0, 9.0, 9.0]
		"gum":
			gum_total = 10.0
			status["gum"] = gum_total * (1.0 - progress)
		"nose":
			doze_total = 10.0
			status["doze"] = doze_total * (1.0 - progress)
		_:
			var st: String = Fit.PREVIEW_STATUS.get(group, "")
			if st != "":
				status[st] = 99.0
	if group != "ring":
		ring_k = 0.0


# 動きの表どおりのポーズにする (ゲーム中のような、なめらかなつなぎはしない)
func preview_pose(kind: String, time: float, amp: float, spin: bool) -> void:
	var pose := Motion.pose(motion, kind, time, amp)
	for jn in pose:
		_joint_node(jn).rotation = pose[jn]
	var bw: Vector3 = motion["body"]
	if kind == "struggle" and spin:
		tilt.rotation = Vector3(sin(time * 0.9) * bw.x, time * bw.y, cos(time * 0.7) * bw.z)
	else:
		tilt.rotation = Vector3.ZERO
	tilt.position.y = 0.95
	cap_bubble.visible = kind == "struggle"
	cap_bubble.scale = Vector3.ONE * cap_r()
	cap_bubble.position = _cap_at(0.95)
	_pose_skin()


# 泡の種類ごとの構えにする (「泡のあわせ方」のプレビュー用。preview_pose のあとに呼ぶ)。
#  浮遊は腕を広げて足をたらす / 両足が大泡のときは両腕を少し下げて足をそろえる。ゲーム中の _animate と同じ角度
func preview_stance(group: String, time: float) -> void:
	var ar := Vector3.ZERO
	var al := Vector3.ZERO
	var lr := Vector3.ZERO
	var ll := Vector3.ZERO
	match group:
		"ring":
			var fp := slot_pose("float", time)
			if not fp.is_empty():
				for jn in fp:
					_joint_node(jn).rotation = fp[jn]
				_pose_skin()
				return
			var wob := sin(time * 1.9)
			tilt.rotation = Vector3(0, 0, sin(time * 1.3) * 0.07)
			ar = Vector3(0.15, 0, 1.15 + wob * 0.1)
			al = Vector3(0.15, 0, -1.15 + wob * 0.1)
			lr = Vector3(0.16 + wob * 0.07, 0, 0.07)
			ll = Vector3(-0.04 - wob * 0.07, 0, -0.07)
		"legball", "wristb":
			ar = Vector3(-0.3, 0, 0.6)
			al = Vector3(-0.3, 0, -0.6)
			lr = Vector3(0.05, 0, 0.06)
			ll = Vector3(0.05, 0, -0.06)
		_:
			return
	arm_r.rotation = ar
	arm_l.rotation = al
	leg_r.rotation = lr
	leg_l.rotation = ll
	_pose_skin()


# クリップのとおりのポーズにする (魔女のモデル・編集画面のプレビュー用)
func preview_clip(clip: Dictionary, time: float) -> void:
	var smp := Clips.sample(clip, time)
	for jn in smp["joints"]:
		_joint_node(jn).rotation = smp["joints"][jn]
	clip_body = smp["body"]
	clip_lift = smp["lift"]
	tilt.rotation = clip_body
	tilt.position.y = 0.95 + clip_lift
	cap_bubble.visible = false
	_pose_skin()


# 場面に割り当てたクリップの姿勢 ({関節: 向き}。割り当てがなければ空)。体の傾きと高さは clip_body / clip_lift に入る
func slot_pose(slot: String, t: float) -> Dictionary:
	var c := Clips.slot_clip(clips, slot)
	if c.is_empty():
		return {}
	var smp := Clips.sample(c, Clips.slot_time(c, slot, t))
	clip_body = smp["body"]
	clip_lift = smp["lift"]
	return smp["joints"]


# path = "" で標準の体に戻す。失敗したらエラーの文を返す
func apply_skin(path: String) -> String:
	if skin_root != null:
		skin_root.queue_free()
	skin_root = null
	skin_sk = null
	skin_rig.clear()
	skin_path = ""
	skin_info = {}
	hip_local = Vector3.INF
	face = null
	face_set = {}
	face_now = {}
	motion = Motion.set_for(Motion.STANDARD_KEY)
	clips = Clips.set_for(Clips.STANDARD_KEY)
	fit = Fit.set_for(Fit.key_of(""))
	model.scale = Vector3.ONE * float(fit["scale"])
	ring_h = RING_Y
	float_ring.position.y = ring_h
	for m in body_meshes:
		(m as Node3D).visible = true
	if path == "":
		return ""
	var res: Dictionary = SkinLoader.load_skin(path)
	if res.get("error", "") != "":
		return res["error"]
	skin_root = res["root"]
	skin_root.name = "Skin"
	model.add_child(skin_root)
	skin_base = skin_root.position
	skin_path = path
	motion = Motion.set_for(Motion.key_of(path))
	clips = Clips.set_for(Clips.key_of(path))
	fit = Fit.set_for(Fit.key_of(path))
	model.scale = Vector3.ONE * float(fit["scale"])
	face = res.get("face")
	if face != null:
		face_set = FaceBook.entry(Motion.key_of(path))
		face_ready()
	for m in body_meshes:
		(m as Node3D).visible = false
	for mi in skin_root.find_children("*", "GeometryInstance3D", true, false):
		(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skin_sk = res.get("skeleton")
	if skin_sk == null:
		return ""
	var bones: Dictionary = res.get("bones", {})
	var also: Dictionary = bones.get("_also", {})
	if bones.has("leg_r"):
		var hip: Vector3 = SkinLoader.xf_to(model, skin_sk) * skin_sk.get_bone_global_rest(int(bones["leg_r"])).origin
		hip_local = skin_root.transform.affine_inverse() * hip
		ring_h = clampf(hip.y + 0.14, 0.6, 1.25)
		float_ring.position.y = ring_h
	var f: Basis = SkinLoader.xf_to(model, skin_sk).basis.orthonormalized()
	var pivots := {"arm_r": arm_r, "arm_l": arm_l, "leg_r": leg_r, "leg_l": leg_l}
	for jn in joints:
		pivots[jn] = joints[jn]
	var todo: Array = []   # [limb, bone]
	for limb in pivots:
		if not bones.has(limb):
			continue
		todo.append([limb, int(bones[limb])])
		# MMD の「足」と「足D」のように、同じ動きをさせたいボーンが2本あるとき
		for extra in also.get(limb, []):
			todo.append([limb, int(extra)])
	for td in todo:
		var limb: String = td[0]
		var i: int = td[1]
		var p := skin_sk.get_bone_parent(i)
		var qpg := Quaternion()
		if p >= 0:
			qpg = skin_sk.get_bone_global_rest(p).basis.orthonormalized().get_rotation_quaternion()
		var qrest := skin_sk.get_bone_rest(i).basis.orthonormalized().get_rotation_quaternion()
		# 腕が横に開いた姿勢 (Aポーズ / Tポーズ) のモデルは、その分を戻して「気をつけ」を基準にする
		var phi := 0.0
		var g0: Vector3 = skin_sk.get_bone_global_rest(i).origin
		for c in skin_sk.get_bone_children(i):
			var d: Vector3 = skin_sk.get_bone_global_rest(c).origin - g0
			if d.length() > 0.0001:
				var dm: Vector3 = f * d
				phi = atan2(dm.x, -dm.y)
				break
		if absf(phi) > 1.75 or not (limb in ["arm_r", "arm_l", "leg_r", "leg_l"]):
			phi = 0.0
		skin_rig.append({"bone": i, "limb": limb, "pivot": pivots[limb], "qpg": qpg, "qrest": qrest, "phi": phi, "f": f})
	_pose_skin()
	return ""


# 画面に出る姿の、足もとの中心 (skin_base からのずれ) と身長 (m)。大きさ 100% のときの値
func skin_box_info() -> Dictionary:
	if skin_info.is_empty() and skin_root != null:
		var box: AABB = SkinLoader.drawn_box(skin_root, Transform3D(Basis.from_euler(skin_root.rotation), skin_base))
		var c := box.get_center()
		skin_info = {"anchor": Vector3(c.x, box.position.y, c.z) - skin_base, "height": box.size.y}
	return skin_info


# モデルの大きさと中心の「おすすめ」(身長をそろえて、足もとを体の中心に)。値は motion["center"] の形
func skin_recommend() -> Dictionary:
	var info := skin_box_info()
	if info.is_empty() or float(info["height"]) < 0.001:
		return {}
	var c: Vector3 = -(skin_base + (info["anchor"] as Vector3)) * 100.0
	var lim: float = Motion.CENTER_RANGE
	return {"x": clampf(roundf(c.x), -lim, lim), "y": clampf(roundf(c.y), -lim, lim), "z": clampf(roundf(-c.z), -lim, lim),
		"size": clampf(roundf(SkinLoader.TARGET_H / float(info["height"]) * 100.0), Motion.SIZE_MIN, Motion.SIZE_MAX)}


# 中心のずれと大きさを、モデルだけに反映する。大きさを変えても、足もとの中心の位置は動かない
func _place_skin() -> void:
	var k: float = Motion.skin_size(motion)
	var want := skin_base + Motion.center(motion)
	if absf(k - 1.0) > 0.0005:
		want += (skin_box_info().get("anchor", Vector3.ZERO) as Vector3) * (1.0 - k)
	if skin_root.position.is_equal_approx(want) and is_equal_approx(skin_root.scale.x, k):
		return
	skin_root.scale = Vector3.ONE * k
	skin_root.position = want
	if hip_local != Vector3.INF:
		ring_h = clampf((skin_root.transform * hip_local).y + 0.14, 0.6, 1.25)
		float_ring.position.y = ring_h


func _pose_skin() -> void:
	if skin_root != null and is_instance_valid(skin_root):
		_place_skin()
	if skin_sk == null or skin_rig.is_empty():
		return
	for r in skin_rig:
		var e: Vector3 = (r["pivot"] as Node3D).rotation
		var f: Basis = r["f"]
		var rb: Basis = Basis.from_euler(e) * Basis(Vector3(0, 0, 1), -float(r["phi"]))
		var rsk: Basis = f.inverse() * rb * f
		var qpg: Quaternion = r["qpg"]
		var q: Quaternion = qpg.inverse() * rsk.get_rotation_quaternion() * qpg * (r["qrest"] as Quaternion)
		skin_sk.set_bone_pose_rotation(int(r["bone"]), q)


func _tick(delta: float) -> void:
	invuln = maxf(0.0, invuln - delta)
	needle_cd = maxf(0.0, needle_cd - delta)
	tiny_msg_cd = maxf(0.0, tiny_msg_cd - delta)
	if needles < NEEDLE_MAX:
		needle_regen += delta
		if needle_regen >= NEEDLE_REGEN * (2.0 if gimmick() == "damp" else 1.0):
			needle_regen = 0.0
			needles += 1
	else:
		needle_regen = 0.0
	dash_cd = maxf(0.0, dash_cd - delta)
	squeak_cd = maxf(0.0, squeak_cd - delta)
	throw_t = maxf(0.0, throw_t - delta)
	spread_t = maxf(0.0, spread_t - delta)
	ramp_msg_cd = maxf(0.0, ramp_msg_cd - delta)
	remedy_wait = maxf(0.0, remedy_wait - delta)
	if not frozen and remedy_wait <= 0.0 and _just("remedy"):
		use_remedy()
	for k in status.keys():
		if (k == "gum" or k == "doze") and (captured or swallowed or squeeze != null):
			continue     # 包まれている間は、ガムも鼻ちょうちんもそのまま (ふくらみ続けない)
		status[k] -= delta
		if status[k] <= 0.0:
			status.erase(k)
			if k == "gum":
				_gum_engulf()
			elif k == "doze":
				_doze_engulf()
			elif k == "sleepy":
				sleepy_n = 0
	for i in 4:
		limb_t[i] = maxf(0.0, limb_t[i] - delta)
	pull_immune = maxf(0.0, pull_immune - delta)
	gas_immune = maxf(0.0, gas_immune - delta)
	sticky_cd = maxf(0.0, sticky_cd - delta)
	land_stick = maxf(0.0, land_stick - delta)
	_tick_snare(delta)
	land_msg_cd = maxf(0.0, land_msg_cd - delta)
	var target_scale := 0.5 if has_status("shrink") else 1.0
	size_scale = move_toward(size_scale, target_scale, delta * 2.0)
	lantern.light_energy = move_toward(lantern.light_energy, 0.0 if has_status("dark") else 0.9, delta * 3.0)


func _free_move(delta: float) -> void:
	var ix := Input.get_axis("move_l", "move_r")
	var iz := Input.get_axis("move_f", "move_b")
	if has_status("confuse"):
		ix = -ix
		iz = -iz
	var sleeping := has_status("sleep")
	if sleeping or locked():
		ix = 0.0
		iz = 0.0
	var b := Basis(Vector3.UP, yaw)
	var dir := b.x * ix + b.z * iz
	dir.y = 0.0
	if dir.length() > 1.0:
		dir = dir.normalized()

	var on_floor := is_on_floor()
	var floor_t: String = game.level.floor_type_at(global_position) if on_floor else "."
	if on_floor and floor_t == "." and gimmick() == "slick":
		floor_t = "~"
	var floating := has_status("float")
	var sticky := has_status("sticky")
	var speed := SPEED * speed_mult()
	var accel := 60.0
	var narrow := cramped != null and is_instance_valid(cramped)
	if narrow:
		# 泡壁の細道: 通路の向きにだけ、膜を押し分けてゆっくり進む
		var along := dir.dot(cramp_axis)
		dir = cramp_axis * signf(along) if absf(along) > 0.2 else Vector3.ZERO
		speed = CRAMP_SPEED * maxf(speed_mult(), 0.4)
	if not on_floor:
		accel = 5.0 if floating else 20.0
	elif floor_t == "~":
		accel = 4.5
		speed *= 1.15
	elif floor_t == "f":
		speed *= 0.45
	elif floor_t == ":":
		speed *= 0.72
	if floating:
		accel = minf(accel, FLOAT_ACCEL)
	var hv := Vector3(velocity.x, 0, velocity.z)
	# いまの向きの速さを落とす向きに変えようとしているか (止まる・曲がる・引き返す)
	accel = grip_accel(accel, (dir * speed - hv).dot(hv) < 0.0, speed, on_floor)
	if narrow:
		accel = 30.0
		hv = cramp_axis * hv.dot(cramp_axis)
	if knock_t > 0.0:
		knock_t -= delta
		hv = hv.move_toward(dir * speed, 4.0 * delta)
	elif dash_t > 0.0:
		dash_t -= delta
		hv = dash_dir * (10.0 if sticky else 17.0)
	else:
		hv = hv.move_toward(dir * speed, accel * delta)
	velocity.x = hv.x + ext_vel.x
	velocity.z = hv.z + ext_vel.z
	if narrow:
		# 両側の膜に支えられて、通路のまん中にいる
		var off := global_position - cramp_center
		off.y = 0.0
		off -= cramp_axis * off.dot(cramp_axis)
		velocity.x -= off.x * 6.0
		velocity.z -= off.z * 6.0

	if on_floor:
		# 粘着: 着地すると足がねばっと床にくっつく
		if sticky and air_t > 0.25:
			land_stick = 0.45
			hv = Vector3.ZERO
			velocity.x = ext_vel.x
			velocity.z = ext_vel.z
			if land_msg_cd <= 0.0:
				land_msg_cd = 4.0
				game.message("着地した足が泡の膜でねばっと床にくっつく…!", 1.6)
		air_t = 0.0
		if knock_t <= 0.0:
			var lc: Vector2i = game.level.cell_of(global_position)
			if game.level.is_ground_cell(lc):
				last_safe = global_position
		if pad_v > 0.0:
			velocity.y = pad_v
			dash_t = 0.0
		elif _just("jump") and not sleeping and not narrow and not fly_active():
			if legs_bound():
				game.message("両足が大きな泡玉に包まれている… ジャンプできない!")
			elif snare_t > 0.0:
				game.message("足を触手にからめとられている… ジャンプできない! (連打でほどく)", 1.6)
			else:
				var jv := JUMP_V * (0.8 if has_status("heavy") else 1.0)
				if sticky:
					jv *= 0.72
				velocity.y = jv * _jump_scale()
				game.sfx.play("jump", -6.0)
		elif has_status("hiccup"):
			hic_t -= delta
			if hic_t <= 0.0:
				hic_t = randf_range(0.8, 1.6)
				velocity.y = 6.2 * _jump_scale()
				dash_t = 0.0
				game.sfx.play("hic", -2.0)
				FX.pop(game.level, global_position + Vector3(0, 1.6 * size_scale, 0) - Basis(Vector3.UP, face_yaw).z * 0.3, FX.kind_color("hiccup"), 0.15)
	else:
		air_t += delta
		if pool_rests() and not fly_active() and global_position.y <= game.level.PIT_Y + 0.3 and _just("jump") and not sleeping and not locked():
			velocity.y = POOL_SPRING
			FX.pop(game.level, global_position + Vector3(0, 0.3, 0), Color(0.9, 0.95, 1.0), 0.9)
			game.sfx.play("jump", -4.0)
		var g := FLOAT_G if floating else GRAVITY
		# 浮遊 + 足の泡玉: 落ちるときだけ、さらにふわふわ (穴の中に落ちてからは変えない)
		if floating and legs_bound() and velocity.y < 0.0 and global_position.y > 0.0:
			g = FLOAT_LEGS_G
		velocity.y -= g * delta
	pad_v = 0.0

	if _just("dash") and dash_cd <= 0.0 and dir.length() > 0.1 and knock_t <= 0.0 and not sleeping and not narrow and snare_t <= 0.0 and not fly_active():
		if legs_bound():
			game.message("両足の泡玉を引きずっていて、ダッシュできない!")
		elif game.level.is_ramp(global_position):
			if ramp_msg_cd <= 0.0:
				ramp_msg_cd = 2.0
				game.message("坂の上では踏ん張りがきかず、ダッシュできない!")
		elif floating:
			game.message("体がふわふわ浮いていて踏ん張れない… ダッシュできない!", 1.6)
		else:
			dash_t = 0.12 if sticky else 0.16
			dash_cd = 0.85
			dash_dir = dir.normalized()
			game.sfx.play("dash", -8.0)

	if fly_active():
		# 空中飛行: SPACE で上昇、SHIFT で下降。重力はなく、止まればその高さにとどまる
		var vy := 0.0
		if not locked():
			if Input.is_action_pressed("jump"):
				vy += FLY_V
			if Input.is_action_pressed("dash"):
				vy -= FLY_V
		velocity.y = move_toward(velocity.y, vy, 70.0 * delta)
	# ゲームオーバーの姿 (手足の泡など、包まれていない姿) は、穴の上でも落ちずに浮かんでいる
	if ending_hold and not game.level.is_ground_cell(game.level.cell_of(global_position)):
		velocity.y = 0.0
	move_and_slide()
	_rest_on_pool()

	# 泡沼: 立っていると拘束の泡が増える
	if on_floor and floor_t == "f":
		foam_t += delta
		if foam_t > 1.2:
			foam_t = 0.0
			add_bind(1, "泡沼の泡が手足にまとわりつく…")
	else:
		foam_t = maxf(0.0, foam_t - delta)

	# 泡風呂: 中にいると、泡が少しずつ体にくっつく (歩き回るほど早い)
	if on_floor and floor_t == ":":
		var wading := Vector2(velocity.x, velocity.z).length() > 1.0
		bath_t += delta * (1.0 if wading else 0.45)
		if wading:
			splash_t -= delta
			if splash_t <= 0.0:
				splash_t = 0.32
				var tints := [Color(1.0, 0.8, 0.92), Color(0.82, 0.93, 1.0), Color(0.9, 1.0, 0.9), Color.WHITE]
				FX.pop(game.level, global_position + Vector3(0, 0.55, 0), tints[randi() % tints.size()], 0.22)
				game.sfx.play("blub", -20.0, randf_range(1.2, 1.7))
		if bath_t >= BATH_CLING:
			bath_t = 0.0
			bath_cling()
	else:
		bath_t = maxf(0.0, bath_t - delta * 0.5)

	if not locked() and not game.photo_blocks_needle() and Input.is_action_pressed("attack") and needle_cd <= 0.0 and not sleeping:
		if narrow:
			if Input.is_action_just_pressed("attack"):
				game.message("両側の膜にぎゅっと挟まれていて、針を投げられない!", 1.6)
		elif arms_bound():
			if Input.is_action_just_pressed("attack"):
				game.message("両手が泡のグローブに包まれていて、針をつかめない!")
		elif needles > 0:
			_throw_needle()

	if view_fp():
		face_yaw = yaw
	elif narrow:
		# 横歩き: 体は片側の壁のほうを向く (いま向いている側に近いほう)
		var side := Vector3(-cramp_axis.z, 0, cramp_axis.x)
		if side.dot(-Basis(Vector3.UP, face_yaw).z) < 0.0:
			side = -side
		face_yaw = lerp_angle(face_yaw, atan2(-side.x, -side.z), minf(1.0, 10.0 * delta))
	elif dir.length() > 0.1 and throw_t <= 0.0:
		face_yaw = lerp_angle(face_yaw, atan2(-dir.x, -dir.z), minf(1.0, 12.0 * delta))


# 空中飛行中か (ギャラリーと、部屋づくりの「試しに遊ぶ」だけ)
func fly_active() -> bool:
	return fly_mode and game != null and game.sandbox()


# ギャラリーと「試しに遊ぶ」: 泡だまりに落ちても運び戻さず、泡だまりの表面にとどまる (オプション「泡だまりに落ちたとき」)
func pool_rests() -> bool:
	return game != null and game.sandbox() and _opt("pool_return") == 1


# 穴の上では、泡だまりの表面より下には沈まない (空中飛行中・「戻さない」のとき)
func _rest_on_pool() -> void:
	if not (fly_active() or pool_rests()):
		return
	var lv = game.level
	if global_position.y < lv.PIT_Y and not lv.is_ground_cell(lv.cell_of(global_position)):
		global_position.y = lv.PIT_Y
		velocity.y = maxf(velocity.y, 0.0)


# 泡風呂の泡がひとつ体にくっつく (手足の泡か、その層の状態異常)
func bath_cling() -> void:
	if frozen or captured or invuln > 0.0:
		return
	var pool: Array = game.bubble_kinds("trap", game.level.def.get("debuffs", ["bind"])).filter(
		func(k: String) -> bool: return not (k in ["capture", "return", "bounce", "rainbow", "bind"]))
	if pool.is_empty() or randf() < 0.55:
		add_bind(1, "泡風呂の泡が手足にくっついた…")
	else:
		apply_status(pool[randi() % pool.size()])


# 浮遊中は重力が弱いので、跳ぶ高さが普段と同じになるように初速も弱める
func _jump_scale() -> float:
	return sqrt(FLOAT_G / GRAVITY) if has_status("float") else 1.0


func _captured_move(delta: float) -> void:
	cap_time += delta
	if squeeze != null:
		if is_instance_valid(squeeze):
			squeeze.player_tick(delta)
			return
		squeeze = null
		captured = false
		return
	if swallowed:
		_swallowed_move(delta)
		return
	if ride != null:
		_ride_move(delta)
		return
	# 運ばれている間はもがいても割れない
	if not carry_path.is_empty():
		hp -= DRAIN * 0.5 * delta * drain_mult()
		if not carry_roll:
			_drift_carry(delta)
			return
		var tgt: Vector3 = carry_path[0]
		var to := tgt - global_position
		var step := carry_speed * delta
		if to.length() <= step:
			global_position = tgt
			carry_path.pop_front()
			if carry_path.is_empty():
				_carry_done()
		else:
			global_position += to.normalized() * step
		velocity = Vector3.ZERO
		cap_pulse = move_toward(cap_pulse, 0.0, delta * 4.0)
		cap_mat.set_shader_parameter("pulse", cap_pulse)
		return

	hp -= DRAIN * delta * drain_mult()
	if _struggle_input(delta):
		return
	if return_t > 0.0:
		return_t -= delta
		if return_t <= 0.0:
			return_t = 0.0
			game.return_to_checkpoint()
			return

	if pin_at != Vector3.INF:
		global_position = global_position.lerp(pin_at, 1.0 - exp(-delta * 7.0))
		velocity = Vector3.ZERO
		return
	# ふわふわ漂う (穴の上には流されない。穴の上なら安全な床へ戻る)
	cap_drift_t -= delta
	var lv = game.level
	var here_ok: bool = lv.is_ground_cell(lv.cell_of(global_position))
	var b = game.boss
	if return_t > 0.0 and lv.def.get("return_to_boss", false) and b != null and is_instance_valid(b) and not b.dead:
		# 魔女の帰還の泡: 魔女の方へ吸い寄せられていく
		var tb: Vector3 = b.global_position - global_position
		tb.y = 0.0
		cap_drift = tb.normalized() * 3.2 if tb.length() > 2.6 else Vector3.ZERO
		cap_drift_t = 1.0
		if not lv.is_ground_cell(lv.cell_of(global_position + cap_drift.normalized() * 1.4)):
			cap_drift = Vector3.ZERO
	elif not here_ok and (ending_hold or fly_mode):
		# ゲームオーバーの姿のまま、穴 (泡だまり) の上に浮かぶ (部屋づくりのスタート・ギャラリーの空中飛行)
		cap_drift = Vector3.ZERO
		if air_hold_y == INF:
			air_hold_y = global_position.y
	elif not here_ok:
		var to_safe := last_safe - global_position
		to_safe.y = 0.0
		cap_drift = to_safe.normalized() * 1.6 if to_safe.length() > 0.3 else Vector3.ZERO
	elif cap_drift_t <= 0.0:
		cap_drift_t = randf_range(2.0, 4.0)
		var a := randf() * TAU
		cap_drift = Vector3(cos(a), 0, sin(a)) * 0.9
	if lv.tower != null:
		cap_drift = Vector3.ZERO     # 足場の上でぷかぷかする (流されて落ちないように)
	if here_ok and not lv.is_ground_cell(lv.cell_of(global_position + cap_drift.normalized() * 1.4)):
		cap_drift = Vector3.ZERO
	var base_h := maxf(lv.floor_h(global_position), 0.0) if here_ok else maxf(last_safe.y, 0.0)
	if here_ok or not (ending_hold or fly_mode):
		air_hold_y = INF
	elif air_hold_y != INF:
		base_h = air_hold_y - 0.9
	var target_y := base_h + 0.9 + sin(cap_time * 1.6) * 0.15
	var acc := 6.0 if return_t > 0.0 else 2.0
	velocity.x = move_toward(velocity.x, cap_drift.x, delta * acc)
	velocity.z = move_toward(velocity.z, cap_drift.z, delta * acc)
	velocity.y = (target_y - global_position.y) * 3.0
	move_and_slide()


# 道のりの角を丸める (はじめと終わりの場所は変えない。丸めた道は、もとの角の内側を通る)
static func smooth_path(from: Vector3, path: Array, times: int = 4) -> Array:
	var pts: Array = [from]
	pts.append_array(path)
	for n in times:
		if pts.size() < 3:
			break
		var out: Array = [pts[0]]
		for i in pts.size() - 1:
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[i + 1]
			if i > 0:
				out.append(a.lerp(b, 0.25))
			if i < pts.size() - 2:
				out.append(a.lerp(b, 0.75))
		out.append(pts[pts.size() - 1])
		pts = out
	pts.remove_at(0)
	return pts


# 道のりの残りの長さ (carry_base から終わりまで)
func _carry_left() -> float:
	var left := 0.0
	var at := carry_base
	for q in carry_path:
		left += at.distance_to(q)
		at = q
	return left


# シャボン玉に包まれて、ぷかぷか漂いながら運ばれる
func _drift_carry(delta: float) -> void:
	carry_t += delta
	var left := _carry_left()
	# ふんわり動き出して、着く前にそっと速さを落とす。途中も、ふわっ、ふわっと速さがゆれる
	var ease_in := lerpf(0.2, 1.0, smoothstep(0.0, DRIFT_START, carry_t))
	var ease_out := lerpf(0.25, 1.0, smoothstep(0.0, DRIFT_BRAKE, left))
	var puff := 1.0 + sin(carry_t * 2.4) * 0.22
	var step := carry_speed * ease_in * ease_out * puff * delta
	while step > 0.0 and not carry_path.is_empty():
		var tgt: Vector3 = carry_path[0]
		var d := carry_base.distance_to(tgt)
		if d <= step:
			step -= d
			carry_gone += d
			carry_base = tgt
			if carry_path.size() == 1:
				break
			carry_path.pop_front()
		else:
			carry_base = carry_base.move_toward(tgt, step)
			carry_gone += step
			step = 0.0
	left = _carry_left()
	# 出発と到着のあたりは揺れを小さく (着く場所がずれないように)
	var amp := smoothstep(0.0, DRIFT_FADE, minf(carry_gone, left))
	var fwd: Vector3 = (carry_path[0] as Vector3) - carry_base
	fwd.y = 0.0
	var side := Vector3(-fwd.z, 0.0, fwd.x).normalized() if fwd.length() > 0.01 else Basis(Vector3.UP, face_yaw).x
	var float_off := side * (sin(carry_t * 1.7) * DRIFT_SWAY) + Vector3(0, sin(carry_t * 2.7 + 0.6) * DRIFT_BOB, 0)
	var want := carry_base + float_off * amp
	global_position = global_position.lerp(want, 1.0 - exp(-delta * DRIFT_FOLLOW))
	velocity = Vector3.ZERO
	cap_pulse = move_toward(cap_pulse, 0.1 + 0.08 * sin(carry_t * 3.3), delta * 2.0)
	cap_mat.set_shader_parameter("pulse", cap_pulse)
	if left <= 0.01:
		carry_settle += delta
		var goal: Vector3 = carry_path[carry_path.size() - 1]
		if global_position.distance_to(goal) < 0.07 or carry_settle >= DRIFT_SETTLE:
			global_position = goal
			carry_path.clear()
			_carry_done()


# もがく入力と護符。脱出できたら true
func _struggle_input(delta: float) -> bool:
	var pressed := 0
	for a in STRUGGLE_ACTIONS:
		if _just(a):
			pressed += 1
	if pressed > 0:
		struggle(float(mini(pressed, 2)))
	cap_progress = maxf(0.0, cap_progress - 1.5 * delta * (HYPNO_DECAY if has_status("hypno") else 1.0))
	cap_pulse = move_toward(cap_pulse, 0.0, delta * 4.0)
	cap_mat.set_shader_parameter("pulse", cap_pulse)

	if _just("charm") and not ending_hold and not swept:
		if charms > 0 or unlimited_items():
			if not unlimited_items():
				charms -= 1
			game.notice("泡除けの護符が輝き、シャボン玉がはじけ飛んだ!")
			escape()
			return true
		else:
			game.notice("護符を持っていない!")
	if cap_progress >= cap_strength:
		game.message("パチンッ! シャボン玉を割って脱出した!")
		escape()
		return true
	return false


# ---- 巡回の回廊で転がされる ----

# 巡回するシャボン玉に巻き込まれた。転がりながらでも、もがいて割れる。泡の盾があれば、はじき返して false
func ride_loop(by, power: float) -> bool:
	if frozen or swallowed or squeeze != null or ride != null or is_carried():
		return false
	if not captured:
		if invuln > 0.0 or _use_shield():
			return false
	# ほかのシャボン玉に包まれて漂っていたら、包み直して転がす
	captured = false
	return_t = 0.0
	capture(power, "巡回するシャボン玉に巻き込まれた! ころころ… 回廊をぐるぐる転がされる! (転がりながら、もがいて割れる)", {"force": true})
	ride = by
	return true


func _ride_move(delta: float) -> void:
	if not is_instance_valid(ride):
		ride = null
		return
	hp -= DRAIN * delta * drain_mult()
	if _struggle_input(delta):
		return
	global_position = global_position.lerp(ride.ride_pos(), 1.0 - exp(-delta * 18.0))
	velocity = Vector3.ZERO


func _end_ride() -> void:
	if ride == null:
		return
	var r = ride
	ride = null
	if is_instance_valid(r):
		r.release()


func _carry_done() -> void:
	carry_roll = false
	cap_bubble.scale = Vector3.ONE * cap_r()
	cap_strength = carry_after * _opt_film()
	cap_base = cap_strength
	cap_progress = 0.0
	cap_drift = Vector3.ZERO
	cap_drift_t = 1.5
	last_safe = Vector3(global_position.x, game.level.floor_h(global_position), global_position.z)
	game.sfx.play("blub", -2.0)
	game.message("シャボン玉が止まった! 連打で割って脱出しよう!")


# ---- 丸呑み (巨大泡スライム・中泡スライム) ----

# スライムの中に取り込まれる。泡の盾があれば、はじき返して false
func swallow(by: Node3D, dur: float, escape_power: float = SWALLOW_POWER) -> bool:
	if frozen or captured or invuln > 0.0:
		return false
	if _use_shield():
		return false
	captured = true
	doze_asleep = false
	swallowed = true
	swallower = by
	swallow_t = dur
	swallow_total = dur
	cap_time = 0.0
	cap_progress = 0.0
	cap_strength = escape_power * _opt_film()
	cap_base = cap_strength
	cap_pulse = 0.0
	cap_bubble.visible = false
	limb_t.fill(0.0)
	land_stick = 0.0
	release_snare()
	dash_t = 0.0
	knock_t = 0.0
	velocity = Vector3.ZERO
	carry_path.clear()
	carry_roll = false
	return_t = 0.0
	game.stat_captures += 1
	game.sfx.play("capture")
	_say("swallow")
	return true


# オプションの「スライムの自動解放」(オンなら少したつと吐き出される)
func auto_release() -> bool:
	return _opt("slime_hold") == 0 and not ending_hold


# 中にいる間: 気力は減る。護符ならすぐ抜け出せる。
#  自動解放がオン  : 時間がたつと吐き出される (連打すると少し早くなる)
#  自動解放がオフ  : 連打でゲージをためないと出られない。出ても、シャボン玉に包まれたまま
func _swallowed_move(delta: float) -> void:
	if swallower == null or not is_instance_valid(swallower):
		escape()
		return
	# クラゲのかさの中は小さな体がちょうど収まる大きさ。呑まれている間は、縮小が切れない
	if swallower.is_in_group("jelly") and has_status("shrink"):
		status["shrink"] = maxf(float(status["shrink"]), 0.6)
	# 呑む側によっては、気力を多く吸われる (シャボンタコは drain_factor() が 1 より大きい)
	var extra: float = float(swallower.drain_factor()) if swallower.has_method("drain_factor") else 1.0
	hp -= DRAIN * delta * drain_mult() * extra
	var pressed := 0
	for a in STRUGGLE_ACTIONS:
		if _just(a):
			pressed += 1
	if pressed > 0:
		struggle(float(mini(pressed, 2)))
	if not auto_release():
		cap_progress = maxf(0.0, cap_progress - 1.5 * delta * (HYPNO_DECAY if has_status("hypno") else 1.0))
	cap_pulse = move_toward(cap_pulse, 0.0, delta * 4.0)
	if _just("charm") and not ending_hold:
		if charms > 0 or unlimited_items():
			if not unlimited_items():
				charms -= 1
			if swallower.is_in_group("jelly"):
				game.notice("泡除けの護符が輝いて、クラゲのかさの中から飛び出した!")
			elif swallower.is_in_group("octopus_boss"):
				game.notice("泡除けの護符が輝いて、タコの頭の中から飛び出した!")
			else:
				game.notice("泡除けの護符が輝いて、スライムの中から飛び出した!")
			escape()
			return
		else:
			game.notice("護符を持っていない!")
	# おなかのまん中へ、ゆっくり引き込まれる
	var tgt: Vector3 = swallower.belly_pos()
	global_position = global_position.lerp(tgt, 1.0 - exp(-delta * 7.0))
	velocity = Vector3.ZERO
	if auto_release():
		swallow_t -= delta
		if swallow_t <= 0.0:
			swallower.spit()
	elif cap_progress >= cap_strength:
		swallower.spit(true)


# シャボン玉に包まれて吐き出される。drift の向きへふわりと流れ、kind の状態異常がついてくる
#  say: 吐き出したときの文 (訳したあとの文。空なら、スライムの文)
func spit_out(drift: Vector3, kind: String, power: float, broke_out: bool = false, say: String = "") -> void:
	if not swallowed:
		return
	swallowed = false
	swallower = null
	captured = false
	invuln = 0.0
	if kind != "" and _banned(kind):
		kind = _allowed(kind)
		if kind == "capture" or kind == "bind":
			kind = ""
	var msg := tr("ずぼっ! もがいてスライムの体から抜け出した! …けれど、シャボン玉に包まれたままだ!") if broke_out else tr("ぷはっ… シャボン玉に包まれて吐き出された!")
	if say != "":
		msg = say
	if kind != "":
		apply_status(kind)
		if not broke_out:
			msg = tr("ぷはっ… シャボン玉に包まれて吐き出された! 体には【%s】の泡が残っている…") % tr(STATUS_NAMES.get(kind, kind))
		else:
			msg = tr("ずぼっ! もがいてスライムの体から抜け出した! …けれどシャボン玉に包まれたまま。【%s】の泡も残っている…") % tr(STATUS_NAMES.get(kind, kind))
	capture(power, msg, {"force": true})
	_say("spit")
	velocity = drift
	cap_drift = drift.normalized() * 0.9
	cap_drift_t = 1.8
	pull_immune = PULL_IMMUNE


# ---- 膜に挟まれる ----

# s (squeeze.gd) に挟まれはじめる。はじいたとき (泡の盾など) は false で、s は捨てる
func start_squeeze(s: Node3D) -> bool:
	if frozen or captured or squeeze != null or invuln > 0.0 or _use_shield():
		s.free()
		return false
	captured = true
	doze_asleep = false
	squeeze = s
	cramped = null
	cap_time = 0.0
	cap_progress = 0.0
	cap_pulse = 0.0
	cap_bubble.visible = false
	land_stick = 0.0
	dash_t = 0.0
	knock_t = 0.0
	velocity = Vector3.ZERO
	carry_path.clear()
	carry_roll = false
	return_t = 0.0
	if s.style != "walls":
		face_yaw = s.yaw
	_clear_cling()
	game.level.add_child(s)
	game.sfx.play("blub", -2.0, 0.8)
	_say("squeeze")
	return true


# squeeze.gd から呼ばれる。result: "free" 抜け出した / "wrapped" 包まれた / "released" ほかの理由
func end_squeeze(result: String) -> void:
	var s: Node3D = squeeze
	if s == null:
		return
	squeeze = null
	captured = false
	cap_progress = 0.0
	velocity = Vector3.ZERO
	if result == "free":
		invuln = 2.0
		pull_immune = PULL_IMMUNE
		_start_cling()
		game.stat_escapes += 1
		game.message(s.free_msg, 2.5)
		_say("escape")
	elif result == "wrapped" and s.wrap:
		wrap_after_squeeze(s)


# 膜が閉じて包まれる。挟んでいた膜の泡の効果もうつる (出禁の泡は抜く)
func wrap_after_squeeze(s: Node3D) -> void:
	invuln = 0.0
	var effects: Array = []
	for k in s.kinds:
		if effects.size() < 3 and not effects.has(k) and not (k in ["capture", "return", "bounce", "rainbow"]) and not _banned(k):
			effects.append(k)
	var tint: Color = CAP_TINT if effects.is_empty() else FX.kind_color(effects[0])
	capture(s.power, s.wrap_msg, {"force": true, "tint": tint})
	# 寄せ集まる泡などは、効果時間を倍率 dur_mult で延ばす (泡魅了中は、さらに延びる)
	var mult := float(s.get("dur_mult")) if s.get("dur_mult") != null else 1.0
	for k in effects:
		if k == "bind":
			var free: Array = [0, 1, 2, 3]
			free.shuffle()
			for i in 2:
				limb_t[free[i]] = extend_dur(stick_dur(BIND_DUR), mult)
		elif STATUS_DUR.has(k):
			var dd := stick_dur(float(STATUS_DUR[k]))
			if not FIXED_STATUS.has(k) and k != "allure":
				dd = extend_dur(dd, mult)
			status[k] = maxf(float(status.get(k, 0.0)), dd)


func film_mult() -> float:
	return _opt_film()


# 吐き出される前にスライムの中から出る (護符 / ギャラリーの C / やり直し)
func _leave_swallower(move_out: bool) -> void:
	var s := swallower
	swallowed = false
	swallower = null
	if s != null and is_instance_valid(s):
		if move_out:
			global_position = s.exit_point()
		s.on_player_left()


# 時間 age 秒たったときの、連打 1 回の効き (1 → MASH_MIN)
static func mash_k(age: float) -> float:
	return clampf(1.0 - maxf(age, 0.0) * MASH_FADE, MASH_MIN, 1.0)


# 連打 1 回の効きめの倍率 (スマホだけ大きい)
func mash_boost() -> float:
	return TOUCH_MASH if game != null and game.get("touch") != null else 1.0


func struggle(amount: float) -> void:
	if squeeze != null:
		squeeze.push_back(amount)
		return
	if not captured or not carry_path.is_empty():
		return
	amount *= mash_boost()
	if swallowed:
		amount *= mash_k(cap_time)
	if swallowed and auto_release():
		swallow_t = maxf(swallow_t - SWALLOW_MASH * amount, SWALLOW_MIN - cap_time)
		cap_pulse = 1.0
		if squeak_cd <= 0.0:
			squeak_cd = 0.09
			game.sfx.play("blub", -9.0, randf_range(1.1, 1.5))
		return
	doze_asleep = false
	cap_progress += amount
	cap_pulse = 1.0
	_say("struggle")
	if squeak_cd <= 0.0:
		squeak_cd = 0.07
		game.sfx.play("squeak", -5.0, 0.9 + 0.5 * cap_progress / maxf(cap_strength, 1.0))


func _throw_needle() -> void:
	var slow := HAND_SLOW if dominant_bound() else 1.0     # 利き手が泡に包まれているときは、連射がおそい
	needle_cd = 0.3 * slow
	needles = maxi(0, needles - 1)
	needle_regen = 0.0
	throw_len = 0.2 * slow
	throw_t = throw_len
	if needles == 0:
		game.sfx.play("click", -6.0)
	var muzzle := global_position + Vector3(0, 1.15 * size_scale, 0)
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var best_dir := fwd
	var best_score := 999.0
	for t in get_tree().get_nodes_in_group("target"):
		var ap: Vector3 = t.aim_point()
		var to := ap - muzzle
		var flat := Vector3(to.x, 0, to.z)
		var d := flat.length()
		if d < 0.3 or d > 17.0:
			continue
		var ang := fwd.angle_to(flat / d)
		# 指では細かく狙えないので、スマホでは自動の狙いを広くする
		if ang > (0.26 + 0.6 / d) * (1.7 if game.get("touch") != null else 1.0):
			continue
		if not game.level.los(muzzle, ap):
			continue
		var score := ang * 10.0 + d * 0.06
		if t.has_method("aim_bias"):
			score += t.aim_bias()
		if score < best_score:
			best_score = score
			best_dir = to.normalized()
	var dirs: Array = [best_dir]
	if spread_t > 0.0:
		# 散弾針: 3方向に投げる
		dirs.append(best_dir.rotated(Vector3.UP, 0.2))
		dirs.append(best_dir.rotated(Vector3.UP, -0.2))
	for d in dirs:
		var n: Node3D = NeedleScript.new()
		n.game = game
		n.tiny = has_status("shrink")
		n.dir = d
		n.position = muzzle + (d as Vector3) * 0.5
		game.level.add_child(n)
	face_yaw = atan2(-best_dir.x, -best_dir.z)
	game.sfx.play("needle", -7.0)


# ---- シャボン玉からの効果 ----

# 出禁の泡なら、出る泡に置きかえる (どこから来た泡でも、ここで最後に確かめる)
func _allowed(kind: String) -> String:
	if ban_free or game == null or not game.has_method("sub_kind"):
		return kind
	return game.sub_kind(kind)


func _banned(kind: String) -> bool:
	return not ban_free and game != null and game.has_method("is_banned") and game.is_banned(kind)


# 出禁にした泡が体についていたら、はじく (オプションで出禁にしたとき)
func drop_banned() -> void:
	if _banned("bind"):
		limb_t.fill(0.0)
	for k in status.keys():
		if _banned(k):
			status.erase(k)
	if _banned("sticky"):
		land_stick = 0.0
	if _banned("hypno"):
		status.erase("sleep")


func hit_by_bubble(kind: String, power: float, dir: Vector3 = Vector3.ZERO) -> bool:
	if frozen:
		return false
	# 「つかまっている間の敵の攻撃」: 泡の中・丸呑み・挟まれていても、状態異常と手足の泡は受ける
	if captured and onslaught() > 0 and not ending_hold:
		if not (swallowed or squeeze != null):
			reinforce(power * 0.2)
		var extra := _allowed(kind)
		if extra == "bind":
			add_bind(1)
		elif not (extra in ["capture", "return", "bounce", "rainbow"]):
			apply_status(extra)
		return true
	if swallowed or squeeze != null:
		return false
	if captured:
		reinforce(power * 0.2)
		return true
	if invuln > 0.0:
		return false
	if _use_shield():
		return true
	kind = _allowed(kind)
	match kind:
		"capture":
			capture(power)
		"bind":
			add_bind(1)
		"return":
			if game.level.def.get("return_to_boss", false):
				capture(power, "オレンジの泡に包まれた! 魔女の方へ吸い寄せられていく…!", {"tint": FX.kind_color("return"), "return_t": 5.0})
			else:
				capture(power, "オレンジの泡に包まれた! 早く割らないと灯火まで運び戻される!", {"tint": FX.kind_color("return"), "return_t": 6.0})
		"bounce":
			var d := Vector3(dir.x, 0, dir.z)
			if d.length() < 0.1:
				d = Basis(Vector3.UP, face_yaw).z
			knock(d.normalized() * 11.0 + Vector3(0, 4.0, 0), 0.5)
			game.sfx.play("boing")
			game.message("ぼよよんっ! 弾むシャボン玉に弾き飛ばされた!")
		"rainbow":
			var pool: Array = FX.EFFECT_KINDS.filter(func(e: String) -> bool: return not _banned(e))
			var k: String = pool[randi() % pool.size()]
			game.message("虹色のシャボン玉… 何が起こるかはお楽しみ!", 1.5)
			return hit_by_bubble(k, power, dir)
		_:
			apply_status(kind)
	return true


# opts: tint(色) / carry(運ばれる道筋) / speed / after(止まった後の膜の厚さ) / return_t(帰還までの秒数) / force(無敵を無視)
func capture(power: float, msg: String = "", opts: Dictionary = {}) -> void:
	if frozen:
		return
	if captured:
		reinforce(power * 0.2)
		return
	if invuln > 0.0 and not opts.get("force", false):
		return
	if not opts.get("force", false) and _use_shield():
		return
	captured = true
	doze_asleep = false
	pin_at = Vector3.INF
	if has_status("shrink"):
		power *= 1.3
	power *= _opt_film()
	cap_base = power
	cap_strength = power
	cap_progress = 0.0
	cap_time = 0.0
	cap_drift_t = 0.0
	cap_pulse = 0.0
	limb_t.fill(0.0)
	land_stick = 0.0
	release_snare()
	dash_t = 0.0
	knock_t = 0.0
	velocity *= 0.2
	carry_path = opts.get("carry", []).duplicate()
	carry_speed = opts.get("speed", 6.0)
	carry_after = opts.get("after", 10.0)
	carry_roll = opts.get("roll", false)
	if not carry_roll and not carry_path.is_empty():
		carry_path = smooth_path(global_position, carry_path)
		carry_base = global_position
		carry_t = 0.0
		carry_gone = 0.0
		carry_settle = 0.0
	return_t = opts.get("return_t", 0.0)
	return_max = return_t
	var tint: Color = opts.get("tint", CAP_TINT)
	if tint == CAP_TINT and has_status("allure"):
		tint = FX.kind_color("allure")
	cap_tint = tint
	cap_tint_amount = 0.12 if tint == CAP_TINT else 0.45
	cap_mat.set_shader_parameter("tint", tint)
	cap_mat.set_shader_parameter("tint_amount", cap_tint_amount)
	_clear_cling()
	cap_bubble.visible = true
	cap_bubble.scale = Vector3.ONE * 0.3
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(cap_bubble, "scale", Vector3.ONE * cap_r(), 0.35)
	game.stat_captures += 1
	game.sfx.play("capture")
	if msg == "":
		msg = "ぷるんっ… シャボン玉に閉じ込められた!"
	if has_status("allure") or has_status("hypno"):
		msg = tr(msg)
	if has_status("allure"):
		msg += "  " + tr("(泡魅了で気力の減りが速い!)")
	if has_status("hypno"):
		msg += "  " + tr("(催眠でもがく力が抜けていく…)")
	game.message(msg)
	_say("capture")


# 主人公のひとりごと (セリフの変更で足した人だけ出る)
func _say(event: String) -> void:
	if game != null and game.has_method("say"):
		game.say(event)


# ころころ… シャボン玉ごと転がされて path の終わりまで運ばれる (ほかの泡に閉じ込められていても、包み直して運ぶ)
func roll_away(path: Array, msg: String, speed: float = 7.5, after: float = 7.0) -> void:
	if frozen or swallowed:
		return
	if squeeze != null:
		squeeze.finish("released")     # 膜に挟まれていても、包み直して運ぶ
	if captured:
		_end_ride()
		captured = false
		carry_path.clear()
		return_t = 0.0
	capture(14.0, msg, {"carry": path, "speed": speed, "after": after, "roll": true, "force": true})


func reinforce(amount: float) -> void:
	if not captured or swallowed or squeeze != null:
		return
	var cap := cap_base * 1.7
	if cap_strength >= cap:
		return
	cap_strength = minf(cap, cap_strength + amount)
	cap_pulse = 1.0
	game.sfx.play("blub", -4.0)
	game.message("泡が重なって、シャボン玉の膜が厚くなった…!")


# 泡の大塔の天井に包まれた (いまの泡は割れない)
func sweep_hold() -> void:
	swept = true
	sweep_hp = hp
	cap_strength = 1.0e9
	cap_base = cap_strength


# ゲームオーバーの部屋や塔の天井の、抜け出せない包まれ方か
func held_forever() -> bool:
	if not (ending_hold or swept) or not captured:
		return false
	if squeeze != null:
		return is_instance_valid(squeeze) and squeeze.forever
	if swallowed:
		return swallow_total > 1.0e8
	return cap_strength > 1.0e8


func escape() -> void:
	if not captured or held_forever():
		return
	if squeeze != null:
		squeeze.finish("released")
		invuln = 2.0
		pull_immune = PULL_IMMUNE
		game.sfx.play("bigpop")
		game.stat_escapes += 1
		_say("escape")
		return
	if swallowed:
		_leave_swallower(true)
	_end_ride()
	captured = false
	doze_asleep = false
	pin_at = Vector3.INF
	carry_path.clear()
	return_t = 0.0
	cap_bubble.visible = false
	_start_cling()
	cap_progress = 0.0
	invuln = 2.0
	pull_immune = PULL_IMMUNE
	velocity = Vector3(0, 3.0, 0)
	FX.pop(game.level, global_position + Vector3(0, 0.95, 0), CAP_TINT, 1.3)
	game.sfx.play("bigpop")
	game.stat_escapes += 1
	_say("escape")


# 触手に足をとらえられる (pit_tentacle.gd の "snare")。とらえた: true / はじいた・すでにとらえられている: false
func snare(dur: float, by = null) -> bool:
	if frozen or captured or invuln > 0.0 or snare_t > 0.0 or squeeze != null or swallowed:
		return false
	if _use_shield():
		return false
	snare_t = minf(stick_dur(dur), 9.0)
	snare_age = 0.0
	snare_by = by
	velocity.x = 0.0
	velocity.z = 0.0
	dash_t = 0.0
	knock_t = 0.0
	game.sfx.play("blub", -2.0)
	_say("status")
	return true


# 触手のほうから放す / 脱出・泡に包まれたとき
func release_snare() -> void:
	snare_t = 0.0
	snare_by = null


func _tick_snare(delta: float) -> void:
	if snare_t <= 0.0:
		return
	if captured or frozen or swallowed or snare_by == null or not is_instance_valid(snare_by):
		release_snare()
		return
	var pressed := 0
	for a in STRUGGLE_ACTIONS:
		if _just(a):
			pressed += 1
	snare_age += delta
	if pressed > 0:
		snare_t -= 0.45 * float(mini(pressed, 2)) * mash_k(snare_age) * mash_boost()
		cap_pulse = 1.0
		game.sfx.play("squeak", -10.0, randf_range(0.8, 1.1))
	snare_t -= delta
	if snare_t <= 0.0:
		release_snare()
		game.message("ぷるんっ! 足にからみついた触手をふりほどいた!", 2.0)


func knock(v: Vector3, t: float = 0.45) -> void:
	if frozen or captured:
		return
	velocity = v
	knock_t = t
	dash_t = 0.0


# 泡の手錠・足かせ: まだ自由な手足のどれかがランダムに泡で包まれる
func add_bind(n: int = 1, msg: String = "") -> void:
	if frozen or spared() or invuln > 0.0:
		return
	# 手錠・足かせが出禁のとき (泡沼やスライムなど) は、代わりの泡の効果になる
	if _banned("bind"):
		var other := _allowed("bind")
		if other == "capture":
			capture(14.0)
		else:
			apply_status(other)
		return
	# 両手両足がもう全部泡に包まれている → 次の泡で全身を包まれる
	if bind_count() >= MAX_BINDS:
		limb_t.fill(0.0)
		game.sfx.play("blub", -2.0)
		capture(18.0, "両手両足の泡がふくらんで… 全身を包み込んでしまった!")
		return
	var got: Array = []
	var old_limbs: Array = []
	for li in 4:
		if limb_t[li] > 0.0:
			old_limbs.append(li)
	var legs_before := legs_bound()
	var arms_before := arms_bound()
	var dominant_before := dominant_bound()
	for i in n:
		var free: Array = []
		for li in 4:
			if limb_t[li] <= 0.0:
				free.append(li)
		if free.is_empty():
			break
		var li: int = free[randi() % free.size()]
		limb_t[li] = extend_dur(stick_dur(BIND_DUR))
		got.append(LIMB_NAMES[li])
	# 泡効果の累積: 前からついている手足の泡も、時間が延びる
	var extended := false
	if stacks() and not got.is_empty():
		for li in old_limbs:
			limb_t[li] = minf(FOREVER_T, limb_t[li] + stick_dur(BIND_DUR))
			extended = true
	game.sfx.play("blub", -2.0)
	var text: String = tr(msg if msg != "" else "泡が手足にくっついた!")
	if not got.is_empty():
		var hands := got.filter(func(s: String) -> bool: return s == LIMB_NAMES[0] or s == LIMB_NAMES[1]).size()
		var what := "手錠" if hands == got.size() else ("足かせ" if hands == 0 else "手錠と足かせ")
		text += tr("【%sに泡の%s】") % [Lang.join(got), tr(what)]
	if bind_count() >= MAX_BINDS:
		text = "両手両足がぜんぶ泡に包まれた! (次に泡を受けると、全身を包み込まれてしまう…)"
	elif legs_bound() and not legs_before:
		text = "両足が大きな泡玉に包まれた! 引きずって歩くことしかできない (ジャンプ・ダッシュ不可)"
	elif arms_bound() and not arms_before:
		text = "両手が泡のグローブに包まれた! 針が投げられない!"
	elif dominant_bound() and not dominant_before:
		text = "利き手が泡に包まれた! 針の連射がおそくなる"
	elif extended:
		text += "  " + tr("(前からの泡の時間も延びた)")
	if has_status("allure") and not got.is_empty():
		text += "  " + tr("(泡魅了で長引く!)")
	game.message(text)
	if not got.is_empty():
		_say("bind")


func apply_status(kind: String, dur: float = -1.0) -> void:
	if frozen or spared() or invuln > 0.0:
		return
	if _banned(kind):
		kind = _allowed(kind)
		dur = -1.0
		if kind == "capture":
			capture(14.0)
			return
		if kind == "bind":
			add_bind(1)
			return
	if kind == "gum":
		apply_gum(dur)
		return
	if kind == "sleepy":
		add_sleepy()
		return
	var d: float = dur if dur > 0.0 else float(STATUS_DUR.get(kind, 6.0))
	var lengthened := false
	if not FIXED_STATUS.has(kind):
		d = stick_dur(d)
		if kind != "allure" and kind != gimmick():
			var d2 := extend_dur(d)
			lengthened = d2 > d
			d = d2
	# 泡効果の累積: 同じ効果がもう付いていたら、時間を足す (昏睡と層の異変は足さない)
	var added := stacks() and not FIXED_STATUS.has(kind) and kind != gimmick() and status.has(kind)
	if added:
		status[kind] = minf(FOREVER_T, float(status[kind]) + d)
	else:
		status[kind] = maxf(float(status.get(kind, 0.0)), d)
	if kind == "hiccup":
		hic_t = 0.6
	game.sfx.play("debuff", -2.0)
	if added and float(status[kind]) < 99999.0:
		game.message(tr("同じ泡が重なって【%s】の時間が延びた! (のこり %d 秒)") % [tr(STATUS_NAMES.get(kind, kind)), ceili(float(status[kind]))], 2.5)
	else:
		var smsg: String = tr(STATUS_MSG.get(kind, "泡の呪いを受けた!"))
		if lengthened:
			smsg += "  " + tr("(泡魅了で長引く!)")
		game.message(smsg)
	_say("status")


# ---- フーセンガムの呪い ----

# 口にガムがつく (偽宝箱から)。ゆっくりふくらんで、時間がくると全身を包む
func apply_gum(dur: float = -1.0) -> void:
	if frozen or captured or invuln > 0.0 or swallowed or squeeze != null or has_status("gum") or _banned("capture"):
		return
	gum_total = dur if dur > 0.0 else float(STATUS_DUR["gum"])
	status["gum"] = gum_total
	gum_t = 0.0
	game.sfx.play("debuff", -2.0)
	game.message(STATUS_MSG["gum"])
	_say("status")


# ふくらんだ割合 (0 〜 1)
func gum_progress() -> float:
	if not has_status("gum"):
		return 0.0
	return clampf(1.0 - float(status["gum"]) / maxf(gum_total, 0.1), 0.0, 1.0)


# 敵の攻撃で割れる大きさか
func gum_big() -> bool:
	return has_status("gum") and gum_progress() >= GUM_POP_AT


func _gum_mouth() -> Vector3:
	return tilt.global_transform * Vector3(0, 0.52, -0.3)


# 敵の攻撃を受けて、ガムが割れる: 呪いが解けて、その攻撃は受けない
func _pop_gum() -> void:
	status.erase("gum")
	invuln = maxf(invuln, 0.8)
	FX.pop(game.level, _gum_mouth(), GUM_COLOR, 1.6)
	FX.pop(game.level, _gum_mouth() + Vector3(0, 0.1, 0), GUM_COLOR.lightened(0.4), 0.9)
	game.sfx.play("bigpop")
	game.notice("ぱちんっ! 大きくなったフーセンガムが敵の攻撃で割れた! 顔のガムもはがれて、呪いが解けた!", 3.5)


# 時間切れ: ガムが顔をおおうほど大きくなり、そのまま全身を包みこむ
func _gum_engulf() -> void:
	game.sfx.play("blub", -2.0, 0.8)
	capture(GUM_CAP_POWER, "ぷくぅ~っ… フーセンガムが大きくなりすぎて、そのまま全身を包みこんでしまった!", {"tint": GUM_COLOR, "force": true})


# ---- 眠気 → うとうと催眠 (泡羊) ----

# 眠気シャボンを 1 つ受けた。最初の 1 つから一定時間のうちに SLEEPY_NEED 個たまると、うとうと催眠になる
func add_sleepy() -> void:
	if has_status("doze") or swallowed or squeeze != null:
		return
	if not has_status("sleepy"):
		sleepy_n = 0
		status["sleepy"] = float(STATUS_DUR["sleepy"])
	sleepy_n += 1
	game.sfx.play("debuff", -2.0)
	if sleepy_n >= SLEEPY_NEED:
		_start_doze()
		return
	game.message(tr("ふわぁ… 眠気がたまってきた… (%d / %d)  続けて受けると、うとうとしてしまう!") % [sleepy_n, SLEEPY_NEED])
	_say("status")


func _start_doze() -> void:
	status.erase("sleepy")
	sleepy_n = 0
	doze_total = float(STATUS_DUR["doze"])
	status["doze"] = doze_total
	# 催眠も重なる (そのあとの閉じ込めは、もがく力が抜けていく)。煙を吸ったときの昏睡 (動けない) にもなる
	if not _banned("hypno"):
		status["hypno"] = maxf(float(status.get("hypno", 0.0)), doze_total + 8.0)
		status["sleep"] = maxf(float(status.get("sleep", 0.0)), doze_total)
		gas_immune = maxf(gas_immune, doze_total + 1.0)
	dash_t = 0.0
	game.sfx.play("debuff")
	game.message(STATUS_MSG["doze"])
	_say("status")


func doze_progress() -> float:
	if not has_status("doze"):
		return 0.0
	return clampf(1.0 - float(status["doze"]) / maxf(doze_total, 0.1), 0.0, 1.0)


# うとうと催眠が終わる: 大きくなった鼻ちょうちんに取りこまれる
func _doze_engulf() -> void:
	game.sfx.play("blub", -2.0, 0.7)
	capture(DOZE_CAP_POWER, "ぷぅ~っ… 大きくふくらんだ鼻ちょうちんが、ふわりと全身を包みこんだ… すやすや…", {"tint": FX.kind_color("sleepy"), "force": true})
	doze_asleep = captured and not swallowed and squeeze == null


# 口のガムと鼻ちょうちんを、毎フレーム動かす
func _update_gum(delta: float) -> void:
	var hide := photo_hidden or captured or swallowed or squeeze != null
	var gp := gum_progress()
	gum_bubble.visible = has_status("gum") and not hide and not view_fp()
	if gum_bubble.visible:
		# ゆっくりふくらむ。終わりに近づくほど速く、ぷるぷる揺れる
		# 最後はプレイヤーの背丈ほど (GUM_MAX_R) になり、口の前から体のまわりへ位置もずれていく
		var gm := fmv("gum")
		var r := lerpf(0.04, GUM_MAX_R, pow(gp, 1.25)) * fsz("gum")
		var wob := 1.0 + sin(Time.get_ticks_msec() * (0.006 + gp * 0.012) * gm) * (0.02 + gp * 0.05) * gm
		gum_bubble.scale = Vector3(wob, 2.0 - wob, wob) * r
		var gum_mouth_at := Vector3(0, 0.52 + r * 0.12, -0.16 - r * 0.9)
		gum_bubble.position = gum_mouth_at.lerp(Vector3(0, 0.02, -0.3), smoothstep(0.4, 1.0, gp)) + fpos("gum")
		gum_t -= delta
		if gum_t <= 0.0:
			gum_t = lerpf(2.6, 0.9, gp) / maxf(gm, 0.3)
			if game != null:
				game.sfx.play("blub", -12.0, 1.3 - gp * 0.4)
	var dp := doze_progress()
	nose_bubble.visible = has_status("doze") and not hide and not view_fp()
	if nose_bubble.visible:
		# 寝息に合わせて、ふくらんだりしぼんだり。だんだん大きくなる
		# 最後はプレイヤーの背丈ほど (NOSE_MAX_R) になり、鼻の前から体のまわりへ位置もずれていく
		var nm := fmv("nose")
		var br := 1.0 - 0.12 * nm + 0.12 * nm * sin(Time.get_ticks_msec() * 0.0021)
		var nr := lerpf(0.04, NOSE_MAX_R, pow(dp, 1.15)) * br * fsz("nose")
		nose_bubble.scale = Vector3.ONE * nr
		var nose_at := Vector3(0.05 + nr * 0.1, 0.5, -0.2 - nr * 0.85)
		nose_bubble.position = nose_at.lerp(Vector3(0, 0.02, -0.3), smoothstep(0.4, 1.0, dp)) + fpos("nose")


# 清めの泉で洗い流せる泡がついているか (層の異変の効果は数えない)
func has_removable_bubbles() -> bool:
	if bind_count() > 0 or land_stick > 0.0 or snare_t > 0.0:
		return true
	for k in status:
		if k != gimmick():
			return true
	return false


# ギャラリーの C キー / 清めの泉: 体についた泡 (閉じ込め・手錠足かせ・状態異常) をぜんぶはじく
func clear_bubbles() -> bool:
	if ending_hold or swept:
		return false
	var had := captured or bind_count() > 0 or land_stick > 0.0 or snare_t > 0.0
	release_snare()
	for k in status.keys():
		if k != gimmick():
			status.erase(k)
			had = true
	if not had:
		return false
	if captured:
		escape()
	limb_t.fill(0.0)
	land_stick = 0.0
	release_snare()
	_clear_cling()
	FX.pop(game.level, global_position + Vector3(0, 0.95, 0), Color(0.8, 0.95, 1.0), 1.6)
	game.sfx.play("bigpop")
	return true


# いま体についていて、香水でほどける泡 (状態異常の名前と、泡が付いた手足の番号)。層の異変の効果は数えない
func removable_list() -> Array:
	var out: Array = []
	for k in status:
		if k != gimmick():
			out.append(k)
	if land_stick > 0.0 and not out.has("sticky"):
		out.append("sticky")
	for i in 4:
		if limb_t[i] > 0.0:
			out.append(i)
	return out


# ギャラリーでは、香水と護符を何度でも使える (見学用)
func unlimited_items() -> bool:
	return game != null and game.get("gallery_mode") == true


# R: 泡ほどきの香水。体についた泡のうち、ランダムに 1 つ〜全部がほどける (閉じ込めている泡そのものは割れない)
#  count: テスト用 (0 ならランダム)
func use_remedy(count: int = 0) -> bool:
	if ending_hold or swept:
		return false
	if remedies <= 0 and not unlimited_items():
		game.notice("泡ほどきの香水を持っていない!", 1.8)
		return false
	var list := removable_list()
	if list.is_empty():
		game.notice("体にほどける泡はついていない (香水は取っておこう)", 2.2)
		return false
	if not unlimited_items():
		remedies -= 1
	list.shuffle()
	var n := clampi(count, 1, list.size()) if count > 0 else randi_range(1, list.size())
	var gone: Array = []
	for i in n:
		var e = list[i]
		if e is int:
			limb_t[e] = 0.0
			gone.append(tr("%sの泡") % tr(LIMB_NAMES[e]))
		else:
			status.erase(e)
			if e == "sticky":
				land_stick = 0.0
			gone.append(tr(STATUS_NAMES.get(e, e)))
	for i in 10:
		FX.pop(game.level, global_position + Vector3(randf_range(-0.5, 0.5), randf_range(0.3, 1.7), randf_range(-0.5, 0.5)) * Vector3(1, size_scale, 1), Color(0.86, 0.74, 1.0), 0.22)
	game.sfx.play("heal")
	if n >= list.size():
		game.notice("ふわっといい香りが広がって… 体についていた泡が、ぜんぶほどけた!", 3.5)
	else:
		game.notice(tr("ふわっといい香りが広がって… 【%s】がほどけた! (のこり %d)") % [Lang.join(gone), list.size() - n], 3.5)
	return true


func heal(v: float) -> void:
	hp = minf(max_hp, hp + v)


func clear_effects() -> void:
	swept = false
	if squeeze != null:
		squeeze.finish("released")
	cramped = null
	lie_blend = 0.0
	if swallowed:
		_leave_swallower(false)
	_end_ride()
	_clear_cling()
	ring_k = 0.0
	float_ring.visible = false
	bath_t = 0.0
	captured = false
	doze_asleep = false
	pin_at = Vector3.INF
	cap_bubble.visible = false
	cap_progress = 0.0
	carry_path.clear()
	return_t = 0.0
	limb_t.fill(0.0)
	status.clear()
	dash_t = 0.0
	knock_t = 0.0
	float_blend = 0.0
	float_y = 0.0
	float_t = 0.0
	foam_t = 0.0
	land_stick = 0.0
	pad_v = 0.0
	gas_immune = 0.0
	pull_immune = 0.0
	velocity = Vector3.ZERO
	size_scale = 1.0


# 体についた泡はそのままで、場所だけ移す (ギャラリーのワープ)
func move_to(pos: Vector3, new_yaw: float) -> void:
	global_position = pos + Vector3(0, 0.05, 0)
	velocity = Vector3.ZERO
	last_safe = pos
	yaw = new_yaw
	face_yaw = new_yaw
	pitch = -0.3
	invuln = maxf(invuln, 1.5)
	cam_pivot.global_position = global_position + Vector3(0, 1.5, 0)
	update_camera(1.0)


func place(pos: Vector3, new_yaw: float) -> void:
	clear_effects()
	global_position = pos + Vector3(0, 0.05, 0)
	last_safe = pos
	yaw = new_yaw
	face_yaw = new_yaw
	pitch = -0.3
	invuln = 1.5
	needle_cd = 0.5
	remedy_wait = 0.25
	needles = NEEDLE_MAX
	cam_pivot.global_position = global_position + Vector3(0, 1.5, 0)
	update_camera(1.0)


# ---- 見た目 ----

# 体についた泡の見た目 (大きさ・位置・動きは、モデルごとの「泡のあわせ方」(fit) を掛ける)。
#  設定画面のプレビューの人形も、これだけを毎フレーム呼ぶ。
func _animate_bubbles(delta: float) -> void:
	var legs := legs_bound() and not captured
	var arms := arms_bound() and not captured
	model.scale = Vector3.ONE * float(fit["scale"])
	# 両足が大泡のときは腕の構えが変わるので、手首の泡は専用の大きさ・位置 (標準のままなら「手首」と同じ)
	var wrist_g := "wristb" if legs and not Fit.is_group_standard(fit, "wristb") else "wrist"
	for i in bind_bubbles.size():
		var bb: MeshInstance3D = bind_bubbles[i]
		bb.visible = limb_t[i] > 0.0 and not captured and not (i >= 2 and legs)
		# 両手とも捕まると、手首の泡がふくらんで泡のグローブになる
		var bg := wrist_g if i < 2 else "ankle"
		bb.scale = Vector3.ONE * (0.34 if (i < 2 and arms) else 0.24) * fsz(bg)
		bb.position = (bb.get_meta("fit_pos") as Vector3) + fpos(bg, 1.0 if i % 2 == 0 else -1.0)
	leg_ball.visible = legs
	if legs:
		var lm := fmv("legball")
		leg_ball.scale = Vector3.ONE * 0.46 * fsz("legball") * (1.0 + sin(Time.get_ticks_msec() * 0.006 * lm) * 0.03 * lm)
		leg_ball.position = (leg_ball.get_meta("fit_pos") as Vector3) + fpos("legball")
	var sticky := has_status("sticky") and not captured
	var tt := Time.get_ticks_msec() * 0.001
	for i in sticky_bits.size():
		var sb: MeshInstance3D = sticky_bits[i]
		sb.visible = sticky
		if sticky:
			# ねっとり ぷるぷる揺れる
			var base_r: float = sb.get_meta("r", -1.0)
			if base_r < 0.0:
				base_r = sb.scale.x
				sb.set_meta("r", base_r)
			var sm := fmv("sticky")
			var w := 1.0 + sin(tt * 3.1 * sm + i * 1.7) * 0.08 * sm
			sb.scale = Vector3(w, 2.0 - w, w) * base_r * fsz("sticky")
			sb.position = (sb.get_meta("fit_pos") as Vector3) + fpos("sticky", (1.0 if (i / 2) % 2 == 0 else -1.0) if i < 8 else 1.0)
	head_bubble.visible = has_status("blind")
	if head_bubble.visible:
		head_bubble.scale = Vector3.ONE * 0.4 * fsz("head")
		head_bubble.position = Vector3(0, 1.57, 0) + fpos("head")
	allure_ring.visible = has_status("allure")
	if allure_ring.visible:
		allure_ring.rotation.y += delta * 3.0 * fmv("allure")
		allure_ring.scale = Vector3.ONE * fsz("allure")
		allure_ring.position = Vector3(0, 1.85, 0) + fpos("allure")
	hypno_ring.visible = has_status("hypno")
	if hypno_ring.visible:
		var hm := fmv("hypno")
		hypno_ring.rotation.y -= delta * 1.4 * hm
		hypno_ring.scale = Vector3.ONE * fsz("hypno")
		hypno_ring.position = Vector3(0, 1.62 + sin(Time.get_ticks_msec() * 0.003 * hm) * 0.05 * hm, 0) + fpos("hypno")
	_update_confuse(delta)
	_update_gum(delta)
	var sleeping := has_status("sleep") and not captured
	for i in sleep_bubbles.size():
		var zb: MeshInstance3D = sleep_bubbles[i]
		zb.visible = sleeping
		if sleeping:
			var u := fposmod(Time.get_ticks_msec() * 0.0006 * fmv("sleep") + i / 3.0, 1.0)
			zb.position = Vector3(0.15 + u * 0.25, 1.75 + u * 0.7, 0.05) + fpos("sleep")
			zb.scale = Vector3.ONE * (0.05 + 0.03 * i) * (0.4 + u) * fsz("sleep")
	shield_bubble.visible = shield > 0 and not captured and not photo_hidden
	cap_bubble.visible = captured and not swallowed and squeeze == null and not photo_hidden
	if squeeze == null:
		lie_blend = move_toward(lie_blend, 0.0, delta * 4.0)
	_update_float(delta)
	_update_heavy(delta)
	_update_ring(delta)
	_update_cling(delta)
	tilt.scale = Vector3.ONE * size_scale
	tilt.position.y = 0.95 * size_scale + float_y + clip_lift * size_scale
	shield_bubble.position.y = 0.95 + float_y
	cap_bubble.position = _cap_at(0.95 * size_scale)
	if captured and not carry_roll and not carry_path.is_empty() and carry_t > 0.4:
		# 漂っている間、泡はゆったりと形がゆれる
		var jelly := sin(carry_t * 3.6) * 0.045
		cap_bubble.scale = Vector3(1.0 - jelly * 0.5, 1.0 + jelly, 1.0 - jelly * 0.5) * cap_r()
	_update_water(delta)
	_apply_fit_look(delta)
	model.visible = captured or invuln <= 0.0 or int(invuln * 14.0) % 2 == 0


func _animate(delta: float) -> void:
	_animate_bubbles(delta)
	clip_body = Vector3.ZERO
	clip_lift = 0.0
	var legs := legs_bound() and not captured
	var sleeping := has_status("sleep") and not captured

	if squeeze != null and is_instance_valid(squeeze):
		_animate_squeeze(delta)
		return
	if captured:
		var s := cap_pulse
		var riding: bool = ride != null and is_instance_valid(ride)
		if riding or (carry_roll and not carry_path.is_empty()):
			# シャボン玉ごと転がされる
			var mv: Vector3 = ride.ride_dir() if riding else carry_path[0] - global_position
			var spd: float = ride.speed if riding else carry_speed
			mv.y = 0.0
			var ax := Vector3.UP.cross(mv.normalized()) if mv.length() > 0.05 else Vector3.RIGHT
			tilt.rotate(ax.normalized(), delta * spd / 1.2)
			cap_bubble.rotate(ax.normalized(), delta * spd / 1.3)
		else:
			# シャボン玉の中でゆっくり回りながらもがく
			var bw: Vector3 = motion["body"]
			tilt.rotation = Vector3(sin(cap_time * 0.9) * bw.x, tilt.rotation.y + delta * bw.y, cos(cap_time * 0.7) * bw.z)
		var struggle_pose := slot_pose("struggle", cap_time)
		if struggle_pose.is_empty():
			struggle_pose = Motion.pose(motion, "struggle", cap_time, s)
		for jn in struggle_pose:
			_joint_node(jn).rotation = struggle_pose[jn]
		return

	var pose := {}      # 表から作る動き (待機・歩き)。ほかの状態では空のまま
	tilt.rotation = Vector3(0, face_yaw, 0)
	var hv := Vector2(velocity.x, velocity.z).length()
	var ar := Vector3.ZERO
	var al := Vector3.ZERO
	var lr := Vector3.ZERO
	var ll := Vector3.ZERO
	var clock := Time.get_ticks_msec() * 0.001
	if sleeping and not Clips.slot_clip(clips, "sleep").is_empty():
		pose = slot_pose("sleep", clock)       # 自分で作った昏睡の動き
	elif sleeping:
		# 昏睡: こっくりこっくり、うなだれて立ち尽くす
		tilt.rotation.x = -0.25 + sin(Time.get_ticks_msec() * 0.004) * 0.08
		ar = Vector3(0, 0, 0.15)
		al = Vector3(0, 0, -0.15)
	elif has_status("float") and not Clips.slot_clip(clips, "float").is_empty():
		pose = slot_pose("float", float_t)
	elif has_status("float"):
		# 浮遊: 歩く足どりをやめて、腕を広げ、足をだらんと下げてゆらゆら漂う
		var wob := sin(float_t * 1.9)
		var lean := minf(hv / SPEED, 1.0)
		tilt.rotation.x = -0.14 * lean
		tilt.rotation.z = sin(float_t * 1.3) * 0.07
		ar = Vector3(0.15, 0, 1.15 + wob * 0.1)
		al = Vector3(0.15, 0, -1.15 + wob * 0.1)
		if legs:
			lr = Vector3(0.05, 0, 0.06)
			ll = Vector3(0.05, 0, -0.06)
		else:
			lr = Vector3(0.16 - 0.28 * lean + wob * 0.07, 0, 0.07)
			ll = Vector3(-0.04 - 0.28 * lean - wob * 0.07, 0, -0.07)
	elif cramped != null and is_instance_valid(cramped) and is_on_floor():
		# 泡壁の細道の横歩き: 両手を前の膜について、足を片方ずつ横へ送る
		walk_phase += delta * hv * Motion.SIDE_STRIDE
		var side_amp := minf(hv, 1.0)
		pose = slot_pose("side", walk_phase)
		if pose.is_empty():
			pose = Motion.pose(motion, "side", walk_phase, side_amp)      # 動きは motion.gd の表 (オプションの「モーションの設定」の「横歩き」)
		tilt.rotation.z = sin(walk_phase) * side_amp * 0.05
	elif legs and is_on_floor():
		# 両足の泡玉を引きずる: 足はそろえたまま、体を左右に揺らしてずるずる進む
		walk_phase += delta * hv * 1.6
		var sway := sin(walk_phase) * minf(hv / SPEED, 1.0)
		tilt.rotation.z = sway * 0.12
		tilt.rotation.x = -0.12 * minf(hv / 2.0, 1.0)
		lr = Vector3(0.05, 0, 0.06)
		ll = Vector3(0.05, 0, -0.06)
		ar = Vector3(-0.3 + sway * 0.4, 0, 0.6)
		al = Vector3(-0.3 - sway * 0.4, 0, -0.6)
	elif not is_on_floor() and air_t > 0.08:
		pose = slot_pose("air", air_t - 0.08)
		if pose.is_empty():
			ar = Vector3(0.3, 0, 0.9)
			al = Vector3(0.3, 0, -0.9)
			lr.x = 0.4
			ll.x = -0.3
	elif hv > 0.5:
		walk_phase += delta * hv * 1.9
		pose = slot_pose("walk", walk_phase)
		if pose.is_empty():
			pose = Motion.pose(motion, "walk", walk_phase, minf(hv / SPEED, 1.2))
	else:
		pose = slot_pose("idle", clock)
		if pose.is_empty():
			pose = Motion.pose(motion, "idle", clock, 1.0)
	# 針を投げる動き: 自分で作ったクリップがあれば、投げている間に 1 回通す
	var throw_clip := Clips.slot_clip(clips, "throw")
	if throw_t > 0.0 and not throw_clip.is_empty():
		var smp := Clips.sample(throw_clip, (1.0 - throw_t / throw_len) * float(throw_clip["len"]))
		pose = smp["joints"]
		clip_body = smp["body"]
		clip_lift = smp["lift"]
	if not pose.is_empty():
		ar = pose["arm_r"]
		al = pose["arm_l"]
		lr = pose["leg_r"]
		ll = pose["leg_l"]
	tilt.rotation += clip_body
	if has_status("doze") and not sleeping:
		# うとうと催眠: こっくり こっくり (鼻ちょうちんをふくらませながら)
		tilt.rotation.x += -0.14 + sin(Time.get_ticks_msec() * 0.0018) * 0.06
	# ひじ・ひざ・背骨・頭 (読み込んだモデルだけ動く)
	for jn in joints:
		var jv: Node3D = joints[jn]
		jv.rotation = jv.rotation.lerp(pose.get(jn, Vector3.ZERO), minf(1.0, delta * (10.0 if pose.is_empty() else 18.0)))
	if throw_t > 0.0 and throw_clip.is_empty():
		# 投げる手は、右利きなら右、左利きなら左 (利き手が泡に包まれていれば、空いているほうの手)
		var swing := 2.4 * (throw_t / throw_len) + 0.4
		if throw_limb() == 1:
			al = Vector3(swing, 0, -0.1)
		else:
			ar = Vector3(swing, 0, 0.1)
	var k := minf(1.0, delta * 18.0)
	arm_r.rotation = arm_r.rotation.lerp(ar, k)
	arm_l.rotation = arm_l.rotation.lerp(al, k)
	leg_r.rotation = leg_r.rotation.lerp(lr, k)
	leg_l.rotation = leg_l.rotation.lerp(ll, k)


# 混乱: 泡が回り、「?」が左右かわりばんこに浮かんでは消える (目立ちすぎないように、出ていない時間もある)
func _update_confuse(delta: float) -> void:
	confuse_fx.visible = has_status("confuse") and not view_fp() and not photo_hidden
	if not confuse_fx.visible:
		confuse_t = 0.0
		return
	confuse_t += delta
	var cm := fmv("confuse")
	confuse_fx.position = Vector3(0, CONFUSE_Y + sin(confuse_t * 2.6 * cm) * 0.025 * cm, 0) + fpos("confuse")
	confuse_fx.scale = Vector3.ONE * fsz("confuse")
	(confuse_fx.get_child(0) as Node3D).rotate_object_local(Vector3.UP, delta * 3.2 * cm)
	for i in confuse_marks.size():
		var q: Label3D = confuse_marks[i]
		var u := fposmod(confuse_t / CONFUSE_MARK_T + i * 0.5, 1.0)
		# 周期の 3 分の 1 だけ出る: ぽわんと現れて、少し上がりながら消える
		var a := clampf(minf(u / 0.08, (0.36 - u) / 0.12), 0.0, 1.0)
		q.visible = a > 0.01
		q.modulate.a = a * 0.95
		q.outline_modulate.a = a * 0.85
		var side := -1.0 if i == 0 else 1.0
		q.position = Vector3(side * (0.2 + u * 0.1), 0.2 + u * 0.36, 0)
		q.scale = Vector3.ONE * (0.7 + 0.3 * minf(u / 0.12, 1.0))


# 膜に挟まれている間の姿勢 (モーション設定の「挟まれ」)。上から押されたときは、あお向けに倒れる
func _animate_squeeze(delta: float) -> void:
	var lying: bool = squeeze.style == "above"
	lie_blend = move_toward(lie_blend, 1.0 if lying else 0.0, delta * 3.5)
	var s := cap_pulse
	var sw: float = squeeze.sway
	tilt.rotation = Vector3(lie_blend * PI * 0.5, face_yaw + sw * 0.35, sin(cap_time * 7.0) * 0.04 * s + sin(cap_time * 1.4) * 0.02 + sw * 0.4 * (1.0 - lie_blend))
	tilt.position.y = lerpf(0.95 * size_scale + sw * 0.16, 0.3 * size_scale, lie_blend)
	var pose := {}
	if squeeze.spread:
		pose = Motion.pose(motion, "spread", cap_time, s)       # 触手に引かれて、大の字
	else:
		pose = slot_pose("squeeze", cap_time)
		if pose.is_empty():
			pose = Motion.pose(motion, "squeeze", cap_time, s)
	for jn in pose:
		_joint_node(jn).rotation = pose[jn]


# 触手がつかむ場所 (世界座標)。i = 0 右手 / 1 左手 / 2 右足 / 3 左足。つかむ位置はモーション設定の「触手の当て方」
func limb_grip(i: int) -> Vector3:
	var root: Node3D = [arm_r, arm_l, leg_r, leg_l][clampi(i, 0, 3)]
	var tip: Node3D = bind_bubbles[clampi(i, 0, 3)]
	var f: float = Motion.tent(motion, Motion.TENT_LIMBS[clampi(i, 0, 3)] + "_pos") / 100.0
	return root.global_position.lerp(tip.global_position, f)


# 触手がつかむ位置: 手足の位置に、モーション設定の「触手の当て方」の 1 本ずつのずれを足す (体の向きに合わせる)
func tent_grip(i: int) -> Vector3:
	return limb_grip(i) + tilt.global_basis.orthonormalized() * Motion.limb_offset(motion, i)


# 浮遊の浮き沈み。いちばん下がるたびに、足もとの床に緑の波紋が広がる
func _update_float(delta: float) -> void:
	var on := has_status("float") and not captured
	if captured or (not on and float_blend <= 0.0):
		float_blend = 0.0
		float_y = 0.0
		float_t = 0.0
		return
	var prev := float_t
	float_t += delta
	float_blend = move_toward(float_blend, 1.0 if on else 0.0, delta * 2.5)
	var u := 0.5 - 0.5 * cos(float_t * TAU / FLOAT_PERIOD)
	var lift := HEAVY_FLOAT_LIFT if has_status("heavy") else 1.0
	float_y = lerpf(FLOAT_LOW, FLOAT_HIGH, u) * float_blend * size_scale * lift
	var wrapped := floorf(float_t / FLOAT_PERIOD) > floorf(prev / FLOAT_PERIOD)
	if on and (prev == 0.0 or wrapped) and is_on_floor():
		_float_ripple()


func _float_ripple() -> void:
	if game == null or game.level == null:
		return
	for i in 2:
		var m := FX.mat(Color(FX.kind_color("float"), 0.75), 0.4, 0.0, 1.4)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var ring := FX.mesh(game.level, FX.torus(0.46, 0.52), m)
		ring.add_to_group("float_ripple")
		ring.process_mode = Node.PROCESS_MODE_PAUSABLE
		ring.global_position = global_position + Vector3(0, 0.04, 0)
		ring.scale = Vector3(0.5, 0.25, 0.5) * size_scale
		ring.visible = i == 0
		var tw := ring.create_tween()
		if i > 0:
			tw.tween_interval(0.28)
			tw.tween_callback(ring.show)
		tw.tween_property(ring, "scale", Vector3(2.1, 0.25, 2.1) * size_scale, 1.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(m, "albedo_color:a", 0.0, 1.1)
		tw.tween_callback(ring.queue_free)


# 鈍足: 足もとの細かい泡がぷつぷつ揺れる。歩くと、あとに小さな泡が少し残る
func _update_heavy(delta: float) -> void:
	var on := has_status("heavy")
	var tt := Time.get_ticks_msec() * 0.001
	for arr in [heavy_bits, heavy_floor]:
		var show: bool = on and not (arr == heavy_floor and captured)
		for i in arr.size():
			var hb: MeshInstance3D = arr[i]
			hb.visible = show
			if show:
				var hm := fmv("heavy")
				hb.scale = Vector3.ONE * float(hb.get_meta("r")) * fsz("heavy") * (1.0 + sin(tt * 4.0 * hm + i * 1.9) * 0.18 * hm)
				hb.position = (hb.get_meta("fit_pos") as Vector3) + fpos("heavy", (1.0 if i < 14 else -1.0) if arr == heavy_bits else 1.0)
	if not on or captured or game == null or game.level == null or not is_on_floor():
		return
	if Vector2(velocity.x, velocity.z).length() < 1.0:
		return
	heavy_drop_t -= delta
	if heavy_drop_t > 0.0:
		return
	heavy_drop_t = 0.14
	for i in 2:
		var db := _heavy_bubble(randf_range(0.035, 0.085))
		db.process_mode = Node.PROCESS_MODE_PAUSABLE
		game.level.add_child(db)
		db.global_position = global_position + Vector3(randf_range(-0.28, 0.28), 0.07, randf_range(-0.28, 0.28)) * Vector3(1, 1, 1)
		var tw := db.create_tween()
		tw.tween_interval(randf_range(0.5, 1.1))
		tw.tween_property(db, "scale", Vector3.ONE * 0.005, 0.35)
		tw.tween_callback(db.queue_free)


# 浮遊: 胴を一周する浮き輪の泡 (かかる・切れるときに、ふくらんだりしぼんだり)
func _update_ring(delta: float) -> void:
	ring_k = move_toward(ring_k, 1.0 if has_status("float") else 0.0, delta * 3.5)
	float_ring.visible = ring_k > 0.02
	if not float_ring.visible:
		return
	var tt := Time.get_ticks_msec() * 0.001
	var rm := fmv("ring")
	var w := 1.0 + sin(tt * 2.6 * rm) * 0.035 * rm
	float_ring.scale = Vector3(w, 2.0 - w, w) * ring_k * fsz("ring")
	float_ring.position = Vector3(0, ring_h, 0) + fpos("ring")
	float_ring.rotation = Vector3(sin(tt * 1.7 * rm) * 0.06 * rm, float_ring.rotation.y + delta * 0.35 * rm, cos(tt * 1.3 * rm) * 0.06 * rm)


# 脱出したあと、はじけきれなかった小さな泡がしばらく体に残って、ひとつずつ消える (見た目だけ)
#  個数・大きさ・付く場所・形・色・残る時間は、モデルごとの「泡のあわせ方」の「脱出後の泡」(fit["cling"]) で変えられる
const CLING_ZONE_BOX := {   # 付く場所: [高さの下, 高さの上, 体からの距離, 左右だけに付くか]
	"head": [1.45, 1.75, 0.2, false], "torso": [1.05, 1.45, 0.29, false], "arms": [0.95, 1.45, 0.42, true],
	"hips": [0.75, 1.05, 0.25, false], "legs": [0.1, 0.75, 0.2, false],
}


func cling_cfg() -> Dictionary:
	return fit.get("cling", Fit.cling_std())


var cling_frozen := false     # 「泡のあわせ方」の人形: 消える前の完全な形で止めておく (編集中)
var cling_sel := -1           # 同じく、いま選んでいる自作の泡の番号 (色を変えて目立たせる)


func _start_cling() -> void:
	_clear_cling()
	var cfg := cling_cfg()
	var tint := CAP_TINT
	var col = Fit.color_of(String(cfg["color"]))
	if col != null:
		tint = col
	var life_mode: int = int(cfg["life"])
	if int(cfg.get("mode", 0)) == 1:
		# 自作: 決めた位置に、決めた泡を付ける (消える順番はランダム)
		var items: Array = cfg.get("items", [])
		for i in items.size():
			var it: Dictionary = items[i]
			var tc: Color = Fit.color_of(String(it["color"])) if Fit.color_of(String(it["color"])) != null else CAP_TINT
			if i == cling_sel:
				tc = Color(1.0, 0.92, 0.35)
			var at := Vector3(float(it["x"]), float(it["y"]), float(it["z"]))
			_cling_add(at, float(it["r"]), String(it["shape"]), tc, atan2(at.z, at.x), life_mode)
		return
	var zones: Array = cfg["zones"]
	if zones.is_empty():
		return
	var shape: String = cfg["shape"]
	for i in int(cfg["count"]):
		var zb: Array = CLING_ZONE_BOX[zones[randi() % zones.size()]]
		var a := randf() * TAU
		if zb[3]:
			a = (0.0 if randf() < 0.5 else PI) + randf_range(-0.5, 0.5)
		var y := randf_range(float(zb[0]), float(zb[1]))
		var r := float(zb[2])
		var size := randf_range(0.065, 0.14) * float(cfg["size"])
		_cling_add(Vector3(cos(a) * r, y, sin(a) * r), size, shape, tint, a, life_mode)


# 泡を 1 つ、体 (model) に付ける。at はモデルの足もとの中心からの位置、a は体から外へ向く角度
func _cling_add(at: Vector3, size: float, shape: String, tint: Color, a: float, life_mode: int) -> void:
	var cb := FX.bubble(size, tint, 0.35, 0.05)
	(cb.material_override as ShaderMaterial).set_shader_parameter("alpha_base", 0.18)
	cb.position = at
	var stretch := Vector3.ONE
	match shape:
		"drop":
			stretch = Vector3(0.78, 1.4, 0.78)
		"flat":
			cb.rotation.y = -a              # 平たい面を、体から外へ向ける
			stretch = Vector3(0.35, 1.35, 1.35)
		"chain":
			for k in [-1, 1]:
				var link := FX.bubble(0.72, tint, 0.35, 0.05)
				(link.material_override as ShaderMaterial).set_shader_parameter("alpha_base", 0.18)
				link.position = Vector3(0, 1.85 * k, 0)
				cb.add_child(link)
	var life := randf_range(1.2, 6.0)
	if life_mode == 1:
		life = randf_range(10.0, 20.0)
	cling.append({"node": cb, "life": life, "size": size, "stretch": stretch, "tint": tint, "forever": life_mode == 2 or cling_frozen, "age": randf() * 6.0})
	model.add_child(cb)


func _update_cling(delta: float) -> void:
	for i in range(cling.size() - 1, -1, -1):
		var e: Dictionary = cling[i]
		var n: MeshInstance3D = e["node"]
		e["age"] = float(e.get("age", 0.0)) + delta
		var forever: bool = bool(e.get("forever", false)) or cling_frozen
		if not forever:
			e["life"] = float(e["life"]) - delta
		var pulse := sin((float(e["age"]) if forever else float(e["life"])) * 7.0) * 0.08 * (0.0 if cling_frozen else 1.0)
		n.scale = (e.get("stretch", Vector3.ONE) as Vector3) * float(e["size"]) * (1.0 + pulse)
		if not forever and float(e["life"]) <= 0.0:
			if game != null and game.level != null and not photo_hidden:
				FX.pop(game.level, n.global_position, e.get("tint", CAP_TINT), float(e["size"]))
				game.sfx.play("pop", -22.0, randf_range(1.4, 2.0))
			n.queue_free()
			cling.remove_at(i)


func _clear_cling() -> void:
	for e in cling:
		(e["node"] as Node).queue_free()
	cling.clear()


func update_camera(delta: float) -> void:
	if first_person:
		# 一人称: 目の高さにカメラ。自分の体は隠す
		var eye := global_position + Vector3(0, 1.57 * size_scale + float_y * 0.35, 0)
		if captured:
			eye += Vector3(0, sin(cap_time * 1.6) * 0.04, 0)
		cam_pivot.global_position = cam_pivot.global_position.lerp(eye, 1.0 - exp(-delta * 30.0))
		cam_pivot.rotation = Vector3(0, yaw, 0)
		cam_arm.rotation = Vector3(pitch, 0, 0)
		cam_arm.spring_length = 0.0
		tilt.visible = _photo_cam() and not photo_hidden
		return
	var target := global_position + Vector3(0, 1.5 * maxf(size_scale, 0.7), 0)
	# 天井の花の中: ふつうの高さだとカメラが花びらの中に入って見えないので、少し下から見る
	pin_cam = move_toward(pin_cam, 1.0 if pin_at != Vector3.INF else 0.0, delta * 2.5)
	target.y -= 0.6 * pin_cam
	cam_pivot.global_position = cam_pivot.global_position.lerp(target, 1.0 - exp(-delta * 16.0))
	cam_pivot.rotation = Vector3(0, yaw, 0)
	# ゲームオーバーの姿のときは、決めた見下ろす角度のまま (天井の花の中から見渡せる)
	cam_arm.rotation = Vector3(lerpf(pitch, maxf(pitch, 0.12), 0.0 if ending_hold else pin_cam), 0, 0)
	var want := cam_dist + (1.3 if captured and cam_dist < 7.0 else 0.0)
	cam_arm.spring_length = lerpf(cam_arm.spring_length, want, minf(1.0, delta * 6.0))
	# 壁際でカメラが体にめり込むときは体を隠す
	var cd := camera.global_position.distance_to(cam_pivot.global_position)
	tilt.visible = (cd > 0.95 or captured or _photo_cam()) and not photo_hidden
