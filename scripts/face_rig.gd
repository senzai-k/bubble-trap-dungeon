extends RefCounted
# 読み込んだキャラクターの表情を動かす。
#  MMD (.pmx) : 頂点モーフ・材質モーフ・グループモーフ (ボーンモーフと UV モーフは動かさない)
#  VRM        : VRM の「表情」(expressions / blendShapeGroups)
#  glb / gltf : メッシュのシェイプキー (名前がそのまま表情になる)
#  使い方: list() で名前の一覧、set_weights({名前: 0〜1}) で反映する。

# 分類 (MMD のモーフの欄と同じ番号)
const GROUP_BROW := 1
const GROUP_EYE := 2
const GROUP_MOUTH := 3
const GROUP_OTHER := 4

# まばたきに使う名前 (上から順に探す)
const BLINK_NAMES := ["まばたき", "blink", "Blink", "瞬き", "eyeBlink"]

var entries: Array = []        # [{name, group}]
var by_name: Dictionary = {}   # 名前 -> 番号 (entries と同じ並び)
var weights: Dictionary = {}   # いま反映している値

# ---- MMD ----
var pmx_morphs: Array = []     # PMX のモーフ全部 [{name, group, type, ids, offs, subs, mats}] (番号で参照される)
var pmx_index: Array = []      # entries の番号 -> pmx_morphs の番号
var face_mi: MeshInstance3D    # 表情で動く材質だけを集めたメッシュ
var surfaces: Array = []       # {arrays, ids (もとの頂点番号 -> この面の中の番号), material, mat_index, base (材質の色), outline}
var built: Array = []          # いまメッシュに入っている頂点モーフ (pmx_morphs の番号)。この並びがブレンドシェイプの並び

# ---- glTF / VRM ----
var binds: Array = []          # entries の番号 -> [[MeshInstance3D, ブレンドシェイプ番号, 強さ]]


func is_empty() -> bool:
	return entries.is_empty()


func names() -> Array:
	return entries.map(func(e: Dictionary) -> String: return e["name"])


func has(nm: String) -> bool:
	return by_name.has(nm)


func group_of(nm: String) -> int:
	return int(entries[by_name[nm]]["group"]) if by_name.has(nm) else GROUP_OTHER


func blink_name() -> String:
	for n in BLINK_NAMES:
		if by_name.has(n):
			return n
	for e in entries:
		var low := String(e["name"]).to_lower()
		if low == "blink" or low.ends_with("_blink") or low.ends_with(".blink"):
			return e["name"]
	return ""


func _add_entry(nm: String, group: int) -> bool:
	if nm == "" or by_name.has(nm):
		return false
	by_name[nm] = entries.size()
	entries.append({"name": nm, "group": group})
	return true


# ---- MMD の組み立て ----

# モーフ 1 つが、このしくみで動かせるか (グループは、中に動かせるものがあれば)
func _pmx_usable(i: int, depth: int = 0) -> bool:
	var m: Dictionary = pmx_morphs[i]
	match m["type"]:
		"vertex":
			return not (m["ids"] as PackedInt32Array).is_empty()
		"material":
			return not (m["mats"] as Array).is_empty()
		"group":
			if depth > 2:
				return false
			for s in m["subs"]:
				var k: int = s[0]
				if k >= 0 and k < pmx_morphs.size() and k != i and _pmx_usable(k, depth + 1):
					return true
	return false


func finish_pmx() -> void:
	for i in pmx_morphs.size():
		if _pmx_usable(i):
			var g: int = pmx_morphs[i]["group"]
			if _add_entry(pmx_morphs[i]["name"], g if g >= 1 and g <= 4 else GROUP_OTHER):
				pmx_index.append(i)


# グループを開いて、{pmx_morphs の番号: 強さ} にする
func _expand(i: int, w: float, verts: Dictionary, mats: Dictionary, depth: int = 0) -> void:
	var m: Dictionary = pmx_morphs[i]
	match m["type"]:
		"vertex":
			verts[i] = float(verts.get(i, 0.0)) + w
		"material":
			mats[i] = float(mats.get(i, 0.0)) + w
		"group":
			if depth > 2:
				return
			for s in m["subs"]:
				var k: int = s[0]
				if k >= 0 and k < pmx_morphs.size() and k != i:
					_expand(k, w * float(s[1]), verts, mats, depth + 1)


