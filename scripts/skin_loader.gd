extends RefCounted
# 好きなキャラクターの 3D モデルを、ゲーム中に読み込んでプレイヤーの見た目にする
#  対応: MMD の .pmx (直接読み込み) / VRM (.vrm) / glTF (.glb .gltf)
#  置き場所: プロジェクトフォルダ (またはゲームの exe と同じ場所) の skins フォルダ。
#            MMD モデルはテクスチャ画像ごとフォルダのまま入れてよい (2階層下まで探す)。
#  手足は「右腕・左腕・右足・左足」(VRM は humanoid の情報、glb はボーン名から推測) を動かす。
#  表情 (MMD のモーフ / VRM の表情 / シェイプキー) は face_rig.gd で動かす。

const FaceRig = preload("res://scripts/face_rig.gd")
const TARGET_H := 1.62      # 読み込んだモデルをこの身長 (m) にそろえる
const EXTS := ["pmx", "vrm", "glb", "gltf"]
const LIMBS := ["arm_r", "arm_l", "leg_r", "leg_l"]


# ---- skins フォルダ ----

# ブラウザ版はパソコンのフォルダを見られないので、ドロップされたモデルをブラウザの保存領域 (user://skins) にコピーして使う
const WEB_DIR := "user://skins"


static func skin_dirs() -> Array:
	var cands: Array = [ProjectSettings.globalize_path("res://skins"), OS.get_executable_path().get_base_dir().path_join("skins")]
	if OS.has_feature("web"):
		cands = [ProjectSettings.globalize_path(WEB_DIR)]
	var out: Array = []
	for d in cands:
		var dd := String(d).simplify_path()
		if not out.has(dd) and DirAccess.dir_exists_absolute(dd):
			out.append(dd)
	return out


static func list_skins() -> Array:
	var out: Array = []
	# ブラウザ版はドロップしたものを 1 つずつフォルダに分けて入れるので、1 階層深くまで探す
	var max_depth := 3 if OS.has_feature("web") else 2
	for d in skin_dirs():
		_scan(d, 0, out, max_depth)
	out.sort()
	return out


static func _scan(dir: String, depth: int, out: Array, max_depth: int = 2) -> void:
	var da := DirAccess.open(dir)
	if da == null:
		return
	for f in da.get_files():
		if EXTS.has(f.get_extension().to_lower()):
			out.append(dir.path_join(f))
	if depth < max_depth:
		for sub in da.get_directories():
			_scan(dir.path_join(sub), depth + 1, out, max_depth)


# ---- ブラウザ版: ドロップされたファイルを取り込む ----
# files: ドロップされたファイルやフォルダ (ブラウザが一時的な場所に置いたもの。呼び出しが終わると消される)
# 戻り値: {"models": [取り込んだモデルのパス], "error": String}
#  フォルダ・zip はそれぞれ 1 つのフォルダに、ばらばらのファイルはまとめて 1 つのフォルダに入れる。同じ名前があれば入れ替える
static func import_dropped(files: PackedStringArray) -> Dictionary:
	var root := ProjectSettings.globalize_path(WEB_DIR)
	DirAccess.make_dir_recursive_absolute(root)
	var models: Array = []
	var err := ""
	var loose: Array = []
	for f in files:
		var src := String(f).trim_suffix("/")
		if DirAccess.dir_exists_absolute(src):
			var dst := _fresh_dir(root, src.get_file())
			_copy_dir(src, dst, 0)
			_scan(dst, 0, models)
		elif src.get_extension().to_lower() == "zip":
			var dst := _fresh_dir(root, src.get_file().get_basename())
			var e := _unzip(src, dst)
			if e != "":
				err = e
			_scan(dst, 0, models)
		else:
			loose.append(src)
	if not loose.is_empty():
		# テクスチャ画像といっしょに複数選んで落とした場合も、同じフォルダに入れる
		var name := ""
		for f in loose:
			if EXTS.has(String(f).get_extension().to_lower()):
				name = String(f).get_file().get_basename()
				break
		if name != "":
			var dst := _fresh_dir(root, name)
			for f in loose:
				DirAccess.copy_absolute(f, dst.path_join(String(f).get_file()))
			_scan(dst, 0, models)
	models.sort()
	return {"models": models, "error": err}


# 取り込んだモデルを消す (そのモデルが入っているフォルダごと)
static func remove_imported(path: String) -> void:
	var root := ProjectSettings.globalize_path(WEB_DIR)
	if not path.begins_with(root + "/"):
		return
	var top := path.substr(root.length() + 1).split("/")[0]
	var p := root.path_join(top)
	if DirAccess.dir_exists_absolute(p):
		_remove_dir(p)
	else:
		DirAccess.remove_absolute(p)


