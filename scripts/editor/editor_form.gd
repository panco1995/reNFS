class_name EditorForm
extends VBoxContainer
## 编辑器右侧的属性表单。
##
## 字段是数据给的（不是写死的）：每个字段 { key, label, type, value, options }，
## type 是 "num" / "text" / "enum" / "bool"。值改了发 `field_changed`。
##
## 继承的是 VBoxContainer —— 继承普通 Control 的话子节点全叠在 (0,0)，
## 一行一行摞在一起看不见。

signal field_changed(key: String, text: String)

const ROW_H := 26.0

var _fields: Array = []
var _rows: Array = []
## 重建字段时置位：拆旧行会触发 focus_exited，没有这道闸就会
## 「重建 → focus_exited → 再重建」地绕圈。
var _muted := false


func _ready() -> void:
	custom_minimum_size = Vector2(0, 0)
	add_theme_constant_override("separation", 4)


## 换一批字段。fields: [{ key, label, type, value, options }]
func set_fields(fields: Array) -> void:
	_muted = true
	_fields = fields
	for r in _rows:
		if is_instance_valid(r):
			# 先从树上摘下来再释放：摘下来这一步是同步的，
			# focus_exited 会在 _muted 还亮着的时候发出来。
			remove_child(r)
			r.queue_free()
	_rows.clear()
	for f in fields:
		var fd: Dictionary = f
		_add_row(fd)
	_muted = false
	queue_redraw()


func _add_row(fd: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.custom_minimum_size = Vector2(0, ROW_H)
	var name_label := Label.new()
	name_label.text = str(fd.get("label", fd.get("key", "")))
	name_label.custom_minimum_size = Vector2(92, 0)
	name_label.add_theme_font_size_override("font_size", 13)
	name_label.add_theme_color_override("font_color", Color("8d9ca6"))
	row.add_child(name_label)

	var type := str(fd.get("type", "text"))
	var key := str(fd.get("key", ""))
	var value := str(fd.get("value", ""))
	var edit: Control = null
	if type == "enum":
		var opt := OptionButton.new()
		var opts: Array = fd.get("options", [])
		for o in opts:
			opt.add_item(str(o))
		var idx := maxi(0, opts.find(value))
		opt.select(idx)
		opt.item_selected.connect(func(i: int):
			if _muted:
				return
			field_changed.emit(key, opt.get_item_text(i)))
		edit = opt
	else:
		var line := LineEdit.new()
		line.text = value
		line.placeholder_text = str(fd.get("placeholder", ""))
		line.custom_minimum_size = Vector2(0, 0)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.text_submitted.connect(func(t: String):
			if _muted:
				return
			field_changed.emit(key, t))
		line.focus_exited.connect(func():
			if _muted:
				return
			field_changed.emit(key, line.text))
		edit = line
	row.add_child(edit)
	add_child(row)
	_rows.append(row)


## 只改一个字段的值，不重建整张表。
## 拖动坡折点时每帧都要刷新数值 —— 重建整张表会每秒造几百个节点。
func update_field(key: String, value: String) -> void:
	for i in _rows.size():
		if i >= _fields.size():
			break
		if str(_fields[i].get("key", "")) != key:
			continue
		var row := _rows[i] as HBoxContainer
		for c in row.get_children():
			if c is LineEdit:
				(c as LineEdit).text = value
			elif c is OptionButton:
				var opt := c as OptionButton
				# get_item_index 收的是**id** 不是文字，得自己按文字找。
				for j in opt.get_item_count():
					if opt.get_item_text(j) == value:
						opt.select(j)
						break
		return


## 当前各字段的值
func values() -> Dictionary:
	var out := {}
	for i in _rows.size():
		if i >= _fields.size():
			break
		var row := _rows[i] as HBoxContainer
		for c in row.get_children():
			if c is LineEdit:
				out[str(_fields[i].get("key", ""))] = (c as LineEdit).text
			elif c is OptionButton:
				out[str(_fields[i].get("key", ""))] = (c as OptionButton).get_item_text((c as OptionButton).selected)
	return out