# この名前の表情を使えるように、メッシュにブレンドシェイプを用意する (足りないときだけ作り直す)
func prepare(use: Array) -> void:
	if face_mi == null:
		return
	var verts := {}
	var mats := {}
	for nm in use:
		if by_name.has(nm):
			_expand(pmx_index[by_name[nm]], 1.0, verts, mats)
	var missing := false
	for k in verts:
		if not built.has(k):
			missing = true
	if not missing and face_mi.mesh != null:
		return
	for k in verts:
		if not built.has(k):
			built.append(k)
	_build_mesh()
	_apply()


func _build_mesh() -> void:
	var mesh := ArrayMesh.new()
	# 「正規化」の形式: ブレンドシェイプには、動かしたあとの頂点をそのまま入れる
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	for k in built:
		mesh.add_blend_shape("m%d" % k)
	for s in surfaces:
		var arrays: Array = s["arrays"]
		var base: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var ids: Dictionary = s["ids"]
		var shapes: Array = []
		for k in built:
			var m: Dictionary = pmx_morphs[k]
			var moved := base.duplicate()
			var mids: PackedInt32Array = m["ids"]
			var offs: PackedVector3Array = m["offs"]
			for q in mids.size():
				var local = ids.get(mids[q])
				if local != null:
					moved[local] += offs[q]
			var shape: Array = []
			shape.resize(Mesh.ARRAY_MAX)
			shape[Mesh.ARRAY_VERTEX] = moved
			shape[Mesh.ARRAY_NORMAL] = arrays[Mesh.ARRAY_NORMAL]
			shapes.append(shape)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, shapes)
		mesh.surface_set_material(mesh.get_surface_count() - 1, s["material"])
	face_mi.mesh = mesh


# ---- 値を反映する ----

func set_weights(w: Dictionary) -> void:
	weights = w.duplicate()
	if face_mi != null:
		var need: Array = []
		for nm in weights:
			if float(weights[nm]) > 0.001:
				need.append(nm)
		prepare(need)
	_apply()


func _apply() -> void:
	if face_mi != null:
		_apply_pmx()
	else:
		_apply_binds()


func _apply_pmx() -> void:
	var verts := {}
	var mats := {}
	for nm in weights:
		if by_name.has(nm) and absf(float(weights[nm])) > 0.0001:
			_expand(pmx_index[by_name[nm]], float(weights[nm]), verts, mats)
	if face_mi.mesh != null:
		for q in built.size():
			face_mi.set_blend_shape_value(q, clampf(float(verts.get(built[q], 0.0)), 0.0, 1.0))
	# 材質モーフ: もとの色に、かけ算 → たし算の順で足していく
	var mul := {}
	var add := {}
	for k in mats:
		var w := clampf(float(mats[k]), 0.0, 1.0)
		for e in pmx_morphs[k]["mats"]:
			var mi: int = e["mat"]
			var c: Color = e["color"]
			if e["op"] == 0:
				var cur: Color = mul.get(mi, Color(1, 1, 1, 1))
				mul[mi] = cur * Color(lerpf(1.0, c.r, w), lerpf(1.0, c.g, w), lerpf(1.0, c.b, w), lerpf(1.0, c.a, w))
			else:
				var cur2: Color = add.get(mi, Color(0, 0, 0, 0))
				add[mi] = cur2 + Color(c.r * w, c.g * w, c.b * w, c.a * w)
	for s in surfaces:
		var mi: int = s["mat_index"]
		var base: Color = s["base"]
		var m: Color = mul.get(mi, Color(1, 1, 1, 1))
		var a: Color = add.get(mi, Color(0, 0, 0, 0))
		# MMD の「全部の材質」(-1) への指定
		var m2: Color = mul.get(-1, Color(1, 1, 1, 1))
		var a2: Color = add.get(-1, Color(0, 0, 0, 0))
		var col: Color = base * m * m2 + a + a2
		col = Color(clampf(col.r, 0.0, 1.0), clampf(col.g, 0.0, 1.0), clampf(col.b, 0.0, 1.0), clampf(col.a, 0.0, 1.0))
		var mat: StandardMaterial3D = s["material"]
		mat.albedo_color = col
		# 見えていない材質は、輪郭線も出さない
		mat.next_pass = s["outline"] if col.a > 0.5 else null


