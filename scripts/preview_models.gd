extends RefCounted
# 部屋づくりの詳細パネルに出す 3D の見た目。記号 (RoomBook.PALETTE) 1 つごとに、小さな模型を作る。
#  罠・敵・置き物は、本物のスクリプトを preview_game.gd の代用品の game で動かさずに置く (姿だけ作る)。
#  地形は、このファイルで簡単に作る。キャラクター (記号 0) は人形。

const FX = preload("res://scripts/fx.gd")
const PreviewGame = preload("res://scripts/preview_game.gd")
const PlayerScript = preload("res://scripts/player.gd")

const CELL := 4.0

# 記号 -> [スクリプト, 追加の設定]。地形などここで作るものは載せない
const SCRIPTS := {
	"E": ["pickup", {"kind": "portal"}], "k": ["pickup", {"kind": "key"}], "h": ["pickup", {"kind": "potion"}],
	"c": ["pickup", {"kind": "checkpoint"}], "l": ["pickup", {"kind": "remedy"}], "e": ["pickup", {"kind": "ember"}],
	"T": ["chest", {"mimic": false}], "M": ["chest", {"mimic": true}],
	"^": ["geyser", {"kind": "capture"}], "v": ["geyser", {"kind": "capture", "ceiling": true}],
	"N": ["dragon", {}], "n": ["turret", {"kinds": ["bind"], "mode": "track"}], "r": ["tornado", {}],
	"Q": ["bubble_wall", {"hard": false, "radius": 1.85, "kind": "capture", "touch": true}],
	"U": ["bubble_wall", {"hard": true, "radius": 1.85, "kind": "capture", "touch": true}],
	"P": ["plate", {"mode": 0}], "x": ["plate", {"mode": 2}],
	"t": ["trapdoor", {"mode": 0}], "z": ["trapdoor", {"mode": 1}], "y": ["trapdoor", {"mode": 2}],
	"9": ["spawner", {"cfg": {"enemy": "s", "every": 6, "max": 2, "break": true}}],
	"G": ["golem", {}], "X": ["midboss", {}], "H": ["giant_slime", {}], "}": ["octo_boss", {}], "F": ["plant_boss", {}], "Y": ["jelly_queen", {}],
	"I": ["big_bubble", {}], "Z": ["bat", {}],
	"o": ["platform", {"mode": 0}], "q": ["platform", {"mode": 1}], "u": ["platform", {"mode": 2, "axis": Vector3.RIGHT}],
	"a": ["bounce_pad", {}], "&": ["flower", {}], "@": ["cocoon", {}], "{": ["converge_trap", {}],
	"C": ["dropper", {}], "W": ["hoop", {"along_z": false}], "O": ["patrol", {"axis": Vector3.RIGHT, "kind": "capture"}],
	"s": ["slime", {"kind": "bind"}], "m": ["mage", {}], "K": ["crab", {}], "J": ["jelly", {}], "L": ["fairy", {}],
	"w": ["sheep", {}], "d": ["mid_slime", {}], "R": ["fountain", {}], ",": ["hollow", {"cell": Vector2i(0, 0), "along_x": true}],
}
const TALL := ["v", "C", "I"]       # 背が高い (天井から下がる) もの: 床まで見えるように写す
const DECOR := {"5": "cluster", "6": "big", "7": "lamp", "8": "bed", "i": "egg", "j": "bars", "g": "tentacle"}
const DIRS := {">": Vector3.RIGHT, "<": Vector3.LEFT, "A": Vector3.FORWARD, "V": Vector3.BACK,
	"1": Vector3.FORWARD, "2": Vector3.RIGHT, "3": Vector3.BACK, "4": Vector3.LEFT}

static var _scripts: Dictionary = {}


static func _script(name: String) -> Script:
	if not _scripts.has(name):
		_scripts[name] = load("res://scripts/%s.gd" % name)
	return _scripts[name]