static func _fresh_dir(root: String, name: String) -> String:
	if name.strip_edges() == "" or name.begins_with("."):
		name = "model"
	var dst := root.path_join(name.validate_filename())
	if DirAccess.dir_exists_absolute(dst):
		_remove_dir(dst)
	DirAccess.make_dir_recursive_absolute(dst)
	return dst


static func _copy_dir(src: String, dst: String, depth: int) -> void:
	DirAccess.make_dir_recursive_absolute(dst)
	var da := DirAccess.open(src)
	if da == null:
		return
	for f in da.get_files():
		DirAccess.copy_absolute(src.path_join(f), dst.path_join(f))
	if depth < 6:
		for sub in da.get_directories():
			_copy_dir(src.path_join(sub), dst.path_join(sub), depth + 1)


static func _remove_dir(p: String) -> void:
	var da := DirAccess.open(p)
	if da == null:
		return
	for f in da.get_files():
		DirAccess.remove_absolute(p.path_join(f))
	for sub in da.get_directories():
		_remove_dir(p.path_join(sub))
	DirAccess.remove_absolute(p)


# zip を展開する。戻り値はエラー文 ("" = 成功)
static func _unzip(zip_path: String, dst: String) -> String:
	var zr := ZIPReader.new()
	if zr.open(zip_path) != OK:
		return "zip を開けませんでした"
	var bad := false
	for f in zr.get_files():
		if f.ends_with("/"):
			continue
		var rel := f.replace("\\", "/").simplify_path()
		if rel.begins_with("..") or rel.begins_with("/") or rel.contains("�"):
			bad = true
			continue
		var data := zr.read_file(f)
		if data.is_empty():
			bad = true
			continue
		var out := dst.path_join(rel)
		DirAccess.make_dir_recursive_absolute(out.get_base_dir())
		var fa := FileAccess.open(out, FileAccess.WRITE)
		if fa != null:
			fa.store_buffer(data)
			fa.close()
	zr.close()
	if bad:
		# 日本語のファイル名を古い形式 (Shift_JIS) で入れた zip は名前を読めない
		return "zip の中に読めないファイルがありました。うまく表示されないときは、zip を展開してフォルダごとドロップしてください"
	return ""


static func display_name(path: String) -> String:
	if path == "":
		return "標準"
	return path.get_file().get_basename()


# ---- 読み込み ----
# 戻り値: {"root": Node3D, "skeleton": Skeleton3D or null, "bones": {limb: bone index}, "face": FaceRig or null, "error": String}
static func load_skin(path: String) -> Dictionary:
	var ext := path.get_extension().to_lower()
	var res: Dictionary
	if ext == "pmx":
		res = _load_pmx(path)
	else:
		res = _load_gltf(path)
	if res.get("error", "") != "":
		return res
	_normalize(res)
	return res


# 身長をそろえ、足元を y=0 に、顔を -Z (プレイヤーの前) に向ける
static func _normalize(res: Dictionary) -> void:
	var root: Node3D = res["root"]
	var aabb := _aabb(root, Transform3D.IDENTITY)
	var h := aabb.size.y
	if h > 0.001:
		var s := TARGET_H / h
		var inner: Node3D = root.get_child(0)
		inner.scale *= s
		inner.position = Vector3(-(aabb.position.x + aabb.size.x * 0.5) * s, -aabb.position.y * s, -(aabb.position.z + aabb.size.z * 0.5) * s)
	# 右腕が +X 側にあれば -Z 向き (プレイヤーと同じ)。逆なら 180 度回す
	var sk: Skeleton3D = res.get("skeleton")
	var bones: Dictionary = res.get("bones", {})
	if sk != null and bones.has("arm_r"):
		var p: Vector3 = (xf_to(root, sk) * sk.get_bone_global_rest(bones["arm_r"])).origin
		if p.x < 0.0:
			root.rotation.y = PI


