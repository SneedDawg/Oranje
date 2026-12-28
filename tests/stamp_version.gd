extends SceneTree
## Writes the version into version.json, for a copy of the game that goes somewhere without git:
##   godot --headless --path . -s res://tests/stamp_version.gd
## Copy version.json along with the game.


func _init() -> void:
	var version := GameVersion.from_git()
	if version.is_empty() or version.number == "unknown":
		print("Git could not tell the version. Nothing was written.")
		quit(1)
		return
	FileAccess.open(GameVersion.STAMP, FileAccess.WRITE).store_string(JSON.stringify(version))
	print("%s, %s" % [GameVersion.text(), version.commit])
	quit()