# 記号 ch の模型を parent の下に作る (戻り値は模型の根)。skin は人形 (記号 0) が着るモデルのパス
static func build(parent: Node3D, ch: String, game: Node, skin: String = "") -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	var floor_mat: Material = game.level.floor_mat
	var tile_h := 0.3
	# 床 (どれにも共通。地形は自分で床を作る)
	match ch:
		".", "#", "~", "f", ":", "p", "b", "z", "y", "t", ",":
			pass
		">", "<", "A", "V", "1", "2", "3", "4":
			var d: Vector3 = DIRS[ch]
			FX.mesh(root, FX.box(Vector3(CELL, 3.2, CELL)), game.level.wall_mat, Vector3(0, 1.6 - tile_h, 0)).set_meta("base", true)
			FX.mesh(root, FX.box(Vector3(CELL, tile_h, CELL)), floor_mat, d * CELL + Vector3(0, -tile_h * 0.5, 0)).set_meta("base", true)
		_:
			var fl := FX.mesh(root, FX.box(Vector3(CELL, tile_h, CELL)), floor_mat, Vector3(0, -tile_h * 0.5, 0))
			if not TALL.has(ch):
				fl.set_meta("base", true)
			else:
				# 天井にとりつくものは、天井も見せる
				FX.mesh(root, FX.box(Vector3(CELL, 0.3, CELL)), game.level.wall_mat, Vector3(0, game.level.ceil_h() + 0.15, 0)).set_meta("base", true)
	match ch:
		".":
			FX.mesh(root, FX.box(Vector3(CELL, tile_h, CELL)), floor_mat, Vector3(0, -tile_h * 0.5, 0))
		"#":
			FX.mesh(root, FX.box(Vector3(CELL, 3.4, CELL)), game.level.wall_mat, Vector3(0, 1.4, 0))
		"~":
			_floor_tile(root, game)
			var film := ShaderMaterial.new()
			film.shader = load("res://shaders/film.gdshader")
			film.set_shader_parameter("alpha", 0.5)
			film.set_shader_parameter("brightness", 0.7)
			film.set_shader_parameter("scale", 0.5)
			var pm := PlaneMesh.new()
			pm.size = Vector2(CELL, CELL)
			FX.mesh(root, pm, film, Vector3(0, 0.02, 0))
		"f":
			_floor_tile(root, game)
			var rng := RandomNumberGenerator.new()
			rng.seed = 11
			var foam := FX.mat(Color(0.92, 0.96, 1.0, 0.78), 0.25, 0.0, 0.25)
			for i in 30:
				var r := rng.randf_range(0.22, 0.6)
				FX.mesh(root, FX.sphere(1.0, 12), foam, Vector3(rng.randf_range(-1.9, 1.9), rng.randf_range(-0.1, 0.2), rng.randf_range(-1.9, 1.9)), Vector3.ZERO, Vector3.ONE * r)
		":":
			_floor_tile(root, game)
			var rng := RandomNumberGenerator.new()
			rng.seed = 13
			var kinds: Array = FX.KINDS.keys()
			for i in 26:
				var r := rng.randf_range(0.25, 0.6)
				var b := FX.bubble(r, FX.kind_color(kinds[rng.randi() % kinds.size()]), 0.5, 0.05)
				b.position = Vector3(rng.randf_range(-1.8, 1.8), rng.randf_range(0.1, 0.9), rng.randf_range(-1.8, 1.8))
				root.add_child(b)
		"p":
			_pit(root, game)
		"b":
			var bridge := FX.mat(Color(0.62, 0.5, 0.36), 0.7)
			FX.mesh(root, FX.box(Vector3(1.8, 0.8, CELL)), bridge, Vector3(0, -0.4, 0))
			var trim := FX.mat(Color(1.0, 0.85, 0.5), 0.4, 0.6, 0.3)
			for sd in [-1.0, 1.0]:
				FX.mesh(root, FX.box(Vector3(0.06, 0.06, CELL)), trim, Vector3(sd * 0.88, 0.02, 0))
			_pit_floor(root)
		"0":
			var doll: Node3D = PlayerScript.new()
			root.add_child(doll)
			doll.setup_as_doll()
			doll.lantern.visible = false
			doll.shield_bubble.visible = false
			if skin != "":
				doll.apply_skin(skin)
			doll.preview_pose("idle", 0.0, 1.0, false)
			doll.cap_bubble.visible = false
			root.set_meta("doll", doll)
		"S":
			var m := FX.mat(Color(0.95, 0.78, 0.3), 0.3, 0.0, 1.8)
			FX.mesh(root, FX.torus(0.9, 1.1), m, Vector3(0, 0.05, 0), Vector3.ZERO, Vector3(1, 0.25, 1))
			FX.mesh(root, FX.cyl(0.0, 0.5, 0.9, 12), m, Vector3(0, 0.6, 0), Vector3(PI, 0, 0))
			var stand := FX.bubble(1.0, Color(1.0, 0.92, 0.7), 0.25, 0.04)
			stand.position.y = 0.95
			stand.scale = Vector3(0.7, 1.0, 0.7)
			root.add_child(stand)
		"D":
			var fm := ShaderMaterial.new()
			fm.shader = load("res://shaders/film.gdshader")
			fm.set_shader_parameter("alpha", 0.8)
			fm.set_shader_parameter("brightness", 1.25)
			fm.set_shader_parameter("scale", 1.1)
			fm.set_shader_parameter("speed", 0.6)
			var wh := 3.4
			FX.mesh(root, FX.box(Vector3(CELL, wh, 0.12)), fm, Vector3(0, wh * 0.5, 0))
			var gold := FX.mat(Color(1.0, 0.8, 0.35), 0.3, 0.8, 0.4)
			FX.mesh(root, FX.box(Vector3(0.3, wh, 0.5)), gold, Vector3(-CELL * 0.5 + 0.15, wh * 0.5, 0))
			FX.mesh(root, FX.box(Vector3(0.3, wh, 0.5)), gold, Vector3(CELL * 0.5 - 0.15, wh * 0.5, 0))
			FX.mesh(root, FX.box(Vector3(CELL, 0.3, 0.5)), gold, Vector3(0, wh - 0.15, 0))
			FX.mesh(root, FX.sphere(0.28, 12), FX.mat(Color(1.0, 0.95, 0.6), 0.2, 0.3, 2.5), Vector3(0, 1.7, 0), Vector3.ZERO, Vector3(1, 1.3, 0.5))
		">", "<", "A", "V":
			var d: Vector3 = DIRS[ch]
			_add(root, "cannon", game, d * (CELL * 0.5) + Vector3(0, 0.85, 0), {"dir": d, "kinds": ["bind"], "interval": 2.3, "pattern": "single", "gated": false})
		"1", "2", "3", "4":
			var d: Vector3 = DIRS[ch]
			_after(root, ch, _add(root, "fan", game, d * (CELL * 0.5) + Vector3(0, 1.2, 0), {"dir": d}))
		"5", "6", "7", "8", "i", "j", "g":
			_add(root, "decor", game, Vector3.ZERO, {"kind": DECOR[ch]})
		_:
			if SCRIPTS.has(ch):
				var info: Array = SCRIPTS[ch]
				var props: Dictionary = (info[1] as Dictionary).duplicate()
				_after(root, ch, _add(root, info[0], game, Vector3.ZERO, props))
	return root


