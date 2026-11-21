extends Node3D
# 泡だまりの水位が上がる部屋
#  部屋にいる間、一定時間ごとに床のすき間から泡がわき出して、部屋じゅうの泡だまりの水位が上がる。
#  少し高いブロックの上に乗っていればやりすごせる。床にいると泡に飲み込まれて閉じ込められる。

const FX = preload("res://scripts/fx.gd")
const CELL := 4.0

const CALM_FIRST := 4.0
const CALM := 7.0
const WARN := 3.0
const RISE := 1.4
const HIGH := 3.4
const FALL := 2.2
const LOW_Y := -0.35
const HIGH_Y := 0.85

var game
var room_org := Vector2i.ZERO
var room_size := Vector2i(7, 7)
var linked := false   # true: 追跡の間の仕掛け。作動中だけ動き、泡に浸かると足を取られて遅くなる
var active := false
var slow_msg_cd := 0.0
var state := 0     # 0 静か, 1 予兆, 2 上昇, 3 満ちている, 4 引いていく
var t := CALM_FIRST
var level_y := LOW_Y
var caught := false
var was_inside := false
var surface: MeshInstance3D
var surf_mat: StandardMaterial3D
var foam: MultiMeshInstance3D
var foam_base: Array = []
var vents: Array = []
var vent_mats: Array = []


func _ready() -> void:
	var sz := Vector3(room_size.x * CELL, 0.0, room_size.y * CELL)
	position = Vector3(room_org.x * CELL + sz.x * 0.5, 0.0, room_org.y * CELL + sz.z * 0.5)
	surf_mat = FX.mat(Color(0.82, 0.88, 1.0, 0.0), 0.35, 0.0, 0.3)
	surf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface = FX.mesh(self, FX.box(Vector3(sz.x, 0.08, sz.z)), surf_mat, Vector3(0, LOW_Y, 0))
	# 表面の泡 (水位といっしょに上下する)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = FX.sphere(1.0, 10)
	mm.instance_count = 90
	var rng := RandomNumberGenerator.new()
	rng.seed = room_org.x * 131 + room_org.y
	for i in mm.instance_count:
		var off := Vector3.ZERO
		for tries in 8:
			off = Vector3(rng.randf_range(-sz.x * 0.48, sz.x * 0.48), rng.randf_range(-0.1, 0.15), rng.randf_range(-sz.z * 0.48, sz.z * 0.48))
			# 高いブロックの上には泡を浮かべない
			if game.level.cell_h(game.level.cell_of(position + off)) < 0.5:
				break
		var r := rng.randf_range(0.25, 0.55)
		foam_base.append([off, r])
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * r), off + Vector3(0, LOW_Y - 2.0, 0)))
	foam = MultiMeshInstance3D.new()
	foam.multimesh = mm
	foam.material_override = FX.mat(Color(0.94, 0.97, 1.0, 0.85), 0.25, 0.0, 0.25)
	foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(foam)
	foam.visible = false
	# 床の四隅の排水口 (ここから泡がわき出す。予兆で光る)
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			var vp := Vector3(cx * (sz.x * 0.5 - 2.0), 0.02, cz * (sz.z * 0.5 - 2.0))
			var vm := FX.mat(Color(0.5, 0.75, 1.0), 0.4, 0.3, 0.3)
			FX.mesh(self, FX.cyl(0.7, 0.7, 0.03, 16), FX.mat(Color(0.12, 0.13, 0.18), 0.5, 0.7), vp)
			FX.mesh(self, FX.torus(0.55, 0.7), vm, vp + Vector3(0, 0.02, 0), Vector3.ZERO, Vector3(1, 0.2, 1))
			vents.append(vp)
			vent_mats.append(vm)


func _inside(pos: Vector3) -> bool:
	return game.level.in_room(pos, room_org, room_size)


func activate(on: bool) -> void:
	active = on
	state = 0
	t = 5.0 if on else CALM_FIRST
	for m in vent_mats:
		(m as StandardMaterial3D).emission_energy_multiplier = 0.3


