class_name EditorYaml
extends RefCounted
## 行级 YAML 文档 —— 编辑器改赛道的底层。
##
## 为什么不做完整 YAML 解析：赛道的描述文件里注释比数据还多（坡度剖面怎么定的、
## 为什么是回头弯不是发夹弯……），**整份重写会把这些注释全冲掉**。所以这里只做
## 「找块 → 读一行 flow map → 按行补丁」，改完写回时**原文件的注释和排版原样
## 保留**，只有被动过的那几行会变。
##
## 够用的子集（赛道描述实际用到的那些）：
##   key:            块映射的键
##   - item          序列条目（`- ` 后面可以是 flow map，也可以是 `key: value`）
##   { a: 1, b: 2 }  flow map（一个条目挤在一行里）
##   [a, b, c]       flow 序列
##   # 注释          行注释；空行和注释行在块里可以随便放

var lines: PackedStringArray = PackedStringArray()


func load_text(text: String) -> void:
	lines = PackedStringArray()
	for line in text.split("\n"):
		lines.append(line)
	# 文件末尾的空行是 split 的产物，还原成原来那样（末尾一个换行）
	if lines.size() > 0 and lines[lines.size() - 1] == "":
		lines.remove_at(lines.size() - 1)


func get_text() -> String:
	# 文件末尾的换行要补回去 —— load_text 把 split 出来的末尾空元素删了，
	# 不补回去的话每保存一次，文件末尾的换行就少一个。
	return "\n".join(lines) + "\n"


func clone() -> EditorYaml:
	var y := EditorYaml.new()
	y.lines = lines.duplicate()
	return y


func copy_from(other: EditorYaml) -> void:
	lines = other.lines.duplicate()


# ---------------------------------------------------------------- 行的解析

## 一行的缩进（空格数）
static func indent_of(line: String) -> int:
	var n := 0
	while n < line.length() and line[n] == " ":
		n += 1
	return n


## 一行去掉缩进和行尾注释后的内容
static func code_of(line: String) -> String:
	var s := line.strip_edges()
	if s.begins_with("#"):
		return ""
	# 去掉行尾注释（引号里的 # 不算）
	var in_quote := false
	var quote_char := ""
	for i in s.length():
		var ch: String = s[i]
		if in_quote:
			if ch == quote_char:
				in_quote = false
		elif ch == "\"" or ch == "'":
			in_quote = true
			quote_char = ch
		elif ch == "#" and (i == 0 or s[i - 1] == " "):
			return s.substr(0, i).strip_edges()
	return s


## 空行 / 纯注释行 —— 找块的时候跳过它们
static func is_skippable(line: String) -> bool:
	var s := line.strip_edges()
	return s == "" or s.begins_with("#")


## 这一行是不是序列条目（`- ` 开头）
static func is_item(line: String) -> bool:
	return code_of(line).begins_with("-")


## 序列条目 `- ` 后面的内容
static func item_body(line: String) -> String:
	var code := code_of(line)
	if not code.begins_with("-"):
		return ""
	return code.substr(1).strip_edges()


# ---------------------------------------------------------------- 找块

## 按路径找块。路径元素是键名（String）或序列下标（int）：
##
##   find_block(["routes"])              → routes 这一块
##   find_block(["routes", 0])           → routes 的第 0 个条目（main）
##   find_block(["routes", 0, "control_points"])
##
## 返回 { start, end, header, indent }：start/end 是块里的行范围（end 不含），
## header 是块头那一行，indent 是块内直接子元素的缩进。找不到返回空字典。
func find_block(path: Array) -> Dictionary:
	var lo := 0
	var hi := lines.size()
	var cur_indent := 0
	var header := -1
	for step in path:
		var found := -1
		if step is int:
			var want := int(step)
			var count := 0
			for i in range(lo, hi):
				if is_skippable(lines[i]):
					continue
				if indent_of(lines[i]) != cur_indent or not is_item(lines[i]):
					continue
				count += 1
				if count == want + 1:
					found = i
					break
		else:
			var key := str(step)
			for i in range(lo, hi):
				if is_skippable(lines[i]):
					continue
				if indent_of(lines[i]) != cur_indent:
					continue
				var code := code_of(lines[i])
				if not code.begins_with(key + ":"):
					continue
				var rest := code.substr(key.length() + 1).strip_edges()
				if rest != "" and not rest.begins_with("#"):
					continue  # 这行有值（标量），不是块
				found = i
				break
		if found < 0:
			return {}
		header = found
		lo = found + 1
		hi = _block_end(lo, cur_indent)
		var child := -1
		for i in range(lo, hi):
			if is_skippable(lines[i]):
				continue
			child = indent_of(lines[i])
			break
		cur_indent = child if child >= 0 else cur_indent + 2
	return {"start": lo, "end": hi, "header": header, "indent": cur_indent}


