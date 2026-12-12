extends Node3D
# 飾り (部屋づくり・ゲームオーバーの部屋で使う。当たり判定も効果もない)
#   kind "cluster" 飾りの泡の群れ / "big" 大きな飾り泡 / "lamp" 灯りの泡 / "bed" 泡のクッション
#        "egg" 竜の卵 / "bars" 牢の柵 / "tentacle" ゆれる触手 (ボス別のゲームオーバーの部屋の飾り)

const FX = preload("res://scripts/fx.gd")
const TINTS := [Color(1.0, 0.76, 0.92), Color(0.74, 0.88, 1.0), Color(0.82, 1.0, 0.9), Color(0.9, 0.82, 1.0), Color(1.0, 0.94, 0.76), Color.WHITE]

var game
var kind := "cluster"
var t := 0.0
var bits: Array = []        # {node, at, size, ph, amp, speed}
var segs: Array = []        # 触手の節 {node, i}
var tent_ph := 0.0


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(position.x * 131.0 + position.z * 977.0) + kind.hash()
	t = rng.randf() * 10.0
	match kind:
		"cluster":
			for i in 9:
				var r := rng.randf_range(0.1, 0.36)
				_add_bit(rng, Vector3(rng.randf_range(-1.4, 1.4), rng.randf_range(0.3, 3.2), rng.randf_range(-1.4, 1.4)), r, 0.35, 0.18)
		"big":
			_add_bit(rng, Vector3(0, 1.9, 0), 1.25, 0.28, 0.22)
			for i in 4:
				_add_bit(rng, Vector3(rng.randf_range(-1.5, 1.5), rng.randf_range(0.3, 0.9), rng.randf_range(-1.5, 1.5)), rng.randf_range(0.14, 0.34), 0.35, 0.1)
		"lamp":
			var glow := FX.mat(Color(1.0, 0.93, 0.72), 0.3, 0.0, 3.2)
			FX.mesh(self, FX.cyl(0.05, 0.09, 1.7, 8), FX.mat(Color(0.75, 0.7, 0.9), 0.5, 0.3), Vector3(0, 0.85, 0))
			FX.mesh(self, FX.sphere(0.26, 14), glow, Vector3(0, 1.95, 0))
			_add_bit(rng, Vector3(0, 1.95, 0), 0.5, 0.3, 0.02)
			var light := OmniLight3D.new()
			light.add_to_group("scene_light")
			light.light_color = Color(1.0, 0.88, 0.7)
			light.light_energy = 1.6
			light.omni_range = 8.0
			light.shadow_enabled = false
			light.position = Vector3(0, 2.0, 0)
			add_child(light)
		"bed":
			# マスいっぱいに、虹色のやわらかい泡をふんわり敷きつめる (下の層は半分うまった平たい泡、上は小さな泡)
			for i in 14:
				var r := rng.randf_range(0.42, 0.7)
				var b := FX.bubble(1.0, TINTS[rng.randi() % TINTS.size()], 0.42, 0.03)
				b.position = Vector3(rng.randf_range(-1.55, 1.55), rng.randf_range(0.02, 0.1), rng.randf_range(-1.55, 1.55))
				b.scale = Vector3(r, r * 0.46, r)
				add_child(b)
			for i in 18:
				_add_bit(rng, Vector3(rng.randf_range(-1.75, 1.75), rng.randf_range(0.1, 0.38), rng.randf_range(-1.75, 1.75)), rng.randf_range(0.1, 0.27), 0.4, 0.03)
		"egg":
			# 泡の巣の卵: 大きな卵 1 つと、小さな卵 2 つ。まわりを薄い泡がつつむ
			var shell := FX.mat(Color(0.96, 0.9, 0.74), 0.55, 0.0, 0.1)
			var spot := FX.mat(Color(0.82, 0.6, 0.5), 0.6)
			var eggs: Array = [[Vector3(0, 0.78, 0), 0.72], [Vector3(-1.05, 0.46, 0.6), 0.46], [Vector3(0.95, 0.42, -0.7), 0.42]]
			for e in eggs:
				var er: float = e[1]
				FX.mesh(self, FX.sphere(er, 16), shell, e[0], Vector3.ZERO, Vector3(0.82, 1.12, 0.82))
				for k in 3:
					var a := rng.randf() * TAU
					FX.mesh(self, FX.sphere(er * 0.16, 6), spot, (e[0] as Vector3) + Vector3(cos(a) * er * 0.7, rng.randf_range(-0.1, 0.4) * er, sin(a) * er * 0.7), Vector3.ZERO, Vector3(1, 0.5, 1))
			var film := FX.bubble(1.05, Color(1.0, 0.92, 0.8), 0.25, 0.03)
			film.position = Vector3(0, 0.8, 0)
			add_child(film)
			_add_bit(rng, Vector3(0.5, 1.9, 0.3), 0.18, 0.35, 0.12)
		"bars":
			# 牢の柵: マスのふちにそって、鉄の柱と横木を並べる (見た目だけ)
			var iron := FX.mat(Color(0.34, 0.34, 0.4), 0.5, 0.8, 0.0)
			var posts := [-1.5, 0.0, 1.5]
			for ix in posts:
				for iz in posts:
					if absf(ix) < 0.1 and absf(iz) < 0.1:
						continue
					FX.mesh(self, FX.cyl(0.07, 0.07, 3.2, 8), iron, Vector3(ix, 1.6, iz))
			for yy in [0.25, 2.9]:
				FX.mesh(self, FX.cyl(0.05, 0.05, 3.1, 8), iron, Vector3(0, yy, 1.5), Vector3(0, 0, PI * 0.5))
				FX.mesh(self, FX.cyl(0.05, 0.05, 3.1, 8), iron, Vector3(0, yy, -1.5), Vector3(0, 0, PI * 0.5))
				FX.mesh(self, FX.cyl(0.05, 0.05, 3.1, 8), iron, Vector3(1.5, yy, 0), Vector3(PI * 0.5, 0, 0))
				FX.mesh(self, FX.cyl(0.05, 0.05, 3.1, 8), iron, Vector3(-1.5, yy, 0), Vector3(PI * 0.5, 0, 0))
		"tentacle":
			# 虹色の触手: 根もとから先へ細くなり、ゆらゆらゆれる
			tent_ph = rng.randf() * TAU
			for i in 8:
				var u := float(i) / 7.0
				var col := Color.from_hsv(fmod(0.78 + u * 0.25, 1.0), 0.45, 0.95)
				var mat := FX.mat(col, 0.35, 0.0, 0.35)
				var m := FX.mesh(self, FX.sphere(lerpf(0.5, 0.13, u), 10), mat, Vector3(0, 0.3 + float(i) * 0.5, 0))
				segs.append({"node": m, "i": i})
				if i > 1 and i % 2 == 0:
					var cup := FX.mesh(self, FX.sphere(0.08, 6), FX.mat(Color(1.0, 0.85, 0.95), 0.4), Vector3(0, 0, 0))
					segs.append({"node": cup, "i": i, "cup": true})
	set_process(not bits.is_empty() or not segs.is_empty())


