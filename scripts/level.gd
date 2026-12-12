extends Node3D
# 1層ぶんのダンジョンを組み立てる (固定マップ または ランダム生成)

const FX = preload("res://scripts/fx.gd")
const STONE = preload("res://shaders/stone.gdshader")
const FILM = preload("res://shaders/film.gdshader")
const BUBBLE_SHADER = preload("res://shaders/bubble.gdshader")
const GenScript = preload("res://scripts/dungeon_gen.gd")
const ShotScript = preload("res://scripts/bubble_shot.gd")
const SealGateScript = preload("res://scripts/seal_gate.gd")
const TowerScript = preload("res://scripts/tower.gd")
const SqueezeWayScript = preload("res://scripts/squeeze_way.gd")
const CrusherScript = preload("res://scripts/crusher.gd")
const ConvergeScript = preload("res://scripts/converge_trap.gd")
const SlimeRingScript = preload("res://scripts/slime_ring.gd")
const GeyserScript = preload("res://scripts/geyser.gd")
const PlateScript = preload("res://scripts/plate.gd")
const CannonScript = preload("res://scripts/cannon.gd")
const DropperScript = preload("res://scripts/dropper.gd")
const PatrolScript = preload("res://scripts/patrol.gd")
const HoopScript = preload("res://scripts/hoop.gd")
const ChestScript = preload("res://scripts/chest.gd")
const PickupScript = preload("res://scripts/pickup.gd")
const SlimeScript = preload("res://scripts/slime.gd")
const MageScript = preload("res://scripts/mage.gd")
const BossScript = preload("res://scripts/boss.gd")
const TrapdoorScript = preload("res://scripts/trapdoor.gd")
const PlatformScript = preload("res://scripts/platform.gd")
const RollerScript = preload("res://scripts/roller.gd")
const ChaserScript = preload("res://scripts/chaser.gd")
const CrabScript = preload("res://scripts/crab.gd")
const JellyScript = preload("res://scripts/jelly.gd")
const MidbossScript = preload("res://scripts/midboss.gd")
const QueenScript = preload("res://scripts/jelly_queen.gd")
const GolemScript = preload("res://scripts/golem.gd")
const FanScript = preload("res://scripts/fan.gd")
const BatScript = preload("res://scripts/bat.gd")
const DragonScript = preload("res://scripts/dragon.gd")
const TurretScript = preload("res://scripts/turret.gd")
const TornadoScript = preload("res://scripts/tornado.gd")
const WallScript = preload("res://scripts/bubble_wall.gd")
const FlowerScript = preload("res://scripts/flower.gd")
const CocoonScript = preload("res://scripts/cocoon.gd")
const BouncePadScript = preload("res://scripts/bounce_pad.gd")
const FloodScript = preload("res://scripts/flood.gd")
const TrailScript = preload("res://scripts/trail_arena.gd")
const ForkScript = preload("res://scripts/fork.gd")
const LingerScript = preload("res://scripts/lingering.gd")
const GalleryScript = preload("res://scripts/gallery.gd")
const FairyScript = preload("res://scripts/fairy.gd")
const SheepScript = preload("res://scripts/sheep.gd")
const GalleryButtonScript = preload("res://scripts/gallery_button.gd")
const GiantSlimeScript = preload("res://scripts/giant_slime.gd")
const BigBubbleScript = preload("res://scripts/big_bubble.gd")
const HollowScript = preload("res://scripts/hollow.gd")
const LoopScript = preload("res://scripts/bubble_loop.gd")
const MidSlimeScript = preload("res://scripts/mid_slime.gd")
const OctoBossScript = preload("res://scripts/octo_boss.gd")
const PlantBossScript = preload("res://scripts/plant_boss.gd")
const FountainScript = preload("res://scripts/fountain.gd")
const DecorScript = preload("res://scripts/decor.gd")
const SpawnerScript = preload("res://scripts/spawner.gd")
const RoomCharScript = preload("res://scripts/room_char.gd")
const WEB_CHARS := 3        # ブラウザ版で出すキャラクターの数 (モデルは 1 体ずつ読み込むので少なめ)
const DECOR_CH := {"5": "cluster", "6": "big", "7": "lamp", "8": "bed", "i": "egg", "j": "bars", "g": "tentacle"}

# 中泡スライム入りの罠泡の数 (オプション 0 なし / 1 ふつう / 2 多い): [少ないとき, 多いとき]
const MIMIC_COUNT := [[0, 0], [1, 2], [4, 5]]

const CELL := 4.0
const WALL_H := 5.0
const WALL_TOP := 12.0
const WALL_BOTTOM := -6.0
const PIT_Y := -3.6
const PIT_FLOOR := -4.4
const WALL_CH := "#<>AV1234"
const RAW_PIT := "poqutzbXyYa"

var game
var def: Dictionary = {}
var gen_data: Dictionary = {}
var rows: Array = []
var w := 0
var h := 0
var start_pos := Vector3.ZERO
var start_yaw := 0.0
var exit_cell := Vector2i(-1, -1)
var doors: Dictionary = {}
var explored: Dictionary = {}
var boss = null
var spawned: Dictionary = {}
var door_hint_cd := 0.0
var floor_no := 0
var rng := RandomNumberGenerator.new()

var hmap: Dictionary = {}       # Vector2i -> Vector3(中心の高さ, dh/dx, dh/dz)
var ceil_map: Dictionary = {}   # Vector2i -> 天井の高さ
var cannon_over: Dictionary = {}
var bridges: Dictionary = {}    # Vector2i -> 橋が z 方向か
var tiles: Dictionary = {}      # Vector2i -> 落とし穴 / 崩れる床
var hollows: Dictionary = {}    # Vector2i -> 床のくぼみ (hollow.gd)
var bath_nodes: Array = []      # 泡風呂の泡 (ゆらゆら揺らす)
var bath_t := 0.0
var wind_safe: Array = []       # 風よけの泡の位置 (送風機の風を受けない)
var enemy_room: Array = []      # ギャラリーの敵の部屋 [org, size] (ボタンで呼んだ敵が出てくる所)
var tower = null                # 泡の大塔 (tower.gd)。足場の高さは floor_h がここに聞く
var drunk_potions: Array = []   # この層で飲んだ薬の場所 (敗北して戻されたら、また置く)
var taken_remedies: Array = []  # この層で拾った香水の場所 (同じく、また置く。手持ちは敗北前の数に戻る)
var floor_mat: ShaderMaterial
var floor_mat_alt: ShaderMaterial
var floor_mat_dark: ShaderMaterial
var wall_mat: ShaderMaterial


func cell_of(pos: Vector3) -> Vector2i:
	return Vector2i(int(floor(pos.x / CELL)), int(floor(pos.z / CELL)))


func center(c: Vector2i, y: float = 0.0) -> Vector3:
	return Vector3((c.x + 0.5) * CELL, y, (c.y + 0.5) * CELL)


func ch(c: Vector2i) -> String:
	if c.x < 0 or c.y < 0 or c.x >= w or c.y >= h:
		return "#"
	return rows[c.y][c.x]


func solid_cell(c: Vector2i) -> bool:
	var s := ch(c)
	return s == "#" or s == "D"


# 敵が歩けないマス (壁・扉・穴・橋・落とし穴)
func blocked_cell(c: Vector2i) -> bool:
	var s := ch(c)
	if s == "t":
		return not is_ground_cell(c)
	return s == "#" or s == "D" or s == "p" or s == "b"


func is_ground_cell(c: Vector2i) -> bool:
	var s := ch(c)
	if hollows.has(c) and is_instance_valid(hollows[c]):
		return not hollows[c].is_open()
	if s == "." or s == "~" or s == "f" or s == "D" or s == ":":
		return true
	if s == "t" and tiles.has(c) and is_instance_valid(tiles[c]):
		return tiles[c].is_safe()
	if s == "y" and def.get("tile_ground", false) and tiles.has(c) and is_instance_valid(tiles[c]):
		return tiles[c].is_safe()   # シャボンオクトパスの浮島: 崩れていない石の床は、ふつうの床
	return false


func solid_at(pos: Vector3, r: float = 0.0) -> bool:
	if r <= 0.0:
		return solid_cell(cell_of(pos))
	for o in [Vector3(r, 0, 0), Vector3(-r, 0, 0), Vector3(0, 0, r), Vector3(0, 0, -r)]:
		if solid_cell(cell_of(pos + o)):
			return true
	return false


func blocked_at(pos: Vector3, r: float) -> bool:
	if blocked_cell(cell_of(pos)):
		return true
	for o in [Vector3(r, 0, 0), Vector3(-r, 0, 0), Vector3(0, 0, r), Vector3(0, 0, -r)]:
		if blocked_cell(cell_of(pos + o)):
			return true
	return false


# 飛んでいる敵の移動: 壁にだけぶつかる (穴の上も行ける)
func fly(pos: Vector3, motion: Vector3, r: float) -> Vector3:
	var p := pos
	var nx := p + Vector3(motion.x, 0, 0)
	if not solid_at(nx, r):
		p = nx
	var nz := p + Vector3(0, 0, motion.z)
	if not solid_at(nz, r):
		p = nz
	p.y += motion.y
	return p


