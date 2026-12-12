extends Node3D
# 中ボス: シャボンオクトパス
#  シャボン玉と同じ、半透明の虹色の大ダコ (顔は目だけ)。石の床の浮島 (崩れる床 'y') で戦う。
#  ステージの仕掛け: 床がひとりでにひび割れて崩れ、その穴から虹色の触手が生えてくる (落とし穴の要領。pit_tentacle.gd)。
#      薙ぎ払い (プレイヤーを追ってねらう。穴へ落ちやすくなる) / 吸盤から泡を撃つ /
#      足をとらえる (ほとんど動けなくなる) / 複数本で体にまきついて、いろいろな向きから押す (押し返せないと泡に包まれる)。
#  本体の攻撃: 泡を扇形に吐く / 飛びかかって覆いかぶさり、頭の中に丸呑みする / 足をひろげて回る薙ぎ払い / 前の足で挟みこむ。
#  丸呑みされると、気力を多く吸われる。頭も足も大きくは動かさず、その場でゆっくり足ぶみするだけ (中の人は動かさない)。連打で抜け出せる。
#  吐き出すときは、墨を出す管 (漏斗) から、シャボン玉に包まれて吹き出される (状態異常はつけない)。
#  飛びかかりを外すと、倒れて動けない (針のダメージ2倍)。体力が半分を切ると、触手も攻撃も増える。

const FX = preload("res://scripts/fx.gd")
const OctoBody = preload("res://scripts/octo_body.gd")
const PitTentacle = preload("res://scripts/pit_tentacle.gd")

const MAX_HP := 58
const SCALE := 1.9           # 体の大きさ (OctoBody の何倍か)
const BODY_R := 2.2          # 頭の半径
const MOVE_R := 2.2          # 壁や穴にぶつかる半径
const HOLD_TIME := 5.5       # 取り込んでから吐き出すまで (連打で少し早くなる)
const ESCAPE_POWER := 14.0   # 自動で吐き出さない設定のとき、抜け出すのに必要な連打の量
const SPIT_POWER := 14.0
const SPIT_SPEED := 4.6
const DRAIN_FACTOR := 1.5    # 取り込まれている間の気力の減り (ふつうの丸呑みの何倍か)
const WALK_SPEED := 2.3
const BOSS_KINDS := ["bind", "heavy", "hiccup", "allure", "sticky", "confuse", "hypno", "bind"]
const WINDUP_T := 0.95
const LEAP_T := 1.0
const LEAP_H := 4.0
const LAND_R := 3.7          # 着地点からこの中にいると覆われる
const STUN_T := 2.0
const STUN_CHANCE := 0.5     # 飛びかかりを外したあと、弱点をさらして倒れる割合 (そうでなければ、すぐに足を伸ばして絡めとりにくる)
const GRAB_REACH := 11.5     # 足が絡めとりに伸びる距離 (遠くから撃っていても届く)
const SPIN_REACH := 6.0      # 回る薙ぎ払いが届く距離
const WARN_T := 0.9          # 床がひび割れてから崩れるまで (赤く光る)
const COLOR := Color(0.92, 0.7, 1.0)

var game
var display_name := "シャボンオクトパス"
var hp := MAX_HP
var max_hp := MAX_HP
var hit_radius := 2.5
var active := false
var dead := false
var home := Vector3.ZERO
var phase_t := 2.5
var pit_t := 3.5
var last_attack := -1
var last_pit := ""
var queue: Array = []
var mode := "idle"   # idle / spit / windup / leap / stun / spin / grab / hold
var mt := 0.0
var t := 0.0
var hop := 0.0
var flash := 0.0
var swallow_cd := 0.0
var roam_t := 0.0
var roam_to := Vector3.ZERO
var ending_still := false      # ゲームオーバーの部屋: 取り込んだまま、その場から動かない (main._apply_ending_pose)
var leap_from := Vector3.ZERO
var leap_to := Vector3.ZERO
var marker: MeshInstance3D = null
var spin_phase := "tele"
var spin_hit := false
var raised: Array = []
var grab_spread := false       # 今回の絡めとりは、両腕と両足をつかんで大の字にする (足 4 本)
var grab_tents: Array = []     # 近づいたとき、足から伸びて絡めとる触手 (全部消えたら、次の攻撃へ)
var open_dir_now := Vector3.BACK
var open_t := 0.0
var move_amount := 0.0
var squash := Vector2(1.0, 1.0)
var hinted_pit := false
var fig: Node3D
var body: Node3D


