extends Sprite2D

const KEYS = [KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_J, KEY_K, KEY_R, KEY_P, KEY_ESCAPE, KEY_SPACE]
var ticks := 0.0
var smoke := OS.get_cmdline_user_args().has("--smoke")
var index := 0

func _process(delta: float) -> void:
	ticks = minf(8, ticks + delta * 120)
	var steps := int(ticks)
	if not steps and not smoke:
		return
	ticks -= steps
	var pos := get_local_mouse_position().clamp(Vector2.ZERO, Vector2(959,599))
	var bits := (int(pos.x)<<16) | (int(pos.y)<<26) | (steps<<36)
	for i in KEYS.size():
		if Input.is_key_pressed(KEYS[i]):
			bits |= 1<<i
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		bits |= 1<<14
	if smoke:
		bits = (2<<36) | [0,8192,8,4096,0,4096][index]
	var data: PackedByteArray = ClassDB.class_call_static(&"CorridorCore", &"frame", bits)
	var mode := data[-1]
	data.resize(960*600*4)
	var img := Image.create_from_data(960,600,false,Image.FORMAT_RGBA8,data)
	if texture == null:
		texture = ImageTexture.create_from_image(img)
	else:
		texture.update(img)
	if smoke:
		if mode != [0,1,1,2,2,1][index]:
			get_tree().quit(1)
			return
		index += 1
		if index == 6:
			print("PASS title play pause resume")
			get_tree().quit()