# スポナーから敵を 1 体出す。air: 穴の上のスポナー (浮いて動ける敵だけ)
func spawn_foe(ch: String, pos: Vector3, air: bool = false) -> Node3D:
	var foe: Node3D = null
	match ch:
		"s":
			foe = _add(SlimeScript, pos, {"kind": _pick(_bubble_kinds("slime", def.get("slime_kinds", [])), "bind")})
		"d":
			foe = _add(MidSlimeScript, pos)
			foe.start_rise()
		"m":
			foe = _add(MageScript, pos)
		"K":
			foe = _add(CrabScript, pos)
		"J":
			foe = _add(JellyScript, pos)
		"Z":
			foe = _add(BatScript, pos, {"air": air})
		"L":
			foe = _add(FairyScript, pos, {"air": air})
		"w":
			foe = _add(SheepScript, pos)
		"r":
			foe = _add(TornadoScript, pos)
	if foe != null:
		foe.add_to_group("summoned")
	return foe


# 迷宮の中の文字 (案内板など): 説明の文を出さない設定のときは、空にしておく
func dungeon_text(l: Label3D, text: String) -> void:
	l.add_to_group("dungeon_text")
	l.set_meta("t", text)
	l.text = "" if game != null and game.quiet() else text


# 説明の文を出すかどうかを、途中で切り替えた
func refresh_texts() -> void:
	for n in get_tree().get_nodes_in_group("dungeon_text"):
		if is_ancestor_of(n):
			(n as Label3D).text = "" if game.quiet() else String(n.get_meta("t"))
	for g in spawned.get("sg", []):
		if is_instance_valid(g):
			g._update_board()


# 壁に沿って滑る簡易移動 (敵用。穴には落ちない)
func slide(pos: Vector3, motion: Vector3, r: float) -> Vector3:
	var p := pos
	var nx := p + Vector3(motion.x, 0, 0)
	if not blocked_at(nx, r):
		p = nx
	var nz := p + Vector3(0, 0, motion.z)
	if not blocked_at(nz, r):
		p = nz
	p.y += motion.y
	return p


func cell_h(c: Vector2i) -> float:
	if hmap.has(c):
		return (hmap[c] as Vector3).x
	return 0.0


# その地点の床の高さ (穴なら泡だまりの表面)
func floor_h(pos: Vector3) -> float:
	if tower != null and not solid_at(pos):
		return tower.floor_at(pos)
	var c := cell_of(pos)
	if hollows.has(c) and is_instance_valid(hollows[c]):
		return hollows[c].floor_y(pos)
	var s := ch(c)
	if s == "p":
		return PIT_Y
	if s == "y" and def.get("tile_ground", false) and tiles.has(c) and is_instance_valid(tiles[c]) and tiles[c].is_open():
		return PIT_Y
	if s == "t":
		if tiles.has(c) and is_instance_valid(tiles[c]) and tiles[c].is_open():
			return PIT_Y
		return 0.0
	if s == "b":
		var cc := center(c)
		var lat: float = absf(pos.x - cc.x) if bridges.get(c, true) else absf(pos.z - cc.z)
		return 0.0 if lat < 0.9 else PIT_Y
	if hmap.has(c):
		var v: Vector3 = hmap[c]
		var cc := center(c)
		return v.x + v.y * (pos.x - cc.x) + v.z * (pos.z - cc.z)
	return 0.0


func ceil_h(c: Vector2i) -> float:
	return float(ceil_map.get(c, WALL_H))


func floor_type_at(pos: Vector3) -> String:
	# ばらまかれた泡沼 (しばらくで消える) は、床の泡沼と同じ
	for f in get_tree().get_nodes_in_group("foam_pool"):
		if f.covers(pos):
			return "f"
	var c := cell_of(pos)
	var s := ch(c)
	if s == "~" or s == "f" or s == ":":
		return s
	if s == "t" and tiles.has(c) and is_instance_valid(tiles[c]) and tiles[c].soap:
		return "~"
	return "."


func los(a: Vector3, b: Vector3) -> bool:
	var d := b - a
	var dist := Vector2(d.x, d.z).length()
	var steps := int(dist / 0.6) + 1
	for i in range(1, steps):
		var p := a + d * (float(i) / steps)
		if solid_cell(cell_of(p)):
			return false
	return true


func random_free_near(pos: Vector3, rad: int, need_los: bool, min_pdist: float = 0.0) -> Vector3:
	var c0 := cell_of(pos)
	var opts: Array[Vector3] = []
	var pp: Vector3 = game.player.global_position
	for dz in range(-rad, rad + 1):
		for dx in range(-rad, rad + 1):
			var c := c0 + Vector2i(dx, dz)
			if c == c0 or ch(c) != "." or hmap.has(c):
				continue
			var wp := center(c)
			if need_los and not los(pos + Vector3(0, 1, 0), wp + Vector3(0, 1, 0)):
				continue
			if min_pdist > 0.0 and wp.distance_to(pp) < min_pdist:
				continue
			opts.append(wp)
	if opts.is_empty():
		return pos
	return opts[randi() % opts.size()]


# 一番近い安全な床 (落ちたときの戻り先)
func safe_point_near(pos: Vector3) -> Vector3:
	var c0 := cell_of(pos)
	if is_ground_cell(c0):
		return Vector3(pos.x, floor_h(pos), pos.z)
	var best := start_pos
	var best_d := 1e9
	for r in range(1, 8):
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r:
					continue
				var c := c0 + Vector2i(dx, dz)
				if not is_ground_cell(c):
					continue
				var wp := center(c, cell_h(c))
				var d := wp.distance_to(pos)
				if d < best_d:
					best_d = d
					best = wp
		if best_d < 1e8:
			break
	return best


func on_player_fall(p) -> void:
	var tgt := safe_point_near(p.last_safe)
	var from: Vector3 = p.global_position
	var up := Vector3(from.x, maxf(tgt.y, 0.0) + 2.2, from.z)
	var path: Array = [up, Vector3(tgt.x, maxf(tgt.y, 0.0) + 2.2, tgt.z), tgt + Vector3(0, 0.9, 0)]
	FX.pop(self, Vector3(from.x, PIT_Y + 0.3, from.z), Color(0.9, 0.95, 1.0), 1.6)
	game.sfx.play("bigpop", -2.0)
	p.capture(10.0, "落ちた先は泡だまり! シャボン玉に包まれて運び戻される…", {"carry": path, "speed": 7.0, "after": 7.0, "force": true})


func reveal(pc: Vector2i) -> void:
	var a := center(pc, 1.0)
	for dz in range(-3, 4):
		for dx in range(-3, 4):
			var c := pc + Vector2i(dx, dz)
			if explored.has(c) or ch(c) == "#":
				continue
			if c.x < 0 or c.y < 0 or c.x >= w or c.y >= h:
				continue
			if absi(dx) + absi(dz) <= 1 or los(a, center(c, 1.0)):
				explored[c] = true


# ---- 生成ヘルパー ----

func shoot(kind: String, pos: Vector3, vel: Vector3, radius: float = 0.45, life: float = 6.0, homing: float = 0.0, power: float = 14.0, extra: Dictionary = {}) -> Node3D:
	var s: Node3D = ShotScript.new()
	s.game = game
	s.kind = _allow(game.fresh_kind(kind) if game != null else kind)
	s.vel = vel
	s.radius = radius
	s.life = life
	s.homing = homing
	s.power = power
	for k in extra:
		s.set(k, extra[k])
	s.position = pos
	add_child(s)
	return s


func spawn_pickup(kind: String, pos: Vector3) -> Node3D:
	return _add(PickupScript, pos, {"kind": kind})


func spawn_slime(pos: Vector3, kind: String = "bind") -> Node3D:
	if game != null and game.custom_kinds("slime"):
		kind = _pick(_bubble_kinds("slime", [kind]), kind)
	kind = _allow(kind)
	var s := _add(SlimeScript, pos, {"kind": kind})
	s.add_to_group("summoned")
	return s


func spawn_crab(pos: Vector3, small: bool = true) -> Node3D:
	var s := _add(CrabScript, pos, {"small": small})
	s.add_to_group("summoned")
	return s


func spawn_rain(pos: Vector3, delay: float, power: float = 20.0, hard: bool = false) -> Node3D:
	var d := _add(DropperScript, pos, {"one_shot": true, "delay": delay, "power": power, "hard": hard})
	d.add_to_group("summoned")
	return d


func _add(script: Script, pos: Vector3, props: Dictionary = {}) -> Node3D:
	var n: Node3D = script.new()
	n.set("game", game)
	for k in props:
		n.set(k, props[k])
	n.position = pos
	add_child(n)
	return n


func _track_first(key: String) -> Node3D:
	var list: Array = spawned.get(key, [])
	return list[0] if not list.is_empty() else null


func _track(key: String, n: Node) -> void:
	if not spawned.has(key):
		spawned[key] = []
	spawned[key].append(n)


