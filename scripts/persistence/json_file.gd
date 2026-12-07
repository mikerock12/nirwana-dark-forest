class_name JsonFile
extends RefCounted


static func read(path: String, fallback: Dictionary) -> Dictionary:
	for candidate in [path, path + ".bak"]:
		if not FileAccess.file_exists(candidate):
			continue
		var parser := JSON.new()
		if parser.parse(FileAccess.get_file_as_string(candidate)) != OK:
			continue
		var parsed: Variant = parser.data
		if parsed is Dictionary:
			return parsed
	return fallback.duplicate(true)


static func write(path: String, data: Dictionary) -> Error:
	var absolute := ProjectSettings.globalize_path(path)
	var directory := absolute.get_base_dir()
	var made := DirAccess.make_dir_recursive_absolute(directory)
	if made != OK and made != ERR_ALREADY_EXISTS:
		return made
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(data, "\t", true))
	file.flush()
	file.close()
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(temporary)) != OK or not parser.data is Dictionary:
		return ERR_INVALID_DATA
	if FileAccess.file_exists(path):
		DirAccess.copy_absolute(absolute, absolute + ".bak")
	var result := DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), absolute)
	if result != OK and FileAccess.file_exists(path):
		var removed := DirAccess.remove_absolute(absolute)
		if removed == OK:
			result = DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), absolute)
	return result
