extends Node3D
# 分岐路: 道が二手に分かれていて、どちらの先も泡の膜でふさがれている (最後はまた合流する)。
#  分かれ道の先にあるボタンを踏むと、その道の膜がはじけて通れるようになる。
#  ただし、ボタンを踏むと「宝箱」か「罠」のどちらかが出る。どちらの道が当たりかは踏んでみるまでわからない。
#  片方の道を開けると、もう片方の膜は金の縞の固い膜に変わって、もうボタンを押しても開かない。
#  ボタンは膜の両側にあるので、どちらから来ても必ずどちらかを踏まないと先へ進めない。

const FX = preload("res://scripts/fx.gd")
const ChestScript = preload("res://scripts/chest.gd")
const CocoonScript = preload("res://scripts/cocoon.gd")
const CELL := 4.0
const TRAPS := ["swarm", "rain", "cocoon", "slimes"]

var game
var room_org := Vector2i.ZERO
var repeatable := false     # true: 部屋を出ると元に戻る (ギャラリー)
var gates: Array = []       # [{cell, buttons: [cell...], outcome, trap, open, locked, body, btn_nodes, mats}]
var resolved := false


func setup(gate_cells: Array, button_cells: Array, rng: RandomNumberGenerator) -> void:
	var outcomes := ["treasure", "trap"]
	if rng.randf() < 0.5:
		outcomes.reverse()
	for gi in gate_cells.size():
		var gc: Vector2i = gate_cells[gi]
		var btns: Array = []
		for bc in button_cells:
			if absi(bc.x - gc.x) + absi(bc.y - gc.y) == 1:
				btns.append(bc)
		var trap_kind: String = TRAPS[rng.randi() % TRAPS.size()]
		gates.append({"cell": gc, "buttons": btns, "outcome": outcomes[gi % 2], "trap": trap_kind, "open": false, "locked": false,
			"body": null, "btn_nodes": [], "mats": []})


func _ready() -> void:
	for g in gates:
		g["body"] = _make_gate(g)
		for bc in g["buttons"]:
			g["btn_nodes"].append(_make_button(bc))


func _make_gate(g: Dictionary) -> Node3D:
	var lv = game.level
	var c: Vector2i = g["cell"]
	var root := StaticBody3D.new()
	root.position = lv.center(c)
	lv.add_child(root)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(CELL, 5.0, 0.8)
	cs.shape = sh
	cs.position.y = 2.5
	var horizontal: bool = lv.solid_cell(c + Vector2i(-1, 0)) and lv.solid_cell(c + Vector2i(1, 0))
	if not horizontal:
		cs.rotation.y = PI * 0.5
	root.add_child(cs)
	var vis := Node3D.new()
	root.add_child(vis)
	if not horizontal:
		vis.rotation.y = PI * 0.5
	var m := FX.bubble_mat(Color(0.6, 0.95, 1.0), 0.4, 0.03)
	m.set_shader_parameter("alpha_base", 0.3)
	FX.mesh(vis, FX.box(Vector3(CELL, 5.0, 0.12)), m, Vector3(0, 2.5, 0))
	FX.mesh(vis, FX.box(Vector3(CELL, 5.0, 0.12)), m, Vector3(0, 2.5, 0), Vector3(0, PI, 0))
	g["mats"] = [m]
	# 枠に、ボタンと同じ色のランプ
	var lamp := FX.mat(Color(0.5, 0.9, 1.0), 0.3, 0.6, 1.2)
	FX.mesh(vis, FX.box(Vector3(CELL, 0.25, 0.4)), lamp, Vector3(0, 4.85, 0))
	g["mats"].append(lamp)
	return root


func _make_button(c: Vector2i) -> Node3D:
	var lv = game.level
	var n := Node3D.new()
	n.position = lv.center(c)
	lv.add_child(n)
	FX.mesh(n, FX.cyl(0.8, 0.95, 0.18, 20), FX.mat(Color(0.35, 0.35, 0.45), 0.6, 0.4), Vector3(0, 0.09, 0))
	var cap := FX.mesh(n, FX.cyl(0.55, 0.6, 0.16, 20), FX.mat(Color(0.5, 0.9, 1.0), 0.3, 0.2, 1.6), Vector3(0, 0.25, 0))
	cap.name = "Cap"
	var q := FX.bubble(0.28, Color(0.6, 0.95, 1.0), 0.35, 0.05)
	q.position = Vector3(0, 1.1, 0)
	q.name = "Hint"
	n.add_child(q)
	return n


func _process(_delta: float) -> void:
	var p = game.player
	if repeatable and resolved and not game.level.in_room(p.global_position, room_org):
		_reset()
	if p.frozen or p.captured:
		return
	var pp: Vector3 = p.global_position
	for g in gates:
		if g["open"] or g["locked"]:
			continue
		for bn in g["btn_nodes"]:
			var b: Node3D = bn
			var hint: Node3D = b.get_node("Hint")
			hint.position.y = 1.1 + sin(Time.get_ticks_msec() * 0.003 + b.position.x) * 0.12
			if Vector2(pp.x - b.position.x, pp.z - b.position.z).length() < 1.0 and pp.y < 0.6:
				_press(g, b)
				return


func _dim_buttons(g: Dictionary, col: Color) -> void:
	for bn in g["btn_nodes"]:
		var b: Node3D = bn
		var cap: MeshInstance3D = b.get_node("Cap")
		cap.position.y = 0.12
		var cm := cap.material_override as StandardMaterial3D
		cm.albedo_color = col
		cm.emission = col
		cm.emission_energy_multiplier = 0.1
		b.get_node("Hint").visible = false