# 出禁の泡は、出る泡に置きかえる
func _allow(kind: String) -> String:
	return game.sub_kind(kind) if game != null else kind


# オプションの出現率を反映した泡の一覧
func _bubble_kinds(target: String, base: Array) -> Array:
	return game.bubble_kinds(target, base) if game != null else base


func _pick(list: Array, fallback: String) -> String:
	if list.is_empty():
		return fallback
	return list[rng.randi() % list.size()]


# ---- 構築 ----

func build(d: Dictionary, index: int, seed_value: int) -> void:
	def = d
	floor_no = index
	rng.seed = seed_value
	start_yaw = d.get("start_yaw", 0.0)
	if d.has("gen"):
		gen_data = GenScript.generate(game.gen_cfg(d["gen"]) if game != null else d["gen"], seed_value)
	elif d.get("gallery", false):
		gen_data = GalleryScript.build()
	else:
		gen_data = {"map": _fixed_map(d)}
	hmap = gen_data.get("heights", {})
	ceil_map = gen_data.get("ceil", {})
	if d.has("ceil"):
		var m: Array = gen_data["map"]
		for z in m.size():
			for x in String(m[z]).length():
				ceil_map[Vector2i(x, z)] = float(d["ceil"])
	cannon_over = gen_data.get("cannon_kinds", {})
	enemy_room = gen_data.get("enemy_room", [])
	var map: Array = gen_data["map"]
	h = map.size()
	w = 0
	for line in map:
		w = maxi(w, String(line).length())
	rows.clear()
	for line in map:
		var s := String(line)
		var row: Array = []
		for x in w:
			row.append(s[x] if x < s.length() else "#")
		rows.append(row)

	_build_geometry()

	for z in h:
		for x in w:
			_spawn(rows[z][x], Vector2i(x, z))
	# 部屋づくりの、穴の上に浮かべるもの (地形は穴のまま)
	for c in def.get("air", {}):
		_spawn(String(def["air"][c]), c, true)
	# 地形だけを残す
	for z in h:
		for x in w:
			var s: String = rows[z][x]
			if WALL_CH.contains(s):
				rows[z][x] = "#"
			elif "poqua".contains(s):
				rows[z][x] = "p"
			elif "tzXyY".contains(s):
				rows[z][x] = "t"
			elif s != "~" and s != "f" and s != "D" and s != "b" and s != ":":
				rows[z][x] = "."
	for sp in gen_data.get("set_pieces", []):
		_spawn_set_piece(sp)
	if def.get("tower", false):
		_add(TowerScript, Vector3.ZERO)
	_place_mimics()
	_track("ring", _add(SlimeRingScript, Vector3.ZERO))
	_build_lights()
	# 部屋づくりの部屋は、行けない場所があってもよい
	if not def.get("custom_room", false):
		validate()


# 固定マップ: "%" は穴か床をランダムに (島がつながるように)
func _fixed_map(d: Dictionary) -> Array:
	var src: Array = d["map"]
	for attempt in 40:
		var out: Array = []
		for line in src:
			var s := String(line)
			var t := ""
			for i in s.length():
				var c := s[i]
				if c == "%":
					c = "p" if rng.randf() < 0.5 else "z"
				t += c
			out.append(t)
		if _island_ok(out):
			return out
	return src.map(func(l: String) -> String: return l.replace("%", "z"))


func _island_ok(m: Array) -> bool:
	var start := Vector2i(-1, -1)
	var need := 0
	for z in m.size():
		for x in String(m[z]).length():
			var s := String(m[z])[x]
			if s == "S":
				start = Vector2i(x, z)
			if s == "z" or s == "X":
				need += 1
	if start.x < 0:
		return true
	var seen := {start: true}
	var q: Array[Vector2i] = [start]
	var qi := 0
	var got := 0
	while qi < q.size():
		var c: Vector2i = q[qi]
		qi += 1
		for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + dv
			if n.y < 0 or n.y >= m.size() or n.x < 0 or n.x >= String(m[n.y]).length() or seen.has(n):
				continue
			var s := String(m[n.y])[n.x]
			if s == "#" or s == "p":
				continue
			seen[n] = true
			if s == "z" or s == "X":
				got += 1
			q.append(n)
	return got == need


