extends Node3D
# 中ボス: アルラウネ (植物の中ボス。あらあら、おっとりしゃべる)
#  下半身が大きな花の女の人。花園の広間のまん中に根をはっていて、動かない。天井までツタが伝い、天井の花はシャボン玉をふくらませて待っている。
#  ステージのギミック型: 本体は「根」に守られていて、針が効かない (根は広間の隅から生える赤紫のこぶ。plant_root.gd)。
#      根をぜんぶ壊すと、花がひらいて本体がむき出しになる (EXPOSE_T 秒)。ダメージを受けて体力が減るほど、同時に生える根が増える (1 → 4 本。最大は広間の 4 隅)。
#      むき出しの間にダメージを与えきれないと、花はとじて根を張りなおす。
#  技: 蔓 (床から生える。薙ぎ払い・泡を撃つ・足とり・まきつき・包囲 = pit_tentacle.gd の緑色のまっすぐなツタ) /
#      風 または シャボン玉の息 (床の扇形が光って向きと範囲を知らせる。前兆のあと、扇の中へ、風だけか、ドラゴンのブレスのようなシャボン玉だけ。前兆は同じ) /
#      弾む泡 (床から湧いて天井へのぼる。触れると跳ね上がり、3 回続けて跳ねると天井の花に閉じ込められる。plant_bits.gd) /
#      壁の花 (壁に花が咲いて、そこからシャボン玉を飛ばす) / 足もとの花のツタ (本体の足もとの花から、まっすぐなツタが伸びて、薙ぎ払う・足にからむ・体にまきつく・両手両足をつかむ) /
#      花の爆弾 (種を投げる。芽が出てはじけて、長く残る泡沼ができる) / 花粉の泡 (天井の花が、ふわふわ降りてくる泡を出す)。
#  根の半分 (切り捨て) は、地面から生えたツタ (RootGuard) に守られる。針で引っこめられるが、しばらくすると生え直す。近づくと反撃する。
#  花びらの旋風は作らない (作者の判断)。しゃべる (あらあら、おっとり)。やられると、花はゆっくり閉じて、泡になってほどける。

const FX = preload("res://scripts/fx.gd")
const PlantFigure = preload("res://scripts/plant_figure.gd")
const PlantSkin = preload("res://scripts/plant_skin.gd")
const PlantRoot = preload("res://scripts/plant_root.gd")
const PlantBits = preload("res://scripts/plant_bits.gd")
const PitTentacle = preload("res://scripts/pit_tentacle.gd")
const FoamPatch = preload("res://scripts/foam_patch.gd")

const MAX_HP := 40
const STAGE_HP := 10            # この体力ごとに、同時に生える根が 1 本ふえる
const SCALE := 1.45
const EXPOSE_T := 14.0          # 根をぜんぶ壊してから、花がとじるまで
const WARN_T := 0.9             # 蔓が生える前の予告
const WAKE_R := 21.0            # ここまで近づくと目を覚ます (入口の灯火を過ぎて、広間に入ったところ)
const WAKE_PAUSE := 4.8         # 目を覚ましてから、最初の技まで
const ROOT_HINT := "植物の中ボス。本体は赤紫の「根」に守られていて、針が効かない。広間の隅から生える根 (光る実のあるこぶ) を、ぜんぶ壊そう"
const WALL_FLOWERS := [8, 10, 12]   # 壁の花の数 (はじめ / 2 段階め / 怒っているとき)
const GAS_RINGS := [3.5, 6.8, 10.1, 13.4, 16.7, 20.0, 23.3]   # 花粉のガスが残る距離 (扇の中を、手前から順に)
const GAS_LIFE := 10.0          # 花粉のガスが残る時間 (怒っているときは + 2 秒)
const BOSS_KINDS := ["bind", "sticky", "hypno", "confuse", "allure", "heavy", "sleepy"]
const CORNER := Vector2(16.0, 12.0)   # まん中から、隅の根までの距離 (x, z)
const FLOWER_DROP := Vector2(1.2, 3.0)   # 天井の花の茎の長さ (花ごとにばらばら。長すぎると 2 回跳ねただけで届いてしまう)
const WIND_TELE := 2.5          # 風の前兆 (床の扇が光る。はじめの 6 割はプレイヤーに向きを合わせ、あとは動かない)
const WIND_RUN := 1.8           # 風 / シャボン玉の息がつづく時間
const WIND_HALF := 0.5          # 扇の半分の角度 (ラジアン)
const WIND_LEN := 28.0          # 扇の長さ
const WIND_FEINT := 7.4         # 風の強さ (歩く速さは 6.5)
const BOUNCE_APEX := [2.8, 4.6, 8.4]   # 弾む泡: 続けて跳ねた回数ごとの、足がとどく高さ (m)。3 回めから天井の花の高さ
const FLOWER_COUNT := 52         # 天井の花の数
const FLOWER_GAP := 2.9           # 天井の花どうしの、いちばん近い間隔 (場所はばらばら)
const FLOWER_AREA := Vector2(18.5, 13.5)   # まん中から、花が下がる範囲 (x, z)
const FLOWER_SWELL := 0.55      # 弾む泡の技のあいだ、天井のシャボン玉がふくらむ量
const BOUNCE_MAX := 110         # 同時にのぼる弾む泡の数 (怒っているときは BOUNCE_MAX_RAGE)
const BOUNCE_MAX_RAGE := 140
const GUARD_VINES := 3          # 根 1 本を守るツタの数
const GUARD_RING := 2.1         # 根からツタまでの距離
const GUARD_REGROW := 11.0      # 引っこんだツタが生え直すまで
const GUARD_OPEN := 6.0         # ぜんぶ引っこめたら、少なくともこの間は根が無防備
const GUARD_REACH := 4.8        # 守られた根にここまで近づくと、反撃してくる
const GUARD_COOL := 3.4         # 反撃の間隔

const LINES := {
	"wake": ["アルラウネ「あらあら、いらっしゃい。ゆっくりしていってね」"],
	"root1": ["アルラウネ「あらあら…わたしの根っこを折っちゃったのねえ」"],
	"root2": ["アルラウネ「まあまあ、元気な子ねえ」", "アルラウネ「あらあら、またひとつ折れちゃったわ」"],
	"expose": ["アルラウネ「あらあら、花びらがひらいちゃったわ…はずかしいわねえ」"],
	"close": ["アルラウネ「はい、おしまい。また根っこを張りなおさなくちゃ」"],
	"stage": ["アルラウネ「ふふ…ちょっとだけ、本気を出しちゃおうかしら」", "アルラウネ「あらあら、困ったわねえ。根っこをふやしましょうね」"],
	"inhale": ["アルラウネ「いくわよ〜。すぅ〜…」"],
	"blow": ["アルラウネ「ふうぅ〜…いっぱい飛んでいくわよ〜」"],
	"feint": ["アルラウネ「うふふ、びっくりした? ふうぅ〜っ」"],
	"gas": ["アルラウネ「ふうぅ〜…甘い花粉をどうぞ。ゆっくりおやすみなさい」"],
	"drowse": ["アルラウネ「お花の粉が降ってくるわよ〜。ねんねしましょうねえ」"],
	"wave": ["アルラウネ「下から、ぽこぽこ湧いてくるわよ〜。跳ねすぎちゃダメよ〜」"],
	"wall": ["アルラウネ「壁のお花さんも、咲きなさ〜い」"],
	"rootvine": ["アルラウネ「足もとのお花からも、ツタを伸ばしましょうねえ」"],
	"guard": ["アルラウネ「あらあら、大事なところは、ツタさんが守ってくれるのよ」"],
	"guard_gone": ["アルラウネ「まあ、ツタさんが…。恥ずかしいわあ」"],
	"seed": ["アルラウネ「種をまきましょうねえ。きれいに咲くのよ〜」"],
	"spore": ["アルラウネ「お花さんたち、いい香りを分けてあげてね」"],
	"catch": ["アルラウネ「あらあら、お花の中に入っちゃったのねえ。ゆっくりしていってね」"],
	"hurt": ["アルラウネ「あいたた…でも、まだ大丈夫よ」"],
}
const DIE_TEXT := "アルラウネ「あらあら…楽しかったわ…。またいらしてね…」  花はゆっくりと閉じて、無数の泡になってほどけた!"

var game
var display_name := "アルラウネ"
var hp := MAX_HP
var max_hp := MAX_HP
var hit_radius := 2.3
var active := false
var dead := false
var home := Vector3.ZERO
var phase_t := 2.5
var pit_t := 3.5
var last_attack := ""
var last_pit := ""
var queue: Array = []
var mode := "idle"         # idle / blow / feint / gas / wave / seed / spore / drowse / wallflower / rootvine
var mt := 0.0
var t := 0.0
var flash := 0.0
var stage := 1
var exposed_t := 0.0
var roots: Array = []
var corner_order: Array = []
var marks := 0              # 生える予告の数
var marked: Array = []      # 予告中の場所 (Vector3)
var floor_cells: Array = []
var decor_built := false
var ending_view := false          # ゲームオーバーの部屋: 天井から伸びたツタの先の花 (中にプレイヤー) を目の前に置いて、じっと眺める (main._hold_in_ceiling_flower)
var view_info: Dictionary = {}
var view_t := 0.0
const VIEW_GROW := 4.0            # ツタが天井から伸びきるまで (秒)
const VIEW_DIST := 3.0            # 本体から、花の泡までの距離
const VIEW_H := 6.0               # 花の泡の高さ
var foot_vines: Node3D = null
var gas_node: Node3D = null
var gas_ring := 0
var hinted_gas := false
var hinted_drowse := false
var flowers: Array = []     # [{"pos": Vector3 (床の高さの x, z), "bub": Node3D, "boost": 秒}]
var fig: Node3D
var rig: Dictionary = {}
var arm_pose := 0.0
var open_amt := 0.4
var wind_mode := ""         # "" / "blow" / "feint" / "gas" (息を吹いている間)
var wind_t := 0.0
var wind_dir := Vector3.FORWARD
var wind_age := 0.0
var wind_started := false
var wind_lock := false
var wind_cone: Node3D = null
var wind_cone_mat: StandardMaterial3D = null
var wind_chevs: Array = []
var bubble_cd := 0.0
var streaks: Array = []
var bounce_chain := 0
var wave_aim := 0.0          # 足もとから弾む泡を湧かせるまで
var bounce_last := -99.0
var wave_cd := 0.0
var wall_cache: Array = []
var guard_cd := {}          # 守られた根ごとの、反撃までの残り秒
var hinted_bounce := false
var hinted_wind := false
var hinted_guard := false
var hinted_wall := false
var hinted_base := false
var hinted_root := false
var hinted_pit := false
var hinted_wave := false
var last_say := -99.0
var hurt_said := false
var skin = null             # モデルを使うとき (plant_skin.gd の人形。上半身をおきかえる)


