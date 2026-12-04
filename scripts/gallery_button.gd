extends Node3D
# ギャラリーの敵の部屋のボタン: 踏むと、上に書かれた敵が部屋に1体出てくる。
#  乗ったまま E を押すと、もう1体ずつ。押せば押すほど出てくる。code = "clear" は「おかたづけ」(呼んだ敵をみんな消す)。

const FX = preload("res://scripts/fx.gd")

const COLORS := {
	"s": Color(0.45, 0.9, 1.0), "m": Color(0.75, 0.45, 1.0), "K": Color(1.0, 0.45, 0.3), "k": Color(1.0, 0.65, 0.45),
	"J": Color(1.0, 0.6, 0.9), "Z": Color(0.55, 0.35, 0.7), "r": Color(0.7, 0.9, 1.0), "L": Color(1.0, 0.75, 0.95),
	"d": Color(0.45, 0.95, 0.75), "w": Color(1.0, 0.95, 0.85),
	"clear": Color(0.9, 0.95, 1.0),
}

var game
var code := "s"
var label := ""
var pressed := false
var top: MeshInstance3D
var top_mat: StandardMaterial3D
var sign_label: Label3D
var count_t := 0.0
var glow := 0.0


func _ready() -> void:
	var col: Color = COLORS.get(code, Color.WHITE)
	var stone := FX.mat(Color(0.4, 0.38, 0.5), 0.6, 0.3)
	FX.mesh(self, FX.cyl(0.95, 1.05, 0.16, 20), stone, Vector3(0, 0.08, 0))
	FX.mesh(self, FX.torus(0.82, 0.95), FX.mat(Color(1.0, 0.85, 0.45), 0.3, 0.8, 0.6), Vector3(0, 0.17, 0), Vector3.ZERO, Vector3(1, 0.3, 1))
	top_mat = FX.mat(col, 0.3, 0.1, 0.8)
	top = FX.mesh(self, FX.cyl(0.7, 0.75, 0.16, 20), top_mat, Vector3(0, 0.24, 0))
	# ボタンの上に浮かぶ小さな見本の泡
	var b := FX.bubble(0.28, col, 0.5, 0.06)
	b.position = Vector3(0, 1.3, 0)
	add_child(b)
	sign_label = game.level._make_sign(position + Vector3(0, 2.5, 0.6), _text(), 0.6)


func _text() -> String:
	if code == "clear":
		return label
	return tr("%s\n(いま %d 体)") % [tr(label), game.level.gallery_count(code)]


func _process(delta: float) -> void:
	var p = game.player
	var pp: Vector3 = p.global_position
	var d := Vector2(pp.x - position.x, pp.z - position.z).length()
	var on: bool = d < 1.0 and pp.y < position.y + 0.9 and not p.frozen and not p.captured
	if on and not pressed:
		pressed = true
		_press()
	elif not on and d > 1.35:
		pressed = false
	if pressed and on:
		game.set_prompt("E : もう1体呼ぶ" if code != "clear" else "E : もう一度おかたづけ")
		if Input.is_action_just_pressed("interact"):
			_press()
	top.position.y = move_toward(top.position.y, 0.15 if pressed else 0.24, delta * 2.0)
	glow = maxf(0.0, glow - delta * 3.0)
	top_mat.emission_energy_multiplier = 0.8 + glow * 4.0
	count_t -= delta
	if count_t <= 0.0:
		count_t = 0.3
		sign_label.text = _text()


func _press() -> void:
	glow = 1.0
	game.sfx.play("click")
	if code == "clear":
		game.level.gallery_clear()
	else:
		game.level.gallery_spawn(code)
	count_t = 0.0