# 実際に画面に出る姿の範囲 (base = root に使う変換)。
#  骨で変形するメッシュは、頂点のもとの位置と画面の位置がちがうことがある (そのモデルは大きさや中心がずれて読み込まれる)。
#  ここでは骨の変形をかけた頂点で測る。モーション設定の「モデルの中心」の、おすすめの値と大きさの基準に使う。
static func drawn_box(root: Node3D, base: Transform3D) -> AABB:
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	var meshes: Array = root.find_children("*", "MeshInstance3D", true, false)
	var total := 0
	for mi in meshes:
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		if mesh is ArrayMesh:
			for s in mesh.get_surface_count():
				total += (mesh as ArrayMesh).surface_get_array_len(s)
	var step := maxi(1, total / 24000)
	for mi in meshes:
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var fit = m.get_meta("fit_aabb") if m.has_meta("fit_aabb") else null
		var sk := m.get_node_or_null(m.skeleton) as Skeleton3D
		if fit == null and m.skin != null and sk != null and m.mesh is ArrayMesh:
			var mats: Array = []
			for b in m.skin.get_bind_count():
				var bi := m.skin.get_bind_bone(b)
				if bi < 0:
					bi = sk.find_bone(m.skin.get_bind_name(b))
				mats.append(sk.get_bone_global_rest(bi) * m.skin.get_bind_pose(b) if bi >= 0 else Transform3D.IDENTITY)
			var xf := base * xf_to(root, sk)
			for s in m.mesh.get_surface_count():
				var arr: Array = m.mesh.surface_get_arrays(s)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var bn = arr[Mesh.ARRAY_BONES]
				var w = arr[Mesh.ARRAY_WEIGHTS]
				if bn == null or w == null or v.is_empty():
					continue
				var per: int = bn.size() / v.size()
				for i in range(0, v.size(), step):
					var sum := Vector3.ZERO
					var weight := 0.0
					for k in per:
						var wt: float = w[i * per + k]
						var bone: int = bn[i * per + k]
						if wt > 0.0 and bone < mats.size():
							sum += (mats[bone] as Transform3D) * v[i] * wt
							weight += wt
					if weight > 0.0:
						var q: Vector3 = xf * (sum / weight)
						lo = lo.min(q)
						hi = hi.max(q)
		else:
			var a: AABB = fit if fit != null and (fit as AABB).size != Vector3.ZERO else m.mesh.get_aabb()
			a = (base * xf_to(root, m)) * a
			lo = lo.min(a.position)
			hi = hi.max(a.end)
	if lo.x > hi.x:
		return AABB()
	return AABB(lo, hi - lo)