func _ready() -> void:
	add_to_group("target")
	add_to_group("enemy")
	add_to_group("plant_boss")
	home = position
	fig = Node3D.new()
	add_child(fig)
	rig = PlantFigure.build(fig)
	fig.scale = Vector3.ONE * SCALE
	skin = PlantSkin.build(game, fig)
	if skin != null:
		(rig["upper"] as Node3D).visible = false
		PlantSkin.fit_flower(rig, skin.clips["plant"])
	_animate(0.0)


func aim_point() -> Vector3:
	return global_position + Vector3(0, 2.0 * SCALE + (0.0 if exposed() else 0.6), 0)


# 根が生えている間は、根のほうをねらう
func aim_bias() -> float:
	return 0.0 if exposed() else 1.2


func exposed() -> bool:
	return exposed_t > 0.0


func enraged() -> bool:
	return stage >= 3


func stage_of(h: int) -> int:
	return clampi(5 - int(ceil(float(h) / float(STAGE_HP))), 1, 4)


func _later(delay: float, f: Callable) -> void:
	queue.append([delay, f])


func say(key: String, force: bool = false) -> void:
	if not force and t - last_say < 4.0:
		return
	last_say = t
	var arr: Array = LINES[key]
	game.notice(arr[randi() % arr.size()], 4.5)


func _fwd() -> Vector3:
	return -global_transform.basis.z


func muzzle() -> Vector3:
	return global_position + Vector3(0, 2.1 * SCALE, 0) + _fwd() * 1.1


func _face_to(to: Vector3, k: float) -> void:
	if to.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, k))


func _process(delta: float) -> void:
	if dead:
		return
	t += delta
	var p = game.player
	var pp: Vector3 = p.global_position
	var lv = game.level
	var to := pp - global_position
	to.y = 0.0
	var d := to.length()
	if flash > 0.0:
		flash -= delta
	if not decor_built and lv != null and lv.has_method("ceil_h"):
		_decorate()
	_tick_flowers(delta)
	_tick_streaks(delta)
	if ending_view:
		_view_tick(delta, false)
		_animate(delta)
		return
	if active:
		_tick_guards(delta)
	if not active:
		if not p.frozen and d < WAKE_R and not game.over_quiet():
			_wake()
		_animate(delta)
		return

	for i in range(queue.size() - 1, -1, -1):
		queue[i][0] -= delta
		if queue[i][0] <= 0.0:
			var f: Callable = queue[i][1]
			queue.remove_at(i)
			f.call()
	if not p.captured and not p.frozen:
		# むき出しの時間を数える (はじまりは、根をぜんぶ壊したとき)
		if exposed_t > 0.0:
			exposed_t -= delta
			if exposed_t <= 0.0:
				_close_flower()
	if not p.spared() and not p.frozen:
		# 蔓 (ときどき。むき出しの間は出さない)
		if not exposed() and mode in ["idle", "wave", "spore", "drowse", "seed"]:
			pit_t -= delta
			if pit_t <= 0.0:
				_vine_attack()
				pit_t = randf_range(2.0, 3.0) if enraged() else randf_range(2.8, 4.2)

	match mode:
		"idle":
			_face_to(to, delta * 2.5)
			arm_pose = move_toward(arm_pose, 0.0, delta * 3.0)
			if not p.spared() and not p.frozen:
				phase_t -= delta
				if phase_t <= 0.0:
					_next_attack(d)
		"blow", "feint", "gas":
			mt -= delta
			wind_age += delta
			_tick_wind(delta, to)
			if mt <= 0.0:
				_end_wind()
				_idle(_wait())
		"wave", "seed", "spore", "drowse", "wallflower", "rootvine":
			mt -= delta
			_face_to(to, delta * 3.0)
			arm_pose = move_toward(arm_pose, 1.0 if not (mode in ["spore", "drowse"]) else 0.5, delta * 3.0)
			if mode == "wave":
				_tick_wave(delta)
			if mt <= 0.0:
				_idle(_wait())
	_animate(delta)


func _physics_process(delta: float) -> void:
	if dead or not active:
		return
	_tick_bounce_fall()
	if wind_t <= 0.0:
		return
	wind_t -= delta
	var p = game.player
	if wind_mode != "feint" or p.captured or p.frozen:
		return
	for sp in game.level.wind_safe:
		var dd: Vector3 = p.global_position - (sp as Vector3)
		if Vector2(dd.x, dd.z).length() < 1.75:
			return
	# 風は、床に光る扇の中だけ
	var rel: Vector3 = p.global_position - global_position
	rel.y = 0.0
	var along := rel.dot(wind_dir)
	if along <= 0.0 or along > WIND_LEN:
		return
	if absf(wind_dir.angle_to(rel)) > WIND_HALF:
		return
	p.push(wind_dir * WIND_FEINT * (1.0 - clampf(along / WIND_LEN, 0.0, 1.0) * 0.4))


# 弾む泡で跳ねたあと: 床に降りたら (または包まれたら) 数えなおし。落ちる速さは、ふだんのジャンプと同じ
func _tick_bounce_fall() -> void:
	if bounce_chain <= 0:
		return
	var p = game.player
	if p.captured or p.frozen or (p.is_on_floor() and t - bounce_last > 0.3):
		bounce_chain = 0