func _press(g: Dictionary, btn: Node3D) -> void:
	g["open"] = true
	resolved = true
	game.sfx.play("click")
	_dim_buttons(g, Color(0.5, 0.9, 1.0))
	var body: Node3D = g["body"]
	if is_instance_valid(body):
		FX.pop(game.level, body.global_position + Vector3(0, 2.2, 0), Color(0.6, 0.95, 1.0), 2.0)
		body.queue_free()
	g["body"] = null
	game.sfx.play("bigpop", -3.0)
	# もう片方の道は閉ざされる (固い金の縞の膜になり、ボタンも消灯)
	for o in gates:
		if o == g or o["open"]:
			continue
		o["locked"] = true
		_dim_buttons(o, Color(0.35, 0.3, 0.35))
		var mats: Array = o["mats"]
		if mats.size() > 0:
			FX.set_hard(mats[0])
			(mats[0] as ShaderMaterial).set_shader_parameter("alpha_base", 0.4)
		if mats.size() > 1:
			(mats[1] as StandardMaterial3D).albedo_color = Color(1.0, 0.8, 0.35)
			(mats[1] as StandardMaterial3D).emission = Color(1.0, 0.8, 0.35)
		var ob: Node3D = o["body"]
		if is_instance_valid(ob):
			FX.pop(game.level, ob.global_position + Vector3(0, 2.2, 0), Color(1.0, 0.85, 0.4), 1.2)
	if g["outcome"] == "treasure":
		game.sfx.play("pickup")
		game.message("カチッ! 膜がはじけて道が開いた… ボタンの横に宝箱が現れた! (当たり)\nもう片方の道の膜は、固く閉ざされてしまった。", 4.0)
		_spawn_chest(btn)
	else:
		game.sfx.play("debuff")
		_trap(g["trap"], btn)


# ギャラリー: 部屋を出ると最初の状態に戻る (当たり・はずれも入れ替わる)
func _reset() -> void:
	resolved = false
	var swap := randf() < 0.5
	for gi in gates.size():
		var g: Dictionary = gates[gi]
		for bn in g["btn_nodes"]:
			if is_instance_valid(bn):
				bn.queue_free()
		if is_instance_valid(g["body"]):
			g["body"].queue_free()
		g["open"] = false
		g["locked"] = false
		g["btn_nodes"] = []
		if swap:
			g["outcome"] = "trap" if g["outcome"] == "treasure" else "treasure"
		g["trap"] = TRAPS[randi() % TRAPS.size()]
		g["body"] = _make_gate(g)
		for bc in g["buttons"]:
			g["btn_nodes"].append(_make_button(bc))


func _spawn_chest(btn: Node3D) -> void:
	var lv = game.level
	var pos := btn.position
	# 通路の壁ぎわに置く
	for d in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var dv: Vector3 = d
		if lv.solid_at(pos + dv * 3.0):
			pos += dv * 1.2
			break
	var chest: Node3D = ChestScript.new()
	chest.set("game", game)
	chest.set("mimic", false)
	chest.position = pos
	lv.add_child(chest)
	FX.pop(lv, pos + Vector3(0, 1.0, 0), Color(1.0, 0.9, 0.5), 0.8)


func _trap(kind: String, btn: Node3D) -> void:
	var lv = game.level
	var p = game.player
	var pp: Vector3 = p.global_position
	var kinds: Array = game.bubble_kinds("trap", lv.def.get("debuffs", ["bind"]))
	var tail := "\n" + tr("もう片方の道の膜は、固く閉ざされてしまった。")
	match kind:
		"swarm":
			game.message(tr("カチッ! 膜がはじけた… と同時に、壁のすき間から追いかけてくる泡があふれ出した! (はずれ)") + tail, 4.0)
			for i in 6:
				var a := TAU * i / 6.0
				var sp := pp + Vector3(cos(a) * 3.5, 1.2, sin(a) * 3.5)
				if lv.solid_at(sp):
					sp = pp + Vector3(cos(a) * 1.5, 1.2, sin(a) * 1.5)
				var to := (pp + Vector3(0, 1.0, 0) - sp).normalized()
				lv.shoot(kinds[randi() % kinds.size()], sp, to * 3.6 + Vector3(0, 0.8, 0), 0.38, 6.0, 1.6, 12.0)
		"rain":
			game.message(tr("カチッ! 膜がはじけた… 頭上にシャボン玉の影が! 走れ! (はずれ)") + tail, 4.0)
			lv.spawn_rain(Vector3(pp.x, 0, pp.z), 1.1, 16.0)
			for i in 3:
				var a := randf() * TAU
				var rp := pp + Vector3(cos(a), 0, sin(a)) * randf_range(2.5, 4.5)
				rp.y = 0.0
				if lv.is_ground_cell(lv.cell_of(rp)):
					lv.spawn_rain(rp, 1.4 + 0.3 * i, 16.0)
		"cocoon":
			game.message(tr("カチッ! 膜がはじけた… と思ったら、足元から別の泡の膜がせり上がってきた! (はずれ)") + tail, 4.0)
			var c: Node3D = CocoonScript.new()
			c.set("game", game)
			c.set("instant", true)
			c.set("one_time", true)
			c.position = Vector3(pp.x, lv.floor_h(pp), pp.z)
			lv.add_child(c)
		"slimes":
			game.message(tr("カチッ! 膜がはじけた… ボタンの下から泡スライムがわらわら出てきた! (はずれ)") + tail, 4.0)
			for i in 3:
				var a := TAU * i / 3.0 + randf()
				var sp := btn.position + Vector3(cos(a), 0, sin(a)) * 1.8
				if not lv.is_ground_cell(lv.cell_of(sp)) or lv.solid_at(sp, 0.4):
					sp = btn.position
				var sk: Array = lv.def.get("slime_kinds", ["bind"])
				lv.spawn_slime(sp, sk[randi() % sk.size()])
