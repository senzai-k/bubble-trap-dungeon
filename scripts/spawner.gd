extends Node3D
# 敵が沸くスポナー (部屋づくり用): 宙に浮かぶ小さなかごから、一定時間ごとに敵が出てくる。
#  cfg: {"enemy": 敵の記号, "every": 何秒ごとか, "max": このスポナーから同時にいる数, "break": 針で壊せるか}
#  air が true のとき (穴の上) は、浮いて動ける敵だけを出す。

const FX = preload("res://scripts/fx.gd")

const HOVER := 2.7          # かごの高さ
const LEVEL_CAP := 24       # 1 つの部屋で、スポナーから出て同時にいられる敵の合計
const FIRST := 1.5          # 最初の 1 体が出るまで (間隔のほうが短ければ、そちら)
const NEAR := 2.2           # 体が触れそうなほど近くにいる間は、出てこない
const HP := 4
const NAMES := {"s": "泡スライム", "d": "中泡スライム", "m": "シャボン魔導士", "K": "泡吹き蟹", "J": "泡クラゲ",
	"Z": "泡コウモリ", "L": "シャボンの妖精", "r": "泡の竜巻", "w": "泡羊"}
const COLORS := {"s": Color(0.35, 0.95, 0.75), "d": Color(0.25, 0.8, 0.65), "m": Color(0.7, 0.45, 1.0), "K": Color(1.0, 0.5, 0.4),
	"J": Color(1.0, 0.65, 0.95), "Z": Color(0.55, 0.45, 0.8), "L": Color(1.0, 0.8, 0.95), "r": Color(0.55, 0.9, 0.95), "w": Color(1.0, 0.95, 0.85)}

var game
var cfg: Dictionary = {"enemy": "s", "every": 6, "max": 2, "break": true}
var air := false
var hp := HP
var hit_radius := 0.6
var wait := FIRST
var born: Array = []       # このスポナーから出た敵
var spawned_total := 0     # 出した数 (テスト用)
var t := 0.0
var flash := 0.0
var cage: Node3D
var core: MeshInstance3D
var frame_mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("spawner")
	if cfg.get("break", true):
		add_to_group("target")
	var col: Color = COLORS.get(cfg["enemy"], Color.WHITE)
	cage = Node3D.new()
	cage.position.y = HOVER
	add_child(cage)
	# 角の骨組みだけの、立方体のかご
	frame_mat = FX.mat(Color(0.24, 0.2, 0.34) if cfg.get("break", true) else Color(0.85, 0.7, 0.35), 0.5, 0.6, 0.15)
	var half := 0.46
	for a in [-1.0, 1.0]:
		for b in [-1.0, 1.0]:
			FX.mesh(cage, FX.box(Vector3(half * 2.0 + 0.08, 0.08, 0.08)), frame_mat, Vector3(0, a * half, b * half))
			FX.mesh(cage, FX.box(Vector3(0.08, half * 2.0 + 0.08, 0.08)), frame_mat, Vector3(a * half, 0, b * half))
			FX.mesh(cage, FX.box(Vector3(0.08, 0.08, half * 2.0 + 0.08)), frame_mat, Vector3(a * half, b * half, 0))
	core = FX.bubble(0.27, col, 0.75, 0.08)
	(core.material_override as ShaderMaterial).set_shader_parameter("glow", 1.6)
	cage.add_child(core)
	var sign := Label3D.new()
	sign.text = NAMES.get(cfg["enemy"], "")
	sign.font = FX.ui_font()
	sign.font_size = 48
	sign.pixel_size = 0.005
	sign.outline_size = 12
	sign.modulate = col.lerp(Color.WHITE, 0.4)
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.position = Vector3(0, HOVER + 0.8, 0)
	sign.add_to_group("sign3d")
	add_child(sign)
	wait = minf(FIRST, float(cfg["every"]))


func aim_point() -> Vector3:
	return global_position + Vector3(0, HOVER, 0)


# このスポナーから出て、まだいる敵の数
func alive() -> int:
	born = born.filter(func(n) -> bool: return is_instance_valid(n) and not n.is_queued_for_deletion())
	return born.size()


func _room_total() -> int:
	return get_tree().get_nodes_in_group("spawned_foe").filter(func(n: Node) -> bool: return not n.is_queued_for_deletion()).size()


func _process(delta: float) -> void:
	t += delta
	flash = maxf(0.0, flash - delta)
	cage.position.y = HOVER + sin(t * 1.5) * 0.1
	var full := alive() >= int(cfg["max"])
	# もうすぐ出るときは、中の泡が速く回ってふくらむ
	var soon := clampf(1.0 - wait / 1.2, 0.0, 1.0) if not full else 0.0
	cage.rotation.y += delta * (0.7 + soon * 5.0)
	core.scale = Vector3.ONE * (0.27 * (1.0 + soon * 0.45 + sin(t * 6.0) * 0.04))
	frame_mat.emission_energy_multiplier = 0.15 + flash * 12.0
	if full or game.player.frozen:
		wait = maxf(wait, minf(1.2, float(cfg["every"])))
		return
	wait -= delta
	if wait > 0.0:
		return
	var p = game.player
	var d := Vector2(p.global_position.x - global_position.x, p.global_position.z - global_position.z).length()
	if (d < NEAR and not p.captured) or _room_total() >= LEVEL_CAP:
		wait = 0.5
		return
	wait = float(cfg["every"])
	spawn_now()


func spawn_now() -> Node3D:
	var foe: Node3D = game.level.spawn_foe(String(cfg["enemy"]), position, air)
	if foe == null:
		return null
	foe.add_to_group("spawned_foe")
	born.append(foe)
	spawned_total += 1
	FX.pop(game.level, global_position + Vector3(0, 1.4, 0), COLORS.get(cfg["enemy"], Color.WHITE), 0.9)
	game.sfx.play_at("blub", global_position, -2.0)
	return foe


func on_needle(_dir: Vector3) -> void:
	if not cfg.get("break", true):
		return
	hp -= 1
	flash = 0.25
	game.sfx.play_at("hit", aim_point())
	if hp <= 0:
		FX.pop(game.level, aim_point(), COLORS.get(cfg["enemy"], Color.WHITE), 1.2)
		game.sfx.play_at("bigpop", aim_point(), -2.0)
		remove_from_group("target")
		remove_from_group("spawner")
		queue_free()