func _ready() -> void:
	add_to_group("target")
	add_to_group("enemy")
	add_to_group("octopus_boss")
	home = position
	fig = Node3D.new()
	add_child(fig)
	body = OctoBody.new()
	fig.add_child(body)
	body.build(SCALE, COLOR, true)
	_animate(0.0)


func _exit_tree() -> void:
	_remove_marker()


func aim_point() -> Vector3:
	return global_position + Vector3(0, hop + 2.9, 0)


func enraged() -> bool:
	return hp <= max_hp / 2


func holding() -> bool:
	return mode == "hold"


func body_r() -> float:
	return BODY_R


func drain_factor() -> float:
	return DRAIN_FACTOR


# 取り込んだプレイヤーを置く位置 (足もと)。頭のまん中に浮かぶ (頭が激しく揺れても、中の人はほとんど動かさない)
func belly_pos() -> Vector3:
	return global_position + Vector3(sin(t * 1.3) * 0.06, hop + OctoBody.HEAD_Y * SCALE - 1.0 + sin(t * 2.1) * 0.05, cos(t * 1.1) * 0.06)


func _later(delay: float, f: Callable) -> void:
	queue.append([delay, f])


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
	move_amount = move_toward(move_amount, 0.0, delta * 3.0)
	if ending_still:
		var wob := sin(t * 2.4) * 0.015
		squash = squash.lerp(Vector2(1.0 + wob, 1.0 - wob), minf(1.0, delta * 6.0))
		_animate(delta)
		return
	if not active:
		if not p.frozen and d < 24.0 and lv.cell_of(pp).y <= 14 and not game.over_quiet():
			active = true
			phase_t = 1.8
			pit_t = 2.4
			game.message("シャボンオクトパス「ぷくぷくぷく…」  床がひび割れて、穴から虹色の触手が生えてくる!", 4.5)
		_animate(delta)
		return

	for i in range(queue.size() - 1, -1, -1):
		queue[i][0] -= delta
		if queue[i][0] <= 0.0:
			var f: Callable = queue[i][1]
			queue.remove_at(i)
			f.call()
	if not p.spared():
		swallow_cd = maxf(0.0, swallow_cd - delta)
	# ステージの仕掛け: 泡だまりから触手が出る (本体の動きとは別に、ときどき)
	if not p.spared() and not p.frozen and mode != "hold":
		pit_t -= delta
		if pit_t <= 0.0:
			_pit_attack()
			pit_t = randf_range(1.5, 2.4) if enraged() else randf_range(2.2, 3.4)

	match mode:
		"idle":
			_face_to(to, delta * 3.0)
			if d > 4.6:
				var before := position
				position = lv.slide(position, to / maxf(d, 0.01) * WALK_SPEED * delta, MOVE_R)
				if position.distance_to(before) > WALK_SPEED * delta * 0.3:
					move_amount = 1.0
			var w := sin(t * 3.0) * 0.03
			squash = squash.lerp(Vector2(1.0 + w, 1.0 - w), minf(1.0, delta * 6.0))
			if not grab_tents.is_empty():
				var alive := false
				for g in grab_tents:
					if is_instance_valid(g) and not g.is_queued_for_deletion():
						alive = true
				if not alive:
					grab_tents.clear()
					phase_t = 2.4
			if not p.spared() and not p.frozen:
				phase_t -= delta
				if phase_t <= 0.0:
					_next_attack(d)
		"spit":
			mt -= delta
			_face_to(to, delta * 4.0)
			squash = squash.lerp(Vector2(0.96, 1.08), minf(1.0, delta * 6.0))
			if mt <= 0.0:
				_idle(1.5 if enraged() else 2.1)
		"windup":
			mt -= delta
			_face_to(to, delta * 5.0)
			squash = squash.lerp(Vector2(1.2, 0.7), minf(1.0, delta * 5.0))
			leap_to = _landing(pp)
			_update_marker(1.0 - mt / WINDUP_T)
			if mt <= 0.0:
				mode = "leap"
				mt = 0.0
				leap_from = position
				game.sfx.play_at("boing", global_position, 6.0)
		"leap":
			mt += delta
			var u := clampf(mt / LEAP_T, 0.0, 1.0)
			var flat := leap_from.lerp(leap_to, u)
			position = Vector3(flat.x, leap_from.y, flat.z)
			hop = 4.0 * LEAP_H * u * (1.0 - u)
			squash = squash.lerp(Vector2(0.9, 1.14), minf(1.0, delta * 8.0))
			_update_marker(1.0)
			if u >= 1.0:
				_land(pp)
		"stun":
			mt -= delta
			squash = squash.lerp(Vector2(1.22, 0.55), minf(1.0, delta * 9.0))
			if mt <= 0.0:
				_idle(1.2)
		"spin":
			_spin(delta, to, p, pp)
		"grab":
			mt -= delta
			_face_to(to, delta * 5.0)
			squash = squash.lerp(Vector2(1.05, 0.95), minf(1.0, delta * 6.0))
			if mt <= 0.0:
				_grab_snap(d)
		"hold":
			_hold(delta)
	_animate(delta)


