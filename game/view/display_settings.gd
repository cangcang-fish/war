extends ColorRect
# Display preferences belong to the player, outside campaign saves.
const FILE="user://display.cfg"
const DEFAULT=Vector2i(1152,720)
const WIDE=[Vector2i(1024,576),Vector2i(1280,720),Vector2i(1366,768),Vector2i(1600,900),Vector2i(1920,1080),Vector2i(2560,1440),Vector2i(3840,2160)]
const TALL=[DEFAULT,Vector2i(1280,800),Vector2i(1440,900),Vector2i(1600,1000),Vector2i(1680,1050),Vector2i(1920,1200),Vector2i(2560,1600)]
var app
var ui
var box
var selected:Vector2i
var choices={}
var hint:Label
var dev=false

static func _fits(win:Window,pixels:Vector2i)->bool:
	if pixels==Vector2i.ZERO or pixels==DisplayServer.screen_get_size(win.current_screen): return true
	var room=DisplayServer.screen_get_usable_rect(win.current_screen).size
	var frame=win.get_size_with_decorations()-win.size if win.mode==Window.MODE_WINDOWED else Vector2i(16,40)
	return pixels.x+frame.x<=room.x and pixels.y+frame.y<=room.y

static func _set_window(win:Window,pixels:Vector2i):
	var idx=win.current_screen
	if pixels==Vector2i.ZERO or pixels==DisplayServer.screen_get_size(idx):
		win.mode=Window.MODE_FULLSCREEN
		return
	win.mode=Window.MODE_WINDOWED
	var screen=DisplayServer.screen_get_usable_rect(idx)
	win.size=pixels
	win.position=screen.position+(screen.size-win.get_size_with_decorations())/2+(win.position-win.get_position_with_decorations())

static func restore(win:Window):
	if DisplayServer.get_name()=="headless" or not FileAccess.file_exists(FILE): return
	var config=ConfigFile.new()
	if config.load(FILE)!=OK: return
	var saved=config.get_value("display","size",null)
	if typeof(saved)!=TYPE_VECTOR2I or (saved!=Vector2i.ZERO and saved not in WIDE and saved not in TALL): return
	if _fits(win,saved): _set_window(win,saved)

func open(game,developer:bool):
	app=game
	dev=developer
	ui=app.ui
	color=Color("020915b0")
	ui.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var h=380 if dev else 674
	box=ui.art("frame",-317,-h*.5,634,h,ui.GOLD,self)
	box.set_anchors_preset(Control.PRESET_CENTER,true)
	box.position=(size-box.size)*.5
	ui.text("开发者工具" if dev else "显示设置",30,19,574,56,30,ui.SUN,1,box,"title")
	ui.action("×",557,25,44,41,close,"plain","",23,box)
	if dev: _developer()
	else: _display()

func close():
	hide()
	app.options=null
	queue_free()

func _developer():
	var map=app.mode=="map"
	ui.label("仅调试当前地图，不写入存档。" if map else "仅作用于本场，开战后无法更换阵型。",20,77,594,38,17,ui.MUTED,1,box)
	if map:
		var detailed=app.map_view.camera.get("detail",true)
		var animated=app.map_view.camera.get("motion",true)
		_row("地图地形","完整" if detailed else "简化",130,app.toggle_terrain)
		_row("地图动效","开启" if animated else "关闭",199,_toggle_motion)
	else:
		_row("战斗显示","模型" if app.field.detailed else "方块",130,app.toggle_model)
		_row("软军团阵型","开启" if app.b.soft_ranks else "关闭",199,app.toggle_ranks,app.b.running)
	ui.action("返回",194,294,246,52,close,"gold","",18,box)

func _row(title,value,y,callback,locked=false):
	ui.text(title,75,y,247,49,20,ui.PALE,0,box)
	var b=ui.action(value+("  ·  已锁定" if locked else "  ·  切换"),335,y,224,49,_switch.bind(callback),"on","",17,box)
	b.disabled=locked

func _toggle_motion():
	var map=app.map_view
	map.camera.motion=not map.camera.get("motion",true)
	if not map.camera.motion: map.stop_motion()

func _switch(callback):
	close()
	callback.call()

func _display():
	var win=get_window()
	var native=DisplayServer.screen_get_size(win.current_screen)
	var fullscreen=win.mode in [Window.MODE_FULLSCREEN,Window.MODE_EXCLUSIVE_FULLSCREEN]
	ui.label("当前  %d × %d   ·   %s"%[win.size.x,win.size.y,"全屏" if fullscreen else "窗口"],16,78,602,35,17,ui.MUTED,1,box)
	for col in 2:
		var x=40+col*285
		ui.text("16 ∶ 9" if col==0 else "16 ∶ 10",x,121,269,36,19,ui.GOLD,1,box)
		var presets=WIDE if col==0 else TALL
		for j in presets.size():
			var res=presets[j]
			var label="%d × %d"%[res.x,res.y]+("  全屏" if res==native else "")
			var option=ui.action(label,x,164+j*46,269,40,_select.bind(res),"plain","",17,box)
			option.disabled=not _fits(win,res)
			choices[res]=option
	if not choices.has(native):
		choices[Vector2i.ZERO]=ui.action("全屏  ·  %d × %d"%[native.x,native.y],40,493,554,42,_select.bind(Vector2i.ZERO),"plain","",17,box)
	hint=ui.label("",20,539,594,45,16,ui.MUTED,1,box)
	ui.action("取消",40,591,269,53,close,"plain","",19,box)
	ui.action("应用",325,591,269,53,_apply,"gold","",19,box)
	var initial=native if fullscreen and choices.has(native) else Vector2i.ZERO if fullscreen else win.size
	_select(initial)

func _select(pixels:Vector2i):
	selected=pixels
	for res in choices:
		var b=choices[res]
		b.set_meta("skin","on" if selected==res else "plain")
		b.queue_redraw()
	hint.text="灰色尺寸超出当前屏幕可用区域。应用后会记住设置。"

func _apply():
	var win=get_window()
	if not choices.has(selected) or not _fits(win,selected):
		hint.text="请选择当前屏幕可用的分辨率。"
		return
	_set_window(win,selected)
	var config=ConfigFile.new()
	config.set_value("display","size",selected)
	if config.save(FILE)!=OK:
		hint.text="分辨率已调整，无法保存偏好。"
		return
	close()
