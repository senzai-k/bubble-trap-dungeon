extends Node3D
# 飾り (部屋づくり・ゲームオーバーの部屋で使う。当たり判定も効果もない)
#   kind "cluster" 飾りの泡の群れ / "big" 大きな飾り泡 / "lamp" 灯りの泡 / "bed" 泡のクッション

const FX = preload("res://scripts/fx.gd")
const TINTS := [Color(1.0, 0.76, 0.92), Color(0.74, 0.88, 1.0), Color(0.82, 1.0, 0.9), Color(0.9, 0.82, 1.0), Color(1.0, 0.94, 0.76), Color.WHITE]

var game
var kind := "cluster"
var t := 0.0
var bits: Array = []        # {node, at, size, ph, amp, speed}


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
	set_process(not bits.is_empty())


func _add_bit(rng: RandomNumberGenerator, at: Vector3, size: float, tint: float, amp: float) -> void:
	var b := FX.bubble(size, TINTS[rng.randi() % TINTS.size()], tint, 0.05)
	b.position = at
	add_child(b)
	bits.append({"node": b, "at": at, "size": size, "ph": rng.randf() * TAU, "amp": amp, "speed": rng.randf_range(0.6, 1.4)})


func _process(delta: float) -> void:
	t += delta
	for e in bits:
		var node: MeshInstance3D = e["node"]
		var ph: float = e["ph"]
		var sp: float = e["speed"]
		var amp: float = e["amp"]
		node.position = (e["at"] as Vector3) + Vector3(sin(t * 0.7 * sp + ph) * amp * 0.6, sin(t * sp + ph * 2.0) * amp, cos(t * 0.6 * sp + ph) * amp * 0.6)
		var w := sin(t * 1.8 * sp + ph) * 0.04
		node.scale = Vector3(1.0 + w, 1.0 - w, 1.0 + w) * float(e["size"])
