extends RefCounted
## 测试专用存档目录：在创建 Run / Main 之前调用 isolate()，之后所有读写都落在 user://test_saves/<名字>/，碰不到玩家存档。
const Meta = preload("res://meta.gd")


static func isolate(name: String) -> void:
	var dir := "user://test_saves/" + name
	DirAccess.make_dir_recursive_absolute(dir)
	Meta.flush_writes()
	Meta.save_dir = dir
	for i in Meta.MAX_SLOTS:                      # 每次从空存档开始，结果不受上一次影响
		Meta.delete_slot(i)