## 从 lo 开始，缩进大于 indent 的行到哪儿为止
func _block_end(lo: int, indent: int) -> int:
	var i := lo
	while i < lines.size():
		if is_skippable(lines[i]):
			i += 1
			continue
		if indent_of(lines[i]) <= indent:
			break
		i += 1
	return i


## 块里的序列条目（每个都是一行 flow map）
## 返回 [{ line, values: {key: 原始值文本}, order: [key…] }]
func seq_items(block: Dictionary) -> Array:
	var out: Array = []
	if block.is_empty():
		return out
	var indent := int(block.get("indent", 0))
	for i in range(int(block.start), int(block.end)):
		if is_skippable(lines[i]):
			continue
		if indent_of(lines[i]) != indent or not is_item(lines[i]):
			continue
		var body := item_body(lines[i])
		if not body.begins_with("{"):
			continue
		var parsed := parse_flow_map(body)
		if parsed.is_empty():
			continue
		out.append({"line": i, "values": parsed["values"], "order": parsed["order"]})
	return out


## 块里的序列条目（flow map 和「`- key: value` + 缩进子键」两种都收）。
##
## 返回 [{ line, inline: {键: 原始值}, order: [键…], sub: {键: {line, value}} }]
##   inline —— 条目那一行上就有的键（`- { a: 1 }` 或 `- name: asphalt`）
##   sub   —— 条目下面缩进的键（`tex: …`、`from_s: …`），带各自的行号
func seq_items_full(block: Dictionary) -> Array:
	var out: Array = []
	if block.is_empty():
		return out
	var indent := int(block.get("indent", 0))
	for i in range(int(block.start), int(block.end)):
		if is_skippable(lines[i]):
			continue
		if indent_of(lines[i]) != indent or not is_item(lines[i]):
			continue
		var body := item_body(lines[i])
		var inline := {}
		var order: Array = []
		if body.begins_with("{"):
			var parsed := parse_flow_map(body)
			inline = parsed["values"]
			order = parsed["order"]
		else:
			var colon := _find_key_colon(body)
			if colon >= 0:
				var k: String = body.substr(0, colon).strip_edges()
				inline[k] = body.substr(colon + 1).strip_edges()
				order = [k]
		# 条目下面的缩进键
		var sub := {}
		var j := i + 1
		while j < int(block.end):
			if is_skippable(lines[j]):
				j += 1
				continue
			if indent_of(lines[j]) <= indent:
				break
			var code: String = code_of(lines[j])
			var c2 := _find_key_colon(code)
			if c2 >= 0:
				var k2: String = code.substr(0, c2).strip_edges()
				sub[k2] = {"line": j, "value": code.substr(c2 + 1).strip_edges()}
			j += 1
		out.append({"line": i, "inline": inline, "order": order, "sub": sub})
	return out


## 块头那一行的 flow map 值（`key: { a: 1 }`）
func map_value(block: Dictionary) -> Dictionary:
	if block.is_empty():
		return {}
	var header := int(block.get("header", -1))
	if header < 0 or header >= lines.size():
		return {}
	var code := code_of(lines[header])
	var colon := code.find(":")
	if colon < 0:
		return {}
	var rest := code.substr(colon + 1).strip_edges()
	if not rest.begins_with("{"):
		return {}
	var parsed := parse_flow_map(rest)
	return parsed["values"]


## 块头那一行的 flow 序列值（`key: [a, b]`）
func seq_value(block: Dictionary) -> Array:
	if block.is_empty():
		return []
	var header := int(block.get("header", -1))
	if header < 0 or header >= lines.size():
		return []
	var code := code_of(lines[header])
	var colon := code.find(":")
	if colon < 0:
		return []
	var rest := code.substr(colon + 1).strip_edges()
	if not rest.begins_with("["):
		return []
	return parse_flow_seq(rest)


# ---------------------------------------------------------------- flow map

