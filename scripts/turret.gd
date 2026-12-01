extends Node3D
# 泡砲台 (床から生えたノズル): 壁の泡大砲と違って、部屋のまん中からどの方向にも撃てる。
#  mode:
#   track : ノズルをゆっくり回してプレイヤーを狙う。狙いが合うとノズルが光り、少しして撃つ。
#           光っている間は回るのが遅いので、横へ走ればかわせる。
#   spin  : 3本のノズルをくるくる回しながら、渦巻き状に小さな泡をまき散らす (撃つ/休むをくり返す)。
#   lob   : 山なりに泡を打ち上げる。落ちる場所の床に輪が出て、着地するとはじけて小さな泡に分かれる。
#           壁の向こうからでも飛んでくる。
#  針を当てるとノズルが泡で詰まって、しばらく撃てなくなる。

const FX = preload("res://scripts/fx.gd")

const TRACK_TURN := 1.7
const CHARGE := 0.55
const CLOG := 3.5

var game
var kinds: Array = ["bind"]
var mode := "track"
var gated := false
var band := 0.0     # 0 より大きいと、高さの差がこれより大きい相手は撃たない (泡の大塔)
var hit_radius := 0.6
var yaw := 0.0
var t := 1.5
var charge_t := -1.0
var spin_on := false
var clog := 0.0
var idx := 0
var head: Node3D
var glow_mat: StandardMaterial3D
var foam: MeshInstance3D
var marker: MeshInstance3D
var marker_mat: StandardMaterial3D
var marker_t := 0.0


func _ready() -> void:
	add_to_group("target")
	t = randf_range(1.0, 2.5)
	yaw = randf() * TAU
	var metal := FX.mat(Color(0.5, 0.55, 0.62), 0.35, 0.85)
	var dark := FX.mat(Color(0.2, 0.22, 0.27), 0.6, 0.5)
	# 床の丸い台座と、生えている胴
	FX.mesh(self, FX.cyl(0.85, 0.95, 0.12, 18), dark, Vector3(0, 0.06, 0))
	FX.mesh(self, FX.cyl(0.42, 0.55, 0.7, 14), metal, Vector3(0, 0.45, 0))
	# 体でぶつかる (通り抜けられない)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.55
	sh.height = 1.3
	cs.shape = sh
	cs.position.y = 0.65
	body.add_child(cs)
	add_child(body)
	head = Node3D.new()
	head.position = Vector3(0, 0.95, 0)
	add_child(head)
	FX.mesh(head, FX.sphere(0.42, 14), metal, Vector3.ZERO, Vector3.ZERO, Vector3(1, 0.85, 1))
	var tip_col := Color(0.5, 0.9, 1.0)
	glow_mat = FX.mat(tip_col, 0.3, 0.0, 0.6)
	var n_noz := 3 if mode == "spin" else 1
	for i in n_noz:
		var a := TAU * i / float(n_noz)
		var piv := Node3D.new()
		piv.rotation.y = a
		head.add_child(piv)
		if mode == "lob":
			# 上向きの太い筒
			var tube := FX.mesh(piv, FX.cyl(0.2, 0.26, 0.6, 12), metal, Vector3(0, 0.3, -0.18), Vector3(-0.6, 0, 0))
			tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			FX.mesh(piv, FX.torus(0.16, 0.24), glow_mat, Vector3(0, 0.55, -0.37), Vector3(-0.6 + PI * 0.5, 0, 0))
		else:
			FX.mesh(piv, FX.cyl(0.13, 0.18, 0.6, 10), metal, Vector3(0, 0, -0.55), Vector3(-PI * 0.5, 0, 0))
			FX.mesh(piv, FX.torus(0.1, 0.17), glow_mat, Vector3(0, 0, -0.86), Vector3(PI * 0.5, 0, 0))
	# ノズルが詰まったときの泡
	foam = FX.bubble(0.45, Color(0.9, 0.95, 1.0), 0.3, 0.06)
	foam.visible = false
	head.add_child(foam)
	if mode == "lob":
		marker_mat = FX.mat(Color(1.0, 0.6, 0.7, 0.0), 0.3, 0.0, 1.0)
		marker_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		marker = MeshInstance3D.new()
		marker.mesh = FX.torus(0.85, 1.05)
		marker.material_override = marker_mat
		marker.scale = Vector3(1, 0.05, 1)
		marker.top_level = true
		marker.visible = false
		add_child(marker)