func _idle(wait: float) -> void:
	mode = "idle"
	phase_t = wait
	raised = []


func _face_to(to: Vector3, k: float) -> void:
	if to.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, k))


# ---- 本体の攻撃を選ぶ ----

func _next_attack(d: float) -> void:
	var options: Array = [0, 1]
	if d < 8.0:
		options.append(2)
	if d < GRAB_REACH:
		options.append(3)
	if d < 6.5 or d > 8.0:
		options.append(3)        # 近づいてきた相手にも、離れて撃っている相手にも、足を伸ばす
	if enraged():
		options.append(1)
	options.erase(last_attack)
	if game.player.captured:
		options = [0, 2]         # 泡の中の相手 (「つかまっている間の敵の攻撃」): 飛びかかり・絡めとりはしない
	var pick: int = options[randi() % options.size()]
	last_attack = pick
	match pick:
		0:
			_start_spit()
		1:
			_start_windup()
		2:
			_start_spin()
		3:
			_start_grab()


# 口から、墨のかわりに泡を扇形に吐く
func _start_spit() -> void:
	mode = "spit"
	var n := 9 if enraged() else 7
	mt = 0.8 + n * 0.1 + 0.4
	body.funnel_hold(mt)           # 漏斗は、泡を吐いているあいだだけ出す
	game.sfx.play_at("charge", global_position, 3.0)
	for i in n:
		var k := float(i) / float(n - 1)
		_later(0.7 + float(i) * 0.1, _spit_one.bind(lerpf(-0.55, 0.55, k)))


func _spit_one(ang: float) -> void:
	if dead or mode != "spit":
		return
	var p = game.player
	var from: Vector3 = body.mouth_pos()
	var goal: Vector3 = p.global_position + Vector3(0, 0.95, 0)
	var dir := (goal - from).normalized().rotated(Vector3.UP, ang)
	var pool: Array = game.bubble_kinds("boss", BOSS_KINDS)
	var kind: String = pool[randi() % pool.size()] if not pool.is_empty() else "bind"
	if randf() < 0.18:
		kind = "bounce"
	game.level.shoot(kind, from + dir * 0.6, dir * 7.5, 0.55, 5.0, 0.0, 14.0)
	FX.pop(game.level, from + dir * 0.6, FX.kind_color(kind), 0.4)
	game.sfx.play_at("foam", from, -2.0)


# ---- 飛びかかって覆いかぶさる ----

func _start_windup() -> void:
	mode = "windup"
	mt = WINDUP_T
	game.sfx.play_at("charge", global_position, 4.0)


func _landing(pp: Vector3) -> Vector3:
	var out := Vector3(pp.x, position.y, pp.z)
	for i in 8:
		if not game.level.blocked_at(out, MOVE_R * 0.8):
			break
		out = out.lerp(position, 0.2)
	return out


func _land(pp: Vector3) -> void:
	hop = 0.0
	position = Vector3(leap_to.x, leap_from.y, leap_to.z)
	_remove_marker()
	squash = Vector2(1.35, 0.5)
	FX.pop(game.level, global_position + Vector3(0, 0.4, 0), COLOR, 2.0)
	game.sfx.play_at("stomp", global_position, 4.0)
	var p = game.player
	var near := Vector2(pp.x - global_position.x, pp.z - global_position.z).length() < LAND_R and pp.y < position.y + 2.6
	if near and swallow_cd <= 0.0 and try_swallow():
		return
	swallow_cd = 0.8
	if near:
		swallow_cd = 2.0     # 泡の盾などではじかれた
		mode = "stun"
		mt = STUN_T
	elif randf() < STUN_CHANCE:
		mode = "stun"
		mt = STUN_T
		game.message("シャボンオクトパスは、ぺたんと倒れて目を回している! 今だ!", 2.5)
	else:
		# 弱点はさらさず、すぐに足を伸ばして絡めとりにくる
		_start_grab()