func _process(delta: float) -> void:
	var p = game.player
	var inside := _inside(p.global_position)
	slow_msg_cd = maxf(0.0, slow_msg_cd - delta)
	if linked and not active:
		level_y = move_toward(level_y, LOW_Y, delta * 1.5)
		_update_visual(delta)
		return
	if not inside:
		if was_inside:
			# 部屋を出たら水は引いて、最初から
			state = 0
			t = CALM_FIRST
		was_inside = false
		level_y = move_toward(level_y, LOW_Y, delta * 1.0)
		_update_visual(delta)
		return
	if not was_inside:
		was_inside = true
		if state == 0:
			t = CALM_FIRST
	t -= delta
	match state:
		0:
			if t <= 0.0:
				state = 1
				t = WARN
				game.sfx.play_at("geyser", global_position, -6.0)
				game.message("ゴボゴボ… 床のすき間から泡がわき出してきた! 泡だまりの水位が上がる… 高いブロックに乗れ!", 3.0)
		1:
			for m in vent_mats:
				(m as StandardMaterial3D).emission_energy_multiplier = 0.5 + 3.0 * absf(sin(t * 8.0))
			if randf() < delta * 6.0:
				var vp: Vector3 = vents[randi() % vents.size()]
				FX.pop(game.level, global_position + vp + Vector3(randf_range(-0.4, 0.4), 0.3, randf_range(-0.4, 0.4)), Color(0.9, 0.95, 1.0), 0.25)
			if t <= 0.0:
				state = 2
				t = RISE
				caught = false
				game.sfx.play_at("foam", global_position, 2.0)
		2:
			level_y = lerpf(HIGH_Y, LOW_Y, clampf(t / RISE, 0.0, 1.0))
			if t <= 0.0:
				state = 3
				t = HIGH
		3:
			level_y = HIGH_Y + sin(Time.get_ticks_msec() * 0.003) * 0.05
			if t <= 0.0:
				state = 4
				t = FALL
		4:
			level_y = lerpf(LOW_Y, HIGH_Y, clampf(t / FALL, 0.0, 1.0))
			if t <= 0.0:
				state = 0
				t = CALM
				level_y = LOW_Y
				for m in vent_mats:
					(m as StandardMaterial3D).emission_energy_multiplier = 0.3
	_update_visual(delta)
	if linked:
		# 追跡の間: 泡に浸かっていると足を取られてのろのろに (追いつかれやすくなる)
		if (state == 2 or state == 3) and not p.captured and not p.frozen:
			var gy: float = game.level.floor_h(p.global_position)
			if gy < 0.5 and p.global_position.y < level_y - 0.15:
				p.status["heavy"] = maxf(float(p.status.get("heavy", 0.0)), 0.5)
				if slow_msg_cd <= 0.0:
					slow_msg_cd = 6.0
					game.message("あふれた泡に足を取られる…! 高いブロックの上へ!", 2.0)
		return
	# 泡に飲み込まれる (床にいて、足元が泡の下)
	if (state == 2 or state == 3) and not caught and not p.captured and not p.frozen and p.invuln <= 0.0:
		var feet: float = p.global_position.y
		var ground: float = game.level.floor_h(p.global_position)
		if ground < 0.5 and feet < level_y - 0.15:
			caught = true
			p.capture(12.0, "あふれた泡に飲み込まれた! 泡だまりの中でシャボン玉に閉じ込められる…")
			game.sfx.play_at("bigpop", p.global_position, -3.0)


func _update_visual(_delta: float) -> void:
	var vis := level_y > LOW_Y + 0.02
	surface.visible = vis
	foam.visible = vis
	surface.position.y = level_y
	var k := clampf((level_y - LOW_Y) / (HIGH_Y - LOW_Y), 0.0, 1.0)
	surf_mat.albedo_color.a = 0.15 + 0.5 * k
	if not vis:
		return
	var tt := Time.get_ticks_msec() * 0.001
	var mm := foam.multimesh
	for i in foam_base.size():
		var off: Vector3 = foam_base[i][0]
		var r: float = foam_base[i][1] * (0.5 + 0.5 * k)
		var bob := sin(tt * 1.7 + i) * 0.06
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * r), off + Vector3(0, level_y + bob, 0)))
