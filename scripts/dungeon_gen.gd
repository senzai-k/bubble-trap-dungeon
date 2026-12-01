extends RefCounted
# ランダムダンジョン生成
#  7x7 の部屋テンプレートを回転・反転して格子状に並べ、迷路状 (全域木 + 少しのループ) につなぐ。
#  "double" のテンプレートは、まっすぐ並んだ2部屋ぶん (7x15) を使う長い仕掛け部屋。
#  鍵と扉は「手前の区画で拾った鍵で奥の扉を開ける」順になるように置くので、必ずクリアできる。
#
# テンプレート記号 (levels.gd の記号に加えて):
#   ? 罠の候補   ! 敵の候補   $ 宝の候補   * 泡大砲の候補 (壁)   w 輪っかの候補
#   g 鍵などを置きたい場所   / 坂   p 穴 (泡だまり)   o 足場   q 沈む足場   u 動く足場
#   b 細い橋   x 隠しスイッチ   t 落とし穴   1 2 3 4 送風機 (壁。北/東/南/西へ風を送る)
#   + 少し高いブロック (水位の上がる部屋)   a 跳ねるシャボン玉 (穴の上)
#   = 分岐路の泡の膜   j 分岐路のボタン
#   : 泡風呂 (腰まで泡がたまった床)   , 床のくぼみ (levels.gd の記号)

const Rates = preload("res://scripts/rates.gd")

const N := 7
const STEP := 8
const SIDES := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]  # 北 東 南 西
const OPEN_CELL := [Vector2i(3, 0), Vector2i(6, 3), Vector2i(3, 6), Vector2i(0, 3)]
const CANNON_CH := ["A", ">", "V", "<"]
const FAN_CH := ["1", "2", "3", "4"]
const WALLISH := "#<>AV*1234"

