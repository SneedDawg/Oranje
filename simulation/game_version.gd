class_name GameVersion
extends RefCounted
## Which version of the game this is, such as "0.80". The second number is how many updates main has had, so it goes
## up by one with every merge and nobody has to raise it by hand.
## "0.80+2" is a branch with 2 commits that are not in main yet, and "edited" means files changed since the last commit.
##
## In a copy with git, git is asked. A copy without git, such as one delivered to a PC, reads STAMP, which
## tests/stamp_version.gd writes. STAMP is not kept on GitHub.

const STAMP := "res://version.json"
const UNKNOWN := {"number": "unknown", "commit": ""}

static var _found := {}


static func number() -> String:
	return _look().number


static func commit() -> String:
	return _look().commit


static func text() -> String:
	return "Version %s" % number()


static func _look() -> Dictionary:
	if _found.is_empty():
		_found = from_git()
		if _found.is_empty() and FileAccess.file_exists(STAMP):
			var stamp: Variant = JSON.parse_string(FileAccess.get_file_as_string(STAMP))
			if stamp is Dictionary and stamp.has_all(["number", "commit"]):
				_found = stamp
		if _found.is_empty():
			_found = UNKNOWN
	return _found


static func from_git() -> Dictionary:
	## Empty if this folder is not a git repository, or git is not installed.
	var folder := ProjectSettings.globalize_path("res://")
	if folder == "" or not (DirAccess.dir_exists_absolute(folder.path_join(".git")) or FileAccess.file_exists(folder.path_join(".git"))):
		return {}
	var hash := _git(["rev-parse", "--short=8", "HEAD"])
	if hash == "":
		return {}
	if _git(["status", "--porcelain", "--untracked-files=no"]) != "":
		hash += " edited"
	# A clone without the whole history would count too few updates.
	if _git(["rev-parse", "--is-shallow-repository"]) == "true":
		_git(["fetch", "--quiet", "--unshallow", "--filter=blob:none", "origin", "main"])
	var main := _git(["rev-list", "--count", "--first-parent", "origin/main"])
	if main == "" or _git(["rev-parse", "--is-shallow-repository"]) == "true":
		return {"number": "unknown", "commit": hash}
	var missing := int(_git(["rev-list", "--count", "--first-parent", "HEAD..origin/main"]))
	var own := int(_git(["rev-list", "--count", "--no-merges", "origin/main..HEAD"]))
	return {"number": "0.%d%s" % [int(main) - missing, "+%d" % own if own > 0 else ""], "commit": hash}


static func _git(arguments: Array) -> String:
	var output := []
	var all := PackedStringArray(["-C", ProjectSettings.globalize_path("res://")])
	all.append_array(PackedStringArray(arguments))
	return output[0].strip_edges() if OS.execute("git", all, output) == 0 else ""
