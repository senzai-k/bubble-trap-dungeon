extends RefCounted
# 開発用: キャラクターモデル読み込みのテスト用に、小さな PMX ファイル (箱でできた人形) を書き出す
#  MMD と同じく左手系・顔は -Z 向き・身長およそ 20 (MMD の単位)。腕は A ポーズ (35 度開く)。
#  鼻 (赤い箱) が顔の前についているので、向きが正しいか画面で確かめられる。
#  with_face にすると、目・口・ふだんは見えない頬と、表情 (頂点・グループ・材質・ボーンのモーフ) がつく。


class W:
	var b := StreamPeerBuffer.new()

	func text(s: String) -> void:
		var d := s.to_utf16_buffer()
		b.put_32(d.size())
		b.put_data(d)

	func v3(v: Vector3) -> void:
		b.put_float(v.x)
		b.put_float(v.y)
		b.put_float(v.z)

	func v4(c: Color) -> void:
		b.put_float(c.r)
		b.put_float(c.g)
		b.put_float(c.b)
		b.put_float(c.a)


# 箱: 中心 c、各軸の半分の長さ e、向き bs。頂点 (位置, 法線, uv, ボーン) と面を追加
static func _box(verts: Array, faces: Array, c: Vector3, e: Vector3, bs: Basis, bone: int) -> void:
	var dirs := [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
	for n in dirs:
		var nv: Vector3 = n
		var u: Vector3 = Vector3.UP if absf(nv.y) < 0.5 else Vector3.BACK
		var t: Vector3 = nv.cross(u)
		var base := verts.size()
		var corners := [[-1, -1], [1, -1], [1, 1], [-1, 1]]
		for k in 4:
			var cc: Array = corners[k]
			var p: Vector3 = nv * e.dot(nv.abs()) + t * float(cc[0]) * e.dot(t.abs()) + u * float(cc[1]) * e.dot(u.abs())
			verts.append([c + bs * p, (bs * nv).normalized(), Vector2(0.5 + 0.5 * cc[0], 0.5 + 0.5 * cc[1]), bone])
		faces.append_array([base, base + 1, base + 2, base, base + 2, base + 3])


static func write_test_pmx(path: String, tex_rel: String, with_face: bool = false) -> void:
	var verts_a: Array = []   # 材質0 (体: テクスチャつき)
	var faces_a: Array = []
	var verts_b: Array = []   # 材質1 (手足と頭)
	var faces_b: Array = []
	var arm_open := deg_to_rad(35.0)
	# ボーン: [名前, 位置, 親]
	var sh_r := Vector3(-2.6, 15.5, 0)
	var sh_l := Vector3(2.6, 15.5, 0)
	var dir_r := Vector3(-sin(arm_open), -cos(arm_open), 0)
	var dir_l := Vector3(sin(arm_open), -cos(arm_open), 0)
	var bones := [
		["センター", Vector3(0, 8, 0), -1],
		["上半身", Vector3(0, 10, 0), 0],
		["頭", Vector3(0, 17, 0), 1],
		["右腕", sh_r, 1],
		["右ひじ", sh_r + dir_r * 4.0, 3],
		["左腕", sh_l, 1],
		["左ひじ", sh_l + dir_l * 4.0, 5],
		["右足", Vector3(-1.2, 8, 0), 0],
		["右ひざ", Vector3(-1.2, 4, 0), 7],
		["左足", Vector3(1.2, 8, 0), 0],
		["左ひざ", Vector3(1.2, 4, 0), 9],
	]
	_box(verts_a, faces_a, Vector3(0, 12, 0), Vector3(2.4, 4, 1.4), Basis(), 1)
	_box(verts_b, faces_b, Vector3(0, 18.2, 0), Vector3(2, 2, 2), Basis(), 2)
	_box(verts_b, faces_b, Vector3(0, 18.0, -2.3), Vector3(0.5, 0.5, 0.4), Basis(), 2)   # 鼻 (顔の前 = -Z)
	var arm_b_r := Basis(Vector3(0, 0, 1), -arm_open)
	var arm_b_l := Basis(Vector3(0, 0, 1), arm_open)
	_box(verts_b, faces_b, sh_r + dir_r * 3.5, Vector3(0.7, 3.5, 0.7), arm_b_r, 3)
	_box(verts_b, faces_b, sh_l + dir_l * 3.5, Vector3(0.7, 3.5, 0.7), arm_b_l, 5)
	_box(verts_b, faces_b, Vector3(-1.2, 4, 0), Vector3(0.9, 4, 0.9), Basis(), 7)
	_box(verts_b, faces_b, Vector3(1.2, 4, 0), Vector3(0.9, 4, 0.9), Basis(), 9)

	var verts_c: Array = []   # 材質2 (目と口)
	var faces_c: Array = []
	var verts_d: Array = []   # 材質3 (頬: ふだんは見えない)
	var faces_d: Array = []
	if with_face:
		for sx in [-1.0, 1.0]:
			_box(verts_c, faces_c, Vector3(0.9 * sx, 18.9, -2.08), Vector3(0.38, 0.38, 0.06), Basis(), 2)
			_box(verts_d, faces_d, Vector3(1.35 * sx, 17.9, -2.06), Vector3(0.45, 0.24, 0.04), Basis(), 2)
		_box(verts_c, faces_c, Vector3(0, 17.1, -2.08), Vector3(0.6, 0.12, 0.06), Basis(), 2)

	var w := W.new()
	w.b.put_data("PMX ".to_ascii_buffer())
	w.b.put_float(2.0)
	w.b.put_u8(8)
	for g in [0, 0, 2, 1, 1, 1, 1, 1]:
		w.b.put_u8(g)
	w.text("テスト人形")
	w.text("test doll")
	w.text("")
	w.text("")
	var all_v := verts_a + verts_b + verts_c + verts_d
	w.b.put_32(all_v.size())
	for v in all_v:
		w.v3(v[0])
		w.v3(v[1])
		w.b.put_float((v[2] as Vector2).x)
		w.b.put_float((v[2] as Vector2).y)
		w.b.put_u8(0)        # BDEF1
		w.b.put_8(v[3])
		w.b.put_float(1.0)
	var off := verts_a.size()
	var off_c := off + verts_b.size()
	var off_d := off_c + verts_c.size()
	w.b.put_32(faces_a.size() + faces_b.size() + faces_c.size() + faces_d.size())
	for f in faces_a:
		w.b.put_u16(f)
	for f in faces_b:
		w.b.put_u16(off + int(f))
	for f in faces_c:
		w.b.put_u16(off_c + int(f))
	for f in faces_d:
		w.b.put_u16(off_d + int(f))
	w.b.put_32(1)
	w.text(tex_rel)
	var colors := [Color(1, 1, 1, 1), Color(0.95, 0.75, 0.7, 1), Color(0.12, 0.08, 0.2, 1), Color(1.0, 0.25, 0.4, 0.0)]
	var counts := [faces_a.size(), faces_b.size(), faces_c.size(), faces_d.size()]
	var nmat := 4 if with_face else 2
	w.b.put_32(nmat)
	for mi in nmat:
		w.text("材質%d" % mi)
		w.text("")
		w.v4(colors[mi])
		w.v3(Vector3.ZERO)
		w.b.put_float(5.0)
		w.v3(Vector3(0.5, 0.5, 0.5))
		w.b.put_u8(0x10)     # 輪郭線あり
		w.v4(Color(0.1, 0.05, 0.1, 1))
		w.b.put_float(1.0)
		w.b.put_8(0 if mi == 0 else -1)
		w.b.put_8(-1)
		w.b.put_u8(0)
		w.b.put_u8(1)
		w.b.put_u8(0)
		w.text("")
		w.b.put_32(counts[mi])
	w.b.put_32(bones.size())
	for bn in bones:
		w.text(bn[0])
		w.text("")
		w.v3(bn[1])
		w.b.put_8(bn[2])
		w.b.put_32(0)
		w.b.put_u16(0x0002 | 0x0008 | 0x0010)
		w.v3(Vector3(0, 1, 0))
	if not with_face:
		w.b.put_32(0)   # モーフ
	else:
		w.b.put_32(5)
		# まばたき (頂点): 目の上下を、まん中へ寄せる
		var blink: Array = []
		for i in verts_c.size():
			var v: Vector3 = verts_c[i][0]
			if v.y > 18.0:
				blink.append([off_c + i, Vector3(0, (18.9 - v.y) * 0.9, 0)])
		_vertex_morph(w, "まばたき", 2, blink)
		# あ (頂点): 口の下側を下げる
		var open: Array = []
		for i in verts_c.size():
			var v: Vector3 = verts_c[i][0]
			if v.y < 17.15:
				open.append([off_c + i, Vector3(0, -0.55, 0)])
		_vertex_morph(w, "あ", 3, open)
		# 笑い (グループ): まばたき 0.8 + あ 0.4
		w.text("笑い")
		w.text("")
		w.b.put_u8(2)
		w.b.put_u8(0)
		w.b.put_32(2)
		w.b.put_8(0)
		w.b.put_float(0.8)
		w.b.put_8(1)
		w.b.put_float(0.4)
		# 頬染め (材質): 頬の材質の濃さを足す
		w.text("頬染め")
		w.text("")
		w.b.put_u8(4)
		w.b.put_u8(8)
		w.b.put_32(1)
		w.b.put_8(3)
		w.b.put_u8(1)                       # 足し算
		w.v4(Color(0, 0, 0, 1))
		w.v3(Vector3.ZERO)
		w.b.put_float(0.0)
		w.v3(Vector3.ZERO)
		w.v4(Color(0, 0, 0, 0))
		w.b.put_float(0.0)
		for k in 3:
			w.v4(Color(0, 0, 0, 0))
		# 首かしげ (ボーン): 動かせない種類 (一覧に出ない)
		w.text("首かしげ")
		w.text("")
		w.b.put_u8(4)
		w.b.put_u8(2)
		w.b.put_32(1)
		w.b.put_8(2)
		w.v3(Vector3.ZERO)
		w.v4(Color(0, 0, 0, 1))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(w.b.data_array)
	f.close()


static func _vertex_morph(w: W, name: String, panel: int, list: Array) -> void:
	w.text(name)
	w.text("")
	w.b.put_u8(panel)
	w.b.put_u8(1)
	w.b.put_32(list.size())
	for e in list:
		w.b.put_u16(e[0])
		w.v3(e[1])


static func write_test_texture(path: String) -> void:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var stripe := (y / 4) % 2 == 0
			img.set_pixel(x, y, Color(0.3, 0.55, 0.95, 1.0) if stripe else Color(1.0, 1.0, 1.0, 1.0))
	img.save_png(path)