const TEMPLATES := {
	# ---- ふつうの部屋 ----
	"hall": {"open": [0, 1, 2, 3], "w": 10, "rows": [
		"...?...",
		".!...$.",
		"..#!#..",
		"?.....?",
		"..#.#..",
		".$.!.!.",
		"...?...",
	]},
	"pillars": {"open": [0, 1, 2, 3], "w": 7, "rows": [
		"...?...",
		".~~!~~.",
		".~#!#~.",
		"?..$..?",
		".~#.#~.",
		".~~!~~.",
		"...?...",
	]},
	"foam": {"open": [0, 1, 2, 3], "w": 5, "rows": [
		"..f.f..",
		".fff!f.",
		"f.?.?.f",
		"..f$f..",
		"f.?!?.f",
		".f!fff.",
		"..f.f..",
	]},
	"gallery": {"open": [0, 1, 2, 3], "w": 8, "rows": [
		"*.....*",
		"*.....#",
		"#.#?#.#",
		"...!...",
		"#.#$#.#",
		"#..!..*",
		"*.....*",
	]},
	"maze": {"open": [0, 1, 2, 3], "w": 7, "rows": [
		"#?#.#.#",
		"#.#.!.#",
		"#.#w###",
		"...!...",
		"###.#.#",
		"#$..?.#",
		"#.#.###",
	]},
	"ring": {"open": [0, 1, 2, 3], "w": 7, "rows": [
		"...!...",
		".#####.",
		".#$.?#.",
		"...!...",
		".#?.$#.",
		".#####.",
		"...!...",
	]},
	"traphall": {"open": [0, 1, 2, 3], "w": 5, "rows": [
		".......",
		".x.t.x.",
		"...?...",
		".t.!.t.",
		"...$...",
		".x.t.x.",
		".......",
	]},
	"cross": {"open": [0, 1, 2, 3], "w": 6, "rows": [
		"##...##",
		"#..?..#",
		"..#w#..",
		"..w!w..",
		"..#w#..",
		"#.$!?.#",
		"##...##",
	]},
	"den": {"open": [2], "w": 6, "rows": [
		"#######",
		"#$.!.$#",
		"#.!.?.#",
		"#..g..#",
		"#.?...#",
		"##...##",
		"###.###",
	]},
	# 泡風呂の間: 腰まで色とりどりの泡がたまっていて、歩きにくい。中にいると、泡が少しずつ体にくっつく
	"bath": {"open": [0, 1, 2, 3], "w": 4, "rows": [
		"#.:::.#",
		".:::::.",
		":::?:::",
		"::!$!::",
		":::?:::",
		".:::::.",
		"#.:::.#",
	]},
	# 穴だらけの部屋。壁の送風機が穴の方へ吹き飛ばしてくる
	"pitroom": {"open": [0, 1, 2, 3], "w": 5, "rows": [
		"...?...",
		".pp.pp.",
		"2pp!pp.",
		"...$...",
		".pp.pp4",
		".pp?pp.",
		"...!...",
	]},

	# 封印の間: 層の出口の部屋はいつもこれ。まん中の魔法陣 (E) は虹の膜に封じられていて、3 つの封印の泡を割ると開く
	"seal": {"open": [0, 1, 2, 3], "set": "seal", "w": 0, "rows": [
		".......",
		".......",
		".......",
		".#.E.#.",
		".......",
		".......",
		".......",
	]},

	# 泡壁の細道: まっすぐな狭い通路の両側がシャボン玉の壁 (squeeze_way.gd)
	"squeezeway": {"open": [0, 2], "set": "squeeze", "w": 0, "rows": [
		"#..g..#",
		"###.###",
		"###.###",
		"###.###",
		"###.###",
		"###.###",
		"#.....#",
	]},
	# 迫るシャボン玉の部屋: 両側から泡の群れが寄ってくる。まん中の組の下は泡だまりで、足場を渡る (crusher.gd)
	"crusher": {"open": [0, 2], "set": "crusher", "w": 0, "rows": [
		"#..g..#",
		"##...##",
		"##...##",
		"##pop##",
		"##...##",
		"##...##",
		"#.....#",
	]},

	# ---- 仕掛け部屋 ----
	# 長い坂 (2部屋ぶん): 上から転がってくるシャボン玉。左右のくぼみが安全地帯。坂ではダッシュできない。
	"slope": {"open": [0, 2], "set": "slope", "double": true, "w": 0, "rows": [
		"###/###",
		"###/###",
		"#..g..#",
		"#////##",
		"##///##",
		"##////#",
		"##///##",
		"#////##",
		"##///##",
		"##////#",
		"##///##",
		"#////##",
		"##///##",
		"##////#",
		"#.....#",
	], "hrow": [[1.375, 2, 0.6875], [4.125, 2, 0.6875], [5.5, -1, 0.0],
		[5.25, 0, 0.125], [4.75, 0, 0.125], [4.25, 0, 0.125], [3.75, 0, 0.125], [3.25, 0, 0.125], [2.75, 0, 0.125],
		[2.25, 0, 0.125], [1.75, 0, 0.125], [1.25, 0, 0.125], [0.75, 0, 0.125], [0.25, 0, 0.125], [0.0, -1, 0.0]],
	"ceil": 10.6},
	# アスレチック: 下は泡だまり。落ちると取り込まれて手前に戻される。
	"athletic": {"open": [0, 2], "set": "athletic", "w": 0, "rows": [
		"#..g..#",
		"ppqpopp",
		"pppppop",
		"popuppp",
		"poppppp",
		"ppopqpp",
		"#..g..#",
	]},
	# アスレチック (新): 泡だまりに浮かぶ跳ねるシャボン玉を乗り継ぐ。ふつうのジャンプでは届かない間隔。
	"athletic_bounce": {"open": [0, 2], "set": "athletic", "w": 0, "ceil": 10.6, "rows": [
		"#..g..#",
		"ppppppp",
		"papppap",
		"pppappp",
		"ppppppp",
		"papppap",
		"#..g..#",
	]},
	# 水位の上がる部屋: ときどき泡だまりの水位が上がる。少し高いブロック (+) に乗ってやりすごす。
	"flood": {"open": [0, 1, 2, 3], "set": "flood", "w": 0, "rows": [
		"?.....?",
		".+...+.",
		"...+...",
		".+...+.",
		"...+...",
		".+...+.",
		"?.....?",
	]},
	# 追跡の間: 入ると部屋が泡の繭に包まれ、数秒前の自分の軌跡をシャボン玉が追ってくる。時間まで耐える。
	#  ときどき泡があふれて水位が上がる (浸かると遅くなる)。少し高いブロック (+) に逃げる。
	"trail": {"open": [0, 1, 2, 3], "set": "trail", "w": 0, "rows": [
		".......",
		".?.+.?.",
		"..*.*..",
		".+...+.",
		"..*.*..",
		".?.+.?.",
		".......",
	]},
	# 分岐路: 二手に分かれた道の先にボタン。踏むとその道の膜が開き、宝箱か罠が出る。最後は合流する。
	"fork": {"open": [0, 2], "exact": true, "set": "fork", "w": 0, "rows": [
		"###.###",
		"#.....#",
		"#j###j#",
		"#=###=#",
		"#j###j#",
		"#.....#",
		"###.###",
	]},
	# 細い橋: 両側の壁一面に大砲。弾むシャボン玉に当たると弾かれて落ちる。
	"bridge": {"open": [0, 2], "set": "bridge", "w": 0, "cannon_kinds": ["bounce"], "rows": [
		"#..g..#",
		">ppbpp<",
		">ppbpp<",
		">ppbpp<",
		">ppbpp<",
		">ppbpp<",
		"#..g..#",
	]},
	# 風の渡り廊下: 泡だまりの上をくねくね続く細い道。両側の壁の送風機が交互に吹いて、穴へ押し流そうとする。
	#  途中の _ は「風よけの泡」(中にいると風を受けない安全地帯)
	"wind": {"open": [0, 2], "set": "wind", "w": 0, "rows": [
		"#..g..#",
		"2pp.pp#",
		"#pp..p4",
		"2p_.pp#",
		"#p.ppp4",
		"2p...p#",
		"#..g..#",
	]},
	# 巡回の回廊: 四角い通路を大きなシャボン玉が回り続ける。横のくぼみ (y: ときどき抜ける) と床のくぼみ (,) で
	#  やりすごす。内側のくぼみには宝 ($) や灯火のかけら (e)。つながっていない出入口は、抜けないくぼみになる
	"loop": {"open": [0, 1, 2, 3], "set": "loop", "w": 0, "rows": [
		"#y#.###",
		"#...,.#",
		"#,#$#.y",
		"..###..",
		"y.#e#,#",
		"#.,...#",
		"###.#y#",
	]},
	# 泡の林: 大きな泡の壁 (Q: 針で割れるがまた膨らむ / U: 割れない) が立ち並ぶ部屋。すき間を縫うか、割って進む。
	"bubblemaze": {"open": [0, 1, 2, 3], "set": "bubblemaze", "w": 0, "rows": [
		"U.Q.Q.U",
		".Q.!.Q.",
		"Q.U.U.Q",
		"..Q$Q..",
		"Q.U.U.Q",
		".Q.!.Q.",
		"U.Q.Q.U",
	]},
	# 狭い通路: 入ると後ろから巨大なシャボン玉。途中に輪っか・泡沼・横からの大砲・天井の泡。
	"chase": {"open": [0, 2], "exact": true, "set": "chase", "w": 0, "rows": [
		"###.###",
		"#...###",
		"#fV####",
		"#..W..#",
		"####AC#",
		"###...#",
		"###.###",
	]},
	"chase_corner": {"open": [0, 1], "exact": true, "set": "chase", "w": 0, "rows": [
		"###.###",
		"#...###",
		"#.<####",
		"#W#.C..",
		"#.>.###",
		"#.f.###",
		"#######",
	]},
}