func _update_marker(u: float) -> void:
	if marker == null:
		marker = FX.mesh(game.level, FX.cyl(LAND_R, LAND_R, 0.04, 40), _marker_mat())
	marker.global_position = Vector3(leap_to.x, leap_to.y + 0.05, leap_to.z)
	var k := lerpf(0.35, 1.0, clampf(u, 0.0, 1.0))
	marker.scale = Vector3(k, 1.0, k)


func _marker_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.55, 0.85, 0.3)
	return m


func _remove_marker() -> void:
	if marker != null and is_instance_valid(marker):
		marker.queue_free()
	marker = null


# ---- 足をひろげて回る薙ぎ払い ----

func _start_spin() -> void:
	mode = "spin"
	spin_phase = "tele"
	mt = 0.9
	spin_hit = false
	game.sfx.play_at("charge", global_position, 4.0)


func _spin(delta: float, to: Vector3, p, pp: Vector3) -> void:
	mt -= delta
	if spin_phase == "tele":
		_face_to(to, delta * 4.0)
		squash = squash.lerp(Vector2(1.1, 0.85), minf(1.0, delta * 6.0))
		if mt <= 0.0:
			spin_phase = "turn"
			mt = 1.3
			game.sfx.play_at("wind", global_position, 5.0)
		return
	rotation.y += TAU / 1.3 * delta
	squash = squash.lerp(Vector2(1.08, 0.9), minf(1.0, delta * 6.0))
	if not spin_hit and not p.captured and not p.frozen and p.invuln <= 0.0:
		_spin_hit_check(p, pp)
	if mt <= 0.0:
		_idle(1.5 if enraged() else 2.2)


func _spin_hit_check(p, pp: Vector3) -> void:
	var pc := Vector2(pp.x, pp.z)
	var centre_y := pp.y + 0.95
	for leg in body.legs:
		for j in range(1, OctoBody.SEGS):
			var gp: Vector3 = (leg["segs"][j] as Node3D).global_position
			if Vector2(gp.x, gp.z).distance_to(pc) < 0.75 + 0.2 * SCALE and absf(gp.y - centre_y) < 1.3:
				spin_hit = true
				var out := Vector3(pp.x - global_position.x, 0, pp.z - global_position.z).normalized()
				var tangent := Vector3(-out.z, 0, out.x)
				p.knock((tangent * 0.8 + out * 0.5).normalized() * 11.0 + Vector3(0, 3.0, 0), 0.45)
				game.sfx.play("boing")
				game.message("足に薙ぎ払われた!")
				FX.pop(game.level, gp, Color(1.0, 0.8, 0.95), 0.7)
				return


# ---- 前の足で挟みこむ ----

func _start_grab() -> void:
	mode = "grab"
	mt = 0.9
	var dir: Vector3 = game.player.global_position - global_position
	grab_spread = game.opt("grip4") == 0 and randf() < (0.55 if enraged() else 0.4)
	raised = body.legs_toward(dir, 4 if grab_spread else 2)
	game.sfx.play_at("charge", global_position, 3.0)


func _grab_snap(d: float) -> void:
	var p = game.player
	var legs_up: Array = raised.duplicate()
	raised = []
	var pp: Vector3 = p.global_position
	var near: bool = d < GRAB_REACH and not p.captured and not p.frozen and p.invuln <= 0.0 and pp.y < position.y + 2.5
	if not near:
		_idle(1.6)
		return
	# 足の2本が、そのまま伸びて体にからみつく (ステージの触手の「巻きつき」と同じ動き)。
	#  ときどき 4 本で、両腕と両足をつかんで大の字にする (grab_spread)
	var pool: Array = game.bubble_kinds("boss", BOSS_KINDS)
	var ks: Array = []
	for i in 3:
		ks.append(pool[randi() % pool.size()] if not pool.is_empty() else "bind")
	var grp := {"members": [], "total": 2, "done": false}
	var lv = game.level
	var slot := 0
	var spread := grab_spread and legs_up.size() >= 4
	if spread:
		# 手足首ごとに、いちばん近い足をあてる (交差しないように)
		var free: Array = legs_up.duplicate()
		var assigned: Array = []
		for limb in 4:
			var gp: Vector3 = p.tent_grip(limb)
			var best := 0
			var best_d := INF
			for k in free.size():
				var dd: float = (body.legs[free[k]]["root"] as Node3D).global_position.distance_to(gp)
				if dd < best_d:
					best_d = dd
					best = k
			assigned.append(free[best])
			free.remove_at(best)
		legs_up = assigned
	for li in legs_up:
		var root: Node3D = body.legs[li]["root"]
		var n: Node3D = PitTentacle.new()
		n.set("game", game)
		n.set("boss", self)
		n.set("action", "coil")
		n.set("kinds", ks)
		n.set("group", grp)
		n.set("slot", slot)
		n.set("leg_root", root)
		if spread:
			n.set("grip_limb", slot)     # 右手・左手・右足・左足の順に、手足首をつかむ
		var rp: Vector3 = root.global_position
		n.position = Vector3(rp.x, maxf(lv.floor_h(rp), 0.0), rp.z)
		lv.add_child(n)
		(grp["members"] as Array).append(n)
		grab_tents.append(n)
		slot += 1
	grp["total"] = (grp["members"] as Array).size()
	FX.pop(lv, pp + Vector3(0, 1.0, 0), Color(1.0, 0.85, 0.95), 0.9)
	game.sfx.play_at("blub", pp, 3.0)
	mode = "idle"
	phase_t = 99.0       # からみついている間は、次の攻撃をしない (全部消えると決まる)