func _wake() -> void:
	active = true
	phase_t = WAKE_PAUSE       # あいさつを聞いてもらってから、最初の技
	pit_t = WAKE_PAUSE + 1.5
	stage = stage_of(hp)
	_spawn_roots(_root_count())
	say("wake", true)
	if not hinted_root:
		hinted_root = true
		if not game.quiet():
			# 説明の文を出すときは、あいさつを上書きしないように 2 行で一緒に出す
			var hello: Array = LINES["wake"]
			game.message(tr(hello[0]) + "
" + tr(ROOT_HINT), 7.0)


func _wait() -> float:
	if exposed():
		return 3.4
	return maxf(1.2, 2.6 - 0.35 * float(stage - 1))


func _idle(wait: float) -> void:
	mode = "idle"
	phase_t = wait


# ---- 根・むき出し ----

func _root_count() -> int:
	return stage


func _corner_pos(i: int) -> Vector3:
	var sx := -1.0 if i % 2 == 0 else 1.0
	var sz := -1.0 if i < 2 else 1.0
	var pos := _nearest_floor(Vector3(home.x + sx * CORNER.x, 0.0, home.z + sz * CORNER.y))
	pos.y = game.level.floor_h(pos)
	return pos


# 床でない場所 (せまい部屋では隅が壁や穴) は、中心のほうへ寄せて床にする
func _nearest_floor(pos: Vector3) -> Vector3:
	var q := pos
	for i in 30:
		if _is_floor(q):
			return q
		q = q.move_toward(Vector3(home.x, pos.y, home.z), 1.5)
	return Vector3(home.x + 3.0, pos.y, home.z)


func _spawn_roots(n: int) -> void:
	_clear_guards()
	for r in roots:
		if is_instance_valid(r):
			r.queue_free()
	roots.clear()
	var order: Array = [0, 1, 2, 3]
	order.shuffle()
	corner_order = order
	for i in mini(n, 4):
		var r: Node3D = PlantRoot.new()
		r.set("game", game)
		r.set("boss", self)
		r.position = _corner_pos(order[i])
		game.level.add_child(r)
		roots.append(r)
		FX.pop(game.level, r.position + Vector3(0, 0.4, 0), Color(1.0, 0.5, 0.8), 1.6)
	# 生えた根の半分 (切り捨て) は、ツタに守られる
	for i in roots.size() / 2:
		_spawn_guards(roots[i])
	game.sfx.play("crack", 2.0)


func on_root_broken(r) -> void:
	roots.erase(r)
	if roots.is_empty() and active and not dead:
		_expose()
	elif roots.size() + 1 == _root_count():
		say("root1", true)
	else:
		say("root2")


func _expose() -> void:
	exposed_t = EXPOSE_T
	# 出している技は、そのまま続ける (根を壊しても中断しない)。手が空いていたら、少し間をおく
	if mode == "idle":
		phase_t = maxf(phase_t, 1.5)
	say("expose", true)
	game.sfx.play_at("bigpop", global_position, 0.0)
	FX.pop(game.level, global_position + Vector3(0, 2.0, 0), Color(1.0, 0.85, 0.5), 2.6)
	game.message("花がひらいて、本体がむき出しになった! (時間がたつと、花はとじて根をはりなおす)", 4.5)


func _close_flower() -> void:
	exposed_t = 0.0
	say("close", true)
	if hp > 0:
		_spawn_roots(_root_count())


func _stage_up() -> void:
	stage = stage_of(hp)
	exposed_t = 0.0
	queue.clear()
	mode = "idle"
	phase_t = 2.2
	_end_wind()
	flash = 0.4
	say("stage", true)
	_spawn_roots(_root_count())
	# 花びらから、まわりに泡をふきだす
	var n := 10
	var pool: Array = game.bubble_kinds("boss", BOSS_KINDS)
	for i in n:
		var a := TAU * float(i) / float(n)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var kind: String = pool[randi() % pool.size()] if not pool.is_empty() else "bind"
		game.level.shoot(kind, global_position + Vector3(0, 1.4, 0) + dir * 2.4, dir * 6.0, 0.5, 4.5, 0.0, 14.0)
	game.sfx.play_at("charge", global_position, 3.0)


# ---- 技を選ぶ ----

func _next_attack(_d: float) -> void:
	var options: Array = ["blow", "wave", "seed", "spore", "feint", "gas", "drowse", "wall", "rootvine"]
	if exposed():
		options = ["blow", "feint", "gas", "seed", "rootvine"]
	elif stage >= 2:
		options.append("wave")
		options.append("wall")
	options.erase(last_attack)
	# 出禁にした泡の花粉は使わない。ガスが残っている間は、重ねてまかない
	if game.bans.has("hypno") or not get_tree().get_nodes_in_group("pollen_gas").is_empty():
		options.erase("gas")
	if game.bans.has("sleepy"):
		while options.has("drowse"):
			options.erase("drowse")
	var pick: String = options[randi() % options.size()]
	last_attack = pick
	match pick:
		"blow":
			_start_blow(false)
		"feint":
			_start_blow(true)
		"gas":
			_start_blow(false, true)
		"drowse":
			_start_drowse()
		"wave":
			_start_wave()
		"seed":
			_start_seed()
		"spore":
			_start_spore()
		"wall":
			_start_wallflower()
		"rootvine":
			_start_rootvine()


# ---- 風 / シャボン玉の息 / 花粉のガス (床の扇が光ってから) ----
#  前兆 (WIND_TELE 秒): 床に扇形が光り、向きと範囲がわかる。はじめの 6 割はプレイヤーのほうへ向きを合わせ、あとは動かない (色が変わるのが合図)。
#  そのあと WIND_RUN 秒、"blow" はドラゴンのブレスのようにシャボン玉だけ / "feint" は風だけ / "gas" は甘い花粉のガス (扇の中にしばらく残る)。前兆の見た目もせりふも同じで、始まるまで見分けがつかない。

func _start_blow(feint: bool, gas: bool = false) -> void:
	mode = "gas" if gas else ("feint" if feint else "blow")
	gas_node = null
	gas_ring = 0
	mt = WIND_TELE + WIND_RUN
	wind_age = 0.0
	wind_started = false
	wind_lock = false
	bubble_cd = 0.0
	var to: Vector3 = game.player.global_position - global_position
	to.y = 0.0
	wind_dir = to.normalized() if to.length() > 0.1 else _fwd()
	_make_wind_cone()
	game.sfx.play_at("charge", global_position, 4.0)
	say("inhale")
	if not hinted_wind:
		hinted_wind = true
		game.message("床に光る扇形は、攻撃の向きと範囲。光が色を変えたら向きは動かない — 横へ逃げよう! 来るのが風か、シャボン玉の息か、花粉のガスかは、始まるまでわからない", 6.0)


func _tick_wind(delta: float, to: Vector3) -> void:
	# 前兆の前半は、プレイヤーのほうへ向きを合わせる (ゆっくり。のこりはロック)
	if wind_age < WIND_TELE * 0.6:
		if to.length() > 0.1:
			var ang: float = wind_dir.signed_angle_to(to.normalized(), Vector3.UP)
			wind_dir = wind_dir.rotated(Vector3.UP, clampf(ang, -1.6 * delta, 1.6 * delta))
	elif not wind_lock:
		wind_lock = true
		game.sfx.play_at("click", global_position, 0.0)
	_face_to(wind_dir, delta * 6.0)
	arm_pose = move_toward(arm_pose, 1.0, delta * 3.5)
	_update_wind_cone(delta)
	if not wind_started and wind_age >= WIND_TELE:
		wind_started = true
		_begin_wind(WIND_RUN)
	if wind_started and mode == "blow" and wind_t > 0.0:
		bubble_cd -= delta
		while bubble_cd <= 0.0:
			bubble_cd += 0.06 if enraged() else 0.08
			for i in 2:
				_blow_bubble()
	if wind_started and mode == "gas":
		while gas_ring < GAS_RINGS.size() and wind_age - WIND_TELE >= 0.2 * float(gas_ring):
			_add_gas_ring(float(GAS_RINGS[gas_ring]))
			gas_ring += 1


func _begin_wind(dur: float) -> void:
	if dead or not active:
		return
	wind_mode = mode
	wind_t = dur
	say(wind_mode, true)
	if wind_mode == "feint":
		game.sfx.play_at("wind", global_position, 4.0)
		for i in 14:
			_add_streak()
	elif wind_mode == "gas":
		game.sfx.play_at("wind", global_position, 0.0)
		game.sfx.play_at("foam", global_position, 0.0)
		var gas = PlantBits.PollenGas.new()
		gas.game = game
		gas.boss = self
		gas.life = GAS_LIFE + (2.0 if enraged() else 0.0)
		game.level.add_child(gas)
		gas_node = gas
		if not hinted_gas:
			hinted_gas = true
			game.message("甘い花粉のガスは、しばらくその場に残る。中にいると催眠にかかり、長くいると眠ってしまう — まわり道をしよう", 6.0)
	else:
		game.sfx.play_at("foam", global_position, 3.0)


func _end_wind() -> void:
	wind_t = 0.0
	wind_mode = ""
	wind_started = false
	if wind_cone != null and is_instance_valid(wind_cone):
		wind_cone.queue_free()
	wind_cone = null
	wind_chevs.clear()


# 扇の中へ、泡を 1 つ吹きつける。口もとから、プレイヤーのいるあたりの体の高さへ向けて下ろす
func _blow_bubble() -> void:
	var from := muzzle()
	var side := wind_dir.rotated(Vector3.UP, randf_range(-WIND_HALF * 0.9, WIND_HALF * 0.9))
	var pp: Vector3 = game.player.global_position
	var reach := clampf(Vector2(pp.x - from.x, pp.z - from.z).length() * randf_range(0.85, 1.4), 3.0, WIND_LEN - 4.0)
	var aim_y: float = game.level.floor_h(pp) + randf_range(0.5, 1.5)
	var dir := (side * reach + Vector3(0, aim_y - from.y, 0)).normalized()
	var pool: Array = game.bubble_kinds("boss", BOSS_KINDS)
	var kind: String = pool[randi() % pool.size()] if not pool.is_empty() else "bind"
	game.level.shoot(kind, from + dir * 0.6, dir * randf_range(9.0, 12.5), randf_range(0.34, 0.5), 3.2, 0.0, 10.0)
	if randf() < 0.15:
		FX.pop(game.level, from + dir * 0.8, FX.kind_color(kind), 0.35)
		game.sfx.play_at("foam", from, -6.0)


# 扇の中の、本体から r はなれた弧にガスを置く
func _add_gas_ring(r: float) -> void:
	if gas_node == null or not is_instance_valid(gas_node):
		return
	var lv = game.level
	var n := maxi(1, int(ceil(r * WIND_HALF * 2.0 / 3.2)))
	for i in n:
		var a := 0.0 if n == 1 else lerpf(-WIND_HALF * 0.85, WIND_HALF * 0.85, float(i) / float(n - 1))
		var at := global_position + wind_dir.rotated(Vector3.UP, a) * r
		if lv.ch(lv.cell_of(at)) == "#":
			continue
		at.y = global_position.y
		gas_node.add_puff(at)


# ---- 天井から降る眠気 (天井の花のシャボン玉から、眠気シャボンがゆっくり落ちてくる) ----

func _start_drowse() -> void:
	mode = "drowse"
	mt = 4.6
	say("drowse")
	game.sfx.play_at("charge", global_position, 1.0)
	var pp: Vector3 = game.player.global_position
	var near: Array = flowers.duplicate()
	near.sort_custom(func(a, b) -> bool:
		var pa: Vector3 = a["pos"]
		var pb: Vector3 = b["pos"]
		return Vector2(pa.x - pp.x, pa.z - pp.z).length() < Vector2(pb.x - pp.x, pb.z - pp.z).length())
	# 近くの花と、あちこちの花から
	var picked: Array = near.slice(0, 5)
	var rest: Array = near.slice(5)
	rest.shuffle()
	picked.append_array(rest.slice(0, 15 if enraged() else 11))
	for i in picked.size():
		var f: Dictionary = picked[i]
		f["boost"] = 4.0
		_later(randf_range(0.7, 1.5), _drowse_from.bind(f, 3, i < 5))   # 近くの 5 つは、いる場所へ寄せて降らせる
	if not hinted_drowse:
		hinted_drowse = true
		game.message("天井の花から、眠気の花粉が降ってくる。何度も浴びると、うとうとしてしまう — 上を見てよけよう", 5.0)


func _drowse_from(f: Dictionary, left: int, aimed: bool) -> void:
	if dead or not active:
		return
	var b: Node3D = f["bub"]
	if not is_instance_valid(b):
		return
	var from: Vector3 = b.global_position - Vector3(0, 0.9, 0)
	var vel := Vector3(randf_range(-0.6, 0.6), -2.6, randf_range(-0.6, 0.6))
	if aimed:
		var pp: Vector3 = game.player.global_position
		var fall := maxf(0.5, (from.y - pp.y - 1.0) / 2.6)       # 落ちてくるまでの秒
		var side := Vector2(pp.x - from.x + randf_range(-1.1, 1.1), pp.z - from.z + randf_range(-1.1, 1.1)) / fall
		side = side.limit_length(2.4)
		vel = Vector3(side.x, -2.6, side.y)
	game.level.shoot("sleepy", from, vel, 0.42, 6.0, 0.0, 10.0)
	FX.pop(game.level, from, Color(1.0, 0.9, 0.5), 0.5)
	if left > 1:
		_later(randf_range(0.8, 1.1), _drowse_from.bind(f, left - 1, aimed))


# 風の筋 (見た目だけ)。扇の中を、外へ向かって流れる
func _add_streak() -> void:
	var m := FX.mat(Color(0.85, 1.0, 0.9, 0.35), 0.3, 0.0, 0.6)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mi := FX.mesh(game.level, FX.box(Vector3(0.06, 0.06, 1.6)), m)
	var dir := wind_dir.rotated(Vector3.UP, randf_range(-WIND_HALF, WIND_HALF))
	var start := muzzle() + dir * randf_range(0.5, 6.0) + Vector3(0.0, randf_range(-1.2, 0.6), 0.0)
	mi.global_position = start
	mi.look_at(start + dir, Vector3.UP)
	streaks.append({"node": mi, "dir": dir, "life": randf_range(0.9, 1.5)})


func _tick_streaks(delta: float) -> void:
	for i in range(streaks.size() - 1, -1, -1):
		var s: Dictionary = streaks[i]
		s["life"] = float(s["life"]) - delta
		var n: Node3D = s["node"]
		if float(s["life"]) <= 0.0 or not is_instance_valid(n):
			if is_instance_valid(n):
				n.queue_free()
			streaks.remove_at(i)
			continue
		n.global_position += (s["dir"] as Vector3) * 17.0 * delta
	if wind_t > 0.0 and wind_mode == "feint" and randf() < delta * 30.0:
		_add_streak()


# 床に光る風の扇 (中心は本体の足もと。向きは wind_dir)
func _make_wind_cone() -> void:
	if wind_cone != null and is_instance_valid(wind_cone):
		wind_cone.queue_free()
	var lv = game.level
	wind_cone = Node3D.new()
	wind_cone.top_level = true
	lv.add_child(wind_cone)
	wind_cone_mat = FX.mat(Color(0.85, 1.0, 0.5, 0.25), 0.3, 0.0, 1.0)
	wind_cone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wind_cone_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	wind_cone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# 扇形 (-Z が前)
	var verts := PackedVector3Array()
	var n := 16
	for i in n:
		var a0 := lerpf(-WIND_HALF, WIND_HALF, float(i) / float(n))
		var a1 := lerpf(-WIND_HALF, WIND_HALF, float(i + 1) / float(n))
		verts.append(Vector3.ZERO)
		verts.append(Vector3(sin(a0) * WIND_LEN, 0.0, -cos(a0) * WIND_LEN))
		verts.append(Vector3(sin(a1) * WIND_LEN, 0.0, -cos(a1) * WIND_LEN))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var fan := MeshInstance3D.new()
	fan.mesh = am
	fan.material_override = wind_cone_mat
	fan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wind_cone.add_child(fan)
	# ふちの線 (範囲がはっきりわかるように)
	var edge_mat := FX.mat(Color(1.0, 1.0, 0.7, 0.9), 0.3, 0.0, 1.6)
	edge_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for sgn in [-1.0, 1.0]:
		var e := FX.mesh(wind_cone, FX.box(Vector3(0.18, 0.05, WIND_LEN)), edge_mat)
		e.position = Vector3(sin(WIND_HALF) * WIND_LEN * 0.5 * sgn, 0.0, -cos(WIND_HALF) * WIND_LEN * 0.5)
		e.rotation.y = -WIND_HALF * sgn
	# 流れる矢印 (V の字)。前兆はゆっくり、吹いているあいだは速い
	var chev_mat := FX.mat(Color(1.0, 1.0, 0.85, 0.7), 0.3, 0.0, 1.2)
	chev_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wind_chevs.clear()
	for k in 6:
		var ch := Node3D.new()
		wind_cone.add_child(ch)
		for sgn2 in [-1.0, 1.0]:
			var bx := FX.mesh(ch, FX.box(Vector3(0.22, 0.05, 1.5)), chev_mat)
			bx.position = Vector3(0.62 * sgn2, 0.0, 0.5)
			bx.rotation.y = -0.6 * sgn2
		wind_chevs.append(ch)
	_update_wind_cone(0.0)


func _update_wind_cone(_delta: float) -> void:
	if wind_cone == null or not is_instance_valid(wind_cone):
		return
	wind_cone.global_position = Vector3(global_position.x, game.level.floor_h(global_position) + 0.09, global_position.z)
	wind_cone.rotation = Vector3(0.0, atan2(-wind_dir.x, -wind_dir.z), 0.0)
	var running := wind_started
	var u := clampf(wind_age / WIND_TELE, 0.0, 1.0)
	var col: Color
	if running:
		col = Color(0.75, 0.95, 1.0, 0.34)
	elif wind_lock:
		col = Color(1.0, 0.55, 0.3, 0.2 + 0.2 * absf(sin(wind_age * 14.0)))
	else:
		col = Color(0.9, 1.0, 0.45, 0.12 + 0.16 * u + 0.05 * sin(wind_age * 8.0))
	wind_cone_mat.albedo_color = col
	var speed := 18.0 if running else 5.0
	for k in wind_chevs.size():
		var ch: Node3D = wind_chevs[k]
		var d := fposmod(wind_age * speed + float(k) * WIND_LEN / float(wind_chevs.size()), WIND_LEN)
		ch.position = Vector3(0.0, 0.0, -d)
		ch.scale = Vector3(maxf(0.5, d * 0.5), 1.0, 1.0)


func _is_floor(wp: Vector3) -> bool:
	var lv = game.level
	var c: Vector2i = lv.cell_of(wp)
	return lv.ch(c) == "."


# ---- 弾む泡 (床から湧いて、のぼっていく。触れると跳ね上がる。3 回続けて跳ねると天井の花に届く) ----

func _start_wave() -> void:
	mode = "wave"
	mt = 15.0 if enraged() else 13.0
	wave_cd = 0.0
	wave_aim = 0.4
	say("wave")
	game.sfx.play_at("charge", global_position, 2.0)
	for f in flowers:
		f["boost"] = mt + 2.0          # 天井の花のシャボン玉がふくらんで、待ちかまえる
	for i in 26:
		_spawn_bounce()
	if not hinted_wave:
		hinted_wave = true
		game.message("床から、弾む泡がたくさんのぼってくる。触れると跳ね上がる! 何度も跳ねると天井の高さまで上がって、花のシャボン玉に入ってしまうかも — 泡をよけよう", 6.0)


func _tick_wave(delta: float) -> void:
	# ときどき足もとにも湧く (金の輪が合図。どけば当たらない)。跳ねて降りる先にも湧くので、続けて跳ねやすい
	wave_aim -= delta
	if wave_aim <= 0.0 and mt > 1.2:
		wave_aim = 0.6 if enraged() else 0.85
		var at: Vector3 = game.player.global_position + Vector3(randf_range(-0.4, 0.4), 0.0, randf_range(-0.4, 0.4))
		if _is_floor(at) and Vector2(at.x - home.x, at.z - home.z).length() >= 3.5:
			_add_bounce(at)
	wave_cd -= delta
	if wave_cd > 0.0 or mt < 1.2:
		return
	wave_cd = randf_range(0.045, 0.065) if enraged() else randf_range(0.06, 0.08)
	_spawn_bounce()


func _ensure_floor_cells() -> void:
	if not floor_cells.is_empty():
		return
	var lv = game.level
	for y in lv.h:
		for x in lv.w:
			var c := Vector2i(x, y)
			if lv.ch(c) == ".":
				floor_cells.append(c)


func _spawn_bounce() -> void:
	var lv = game.level
	var live := get_tree().get_nodes_in_group("bounce_bubble")
	if live.size() >= (BOUNCE_MAX_RAGE if enraged() else BOUNCE_MAX):
		return
	_ensure_floor_cells()
	if floor_cells.is_empty():
		return
	var p = game.player
	var pp: Vector3 = p.global_position
	for i in 14:
		var wp: Vector3
		if randf() < 0.65:
			var a := randf() * TAU
			var r := randf_range(1.8, 8.0)
			wp = Vector3(pp.x + cos(a) * r, 0.0, pp.z + sin(a) * r)
		else:
			wp = lv.center(floor_cells[randi() % floor_cells.size()])
		if not _is_floor(wp) or Vector2(wp.x - home.x, wp.z - home.z).length() < 3.5:
			continue
		if Vector2(wp.x - pp.x, wp.z - pp.z).length() < 1.6:
			continue
		var crowded := false
		for o in live:
			# 床から出たばかりの泡とは、間をあける (のぼってしまった泡の下からは、また湧く)
			if o.ball.position.y < 2.0 and Vector2(wp.x - o.global_position.x, wp.z - o.global_position.z).length() < 1.5:
				crowded = true
				break
		if crowded:
			continue
		_add_bounce(wp)
		return


func _add_bounce(wp: Vector3) -> void:
	var lv = game.level
	wp.y = lv.floor_h(wp)
	var bb = PlantBits.BounceBubble.new()
	bb.game = game
	bb.boss = self
	bb.delay = randf_range(0.7, 1.0)
	bb.rise_v = randf_range(1.5, 2.2)
	bb.position = wp
	lv.add_child(bb)
	game.sfx.play_at("blub", wp, -10.0)


# 弾む泡に触れた: 跳ね上がる。床に降りないまま続けて跳ねるほど高くなる。跳ね上がっている途中の泡は、すりぬける
func bounce_player(bub) -> bool:
	var p = game.player
	if p.velocity.y > 2.5 or t - bounce_last < 0.35:
		return false
	bounce_chain = mini(bounce_chain + 1, BOUNCE_APEX.size())
	bounce_last = t
	var here: float = p.global_position.y - game.level.floor_h(p.global_position)
	var rise := maxf(float(BOUNCE_APEX[bounce_chain - 1]) - here, 1.0)
	p.velocity.y = sqrt(2.0 * p.GRAVITY * rise)
	p.dash_t = 0.0
	FX.pop(game.level, bub.ball_center(), Color(1.0, 0.9, 0.5), 0.8)
	game.sfx.play_at("boing", p.global_position, -1.0)
	if bounce_chain == 2 and not hinted_bounce:
		hinted_bounce = true
		game.message("次に跳ねると、天井の花の高さまで上がる… 頭の上の花に気をつけて", 4.0)
	return true


# 天井の花のシャボン玉に触れた: 花の中に閉じ込められる (花びらがとじる)
func _flower_catch(f: Dictionary) -> void:
	var p = game.player
	if p.captured or p.frozen or p.invuln > 0.0 or p.swallowed or p.squeeze != null:
		return
	var b: Node3D = f["bub"]
	var center: Vector3 = b.global_position
	p.capture(12.0, "天井の花のシャボン玉に触れて、花の中に閉じ込められてしまった! 開いた花の下で、ふわふわ… (連打で割って脱出)", {"force": true, "tint": Color(1.0, 0.75, 0.9)})
	if p.captured:
		p.pin_at = center - Vector3(0, 1.65 * p.size_scale, 0)   # 頭が花にかぶらない高さ
		f["boost"] = 7.0
		f["held"] = true
		FX.pop(game.level, center, Color(1.0, 0.8, 0.95), 1.4)
		game.sfx.play_at("blub", center, 1.0)
		bounce_chain = 0
		say("catch")


# ---- 花の爆弾 ----

func _start_seed() -> void:
	mode = "seed"
	var n := 3 if enraged() else 2
	mt = 1.4 + 0.4 * float(n)
	say("seed")
	game.sfx.play_at("charge", global_position, 2.0)
	for i in n:
		_later(0.8 + 0.45 * float(i), _throw_seed)


func _throw_seed() -> void:
	if dead or not active:
		return
	var p = game.player
	var pp: Vector3 = p.global_position
	var spot := Vector3.ZERO
	var ok := false
	for i in 12:
		var a := randf() * TAU
		var r := randf_range(1.5, 7.0)
		var c := pp + Vector3(cos(a) * r, 0.0, sin(a) * r)
		if _is_floor(c) and Vector2(c.x - home.x, c.z - home.z).length() > 3.5:
			spot = c
			ok = true
			break
	if not ok:
		return
	spot.y = game.level.floor_h(spot)
	var sb = PlantBits.SeedBomb.new()
	sb.game = game
	sb.boss = self
	sb.from = muzzle()
	sb.to = spot
	sb.flight = randf_range(0.95, 1.25)
	sb.fuse = 1.9
	game.level.add_child(sb)
	game.sfx.play_at("blub", muzzle(), -2.0)


func _foam_count() -> int:
	return get_tree().get_nodes_in_group("foam_patch").size()


# 花の爆弾がはじけた (pos は床の上)
func seed_burst(pos: Vector3) -> void:
	if dead:
		return
	var lv = game.level
	var n := 6
	var pool: Array = game.bubble_kinds("boss", BOSS_KINDS)
	for i in n:
		var a := TAU * float(i) / float(n) + randf() * 0.4
		var dir := Vector3(cos(a), 0.0, sin(a))
		var kind: String = pool[randi() % pool.size()] if not pool.is_empty() else "bind"
		lv.shoot(kind, pos + Vector3(0, 0.9, 0) + dir * 0.6, dir * 4.8, 0.5, 3.6, 0.0, 14.0)
	# 泡沼 (長く残る)
	var made := 0
	for i in 3:
		if _foam_count() >= FoamPatch.MAX_ACTIVE - 1:
			break
		var a2 := TAU * float(i) / 3.0 + randf() * 0.8
		var spot := pos + Vector3(cos(a2) * 2.0, 0.0, sin(a2) * 2.0)
		if i == 0:
			spot = pos
		if not _is_floor(spot):
			continue
		spot.y = lv.floor_h(spot)
		var f: Node3D = FoamPatch.new()
		f.set("game", game)
		f.set("from", pos + Vector3(0, 1.0, 0))
		f.set("to", spot)
		f.set("flight", 0.5 + 0.12 * float(i))
		f.set("life", 34.0)
		lv.add_child(f)
		made += 1
	var p = game.player
	var rel: Vector3 = p.global_position - pos
	rel.y = 0.0
	if not p.captured and not p.frozen and rel.length() < PlantBits.SeedBomb.BLAST_R:
		p.knock(rel.normalized() * 7.0 + Vector3(0, 2.0, 0), 0.3)


# ---- 花粉の泡 (天井の花が降らせる) ----

func _start_spore() -> void:
	mode = "spore"
	mt = 3.4
	say("spore")
	game.sfx.play_at("charge", global_position, 1.0)
	var p = game.player
	var order: Array = flowers.duplicate()
	order.sort_custom(func(a, b) -> bool:
		var pa: Vector3 = a["pos"]
		var pb: Vector3 = b["pos"]
		return Vector2(pa.x - p.global_position.x, pa.z - p.global_position.z).length() < Vector2(pb.x - p.global_position.x, pb.z - p.global_position.z).length())
	var n := mini(order.size(), 4 if enraged() else 3)
	for i in n:
		_later(0.6 + 0.5 * float(i), _spore_from.bind(order[i]))


func _spore_from(f: Dictionary) -> void:
	if dead or not active:
		return
	var p = game.player
	var fp: Vector3 = f["pos"]
	var ceil_y: float = game.level.ceil_h(game.level.cell_of(home))
	var from := Vector3(fp.x, ceil_y - float(f["drop"]) - 1.2, fp.z)
	var pool: Array = game.bubble_kinds("boss", BOSS_KINDS)
	for j in 2:
		var kind: String = pool[randi() % pool.size()] if not pool.is_empty() else "bind"
		var dir: Vector3 = (p.global_position + Vector3(0, 1.0, 0) - from).normalized()
		game.level.shoot(kind, from, dir * 3.2 + Vector3(randf_range(-0.8, 0.8), -0.6, randf_range(-0.8, 0.8)), 0.6, 9.0, 1.2, 14.0)
	f["boost"] = 2.5
	FX.pop(game.level, from, Color(1.0, 0.85, 0.95), 0.7)
	game.sfx.play_at("foam", from, -2.0)


# ---- 壁の花 (壁に花が咲いて、シャボン玉を飛ばす) ----

# 花を咲かせられる壁の面。泡だまりに面した外周の壁があればそこ (広間じゅうを見わたせる)、なければ床に面した壁
func _wall_spots() -> Array:
	if not wall_cache.is_empty():
		return wall_cache
	var lv = game.level
	var dirs: Array = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var outer: Array = []
	var inner: Array = []
	for y in lv.h:
		for x in lv.w:
			var c := Vector2i(x, y)
			if lv.ch(c) != "#":
				continue
			for d in dirs:
				var nb: String = lv.ch(c + d)
				if nb == "." or nb == "p":
					var face := Vector3(d.x, 0.0, d.y)       # 壁から部屋のほうへ向く
					var pos: Vector3 = lv.center(c) + face * (lv.CELL * 0.5 + 0.05)
					if Vector2(pos.x - home.x, pos.z - home.z).length() < 34.0:
						(outer if nb == "p" else inner).append({"pos": pos, "normal": face})
	wall_cache = outer if outer.size() >= 8 else outer + inner
	return wall_cache


func _start_wallflower() -> void:
	mode = "wallflower"
	var spots := _wall_spots()
	if spots.is_empty():
		_idle(1.0)
		return
	var pp: Vector3 = game.player.global_position
	# 壁の向きごと (東西南北) に分けて、順番に選ぶ。広間のどこにいても、まわり中から狙われる
	var sides := {}
	for s in spots:
		var sp: Vector3 = s["pos"]
		if Vector2(pp.x - sp.x, pp.z - sp.z).length() < 6.0:
			continue
		var n: Vector3 = s["normal"]
		if not sides.has(n):
			sides[n] = []
		sides[n].append(s)
	for k in sides:
		(sides[k] as Array).shuffle()
	var want := WALL_FLOWERS[2] if enraged() else (WALL_FLOWERS[1] if stage >= 2 else WALL_FLOWERS[0])
	var shots := 5 if enraged() else 4
	var gap := 0.7 if enraged() else 0.85
	var picked: Array = []
	var empty := false
	while picked.size() < want and not empty:
		empty = true
		for k in sides:
			var list: Array = sides[k]
			while not list.is_empty() and picked.size() < want:
				var s: Dictionary = list.pop_back()
				var far := true
				for o in picked:
					if (o["pos"] as Vector3).distance_to(s["pos"]) < 6.0:
						far = false
						break
				if far:
					picked.append(s)
					empty = false
					break
	if picked.is_empty():
		_idle(1.0)
		return
	var pool: Array = game.bubble_kinds("boss", BOSS_KINDS)
	for k in picked.size():
		var s: Dictionary = picked[k]
		var wf = PlantBits.WallFlower.new()
		wf.game = game
		wf.boss = self
		wf.kinds = pool
		wf.normal = s["normal"]
		wf.shots = shots
		wf.bloom_t = 1.2 + 0.12 * float(k)
		wf.gap = gap
		var pos: Vector3 = s["pos"]
		pos.y = game.level.floor_h(pos) + randf_range(2.2, 6.5)
		wf.position = pos
		game.level.add_child(wf)
		FX.pop(game.level, pos + (s["normal"] as Vector3) * 0.6, Color(1.0, 0.7, 0.85), 0.9)
	mt = 1.2 + 0.12 * float(picked.size()) + float(shots) * gap + 0.8
	say("wall")
	game.sfx.play_at("charge", global_position, 2.0)
	if not hinted_wall:
		hinted_wall = true
		game.message("まわりの壁に花が咲く! つぼみがふくらんだら、シャボン玉が飛んでくる。花を見て、よけよう", 5.0)


# ---- 足もとの花のツタ (本体の足もとの花から、まっすぐなツタが伸びる) ----

func _root_anchor(ang: float) -> Node3D:
	var a := Node3D.new()
	game.level.add_child(a)
	var gp := global_position + Vector3(cos(ang), 0.0, sin(ang)) * 1.9
	var gy: float = game.level.floor_h(gp)
	a.global_position = Vector3(gp.x, gy + 0.5, gp.z)
	return a


func _start_rootvine() -> void:
	var p = game.player
	var pp: Vector3 = p.global_position
	var d := Vector2(pp.x - global_position.x, pp.z - global_position.z).length()
	if p.captured or p.frozen or p.snare_t > 0.0 or _vine_count() + marks > 0 or d > 11.0 or pp.y > global_position.y + 3.0:
		_idle(0.8)
		return
	mode = "rootvine"
	mt = 3.0
	var kind: String = ["coil", "grip", "lash"][randi() % 3]
	if d < 3.0 and kind == "lash":
		kind = "coil"
	say("rootvine")
	game.sfx.play_at("crack", global_position, 2.0)
	if not hinted_base:
		hinted_base = true
		game.message("本体の足もとの花から、ツタが伸びてくる! 近づきすぎると、体にまきついて拘束される。距離をとろう", 5.0)
	var lv = game.level
	var base_ang := atan2(pp.z - global_position.z, pp.x - global_position.x)
	if kind == "lash":
		# 2 本のツタが、足もとから床を薙ぎ払う
		for i in 2:
			var ang := base_ang + (0.7 if i == 0 else -0.7)
			var pos := global_position + Vector3(cos(ang), 0.0, sin(ang)) * 3.4
			pos.y = lv.floor_h(pos)
			if _is_floor(pos):
				_mark_and_erupt(pos, "sweep", {"side": 1.0 if i == 0 else -1.0, "double": enraged()})
		return
	var spread: bool = kind == "grip" and stage >= 2 and game.opt("grip4") == 0
	var count := 4 if spread else 3
	var pool: Array = game.bubble_kinds("boss", BOSS_KINDS)
	var ks: Array = []
	for i in 3:
		ks.append(pool[randi() % pool.size()] if not pool.is_empty() else "bind")
	var grp := {"members": [], "total": count, "done": false}
	var order: Array = []
	for i in count:
		order.append(base_ang + TAU * float(i) / float(count) + randf_range(-0.2, 0.2))
	if spread:
		# 手足首ごとに、いちばん近い足もとの花をあてる (交差しないように)
		var free: Array = order.duplicate()
		var assigned: Array = []
		for limb in 4:
			var gpos: Vector3 = p.tent_grip(limb)
			var best := 0
			var best_d := INF
			for k in free.size():
				var ap: Vector3 = global_position + Vector3(cos(free[k]), 0.0, sin(free[k])) * 1.9
				var dd: float = ap.distance_to(gpos)
				if dd < best_d:
					best_d = dd
					best = k
			assigned.append(free[best])
			free.remove_at(best)
		order = assigned
	var slot := 0
	for ang2 in order:
		var anchor := _root_anchor(ang2)
		var n: Node3D = PitTentacle.new()
		n.set("game", game)
		n.set("boss", self)
		n.set("action", "coil")
		n.set("vine", true)
		n.set("kinds", ks)
		n.set("group", grp)
		n.set("slot", slot)
		n.set("leg_root", anchor)
		if spread:
			n.set("grip_limb", slot)
		var rp: Vector3 = anchor.global_position
		n.position = Vector3(rp.x, maxf(lv.floor_h(rp), 0.0), rp.z)
		lv.add_child(n)
		n.tree_exited.connect(anchor.queue_free)
		(grp["members"] as Array).append(n)
		FX.pop(lv, rp + Vector3(0, 0.3, 0), Color(0.7, 1.0, 0.6), 0.9)
		slot += 1


# ---- 根を守るツタ ----

func _spawn_guards(r: Node3D) -> void:
	for i in GUARD_VINES:
		var a := TAU * float(i) / float(GUARD_VINES) + randf() * 0.5
		var pos := r.position + Vector3(cos(a), 0.0, sin(a)) * GUARD_RING
		var g = PlantBits.RootGuard.new()
		g.game = game
		g.boss = self
		g.guard_root = r
		g.hp_max = randi_range(1, 2)
		g.position = Vector3(pos.x, r.position.y, pos.z)
		game.level.add_child(g)
	guard_cd[r.get_instance_id()] = 1.5
	if not hinted_guard:
		hinted_guard = true
		game.message("地面から生えたツタに守られた根がある! ツタは針で 1〜2 回射つと引っこむ (しばらくすると生え直す)。近づくと反撃してくる", 6.0)


func _clear_guards() -> void:
	for g in get_tree().get_nodes_in_group("guard_vine"):
		if is_instance_valid(g):
			g.queue_free()
	guard_cd.clear()


# その根を守っているツタ (立っているものだけなら up_only)
func guards_of(r: Node3D, up_only: bool = true) -> Array:
	return get_tree().get_nodes_in_group("guard_vine").filter(func(g: Node) -> bool:
		return is_instance_valid(g) and not g.is_queued_for_deletion() and g.guard_root == r and (not up_only or g.up()))


# 根に針が当たった: ツタが立っていれば、いちばん手前のツタがかわりにうける
func root_guard_hit(r: Node3D, dir: Vector3) -> bool:
	var gs := guards_of(r)
	if gs.is_empty():
		return false
	var pp: Vector3 = game.player.global_position
	gs.sort_custom(func(a, b) -> bool: return a.global_position.distance_to(pp) < b.global_position.distance_to(pp))
	gs[0].on_needle(dir)
	return true


func on_guard_left(g) -> void:
	if dead or not active:
		return
	if guards_of(g.guard_root).is_empty():
		for o in guards_of(g.guard_root, false):
			o.down_t = maxf(o.down_t, GUARD_OPEN)
		say("guard_gone", true)
		game.message("根を守るツタが引っこんだ! 生え直す前に、根に針を当てよう", 3.5)
	else:
		say("guard")


# 反撃: 守られた根に近づくと、ツタのそばから薙ぎ払いか足とりがくる
func _tick_guards(delta: float) -> void:
	var p = game.player
	if p.captured or p.frozen:
		return
	var pp: Vector3 = p.global_position
	for r in roots:
		if not is_instance_valid(r) or not guard_cd.has(r.get_instance_id()):
			continue
		var id: int = r.get_instance_id()
		guard_cd[id] = float(guard_cd[id]) - delta
		if float(guard_cd[id]) > 0.0 or Vector2(pp.x - r.position.x, pp.z - r.position.z).length() > GUARD_REACH:
			continue
		var gs := guards_of(r)
		if gs.is_empty():
			continue
		gs.sort_custom(func(a, b) -> bool: return a.global_position.distance_to(pp) < b.global_position.distance_to(pp))
		var at: Vector3 = gs[0].global_position
		var act := "sweep"
		if randf() < 0.5 and p.snare_t <= 0.0 and not _snared_now():
			act = "snare"
		_mark_and_erupt(at, act, {"side": 1.0 if randf() < 0.5 else -1.0} if act == "sweep" else {})
		guard_cd[id] = GUARD_COOL


# ---- 蔓 (床から生える) ----

func _vine_count() -> int:
	var n := 0
	for t0 in get_tree().get_nodes_in_group("boss_prop"):
		if is_instance_valid(t0) and t0.get("action") != null and not t0.is_queued_for_deletion():
			n += 1
	return n


func _snared_now() -> bool:
	for t0 in get_tree().get_nodes_in_group("boss_prop"):
		if is_instance_valid(t0) and t0.get("action") == "snare" and not t0.is_queued_for_deletion():
			return true
	return false


func _vine_attack() -> void:
	var p = game.player
	var limit := 4 if enraged() else 3
	var n := _vine_count() + marks
	if n >= limit:
		return
	var options: Array = ["sweep", "sweep", "shoot", "snare", "coil", "press"]
	if enraged():
		options.append("coil")
		options.append("press")
	if last_pit != "":
		options.erase(last_pit)
	if p.captured or p.snare_t > 0.0 or _snared_now():
		options.erase("snare")
		options.erase("coil")
		options.erase("press")
	if n > 0:
		options.erase("coil")
		options.erase("press")
	if options.is_empty():
		return
	var pp: Vector3 = p.global_position
	options.shuffle()
	for pick in options:
		if _do_vine(pick, pp):
			return


# 蔓の生える場所の候補 (床のマスのまん中で、中心から lo〜hi の距離)
func _spots(lo: float, hi: float, center: Vector3) -> Array:
	var lv = game.level
	var pp: Vector3 = game.player.global_position
	var out: Array = []
	if floor_cells.is_empty():
		for y in lv.h:
			for x in lv.w:
				var c := Vector2i(x, y)
				if lv.ch(c) == ".":
					floor_cells.append(c)
	var busy: Array = []
	for t0 in get_tree().get_nodes_in_group("boss_prop"):
		if is_instance_valid(t0) and t0.get("action") != null:
			busy.append((t0 as Node3D).global_position)
	for c in floor_cells:
		var wp: Vector3 = lv.center(c)
		var dd := Vector2(wp.x - center.x, wp.z - center.z).length()
		if dd < lo or dd > hi:
			continue
		if Vector2(wp.x - pp.x, wp.z - pp.z).length() < 2.0:
			continue
		if Vector2(wp.x - home.x, wp.z - home.z).length() < 4.5:
			continue
		var skip := false
		for b in busy:
			if Vector2(wp.x - b.x, wp.z - b.z).length() < 2.5:
				skip = true
				break
		if not skip:
			for m in marked:
				if Vector2(wp.x - m.x, wp.z - m.z).length() < 2.5:
					skip = true
					break
		if not skip:
			out.append(wp)
	return out


func _mark_and_erupt(pos: Vector3, act: String, props: Dictionary = {}) -> void:
	var lv = game.level
	var cfg := props.duplicate()
	marks += 1
	marked.append(pos)
	var m := FX.mat(Color(0.6, 1.0, 0.5, 0.55), 0.3, 0.0, 1.4)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ring := FX.mesh(lv, FX.torus(0.9, 1.15), m, pos + Vector3(0, 0.08, 0), Vector3.ZERO, Vector3(1, 0.2, 1))
	var tw := ring.create_tween()
	tw.tween_property(m, "albedo_color:a", 0.15, WARN_T).from(0.75)
	tw.tween_callback(ring.queue_free)
	game.sfx.play_at("crack", pos, 1.0)
	_later(WARN_T, func() -> void:
		marks = maxi(0, marks - 1)
		marked.erase(pos)
		_erupt(pos, act, cfg))


func _erupt(pos: Vector3, act: String, props: Dictionary) -> void:
	if dead or not active:
		return
	var lv = game.level
	var n: Node3D = PitTentacle.new()
	n.set("game", game)
	n.set("boss", self)
	n.set("action", act)
	n.set("vine", true)
	var pool: Array = game.bubble_kinds("boss", BOSS_KINDS)
	var ks: Array = []
	for i in 3:
		ks.append(pool[randi() % pool.size()] if not pool.is_empty() else "bind")
	n.set("kinds", ks)
	for k in props:
		n.set(k, props[k])
	n.position = Vector3(pos.x, lv.floor_h(pos), pos.z)
	lv.add_child(n)
	if props.has("group"):
		(props["group"]["members"] as Array).append(n)
	FX.pop(lv, pos + Vector3(0, 0.3, 0), Color(0.7, 1.0, 0.6), 1.4)


func _do_vine(kind: String, pp: Vector3) -> bool:
	var p = game.player
	var lead := pp + Vector3(p.velocity.x, 0.0, p.velocity.z) * 0.8
	match kind:
		"sweep":
			var sp := _spots(3.0, 7.5, lead)
			if sp.is_empty():
				return false
			var n := 2 if enraged() and sp.size() >= 2 else 1
			sp.shuffle()
			for i in n:
				_mark_and_erupt(sp[i], "sweep", {"side": 1.0 if randf() < 0.5 else -1.0, "double": enraged() and randf() < 0.6})
			last_pit = "sweep"
			_vine_hint()
			return true
		"shoot":
			var sp2 := _spots(4.0, 12.0, pp)
			if sp2.is_empty():
				return false
			sp2.shuffle()
			var n2 := 2 if enraged() and sp2.size() >= 2 else 1
			for i in n2:
				_mark_and_erupt(sp2[i], "shoot")
			last_pit = "shoot"
			_vine_hint()
			return true
		"snare":
			var sp3 := _spots(2.2, 4.8, pp)
			if sp3.is_empty():
				return false
			_mark_and_erupt(sp3[randi() % sp3.size()], "snare")
			last_pit = "snare"
			_vine_hint()
			return true
		"coil", "press":
			var ring := _ring_spots(pp, 4 if enraged() else 3)
			if ring.size() < 3:
				return false
			var grp := {"members": [], "total": ring.size(), "done": false}
			for i in ring.size():
				_mark_and_erupt(ring[i], kind, {"group": grp, "slot": i})
			last_pit = kind
			_vine_hint()
			return true
	return false


# プレイヤーを取りかこむように、いろいろな向きにある場所を n 個えらぶ (できなければ空)
func _ring_spots(pp: Vector3, n: int) -> Array:
	var cands := _spots(2.4, 5.6, pp)
	if cands.size() < 3:
		return []
	var ang := func(wp: Vector3) -> float:
		return atan2(wp.z - pp.z, wp.x - pp.x)
	cands.shuffle()
	var chosen: Array = [cands[0]]
	while chosen.size() < n:
		var best := Vector3.INF
		var best_gap := -1.0
		for c in cands:
			if chosen.has(c):
				continue
			var gap := 99.0
			for o in chosen:
				gap = minf(gap, absf(angle_difference(ang.call(c), ang.call(o))))
			if gap > best_gap:
				best_gap = gap
				best = c
		if best == Vector3.INF or best_gap < deg_to_rad(50.0):
			break
		chosen.append(best)
	return chosen if chosen.size() >= 3 else []


func _vine_hint() -> void:
	if hinted_pit:
		return
	hinted_pit = true
	game.message("床の緑の輪から、蔓が生えてくる! 薙ぎ払いは光る点の上を通る (高く跳べば越えられる)。蔓は針では壊れない", 4.5)


# ---- 広間の飾り (天井までのツタ・天井の花) ----

func _decorate() -> void:
	decor_built = true
	var lv = game.level
	var ceil_y: float = lv.ceil_h(lv.cell_of(home))
	var leaf := FX.mat(Color(0.28, 0.58, 0.28), 0.7)
	var stem := FX.mat(Color(0.22, 0.46, 0.22), 0.8)
	var bloom := FX.mat(Color(1.0, 0.62, 0.8), 0.45, 0.0, 0.2)
	var deco := Node3D.new()
	deco.name = "PlantDecor"
	lv.add_child(deco)
	var L := 4.0
	var wmax: float = float(lv.w) * L
	if lv.w < 8 or lv.h < 8:
		wmax = 0.0       # せまい部屋では、壁のツタは省く
	var rng := RandomNumberGenerator.new()
	rng.seed = 4411
	var sides: Array = []
	var x := 7.0
	while x < wmax - 7.0:
		sides.append([Vector3(x, 0.0, L + 0.15), Vector3(0, 0, 1)])
		x += 3.4
	var z := 7.0
	while z < minf(13.0 * L, float(lv.h - 1) * L - 3.0):
		sides.append([Vector3(L + 0.15, 0.0, z), Vector3(1, 0, 0)])
		sides.append([Vector3(wmax - L - 0.15, 0.0, z), Vector3(-1, 0, 0)])
		z += 3.4
	for s in sides:
		var base: Vector3 = s[0]
		var inward: Vector3 = s[1]
		var top := ceil_y
		var low := -3.4
		FX.mesh(deco, FX.cyl(0.08, 0.12, top - low, 6), stem, Vector3(base.x, (top + low) * 0.5, base.z))
		for k in 4:
			var yy := rng.randf_range(0.5, top - 0.5)
			var side_off := inward * rng.randf_range(0.15, 0.4) + Vector3(inward.z, 0, inward.x) * rng.randf_range(-0.3, 0.3)
			FX.mesh(deco, FX.sphere(0.34, 8), leaf, Vector3(base.x, yy, base.z) + side_off, Vector3.ZERO, Vector3(1.0, 0.5, 1.5))
		if rng.randf() < 0.4:
			FX.mesh(deco, FX.sphere(0.2, 8), bloom, Vector3(base.x, rng.randf_range(2.0, top - 1.0), base.z) + inward * 0.3)
	# 天井の花: 茎から下がって、シャボン玉をふくらませて待つ (弾む泡で高く跳ね上がると、ここに当たる)。
	#  並べずに、場所も茎の長さも花の大きさも、戦いのたびにばらばらにする (植物らしく)
	var spots: Array = []
	var area := Vector2(minf(FLOWER_AREA.x, float(lv.w) * L * 0.5), minf(FLOWER_AREA.y, float(lv.h) * L * 0.5))
	for i in 1500:
		if spots.size() >= FLOWER_COUNT:
			break
		var at := Vector3(home.x + randf_range(-area.x, area.x), 0.0, home.z + randf_range(-area.y, area.y))
		if Vector2(at.x - home.x, at.z - home.z).length() < 4.5 or not _is_floor(at):
			continue
		var dup := false
		for o in spots:
			if Vector2(o.x - at.x, o.z - at.z).length() < FLOWER_GAP:
				dup = true
				break
		if not dup:
			spots.append(at)
	for i in spots.size():
		var at2: Vector3 = spots[i]
		var drop := randf_range(FLOWER_DROP.x, FLOWER_DROP.y)
		var info: Dictionary = PlantBits.ceiling_flower(deco, Vector3(at2.x, drop, at2.z), ceil_y, 1.0)
		flowers.append({"pos": Vector3(at2.x, 0.0, at2.z), "drop": drop, "node": info["node"], "bub": info["bubble"], "petals": info["petals"], "boost": 0.0, "ph": randf() * TAU, "held": false, "open": 0.0})
	foot_vines = PlantBits.FootVines.new()
	foot_vines.boss = self
	foot_vines.game = game
	foot_vines.position = home
	deco.add_child(foot_vines)


func _tick_flowers(delta: float) -> void:
	var p = game.player
	var pp: Vector3 = p.global_position
	for f in flowers:
		var b: Node3D = f["bub"]
		if not is_instance_valid(b):
			continue
		var boost: float = f["boost"]
		if boost > 0.0:
			f["boost"] = boost - delta
		var held: bool = f["held"]
		if held and (not p.captured or p.pin_at == Vector3.INF):
			held = false
			f["held"] = false
			f["boost"] = 0.0
		var base := 0.85 + 0.2 * sin(t * 0.8 + float(f["ph"]))
		var want := 0.25 if held else base + (FLOWER_SWELL if boost > 0.0 else 0.0)
		b.scale = b.scale.lerp(Vector3.ONE * want, minf(1.0, delta * 3.0))
		# 花の中にいるとき、カメラのすぐそばにある別の花は隠す (茎の長さがばらばらなので、目の前に下がることがある)
		var holding: bool = p.captured and p.pin_at != Vector3.INF
		(f["node"] as Node3D).visible = held or not (holding and p.camera.global_position.distance_to(b.global_position) < 2.6)
		# 閉じ込めているあいだ、花びらは大きくひらく (中の姿が見えるように)
		var op: float = move_toward(float(f["open"]), 1.0 if held else 0.0, delta * 2.2)
		f["open"] = op
		for pv in f["petals"]:
			(pv as Node3D).rotation.x = lerpf(-0.9, -1.5, op)
		# 天井のシャボン玉に触れた
		if not held and active and not dead and not p.captured:
			var r: float = b.scale.x * 1.0
			var bc: Vector3 = b.global_position
			var hd := Vector2(pp.x - bc.x, pp.z - bc.z).length()
			if hd < r + 0.35 and pp.y + 1.7 > bc.y - r and pp.y < bc.y + r:
				_flower_catch(f)


# ---- 見た目 ----

func _animate(delta: float) -> void:
	var breathe := sin(t * 1.6)
	var target_open := 0.35 + 0.05 * breathe
	if exposed():
		target_open = 1.0
	elif ending_view:
		target_open = 0.85
	elif mode in ["blow", "feint", "gas", "wave", "seed", "drowse", "wallflower", "rootvine"]:
		target_open = 0.6
	open_amt = move_toward(open_amt, target_open, delta * 1.6)
	PlantFigure.set_open(rig, open_amt)
	var core_mat: StandardMaterial3D = rig["core_mat"]
	core_mat.emission_energy_multiplier = (1.4 + 0.8 * sin(t * 6.0)) if exposed() else 0.5
	PlantFigure.set_flash(rig, maxf(flash, 0.0) * 3.0)
	var ar: Node3D = rig["arm_r"]
	var al: Node3D = rig["arm_l"]
	var up := -2.5 + 0.2 * sin(t * 9.0) if mode in ["blow", "feint", "gas"] else -2.3
	ar.rotation = Vector3(lerpf(0.1 * breathe, up, arm_pose), 0.0, lerpf(-0.12, -0.35, arm_pose))
	al.rotation = Vector3(lerpf(-0.1 * breathe, up, arm_pose), 0.0, lerpf(0.12, 0.35, arm_pose))
	var head: Node3D = rig["head"]
	head.rotation = Vector3(0.0, sin(t * 0.7) * 0.15, 0.12 * sin(t * 1.1))
	var upper: Node3D = rig["upper"]
	upper.rotation.z = 0.05 * sin(t * 1.3)
	upper.rotation.x = 0.35 if exposed() else 0.02 * breathe
	if skin != null and is_instance_valid(skin):
		var st := "exposed" if exposed() else ("cast" if mode in ["blow", "feint", "gas", "wave", "seed", "spore", "drowse", "wallflower", "rootvine"] else "idle")
		PlantSkin.animate(skin, st, delta, t, arm_pose)


# ---- ゲームオーバーの部屋 ----

# 天井からツタが伸びて、先の花のシャボン玉 (中にプレイヤー) を、目の前に差し出す。返すのは、花の node
func hang_player_in_front(start_at: Vector3) -> Node3D:
	var lv = game.level
	var to := start_at - global_position
	to.y = 0.0
	var dir := to.normalized() if to.length() > 0.2 else Vector3(0, 0, 1)
	rotation.y = atan2(-dir.x, -dir.z)
	var spot := global_position + dir * VIEW_DIST
	var ceil_y: float = lv.ceil_h(lv.cell_of(spot))
	view_info = PlantBits.ceiling_flower(lv, Vector3(spot.x, ceil_y - VIEW_H, spot.z), ceil_y, 1.0)
	var bub: Node3D = view_info["bubble"]
	bub.scale = Vector3.ONE * 0.25
	for pv in view_info["petals"]:
		(pv as Node3D).rotation.x = -1.5      # 花びらは大きくひらいて、中の姿が見えるように
	ending_view = true
	active = false
	view_t = 0.0
	_view_tick(0.0, true)
	var pl = game.player
	pl.yaw = atan2(dir.x, dir.z)               # 本体のほうを向く (カメラは、花のうしろから見る)
	pl.face_yaw = pl.yaw
	return view_info["node"]


# ツタをのばし、花のシャボン玉をプレイヤーの位置にとどめる。snap = すぐその位置へ
func _view_tick(delta: float, snap: bool) -> void:
	if view_info.is_empty() or not is_instance_valid(view_info["node"]):
		return
	view_t += delta
	var u := clampf(view_t / VIEW_GROW, 0.0, 1.0)
	var s := lerpf(0.1, 1.0, u * u * (3.0 - 2.0 * u))
	var root: Node3D = view_info["node"]
	var head: Node3D = view_info["head"]
	root.scale = Vector3(1.0, s, 1.0)
	head.scale = Vector3(1.0, 1.0 / s, 1.0)      # 花と泡はゆがめない
	root.rotation.z = sin(t * 0.8) * 0.02
	var pl = game.player
	var at: Vector3 = (view_info["bubble"] as Node3D).global_position - Vector3(0, 1.65 * pl.size_scale, 0)
	pl.pin_at = at
	if snap:
		pl.global_position = at
	var to: Vector3 = at - global_position
	to.y = 0.0
	_face_to(to, delta * 2.0)
	arm_pose = move_toward(arm_pose, 0.0, delta * 3.0)


# ---- ダメージ ----

func on_needle(_dir: Vector3) -> void:
	if dead:
		return
	if not active:
		_wake()
		return
	if not exposed():
		# 根に守られていて、針が効かない
		game.sfx.play_at("clink", global_position, 0.0)
		FX.pop(game.level, aim_point(), Color(0.7, 1.0, 0.7), 0.5)
		if randf() < 0.25:
			game.message("本体は根に守られている。広間の隅の根 (赤紫のこぶ) を先に壊そう", 3.5)
		return
	hp -= 1
	flash = 0.2
	game.sfx.play_at("hit", global_position)
	FX.pop(game.level, aim_point(), Color(1.0, 0.8, 0.95), 0.45)
	if hp <= 0:
		_die()
		return
	if stage_of(hp) > stage:
		_stage_up()
	elif not hurt_said and hp <= max_hp / 4:
		hurt_said = true
		say("hurt", true)


func _die() -> void:
	dead = true
	queue.clear()
	_end_wind()
	remove_from_group("target")
	game.add_kill(self)
	for n in get_tree().get_nodes_in_group("boss_prop"):
		if is_instance_valid(n):
			n.queue_free()
	for s in streaks:
		if is_instance_valid(s["node"]):
			(s["node"] as Node).queue_free()
	streaks.clear()
	for i in 12:
		var off := Vector3(randf_range(-3, 3), randf_range(0.5, 5.0), randf_range(-3, 3))
		FX.pop(game.level, global_position + off, FX.kind_color(FX.EFFECT_KINDS[randi() % FX.EFFECT_KINDS.size()]), randf_range(0.7, 1.6))
	game.sfx.play("bigpop", 3.0)
	visible = false
	game.on_midboss_defeated(position, DIE_TEXT)
	queue_free()


func reset_fight() -> void:
	hp = max_hp
	active = false
	queue.clear()
	mode = "idle"
	position = home
	rotation = Vector3.ZERO
	phase_t = 2.5
	pit_t = 4.5
	stage = 1
	exposed_t = 0.0
	_end_wind()
	marks = 0
	marked.clear()
	hurt_said = false
	arm_pose = 0.0
	bounce_chain = 0
	guard_cd.clear()
	for r in roots:
		if is_instance_valid(r):
			r.queue_free()
	roots.clear()
	for n in get_tree().get_nodes_in_group("boss_prop"):
		if is_instance_valid(n):
			n.queue_free()
	for s in streaks:
		if is_instance_valid(s["node"]):
			(s["node"] as Node).queue_free()
	streaks.clear()
