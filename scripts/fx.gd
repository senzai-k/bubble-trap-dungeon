extends RefCounted
# 共通ヘルパー: シャボン玉メッシュ、マテリアル、破裂エフェクト

const BUBBLE_SHADER = preload("res://shaders/bubble.gdshader")

# シャボン玉の種類ごとの色
const KINDS := {
	"capture": {"color": Color(0.85, 0.95, 1.0), "tint": 0.1},
	"bind": {"color": Color(0.45, 0.9, 1.0), "tint": 0.5},
	"heavy": {"color": Color(0.2, 0.35, 1.0), "tint": 0.65},
	"confuse": {"color": Color(1.0, 0.4, 0.75), "tint": 0.65},
	"float": {"color": Color(0.4, 1.0, 0.5), "tint": 0.65},
	"blind": {"color": Color(1.0, 1.0, 1.0), "tint": 0.75},
	"shrink": {"color": Color(0.7, 0.35, 1.0), "tint": 0.65},
	"return": {"color": Color(1.0, 0.55, 0.12), "tint": 0.6},
	"bounce": {"color": Color(1.0, 0.93, 0.2), "tint": 0.6},
	"hiccup": {"color": Color(1.0, 0.22, 0.22), "tint": 0.6},
	"dark": {"color": Color(0.16, 0.06, 0.26), "tint": 0.85},
	"rainbow": {"color": Color(1.0, 1.0, 1.0), "tint": 0.0},
	"allure": {"color": Color(1.0, 0.78, 0.93), "tint": 0.75},
	"sticky": {"color": Color(0.98, 0.9, 0.62), "tint": 0.8},
	"hypno": {"color": Color(0.58, 0.6, 1.0), "tint": 0.75},
	# 偽宝箱のフーセンガム (呪い) と、泡羊の眠気シャボン。どちらも効果つきシャボン玉の全種類 (EFFECT_KINDS) には入れない
	"gum": {"color": Color(1.0, 0.55, 0.78), "tint": 0.7},
	"sleepy": {"color": Color(0.6, 0.95, 0.86), "tint": 0.7},
}

# 効果つきシャボン玉の全種類 (虹色のシャボン玉はこの中からランダム)
const EFFECT_KINDS := ["capture", "bind", "heavy", "confuse", "float", "blind", "shrink", "return", "bounce", "hiccup", "dark", "allure", "sticky", "hypno"]

# 画面の文字のフォント。Windows などは OS の日本語フォント、ブラウザ版は同梱のフォント (fonts/)
const WEB_FONT := "res://fonts/NotoSansJP-Bold-subset.ttf"
static var _ui_font: Font


static func ui_font() -> Font:
	if _ui_font == null:
		if OS.has_feature("web"):
			_ui_font = load(WEB_FONT)
		else:
			var f := SystemFont.new()
			f.font_names = PackedStringArray(["Yu Gothic UI", "Meiryo UI", "Meiryo", "MS Gothic", "Noto Sans CJK JP", "sans-serif"])
			f.font_weight = 700
			_ui_font = f
	return _ui_font


static var _unit_sphere: SphereMesh
static var _small_sphere: SphereMesh
static var _pop_mats: Dictionary = {}


static func unit_sphere() -> SphereMesh:
	if _unit_sphere == null:
		_unit_sphere = SphereMesh.new()
		_unit_sphere.radius = 1.0
		_unit_sphere.height = 2.0
		_unit_sphere.radial_segments = 32
		_unit_sphere.rings = 16
	return _unit_sphere


static func kind_color(kind: String) -> Color:
	if KINDS.has(kind):
		return KINDS[kind]["color"]
	return Color.WHITE


static func bubble_mat(tint: Color, tint_amount: float = 0.3, wobble: float = 0.04) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = BUBBLE_SHADER
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("tint_amount", tint_amount)
	m.set_shader_parameter("wobble", wobble)
	m.set_shader_parameter("phase", randf() * 10.0)
	return m


static func bubble(radius: float, tint: Color, tint_amount: float = 0.3, wobble: float = 0.04) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = unit_sphere()
	mi.material_override = bubble_mat(tint, tint_amount, wobble)
	mi.scale = Vector3.ONE * radius
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func kind_bubble(kind: String, radius: float, hard: bool = false) -> MeshInstance3D:
	var info: Dictionary = KINDS.get(kind, KINDS["capture"])
	var b := bubble(radius, info["color"], info["tint"])
	var m: ShaderMaterial = b.material_override
	if kind == "rainbow":
		m.set_shader_parameter("rainbow", 1.0)
		m.set_shader_parameter("glow", 1.4)
	elif kind == "allure":
		# 泡魅了: きらきらと甘く光る桃色の泡
		m.set_shader_parameter("glow", 1.8)
	elif kind == "sticky":
		# 粘着泡: ぶよぶよと揺れる、とろりと濁ったクリーム色の泡
		m.set_shader_parameter("wobble", 0.12)
	elif kind == "hypno":
		# 催眠泡: ぼんやりと明滅する藤色の泡
		m.set_shader_parameter("glow", 1.5)
		m.set_shader_parameter("wobble", 0.07)
	if hard:
		set_hard(m)
	return b