# root から見た node の変換 (ツリーに入る前でも使える)
static func xf_to(root: Node, node: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n := node
	while n != null and n != root:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


static func _aabb(n: Node, xf: Transform3D) -> AABB:
	var out := AABB()
	var first := true
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D and n.has_meta("fit_aabb"):
		# 表情のメッシュ: 普段は見えない材質を、身長の計算に入れない
		var fit: AABB = n.get_meta("fit_aabb")
		if fit.size != Vector3.ZERO:
			out = t * fit
			first = false
	elif n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var a: AABB = t * (n as MeshInstance3D).mesh.get_aabb()
		out = a
		first = false
	for c in n.get_children():
		var ca := _aabb(c, t)
		if ca.size == Vector3.ZERO:
			continue
		if first:
			out = ca
			first = false
		else:
			out = out.merge(ca)
	return out


# ---- glTF / VRM ----

static func _load_gltf(path: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return {"error": "ファイルを読めませんでした"}
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_buffer(bytes, path.get_base_dir(), st)
	if err != OK:
		return {"error": String(TranslationServer.translate("glTF の読み込みに失敗しました (エラー %d)")) % err}
	var scene := doc.generate_scene(st)
	if scene == null:
		return {"error": "モデルを組み立てられませんでした"}
	var inner := Node3D.new()
	inner.add_child(scene)
	var root := Node3D.new()
	root.add_child(inner)
	var sk := _find_skeleton(scene)
	var bones: Dictionary = {}
	if sk != null:
		bones = _vrm_bones(st, sk)
		var have := 0
		for k in LIMBS:
			if bones.has(k):
				have += 1
		if have < 4 or bones.size() < 10:
			var guess := _guess_bones(sk)
			for k in guess:
				if not bones.has(k):
					bones[k] = guess[k]
	# アニメーション再生機は止めておく (手足はこちらで動かす)
	for ap in scene.find_children("*", "AnimationPlayer", true, false):
		(ap as AnimationPlayer).stop()
	var face: RefCounted = FaceRig.from_gltf(scene, st.json)
	return {"root": root, "skeleton": sk, "bones": bones, "face": null if face.is_empty() else face, "error": ""}


static func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var s := _find_skeleton(c)
		if s != null:
			return s
	return null


# VRM の humanoid 情報から手足のボーンを探す (VRM 0.x / 1.0)
static func _vrm_bones(st: GLTFState, sk: Skeleton3D) -> Dictionary:
	var out: Dictionary = {}
	var js: Dictionary = st.json
	var nodes: Array = js.get("nodes", [])
	var ext: Dictionary = js.get("extensions", {})
	var want := {"rightUpperArm": "arm_r", "leftUpperArm": "arm_l", "rightUpperLeg": "leg_r", "leftUpperLeg": "leg_l",
		"rightLowerArm": "elbow_r", "leftLowerArm": "elbow_l", "rightLowerLeg": "knee_r", "leftLowerLeg": "knee_l", "spine": "spine", "head": "head"}
	var pairs: Array = []   # [humanoid 名, node index]
	if ext.has("VRM"):
		for hb in ext["VRM"].get("humanoid", {}).get("humanBones", []):
			pairs.append([hb.get("bone", ""), int(hb.get("node", -1))])
	if ext.has("VRMC_vrm"):
		var hbs: Dictionary = ext["VRMC_vrm"].get("humanoid", {}).get("humanBones", {})
		for k in hbs:
			pairs.append([k, int(hbs[k].get("node", -1))])
	for pr in pairs:
		if not want.has(pr[0]) or pr[1] < 0 or pr[1] >= nodes.size():
			continue
		var nm := String(nodes[pr[1]].get("name", ""))
		var bi := _find_bone(sk, nm)
		if bi >= 0:
			out[want[pr[0]]] = bi
	return out


static func _find_bone(sk: Skeleton3D, nm: String) -> int:
	var bi := sk.find_bone(nm)
	if bi >= 0:
		return bi
	var alt := nm.validate_node_name()
	bi = sk.find_bone(alt)
	if bi >= 0:
		return bi
	for i in sk.get_bone_count():
		if sk.get_bone_name(i).to_lower() == nm.to_lower():
			return i
	return -1


# ボーン名から手足を推測する (MMD の日本語名 / Mixamo / Blender / VRM 風の名前)
static func _guess_bones(sk: Skeleton3D) -> Dictionary:
	var out: Dictionary = {}
	var names: Array = []
	for i in sk.get_bone_count():
		names.append(sk.get_bone_name(i))
	# MMD: [D ボーン付きの名前, ふつうの名前]
	var jp := {
		"arm_r": [["右腕D", "右腕"], ["腕D.R", "腕.R"], ["腕D_R", "腕_R"]], "arm_l": [["左腕D", "左腕"], ["腕D.L", "腕.L"], ["腕D_L", "腕_L"]],
		"leg_r": [["右足D", "右足"], ["足D.R", "足.R"], ["足D_R", "足_R"]], "leg_l": [["左足D", "左足"], ["足D.L", "足.L"], ["足D_L", "足_L"]],
		"elbow_r": [["右ひじD", "右ひじ"], ["ひじD.R", "ひじ.R"]], "elbow_l": [["左ひじD", "左ひじ"], ["ひじD.L", "ひじ.L"]],
		"knee_r": [["右ひざD", "右ひざ"], ["ひざD.R", "ひざ.R"]], "knee_l": [["左ひざD", "左ひざ"], ["ひざD.L", "ひざ.L"]],
		"spine": [["上半身D", "上半身"]], "head": [["頭D", "頭"]],
	}
	var also: Dictionary = {}
	for limb in jp:
		for pair in jp[limb]:
			var di := names.find(pair[0])
			var ni := names.find(pair[1])
			if di >= 0:
				out[limb] = di
				# 足D と 足 の両方があるモデル: 肌は足D、靴や飾りは足… と分かれていることがあるので両方動かす
				if ni >= 0:
					also[limb] = [ni]
				break
			elif ni >= 0:
				out[limb] = ni
				break
	if not also.is_empty():
		out["_also"] = also
	for i in names.size():
		var n := String(names[i]).to_lower().replace("mixamorig:", "").replace(" ", "_")
		var right := n.begins_with("right") or n.contains("_right") or n.contains("_r_") or n.ends_with("_r") or n.ends_with(".r") or n.begins_with("r_") or n.contains(".r.")
		var left := n.begins_with("left") or n.contains("_left") or n.contains("_l_") or n.ends_with("_l") or n.ends_with(".l") or n.begins_with("l_") or n.contains(".l.")
		if not n.contains("twist") and not n.contains("roll"):
			var elbow := n.contains("forearm") or n.contains("lowerarm") or n.contains("lower_arm") or n.contains("elbow")
			var knee := n.contains("lowerleg") or n.contains("lower_leg") or n.contains("shin") or n.contains("calf") or n.contains("knee") or (n.ends_with("leg") and not n.contains("up"))
			if elbow and right and not out.has("elbow_r"):
				out["elbow_r"] = i
			elif elbow and left and not out.has("elbow_l"):
				out["elbow_l"] = i
			elif knee and right and not out.has("knee_r"):
				out["knee_r"] = i
			elif knee and left and not out.has("knee_l"):
				out["knee_l"] = i
			elif n.contains("spine") and not out.has("spine"):
				out["spine"] = i
			elif (n == "head" or n.ends_with(":head") or n.ends_with("_head") or n == "j_bip_c_head") and not out.has("head"):
				out["head"] = i
		if n.contains("twist") or n.contains("roll") or n.contains("fore") or n.contains("lower") or n.contains("hand") or n.contains("shoulder"):
			continue
		var arm := n.contains("upperarm") or n.contains("upper_arm") or n.ends_with("arm") or n.contains("arm.") or n.contains("arm_")
		var leg := n.contains("upperleg") or n.contains("upper_leg") or n.contains("upleg") or n.contains("thigh")
		if arm and right and not out.has("arm_r"):
			out["arm_r"] = i
		elif arm and left and not out.has("arm_l"):
			out["arm_l"] = i
		elif leg and right and not out.has("leg_r"):
			out["leg_r"] = i
		elif leg and left and not out.has("leg_l"):
			out["leg_l"] = i
	return out


# ---- MMD (.pmx) ----

class Pmx:
	var b := StreamPeerBuffer.new()
	var enc := 0
	var sz: Array = []   # [追加UV数, 頂点, テクスチャ, 材質, ボーン, モーフ, 剛体] のインデックスの大きさ

	func text() -> String:
		var n := b.get_32()
		if n <= 0:
			return ""
		var r: Array = b.get_data(n)
		var d: PackedByteArray = r[1]
		return d.get_string_from_utf16() if enc == 0 else d.get_string_from_utf8()

	func idx(size: int) -> int:
		if size == 1:
			return b.get_8()
		if size == 2:
			return b.get_16()
		return b.get_32()

	func vidx(size: int) -> int:
		if size == 1:
			return b.get_u8()
		if size == 2:
			return b.get_u16()
		return b.get_32()

	func v3() -> Vector3:
		var x := b.get_float()
		var y := b.get_float()
		var z := b.get_float()
		return Vector3(x, y, z)

	func v4() -> Color:
		var x := b.get_float()
		var y := b.get_float()
		var z := b.get_float()
		var w := b.get_float()
		return Color(x, y, z, w)


# MMD は左手系で顔が -Z 向き。X を反転すると、Godot の右手系で顔が -Z 向き (プレイヤーと同じ) になる
static func _cv(v: Vector3) -> Vector3:
	return Vector3(-v.x, v.y, v.z)


static func _load_pmx(path: String) -> Dictionary:
	var data := FileAccess.get_file_as_bytes(path)
	if data.size() < 16:
		return {"error": "ファイルを読めませんでした"}
	var r := Pmx.new()
	r.b.data_array = data
	var sig: PackedByteArray = r.b.get_data(4)[1]
	if sig.get_string_from_ascii() != "PMX ":
		return {"error": "PMX ファイルではありません (PMD 形式は非対応です。PMXエディタで PMX に変換してください)"}
	r.b.get_float()   # バージョン
	var ng := r.b.get_u8()
	var g: Array = []
	for i in ng:
		g.append(r.b.get_u8())
	if g.size() < 8:
		return {"error": "PMX のヘッダーが壊れています"}
	r.enc = g[0]
	r.sz = [g[1], g[2], g[3], g[4], g[5], g[6], g[7]]
	var add_uv: int = r.sz[0]
	var vs: int = r.sz[1]
	var ts: int = r.sz[2]
	var bs: int = r.sz[4]
	r.text()
	r.text()
	r.text()
	r.text()

	# 頂点
	var nv := r.b.get_32()
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv := PackedVector2Array()
	var bi := PackedInt32Array()
	var bw := PackedFloat32Array()
	pos.resize(nv)
	nrm.resize(nv)
	uv.resize(nv)
	bi.resize(nv * 4)
	bw.resize(nv * 4)
	for i in nv:
		pos[i] = _cv(r.v3())
		nrm[i] = _cv(r.v3())
		uv[i] = Vector2(r.b.get_float(), r.b.get_float())
		for k in add_uv:
			r.v4()
		var wt := r.b.get_u8()
		var ids := [0, 0, 0, 0]
		var ws := [0.0, 0.0, 0.0, 0.0]
		match wt:
			0:
				ids[0] = r.idx(bs)
				ws[0] = 1.0
			1, 3:
				ids[0] = r.idx(bs)
				ids[1] = r.idx(bs)
				ws[0] = r.b.get_float()
				ws[1] = 1.0 - ws[0]
				if wt == 3:
					r.v3()
					r.v3()
					r.v3()
			2, 4:
				for k in 4:
					ids[k] = r.idx(bs)
				for k in 4:
					ws[k] = r.b.get_float()
			_:
				return {"error": String(TranslationServer.translate("未対応の頂点ウェイト形式です (%d)")) % wt}
		var sum := 0.0
		for k in 4:
			if ids[k] < 0:
				ids[k] = 0
				ws[k] = 0.0
			sum += ws[k]
		if sum <= 0.0001:
			ws[0] = 1.0
			sum = 1.0
		for k in 4:
			bi[i * 4 + k] = ids[k]
			bw[i * 4 + k] = ws[k] / sum
		r.b.get_float()   # エッジ倍率

	# 面
	var ni := r.b.get_32()
	var ind := PackedInt32Array()
	ind.resize(ni)
	for i in ni:
		ind[i] = r.vidx(vs)

	# テクスチャ
	var ntex := r.b.get_32()
	var tex_paths: Array = []
	for i in ntex:
		tex_paths.append(r.text().replace("\\", "/"))

	# 材質
	var nm := r.b.get_32()
	var mats: Array = []
	for i in nm:
		var m := {}
		m["name"] = r.text()
		r.text()
		m["diffuse"] = r.v4()
		r.v3()
		r.b.get_float()
		r.v3()
		m["flags"] = r.b.get_u8()
		m["edge_color"] = r.v4()
		m["edge_size"] = r.b.get_float()
		m["tex"] = r.idx(ts)
		r.idx(ts)       # スフィアマップ
		r.b.get_u8()
		var toon_shared := r.b.get_u8()
		if toon_shared == 0:
			r.idx(ts)
		else:
			r.b.get_u8()
		r.text()
		m["count"] = r.b.get_32()
		mats.append(m)

	# ボーン
	var nb := r.b.get_32()
	var bnames: Array = []
	var bpos: Array = []
	var bpar: Array = []
	for i in nb:
		bnames.append(r.text())
		r.text()
		bpos.append(_cv(r.v3()))
		bpar.append(r.idx(bs))
		r.b.get_32()   # 変形階層
		var fl := r.b.get_u16()
		if fl & 0x0001:
			r.idx(bs)
		else:
			r.v3()
		if fl & 0x0300:
			r.idx(bs)
			r.b.get_float()
		if fl & 0x0400:
			r.v3()
		if fl & 0x0800:
			r.v3()
			r.v3()
		if fl & 0x2000:
			r.b.get_32()
		if fl & 0x0020:
			r.idx(bs)
			r.b.get_32()
			r.b.get_float()
			var nl := r.b.get_32()
			for k in nl:
				r.idx(bs)
				if r.b.get_u8() == 1:
					r.v3()
					r.v3()
	if nb == 0:
		bnames.append("root")
		bpos.append(Vector3.ZERO)
		bpar.append(-1)
		nb = 1

	# 面の向き: Godot は時計回りが表。法線と食い違う向きが多ければ並びを入れ替える
	var agree := 0
	var step := maxi(3, (ni / 3 / 3000) * 3)
	var t := 0
	while t + 2 < ni:
		var a := pos[ind[t]]
		var bb := pos[ind[t + 1]]
		var c := pos[ind[t + 2]]
		var fn := (bb - a).cross(c - a)
		var vn := nrm[ind[t]] + nrm[ind[t + 1]] + nrm[ind[t + 2]]
		agree += 1 if fn.dot(vn) > 0.0 else -1
		t += step
	var flip := agree > 0

	# スケルトン
	var sk := Skeleton3D.new()
	sk.name = "Skeleton"
	var used := {}
	for i in nb:
		var bn := String(bnames[i])
		if bn == "" or used.has(bn):
			bn = "%s_%d" % [bn, i]
		used[bn] = true
		sk.add_bone(bn)
	for i in nb:
		var p: int = bpar[i]
		if p >= 0 and p < nb and p != i:
			sk.set_bone_parent(i, p)
	for i in nb:
		var p: int = bpar[i]
		var local: Vector3 = bpos[i]
		if p >= 0 and p < nb and p != i:
			local = bpos[i] - bpos[p]
		sk.set_bone_rest(i, Transform3D(Basis(), local))
	sk.reset_bone_poses()
	var skin := Skin.new()
	for i in nb:
		skin.add_bind(i, Transform3D(Basis(), -(bpos[i] as Vector3)))

	# 表情 (モーフ)。ボーンの後ろに並んでいる。読めなければ、表情なしで続ける
	var rig: RefCounted = FaceRig.new()
	rig.pmx_morphs = _pmx_morphs(r, vs)
	var moved := {}        # 頂点モーフで動く頂点
	var tinted := {}       # 材質モーフで変わる材質
	for mo in rig.pmx_morphs:
		for v in mo.get("ids", PackedInt32Array()):
			moved[v] = true
		for e in mo.get("mats", []):
			if int(e["mat"]) >= 0:
				tinted[int(e["mat"])] = true
	var face_mesh_surfaces: Array = []
	var fit := AABB()
	var fit_any := false

	# 材質ごとにメッシュの面を作る
	var mesh := ArrayMesh.new()
	var remap := PackedInt32Array()
	remap.resize(nv)
	remap.fill(-1)
	var start := 0
	var base := path.get_base_dir()
	var tex_cache := {}
	for mat_i in mats.size():
		var m: Dictionary = mats[mat_i]
		var cnt: int = m["count"]
		var dif: Color = m["diffuse"]
		# 普段は見えない材質 (頬染めなど) は、材質モーフで出せるものだけ作る
		if cnt < 3 or (dif.a < 0.01 and not tinted.has(mat_i)) or start + cnt > ni:
			start += cnt
			continue
		var is_face := tinted.has(mat_i)
		if not is_face and not moved.is_empty():
			for k in cnt:
				if moved.has(ind[start + k]):
					is_face = true
					break
		var local_ids := {}
		var sp := PackedVector3Array()
		var sn := PackedVector3Array()
		var su := PackedVector2Array()
		var sb := PackedInt32Array()
		var sw := PackedFloat32Array()
		var si := PackedInt32Array()
		var touched: Array = []
		si.resize(cnt)
		for k in cnt:
			var v := ind[start + k]
			if remap[v] < 0:
				remap[v] = sp.size()
				touched.append(v)
				sp.append(pos[v])
				sn.append(nrm[v])
				su.append(uv[v])
				for q in 4:
					sb.append(bi[v * 4 + q])
					sw.append(bw[v * 4 + q])
			si[k] = remap[v]
		if is_face:
			for v in touched:
				local_ids[v] = remap[v]
		for v in touched:
			remap[v] = -1
		if flip:
			var k := 0
			while k + 2 < cnt:
				var tmp := si[k + 1]
				si[k + 1] = si[k + 2]
				si[k + 2] = tmp
				k += 3
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = sp
		arr[Mesh.ARRAY_NORMAL] = sn
		arr[Mesh.ARRAY_TEX_UV] = su
		arr[Mesh.ARRAY_BONES] = sb
		arr[Mesh.ARRAY_WEIGHTS] = sw
		arr[Mesh.ARRAY_INDEX] = si
		var made: StandardMaterial3D = _pmx_material(m, tex_paths, base, tex_cache)
		if is_face:
			var outline: Material = made.next_pass
			if tinted.has(mat_i):
				if made.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
					made.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
				if dif.a <= 0.5:
					made.next_pass = null
			face_mesh_surfaces.append({"arrays": arr, "ids": local_ids, "material": made, "mat_index": mat_i,
				"base": made.albedo_color, "outline": outline})
			if dif.a >= 0.01:
				for q in sp:
					if fit_any:
						fit = fit.expand(q)
					else:
						fit = AABB(q, Vector3.ZERO)
						fit_any = true
		else:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			mesh.surface_set_material(mesh.get_surface_count() - 1, made)
		start += cnt
	if mesh.get_surface_count() == 0 and face_mesh_surfaces.is_empty():
		return {"error": "表示できる面がありませんでした"}
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = mesh
	mi.skin = skin
	if mesh.get_surface_count() > 0:
		sk.add_child(mi)
		mi.skeleton = NodePath("..")
	else:
		mi.free()
	var face: RefCounted = null
	if not face_mesh_surfaces.is_empty():
		var fm := MeshInstance3D.new()
		fm.name = "Face"
		fm.skin = skin
		fm.set_meta("fit_aabb", fit)
		sk.add_child(fm)
		fm.skeleton = NodePath("..")
		rig.face_mi = fm
		rig.surfaces = face_mesh_surfaces
		rig.finish_pmx()
		rig.prepare([])
		if not rig.is_empty():
			face = rig
	var inner := Node3D.new()
	inner.add_child(sk)
	var root := Node3D.new()
	root.add_child(inner)
	var bones: Dictionary = _guess_bones(sk)
	return {"root": root, "skeleton": sk, "bones": bones, "face": face, "error": ""}


# PMX のモーフを読む (r はボーンの直後を指していること)。途中でおかしくなったら、そこまでで打ち切る
static func _pmx_morphs(r: Pmx, vs: int) -> Array:
	var out: Array = []
	var total := r.b.get_size()
	if r.b.get_position() + 4 > total:
		return out
	var ms: int = r.sz[3]    # 材質の番号の大きさ
	var bs: int = r.sz[4]    # ボーン
	var os_: int = r.sz[5]   # モーフ
	var rs: int = r.sz[6]    # 剛体
	var count := r.b.get_32()
	if count < 0 or count > 4000:
		return out
	for n in count:
		if r.b.get_position() + 10 > total:
			break
		var name := r.text()
		r.text()
		var panel := r.b.get_u8()
		var type := r.b.get_u8()
		var num := r.b.get_32()
		var size := _pmx_offset_size(type, vs, ms, bs, os_, rs)
		if size <= 0 or num < 0 or r.b.get_position() + num * size > total:
			break
		var mo := {"name": name, "group": panel, "type": "other"}
		match type:
			0:
				var subs: Array = []
				for i in num:
					var k := r.idx(os_)
					subs.append([k, r.b.get_float()])
				mo["type"] = "group"
				mo["subs"] = subs
			1:
				var ids := PackedInt32Array()
				var offs := PackedVector3Array()
				ids.resize(num)
				offs.resize(num)
				for i in num:
					ids[i] = r.vidx(vs)
					offs[i] = _cv(r.v3())
				mo["type"] = "vertex"
				mo["ids"] = ids
				mo["offs"] = offs
			8:
				var list: Array = []
				for i in num:
					var mat := r.idx(ms)
					var op := r.b.get_u8()
					var dif := r.v4()
					r.b.seek(r.b.get_position() + size - ms - 1 - 16)
					list.append({"mat": mat, "op": op, "color": dif})
				mo["type"] = "material"
				mo["mats"] = list
			_:
				r.b.seek(r.b.get_position() + num * size)
		out.append(mo)
	return out


# モーフのずれ 1 つぶんの大きさ (バイト)。知らない種類は -1
static func _pmx_offset_size(type: int, vs: int, ms: int, bs: int, os_: int, rs: int) -> int:
	match type:
		0, 9:
			return os_ + 4
		1:
			return vs + 12
		2:
			return bs + 28
		3, 4, 5, 6, 7:
			return vs + 16
		8:
			return ms + 1 + 16 + 12 + 4 + 12 + 16 + 4 + 16 + 16 + 16
		10:
			return rs + 1 + 24
	return -1


static func _pmx_material(m: Dictionary, tex_paths: Array, base: String, cache: Dictionary) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var dif: Color = m["diffuse"]
	mat.albedo_color = Color(dif.r, dif.g, dif.b, dif.a)
	mat.roughness = 0.85
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
	var flags: int = m["flags"]
	if flags & 0x01:
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var has_alpha := dif.a < 0.999
	var ti: int = m["tex"]
	if ti >= 0 and ti < tex_paths.size():
		var key := String(tex_paths[ti])
		if not cache.has(key):
			cache[key] = _load_tex(base.path_join(key), base)
		var info: Array = cache[key]
		if info[0] != null:
			mat.albedo_texture = info[0]
			has_alpha = has_alpha or info[1]
	if has_alpha:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	# MMD らしい輪郭線
	var es: float = m["edge_size"]
	if flags & 0x10 and es > 0.0:
		var ol := StandardMaterial3D.new()
		var ec: Color = m["edge_color"]
		ol.albedo_color = Color(ec.r, ec.g, ec.b, 1.0)
		ol.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ol.cull_mode = BaseMaterial3D.CULL_FRONT
		ol.grow = true
		ol.grow_amount = 0.0035 * minf(es, 2.0)
		mat.next_pass = ol
	return mat


# [テクスチャ, 透明部分があるか]
static func _load_tex(path: String, base: String = "") -> Array:
	var p := _find_ci(path)
	if p == "" and base != "":
		# フォルダの形が崩れていても (ファイルだけ選んでドロップした など)、同じ名前のファイルがあれば使う
		p = _find_by_name(base, path.get_file().to_lower(), 0)
	if p == "":
		return [null, false]
	var img := Image.load_from_file(p)
	if img == null or img.is_empty():
		return [null, false]
	var alpha := img.detect_alpha() != Image.ALPHA_NONE
	img.generate_mipmaps()
	return [ImageTexture.create_from_image(img), alpha]


# ファイルを探す。無ければ大文字・小文字の違いを無視して探す (MMD モデルは Windows 前提で、
# テクスチャ名の大文字・小文字がずれていることがある。ブラウザ版の保存領域は区別するため)
static func _find_ci(path: String) -> String:
	var p := path.simplify_path()
	if FileAccess.file_exists(p):
		return p
	var parent := p.get_base_dir()
	if parent == p or parent == "":
		return ""
	var dir := parent if DirAccess.dir_exists_absolute(parent) else _find_ci_dir(parent)
	if dir == "":
		return ""
	var want := p.get_file().to_lower()
	for f in DirAccess.get_files_at(dir):
		if f.to_lower() == want:
			return dir.path_join(f)
	return ""


static func _find_by_name(dir: String, want: String, depth: int) -> String:
	for f in DirAccess.get_files_at(dir):
		if f.to_lower() == want:
			return dir.path_join(f)
	if depth < 3:
		for d in DirAccess.get_directories_at(dir):
			var r := _find_by_name(dir.path_join(d), want, depth + 1)
			if r != "":
				return r
	return ""


static func _find_ci_dir(path: String) -> String:
	var parent := path.get_base_dir()
	if parent == path or parent == "":
		return ""
	var dir := parent if DirAccess.dir_exists_absolute(parent) else _find_ci_dir(parent)
	if dir == "":
		return ""
	var want := path.get_file().to_lower()
	for d in DirAccess.get_directories_at(dir):
		if d.to_lower() == want:
			return dir.path_join(d)
	return ""
