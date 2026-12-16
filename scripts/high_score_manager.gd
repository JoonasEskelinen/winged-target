extends Node
## Autoload. Persists the arcade Top-5 Hall of Fame high scores in user://hall_of_fame.json.

const SAVE_PATH := "user://hall_of_fame.json"
const SAVE_VERSION := 2
const MAX_ENTRIES := 5
const MAX_NAME_LENGTH := 7

var _entries: Array[Dictionary] = []
var _loaded: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load()


func get_entries() -> Array[Dictionary]:
	if not _loaded:
		_load()
	var copy: Array[Dictionary] = []
	for entry in _entries:
		copy.append(entry.duplicate())
	return copy


func qualifies(new_score: int) -> bool:
	if not _loaded:
		_load()
	if new_score <= 0:
		return false
	if _entries.size() < MAX_ENTRIES:
		return true
	var last: Dictionary = _entries[_entries.size() - 1]
	var cutoff: int = int(last.get("score", 0))
	return new_score > cutoff


func is_allowed_name_char(code: int) -> bool:
	var is_ascii_letter := code >= 65 and code <= 90
	var is_digit := code >= 48 and code <= 57
	var is_nordic := code == 196 or code == 197 or code == 214
	return is_ascii_letter or is_digit or is_nordic


func sanitize_initials(raw: String) -> String:
	var upper := raw.strip_edges().to_upper()
	var clean := ""
	for i in upper.length():
		var code := upper.unicode_at(i)
		if is_allowed_name_char(code):
			clean += upper.substr(i, 1)
			if clean.length() >= MAX_NAME_LENGTH:
				break
	if clean.is_empty():
		return "PLAYER"
	return clean


func add_score(raw_initials: String, new_score: int) -> int:
	if not _loaded:
		_load()
	if new_score <= 0:
		return -1
	var initials := sanitize_initials(raw_initials)
	var inserted: Dictionary = {
		"initials": initials,
		"score": new_score,
	}
	_entries.append(inserted)
	_sort_and_trim()
	_save()
	for i in _entries.size():
		var item: Dictionary = _entries[i]
		if item == inserted:
			return i + 1
	return -1


func reset_scores() -> void:
	_entries.clear()
	_loaded = true
	_save()


func format_score(value: int) -> String:
	var neg := value < 0
	var digits := str(absi(value))
	var out := ""
	var count := 0
	for i in range(digits.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = "," + out
		out = digits.substr(i, 1) + out
		count += 1
	return "-" + out if neg else out


func _load() -> void:
	_loaded = true
	_entries.clear()
	var valid_save := false
	if FileAccess.file_exists(SAVE_PATH):
		var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
		if file != null:
			var json_text := file.get_as_text()
			file.close()
			var parsed: Variant = JSON.parse_string(json_text)
			if typeof(parsed) == TYPE_DICTIONARY:
				var data := parsed as Dictionary
				if int(data.get("version", 0)) == SAVE_VERSION and typeof(data.get("entries")) == TYPE_ARRAY:
					valid_save = true
					var raw_list: Array = data["entries"] as Array
					for item_var: Variant in raw_list:
						if typeof(item_var) == TYPE_DICTIONARY:
							var item: Dictionary = item_var as Dictionary
							var sc: int = int(item.get("score", 0))
							if sc <= 0:
								continue
							var ini: String = sanitize_initials(str(item.get("initials", "PLAYER")))
							_entries.append({
								"initials": ini,
								"score": sc,
							})
	if not valid_save:
		_entries.clear()
		_save()
	else:
		_sort_and_trim()


func _sort_and_trim() -> void:
	_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("score", 0)) > int(b.get("score", 0))
	)
	while _entries.size() > MAX_ENTRIES:
		_entries.pop_back()


func _save() -> void:
	var payload: Array = []
	for entry in _entries:
		payload.append(entry)
	var data: Dictionary = {
		"version": SAVE_VERSION,
		"entries": payload,
	}
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data, "\t"))
		file.close()