## 解析 `{ a: 1, b: [2, 3] }` → { values: {a: "1", b: "[2, 3]"}, order: ["a", "b"] }
static func parse_flow_map(text: String) -> Dictionary:
	var s := text.strip_edges()
	if not s.begins_with("{"):
		return {}
	var end := s.rfind("}")
	if end <= 0:
		return {}
	var body := s.substr(1, end - 1)
	var values := {}
	var order: Array = []
	for part in split_top_level(body, ","):
		var p: String = str(part).strip_edges()
		if p == "":
			continue
		var colon := _find_key_colon(p)
		if colon < 0:
			continue
		var key: String = p.substr(0, colon).strip_edges()
		var value: String = p.substr(colon + 1).strip_edges()
		values[key] = value
		order.append(key)
	return {"values": values, "order": order}


## 解析 `[a, b, c]` → ["a", "b", "c"]
static func parse_flow_seq(text: String) -> Array:
	var s := text.strip_edges()
	if not s.begins_with("["):
		return []
	var end := s.rfind("]")
	if end <= 0:
		return []
	var body := s.substr(1, end - 1)
	var out: Array = []
	for part in split_top_level(body, ","):
		var p: String = str(part).strip_edges()
		if p != "":
			out.append(p)
	return out


## 按顶层逗号切分（括号里面的逗号不算）
static func split_top_level(text: String, sep: String) -> Array:
	var out: Array = []
	var depth := 0
	var in_quote := false
	var quote_char := ""
	var start := 0
	for i in text.length():
		var ch: String = text[i]
		if in_quote:
			if ch == quote_char:
				in_quote = false
			continue
		if ch == "\"" or ch == "'":
			in_quote = true
			quote_char = ch
			continue
		if ch == "[" or ch == "{" or ch == "(":
			depth += 1
		elif ch == "]" or ch == "}" or ch == ")":
			depth -= 1
		elif ch == sep and depth == 0:
			out.append(text.substr(start, i - start))
			start = i + 1
	out.append(text.substr(start))
	return out


## 一段 `key: value` 里冒号的位置（跳过引号里的冒号）
static func _find_key_colon(text: String) -> int:
	var in_quote := false
	var quote_char := ""
	for i in text.length():
		var ch: String = text[i]
		if in_quote:
			if ch == quote_char:
				in_quote = false
			continue
		if ch == "\"" or ch == "'":
			in_quote = true
			quote_char = ch
			continue
		if ch == ":":
			return i
	return -1


# ---------------------------------------------------------------- 改写

## 改一行 flow map 里的某个值，**其它键的排版原样不动**。
##
## 传的是值的原始文本（"8.0" / "[1.0, 2.0, 3.0]"）。返回是否改成了。
func set_flow_value(line: int, key: String, value_text: String) -> bool:
	if line < 0 or line >= lines.size():
		return false
	var text := lines[line]
	var open := text.find("{")
	var close := text.rfind("}")
	if open < 0 or close <= open:
		return false
	var prefix := text.substr(0, open + 1)
	var body := text.substr(open + 1, close - open - 1)
	var suffix := text.substr(close)
	var parts := split_top_level(body, ",")
	var changed := false
	var rebuilt := PackedStringArray()
	for part in parts:
		var p: String = str(part)
		var lead := ""
		while p.length() > 0 and p[0] == " ":
			lead += " "
			p = p.substr(1)
		var colon := _find_key_colon(p)
		if colon < 0:
			rebuilt.append(str(part))
			continue
		var k: String = p.substr(0, colon).strip_edges()
		var sep_ws: String = p.substr(colon + 1)
		var value: String = sep_ws.strip_edges()
		var value_lead := ""
		var vi := 0
		while vi < sep_ws.length() and sep_ws[vi] == " ":
			value_lead += " "
			vi += 1
		if k == key:
			value = value_text
			changed = true
		rebuilt.append(lead + k + ":" + value_lead + value)
	lines[line] = prefix + ",".join(rebuilt) + suffix
	return changed


