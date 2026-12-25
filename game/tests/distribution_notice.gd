extends SceneTree

func _initialize():
	var path=OS.get_cmdline_user_args()[0]
	var f=FileAccess.open(path,FileAccess.WRITE)
	if not f:
		quit(1)
		return
	f.store_line("Godot Engine 4.4.1")
	f.store_line(Engine.get_license_text())
	f.store_line("\nThird-party copyright notices")
	for component in Engine.get_copyright_info():
		f.store_line("\n"+component.name)
		for section in component.parts:
			for notice in section.copyright:
				f.store_line(notice)
			f.store_line(section.license)
	f.store_line("\nLicense texts")
	var notes=Engine.get_license_info()
	for name in notes:
		f.store_line("\n"+name)
		f.store_line(notes[name])
	f.close()
	print("Engine licence notice written")
	quit()