# ---- 向きの変換 (o = 0..7: 4回転 × 反転) ----

static func xf(p: Vector2i, o: int) -> Vector2i:
	return xf2(p, o, N, N)


# 幅 wd x 高さ ht の長方形を回す
static func xf2(p: Vector2i, o: int, wd: int, ht: int) -> Vector2i:
	var x := p.x
	var z := p.y
	var cw := wd
	var chh := ht
	if o >= 4:
		x = cw - 1 - x
	for i in o % 4:
		var nx := chh - 1 - z
		z = x
		x = nx
		var tmp := cw
		cw = chh
		chh = tmp
	return Vector2i(x, z)


static func xside(s: int, o: int) -> int:
	if o >= 4 and (s == 1 or s == 3):
		s = 4 - s
	return (s + o % 4) % 4


static func xchar(c: String, o: int) -> String:
	var i := CANNON_CH.find(c)
	if i >= 0:
		return CANNON_CH[xside(i, o)]
	i = FAN_CH.find(c)
	if i >= 0:
		return FAN_CH[xside(i, o)]
	return c


static func tpl_dims(tpl: Dictionary) -> Vector2i:
	var rows: Array = tpl["rows"]
	return Vector2i(String(rows[0]).length(), rows.size())


static func tpl_open_cell(tpl: Dictionary, s: int) -> Vector2i:
	if tpl.get("double", false):
		return Vector2i(3, 0) if s == 0 else Vector2i(3, tpl_dims(tpl).y - 1)
	return OPEN_CELL[s]


static func _sides_of(tpl: Dictionary, o: int) -> Array:
	var out: Array = []
	for s in tpl["open"]:
		out.append(xside(s, o))
	return out


static func _fits(tpl: Dictionary, o: int, need: Array) -> bool:
	var have := _sides_of(tpl, o)
	for s in need:
		if not have.has(s):
			return false
	if tpl.get("exact", false) and have.size() != need.size():
		return false
	return true


