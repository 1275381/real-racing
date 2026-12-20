extends SceneTree
## 大厅布局探针：交易行整页截图 + 超格检测（2026-12-21 排查用户「没有看到改动，
## 而且会超格看不见最右边」时立的工具；调大厅布局后跑一遍看图 + 看报告）：
##   1) 满配夹具（现金 60000、拥有全部专属配件枪 → ⑤区满行）打开交易行页签；
##   2) 右栏滚动容器置顶/置底各截一张：out/shot_market_top.png / _bottom.png；
##   3) 数值化报告（stdout，[lobby-layout] 行）：
##      [beyond-window] 大厅里任何可见控件的左右边缘超出窗口（2026-12-21 事故：
##        右栏最小宽被按钮行长文案撑到 914px，整列被推出窗口右缘 ~120px——
##        价格截断、「购买」钮和滚动条全在窗外。只比「控件 vs 所在滚动容器」
##        抓不到这种整列外溢，必须比窗口）；
##      [overflow]      滚动容器内左右边缘超出容器的可见控件；
##      [clipped]       按钮文字宽 > 按钮可用宽（clip_text 生效时文字被截）。
##   回归 test_huodai.gd 有同口径的无头断言（「交易行页面不超窗」「交易行按钮
##   文字不被裁」）；本探针多给图。
## 存档独立：user://huodai_save_lobbylayout.json（不碰真实档，也不碰 probe_ 档）。
## 运行：Godot --path huodai --audio-driver Dummy -s res://scripts/probe_lobby_layout.gd
##       （可加 -- --size=1512x982 模拟别的窗口尺寸；无头模式视口只有 64×64，
##         排版失真，本探针必须开窗跑）
## stdout 汇总：[lobby-layout] IMG <abs path>
##             [lobby-layout] DONE shots=<n> beyond=<n> overflow=<n> clipped=<n>
##             （退出码恒 0 无意义，数报告行；beyond/overflow/clipped 任一非 0 = 有超格）

const WATCHDOG_SEC := 150.0
const TAG := "[lobby-layout]"

var _m
var _done := false
var shots := 0
var beyond_n := 0
var overflow_n := 0
var clipped_n := 0


func frames(n: int) -> void:
	for i in n:
		await process_frame


func _watchdog() -> void:
	var deadline := Time.get_ticks_msec() + int(WATCHDOG_SEC * 1000.0)
	while Time.get_ticks_msec() < deadline:
		await create_timer(2.0).timeout
		if _done:
			return
	if not _done:
		print("%s 看门狗超时退出" % TAG)
		quit(2)


func _shot(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		print("%s SKIP %s（headless 无渲染目标）" % [TAG, path])
		return
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(path))
	shots += 1
	print("%s IMG %s" % [TAG, ProjectSettings.globalize_path(path)])


func _text_of(c: Control) -> String:
	if c is Button:
		return (c as Button).text
	if c is Label:
		return (c as Label).text
	return ""


## 大厅里任何可见控件的左右边缘超出窗口（整列外溢只能这样抓到）。
## get_global_rect() 在本探针里给的是大厅设计单位坐标（1512×982 实测：右栏
## x 620..1219 对应截图像素 751..1477 = ×1.212），所以窗口宽也要换成设计单位
func _beyond_report(scope: Node, tag: String) -> void:
	var vw: float = _m.lobby.get_viewport().get_visible_rect().size.x / maxf(_m.lobby.scale.x, 0.01)
	for c in scope.find_children("*", "Control", true, false):
		var ct := c as Control
		if not ct.is_visible_in_tree():
			continue
		var cr: Rect2 = ct.get_global_rect()
		if cr.end.x > vw + 1.0 or cr.position.x < -1.0:
			beyond_n += 1
			print("%s %s [beyond-window] %s '%s' x %.0f..%.0f（窗口宽 %.0f）" % [TAG, tag,
					ct.get_class(), _text_of(ct).substr(0, 40), cr.position.x, cr.end.x, vw])


## 滚动容器内左右边缘超出容器的可见控件
func _overflow_report(scope: Node, tag: String) -> void:
	for sc in scope.find_children("*", "ScrollContainer", true, false):
		var s := sc as ScrollContainer
		if not s.is_visible_in_tree():
			continue
		var sr: Rect2 = s.get_global_rect()
		print("%s %s SCROLL '%s' rect=%s vbar=%s page=%d" % [TAG, tag, s.name,
				str(sr), str(s.get_v_scroll_bar().visible), int(s.get_v_scroll_bar().max_value)])
		for c in s.find_children("*", "Control", true, false):
			var ct := c as Control
			if not ct.is_visible_in_tree():
				continue
			var cr: Rect2 = ct.get_global_rect()
			if cr.end.x > sr.end.x + 1.0 or cr.position.x < sr.position.x - 1.0:
				overflow_n += 1
				print("%s %s [overflow] %s '%s' x %.0f..%.0f（容器右缘 %.0f，超 %.0fpx）" % [
						TAG, tag, ct.get_class(), _text_of(ct).substr(0, 40),
						cr.position.x, cr.end.x, sr.end.x, cr.end.x - sr.end.x])


