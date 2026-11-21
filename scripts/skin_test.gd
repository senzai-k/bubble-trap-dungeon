extends RefCounted
# 開発用: キャラクターモデル読み込みのテスト用に、小さな PMX ファイル (箱でできた人形) を書き出す
#  MMD と同じく左手系・顔は -Z 向き・身長およそ 20 (MMD の単位)。腕は A ポーズ (35 度開く)。
#  鼻 (赤い箱) が顔の前についているので、向きが正しいか画面で確かめられる。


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


static func write_test_pmx(path: String, tex_rel: String) -> void:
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
	var all_v := verts_a + verts_b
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
	w.b.put_32(faces_a.size() + faces_b.size())
	for f in faces_a:
		w.b.put_u16(f)
	for f in faces_b:
		w.b.put_u16(off + int(f))
	w.b.put_32(1)
	w.text(tex_rel)
	w.b.put_32(2)
	for mi in 2:
		w.text("材質%d" % mi)
		w.text("")
		w.v4(Color(1, 1, 1, 1) if mi == 0 else Color(0.95, 0.75, 0.7, 1))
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
		w.b.put_32(faces_a.size() if mi == 0 else faces_b.size())
	w.b.put_32(bones.size())
	for bn in bones:
		w.text(bn[0])
		w.text("")
		w.v3(bn[1])
		w.b.put_8(bn[2])
		w.b.put_32(0)
		w.b.put_u16(0x0002 | 0x0008 | 0x0010)
		w.v3(Vector3(0, 1, 0))
	w.b.put_32(0)   # モーフ
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(w.b.data_array)
	f.close()


static func write_test_texture(path: String) -> void:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var stripe := (y / 4) % 2 == 0
			img.set_pixel(x, y, Color(0.3, 0.55, 0.95, 1.0) if stripe else Color(1.0, 1.0, 1.0, 1.0))
	img.save_png(path)