func _apply_binds() -> void:
	var sum := {}   # [MeshInstance3D, 番号] -> 値
	for i in entries.size():
		var w := float(weights.get(entries[i]["name"], 0.0))
		for b in binds[i]:
			var key := [b[0], b[1]]
			sum[key] = float(sum.get(key, 0.0)) + w * float(b[2])
	for key in sum:
		var mi: MeshInstance3D = key[0]
		if is_instance_valid(mi):
			mi.set_blend_shape_value(int(key[1]), clampf(float(sum[key]), 0.0, 1.0))


# ---- glTF / VRM の組み立て ----

static func from_gltf(scene: Node, js: Dictionary) -> RefCounted:
	var rig: RefCounted = load("res://scripts/face_rig.gd").new()
	var meshes: Array = []
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh != null and mi.get_blend_shape_count() > 0:
			meshes.append(mi)
	if meshes.is_empty():
		return rig
	var nodes: Array = js.get("nodes", [])
	var ext: Dictionary = js.get("extensions", {})
	# VRM 0.x
	if ext.has("VRM"):
		for g in ext["VRM"].get("blendShapeMaster", {}).get("blendShapeGroups", []):
			var list: Array = []
			for b in g.get("binds", []):
				var mesh_i := int(b.get("mesh", -1))
				for ni in nodes.size():
					if int(nodes[ni].get("mesh", -2)) == mesh_i:
						rig._bind_to(meshes, String(nodes[ni].get("name", "")), int(b.get("index", -1)), float(b.get("weight", 100.0)) / 100.0, list)
			var nm := String(g.get("name", g.get("presetName", "")))
			if not list.is_empty() and rig._add_entry(nm, _preset_group(String(g.get("presetName", nm)))):
				rig.binds.append(list)
	# VRM 1.0
	if ext.has("VRMC_vrm"):
		var ex: Dictionary = ext["VRMC_vrm"].get("expressions", {})
		for part in ["preset", "custom"]:
			var set_: Dictionary = ex.get(part, {})
			for nm in set_:
				var list: Array = []
				for b in set_[nm].get("morphTargetBinds", []):
					var ni := int(b.get("node", -1))
					if ni >= 0 and ni < nodes.size():
						rig._bind_to(meshes, String(nodes[ni].get("name", "")), int(b.get("index", -1)), float(b.get("weight", 1.0)), list)
				if not list.is_empty() and rig._add_entry(String(nm), _preset_group(String(nm))):
					rig.binds.append(list)
	if not rig.entries.is_empty():
		return rig
	# 表情の指定がないモデル: シェイプキーの名前をそのまま使う (同じ名前はまとめて動かす)
	for mi in meshes:
		for i in (mi as MeshInstance3D).get_blend_shape_count():
			var nm := String(((mi as MeshInstance3D).mesh as ArrayMesh).get_blend_shape_name(i))
			if not rig.by_name.has(nm):
				if rig._add_entry(nm, _preset_group(nm)):
					rig.binds.append([])
			if rig.by_name.has(nm):
				rig.binds[rig.by_name[nm]].append([mi, i, 1.0])
	return rig


# ノード名と同じ MeshInstance3D の index 番のシェイプキーを、list に足す
func _bind_to(meshes: Array, node_name: String, index: int, weight: float, list: Array) -> void:
	var want := node_name.validate_node_name()
	for mi in meshes:
		var m := mi as MeshInstance3D
		if (String(m.name) == want or String(m.name) == node_name or (m.get_parent() != null and String(m.get_parent().name) == want)) \
				and index >= 0 and index < m.get_blend_shape_count():
			list.append([m, index, weight])


static func _preset_group(nm: String) -> int:
	var low := nm.to_lower()
	if low.contains("brow") or nm.contains("眉"):
		return GROUP_BROW
	if low.contains("blink") or low.contains("eye") or low.begins_with("look") or nm.contains("目") or nm.contains("瞳"):
		return GROUP_EYE
	if low in ["a", "i", "u", "e", "o", "aa", "ih", "ou", "ee", "oh"] or low.contains("mouth") or low.contains("mth") or nm.contains("口"):
		return GROUP_MOUTH
	return GROUP_OTHER