# 割れないシャボン玉 (金色の縞と厚い膜)
static func set_hard(m: ShaderMaterial) -> void:
	m.set_shader_parameter("hard", 1.0)
	m.set_shader_parameter("alpha_base", 0.16)


static func mat(color: Color, rough: float = 0.8, metal: float = 0.0, emit: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = Color(color.r, color.g, color.b)
		m.emission_energy_multiplier = emit
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


static func mesh(parent: Node, m: Mesh, material: Material, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func sphere(r: float, segs: int = 16) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = segs
	m.rings = maxi(4, segs / 2)
	return m


static func capsule(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	m.radial_segments = 12
	m.rings = 4
	return m


static func box(s: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = s
	return m


static func cyl(top: float, bottom: float, h: float, segs: int = 16) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = segs
	m.rings = 1
	return m


static func torus(inner: float, outer: float) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = inner
	m.outer_radius = outer
	m.rings = 24
	m.ring_segments = 10
	return m


static func _pop_mat(tint: Color) -> StandardMaterial3D:
	var key := tint.to_html()
	if _pop_mats.has(key):
		return _pop_mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var c := tint.lerp(Color.WHITE, 0.55)
	c.a = 0.8
	m.albedo_color = c
	_pop_mats[key] = m
	return m


# 泡の魔女の姿 (本物と分身で共用)
static func witch_figure(parent: Node3D, robe_mat: Material, alpha: float = 1.0) -> void:
	var dark := mat(Color(0.3, 0.15, 0.5, alpha), 0.6, 0.0, 0.15)
	var gold := mat(Color(1.0, 0.85, 0.4, alpha), 0.3, 0.8, 0.8)
	var skin := mat(Color(0.95, 0.9, 1.0, alpha), 0.6)
	mesh(parent, cyl(0.15, 0.6, 1.25, 16), robe_mat, Vector3(0, 0.62, 0))
	mesh(parent, cyl(0.3, 0.75, 0.5, 16), dark, Vector3(0, 0.25, 0))
	mesh(parent, torus(0.6, 0.76), gold, Vector3(0, 0.02, 0), Vector3.ZERO, Vector3(1, 0.4, 1))
	mesh(parent, sphere(0.23, 14), skin, Vector3(0, 1.42, 0))
	mesh(parent, sphere(0.27, 14), dark, Vector3(0, 1.46, 0.06))
	mesh(parent, cyl(0.6, 0.6, 0.04, 18), dark, Vector3(0, 1.6, 0))
	mesh(parent, cyl(0.0, 0.33, 0.8, 14), dark, Vector3(0, 2.0, 0))
	mesh(parent, torus(0.3, 0.37), gold, Vector3(0, 1.65, 0), Vector3.ZERO, Vector3(1, 1.2, 1))
	var eye := mat(Color(0.5, 1.0, 1.0), 0.3, 0.0, 5.0)
	mesh(parent, sphere(0.04, 8), eye, Vector3(0.085, 1.44, -0.21))
	mesh(parent, sphere(0.04, 8), eye, Vector3(-0.085, 1.44, -0.21))
	mesh(parent, cyl(0.03, 0.03, 1.5, 6), gold, Vector3(0.55, 1.0, -0.25))
	mesh(parent, torus(0.2, 0.27), gold, Vector3(0.55, 1.95, -0.25), Vector3(PI * 0.5, 0, 0))
	var wb := bubble(0.2, Color(1.0, 0.8, 1.0), 0.3, 0.08)
	wb.position = Vector3(0.55, 1.95, -0.25)
	parent.add_child(wb)


# シャボン玉がはじけるエフェクト
static func pop(parent: Node, pos: Vector3, tint: Color, radius: float) -> void:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	if _small_sphere == null:
		_small_sphere = sphere(0.06, 8)
	var p := CPUParticles3D.new()
	p.mesh = _small_sphere
	p.material_override = _pop_mat(tint)
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = clampi(int(10.0 + radius * 12.0), 8, 36)
	p.lifetime = 0.55
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = maxf(0.05, radius * 0.8)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 1.0 + radius
	p.initial_velocity_max = 2.5 + radius * 2.5
	p.gravity = Vector3(0, -4.0, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.8
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)
	# 膜がふくらんで消えるリング
	var ring := bubble(radius, tint, 0.3, 0.0)
	parent.add_child(ring)
	ring.global_position = pos
	var rm: ShaderMaterial = ring.material_override
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * radius * 1.45, 0.16)
	tw.tween_method(func(a: float) -> void: rm.set_shader_parameter("alpha_mul", a), 1.0, 0.0, 0.16)
	tw.chain().tween_callback(ring.queue_free)
