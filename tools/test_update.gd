extends SceneTree

func _init() -> void:
	var um = load("res://autoload/update_manager.gd").new()
	root.add_child(um)
	um.manifest_url = "http://127.0.0.1:8791/version.json"
	um.auto_install = false
	await process_frame
	um.open_update_ui()
	print("UI created: ", um._ui != null, " state=", um._ui_state)
	await um.check_finished
	print("CHECK has_update=", um.has_update, " latest=", um.latest_version_name, " code=", um.latest_version_code, " err=", um._last_error, " state=", um._ui_state)
	if um.has_update:
		um._start_download()
		var t0 := Time.get_ticks_msec()
		while um._downloading and Time.get_ticks_msec() - t0 < 20000:
			await process_frame
		var exists := FileAccess.file_exists("user://update.apk")
		var sz := -1
		if exists:
			var f := FileAccess.open("user://update.apk", FileAccess.READ)
			sz = f.get_length()
			f.close()
		print("DOWNLOAD done=", not um._downloading, " progress=", snappedf(um._download_progress, 0.01), " state=", um._ui_state, " exists=", exists, " size=", sz)
		print("SHA got=", um._sha256_file("user://update.apk"), " want=", um.latest_sha256)
	quit(0)