# 床 (地形の見本の下に敷く)
static func _floor_tile(root: Node3D, game: Node) -> void:
	FX.mesh(root, FX.box(Vector3(CELL, 0.3, CELL)), game.level.floor_mat, Vector3(0, -0.15, 0)).set_meta("base", true)


static func _pit_floor(root: Node3D) -> void:
	# 穴 (泡だまり)
	var pool := FX.mat(Color(0.75, 0.82, 0.95), 0.4, 0.0, 0.35)
	FX.mesh(root, FX.box(Vector3(CELL, 0.5, CELL)), pool, Vector3(0, -1.45, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	var foam := FX.mat(Color(0.92, 0.96, 1.0, 0.78), 0.25, 0.0, 0.25)
	for i in 9:
		var r := rng.randf_range(0.35, 0.85)
		FX.mesh(root, FX.sphere(1.0, 12), foam, Vector3(rng.randf_range(-1.8, 1.8), -1.2 + rng.randf_range(-0.2, 0.3), rng.randf_range(-1.8, 1.8)), Vector3.ZERO, Vector3.ONE * r)
	var kinds: Array = FX.KINDS.keys()
	for i in 3:
		var b := FX.bubble(rng.randf_range(0.25, 0.55), FX.kind_color(kinds[rng.randi() % kinds.size()]), 0.55, 0.06)
		b.position = Vector3(rng.randf_range(-1.6, 1.6), -0.7 + rng.randf_range(0.0, 0.5), rng.randf_range(-1.6, 1.6))
		root.add_child(b)


static func _pit(root: Node3D, game: Node) -> void:
	# まわりを床で囲んだ穴。奥に泡だまり
	var floor_mat: Material = game.level.floor_mat
	FX.mesh(root, FX.box(Vector3(CELL, 0.3, 1.0)), floor_mat, Vector3(0, -0.15, -1.5))
	FX.mesh(root, FX.box(Vector3(CELL, 0.3, 1.0)), floor_mat, Vector3(0, -0.15, 1.5))
	FX.mesh(root, FX.box(Vector3(1.0, 0.3, 2.0)), floor_mat, Vector3(-1.5, -0.15, 0))
	FX.mesh(root, FX.box(Vector3(1.0, 0.3, 2.0)), floor_mat, Vector3(1.5, -0.15, 0))
	_pit_floor(root)


# 作るあとの手直し (見た目だけ。当たり判定や動きは使わない)
static func _after(root: Node3D, ch: String, n: Node3D) -> void:
	match ch:
		"1", "2", "3", "4":
			# 風の筋は動かさないと中途半端なので隠す
			for a in n.get("arrows"):
				(a as Node3D).visible = false
		"r":
			# 泡の竜巻: 動かさないので、泡をらせんに並べる
			var balls: Array = n.get("balls")
			var seeds: Array = n.get("seeds")
			for i in balls.size():
				var h: float = seeds[i]["h"]
				var a := h * 11.0
				var rad := 0.25 + h * 1.25
				(balls[i] as Node3D).position = Vector3(cos(a) * rad, 0.2 + h * 4.2, sin(a) * rad)


static func _add(root: Node3D, script_name: String, game: Node, pos: Vector3, props: Dictionary) -> Node3D:
	var n: Node3D = _script(script_name).new()
	n.set("game", game)
	for k in props:
		n.set(k, props[k])
	n.position = pos
	root.add_child(n)
	# 動かさない (姿だけ。_ready と、そこで作ったふくらむ動き (tween) だけが走る)
	n.set_process(false)
	n.set_physics_process(false)
	_leave_groups(n)
	return n


# 本物のゲームの数え方 (グループ) に混ざらないように、模型はどのグループからも抜ける
static func _leave_groups(node: Node) -> void:
	var stack: Array = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		for g in n.get_groups():
			if not String(g).begins_with("_"):
				n.remove_from_group(g)


# 模型の大きさ (mesh の外枠) を返す。カメラの位置を決めるのに使う
static func bounds(node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	var stack: Array = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D and (n as MeshInstance3D).is_visible_in_tree() and (n as MeshInstance3D).mesh != null and not n.has_meta("base"):
			var mi := n as MeshInstance3D
			var a: AABB = mi.global_transform * mi.get_aabb()
			if a.size.length() > 40.0:
				continue
			if first:
				box = a
				first = false
			else:
				box = box.merge(a)
	if first:
		return AABB(Vector3(-2, 0, -2), Vector3(4, 2, 4))
	return box


# 壁にとりつくもの (大砲・送風機) は、その向きの正面から写す。戻り値は [正面のカメラの向き, ゆれの幅]。ほかは空
static func view_swing(ch: String) -> Array:
	if DIRS.has(ch):
		var d: Vector3 = DIRS[ch]
		return [atan2(d.x, d.z), 0.8]
	return []