## 改一行 flow map 里的某个值；键不存在就补到末尾。
##
## `set_flow_value` 只改已有的键 —— 像横截面的 `dz_to` 这种可省略的字段，
## 给一条原本没写它的带子加上时，那个函数会返回 false 什么都不干。
func set_flow_value_or_add(line: int, key: String, value_text: String) -> bool:
	if line < 0 or line >= lines.size():
		return false
	if set_flow_value(line, key, value_text):
		return true
	var text := lines[line]
	var open := text.find("{")
	var close := text.rfind("}")
	if open < 0 or close <= open:
		return false
	var body := text.substr(open + 1, close - open - 1)
	var core := body.strip_edges()
	if core == "":
		lines[line] = text.substr(0, open + 1) + " " + key + ": " + value_text + " " + text.substr(close)
		return true
	# 空格照现有写法抄：`{ a: 1, b: 2 }` 逗号后面有空格、大括号里有空格
	var lead := " " if body.begins_with(" ") else ""
	var trail := " " if body.ends_with(" ") else ""
	var pad := ", " if lead != "" or core.contains(", ") else ","
	lines[line] = text.substr(0, open + 1) + lead + core + pad + key + ": " + value_text + trail + text.substr(close)
	return true


## 从一行 flow map 里删掉一个键。可省略的字段清空 = 删掉它。
func remove_flow_value(line: int, key: String) -> bool:
	if line < 0 or line >= lines.size():
		return false
	var text := lines[line]
	var open := text.find("{")
	var close := text.rfind("}")
	if open < 0 or close <= open:
		return false
	var prefix := text.substr(0, open + 1)
	var body := text.substr(open + 1, close - open - 1)
	var suffix := text.substr(close)
	var rebuilt := PackedStringArray()
	var removed := false
	for part in split_top_level(body, ","):
		var p: String = str(part)
		var stripped := p.strip_edges()
		var colon := _find_key_colon(stripped)
		if colon >= 0 and stripped.substr(0, colon).strip_edges() == key:
			removed = true
			continue
		rebuilt.append(p)
	if not removed:
		return false
	lines[line] = prefix + ",".join(rebuilt) + suffix
	return true


## 整行替换
func replace_line(line: int, text: String) -> void:
	if line < 0 or line >= lines.size():
		return
	lines[line] = text


## 改一行上的 `key: value`（块映射里的缩进子键）。
##
## 缩进、键名和行尾注释都留着，只换值。
func set_line_value(line: int, key: String, value_text: String) -> bool:
	if line < 0 or line >= lines.size():
		return false
	var raw := lines[line]
	var indent := indent_of(raw)
	var rest := raw.substr(indent)
	var comment := ""
	var ci := _comment_pos(rest)
	if ci >= 0:
		comment = rest.substr(ci).strip_edges()
		rest = rest.substr(0, ci)
	var colon := _find_key_colon(rest)
	if colon < 0:
		return false
	var k := rest.substr(0, colon).strip_edges()
	if k != key:
		return false
	var tail := " " + value_text
	if comment != "":
		tail += "  " + comment
	lines[line] = raw.substr(0, indent) + key + ":" + tail
	return true


## 行尾注释的位置（引号里的 # 不算）
static func _comment_pos(text: String) -> int:
	var in_quote := false
	var quote_char := ""
	for i in text.length():
		var ch: String = text[i]
		if in_quote:
			if ch == quote_char:
				in_quote = false
			continue
		if ch == "\"" or ch == "'":
			in_quote = true
			quote_char = ch
			continue
		if ch == "#" and i > 0 and text[i - 1] == " ":
			return i
	return -1


## 在某一行之后插入一行，返回新行的行号（-1 表示没插进去）
func insert_line(after: int, text: String) -> int:
	var at := after + 1
	lines.insert(at, text)
	return at


## 删掉一行
func remove_line(line: int) -> void:
	if line < 0 or line >= lines.size():
		return
	lines.remove_at(line)


## 在文件末尾追加一行
func append_line(text: String) -> int:
	lines.append(text)
	return lines.size() - 1


# ---------------------------------------------------------------- 格式化

## 一行 flow map 的规范写法：`- { key: value, … }`
static func format_flow_map(prefix: String, values: Dictionary, order: Array) -> String:
	var parts := PackedStringArray()
	for k in order:
		if not values.has(k):
			continue
		parts.append("%s: %s" % [str(k), str(values[k])])
	return "%s{ %s }" % [prefix, ", ".join(parts)]


## 数字的规范写法：整数就写整数，小数保留两位
static func num(v: float) -> String:
	if is_equal_approx(v, roundf(v)):
		return str(int(roundf(v)))
	return "%.2f" % v