# 手足をつかんだ触手の膜が閉じるとき: 口 (漏斗) から大きなシャボン玉を吹きつけて、閉じ込める (squeeze.gd の wrap_shot)
func shoot_wrap_bubble(sq) -> void:
	var p = game.player
	var to: Vector3 = p.global_position - global_position
	to.y = 0.0
	if to.length() > 0.1:
		rotation.y = atan2(-to.x, -to.z)
	body.funnel_hold(1.4, true)
	var from: Vector3 = body.mouth_pos()
	var goal: Vector3 = p.global_position + Vector3(0, 0.95, 0)
	var dur := 0.85
	var bub := FX.bubble(0.35, COLOR, 0.4, 0.05)
	game.level.add_child(bub)
	bub.global_position = from
	var tw := bub.create_tween()
	tw.set_parallel(true)
	tw.tween_property(bub, "global_position", goal, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_property(bub, "scale", Vector3.ONE * 3.2, dur)
	tw.chain().tween_callback(bub.queue_free)
	game.sfx.play_at("charge", from, 2.0)
	game.message("シャボンオクトパスが、大きなシャボン玉を吹きつけてきた!", 2.5)
	sq.shot_t = dur


# ---- 丸呑み ----

func try_swallow() -> bool:
	var p = game.player
	if dead or p.captured or p.frozen or p.invuln > 0.0:
		return false
	if not p.swallow(self, HOLD_TIME, ESCAPE_POWER):
		swallow_cd = 2.0
		return false
	mode = "hold"
	mt = 0.0
	hop = 0.0
	open_t = 0.0
	queue.clear()
	_remove_marker()
	FX.pop(game.level, global_position + Vector3(0, 2.4, 0), COLOR, 2.0)
	game.sfx.play_at("blub", global_position, 6.0)
	game.message("ぬるるんっ… シャボンオクトパスの頭の中に取り込まれた! 気力がどんどん吸われる! (連打で抜け出そう)", 4.0)
	return true


func _hold(delta: float) -> void:
	mt += delta
	open_t -= delta
	if open_t <= 0.0:
		open_t = 0.6
		open_dir_now = _open_dir()
	var want := atan2(-open_dir_now.x, -open_dir_now.z)
	rotation.y = lerp_angle(rotation.y, want, minf(1.0, delta * 2.0))
	var w := sin(t * 3.0) * 0.015
	squash = squash.lerp(Vector2(1.0 + w, 1.0 - w), minf(1.0, delta * 6.0))
	if game.over_quiet():
		_roam(delta)


# ゲームオーバーの部屋: 取り込んだまま、広間をゆっくり歩きまわる (戦いでは動かさない)
func _roam(delta: float) -> void:
	var lv = game.level
	roam_t -= delta
	var to := roam_to - position
	to.y = 0.0
	if roam_t <= 0.0 or to.length() < 1.0:
		roam_t = randf_range(3.0, 5.0)
		roam_to = position
		for tries in 24:
			var c := Vector2i(randi_range(1, lv.w - 2), randi_range(1, lv.h - 2))
			var q: Vector3 = lv.center(c, position.y)
			if lv.is_ground_cell(c) and Vector2(q.x - position.x, q.z - position.z).length() > 5.0 and not lv.blocked_at(q, MOVE_R):
				roam_to = q
				break
		to = roam_to - position
		to.y = 0.0
	var n := to.normalized()
	var before := position
	position = lv.slide(position, n * WALK_SPEED * 0.6 * delta, MOVE_R)
	if position.distance_to(before) > WALK_SPEED * delta * 0.15:
		move_amount = 1.0
	else:
		roam_t = minf(roam_t, 0.2)          # 壁や穴に当たったら、行き先を決め直す


func spit(broke: bool = false) -> void:
	var p = game.player
	if not p.swallowed or p.swallower != self:
		return
	var dir := _open_dir()
	rotation.y = atan2(-dir.x, -dir.z)     # 正面 (漏斗) を、開いた向きへ
	body.funnel_hold(0.9, true)
	p.global_position = exit_point()
	var say := tr("ずぼっ! もがいてタコの頭から抜け出した! …けれど、シャボン玉に包まれたままだ!") if broke \
		else tr("ぷしゅーっ! タコの墨を出す管から、シャボン玉に包まれて吹き出された!")
	p.spit_out(dir * SPIT_SPEED, "", SPIT_POWER, broke, say)
	FX.pop(game.level, body.siphon_tip(), COLOR.lerp(Color.WHITE, 0.4), 1.6)
	FX.pop(game.level, body.siphon_tip() + dir * 0.8, Color(0.85, 0.95, 1.0), 1.0)
	game.sfx.play_at("bigpop", global_position, -2.0)
	on_player_left()


func on_player_left() -> void:
	if mode != "hold":
		return
	mode = "stun"
	mt = 1.6
	hop = 0.0
	swallow_cd = 3.5
	phase_t = 2.0
	body.shake_amount = 0.0


func exit_point() -> Vector3:
	var dir := _open_dir()
	var tip: Vector3 = global_position + dir * (BODY_R + 1.0)
	tip.y = game.level.floor_h(tip) + 0.1
	return tip


func _open_dir() -> Vector3:
	var lv = game.level
	var front: Vector3 = body.front_dir()
	var best: Vector3 = front
	var best_score := -1.0
	for i in 12:
		var dir: Vector3 = front.rotated(Vector3.UP, TAU * i / 12.0)
		var run := 0.0
		for s in range(1, 9):
			if lv.blocked_at(global_position + dir * float(s) * 1.0, 0.8):
				break
			run = float(s)
		var score := run + (0.4 if i == 0 else 0.0)
		if score > best_score:
			best_score = score
			best = dir
	return best


# ---- ステージの仕掛け: 崩れた床の穴から生える触手 ----
#  床 (石の床 'y') が、ここぞという所でひび割れて崩れ (落とし穴と同じ)、その穴から虹色の触手が生えてくる。
#  穴は触手が生えている間は開いたまま。そのあとも少し開いている (うっかり落ちると、泡だまりに包まれて運び戻される)。

# 崩せる床 (まだ崩れていない・触手が出ていない) のうち、center からの距離が lo〜hi のものの一覧 [マスの座標]
#  プレイヤーのすぐそば (2m 以内) と、本体の足もとは除く
func _free_tiles(lo: float, hi: float, center: Vector3) -> Array:
	var lv = game.level
	var pp: Vector3 = game.player.global_position
	var out: Array = []
	for c in lv.tiles:
		var tl = lv.tiles[c]
		if not is_instance_valid(tl) or tl.mode != 2 or tl.state != 0:
			continue
		var wp: Vector3 = lv.center(c)
		var dd := Vector2(wp.x - center.x, wp.z - center.z).length()
		if dd < lo or dd > hi:
			continue
		if Vector2(wp.x - pp.x, wp.z - pp.z).length() < 2.0:
			continue
		if Vector2(wp.x - global_position.x, wp.z - global_position.z).length() < 3.2:
			continue
		out.append(c)
	return out


func _tentacle_count() -> int:
	var n := 0
	for t0 in get_tree().get_nodes_in_group("boss_prop"):
		if is_instance_valid(t0) and t0.get("action") != null and not t0.is_queued_for_deletion():
			n += 1
	return n


# 割れかけの床 (まだ触手が出ていない) の数も、触手の数に入れる
func _pending_cracks() -> int:
	var n := 0
	for c in game.level.tiles:
		var tl = game.level.tiles[c]
		if is_instance_valid(tl) and tl.mode == 2 and tl.state == 1:
			n += 1
	return n


func _snared_now() -> bool:
	for t0 in get_tree().get_nodes_in_group("boss_prop"):
		if is_instance_valid(t0) and t0.get("action") == "snare" and not t0.is_queued_for_deletion():
			return true
	return false


# 床 c をひび割れさせる。割れたら (WARN_T 秒後)、そこから触手 act が生える。props は触手に渡す設定
func _crack(c: Vector2i, act: String, props: Dictionary = {}) -> void:
	var lv = game.level
	var tl: Node3D = lv.tiles[c]
	var cfg := props.duplicate()
	tl.warn(WARN_T, func() -> void: _erupt(c, act, cfg))
	game.sfx.play_at("crack", lv.center(c), 1.0)


func _erupt(c: Vector2i, act: String, props: Dictionary) -> void:
	if dead or not active:
		return
	var lv = game.level
	var tl: Node3D = lv.tiles.get(c)
	if tl == null or not is_instance_valid(tl):
		return
	var n: Node3D = PitTentacle.new()
	n.set("game", game)
	n.set("boss", self)
	n.set("action", act)
	var pool: Array = game.bubble_kinds("boss", BOSS_KINDS)
	var ks: Array = []
	for i in 3:
		ks.append(pool[randi() % pool.size()] if not pool.is_empty() else "bind")
	n.set("kinds", ks)
	n.set("tile", tl)
	for k in props:
		n.set(k, props[k])
	n.position = lv.center(c, 0.0)
	tl.hold = true
	lv.add_child(n)
	if props.has("group"):
		(props["group"]["members"] as Array).append(n)
	FX.pop(lv, lv.center(c, 0.3), Color(0.85, 0.8, 1.0), 1.4)


func _pit_attack() -> void:
	var p = game.player
	var limit := 5 if enraged() else 3
	var n := _tentacle_count() + _pending_cracks()
	if n >= limit:
		return
	var options: Array = ["sweep", "sweep", "shoot", "snare", "coil", "press"]
	if enraged():
		options.append("coil")
		options.append("press")
		options.append("snare")
		if game.opt("grip4") == 0:
			options.append("grip")
	if last_pit != "":
		options.erase(last_pit)
	if p.captured or p.snare_t > 0.0 or _snared_now():
		options.erase("snare")
		options.erase("coil")
		options.erase("press")
		options.erase("grip")
	if n > 0:
		options.erase("coil")    # 包みこみ・包囲・大の字は、ほかの触手がいない間だけ
		options.erase("press")
		options.erase("grip")
	if options.is_empty():
		return
	var pp: Vector3 = p.global_position
	options.shuffle()
	for pick in options:
		if _do_pit(pick, pp):
			return


func _do_pit(kind: String, pp: Vector3) -> bool:
	var p = game.player
	var lead := pp + Vector3(p.velocity.x, 0.0, p.velocity.z) * 0.8
	match kind:
		"sweep":
			var tiles := _free_tiles(3.0, 7.5, lead)
			if tiles.is_empty():
				return false
			var n := 2 if enraged() and tiles.size() >= 2 else 1
			tiles.shuffle()
			for i in n:
				_crack(tiles[i], "sweep", {"side": 1.0 if randf() < 0.5 else -1.0, "double": enraged() and randf() < 0.6})
			last_pit = "sweep"
			_pit_hint()
			return true
		"shoot":
			var tiles2 := _free_tiles(4.0, 12.0, pp)
			if tiles2.is_empty():
				return false
			tiles2.shuffle()
			var n2 := 2 if enraged() and tiles2.size() >= 2 else 1
			for i in n2:
				_crack(tiles2[i], "shoot")
			last_pit = "shoot"
			_pit_hint()
			return true
		"snare":
			var tiles3 := _free_tiles(2.2, 4.8, pp)
			if tiles3.is_empty():
				return false
			_crack(tiles3[randi() % tiles3.size()], "snare")
			last_pit = "snare"
			_pit_hint()
			return true
		"coil":
			var ring := _ring_tiles(pp, 4 if enraged() else 3)
			if ring.size() < 3:
				return false
			var grp := {"members": [], "total": ring.size(), "done": false}
			for i in ring.size():
				_crack(ring[i], "coil", {"group": grp, "slot": i})
			last_pit = "coil"
			_pit_hint()
			return true
		"grip":
			if game.opt("grip4") != 0:
				return false
			var ring3 := _ring_tiles(pp, 4)
			if ring3.size() < 4:
				return false
			var grp3 := {"members": [], "total": 4, "done": false}
			# 手足首ごとに、いちばん近い穴をあてる (触手が交差しないように)
			var free3: Array = ring3.duplicate()
			for limb in 4:
				var gp: Vector3 = p.tent_grip(limb)
				var bi := 0
				var bd := INF
				for k in free3.size():
					var dd: float = game.level.center(free3[k]).distance_to(gp)
					if dd < bd:
						bd = dd
						bi = k
				_crack(free3[bi], "coil", {"group": grp3, "slot": limb, "grip_limb": limb})
				free3.remove_at(bi)
			last_pit = "grip"
			_pit_hint()
			return true
		"press":
			var ring2 := _ring_tiles(pp, 4 if enraged() else 3)
			if ring2.size() < 3:
				return false
			var grp2 := {"members": [], "total": ring2.size(), "done": false}
			for i in ring2.size():
				_crack(ring2[i], "press", {"group": grp2, "slot": i})
			last_pit = "press"
			_pit_hint()
			return true
	return false


# プレイヤーを取りかこむように、いろいろな向きにある床を n 枚えらぶ (できなければ空)
func _ring_tiles(pp: Vector3, n: int) -> Array:
	var cands := _free_tiles(2.4, 5.6, pp)
	if cands.size() < 3:
		return []
	var lv = game.level
	var ang := func(c: Vector2i) -> float:
		var wp: Vector3 = lv.center(c)
		return atan2(wp.z - pp.z, wp.x - pp.x)
	cands.shuffle()
	var chosen: Array = [cands[0]]
	while chosen.size() < n:
		var best: Vector2i = Vector2i(-1, -1)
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
		if best.x < 0 or best_gap < deg_to_rad(50.0):
			break
		chosen.append(best)
	return chosen if chosen.size() >= 3 else []


func _pit_hint() -> void:
	if hinted_pit:
		return
	hinted_pit = true
	game.message("床が割れて、穴から触手が! 赤く光る床は崩れる合図 — 離れよう。薙ぎ払いは光る点の上を通る (高く跳べば越えられる)。穴に落ちると泡に包まれて戻される", 4.5)


# ---- 見た目 ----

func _animate(delta: float) -> void:
	fig.scale = Vector3(squash.x, squash.y, squash.x)
	fig.position.y = hop
	var leg_mode := "rest"
	match mode:
		"idle":
			leg_mode = "walk" if move_amount > 0.1 else "rest"
		"spit":
			leg_mode = "rest"
		"leap":
			leg_mode = "umbrella"
		"stun":
			leg_mode = "flop"
		"spin":
			leg_mode = "spin" if spin_phase == "turn" else "umbrella"
		"grab":
			leg_mode = "raise"
		"hold":
			leg_mode = "hold"
	body.shake_amount = move_toward(body.shake_amount, 1.0 if mode == "hold" else 0.0, delta * 3.0)
	body.prime_amount = move_toward(body.prime_amount, 1.0 if mode == "grab" or mode == "windup" else 0.0, delta * 3.0)
	body.squint = mode == "hold"
	body.flash_amount = flash
	body.animate(delta, leg_mode, t, raised, move_amount)


func on_needle(_dir: Vector3) -> void:
	if dead:
		return
	if not active:
		active = true
		phase_t = 1.5
	var dmg := 2 if mode == "stun" else 1
	hp -= dmg
	flash = 0.2
	game.sfx.play_at("hit", global_position)
	FX.pop(game.level, aim_point(), Color(1.0, 0.8, 0.95), 0.4 * dmg)
	if hp <= max_hp / 2 and hp + dmg > max_hp / 2:
		game.message("シャボンオクトパス「ぷくぷくぷくぷくっ!!」  虹色の体がいっそう明るく光りだした!", 4.0)
		pit_t = minf(pit_t, 1.0)
	if hp <= 0:
		_die()


func _die() -> void:
	dead = true
	queue.clear()
	_remove_marker()
	remove_from_group("target")
	game.add_kill(self)
	for n in get_tree().get_nodes_in_group("boss_prop"):
		if is_instance_valid(n):
			n.queue_free()
	for i in 12:
		var off := Vector3(randf_range(-3, 3), randf_range(0.5, 5.0), randf_range(-3, 3))
		FX.pop(game.level, global_position + off, FX.kind_color(FX.EFFECT_KINDS[randi() % FX.EFFECT_KINDS.size()]), randf_range(0.7, 1.6))
	game.sfx.play("bigpop", 3.0)
	visible = false
	game.on_midboss_defeated(position, "シャボンオクトパス「ぷく… ぷくく……」  虹色の大ダコは、無数の泡になってはじけた!")
	queue_free()


func reset_fight() -> void:
	hp = max_hp
	active = false
	queue.clear()
	mode = "idle"
	position = home
	rotation = Vector3.ZERO
	hop = 0.0
	phase_t = 2.5
	pit_t = 3.5
	squash = Vector2(1.0, 1.0)
	raised = []
	_remove_marker()
	body.shake_amount = 0.0
	for n in get_tree().get_nodes_in_group("boss_prop"):
		if is_instance_valid(n):
			n.queue_free()
	game.level.reset_tiles()