func aim_point() -> Vector3:
	return global_position + Vector3(0, 0.95, 0)


func _kind() -> String:
	return kinds[idx % kinds.size()]


func _process(delta: float) -> void:
	var p = game.player
	var pp: Vector3 = p.global_position
	head.rotation.y = yaw
	if marker != null and marker.visible:
		marker_t -= delta
		marker_mat.albedo_color.a = clampf(0.9 - marker_t * 0.5, 0.2, 0.9)
		marker.rotation.y += delta * 2.0
		if marker_t <= -0.2:
			marker.visible = false
	if clog > 0.0:
		clog -= delta
		foam.visible = true
		foam.scale = Vector3.ONE * (0.8 + sin(clog * 9.0) * 0.08)
		glow_mat.emission_energy_multiplier = 0.1
		if clog <= 0.0:
			foam.visible = false
			FX.pop(game.level, aim_point(), Color(0.9, 0.95, 1.0), 0.5)
			game.sfx.play_at("pop", global_position, -4.0)
		return
	var to := pp - global_position
	to.y = 0.0
	var d := to.length()
	if d > 30.0 or (band > 0.0 and absf(pp.y - global_position.y) > band):
		return
	if gated:
		var b = game.boss
		if b == null or not is_instance_valid(b) or not b.active or b.dead:
			return
	match mode:
		"track":
			_track(delta, p, to, d)
		"spin":
			_spin(delta, p, d)
		"lob":
			_lob(delta, p, d)


func _sees(p) -> bool:
	return game.level.los(aim_point(), p.global_position + Vector3(0, 1.0, 0))


func _track(delta: float, p, to: Vector3, d: float) -> void:
	var want := atan2(-to.x, -to.z)
	var diff := wrapf(want - yaw, -PI, PI)
	var turn := TRACK_TURN if charge_t < 0.0 else 0.5
	yaw += clampf(diff, -turn * delta, turn * delta)
	t -= delta
	if charge_t >= 0.0:
		charge_t -= delta
		glow_mat.emission_energy_multiplier = 1.0 + (CHARGE - charge_t) * 12.0
		if charge_t <= 0.0:
			charge_t = -1.0
			glow_mat.emission_energy_multiplier = 0.6
			var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
			var o := aim_point() + fwd * 0.95
			var tgt: Vector3 = p.global_position + Vector3(0, 0.9, 0)
			var dv := tgt - o
			var dir := fwd
			dir.y = clampf(dv.y / maxf(Vector2(dv.x, dv.z).length(), 1.0), -0.3, 0.3)
			game.level.shoot(_kind(), o, dir.normalized() * 8.5, 0.6, 5.0, 0.0, 14.0)
			game.sfx.play_at("blub", global_position, -2.0)
			idx += 1
			t = randf_range(1.6, 2.2)
		return
	glow_mat.emission_energy_multiplier = 0.6
	if t <= 0.0 and d < 16.0 and d > 1.2 and absf(diff) < 0.2 and not p.captured and not p.frozen and _sees(p):
		charge_t = CHARGE
		glow_mat.albedo_color = FX.kind_color(_kind())
		glow_mat.emission = FX.kind_color(_kind())
		game.sfx.play_at("click", global_position, 0.0)


