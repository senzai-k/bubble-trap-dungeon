extends SceneTree
# 部屋づくりの詳細パネルの模型 (preview_models.gd) を全部の記号で作ってみる。エラーが出ないかの確認用:
#   godot --headless --path . --script res://scripts/preview_test.gd

const PreviewGame = preload("res://scripts/preview_game.gd")
const PreviewModels = preload("res://scripts/preview_models.gd")
const RoomBook = preload("res://scripts/room_book.gd")


func _initialize() -> void:
	_run()


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var game := PreviewGame.new()
	stage.add_child(game)
	await process_frame
	var bad := 0
	for item in RoomBook.PALETTE:
		var ch: String = item[0]
		var m := PreviewModels.build(stage, ch, game)
		var b := PreviewModels.bounds(m)
		print("%s %-14s size=%s" % [ch, item[1], b.size])
		if b.size.length() < 0.2:
			bad += 1
			print("  ^^ EMPTY")
		m.queue_free()
	print("done, empty=", bad)
	quit()
