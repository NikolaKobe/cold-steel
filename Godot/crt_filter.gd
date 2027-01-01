extends CanvasLayer
## 复古显像管滤镜（轻度）：全屏 ColorRect 读屏幕纹理，盖住场景、界面和切场景的黑场。关着时不画、不占显卡。

const SHADER := preload("res://shaders/crt.gdshader")
const VIGNETTE := 0.16                     ## 场景没有自带暗角时用的强度

var _mat := ShaderMaterial.new()
var _scene_vignette := false


func _init() -> void:
	layer = 110                            # 高于切场景的黑场（100）
	visible = false
	_mat.shader = SHADER
	_mat.set_shader_parameter(&"vignette", VIGNETTE)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = _mat
	add_child(rect)


## scene_vignette：主城和洞穴房间自己就有暗角，再叠一层四角会发黑
func sync(on: bool, scene_vignette: bool) -> void:
	visible = on
	if scene_vignette != _scene_vignette:
		_scene_vignette = scene_vignette
		_mat.set_shader_parameter(&"vignette", 0.0 if scene_vignette else VIGNETTE)