func _stone_mat(a: Color, b: Color, tile: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = STONE
	m.set_shader_parameter("base_color", Vector3(a.r, a.g, a.b))
	m.set_shader_parameter("accent_color", Vector3(b.r, b.g, b.b))
	m.set_shader_parameter("tile", tile)
	return m


func _raw_kind(c: Vector2i) -> int:
	# 0 壁, 1 床, 2 穴の仲間
	if c.x < 0 or c.y < 0 or c.x >= w or c.y >= h:
		return 0
	var s: String = rows[c.y][c.x]
	if WALL_CH.contains(s):
		return 0
	if RAW_PIT.contains(s):
		return 2
	return 1


func _build_geometry() -> void:
	var wall_col: Color = def["wall"]
	var wall_col2: Color = def["wall2"]
	var floor_col: Color = def["floor"]
	var floor_col2: Color = def["floor2"]
	floor_mat = _stone_mat(floor_col, floor_col2, 2.0)
	floor_mat_alt = _stone_mat(floor_col.lerp(Color(1.0, 0.72, 0.85), 0.24), floor_col2.lerp(Color(1.0, 0.72, 0.85), 0.24), 2.0)
	floor_mat_dark = _stone_mat(floor_col.darkened(0.16), floor_col2.darkened(0.16), 2.0)
	wall_mat = _stone_mat(wall_col, wall_col2, 2.0)
	var body := StaticBody3D.new()
	add_child(body)

	# 床タイル (平らな所はまとめて当たり判定)
	var tile_xf: Array[Transform3D] = []
	for z in h:
		var run_start := -1
		var run_h := 0.0
		for x in w + 1:
			var c := Vector2i(x, z)
			var flat := false
			var hh := 0.0
			if x < w and _raw_kind(c) == 1 and rows[z][x] != ",":
				var v: Vector3 = hmap.get(c, Vector3.ZERO)
				if absf(v.y) + absf(v.z) < 0.0001:
					flat = true
					hh = v.x
					tile_xf.append(Transform3D(Basis(), center(c, hh - 2.5)))
				else:
					_ramp(body, c, v)
			if run_start >= 0 and (not flat or absf(hh - run_h) > 0.001):
				var n := x - run_start
				var cs := CollisionShape3D.new()
				var bs := BoxShape3D.new()
				bs.size = Vector3(n * CELL, 1.0, CELL)
				cs.shape = bs
				cs.position = Vector3((run_start + n * 0.5) * CELL, run_h - 0.5, (z + 0.5) * CELL)
				body.add_child(cs)
				run_start = -1
			if flat and run_start < 0:
				run_start = x
				run_h = hh
	_multi(BoxMesh.new(), Vector3(CELL, 5.0, CELL), tile_xf, floor_mat)

	# 穴の底 (泡だまり) で受け止める床
	var size := Vector3(w * CELL, 0, h * CELL)
	var fs := BoxShape3D.new()
	fs.size = Vector3(size.x, 1.0, size.z)
	var fc := CollisionShape3D.new()
	fc.shape = fs
	fc.position = Vector3(size.x * 0.5, PIT_FLOOR - 0.5, size.z * 0.5)
	body.add_child(fc)

	# 壁
	var wall_xf: Array[Transform3D] = []
	var wshape := BoxShape3D.new()
	wshape.size = Vector3(CELL, WALL_TOP - WALL_BOTTOM, CELL)
	var wy := (WALL_TOP + WALL_BOTTOM) * 0.5
	for z in h:
		for x in w:
			if _raw_kind(Vector2i(x, z)) != 0:
				continue
			var exposed := false
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					var k := _raw_kind(Vector2i(x + dx, z + dz))
					if k != 0 and x + dx >= 0 and z + dz >= 0 and x + dx < w and z + dz < h:
						exposed = true
			if not exposed:
				continue
			var p := center(Vector2i(x, z), wy)
			wall_xf.append(Transform3D(Basis(), p))
			var cs := CollisionShape3D.new()
			cs.shape = wshape
			cs.position = p
			body.add_child(cs)
	_multi(BoxMesh.new(), Vector3(CELL, WALL_TOP - WALL_BOTTOM, CELL), wall_xf, wall_mat)

	# 天井 (部屋ごとに高さが違うことがある) と段差の壁
	var ceil_mat := _stone_mat(wall_col.darkened(0.45), wall_col2.darkened(0.45), 4.0)
	var ceil_xf: Array[Transform3D] = []
	for z in h:
		var run_start := -1
		var run_h := 0.0
		for x in w + 1:
			var c := Vector2i(x, z)
			var open := x < w and _raw_kind(c) != 0
			var ch_ := ceil_h(c) if open else 0.0
			if open:
				ceil_xf.append(Transform3D(Basis(), center(c, ch_ + 0.5)))
				for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var n: Vector2i = c + dv
					if _raw_kind(n) != 0 and ceil_h(n) > ch_ + 0.05:
						var dh := ceil_h(n) - ch_
						var bp := center(c, ch_ + dh * 0.5) + Vector3(dv.x, 0, dv.y) * (CELL * 0.5)
						var bsz := Vector3(0.3, dh, CELL) if dv.x != 0 else Vector3(CELL, dh, 0.3)
						FX.mesh(self, FX.box(bsz), wall_mat, bp)
						# 当たり判定も置く (ないと、高い所から跳ぶと壁を抜けて天井の上に乗れてしまう)
						var scs := CollisionShape3D.new()
						var sbs := BoxShape3D.new()
						sbs.size = bsz
						scs.shape = sbs
						scs.position = bp
						body.add_child(scs)
			if run_start >= 0 and (not open or absf(ch_ - run_h) > 0.001):
				var n := x - run_start
				var cs := CollisionShape3D.new()
				var bs := BoxShape3D.new()
				bs.size = Vector3(n * CELL, 1.0, CELL)
				cs.shape = bs
				cs.position = Vector3((run_start + n * 0.5) * CELL, run_h + 0.5, (z + 0.5) * CELL)
				body.add_child(cs)
				run_start = -1
			if open and run_start < 0:
				run_start = x
				run_h = ch_
	_multi(BoxMesh.new(), Vector3(CELL, 1.0, CELL), ceil_xf, ceil_mat)

	# 石けん床・泡沼・泡だまり・橋
	var soap_mat := ShaderMaterial.new()
	soap_mat.shader = FILM
	soap_mat.set_shader_parameter("alpha", 0.36)
	soap_mat.set_shader_parameter("brightness", 0.5)
	soap_mat.set_shader_parameter("scale", 0.5)
	var soap_mesh := PlaneMesh.new()
	soap_mesh.size = Vector2(CELL, CELL)
	var foam_xf: Array[Transform3D] = []
	var pool_xf: Array[Transform3D] = []
	var col_xf: Array[Transform3D] = []
	var col_c: Array[Color] = []
	var drng := RandomNumberGenerator.new()
	drng.seed = 777 + floor_no
	var kinds: Array = FX.KINDS.keys()
	var bridge_mat := _stone_mat(floor_col.lightened(0.08), floor_col2, 1.0)
	for z in h:
		for x in w:
			var s: String = rows[z][x]
			var c := Vector2i(x, z)
			var cp := center(c)
			if s == "~":
				FX.mesh(self, soap_mesh, soap_mat, cp + Vector3(0, 0.02, 0))
			elif s == "f":
				for i in 30:
					var r := drng.randf_range(0.22, 0.6)
					var off := Vector3(drng.randf_range(-1.9, 1.9), drng.randf_range(-0.1, 0.2), drng.randf_range(-1.9, 1.9))
					foam_xf.append(Transform3D(Basis().scaled(Vector3.ONE * r), cp + off))
			if RAW_PIT.contains(s):
				pool_xf.append(Transform3D(Basis(), cp + Vector3(0, PIT_Y - 0.25, 0)))
				for i in 9:
					var r := drng.randf_range(0.35, 0.85)
					var off := Vector3(drng.randf_range(-1.8, 1.8), drng.randf_range(-0.2, 0.3), drng.randf_range(-1.8, 1.8))
					foam_xf.append(Transform3D(Basis().scaled(Vector3.ONE * r), cp + off + Vector3(0, PIT_Y, 0)))
				for i in 3:
					var r := drng.randf_range(0.25, 0.55)
					var off := Vector3(drng.randf_range(-1.6, 1.6), drng.randf_range(0.2, 0.9), drng.randf_range(-1.6, 1.6))
					col_xf.append(Transform3D(Basis().scaled(Vector3.ONE * r), cp + off + Vector3(0, PIT_Y, 0)))
					col_c.append(FX.kind_color(kinds[drng.randi() % kinds.size()]))
			if s == "b":
				# 南北どちらかが穴でも壁でもなければ、橋は南北向き
				var nz := String(rows[z - 1][x]) if z > 0 else "#"
				var sz := String(rows[z + 1][x]) if z + 1 < h else "#"
				var along_z := not ("#poqu" + WALL_CH).contains(nz) or not ("#poqu" + WALL_CH).contains(sz)
				bridges[c] = along_z
				var bsz := Vector3(1.8, 0.8, CELL + 0.02) if along_z else Vector3(CELL + 0.02, 0.8, 1.8)
				FX.mesh(self, FX.box(bsz), bridge_mat, cp + Vector3(0, -0.4, 0))
				var cs := CollisionShape3D.new()
				var bs := BoxShape3D.new()
				bs.size = bsz
				cs.shape = bs
				cs.position = cp + Vector3(0, -0.4, 0)
				body.add_child(cs)
				# 橋の縁の飾り
				var trim := FX.mat(Color(1.0, 0.85, 0.5), 0.4, 0.6, 0.3)
				for sd in [-1.0, 1.0]:
					var side: float = sd
					var off := Vector3(side * 0.88, 0.02, 0) if along_z else Vector3(0, 0.02, side * 0.88)
					var tsz := Vector3(0.06, 0.06, CELL) if along_z else Vector3(CELL, 0.06, 0.06)
					FX.mesh(self, FX.box(tsz), trim, cp + off)
	var foam_mat := FX.mat(Color(0.92, 0.96, 1.0, 0.78), 0.25, 0.0, 0.25)
	_multi(FX.sphere(1.0, 12), Vector3.ONE, foam_xf, foam_mat)
	_build_bath()
	_multi(BoxMesh.new(), Vector3(CELL, 0.5, CELL), pool_xf, FX.mat(Color(0.75, 0.82, 0.95), 0.4, 0.0, 0.35))
	if not col_xf.is_empty():
		var cm := FX.bubble_mat(Color.WHITE, 0.55, 0.06)
		var mmi := _multi(FX.unit_sphere(), Vector3.ONE, col_xf, cm, col_c)
		mmi.name = "PoolBubbles"
	if def.get("sea", false):
		_build_sea()


# 深い泡の海 (ゴーレムのゲームオーバーの部屋): 穴 (p) を、泡だまりの底から床の高さまで、色とりどりの泡でぎっしり満たす (沈んでいく姿が見える)
func _build_sea() -> void:
	var srng := RandomNumberGenerator.new()
	srng.seed = 9091
	var kinds: Array = FX.KINDS.keys()
	var xfs: Array[Transform3D] = []
	var cols: Array[Color] = []
	var top: Array[Transform3D] = []
	for z in h:
		for x in w:
			if rows[z][x] != "p":
				continue
			var cp := center(Vector2i(x, z))
			for i in 30:
				var r := srng.randf_range(0.4, 0.78)
				var off := Vector3(srng.randf_range(-1.95, 1.95), srng.randf_range(PIT_Y + 0.2, -0.1), srng.randf_range(-1.95, 1.95))
				xfs.append(Transform3D(Basis().scaled(Vector3.ONE * r), cp + off))
				cols.append(FX.kind_color(kinds[srng.randi() % kinds.size()]))
			for i in 12:
				var r2 := srng.randf_range(0.4, 0.7)
				top.append(Transform3D(Basis().scaled(Vector3.ONE * r2), cp + Vector3(srng.randf_range(-1.9, 1.9), srng.randf_range(-0.35, 0.05), srng.randf_range(-1.9, 1.9))))
	if xfs.is_empty():
		return
	var sea := _multi(FX.unit_sphere(), Vector3.ONE, xfs, FX.bubble_mat(Color.WHITE, 0.3, 0.06), cols)
	sea.name = "BubbleSea"
	_multi(FX.sphere(1.0, 12), Vector3.ONE, top, FX.mat(Color(0.92, 0.96, 1.0, 0.35), 0.25, 0.0, 0.25))


# 泡風呂 (マップ記号 ":"): 腰まで色とりどりの泡がたまった床
func _build_bath() -> void:
	var base_xf: Array[Transform3D] = []
	var bub_xf: Array[Transform3D] = []
	var bub_col: Array[Color] = []
	var brng := RandomNumberGenerator.new()
	brng.seed = 4242 + floor_no
	var tints := [Color(1.0, 0.6, 0.85), Color(0.6, 0.85, 1.0), Color(0.68, 1.0, 0.78), Color(1.0, 0.92, 0.6), Color(0.78, 0.66, 1.0), Color.WHITE]
	for z in h:
		for x in w:
			if rows[z][x] != ":":
				continue
			var cp := center(Vector2i(x, z))
			# 床が見えないように、平たい泡を格子状に敷きつめる
			for i in 49:
				var r := brng.randf_range(0.3, 0.5)
				var off := Vector3(-1.72 + (i % 7) * 0.573 + brng.randf_range(-0.2, 0.2), brng.randf_range(0.02, 0.14),
					-1.72 + (i / 7) * 0.573 + brng.randf_range(-0.2, 0.2))
				base_xf.append(Transform3D(Basis().scaled(Vector3(r, r * 0.55, r)), cp + off))
			for i in 34:
				var r := brng.randf_range(0.1, 0.34)
				var off := Vector3(brng.randf_range(-1.85, 1.85), brng.randf_range(0.18, 0.78), brng.randf_range(-1.85, 1.85))
				bub_xf.append(Transform3D(Basis().scaled(Vector3.ONE * r), cp + off))
				bub_col.append(tints[brng.randi() % tints.size()])
	if bub_xf.is_empty():
		return
	_multi(FX.sphere(1.0, 10), Vector3.ONE, base_xf, FX.mat(Color(1.0, 0.93, 0.98, 0.5), 0.2, 0.0, 0.2))
	var before := get_child_count()
	_multi(FX.sphere(1.0, 14), Vector3.ONE, bub_xf, FX.bubble_mat(Color.WHITE, 0.62, 0.05), bub_col)
	for i in range(before, get_child_count()):
		bath_nodes.append(get_child(i))


func _multi(mesh: Mesh, msize: Vector3, xfs: Array, mat: Material, colors: Array = []) -> MultiMeshInstance3D:
	if mesh is BoxMesh:
		(mesh as BoxMesh).size = msize
	# ブラウザ版 (Compatibility 描画) は 1 つの物体に当たる光の数に上限があるので、
	# 層全体を 1 つにすると遠くの灯りが効かず暗くなる。16m 四方ごとに分ける
	if RenderingServer.get_current_rendering_method() == "gl_compatibility" and xfs.size() > 1:
		var groups := {}
		for i in xfs.size():
			var o: Vector3 = (xfs[i] as Transform3D).origin
			var key := Vector2i(floori(o.x / (CELL * 4.0)), floori(o.z / (CELL * 4.0)))
			if not groups.has(key):
				groups[key] = [[], []]
			groups[key][0].append(xfs[i])
			if not colors.is_empty():
				groups[key][1].append(colors[i])
		if groups.size() > 1:
			var first: MultiMeshInstance3D = null
			for key in groups:
				var part := _multi_one(mesh, groups[key][0], mat, groups[key][1])
				if first == null:
					first = part
			return first
	return _multi_one(mesh, xfs, mat, colors)


func _multi_one(mesh: Mesh, xfs: Array, mat: Material, colors: Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		if not colors.is_empty():
			mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi


# 坂のマス: 傾いた板
func _ramp(body: StaticBody3D, c: Vector2i, v: Vector3) -> void:
	var thick := 2.0
	var basis := Basis()
	var bsize := Vector3(CELL, thick, CELL)
	if absf(v.z) > absf(v.y):
		var k := sqrt(1.0 + v.z * v.z)
		basis = Basis(Vector3.RIGHT, -atan(v.z))
		bsize = Vector3(CELL, thick, CELL * k + 0.05)
	else:
		var k := sqrt(1.0 + v.y * v.y)
		basis = Basis(Vector3.BACK, atan(v.y))
		bsize = Vector3(CELL * k + 0.05, thick, CELL)
	var top := center(c, v.x)
	var pos := top - basis.y.normalized() * (thick * 0.5)
	var mi := FX.mesh(self, FX.box(bsize), floor_mat, pos)
	mi.basis = basis
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = bsize
	cs.shape = bs
	cs.transform = Transform3D(basis, pos)
	body.add_child(cs)


func _build_lights() -> void:
	var lcol: Color = def["light"]
	var placed: Array[Vector3] = []
	var orb := FX.sphere(0.26, 12)
	var orb_mat := FX.mat(lcol.lerp(Color.WHITE, 0.3), 0.3, 0.0, 3.0)
	var chain := FX.cyl(0.02, 0.02, 0.6, 6)
	var chain_mat := FX.mat(Color(0.2, 0.2, 0.25), 0.6, 0.6)
	var kinds: Array = FX.KINDS.keys()
	var spacing: float = def.get("light_spacing", 10.0)
	for z in h:
		for x in w:
			if rows[z][x] == "#":
				continue
			var c := Vector2i(x, z)
			var p := center(c, ceil_h(c) - 0.9)
			var ok := true
			for q in placed:
				if Vector2(q.x - p.x, q.z - p.z).length() < spacing:
					ok = false
					break
			if not ok:
				continue
			placed.append(p)
			var l := OmniLight3D.new()
			l.add_to_group("scene_light")
			l.light_color = lcol
			l.light_energy = 2.3
			l.omni_range = 13.0
			l.omni_attenuation = 1.1
			l.shadow_enabled = false
			l.position = p + Vector3(0, -0.5, 0)
			add_child(l)
			FX.mesh(self, orb, orb_mat, p)
			FX.mesh(self, chain, chain_mat, p + Vector3(0, 0.55, 0))
			# ランタンの周りに色つきの飾りの泡
			var deco := FX.bubble(0.42, lcol, 0.35, 0.05)
			deco.position = p
			add_child(deco)
			var kc := FX.kind_color(kinds[rng.randi() % kinds.size()])
			var deco2 := FX.bubble(0.16, kc, 0.6, 0.06)
			deco2.position = p + Vector3(0.55, -0.25, 0.2)
			add_child(deco2)


# over: 穴の上に浮かべる
func _spawn(s: String, c: Vector2i, over: bool = false) -> void:
	var pos := center(c, cell_h(c))
	match s:
		"S":
			start_pos = pos
		"E":
			exit_cell = c
			_track("E", _add(PickupScript, pos, {"kind": "portal"}))
		"|":
			# 部屋づくりのゲート: 乗ると、ほかの部屋へ進む
			var gcfg: Dictionary = def.get("gates", {}).get(c, {"to": ""})
			_track("|", _add(PickupScript, pos, {"kind": "gate", "gate_cfg": gcfg}))
			if game != null:
				_make_sign(pos + Vector3(0, 3.0, 0), game.gate_label(gcfg), 0.62)
		"D":
			_make_door(c)
		"k":
			_track("k", _add(PickupScript, pos, {"kind": "key"}))
		"h":
			_track("h", _add(PickupScript, pos, {"kind": "potion"}))
		"c":
			_track("c", _add(PickupScript, pos, {"kind": "checkpoint"}))
		"l":
			_track("l", _add(PickupScript, pos, {"kind": "remedy"}))
		"T":
			_track("T", _add(ChestScript, pos, {"mimic": false}))
		"M":
			_track("M", _add(ChestScript, pos, {"mimic": true}))
		"^":
			_track("^", _add(GeyserScript, pos, {"kind": _allow(_pick(def.get("geyser_kinds", []), "capture"))}))
		"v":
			_track("v", _add(GeyserScript, pos, {"kind": _allow(_pick(def.get("geyser_kinds", []), "capture")), "ceiling": true}))
		"e":
			_track("e", _add(PickupScript, pos, {"kind": "ember"}))
		"N":
			boss = _add(DragonScript, pos)
			_track("X", boss)
		"n":
			_track("n", _add(TurretScript, pos, {"kinds": _bubble_kinds("cannon", def.get("turret_kinds", def.get("cannon_kinds", ["bind"]))),
				"mode": _pick(def.get("turret_modes", []), "track"), "gated": def.get("cannons_wait_boss", false)}))
		"r":
			_track("r", _add(TornadoScript, pos))
		"Q", "U":
			# 泡の林の柱: 触れると、その泡の色の効果を受ける (閉じ込め・手錠・状態異常…)
			var wk: Array = def.get("debuffs", ["bind"]).duplicate()
			wk.erase("bounce")
			wk.append_array(["capture", "capture", "bind"])
			wk = _bubble_kinds("trap", wk)
			_track(s, _add(WallScript, pos, {"hard": s == "U", "radius": 1.85, "kind": _pick(wk, "capture"), "touch": true}))
		"P":
			var pm := 0
			if def.get("gallery", false):
				pm = spawned.get("P", []).size() % 2
			elif floor_no > 0:
				pm = rng.randi() % 2
			_track("P", _add(PlateScript, pos, {"mode": pm}))
		"x":
			var off := Vector3(1.0 if rng.randf() < 0.5 else -1.0, 0, 1.0 if rng.randf() < 0.5 else -1.0)
			_track("x", _add(PlateScript, pos + off, {"mode": 2}))
		"t":
			var t := _add(TrapdoorScript, pos, {"cell": c, "mode": 0})
			tiles[c] = t
			_track("t", t)
		"0":
			if not OS.has_feature("web") or spawned.get("0", []).size() < WEB_CHARS:
				var who: Dictionary = def.get("chars", {}).get(c, {"who": "@", "pose": "stand", "dir": 4})
				_track("0", _add(RoomCharScript, pos, {"cfg": who, "air": over}))
		"9":
			var cfg: Dictionary = def.get("spawners", {}).get(c, {"enemy": "s", "every": 6, "max": 2, "break": true})
			_track("9", _add(SpawnerScript, pos, {"cfg": cfg, "air": over}))
		"z", "X", "y", "Y":
			if over and s == "Y":
				# 宙に浮かぶ女王は、足もとの床を作らない
				boss = _add(QueenScript, pos)
				_track("X", boss)
				return
			var t := _add(TrapdoorScript, pos, {"cell": c, "mode": 1 if (s == "z" or s == "X") else 2})
			tiles[c] = t
			if s == "X":
				boss = _add(MidbossScript, pos)
				_track("X", boss)
			elif s == "Y":
				boss = _add(QueenScript, pos)
				_track("X", boss)
		"G":
			boss = _add(GolemScript, pos)
			_track("X", boss)
		"H":
			boss = _add(GiantSlimeScript, pos)
			_track("X", boss)
		"}":
			boss = _add(OctoBossScript, pos)
			_track("X", boss)
		"F":
			boss = _add(PlantBossScript, pos)
			_track("X", boss)
		"I":
			_track("bb", _add(BigBubbleScript, pos))
		"1", "2", "3", "4":
			var dirs := [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]
			var dir: Vector3 = dirs[int(s) - 1]
			_track("F", _add(FanScript, pos + dir * (CELL * 0.5) + Vector3(0, 1.2, 0), {"dir": dir}))
		"Z":
			_track("Z", _add(BatScript, pos, {"air": over}))
		"o", "q":
			_track(s, _add(PlatformScript, pos, {"mode": 0 if s == "o" else 1}))
		"a":
			_track("a", _add(BouncePadScript, center(c)))
		"&":
			_track("&", _add(FlowerScript, pos))
		"@":
			_track("@", _add(CocoonScript, pos))
		"{":
			_track("{", _add(ConvergeScript, pos))
		"u":
			var ax := Vector3.RIGHT if _raw_kind(c + Vector2i(1, 0)) == 2 and _raw_kind(c + Vector2i(-1, 0)) == 2 else Vector3.BACK
			_track("u", _add(PlatformScript, pos, {"mode": 2, "axis": ax}))
		"C":
			_track("C", _add(DropperScript, pos))
		"W":
			var az := WALL_CH.contains(ch(c + Vector2i(-1, 0))) and WALL_CH.contains(ch(c + Vector2i(1, 0)))
			_track("W", _add(HoopScript, pos, {"along_z": az}))
		"O":
			var axis := Vector3.RIGHT
			var run_x := 0
			var run_z := 0
			for dir in [1, -1]:
				var k := 1
				while _raw_kind(c + Vector2i(dir * k, 0)) == 1 and ch(c + Vector2i(dir * k, 0)) != "D" and k < 12:
					k += 1
				run_x += k - 1
				k = 1
				while _raw_kind(c + Vector2i(0, dir * k)) == 1 and ch(c + Vector2i(0, dir * k)) != "D" and k < 12:
					k += 1
				run_z += k - 1
			if run_z > run_x:
				axis = Vector3.BACK
			_track("O", _add(PatrolScript, pos, {"axis": axis, "kind": _allow(_pick(def.get("patrol_kinds", []), "capture"))}))
		">", "<", "A", "V":
			var dir := Vector3.RIGHT
			if s == "<":
				dir = Vector3.LEFT
			elif s == "A":
				dir = Vector3.FORWARD
			elif s == "V":
				dir = Vector3.BACK
			# 細い橋の大砲 (cannon_over) は弾く泡が仕掛けそのものなので、出現率の設定を受けない
			var kinds: Array = (cannon_over[c] as Array).map(_allow) if cannon_over.has(c) else _bubble_kinds("cannon", def.get("cannon_kinds", ["bind"]))
			var props := {"dir": dir, "kinds": kinds, "offset": rng.randf() * 2.0,
				"pattern": _pick(def.get("cannon_patterns", []), "single"),
				"interval": float(def.get("cannon_interval", 2.3)), "gated": def.get("cannons_wait_boss", false)}
			if cannon_over.has(c):
				# 細い橋の大砲: 短い間隔で、左右と列ごとに少しずつずらして撃つ
				props["interval"] = 1.45
				props["offset"] = fposmod(float(c.x + c.y) * 0.53, 1.45)
				props["speed"] = 8.0
				props["pattern"] = "single"
				props["size_mult"] = 0.85
			_track(">", _add(CannonScript, pos + dir * (CELL * 0.5) + Vector3(0, 0.85, 0), props))
		"s":
			_track("s", _add(SlimeScript, pos, {"kind": _pick(_bubble_kinds("slime", def.get("slime_kinds", [])), "bind")}))
		"m":
			_track("m", _add(MageScript, pos))
		"K":
			_track("K", _add(CrabScript, pos))
		"J":
			_track("J", _add(JellyScript, pos))
		"L":
			_track("fy", _add(FairyScript, pos, {"air": over}))
		"w":
			_track("sh", _add(SheepScript, pos))
		"d":
			_track("d", _add(MidSlimeScript, pos))
		"R":
			_track("spring", _add(FountainScript, pos))   # "R" は転がる坂が使っている
		"5", "6", "7", "8", "i", "j", "g":
			_track("decor", _add(DecorScript, pos, {"kind": DECOR_CH[s]}))
		"B":
			boss = _add(BossScript, pos)
			_track("B", boss)
		",":
			# 通路が東西に続いていれば東西向きのくぼみ
			var hn := _add(HollowScript, center(c), {"cell": c,
				"along_x": _raw_kind(c + Vector2i(1, 0)) != 0 and _raw_kind(c + Vector2i(-1, 0)) != 0})
			hollows[c] = hn
			_track(",", hn)


func _spawn_set_piece(sp: Dictionary) -> void:
	match sp["type"]:
		"roller":
			var top: Vector2i = sp["top"]
			var n := _add(RollerScript, center(top, float(sp["top_h"])), {"bottom": center(sp["bottom"]), "room_org": sp["org"], "room_size": sp.get("size", Vector2i(7, 7))})
			_track("R", n)
		"chase":
			var cells := _corridor_path(sp["a"], sp["b"], sp["org"])
			if cells.size() < 3:
				push_warning("chase corridor path not found")
				return
			var n := _add(ChaserScript, center(sp["a"]), {"cells": cells, "out_a": sp["out_a"], "out_b": sp["out_b"], "room_org": sp["org"]})
			_track("H", n)
		"flood":
			_track("L", _add(FloodScript, Vector3.ZERO, {"room_org": sp["org"], "room_size": sp.get("size", Vector2i(7, 7))}))
		"loop":
			var lorg: Vector2i = sp["org"]
			var ln := _add(LoopScript, center(lorg + Vector2i(3, 3)), {"room_org": lorg, "turn": 1.0 if rng.randf() < 0.5 else -1.0})
			_track("lp", ln)
		"trail":
			_track("I", _add(TrailScript, Vector3.ZERO, {"room_org": sp["org"], "open_cells": sp["open"], "repeatable": def.get("gallery", false)}))
		"fork":
			var f: Node3D = ForkScript.new()
			f.set("game", game)
			f.set("repeatable", def.get("gallery", false))
			f.set("room_org", sp["org"])
			f.setup(sp["gates"], sp["buttons"], rng)
			add_child(f)
			_track("Y", f)
		"wind":
			# 風の渡り廊下: 送風機の休みを長めに、途中に風よけの泡
			for fan in spawned.get("F", []):
				if is_instance_valid(fan) and in_room(fan.global_position - fan.dir * 2.5, sp["org"], sp["size"]):
					fan.off_time = 3.6
			for c in sp.get("safe", []):
				_make_wind_safe(c)
		"squeeze", "crusher":
			# 泡壁の細道 / 迫るシャボン玉の部屋
			var sw := _add(SqueezeWayScript if sp["type"] == "squeeze" else CrusherScript, Vector3.ZERO,
				{"room_org": sp["org"], "a_cell": sp["a"], "b_cell": sp["b"]})
			_track("sq" if sp["type"] == "squeeze" else "cr", sw)
		"seal":
			# 封印の間: 出口の魔法陣を虹の膜で封じる
			var gate := _add(SealGateScript, center((sp["org"] as Vector2i) + Vector2i(3, 3)), {"portal": _track_first("E")})
			_track("sg", gate)
		"stand":
			# ギャラリーの見本の泡: 触れるとその効果を受ける。針で割れるが、しばらくするとまた膨らむ
			var sc: Vector2i = sp["cell"]
			var base := center(sc, cell_h(sc))
			FX.mesh(self, FX.cyl(0.35, 0.5, 0.45, 14), FX.mat(Color(0.45, 0.42, 0.55), 0.6, 0.3), base + Vector3(0, 0.22, 0))
			FX.mesh(self, FX.torus(0.3, 0.38), FX.mat(FX.kind_color(sp["kind"]), 0.3, 0.2, 1.2), base + Vector3(0, 0.46, 0), Vector3.ZERO, Vector3(1, 0.3, 1))
			# 見本の泡は自分で触るものなので、出禁の設定を受けない (free_pick)
			var st := _add(WallScript, base + Vector3(0, 0.45, 0), {"radius": 0.8, "kind": sp["kind"], "touch": true, "regrow": 3.0, "free_pick": true})
			_track("i", st)
		"sign":
			_make_sign(sp["pos"], sp["text"], sp.get("size", 1.0))
		"gbutton":
			# ギャラリーの敵の部屋のボタン: 踏むと (E でもう一度) その敵が出てくる
			_track("gb", _add(GalleryButtonScript, center(sp["cell"]), {"code": sp["code"], "label": sp["label"]}))
		"gwarp":
			# ギャラリーの移動の光: 同じ層の別の場所へ (to) / 中ボス・ラスボスの戦いの場へ (arena)
			var wc: Vector2i = sp["cell"]
			var props := {"kind": "warp", "arena": sp.get("arena", ""), "warp_yaw": float(sp.get("yaw", 0.0))}
			if sp.has("to"):
				props["warp_to"] = center(sp["to"], cell_h(sp["to"]))
			var wn := _add(PickupScript, center(wc, cell_h(wc)), props)
			_track("gw", wn)
			_make_sign(center(wc, float(sp.get("label_y", 3.4))), sp["label"], 0.62)


# 風よけの泡: 中にいると送風機の風を受けない (風の渡り廊下の安全地帯)
func _make_wind_safe(c: Vector2i) -> void:
	var p := center(c, cell_h(c))
	wind_safe.append(p)
	var n := Node3D.new()
	n.position = p
	add_child(n)
	var dome := FX.bubble(1.0, Color(0.6, 1.0, 0.75), 0.35, 0.02)
	dome.scale = Vector3(1.75, 1.5, 1.75)
	dome.material_override.set_shader_parameter("alpha_mul", 0.7)
	n.add_child(dome)
	FX.mesh(n, FX.torus(1.6, 1.8), FX.mat(Color(0.6, 1.0, 0.75, 0.7), 0.3, 0.0, 1.5), Vector3(0, 0.03, 0), Vector3.ZERO, Vector3(1, 0.05, 1))
	_make_sign(p + Vector3(0, 2.4, 0), "風よけの泡\n(中は風が来ない)", 0.6)


# 宙に浮かぶ案内板の文字 (ギャラリーなど)
func _make_sign(pos: Vector3, text: String, size: float = 1.0) -> Label3D:
	var l := Label3D.new()
	l.font = FX.ui_font()
	l.text = text
	l.font_size = 64
	l.pixel_size = 0.0045 * size
	l.outline_size = 14
	l.modulate = Color(1.0, 0.97, 0.85)
	l.outline_modulate = Color(0.08, 0.04, 0.16, 0.9)
	l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.width = 900.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.no_depth_test = false
	l.position = pos
	dungeon_text(l, text)
	l.add_to_group("sign3d")
	if game != null and game.photo != null and game.photo.ui_level > 0:
		l.visible = false
	add_child(l)
	return l


func _corridor_path(a: Vector2i, b: Vector2i, org: Vector2i) -> Array:
	var prev := {a: a}
	var q: Array[Vector2i] = [a]
	var qi := 0
	while qi < q.size():
		var c: Vector2i = q[qi]
		qi += 1
		if c == b:
			break
		for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + dv
			if prev.has(n) or solid_cell(n):
				continue
			if n.x < org.x or n.y < org.y or n.x >= org.x + 7 or n.y >= org.y + 7:
				continue
			prev[n] = c
			q.append(n)
	if not prev.has(b):
		return []
	var out: Array = [b]
	var c := b
	while c != a:
		c = prev[c]
		out.push_front(c)
	return out


func in_room(pos: Vector3, org: Vector2i, size := Vector2i(7, 7)) -> bool:
	var c := cell_of(pos)
	return c.x >= org.x and c.y >= org.y and c.x < org.x + size.x and c.y < org.y + size.y


# 坂のマスか (ダッシュできない)
func is_ramp(pos: Vector3) -> bool:
	var c := cell_of(pos)
	if not hmap.has(c):
		return false
	var v: Vector3 = hmap[c]
	return absf(v.y) + absf(v.z) > 0.001


# 粘着泡の残り / 催眠ガス (割れた泡の跡)
func spawn_lingering(kind: String, pos: Vector3) -> void:
	if game != null and game.is_banned(kind):
		return
	if get_tree().get_nodes_in_group("lingering").size() >= LingerScript.MAX_ACTIVE:
		return
	var p := pos
	if kind == "sticky":
		var c := cell_of(pos)
		if solid_cell(c) or ch(c) == "p":
			return
		p.y = floor_h(pos)
		if p.y < -0.5:
			return
	else:
		p.y = maxf(pos.y, floor_h(pos) + 0.8)
	var n := _add(LingerScript, p, {"kind": kind})
	n.add_to_group("summoned")


func spawn_jelly(pos: Vector3) -> Node3D:
	var j := _add(JellyScript, pos)
	j.add_to_group("summoned")
	return j


func spawn_bubble_wall(pos: Vector3, radius: float, hard: bool, life: float, kind: String = "capture", touch: bool = false) -> Node3D:
	var b := _add(WallScript, pos, {"radius": radius, "hard": hard, "life": life, "kind": _allow(kind), "touch": touch})
	b.add_to_group("boss_prop")
	return b


func spawn_bat(pos: Vector3) -> Node3D:
	var b := _add(BatScript, pos)
	b.add_to_group("summoned")
	return b


# 敵を1体出す (記号は levels.gd と同じ。k = 子ガニ)
func spawn_enemy(code: String, pos: Vector3) -> Node3D:
	match code:
		"s":
			return _add(SlimeScript, pos, {"kind": _pick(_bubble_kinds("slime", def.get("slime_kinds", [])), "bind")})
		"m":
			return _add(MageScript, pos)
		"K":
			return _add(CrabScript, pos)
		"k":
			return _add(CrabScript, pos, {"small": true})
		"J":
			return _add(JellyScript, pos)
		"Z":
			return _add(BatScript, pos)
		"r":
			return _add(TornadoScript, pos)
		"L":
			return _add(FairyScript, pos)
		"d":
			return _add(MidSlimeScript, pos)
		"w":
			return _add(SheepScript, pos)
	return null


# ---- 中泡スライム入りの罠泡 ----

# 割れる泡の壁と巡回する大シャボンのいくつかに、中泡スライムをひそませる (ギャラリーは「泡の林」の柱に1つだけ)
func _place_mimics() -> void:
	var walls: Array = spawned.get("Q", []).filter(func(n: Node) -> bool: return is_instance_valid(n) and not n.hard)
	var rolls: Array = spawned.get("O", []).filter(func(n: Node) -> bool: return is_instance_valid(n))
	if def.get("gallery", false):
		if not walls.is_empty():
			var pick: Node3D = walls[0]
			for w2 in walls:
				if (w2 as Node3D).position.z < pick.position.z:
					pick = w2
			pick.hide_slime(true)
			_track("mimic", pick)
			_make_sign(pick.position + Vector3(0, 4.35, 0), "中泡スライム入りの罠泡\nときどき中に目が浮かぶ。針で割ると飛び出す", 0.55)
		return
	var amount: int = clampi(game.opt("mimic") if game != null else 1, 0, MIMIC_COUNT.size() - 1)
	var rg: Array = MIMIC_COUNT[amount]
	if int(rg[1]) <= 0:
		return
	var mr := RandomNumberGenerator.new()
	mr.seed = rng.seed + 7771
	var left := mr.randi_range(int(rg[0]), int(rg[1]))
	# 柱と大シャボンから、かわりばんこに選ぶ (柱のほうがずっと多いので、かたよらないように)
	var turn := mr.randi() % 2
	while left > 0 and not (walls.is_empty() and rolls.is_empty()):
		var src: Array = walls if turn == 0 else rolls
		turn = 1 - turn
		if src.is_empty():
			continue
		var n: Node3D = src.pop_at(mr.randi() % src.size())
		n.hide_slime()
		_track("mimic", n)
		left -= 1


# 罠泡が割れた: 泡のあった所の床に、中泡スライムが出てくる
func release_mimic(at: Vector3) -> Node3D:
	var pos := at
	if blocked_at(pos, MidSlimeScript.MOVE_R):
		# 壁ぎわや穴の上なら、近くの床のまん中の方へずらす
		var base := safe_point_near(at)
		var mid := center(cell_of(base), base.y)
		for i in range(1, 6):
			pos = base.lerp(mid, i / 5.0)
			if not blocked_at(pos, MidSlimeScript.MOVE_R):
				break
	pos.y = floor_h(pos)
	var s := _add(MidSlimeScript, pos)
	s.add_to_group("summoned")
	s.start_rise()
	FX.pop(self, pos + Vector3(0, 1.1, 0), MidSlimeScript.COLOR, 1.3)
	game.sfx.play_at("boing", pos, 2.0)
	game.message("ぷるんっ… 割れた泡の中から、中泡スライムが飛び出した!", 3.0)
	return s


const GALLERY_ENEMY_MAX := 40


# ギャラリーの敵の部屋: ボタンで呼ばれた敵を、プレイヤーから少し離れた所に出す
func gallery_spawn(code: String) -> Node3D:
	if enemy_room.is_empty():
		return null
	if get_tree().get_nodes_in_group("gallery_enemy").size() >= GALLERY_ENEMY_MAX:
		game.message(tr("これ以上は呼べない… (一度に %d 体まで)  「おかたづけ」のボタンで消せる") % GALLERY_ENEMY_MAX, 3.0)
		return null
	var org: Vector2i = enemy_room[0]
	var sz: Vector2i = enemy_room[1]
	var pp: Vector3 = game.player.global_position
	var best := Vector2i(-1, -1)
	var best_d := -1.0
	for tries in 40:
		# ボタンの並ぶ南の壁ぎわ (いちばん下の段) には出さない
		var c := org + Vector2i(rng.randi_range(0, sz.x - 1), rng.randi_range(0, sz.y - 2))
		if solid_cell(c) or ch(c) != ".":
			continue
		var d := Vector2(center(c).x - pp.x, center(c).z - pp.z).length()
		if d >= 7.0 and d < 22.0:
			best = c
			break
		if d > best_d:
			best_d = d
			best = c
	if best.x < 0:
		return null
	var pos := center(best, cell_h(best)) + Vector3(rng.randf_range(-1.0, 1.0), 0, rng.randf_range(-1.0, 1.0))
	var n := spawn_enemy(code, pos)
	if n == null:
		return null
	n.add_to_group("gallery_enemy")
	n.set_meta("gcode", code)
	FX.pop(self, pos + Vector3(0, 1.2, 0), Color(1.0, 0.85, 0.95), 1.1)
	game.sfx.play_at("blub", pos, 0.0)
	return n


func gallery_count(code: String) -> int:
	var n := 0
	for e in get_tree().get_nodes_in_group("gallery_enemy"):
		if is_instance_valid(e) and not e.is_queued_for_deletion() and String(e.get_meta("gcode", "")) == code:
			n += 1
	return n


# おかたづけ: 呼んだ敵と、飛んでいるシャボン玉をみんな消す
func gallery_clear() -> void:
	var n := 0
	for e in get_tree().get_nodes_in_group("gallery_enemy"):
		if is_instance_valid(e) and not e.is_queued_for_deletion():
			FX.pop(self, (e as Node3D).global_position + Vector3(0, 1.0, 0), Color(0.9, 0.95, 1.0), 0.8)
			e.queue_free()
			n += 1
	for s in get_tree().get_nodes_in_group("shot"):
		s.pop(false)
	for s in get_tree().get_nodes_in_group("summoned"):
		s.queue_free()
	game.sfx.play("bigpop", -3.0)
	game.message(tr("ぱちん! 呼んだ敵 %d 体を泡にして消した。") % n if n > 0 else "いまは誰もいない。", 2.5)


# 敗北して戻されたとき: この層で飲んだ薬を置き直し、使った清めの泉を湧き直させる。何か戻ったら true
func restore_supplies() -> bool:
	var back := not drunk_potions.is_empty()
	for at in drunk_potions:
		spawn_pickup("potion", at)
	drunk_potions.clear()
	back = back or not taken_remedies.is_empty()
	for at in taken_remedies:
		spawn_pickup("remedy", at)
	taken_remedies.clear()
	for f in get_tree().get_nodes_in_group("fountain"):
		if not f.is_queued_for_deletion() and f.used:
			f.refill()
			back = true
	return back


func reset_tiles() -> void:
	for c in tiles:
		if is_instance_valid(tiles[c]):
			tiles[c].restore()
	for c in hollows:
		if is_instance_valid(hollows[c]):
			hollows[c].restore()


func _make_door(c: Vector2i) -> void:
	var root := StaticBody3D.new()
	root.position = center(c)
	add_child(root)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(CELL, WALL_H, CELL)
	cs.shape = sh
	cs.position.y = WALL_H * 0.5
	root.add_child(cs)
	var horizontal := WALL_CH.contains(ch(c + Vector2i(-1, 0))) and WALL_CH.contains(ch(c + Vector2i(1, 0)))
	var vis := Node3D.new()
	root.add_child(vis)
	if not horizontal:
		vis.rotation.y = PI * 0.5
	var fm := ShaderMaterial.new()
	fm.shader = FILM
	fm.set_shader_parameter("alpha", 0.8)
	fm.set_shader_parameter("brightness", 1.25)
	fm.set_shader_parameter("scale", 1.1)
	fm.set_shader_parameter("speed", 0.6)
	FX.mesh(vis, FX.box(Vector3(CELL, WALL_H, 0.12)), fm, Vector3(0, WALL_H * 0.5, 0))
	var gold := FX.mat(Color(1.0, 0.8, 0.35), 0.3, 0.8, 0.4)
	FX.mesh(vis, FX.box(Vector3(0.3, WALL_H, 0.5)), gold, Vector3(-CELL * 0.5 + 0.15, WALL_H * 0.5, 0))
	FX.mesh(vis, FX.box(Vector3(0.3, WALL_H, 0.5)), gold, Vector3(CELL * 0.5 - 0.15, WALL_H * 0.5, 0))
	FX.mesh(vis, FX.box(Vector3(CELL, 0.3, 0.5)), gold, Vector3(0, WALL_H - 0.15, 0))
	# しずく型の鍵穴マーク
	FX.mesh(vis, FX.sphere(0.28, 12), FX.mat(Color(1.0, 0.95, 0.6), 0.2, 0.3, 2.5), Vector3(0, 1.7, 0), Vector3.ZERO, Vector3(1, 1.3, 0.5))
	doors[c] = root


# 光の数の上限 (Compatibility 描画 = ブラウザ版): 近い灯りだけを点ける
#  この描画は、1 度に使える光の数に上限があり、見る向きによって、近くの灯りが抜けて真っ暗になる (向きを変えると明暗が入れかわる)。
#  灯りの届く距離はどれも 14m 以内なので、カメラに近い順に LIGHT_BUDGET 個だけ点ければ、見た目はほとんど変わらない。
const LIGHT_BUDGET := 32
const LIGHT_BUDGET_TOUCH := 20       # スマホは軽くするため、少なめ
var _light_t := 0.0
var _budget_on: bool = OS.has_feature("web") or RenderingServer.get_current_rendering_method() == "gl_compatibility"


func _update_light_budget(delta: float) -> void:
	_light_t -= delta
	if _light_t > 0.0:
		return
	_light_t = 0.1
	var cam := get_viewport().get_camera_3d()
	var at: Vector3 = cam.global_position if cam != null else game.player.global_position
	var scored: Array = []
	for n in get_tree().get_nodes_in_group("scene_light"):
		var l := n as Light3D
		if l == null or not is_instance_valid(l) or l.is_queued_for_deletion():
			continue
		# ほかの処理が消している灯り (拾った灯火など) は、数えない
		if not l.visible and not l.has_meta("budget_off"):
			continue
		scored.append([l.global_position.distance_squared_to(at), l])
	scored.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var budget := LIGHT_BUDGET_TOUCH if game.get("touch") != null else LIGHT_BUDGET
	for i in scored.size():
		var l: Light3D = scored[i][1]
		var want := i < budget
		if want != l.visible:
			l.visible = want
			if want:
				l.remove_meta("budget_off")
			else:
				l.set_meta("budget_off", true)


func _process(delta: float) -> void:
	if game == null or game.player == null:
		return
	if _budget_on:
		_update_light_budget(delta)
	door_hint_cd = maxf(0.0, door_hint_cd - delta)
	if not bath_nodes.is_empty():
		bath_t += delta
		for i in bath_nodes.size():
			(bath_nodes[i] as Node3D).position = Vector3(sin(bath_t * 0.7 + i) * 0.05, sin(bath_t * 1.3 + i * 2.1) * 0.05, cos(bath_t * 0.6 + i) * 0.05)
	if doors.is_empty():
		return
	var pp: Vector3 = game.player.global_position
	for c in doors.keys():
		var dp := center(c)
		if Vector2(pp.x - dp.x, pp.z - dp.z).length() < 3.1:
			if game.player.keys > 0:
				game.player.keys -= 1
				_open_door(c)
			elif door_hint_cd <= 0.0:
				door_hint_cd = 4.0
				game.notice("虹の膜が道をふさいでいる… 「虹のしずく」が必要だ")


func _open_door(c: Vector2i) -> void:
	var root: Node3D = doors[c]
	doors.erase(c)
	rows[c.y][c.x] = "."
	var dp := center(c, 2.0)
	FX.pop(self, dp, Color(1.0, 0.8, 0.9), 2.0)
	FX.pop(self, dp + Vector3(0, 1.5, 0), Color(0.7, 0.9, 1.0), 1.5)
	root.queue_free()
	game.sfx.play("door")
	game.sfx.play("bigpop", -4.0)
	game.notice("虹のしずくで膜がはじけ、道が開いた!")


# マップの到達可能性チェック (開発用の安全確認)
func validate() -> bool:
	var sc := cell_of(start_pos)
	var seen: Dictionary = {sc: true}
	var queue: Array[Vector2i] = [sc]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if seen.has(n) or ch(n) == "#":
				continue
			seen[n] = true
			queue.append(n)
	var bad := 0
	for z in h:
		for x in w:
			if rows[z][x] != "#" and not seen.has(Vector2i(x, z)):
				bad += 1
				push_warning("floor %d: unreachable cell (%d,%d)" % [floor_no, x, z])
	if bad == 0:
		print("[level] floor %d OK: %dx%d, reachable cells=%d, gen attempts=%d" % [floor_no, w, h, seen.size(), int(gen_data.get("attempts", 0))])
	return bad == 0