func _spin(delta: float, p, d: float) -> void:
	t -= delta
	if spin_on:
		yaw += delta * 1.5
		glow_mat.emission_energy_multiplier = 2.5
		charge_t -= delta
		if charge_t <= 0.0:
			charge_t = 0.32
			for i in 3:
				var a := yaw + TAU * i / 3.0
				var dir := Vector3(-sin(a), 0, -cos(a))
				game.level.shoot(kinds[(idx + i) % kinds.size()], aim_point() + dir * 0.95, dir * 6.0, 0.38, 3.2, 0.0, 10.0)
			game.sfx.play_at("foam", global_position, -8.0)
		if t <= 0.0:
			spin_on = false
			idx += 1
			t = 2.2
	else:
		yaw += delta * 0.4
		# 回り始める直前はちかちか光る
		glow_mat.emission_energy_multiplier = 0.4 + (2.5 if t < 0.6 and fmod(t, 0.2) > 0.1 else 0.0)
		if t <= 0.0:
			if d < 14.0 and not p.frozen and _sees(p):
				spin_on = true
				t = 3.6
				charge_t = 0.0
				glow_mat.albedo_color = FX.kind_color(kinds[idx % kinds.size()])
				glow_mat.emission = glow_mat.albedo_color
			else:
				t = 0.5


func _lob(delta: float, p, d: float) -> void:
	var to: Vector3 = p.global_position - global_position
	var want := atan2(-to.x, -to.z)
	yaw = lerp_angle(yaw, want, minf(1.0, delta * 2.0))
	t -= delta
	glow_mat.emission_energy_multiplier = 0.6 + (3.0 if t < 0.5 else 0.0)
	if t > 0.0:
		return
	t = randf_range(2.6, 3.4)
	if d > 18.0 or d < 1.5 or p.captured or p.frozen:
		t = 0.8
		return
	var lv = game.level
	# 走っている先を少しだけ読んで落とす
	var hv := Vector3(p.velocity.x, 0, p.velocity.z)
	var tgt: Vector3 = p.global_position + hv * 0.6
	if lv.solid_at(tgt, 0.3) or not lv.is_ground_cell(lv.cell_of(tgt)):
		tgt = p.global_position
	tgt.y = lv.floor_h(tgt)
	var o := aim_point() + Vector3(0, 0.6, 0)
	var g := 11.0
	var tt := 1.25
	var flat := tgt - o
	flat.y = 0.0
	var vy := (tgt.y + 0.2 - o.y) / tt + 0.5 * g * tt
	# 天井にぶつからない高さに抑える
	var top: float = minf(lv.ceil_h(lv.cell_of(global_position)), lv.ceil_h(lv.cell_of(tgt))) - 0.6
	var peak := o.y + vy * vy / (2.0 * g)
	if peak > top:
		vy = sqrt(maxf(0.5, 2.0 * g * (top - o.y)))
		# 低い弾道なら滞空時間が短くなる: 落ちる時間を計算し直す
		var fall := sqrt(maxf(0.01, 2.0 * (top - tgt.y - 0.2) / g))
		tt = vy / g + fall
	var vel := flat / tt + Vector3(0, vy, 0)
	var k := _kind()
	idx += 1
	game.level.shoot(k, o, vel, 0.55, tt + 1.0, 0.0, 14.0, {"gravity": g, "split_n": 4, "split_kinds": [k]})
	game.sfx.play_at("blub", global_position, 0.0)
	if marker != null:
		marker.global_position = tgt + Vector3(0, 0.05, 0)
		marker_mat.albedo_color = FX.kind_color(k)
		marker_mat.albedo_color.a = 0.2
		marker_t = tt
		marker.visible = true


func on_needle(_dir: Vector3) -> void:
	if clog > 0.0:
		clog = CLOG
		return
	clog = CLOG
	charge_t = -1.0
	spin_on = false
	t = 1.0
	game.sfx.play_at("blub", global_position, -2.0)
	FX.pop(game.level, aim_point(), Color(0.9, 0.95, 1.0), 0.4)
