extends SceneTree

func _init():
	var args = OS.get_cmdline_user_args()
	var index = args.find("--output")
	if index<0 or index+1>=args.size():
		quit(1)
		return
	var file = FileAccess.open(args[index+1],FileAccess.WRITE)
	if file==null:
		quit(1)
		return
	file.store_string("GODOT ENGINE\n\n"+Engine.get_license_text()+"\n\nTHIRD-PARTY COPYRIGHT NOTICES\n\n"+JSON.stringify(Engine.get_copyright_info(),"\t")+"\n\nTHIRD-PARTY LICENSES\n\n")
	var licenses = Engine.get_license_info()
	var names = licenses.keys()
	names.sort()
	for name in names: file.store_string(str(name)+"\n\n"+str(licenses[name])+"\n\n")
	file.close()
	quit(0)