static func _pick_w(table: Dictionary, rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for k in table:
		total += float(table[k])
	var r := rng.randf() * total
	for k in table:
		r -= float(table[k])
		if r <= 0.0:
			return k
	return table.keys()[0]


static func _shuffled(a: Array, rng: RandomNumberGenerator) -> Array:
	var b := a.duplicate()
	for i in range(b.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = b[i]
		b[i] = b[j]
		b[j] = tmp
	return b


# ---- 生成 ----

# オプションの「敵の数」(0 少ない / 1 ふつう / 2 多い / 3 とても多い) と
# 「罠の数」(0 少ない / 1 ふつう / 2 多い) を層の設定に反映した写しを返す
static func apply_options(cfg: Dictionary, enemies: int, traps: int) -> Dictionary:
	if enemies == 1 and traps == 1:
		return cfg
	var c := cfg.duplicate(true)
	var foes: Dictionary = c.get("enemies", {".": 1})
	var ex: float = c.get("extra_enemies", 0.0)
	match enemies:
		0:
			foes["."] = _weight_sum(foes)   # 敵の場所の半分くらいが空になる
			ex *= 0.35
		2:
			foes.erase(".")
			ex += 0.8
		3:
			foes.erase(".")
			ex += 2.0
	if foes.is_empty():
		foes["."] = 1
	c["enemies"] = foes
	c["extra_enemies"] = ex
	var tr_w: Dictionary = c.get("traps", {".": 1})
	match traps:
		0:
			tr_w["."] = _weight_sum(tr_w)
			c["extra_cannons"] = float(c.get("extra_cannons", 0.0)) * 0.4
			c["cannon"] = float(c.get("cannon", 0.5)) * 0.5
			c["fixed_traps"] = float(c.get("fixed_traps", 0.6)) * 0.5
			c["hoop"] = float(c.get("hoop", 0.5)) * 0.5
		2:
			tr_w.erase(".")
			c["extra_cannons"] = float(c.get("extra_cannons", 0.0)) + 0.8
			c["cannon"] = minf(1.0, float(c.get("cannon", 0.5)) + 0.1)
			c["fixed_traps"] = minf(1.0, float(c.get("fixed_traps", 0.6)) + 0.2)
	if tr_w.is_empty():
		tr_w["."] = 1
	c["traps"] = tr_w
	return c


static func _weight_sum(table: Dictionary) -> float:
	var n := 0.0
	for k in table:
		if k != ".":
			n += float(table[k])
	return maxf(n, 1.0)


static func generate(cfg: Dictionary, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for attempt in 600:
		var r := _try(cfg, rng)
		if not r.is_empty():
			r["attempts"] = attempt + 1
			return r
	push_error("dungeon generation failed")
	return {}


static func _try(cfg: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var mw: int = cfg["w"]
	var mh: int = cfg["h"]
	var rooms: Array[Vector2i] = []
	var adj: Dictionary = {}
	for z in mh:
		for x in mw:
			rooms.append(Vector2i(x, z))
			adj[Vector2i(x, z)] = []
	var inside := func(r: Vector2i) -> bool: return r.x >= 0 and r.y >= 0 and r.x < mw and r.y < mh

	# 2部屋ぶんの仕掛け部屋 (長い坂) がある層は、先にその2部屋を決めておき、
	# 横から別の部屋がつながらないように迷路を作る
	var pair: Array = []   # [A, B, 向き]
	for sp in cfg.get("set_pieces", []):
		for k in TEMPLATES:
			if TEMPLATES[k].get("set", "") == sp and TEMPLATES[k].get("double", false) and pair.is_empty():
				for tries in 20:
					var a: Vector2i = rooms[rng.randi() % rooms.size()]
					var s := rng.randi() % 4
					if inside.call(a + SIDES[s]):
						pair = [a, a + SIDES[s], s]
						break
	var forbid := func(r: Vector2i, s: int) -> bool:
		if pair.is_empty():
			return false
		var axis_ok: bool = s == pair[2] or s == (pair[2] + 2) % 4
		var nb: Vector2i = r + SIDES[s]
		if (r == pair[0] or r == pair[1] or nb == pair[0] or nb == pair[1]) and not axis_ok:
			return true
		return false

	# 全域木 (ランダム深さ優先)
	var start_r: Vector2i = rooms[rng.randi() % rooms.size()]
	while not pair.is_empty() and (start_r == pair[0] or start_r == pair[1]):
		start_r = rooms[rng.randi() % rooms.size()]
	var stack: Array[Vector2i] = [start_r]
	var seen: Dictionary = {start_r: true}
	while not stack.is_empty():
		var cur: Vector2i = stack[stack.size() - 1]
		var opts: Array = []
		for s in 4:
			var nb: Vector2i = cur + SIDES[s]
			if inside.call(nb) and not seen.has(nb) and not forbid.call(cur, s):
				opts.append(s)
		if opts.is_empty():
			stack.pop_back()
			continue
		var s: int = opts[rng.randi() % opts.size()]
		var nb: Vector2i = cur + SIDES[s]
		adj[cur].append(s)
		adj[nb].append((s + 2) % 4)
		seen[nb] = true
		stack.append(nb)
	if seen.size() != rooms.size():
		return {}
	if not pair.is_empty() and not adj[pair[0]].has(pair[2]):
		return {}

	# スタートから一番遠い部屋を出口に
	var dist := _bfs(start_r, adj, {})
	var exit_r := start_r
	for r in rooms:
		if dist[r] > dist[exit_r]:
			exit_r = r
	var path := _path(start_r, exit_r, adj)
	if path.size() < 3:
		return {}

	# 鍵のかかった扉 (start 側の部屋, 向き)
	var nkeys: int = cfg.get("keys", 1)
	var locks: Array = []
	if nkeys >= 2:
		if path.size() < 5:
			return {}
		var i: int = clampi(path.size() / 2 - 1, 1, path.size() - 4)
		locks.append([path[i], _side_to(path[i], path[i + 1])])
	locks.append([path[path.size() - 2], _side_to(path[path.size() - 2], path[path.size() - 1])])
	var blocked := {}
	for l in locks:
		blocked[_edge_key(l[0], l[1])] = true

	# 鍵の区画: 扉で区切られた区画を順に
	var comp: Dictionary = {}
	var d0 := _bfs(start_r, adj, blocked)
	for r in d0:
		comp[r] = 0
	for li in locks.size():
		var l: Array = locks[li]
		var beyond: Vector2i = l[0] + SIDES[l[1]]
		var dd := _bfs(beyond, adj, blocked)
		for r in dd:
			if not comp.has(r):
				comp[r] = li + 1

	# 区画の中だけでループを追加 (遠回りの道)
	var loops := int(rooms.size() * float(cfg.get("loops", 0.2)))
	for i in loops * 4:
		if loops <= 0:
			break
		var r: Vector2i = rooms[rng.randi() % rooms.size()]
		var s := rng.randi() % 4
		var nb: Vector2i = r + SIDES[s]
		if not inside.call(nb) or adj[r].has(s) or comp[r] != comp[nb] or r == exit_r or nb == exit_r or forbid.call(r, s):
			continue
		adj[r].append(s)
		adj[nb].append((s + 2) % 4)
		loops -= 1

	# 鍵を置く部屋: その区画の行き止まりを優先
	var key_rooms: Array = []
	for li in locks.size():
		var cands: Array = []
		var leaf_cands: Array = []
		for r in rooms:
			if comp[r] != li or r == start_r or key_rooms.has(r):
				continue
			cands.append(r)
			if adj[r].size() == 1:
				leaf_cands.append(r)
		if cands.is_empty():
			return {}
		var pool: Array = leaf_cands if not leaf_cands.is_empty() else cands
		key_rooms.append(pool[rng.randi() % pool.size()])

	# 部屋テンプレートの割り当て  assign[r] = [名前, 向き, "S"(1部屋) / "A"(2部屋の手前) / "B"(2部屋の奥), 相方]
	var assign: Dictionary = {}
	var on_path: Dictionary = {}
	for r in path:
		on_path[r] = true
	assign[exit_r] = ["seal", 0, "S", exit_r]
	for sp in _shuffled(cfg.get("set_pieces", []), rng):
		var names: Array = []
		for k in TEMPLATES:
			if TEMPLATES[k].get("set", "") == sp:
				names.append(k)
		var placed := false
		var cand_rooms: Array = []
		for r in rooms:
			if r != start_r and r != exit_r and not assign.has(r):
				cand_rooms.append(r)
		# 通り道の部屋を優先 (必ず通らせたい)
		cand_rooms = _shuffled(cand_rooms, rng)
		cand_rooms.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return on_path.has(a) and not on_path.has(b))
		for r in cand_rooms:
			for nm in _shuffled(names, rng):
				var tpl: Dictionary = TEMPLATES[nm]
				if tpl.get("double", false):
					# r と隣の部屋をまっすぐつないで使う
					for s in _shuffled([0, 1, 2, 3], rng):
						var b: Vector2i = r + SIDES[s]
						if not adj[r].has(s) or not inside.call(b) or assign.has(b) or b == start_r or b == exit_r:
							continue
						var ok := true
						for t in adj[r]:
							if t != s and t != (s + 2) % 4:
								ok = false
						for t in adj[b]:
							if t != s and t != (s + 2) % 4:
								ok = false
						if not ok:
							continue
						var os: Array = []
						for o in 8:
							if xside(2, o) == s:
								os.append(o)
						var o: int = os[rng.randi() % os.size()]
						assign[r] = [nm, o, "A", b]
						assign[b] = [nm, o, "B", r]
						placed = true
						break
				else:
					for o in _shuffled([0, 1, 2, 3, 4, 5, 6, 7], rng):
						if _fits(tpl, o, adj[r]):
							assign[r] = [nm, o, "S", r]
							placed = true
							break
				if placed:
					break
			if placed:
				break
		if not placed:
			return {}
	var generic: Dictionary = {}
	for k in TEMPLATES:
		if TEMPLATES[k].get("set", "") == "" and float(TEMPLATES[k].get("w", 0)) > 0.0:
			generic[k] = TEMPLATES[k]["w"]
	for r in rooms:
		if assign.has(r):
			continue
		var ok := false
		for tries in 30:
			var nm := _pick_w(generic, rng)
			if r == start_r and (nm == "traphall" or nm == "pitroom" or nm == "gallery" or nm == "bath"):
				continue
			for o in _shuffled([0, 1, 2, 3, 4, 5, 6, 7], rng):
				if _fits(TEMPLATES[nm], o, adj[r]):
					assign[r] = [nm, o, "S", r]
					ok = true
					break
			if ok:
				break
		if not ok:
			assign[r] = ["hall", 0, "S", r]

	# 灯火の部屋: 通り道の中ほど
	var cp_rooms: Array = []
	var ncp: int = cfg.get("checkpoints", 1)
	for ci in ncp:
		var want := int(round(path.size() * (0.4 + 0.3 * ci) - 0.5))
		var best := -1
		for i in range(1, path.size() - 1):
			var r: Vector2i = path[i]
			if TEMPLATES[assign[r][0]].has("set") or cp_rooms.has(r):
				continue
			if best < 0 or absi(i - want) < absi(best - want):
				best = i
		if best >= 0:
			cp_rooms.append(path[best])
	# 通り道が仕掛け部屋ばかりなら、わき道の部屋に1つは置く
	if cp_rooms.is_empty():
		for r in rooms:
			if r != start_r and r != exit_r and not TEMPLATES[assign[r][0]].has("set"):
				cp_rooms.append(r)
				break

	# ---- 1枚のマップに書き出す ----
	var W := mw * STEP + 1
	var H := mh * STEP + 1
	var grid: Array = []
	for z in H:
		var row: Array = []
		row.resize(W)
		row.fill("#")
		grid.append(row)
	var heights: Dictionary = {}
	var ceil: Dictionary = {}
	var cannon_kinds: Dictionary = {}
	var set_pieces: Array = []
	var room_info: Array = []
	var internal: Dictionary = {}
	for r in rooms:
		var nm: String = assign[r][0]
		var o: int = assign[r][1]
		var part: String = assign[r][2]
		if part == "B":
			continue
		var tpl: Dictionary = TEMPLATES[nm]
		var dims := tpl_dims(tpl)
		var org := Vector2i(r.x * STEP + 1, r.y * STEP + 1)
		var rect_size := Vector2i(N, N)
		var sides: Array = adj[r].duplicate()
		var rooms_here: Array = [r]
		if part == "A":
			var b: Vector2i = assign[r][3]
			var orgb := Vector2i(b.x * STEP + 1, b.y * STEP + 1)
			org = Vector2i(mini(org.x, orgb.x), mini(org.y, orgb.y))
			rect_size = Vector2i(N, 2 * N + 1) if b.x == r.x else Vector2i(2 * N + 1, N)
			internal[_edge_key(r, _side_to(r, b))] = true
			for t in adj[b]:
				if not sides.has(t):
					sides.append(t)
			rooms_here.append(b)
		var rows_t: Array = tpl["rows"]
		var goal_cells: Array = []
		var gate_cells: Array = []
		var button_cells: Array = []
		var safe_cells: Array = []
		for tz in dims.y:
			for tx in dims.x:
				var c := String(rows_t[tz])[tx]
				var wp: Vector2i = org + xf2(Vector2i(tx, tz), o, dims.x, dims.y)
				c = xchar(c, o)
				if c == "g":
					goal_cells.append(wp)
				elif c == "+":
					heights[wp] = Vector3(1.3, 0, 0)
					c = "."
				elif c == "=":
					gate_cells.append(wp)
				elif c == "j":
					button_cells.append(wp)
				elif c == "_":
					safe_cells.append(wp)
					c = "."
				grid[wp.y][wp.x] = c
				if tpl.has("hrow") and not WALLISH.contains(c):
					var hr: Array = tpl["hrow"][tz]
					var grad := Vector2.ZERO
					if int(hr[1]) >= 0:
						var sv: Vector2i = SIDES[xside(int(hr[1]), o)]
						grad = Vector2(sv.x, sv.y) * float(hr[2])
					heights[wp] = Vector3(float(hr[0]), grad.x, grad.y)
				if tpl.has("ceil"):
					ceil[wp] = float(tpl["ceil"])
				if tpl.has("cannon_kinds") and CANNON_CH.has(c):
					cannon_kinds[wp] = tpl["cannon_kinds"]
		var open_cells: Array = []
		for s in tpl["open"]:
			var ws := xside(s, o)
			var oc: Vector2i = org + xf2(tpl_open_cell(tpl, s), o, dims.x, dims.y)
			if part == "A" or sides.has(ws):
				open_cells.append(oc)
		var info := {"room": r, "rooms": rooms_here, "template": nm, "orient": o, "org": org, "size": rect_size,
			"goals": goal_cells, "sides": sides, "open_cells": open_cells, "set": tpl.get("set", "")}
		room_info.append(info)
		match tpl.get("set", ""):
			"slope":
				set_pieces.append({"type": "roller", "top": org + xf2(Vector2i(3, 2), o, dims.x, dims.y),
					"bottom": org + xf2(Vector2i(3, dims.y - 1), o, dims.x, dims.y), "top_h": 5.5, "org": org, "size": rect_size})
			"chase":
				var sd: Array = adj[r]
				set_pieces.append({"type": "chase", "org": org,
					"a": org + OPEN_CELL[sd[0]], "b": org + OPEN_CELL[sd[1]],
					"out_a": org + OPEN_CELL[sd[0]] + SIDES[sd[0]], "out_b": org + OPEN_CELL[sd[1]] + SIDES[sd[1]]})
			"loop":
				set_pieces.append({"type": "loop", "org": org})
			"seal":
				set_pieces.append({"type": "seal", "org": org})
			"squeeze", "crusher":
				# 通り抜ける向き (テンプレートの 2 つの出入口の側)
				var ends: Array = []
				for s0 in tpl["open"]:
					ends.append(org + xf2(tpl_open_cell(tpl, s0), o, dims.x, dims.y))
				set_pieces.append({"type": tpl["set"], "org": org, "a": ends[0], "b": ends[1]})
			"flood":
				set_pieces.append({"type": "flood", "org": org, "size": rect_size})
			"trail":
				set_pieces.append({"type": "trail", "org": org, "open": open_cells.duplicate()})
			"fork":
				set_pieces.append({"type": "fork", "org": org, "gates": gate_cells, "buttons": button_cells})
			"wind":
				set_pieces.append({"type": "wind", "org": org, "size": rect_size, "safe": safe_cells})
	# 部屋どうしの出入口 (扉)
	var doorways: Array = []
	for r in rooms:
		for s in adj[r]:
			if s != 1 and s != 2:
				continue
			if internal.has(_edge_key(r, s)):
				continue
			var cell := Vector2i(r.x * STEP + 4, r.y * STEP + 8) if s == 2 else Vector2i(r.x * STEP + 8, r.y * STEP + 4)
			grid[cell.y][cell.x] = "D" if blocked.has(_edge_key(r, s)) else "."
			doorways.append(cell)

	# ---- スロットを埋める ----
	var traps: Dictionary = cfg.get("traps", {".": 1})
	var enemies: Dictionary = cfg.get("enemies", {".": 1})
	var treasure: Dictionary = cfg.get("treasure", {".": 1})
	var cannon_p: float = cfg.get("cannon", 0.5)
	var fan_p: float = cfg.get("fan", 0.0)
	var hoop_p: float = cfg.get("hoop", 0.5)
	var fixed_p: float = cfg.get("fixed_traps", 0.6)
	for info in room_info:
		var org: Vector2i = info["org"]
		var sz: Vector2i = info["size"]
		var quiet: bool = info["rooms"].has(start_r)
		var free: Array = []
		for dz in sz.y:
			for dx in sz.x:
				var c: Vector2i = org + Vector2i(dx, dz)
				var s: String = grid[c.y][c.x]
				match s:
					"?":
						grid[c.y][c.x] = "." if quiet else _pick_w(traps, rng)
					"!":
						grid[c.y][c.x] = "." if quiet else _pick_w(enemies, rng)
					"$":
						grid[c.y][c.x] = _pick_w(treasure, rng)
					"*":
						if quiet or rng.randf() >= cannon_p:
							grid[c.y][c.x] = "#"
						else:
							grid[c.y][c.x] = _cannon_dir(grid, c, rng.randf() < fan_p)
					"w":
						grid[c.y][c.x] = "W" if (not quiet and rng.randf() < hoop_p) else "."
					"x", "t":
						if quiet or rng.randf() > fixed_p:
							grid[c.y][c.x] = "."
					"g", "/":
						grid[c.y][c.x] = "."
				if grid[c.y][c.x] == "." and not heights.has(c) and not info["open_cells"].has(c):
					free.append(c)
		info["free"] = free
	var specials: Dictionary = {}
	var place := func(info: Dictionary, ch: String, prefer_goal: bool) -> bool:
		var cells: Array = []
		if prefer_goal and not info["goals"].is_empty():
			# 入口から一番遠い "g"
			var best: Vector2i = info["goals"][0]
			var best_d := -1.0
			for g in info["goals"]:
				var dmin := 999.0
				for oc in info["open_cells"]:
					dmin = minf(dmin, Vector2(g - oc).length())
				if dmin > best_d:
					best_d = dmin
					best = g
			cells = [best]
		else:
			for c in info["free"]:
				if not specials.has(c):
					cells.append(c)
		if cells.is_empty():
			return false
		var c: Vector2i = cells[rng.randi() % cells.size()]
		grid[c.y][c.x] = ch
		specials[c] = ch
		info["free"].erase(c)
		return true
	var info_of := func(r: Vector2i) -> Dictionary:
		for info in room_info:
			if info["rooms"].has(r):
				return info
		return {}
	if not place.call(info_of.call(start_r), "S", false):
		return {}
	# 出口の魔法陣は、封印の間のまん中 (テンプレートに置いてある)
	for kr in key_rooms:
		if not place.call(info_of.call(kr), "k", true):
			return {}
	for cr in cp_rooms:
		place.call(info_of.call(cr), "c", false)
	for i in int(cfg.get("potions", 1)):
		var info: Dictionary = room_info[rng.randi() % room_info.size()]
		if not info["rooms"].has(start_r):
			place.call(info, "h", false)
	# 清めの泉: 仕掛け部屋とスタートの部屋を避けて、別々の部屋に置く (大きさがあるので仕掛けのそばには置かない)
	var fountain_left: int = cfg.get("fountains", 0)
	for info in _shuffled(room_info, rng):
		if fountain_left <= 0:
			break
		if info["rooms"].has(start_r) or info["set"] != "":
			continue
		if place.call(info, "R", false):
			fountain_left -= 1
	# 泡ほどきの香水: 泉と同じく、別々の部屋に
	var remedy_left: int = cfg.get("remedies", 0)
	for info in _shuffled(room_info, rng):
		if remedy_left <= 0:
			break
		if info["rooms"].has(start_r) or info["set"] != "":
			continue
		if place.call(info, "l", false):
			remedy_left -= 1

	# ---- 追加の敵と、壁の泡大砲・送風機 ----
	var extra_e: float = cfg.get("extra_enemies", 0.0)
	var extra_c: float = cfg.get("extra_cannons", 0.0)
	var foes := enemies.duplicate()
	foes.erase(".")
	for info in room_info:
		if info["rooms"].has(start_r) or info["set"] != "":
			continue
		var n_e := int(extra_e) + (1 if rng.randf() < fmod(extra_e, 1.0) else 0)
		for i in n_e:
			if not foes.is_empty():
				place.call(info, _pick_w(foes, rng), false)
		var n_c := int(extra_c) + (1 if rng.randf() < fmod(extra_c, 1.0) else 0)
		var org: Vector2i = info["org"]
		var sz: Vector2i = info["size"]
		for i in n_c:
			for tries in 12:
				var c := org + Vector2i(rng.randi_range(-1, sz.x), rng.randi_range(-1, sz.y))
				if c.x <= 0 or c.y <= 0 or c.x >= W - 1 or c.y >= H - 1 or grid[c.y][c.x] != "#":
					continue
				var d := _cannon_dir(grid, c, rng.randf() < fan_p, org, sz)
				if d != "#":
					grid[c.y][c.x] = d
					break

	# 分岐路のボタンと膜は、地形としてはただの床
	for z in H:
		for x in W:
			if grid[z][x] == "=" or grid[z][x] == "j":
				grid[z][x] = "."
	var map: Array = []
	for z in H:
		map.append("".join(PackedStringArray(grid[z])))
	var res := {
		"map": map, "heights": heights, "ceil": ceil, "cannon_kinds": cannon_kinds,
		"set_pieces": set_pieces, "doorways": doorways, "rooms": room_info,
		"start_room": start_r, "exit_room": exit_r, "key_rooms": key_rooms,
	}
	if not verify(res, nkeys):
		return {}
	return res


# 開けた方向のうち、一番長く見通せる向きに撃つ (fan なら送風機)。
# rect_org/rect_size を渡すと、その部屋の中へ向くものだけにする
static func _cannon_dir(grid: Array, c: Vector2i, fan: bool, rect_org := Vector2i(-1, -1), rect_size := Vector2i.ZERO) -> String:
	var best := -1
	var best_run := 0
	for s in 4:
		var run := 0
		var p: Vector2i = c + SIDES[s]
		if rect_org.x >= 0 and (p.x < rect_org.x or p.y < rect_org.y or p.x >= rect_org.x + rect_size.x or p.y >= rect_org.y + rect_size.y):
			continue
		while p.y >= 0 and p.y < grid.size() and p.x >= 0 and p.x < grid[0].size() and not WALLISH.contains(grid[p.y][p.x]) and grid[p.y][p.x] != "?" and run < 10:
			run += 1
			p += SIDES[s]
		if run > best_run:
			best_run = run
			best = s
	if best < 0 or best_run < 3:
		return "#"
	return FAN_CH[best] if fan else CANNON_CH[best]


static func _edge_key(r: Vector2i, s: int) -> String:
	var nb: Vector2i = r + SIDES[s]
	if r.x < nb.x or (r.x == nb.x and r.y < nb.y):
		return "%d,%d-%d,%d" % [r.x, r.y, nb.x, nb.y]
	return "%d,%d-%d,%d" % [nb.x, nb.y, r.x, r.y]


static func _side_to(a: Vector2i, b: Vector2i) -> int:
	return SIDES.find(b - a)


static func _bfs(from: Vector2i, adj: Dictionary, blocked: Dictionary) -> Dictionary:
	var d: Dictionary = {from: 0}
	var q: Array[Vector2i] = [from]
	var qi := 0
	while qi < q.size():
		var c: Vector2i = q[qi]
		qi += 1
		for s in adj[c]:
			if blocked.has(_edge_key(c, s)):
				continue
			var nb: Vector2i = c + SIDES[s]
			if not d.has(nb):
				d[nb] = d[c] + 1
				q.append(nb)
	return d


static func _path(a: Vector2i, b: Vector2i, adj: Dictionary) -> Array:
	var prev: Dictionary = {a: a}
	var q: Array[Vector2i] = [a]
	var qi := 0
	while qi < q.size():
		var c: Vector2i = q[qi]
		qi += 1
		if c == b:
			break
		for s in adj[c]:
			var nb: Vector2i = c + SIDES[s]
			if not prev.has(nb):
				prev[nb] = c
				q.append(nb)
	var out: Array = [b]
	var c := b
	while c != a:
		c = prev[c]
		out.push_front(c)
	return out


# ---- 検証: 鍵を拾いながら進んで、出口とすべての床に届くか ----

static func passable(s: String) -> bool:
	return not WALLISH.contains(s)


static func verify(res: Dictionary, nkeys: int) -> bool:
	var map: Array = res["map"]
	var H := map.size()
	var W := String(map[0]).length()
	var start := Vector2i(-1, -1)
	var exit := Vector2i(-1, -1)
	var total_keys := 0
	for z in H:
		for x in W:
			var s := String(map[z])[x]
			if s == "S":
				start = Vector2i(x, z)
			elif s == "E":
				exit = Vector2i(x, z)
			elif s == "k":
				total_keys += 1
	if start.x < 0 or exit.x < 0 or total_keys != nkeys:
		return false
	var opened: Dictionary = {}
	var keys := 0
	var picked: Dictionary = {}
	var reach: Dictionary = {}
	for guard in 10:
		reach = {start: true}
		var q: Array[Vector2i] = [start]
		var qi := 0
		var doors_seen: Array = []
		while qi < q.size():
			var c: Vector2i = q[qi]
			qi += 1
			for d in SIDES:
				var n: Vector2i = c + d
				if n.x < 0 or n.y < 0 or n.x >= W or n.y >= H or reach.has(n):
					continue
				var s := String(map[n.y])[n.x]
				if not passable(s):
					continue
				if s == "D" and not opened.has(n):
					if not doors_seen.has(n):
						doors_seen.append(n)
					continue
				reach[n] = true
				q.append(n)
		for c in reach:
			if String(map[c.y])[c.x] == "k" and not picked.has(c):
				picked[c] = true
				keys += 1
		if doors_seen.is_empty() or keys <= 0:
			break
		opened[doors_seen[0]] = true
		keys -= 1
	if not reach.has(exit):
		return false
	for z in H:
		for x in W:
			if passable(String(map[z])[x]) and String(map[z])[x] != "D" and not reach.has(Vector2i(x, z)):
				return false
	return true


# テンプレート自体の検証 (開発用): 使う出入口どうしがつながっているか
static func check_templates() -> Array:
	var bad: Array = []
	for nm in TEMPLATES:
		var tpl: Dictionary = TEMPLATES[nm]
		var rows: Array = tpl["rows"]
		var dims := tpl_dims(tpl)
		var want := Vector2i(N, 2 * N + 1) if tpl.get("double", false) else Vector2i(N, N)
		if dims != want:
			bad.append("%s: size %s" % [nm, str(dims)])
			continue
		for row in rows:
			if String(row).length() != dims.x:
				bad.append("%s: row width" % nm)
		if tpl.has("hrow") and (tpl["hrow"] as Array).size() != dims.y:
			bad.append("%s: hrow size" % nm)
		var opens: Array = tpl["open"]
		var a: Vector2i = tpl_open_cell(tpl, opens[0])
		var seen := {a: true}
		var q: Array[Vector2i] = [a]
		var qi := 0
		while qi < q.size():
			var c: Vector2i = q[qi]
			qi += 1
			for d in SIDES:
				var n: Vector2i = c + d
				if n.x < 0 or n.y < 0 or n.x >= dims.x or n.y >= dims.y or seen.has(n):
					continue
				if not passable(String(rows[n.y])[n.x]):
					continue
				seen[n] = true
				q.append(n)
		for s in opens:
			var oc: Vector2i = tpl_open_cell(tpl, s)
			if not passable(String(rows[oc.y])[oc.x]) or not seen.has(oc):
				bad.append("%s: opening %d not connected" % [nm, s])
	return bad