## 按钮文字是否被裁（文字宽 > 按钮可用宽）
func _clip_report(scope: Node, tag: String) -> void:
	for b in scope.find_children("*", "Button", true, false):
		var bt := b as Button
		if not bt.is_visible_in_tree() or bt.text == "":
			continue
		var f: Font = bt.get_theme_font("font")
		var tw: float = f.get_string_size(bt.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				bt.get_theme_font_size("font_size")).x
		var avail: float = bt.size.x - bt.get_theme_stylebox("normal").get_minimum_size().x
		if tw > avail + 0.5:
			clipped_n += 1
			print("%s %s [clipped] '%s' 文字 %.0fpx > 可用 %.0fpx（按钮 x %.0f..%.0f）" % [
					TAG, tag, bt.text.substr(0, 28), tw, avail,
					bt.get_global_rect().position.x, bt.get_global_rect().end.x])


func _initialize() -> void:
	_watchdog()
	# --size=WxH：模拟别的窗口尺寸（大厅按视口高度整体缩放，16:10 屏的设计宽
	# 只有 ~1250，比 16:9 的 1440 窄——右栏保底宽必须在这个宽度下也不溢出）
	var win := Vector2i(1440, 810)
	for ua_v in OS.get_cmdline_user_args():
		var ua := str(ua_v)
		if ua.begins_with("--size="):
			var parts := ua.substr(7).split("x")
			if parts.size() == 2:
				win = Vector2i(int(parts[0]), int(parts[1]))
	var suffix := "" if win == Vector2i(1440, 810) else "_%dx%d" % [win.x, win.y]
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
		DisplayServer.window_set_title("烽火地带 · 大厅布局探针（请勿关闭）")
	auto_accept_quit = false
	HDData.SAVE_PATH = "user://huodai_save_lobbylayout.json"
	DirAccess.make_dir_recursive_absolute("res://out")
	var main = load("res://main.tscn").instantiate()
	_m = main
	root.add_child(main)
	await frames(30)
	# 窗口尺寸必须在场景起来之后再设（_initialize 里设会被工程窗口设置覆盖）
	if DisplayServer.get_name() != "headless" and win != Vector2i(1440, 810):
		root.size = win
		await frames(10)   # size_changed → _apply_ui_scale → 重排版
	for act_off in ["hd_fire", "hd_scope"]:
		if InputMap.has_action(act_off):
			InputMap.action_erase_events(act_off)
	var st = main.stash
	st.tutorial_done = true
	st.cash = 60000
	for g in ["ash12", "m14", "mk4", "sr25", "sniper", "rifle"]:
		if not st.guns_owned.has(g):
			st.guns_owned.append(g)
	st.changed.emit()
	main.lobby.show_lobby()
	main.lobby.set_tab(2)
	var t0 := Time.get_ticks_msec()
	while main.lobby._thumbs._cache.is_empty() and Time.get_ticks_msec() - t0 < 15000:
		await process_frame
	await frames(240)   # 其余卡片的缩略图排队拍完
	print("%s 窗口 %s" % [TAG, str(DisplayServer.window_get_size())])
	await _shot("res://out/shot_market%s_top.png" % suffix)
	_beyond_report(main.lobby, "top")
	_overflow_report(main.lobby, "top")
	_clip_report(main.lobby, "top")
	# 所有可见滚动容器拉到最底再拍一张（右栏后段：⑥⑦⑤区）
	for sc in main.lobby.find_children("*", "ScrollContainer", true, false):
		var s := sc as ScrollContainer
		if not s.is_visible_in_tree():
			continue
		s.scroll_vertical = int(s.get_v_scroll_bar().max_value) + 2000
	await frames(6)
	await _shot("res://out/shot_market%s_bottom.png" % suffix)
	_beyond_report(main.lobby, "bottom")
	_overflow_report(main.lobby, "bottom")
	_clip_report(main.lobby, "bottom")
	print("%s DONE shots=%d beyond=%d overflow=%d clipped=%d" % [TAG, shots,
			beyond_n, overflow_n, clipped_n])
	_done = true
	quit(0)