func _add_bit(rng: RandomNumberGenerator, at: Vector3, size: float, tint: float, amp: float) -> void:
	var b := FX.bubble(size, TINTS[rng.randi() % TINTS.size()], tint, 0.05)
	b.position = at
	add_child(b)
	bits.append({"node": b, "at": at, "size": size, "ph": rng.randf() * TAU, "amp": amp, "speed": rng.randf_range(0.6, 1.4)})


func _process(delta: float) -> void:
	t += delta
	for sg in segs:
		var i: int = sg["i"]
		var sway := float(i) * float(i) * 0.012
		var node: Node3D = sg["node"]
		var at := Vector3(sin(t * 1.1 + tent_ph + float(i) * 0.55) * sway * 4.0, 0.3 + float(i) * 0.5, cos(t * 0.9 + tent_ph + float(i) * 0.5) * sway * 3.0)
		if sg.get("cup", false):
			at += Vector3(0.16, 0.0, 0.0)
		node.position = at
	for e in bits:
		var node: MeshInstance3D = e["node"]
		var ph: float = e["ph"]
		var sp: float = e["speed"]
		var amp: float = e["amp"]
		node.position = (e["at"] as Vector3) + Vector3(sin(t * 0.7 * sp + ph) * amp * 0.6, sin(t * sp + ph * 2.0) * amp, cos(t * 0.6 * sp + ph) * amp * 0.6)
		var w := sin(t * 1.8 * sp + ph) * 0.04
		node.scale = Vector3(1.0 + w, 1.0 - w, 1.0 + w) * float(e["size"])
