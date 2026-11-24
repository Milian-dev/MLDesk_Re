extends RefCounted
# Offline English -> Chinese lookup over data/ecdict.txt (trimmed ECDICT, MIT license).
# The file is sorted by lowercase headword, one entry per line:
#   word \t phonetic \t english definition \t chinese translation \t exchange
# Lookups binary-search the file on disk, so nothing is held in memory.

const DICT_PATH := "res://data/ecdict.txt"
const FORM_ORDER := ["s", "p", "d", "i", "3", "r", "t"]
const FORM_NAMES := {
	"s": "plural",
	"p": "past",
	"d": "past participle",
	"i": "-ing",
	"3": "3rd person",
	"r": "comparative",
	"t": "superlative",
}
const ACCENT_COLOR := "#c47729"
const DIM_COLOR := "#b98756"

var _file: FileAccess
var _length := 0
var _space_re := RegEx.create_from_string("\\s+")


func normalize(query: String) -> String:
	var key := _space_re.sub(query.strip_edges().to_lower(), " ", true)
	return key.rstrip(".,!?;:\"").lstrip("\"")


# Returns [word, phonetic, definition, translation, exchange], or [] when missing.
func lookup(query: String) -> PackedStringArray:
	var key := normalize(query)
	if key.is_empty() or not _open():
		return PackedStringArray()

	var lo := 0
	var hi := _length
	while lo < hi:
		var mid := (lo + hi) / 2
		_seek_line_start(mid)
		if _file.get_position() >= _length:
			hi = mid
			continue
		var fields := _file.get_line().split("\t")
		var line_key := fields[0].to_lower()
		if line_key == key:
			while fields.size() < 5:
				fields.append("")
			return fields
		if line_key < key:
			lo = _file.get_position()
		else:
			hi = mid
	return PackedStringArray()


# BBCode text for a RichTextLabel.
func format_entry(query: String, headword_size: int = 22) -> String:
	var fields := lookup(query)
	if fields.is_empty():
		if normalize(query).is_empty():
			return ""
		return "[color=%s]No entry for \"%s\".[/color]" % [DIM_COLOR, _esc(query.strip_edges())]

	var text := "[color=%s][font_size=%d]%s[/font_size][/color]" % [ACCENT_COLOR, headword_size, _esc(fields[0])]
	if not fields[1].is_empty():
		text += "  [color=%s]/%s/[/color]" % [DIM_COLOR, _esc(fields[1])]
	text += "\n\n" + _esc(fields[3].replace("\\n", "\n").strip_edges())
	if not fields[2].is_empty():
		text += "\n\n[color=%s]%s[/color]" % [DIM_COLOR, _esc(fields[2].replace("\\n", "\n").strip_edges())]

	var forms := _format_forms(fields[0], fields[4])
	if not forms.is_empty():
		text += "\n\n" + forms
	return text


func _format_forms(word: String, exchange: String) -> String:
	if exchange.is_empty():
		return ""
	var parsed := {}
	for part in exchange.split("/", false):
		var pair := part.split(":", true, 1)
		if pair.size() == 2:
			parsed[pair[0]] = pair[1]

	var lines := PackedStringArray()
	if parsed.has("0") and parsed["0"].to_lower() != word.to_lower():
		lines.append("[color=%s]base form:[/color] %s" % [DIM_COLOR, _esc(parsed["0"])])
	for code in FORM_ORDER:
		if parsed.has(code) and parsed[code] != "":
			lines.append("[color=%s]%s:[/color] %s" % [DIM_COLOR, FORM_NAMES[code], _esc(parsed[code])])
	return "\n".join(lines)


# Moves to the first line that starts at or after offset (raw bytes, so no
# UTF-8 decoding of a partial line).
func _seek_line_start(offset: int) -> void:
	if offset == 0:
		_file.seek(0)
		return
	_file.seek(offset - 1)
	while _file.get_position() < _length and _file.get_8() != 10:
		pass


func _open() -> bool:
	if _file != null:
		return true
	_file = FileAccess.open(DICT_PATH, FileAccess.READ)
	if _file == null:
		push_warning("Dictionary not found: %s" % DICT_PATH)
		return false
	_length = _file.get_length()
	return true


func _esc(s: String) -> String:
	return s.replace("[", "[lb]")
