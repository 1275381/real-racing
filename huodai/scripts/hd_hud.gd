class_name HDHud
extends CanvasLayer
## 烽火地带 —— 对局内 HUD / 开镜覆盖 / 暂停菜单 / 结算页（移植 js/fps/hud.js 大厅组分区）。
## 全 Control + 自定义 _draw，零外部资源：HDData.ui_theme 系统中文字体链 + 字号/颜色 override，
## 军事暗色调。按 1440×810 设计，_apply_ui_scale 按视口高度整体缩放（全屏大屏不缩字）。
## 结构：_raid（对局层，set_raid_visible 开关）→ toast → 暂停菜单 → 结算页。
## 暂停菜单/结算页按键自处理（_input），通过 menu_* / result_* 信号通知 main；
## process_mode=ALWAYS：main 若用 get_tree().paused 暂停，菜单键仍可响应。

signal menu_restart
signal menu_range
signal menu_abort
signal result_restart
signal result_lobby
signal inv_close
signal inv_drop(zone: String, idx: int)     # zone ∈ "bag"/"rig"/"sec"
signal inv_move(zone: String, idx: int)     # Z 移入下一容器（目标映射在 main：bag→sec、rig/sec→bag）
signal inv_use(zone: String, idx: int)      # U 使用（"sec" 由 HUD 直接拒，不发）
signal inv_place_item(from_zone: String, idx: int, to_zone: String, x: int, y: int)  # 拖放精确锚
signal pad_dist(v: float)        # 靶场平板：固定靶距滑条（拖动实时发）
signal pad_mover(v: float)       # 靶场平板：移动靶滑条/三档快捷
signal pad_mode(i: int)          # 靶场平板：移动速度四档按钮
signal pad_armor(lv: int)        # 靶场平板：假人护甲 1~6 按钮
signal pad_hp(v: float)          # 靶场平板：假人血量 100~800 滑条
signal pad_gun(gid: String)      # 靶场平板：「自由选枪」页点了某把枪（免费试打，不需要拥有）
signal pad_fit(key: String, id: String)   # 靶场平板：临时配件点了某项（瞄具/握把/弹种 = 选中件，消音器/增高架/专属件 "1" = 开）
signal pad_fit_reset             # 靶场平板：「恢复我的真实装配」（临时层整层撤掉）
signal pad_closed

const COL_TEXT := Color(0.85, 0.87, 0.82)
const COL_ACCENT := Color(1, 0.7, 0.36)
const COL_OK := Color(0.49, 0.89, 0.66)
const COL_LOW := Color(1.0, 0.48, 0.27)
const COL_LOSE := Color(1.0, 0.35, 0.25)
const SEG_N := 10                   # 血条段数
const PIP_MAX := 12                 # HUD 背包格点上限：≤12 逐格 pip，>12 改比例条（36 pip 过密）
const TOAST_MAX := 3                # toast 队列上限
const TOAST_LIFE := 3.2
const DESIGN_H := 810.0             # UI 设计基准高度（1440×810），缩放 = 视口高 / 此值

var menu_visible: bool = false
var result_visible: bool = false
var inv_visible: bool = false

var _base: Control
var _flash_rect: ColorRect   # 闪光弹白屏（阶段 D）
var _brief_box: VBoxContainer   # 开局简报卡组（2026-10-24：开局信息卡片化）
var _brief_t := 0.0
const BRIEF_LIFE := 12.0     # 简报停留秒数（尾段 1.5s 渐隐）
var _raid: Control
var _center: CenterLayer
var _scope_ov: ScopeOverlay
var _danger_vg: EdgeVignette
var _danger_panel: Control
var _ammo_label: Label
var _cal_label: Label   # 弹药口径铭牌（caliber_of 缺键隐藏——AR57 验收特征12）
var _health_num: Label
var _segs: Array = []
var _bag_label: Label
var _bag_pips: HBoxContainer
var _uses_label: Label
var _armor_row: HBoxContainer
var _armor_segs: Array = []
var _timer_label: Label
var _tut_panel: PanelContainer      # 首局引导（第四阶段）：左上步骤卡
var _tut_title: Label
var _tut_text: Label
var _tut_dots: Label
var _bag_cap := -1
var _pip_nodes: Array = []
var _pip_fill: ColorRect = null     # >12 格时改比例条（锚点比例填充），pip 模式为 null
var _score_label: Label
var _pad: Control                  # 靶场控制平板面板（2026-11-01：桌面平板 UI）
var _pad_slider: HSlider
var _pad_dist_lab: Label
var _pad_mover_slider: HSlider     # 移动靶距滑条（2026-11-01 二轮：靶道深 210m，移动靶也要能拉远）
var _pad_mover_lab: Label
var _pad_mover_btns: Array = []    # 三档 25/50/75 快捷按钮
var _pad_armor_btns: Array = []    # 一甲~六甲按钮（2026-11-01）
var _pad_hp_slider: HSlider        # 假人血量滑条 100~800
var _pad_hp_lab: Label
var _ttk_label: Label              # 左上角 TTK（靶场专属）
var _pad_mode_btns: Array = []     # 慢/中/快/随机 toggle 按钮
var pad_open: bool = false
var _pad_panel: PanelContainer       # 平板外框（两页尺寸不同，切页改偏移）
var _pad_page_target: VBoxContainer  # 「靶标设置」页（原控制项）
var _pad_page_gun: VBoxContainer     # 「自由选枪」页（2026-12-25）
var _pad_tab: int = 0                # 当前页：0 靶标设置 / 1 自由选枪（跨开关记忆）
var _pad_tab_btns: Array = []
var _pad_gun_chips: HBoxContainer    # 类目页签（步枪/冲锋枪/机枪/霰弹枪/狙击步枪）
var _pad_gun_chip_btns: Array = []   # 类目页签按钮（与 _pad_gun_chip_map 同下标）
var _pad_gun_chip_map: Array = []    # 类目页签按钮 → groups 下标（空类目不出页签）
var _pad_gun_grid: GridContainer     # 当前类目的枪按钮
var _pad_gun_btns: Dictionary = {}   # 枪 id → 按钮（仅当前类目）
var _pad_gun_brief: Label            # 速览：所指/当前枪的名称、持有与价格、简介
var _pad_gun_groups: Array = []      # main 喂入：[{name, guns:[{id,name,short,price,owned,desc}]}]
var _pad_gun_grp: int = 0            # 当前类目的 groups 下标
var _pad_gun_cur: String = ""        # 当前上手的枪 id
var _pad_fit_box: VBoxContainer      # 「临时配件」栏各行容器（2026-12-25，选枪页右栏）
var _pad_fit_title: Label            # 临时配件栏标题（枪名 + 临时/真实态）
var _pad_fit_rows: Array = []        # main 喂入：[{key, label, items:[{id,name,owned,on,desc}]}]
var _pad_fit_btns: Dictionary = {}   # "key|id" → 按钮（断言/探针按压下态）
var _pad_fit_gun_name: String = ""   # 标题里的枪名
var _pad_fit_trial: bool = false     # 标题态：true = 有临时件在生效
var _score_seen := false
var _extract_panel: Control
var _extract_label: Label
var _extract_bar: ProgressBar
var _toast_box: VBoxContainer
var _toasts: Array = []             # [{node, t, dur}]
var _compass: CompassBar
var _hit_ind: HitIndicator
var _feed_box: VBoxContainer
var _feeds: Array = []              # [{node, t}] 右侧信息流（击杀/拾取/背包）
const FEED_MAX := 5
const FEED_LIFE := 5.0
var _menu: Control
var _menu_title: Label
var _menu_sub: Label
var _menu_rows: Array = []               # 三行选项 Label（靶场模式末行隐藏）
## 实战暂停菜单二次确认（2026-11 合理性检查）：1/2/3 恰是切枪/医疗包键，旧版误按 Esc 后
## 再按一下就「视同阵亡」丢光装备——现在同键 1.6 s 内按第二次才执行；开菜单 0.3 s 内不收键
const MENU_CONFIRM_MS := 1600
const MENU_GRACE_MS := 300
const RESULT_GRACE_MS := 800             # 结算页出现 0.8 s 内不收键（换弹按 R 不会秒开下一局）
var _menu_arm_code := -1
var _menu_arm_ms := 0
var _menu_open_ms := 0
var _result_open_ms := 0
var _menu_esc: Label
var _menu_kind := "mission"              # 菜单模式：mission 实战 / range 靶场（main 在模式流转处同步）
var _result: Control
var _result_title: Label
var _result_rank: Label
var _result_stats: Label
var _result_lines: VBoxContainer
var _inv: Control
var _inv_title: Label
var _inv_rig_label: Label
var _inv_bag_label: Label
var _inv_sec_label: Label
var _inv_detail: Label
var _inv_help: Label
var _inv_move_btn: Button
var _inv_bag: Array = []
var _inv_rig: Array = []
var _inv_sec: Array = []
var _inv_cap := 2
var _inv_bp_dim := Vector2i(4, 3)   # 背包网格形状（默认 bp0；main 经 set_inv_dims/show 可选参同步装备档）
var _inv_rig_dim := Vector2i(4, 2)  # 胸挂网格形状（默认 rg0）
var _inv_zone := "bag"              # 选中栏："rig"/"bag"/"sec"
var _inv_cx := 0                    # 选中格坐标（栏内本地 x）
var _inv_cy := 0                    # 选中格坐标（栏内本地 y）
var _inv_views := {}                # zone -> GridBagView（三栏自绘视图）
var _inv_ghost: Control             # 拖放 ghost（全屏覆盖层，只画不收鼠标）
var _inv_drag := {}                 # 非空 = 拖放中 {zone, idx, w, h, icon, rarity}
var _inv_drag_pos := Vector2.ZERO   # ghost 左上角（本层全局坐标）
var _inv_drag_off := Vector2.ZERO   # ghost 抓取偏移（居中跟随）
var _inv_drag_over := ""            # 拖放悬停栏 zone（空 = 栏外）
var _ads_on := false                # true = 开镜（准星隐藏 + 覆盖层）
var _pulse_t := 0.0


func _init() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	if _base == null:
		setup()


## 构建全部界面层（幂等；对局 HUD 初始隐藏）
func setup() -> void:
	if _base != null:
		return
	_base = Control.new()
	_base.set_anchors_preset(Control.PRESET_FULL_RECT)
	_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_base.theme = HDData.ui_theme()   # 中文字体链设为 default_font，全部 Label/Button 继承
	add_child(_base)

	# 闪光弹白屏（阶段 D，最顶全屏）：throw 模块每帧喂强度 0..1
	_flash_rect = ColorRect.new()
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_rect.color = Color(1, 1, 1, 0)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_base.add_child(_flash_rect)

	# ---- 对局层（默认隐藏） ----
	_raid = Control.new()
	_raid.set_anchors_preset(Control.PRESET_FULL_RECT)
	_raid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raid.visible = false
	_base.add_child(_raid)

	# 危险区红边渐晕（最底）
	_danger_vg = EdgeVignette.new()
	_danger_vg.visible = false
	_raid.add_child(_danger_vg)

	# 撤离读条（底部中）
	_extract_panel = PanelContainer.new()
	var esb := _sb_flat(Color(0.02, 0.05, 0.03, 0.75), Color(COL_OK.r, COL_OK.g, COL_OK.b, 0.6), 1)
	esb.set_content_margin_all(8)
	_extract_panel.add_theme_stylebox_override("panel", esb)
	_extract_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_extract_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_extract_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_extract_panel.offset_left = -170
	_extract_panel.offset_top = -172
	_extract_panel.offset_right = 170
	_extract_panel.offset_bottom = -122
	_extract_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_extract_panel.visible = false
	_raid.add_child(_extract_panel)
	var evb := VBoxContainer.new()
	evb.add_theme_constant_override("separation", 4)
	_extract_panel.add_child(evb)
	_extract_label = _mk_label("撤离中 0%", 13, COL_OK)
	_extract_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	evb.add_child(_extract_label)
	_extract_bar = ProgressBar.new()
	_extract_bar.min_value = 0.0
	_extract_bar.max_value = 1.0
	_extract_bar.value = 0.0
	_extract_bar.show_percentage = false
	_extract_bar.custom_minimum_size = Vector2(320, 8)
	_extract_bar.add_theme_stylebox_override("background",
			_sb_flat(Color(0.1, 0.14, 0.11, 0.9), Color(0, 0, 0, 0), 0))
	_extract_bar.add_theme_stylebox_override("fill",
			_sb_flat(Color(COL_OK.r, COL_OK.g, COL_OK.b, 0.9), Color(0, 0, 0, 0), 0))
	evb.add_child(_extract_bar)

	# 右下弹药
	_ammo_label = _mk_label("30 / 150", 34, COL_TEXT)
	_ammo_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_ammo_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_ammo_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_ammo_label.offset_left = -300
	_ammo_label.offset_top = -108
	_ammo_label.offset_right = -26
	_ammo_label.offset_bottom = -56
	_ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_raid.add_child(_ammo_label)
	# 弹药口径铭牌（2026-11-27 AR57 R1 验收特征12：弹药计数下方小字常显
	# 型号——只 Guns.caliber_of 收录的枪显示，缺键隐藏 = 其他枪零改动）
	_cal_label = _mk_label("", 13, _dim(0.62))
	_cal_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_cal_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_cal_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_cal_label.offset_left = -300
	_cal_label.offset_top = -56
	_cal_label.offset_right = -26
	_cal_label.offset_bottom = -34
	_cal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_raid.add_child(_cal_label)

	# 左下背包格
	var bag_box := VBoxContainer.new()
	bag_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bag_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bag_box.offset_left = 24
	bag_box.offset_top = -152
	bag_box.offset_right = 280
	bag_box.offset_bottom = -102
	bag_box.add_theme_constant_override("separation", 4)
	bag_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raid.add_child(bag_box)
	_bag_label = _mk_label("背包 0/12", 12, COL_TEXT)
	bag_box.add_child(_bag_label)
	_bag_pips = HBoxContainer.new()
	_bag_pips.add_theme_constant_override("separation", 3)
	_bag_pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bag_box.add_child(_bag_pips)
	# 物资快捷键（第三阶段）：3 医疗包 · 4 止痛药 · 5 护甲板 · 6 弹药盒
	_uses_label = _mk_label("", 12, COL_TEXT)
	bag_box.add_child(_uses_label)
	bag_box.offset_top = -176

	# 左下血条（分段色条）+ 数字
	var hh := VBoxContainer.new()
	hh.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hh.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hh.offset_left = 24
	hh.offset_top = -96
	hh.offset_right = 340
	hh.offset_bottom = -24
	hh.add_theme_constant_override("separation", 4)
	hh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raid.add_child(hh)
	_health_num = _mk_label("100", 20, COL_TEXT)
	hh.add_child(_health_num)
	# 护甲条（蓝，有护甲才显示）
	_armor_row = HBoxContainer.new()
	_armor_row.add_theme_constant_override("separation", 3)
	_armor_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_armor_row.visible = false
	hh.add_child(_armor_row)
	_armor_segs.clear()
	for i in SEG_N:
		var aseg := ColorRect.new()
		aseg.custom_minimum_size = Vector2(26, 5)
		aseg.color = Color(0.14, 0.18, 0.15, 0.9)
		aseg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_armor_row.add_child(aseg)
		_armor_segs.append(aseg)
	var seg_row := HBoxContainer.new()
	seg_row.add_theme_constant_override("separation", 3)
	seg_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hh.add_child(seg_row)
	_segs.clear()
	for i in SEG_N:
		var seg := ColorRect.new()
		seg.custom_minimum_size = Vector2(26, 10)
		seg.color = Color(0.14, 0.18, 0.15, 0.9)
		seg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		seg_row.add_child(seg)
		_segs.append(seg)

	# 右上局时（第三阶段：25 分钟撤离窗口）
	_timer_label = _mk_label("", 18, COL_TEXT)
	_timer_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_timer_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_timer_label.offset_left = -300
	_timer_label.offset_right = -24
	_timer_label.offset_top = 14
	_timer_label.offset_bottom = 40
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_raid.add_child(_timer_label)

	# 左上首局引导卡（搜箱 → 看指南针 → 撤离；H 跳过）
	_tut_panel = PanelContainer.new()
	var tsb := _sb_flat(Color(0.02, 0.05, 0.03, 0.84), Color(COL_ACCENT.r, COL_ACCENT.g, COL_ACCENT.b, 0.75), 1)
	tsb.content_margin_left = 16
	tsb.content_margin_right = 16
	tsb.content_margin_top = 10
	tsb.content_margin_bottom = 10
	tsb.set_corner_radius_all(6)
	_tut_panel.add_theme_stylebox_override("panel", tsb)
	_tut_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tut_panel.position = Vector2(24, 18)
	_tut_panel.custom_minimum_size = Vector2(340, 0)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 4)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tut_panel.add_child(tv)
	_tut_title = _mk_label("", 15, COL_ACCENT)
	tv.add_child(_tut_title)
	_tut_text = _mk_label("", 16, COL_TEXT)
	_tut_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tut_text.custom_minimum_size = Vector2(320, 0)
	tv.add_child(_tut_text)
	_tut_dots = _mk_label("", 12, Color(COL_TEXT.r, COL_TEXT.g, COL_TEXT.b, 0.55))
	tv.add_child(_tut_dots)
	_tut_panel.visible = false
	_raid.add_child(_tut_panel)

	# 右上靶场计分（set_score 后常显）
	_score_label = _mk_label("得分 0 · 最佳 0", 15, COL_TEXT)
	_score_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_score_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_score_label.offset_left = -340
	_score_label.offset_top = 88
	_score_label.offset_right = -24
	_score_label.offset_bottom = 114
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_score_label.visible = false
	_raid.add_child(_score_label)

	# 危险横幅（顶部中，红边渐晕已建）
	_danger_panel = PanelContainer.new()
	var dsb := _sb_flat(Color(0.36, 0.07, 0.03, 0.62), Color(1.0, 0.45, 0.25, 0.8), 1)
	dsb.content_margin_left = 26
	dsb.content_margin_right = 26
	dsb.content_margin_top = 5
	dsb.content_margin_bottom = 5
	_danger_panel.add_theme_stylebox_override("panel", dsb)
	_danger_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_danger_panel.offset_top = 70     # 让出顶部指南针（含撤离点距离字）
	_danger_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_danger_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_danger_panel.visible = false
	_raid.add_child(_danger_panel)
	var db := _mk_label("! 高危战区", 15, Color(1.0, 0.6, 0.42))
	_danger_panel.add_child(db)

	# 中心层：准星 / 命中标记 / 交互提示
	_center = CenterLayer.new()
	_raid.add_child(_center)

	# 2026-10 改进方案第 4 节：顶部指南针（方位刻度 + 撤离点方位与距离）、
	# 受击方向弧、右侧信息流（击杀 / 拾取 / 背包变化）
	_compass = CompassBar.new()
	_raid.add_child(_compass)
	_hit_ind = HitIndicator.new()
	_raid.add_child(_hit_ind)
	_feed_box = VBoxContainer.new()
	_feed_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_feed_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_feed_box.offset_left = -420
	_feed_box.offset_right = -24
	_feed_box.offset_top = 128
	_feed_box.offset_bottom = 330
	_feed_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	_feed_box.add_theme_constant_override("separation", 3)
	_feed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raid.add_child(_feed_box)

	# 开镜覆盖层（最上，压过中心层）
	_scope_ov = ScopeOverlay.new()
	_scope_ov.visible = false
	_raid.add_child(_scope_ov)

	# ---- toast 队列（顶中，盖在大厅之上也要可见） ----
	_toast_box = VBoxContainer.new()
	_toast_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_box.offset_top = 104       # 指南针 6–64 + 高危横幅 70–96 之下
	_toast_box.offset_bottom = 260
	_toast_box.add_theme_constant_override("separation", 4)
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_base.add_child(_toast_box)

	# ---- Esc 暂停菜单（文案按 _menu_kind 分化，见 set_menu_mode） ----
	_menu = Control.new()
	_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu.visible = false
	var mdim := ColorRect.new()
	mdim.color = Color(0.02, 0.04, 0.03, 0.78)
	mdim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu.add_child(mdim)
	var mc := CenterContainer.new()
	mc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu.add_child(mc)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 12)
	mv.alignment = BoxContainer.ALIGNMENT_CENTER
	mc.add_child(mv)
	_menu_title = _mk_label("行动暂停", 26, COL_ACCENT)
	_menu_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(_menu_title)
	_menu_sub = _mk_label("PAUSED · 战术行动中断", 12, _dim(0.55))
	_menu_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(_menu_sub)
	_menu_rows.clear()
	for i in 3:
		var row := _mk_label("", 17, COL_TEXT)
		row.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mv.add_child(row)
		_menu_rows.append(row)
	_menu_esc = _mk_label("Esc 恢复战斗 · 游戏内 Q/E 左右探头", 12, _dim(0.55))
	_menu_esc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(_menu_esc)
	_base.add_child(_menu)
	_apply_menu_texts()

	# ---- 结算页 ----
	_result = Control.new()
	_result.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result.visible = false
	var rdim := ColorRect.new()
	rdim.color = Color(0.02, 0.04, 0.03, 0.85)
	rdim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result.add_child(rdim)
	var rc := CenterContainer.new()
	rc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result.add_child(rc)
	var rpanel := PanelContainer.new()
	var psb := _sb_flat(Color(0.04, 0.07, 0.05, 0.96), Color(COL_ACCENT.r, COL_ACCENT.g, COL_ACCENT.b, 0.6), 1)
	psb.set_content_margin_all(26)
	psb.content_margin_left = 64
	psb.content_margin_right = 64
	rpanel.add_theme_stylebox_override("panel", psb)
	rc.add_child(rpanel)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 8)
	rv.alignment = BoxContainer.ALIGNMENT_CENTER
	rpanel.add_child(rv)
	_result_title = _mk_label("撤离成功", 30, COL_OK)
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rv.add_child(_result_title)
	_result_rank = _mk_label("S", 54, COL_ACCENT)
	_result_rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rv.add_child(_result_rank)
	_result_stats = _mk_label("", 15, COL_TEXT)
	_result_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rv.add_child(_result_stats)
	_result_lines = VBoxContainer.new()
	_result_lines.add_theme_constant_override("separation", 4)
	rv.add_child(_result_lines)
	var rhint := _mk_label("R 再来一局 · Enter 回大厅", 13, _dim(0.55))
	rhint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rv.add_child(rhint)
	_base.add_child(_result)

	_build_inventory()

	# ---- 分辨率自适应：按视口高度整体缩放，窗口尺寸变化实时跟进 ----
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_apply_ui_scale):
		vp.size_changed.connect(_apply_ui_scale)
	_apply_ui_scale()


## 全屏/大屏自适应（问题③）：UI 全按 1440×810 设计，缩放 = 视口高 / DESIGN_H。
## CanvasLayer.scale 缩放后布局空间变为 视口/scale：根 Control 用 offset 把自身
## 补到 视口/scale 尺寸，缩放回屏幕恰好铺满 —— 居中/贴边锚点照常正确。
func _apply_ui_scale() -> void:
	var vp := get_viewport()
	if vp == null or _base == null:
		return
	var vs := vp.get_visible_rect().size
	if vs.y <= 0.0:
		return
	var s := clampf(vs.y / DESIGN_H, 0.5, 4.0)
	scale = Vector2(s, s)
	_base.offset_right = vs.x / s - vs.x
	_base.offset_bottom = vs.y / s - vs.y


# ================= 对局 HUD 状态 =================

func set_raid_visible(on: bool) -> void:
	if _raid == null:
		setup()
	_raid.visible = on
	_scope_ov.visible = on and _ads_on
	_score_label.visible = on and _score_seen


func set_ammo(cur: int, reserve: int) -> void:
	if _ammo_label == null:
		setup()
	# 靶场模式备弹显示 ∞：练习弹是固定大额虚拟弹药、与库存无关——
	# 显示真实数字（如 9999）反而像库存余量，跟「免费」语义打架
	if cur < 0:
		_ammo_label.text = "∞"   # 近战匕首（2026-11-01）：无弹药概念
		return
	if _menu_kind == "range":
		_ammo_label.text = "%d / ∞" % cur
	else:
		_ammo_label.text = "%d / %d" % [cur, reserve]
	_ammo_label.add_theme_color_override("font_color", COL_LOW if cur <= 8 else COL_TEXT)


## 弹药口径铭牌（2026-11-27 AR57 验收特征12：HUD 显示弹药型号）：空串隐藏
## ——只 caliber_of 收录的枪显示小字，其他枪 HUD 零改动
func set_caliber(txt: String) -> void:
	if _cal_label == null:
		setup()
	_cal_label.text = txt
	_cal_label.visible = txt != ""


func set_health(hp: float, max_hp: float) -> void:
	if _health_num == null:
		setup()
	var mx := maxf(max_hp, 1.0)
	var pct := clampf(hp / mx, 0.0, 1.0)
	_health_num.text = str(int(ceil(maxf(hp, 0.0))))
	var col := COL_OK
	if pct <= 0.3:
		col = Color(0.78, 0.29, 0.24)
	elif pct <= 0.6:
		col = COL_ACCENT
	var filled := int(round(pct * float(_segs.size())))
	for i in _segs.size():
		var seg := _segs[i] as ColorRect
		seg.color = col if i < filled else Color(0.14, 0.18, 0.15, 0.9)


## HUD 左下背包口径（2026-12-29 网格化）：n/cap、sn/scap、rn/rcap 全是「格」——
## 占用格数/总格数（bag_used/bag_cap · rig_used/rig_cap · secure.size/secure_cap）。
## rn<0 不显胸挂段（旧调用兼容）。pip=总格、亮=占用格；>12 格 pip 过密改比例条
func set_backpack(n: int, cap: int, sn: int = 0, scap: int = 0, rn: int = -1, rcap: int = -1) -> void:
	if _bag_pips == null:
		setup()
	var c := maxi(1, cap)
	var nn := clampi(maxi(0, n), 0, c)
	if c != _bag_cap:                # 容量变化才重建格点/比例条
		_bag_cap = c
		for p in _bag_pips.get_children():
			_bag_pips.remove_child(p)
			p.queue_free()
		_pip_nodes.clear()
		_pip_fill = null
		if c <= PIP_MAX:             # ≤12 格：逐格 pip（白包 4×3=12 保持旧观感）
			for i in c:
				var pip := ColorRect.new()
				pip.custom_minimum_size = Vector2(10, 10)
				pip.color = Color(0.14, 0.18, 0.15, 0.9)
				pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_bag_pips.add_child(pip)
				_pip_nodes.append(pip)
		else:                        # 大包：按比例条形（底 160×10 + 锚点比例填充）
			var bg := ColorRect.new()
			bg.custom_minimum_size = Vector2(160, 10)
			bg.color = Color(0.14, 0.18, 0.15, 0.9)
			bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_bag_pips.add_child(bg)
			var fill := ColorRect.new()
			fill.color = Color(1.0, 0.7, 0.36, 0.95)
			fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bg.add_child(fill)
			fill.set_anchors_preset(Control.PRESET_FULL_RECT)
			fill.anchor_right = 0.0
			_pip_fill = fill
	if _pip_fill != null:
		_pip_fill.anchor_right = float(nn) / float(c)
	for i in _pip_nodes.size():
		var pip2 := _pip_nodes[i] as ColorRect
		pip2.color = Color(1.0, 0.7, 0.36, 0.95) if i < nn else Color(0.14, 0.18, 0.15, 0.9)
	_bag_label.text = "背包 %d/%d 格" % [nn, c]
	if rn >= 0 and rcap > 0:
		_bag_label.text += " · 胸挂 %d/%d 格" % [maxi(0, rn), rcap]
	if scap > 0:
		_bag_label.text += " · 安全箱 %d/%d 格 · Tab 整理" % [maxi(0, sn), scap]


## 开镜覆盖层：kind 画分划，on 开关；on=true 时准星隐藏（ads>0.5 由 main 判定）
func set_scope(kind: String, zoom: float, on: bool) -> void:
	_ads_on = on
	if _scope_ov == null or _center == null:
		setup()
	_scope_ov.set_scope(kind, zoom)
	_scope_ov.visible = on and _raid.visible
	_center.ads_on = on
	_center.queue_redraw()


## 顶部中短命消息（队列最多叠 3 条）
## 闪光白屏强度（阶段 D）：k=0 收起，k>0 全屏白 alpha=k（throw 模块渐退喂 0）
func flash_screen(k: float) -> void:
	if _flash_rect == null:
		return
	_flash_rect.color.a = clampf(k, 0.0, 0.92)


## 开局简报卡组（2026-10-24 用户定案「开局内容分小卡片」）：右上角竖排小卡，
## 每张卡 title + 数行短句（撤离/天气/合同/风险各一张——替代旧的三连长 toast）；
## BRIEF_LIFE 秒后渐隐。cards = [{title, color, lines: [String]}]
func show_briefing(cards: Array) -> void:
	if _base == null:
		setup()
	if _brief_box == null:
		_brief_box = VBoxContainer.new()
		_brief_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		_brief_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_brief_box.grow_vertical = Control.GROW_DIRECTION_END
		_brief_box.offset_left = -362.0
		_brief_box.offset_right = -16.0
		_brief_box.offset_top = 92.0
		_brief_box.add_theme_constant_override("separation", 8)
		_brief_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_base.add_child(_brief_box)
	for c0 in _brief_box.get_children():
		_brief_box.remove_child(c0)
		c0.queue_free()
	for c0 in cards:
		var c: Dictionary = c0
		var p := PanelContainer.new()
		var col: Color = c.get("color", Color(0.85, 0.87, 0.82))
		var sb := _sb_flat(Color(0.03, 0.05, 0.04, 0.82),
				Color(col.r, col.g, col.b, 0.55), 1)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		sb.content_margin_top = 7
		sb.content_margin_bottom = 7
		p.add_theme_stylebox_override("panel", sb)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(v)
		var t := _mk_label(str(c.get("title", "")), 13, col)
		t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		v.add_child(t)
		for ln in c.get("lines", []):
			var l2 := _mk_label(str(ln), 12, Color(0.82, 0.84, 0.78))
			l2.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			v.add_child(l2)
		_brief_box.add_child(p)
	_brief_box.visible = not cards.is_empty()
	_brief_box.modulate.a = 1.0
	_brief_t = BRIEF_LIFE


func toast(text: String, color: Color = Color(1, 1, 1)) -> void:
	if _toast_box == null:
		setup()
	var p := PanelContainer.new()
	var sb := _sb_flat(Color(0.02, 0.05, 0.03, 0.8), Color(color.r, color.g, color.b, 0.65), 1)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _mk_label(text, 14, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_toast_box.add_child(p)
	_toasts.append({"node": p, "t": TOAST_LIFE, "dur": TOAST_LIFE})
	while _toasts.size() > TOAST_MAX:
		var old: Dictionary = _toasts.pop_front()
		var oldn := old["node"] as Control
		_toast_box.remove_child(oldn)
		oldn.queue_free()


## 局时剩余（秒）：剩 5 分钟转橙、1 分钟转红；负数/靶场隐藏
func set_raid_timer(left: float) -> void:
	if _timer_label == null:
		setup()
	if left < 0.0 or _menu_kind == "range":
		_timer_label.text = ""
		return
	var t := int(ceil(left))
	_timer_label.text = "撤离窗口 %d:%02d" % [t / 60, t % 60]
	var col := COL_TEXT
	if left <= 60.0:
		col = COL_LOSE
	elif left <= 300.0:
		col = COL_ACCENT
	_timer_label.add_theme_color_override("font_color", col)


## 首局引导卡：step 0..total-1；step < 0 隐藏
func set_tutorial(step: int, total: int, text: String) -> void:
	if _tut_panel == null:
		setup()
	_tut_panel.visible = step >= 0
	if step < 0:
		return
	_tut_title.text = "新手引导 · 第 %d/%d 步" % [step + 1, total]
	_tut_text.text = text
	var dots := ""
	for i in total:
		dots += ("● " if i < step else ("◉ " if i == step else "○ "))
	_tut_dots.text = dots + "   H 跳过引导"


## 护甲条（0 隐藏）
func set_armor(a: float, lv := 0) -> void:
	if _armor_row == null:
		setup()
	_armor_row.visible = a > 0.5 or lv > 0
	var maxd := 30.0 if lv <= 1 else float(HDData.ARMOR_CLASSES.get(maxi(lv, 1), {}).get("dur", 100.0))
	var filled := int(round(clampf(a / maxd, 0.0, 1.0) * float(_armor_segs.size())))
	var seg_col := Color(0.35, 0.65, 1.0)
	if lv >= 6:
		seg_col = Color(1.0, 0.45, 0.3)
	elif lv >= 5:
		seg_col = Color(1.0, 0.8, 0.35)
	elif lv >= 4:
		seg_col = Color(0.75, 0.5, 1.0)
	for i in _armor_segs.size():
		(_armor_segs[i] as ColorRect).color = seg_col if i < filled else Color(0.14, 0.18, 0.15, 0.9)


## 物资件数快捷栏
func set_uses(counts: Dictionary) -> void:
	if _uses_label == null:
		setup()
	var parts: Array = []
	for i in HDData.USE_KEYS.size():
		var k: String = HDData.USE_KEYS[i]
		parts.append("%d %s×%d" % [i + 3, str(HDData.CONSUMABLES[k]["name"]), int(counts.get(k, 0))])
	_uses_label.text = " · ".join(PackedStringArray(parts))


## 指南针：heading 玩家朝向方位角（度，北 0 顺时针）；markers [{bearing, label, color}]
func set_compass(heading: float, markers: Array) -> void:
	if _compass == null:
		setup()
	_compass.heading = heading
	_compass.markers = markers
	_compass.queue_redraw()


## 受击方向：rel 为来袭方向相对视线的角度（弧度，0 = 正前、+ = 右侧）
func hit_from(rel: float) -> void:
	if _hit_ind == null:
		setup()
	_hit_ind.hits.append({"a": rel, "t": HitIndicator.LIFE})
	while _hit_ind.hits.size() > 6:
		_hit_ind.hits.pop_front()
	_hit_ind.queue_redraw()


## 右侧信息流：击杀/拾取/背包类消息（最多 5 条，5 s 淡出），与顶部 toast 分流
func feed(text: String, color: Color = Color(1, 1, 1)) -> void:
	if _feed_box == null:
		setup()
	var p := PanelContainer.new()
	var sb := _sb_flat(Color(0.02, 0.05, 0.03, 0.62), Color(color.r, color.g, color.b, 0.0), 0)
	sb.border_width_right = 3
	sb.border_color = Color(color.r, color.g, color.b, 0.85)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = Control.SIZE_SHRINK_END
	var l := _mk_label(text, 13, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	p.add_child(l)
	_feed_box.add_child(p)
	_feeds.append({"node": p, "t": FEED_LIFE})
	while _feeds.size() > FEED_MAX:
		var old: Dictionary = _feeds.pop_front()
		var on := old["node"] as Control
		_feed_box.remove_child(on)
		on.queue_free()


## 「! 高危战区」红横幅 + 屏幕红边渐晕（警示符用「!」：默认字体链对 ⚠ 类符号不保稳）
func set_danger(on: bool) -> void:
	if _danger_panel == null:
		setup()
	_danger_panel.visible = on
	_danger_vg.visible = on
	_danger_panel.modulate.a = 1.0
	_pulse_t = 0.0


## 撤离读条：t <= 0 隐藏
func set_extract(t: float, need: float) -> void:
	if _extract_panel == null:
		setup()
	if t <= 0.0:
		_extract_panel.visible = false
		return
	_extract_panel.visible = true
	var k := 0.0
	if need > 0.0:
		k = clampf(t / need, 0.0, 1.0)
	_extract_bar.value = k
	_extract_label.text = "撤离中 %d%%" % int(round(k * 100.0))


## 准星旁 X 命中标记（kill 红 head 黄）
func hitmark(head: bool, kill: bool, armor: bool = false) -> void:
	if _center == null:
		setup()
	_center.hit_kill = kill
	_center.hit_head = head and not kill
	_center.hit_armor = armor and not kill and not head   # 打在护甲上：蓝色命中标记
	_center.hit_dur = 0.42 if kill else 0.24
	_center.hit_t = _center.hit_dur
	_center.queue_redraw()


## 准星下方交互提示 + 进度圈（progress < 0 只显示文字；text 为空整体隐藏）
func set_prompt(text: String, progress: float) -> void:
	if _center == null:
		setup()
	_center.prompt_text = text
	_center.prompt_prog = progress
	_center.queue_redraw()


## 靶场计分（右上角；info 可选第三段——靶距/摆动模式常显，2026-10-31 靶场 2.0）
func set_score(score: int, best: int, info := "") -> void:
	if _score_label == null:
		setup()
	_score_label.text = "得分 %d · 最佳 %d%s" % [score, best,
			(" · " + info) if info != "" else ""]
	_score_label.visible = true
	_score_seen = true


## ===== 靶场控制平板（2026-11-01 用户定案：射击台桌面平板，F 开，鼠标拖） =====

## 打开面板（带当前值初始化；按钮选中态按值点亮）
func open_range_pad(dist: float, mover: float, mode: int, armor_lv := 1, hp_max := 100.0) -> void:
	if _base == null:
		setup()
	if _pad == null:
		_build_range_pad()
	_pad_slider.value = dist
	_pad_mover_slider.value = mover
	_refresh_pad_mover(mover)
	_refresh_pad_mode(mode)
	_refresh_pad_armor(armor_lv)
	_pad_hp_slider.value = hp_max
	_pad.visible = true
	pad_open = true


func close_range_pad() -> void:
	if _pad != null:
		_pad.visible = false
	pad_open = false


func _build_range_pad() -> void:
	_pad = Control.new()
	_pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pad.mouse_filter = Control.MOUSE_FILTER_STOP   # 挡枪口点击（面板外点击不射击）
	_base.add_child(_pad)
	var panel := PanelContainer.new()
	var sb := _sb_flat(Color(0.04, 0.07, 0.07, 0.94), Color(0.3, 0.9, 0.8, 0.5), 1)
	sb.set_content_margin_all(14)
	sb.set_corner_radius_all(6)
	panel.add_theme_stylebox_override("panel", sb)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -230
	panel.offset_top = -265
	panel.offset_right = 230
	panel.offset_bottom = 265
	_pad.add_child(panel)
	_pad_panel = panel
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	panel.add_child(outer)
	var title := Label.new()
	title.text = "靶场控制平板"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(0.3, 0.9, 0.8))
	outer.add_child(title)
	# 页签（2026-12-25 用户「在靶场能自由选枪，不用买了之后再装备才能在靶场试枪」）：
	# 「靶标设置」= 原控制项；「自由选枪」= 全枪册点选即换（main._range_pick_gun）
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	outer.add_child(tabs)
	for tname in ["靶标设置", "自由选枪"]:
		var tb := Button.new()
		tb.text = tname
		tb.toggle_mode = true
		tb.custom_minimum_size = Vector2(0, 34)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ti := _pad_tab_btns.size()
		tb.pressed.connect(func(): _pad_set_tab(ti))
		tabs.add_child(tb)
		_pad_tab_btns.append(tb)
	_pad_page_target = VBoxContainer.new()
	_pad_page_target.add_theme_constant_override("separation", 8)
	outer.add_child(_pad_page_target)
	_pad_page_gun = _build_pad_gun_page()
	outer.add_child(_pad_page_gun)
	# 以下靶标控制项全部挂「靶标设置」页
	var box: VBoxContainer = _pad_page_target
	var lab1 := Label.new()
	lab1.text = "固定靶距 · 拖动滑条 1~200m"
	lab1.add_theme_font_size_override("font_size", 18)
	box.add_child(lab1)
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 10)
	box.add_child(row1)
	_pad_slider = HSlider.new()
	_pad_slider.min_value = 1
	_pad_slider.max_value = 200
	_pad_slider.step = 1
	_pad_slider.custom_minimum_size = Vector2(330, 26)
	_pad_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row1.add_child(_pad_slider)
	_pad_dist_lab = Label.new()
	_pad_dist_lab.text = "25m"
	_pad_dist_lab.add_theme_font_size_override("font_size", 22)
	_pad_dist_lab.add_theme_color_override("font_color", COL_ACCENT)
	_pad_dist_lab.custom_minimum_size = Vector2(64, 0)
	row1.add_child(_pad_dist_lab)
	_pad_slider.value_changed.connect(func(v: float):
			_pad_dist_lab.text = "%dm" % int(v)
			pad_dist.emit(v))
	var lab2 := Label.new()
	lab2.text = "移动靶距 · 拖动滑条 1~200m（三档快捷）"
	lab2.add_theme_font_size_override("font_size", 18)
	box.add_child(lab2)
	var row2s := HBoxContainer.new()
	row2s.add_theme_constant_override("separation", 10)
	box.add_child(row2s)
	_pad_mover_slider = HSlider.new()
	_pad_mover_slider.min_value = 1
	_pad_mover_slider.max_value = 200
	_pad_mover_slider.step = 1
	_pad_mover_slider.custom_minimum_size = Vector2(330, 26)
	_pad_mover_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2s.add_child(_pad_mover_slider)
	_pad_mover_lab = Label.new()
	_pad_mover_lab.text = "25m"
	_pad_mover_lab.add_theme_font_size_override("font_size", 22)
	_pad_mover_lab.add_theme_color_override("font_color", Color(0.3, 0.9, 0.8))
	_pad_mover_lab.custom_minimum_size = Vector2(64, 0)
	row2s.add_child(_pad_mover_lab)
	_pad_mover_slider.value_changed.connect(func(v: float):
			_pad_mover_lab.text = "%dm" % int(v)
			_refresh_pad_mover(v)
			pad_mover.emit(v))
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 10)
	box.add_child(row2)
	for v in [25.0, 50.0, 75.0]:
		var b := Button.new()
		b.text = "%dm" % int(v)
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(110, 40)
		var vv: float = v
		b.pressed.connect(func():
			_pad_mover_slider.value = vv
			_refresh_pad_mover(vv)
			pad_mover.emit(vv))
		row2.add_child(b)
		_pad_mover_btns.append(b)
	var lab3 := Label.new()
	lab3.text = "移动速度"
	lab3.add_theme_font_size_override("font_size", 18)
	box.add_child(lab3)
	var row3 := HBoxContainer.new()
	row3.add_theme_constant_override("separation", 10)
	box.add_child(row3)
	var names := ["慢速", "中速", "快速", "随机"]
	for i in names.size():
		var b2 := Button.new()
		b2.text = names[i]
		b2.toggle_mode = true
		b2.custom_minimum_size = Vector2(82, 36)
		var ii := i
		b2.pressed.connect(func():
			_refresh_pad_mode(ii)
			pad_mode.emit(ii))
		row3.add_child(b2)
		_pad_mode_btns.append(b2)
	var lab4 := Label.new()
	lab4.text = "假人护甲 · 1~6 级（与枪械甲伤/弹种穿透同套结算）"
	lab4.add_theme_font_size_override("font_size", 18)
	box.add_child(lab4)
	var row4 := HBoxContainer.new()
	row4.add_theme_constant_override("separation", 8)
	box.add_child(row4)
	for lv in 6:
		var b3 := Button.new()
		b3.text = "%d甲" % (lv + 1)
		b3.toggle_mode = true
		b3.custom_minimum_size = Vector2(64, 36)
		var ll := lv + 1
		b3.pressed.connect(func():
			_refresh_pad_armor(ll)
			pad_armor.emit(ll))
		row4.add_child(b3)
		_pad_armor_btns.append(b3)
	var lab5 := Label.new()
	lab5.text = "假人血量 · 拖动滑条 100~800"
	lab5.add_theme_font_size_override("font_size", 18)
	box.add_child(lab5)
	var row5 := HBoxContainer.new()
	row5.add_theme_constant_override("separation", 10)
	box.add_child(row5)
	_pad_hp_slider = HSlider.new()
	_pad_hp_slider.min_value = 100
	_pad_hp_slider.max_value = 800
	_pad_hp_slider.step = 10
	_pad_hp_slider.custom_minimum_size = Vector2(330, 26)
	_pad_hp_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row5.add_child(_pad_hp_slider)
	_pad_hp_lab = Label.new()
	_pad_hp_lab.text = "100"
	_pad_hp_lab.add_theme_font_size_override("font_size", 22)
	_pad_hp_lab.add_theme_color_override("font_color", COL_LOW)
	_pad_hp_lab.custom_minimum_size = Vector2(64, 0)
	row5.add_child(_pad_hp_lab)
	_pad_hp_slider.value_changed.connect(func(v: float):
			_pad_hp_lab.text = str(int(v))
			pad_hp.emit(v))
	var close_btn := Button.new()
	close_btn.text = "收起平板（F）"
	close_btn.custom_minimum_size = Vector2(0, 38)
	close_btn.pressed.connect(func(): pad_closed.emit())
	outer.add_child(close_btn)
	_pad_set_tab(_pad_tab)


func _refresh_pad_mover(v: float) -> void:
	for i in _pad_mover_btns.size():
		var b: Button = _pad_mover_btns[i]
		b.button_pressed = is_equal_approx(
				float([25.0, 50.0, 75.0][i]), v)


func _refresh_pad_mode(i: int) -> void:
	for k in _pad_mode_btns.size():
		(_pad_mode_btns[k] as Button).button_pressed = k == i


func _refresh_pad_armor(lv: int) -> void:
	for k in _pad_armor_btns.size():
		(_pad_armor_btns[k] as Button).button_pressed = k + 1 == lv


## ===== 平板「自由选枪」页（2026-12-25 用户「在靶场能自由选枪，不用买了之后再装备才能在靶场试枪」）=====

## 切页：0 靶标设置（原控制项，460×530）/ 1 自由选枪（1240×540，左选枪右临时配件；
## 跨开关记忆当前页）
func _pad_set_tab(i: int) -> void:
	_pad_tab = i
	for k in _pad_tab_btns.size():
		(_pad_tab_btns[k] as Button).set_pressed_no_signal(k == i)
	if _pad_page_target == null or _pad_page_gun == null:
		return
	_pad_page_target.visible = i == 0
	_pad_page_gun.visible = i == 1
	if _pad_panel == null:
		return
	if i == 0:
		_pad_panel.offset_left = -230
		_pad_panel.offset_top = -265
		_pad_panel.offset_right = 230
		_pad_panel.offset_bottom = 265
	else:
		_pad_panel.offset_left = -620
		_pad_panel.offset_top = -270
		_pad_panel.offset_right = 620
		_pad_panel.offset_bottom = 270


## 选枪页骨架（2026-12-25 两栏）：左栏 = 说明行 + 类目页签 + 枪按钮格 + 速览，
## 类目与按钮由 set_pad_gun_groups 喂入；右栏 = 「临时配件」（标题/恢复钮 + 说明 +
## 各行容器，set_pad_fit 喂入）——用户「可以临时装瞄具、握把这类配件」
func _build_pad_gun_page() -> VBoxContainer:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 8)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 16)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(cols)
	# ---- 左栏：自由选枪 ----
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	left.custom_minimum_size = Vector2(520, 0)
	cols.add_child(left)
	var hint := Label.new()
	hint.text = ("点任意枪即换到手上试打——不用先购买、装备。橙色 = 你还没买的枪"
			+ "（商店价见下方速览）。右侧还能临时装瞄具、握把等配件，同样不用买；"
			+ "不改出发配装和库存。")
	hint.add_theme_font_size_override("font_size", 15)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(0, 44)
	left.add_child(hint)
	_pad_gun_chips = HBoxContainer.new()
	_pad_gun_chips.add_theme_constant_override("separation", 8)
	left.add_child(_pad_gun_chips)
	_pad_gun_grid = GridContainer.new()
	_pad_gun_grid.columns = 5
	_pad_gun_grid.add_theme_constant_override("h_separation", 8)
	_pad_gun_grid.add_theme_constant_override("v_separation", 8)
	left.add_child(_pad_gun_grid)
	_pad_gun_brief = Label.new()
	_pad_gun_brief.add_theme_font_size_override("font_size", 15)
	_pad_gun_brief.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pad_gun_brief.custom_minimum_size = Vector2(0, 66)
	left.add_child(_pad_gun_brief)
	# ---- 右栏：临时配件 ----
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	right.add_child(head)
	_pad_fit_title = Label.new()
	_pad_fit_title.add_theme_font_size_override("font_size", 16)
	_pad_fit_title.add_theme_color_override("font_color", Color(0.3, 0.9, 0.8))
	_pad_fit_title.clip_text = true
	_pad_fit_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pad_fit_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_pad_fit_title)
	var reset_btn := Button.new()
	reset_btn.text = "恢复我的真实装配"
	reset_btn.add_theme_font_size_override("font_size", 14)
	reset_btn.custom_minimum_size = Vector2(0, 34)
	reset_btn.pressed.connect(func(): pad_fit_reset.emit())
	head.add_child(reset_btn)
	var note := Label.new()
	note.text = ("临时件只在靶场这把枪上生效：不用购买，不改你的装配/库存/现金；"
			+ "青色压下 = 当前装着，橙色 = 你还没买的（免费试件）。换枪或离场即还原。")
	note.add_theme_font_size_override("font_size", 13)
	note.add_theme_color_override("font_color", Color(0.85, 0.87, 0.82, 0.72))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(0, 40)
	right.add_child(note)
	_pad_fit_box = VBoxContainer.new()
	_pad_fit_box.add_theme_constant_override("separation", 6)
	right.add_child(_pad_fit_box)
	_rebuild_pad_fit()   # 平板可能被 set_pad_fit 之前的数据喂过（建页时补灌）
	return page


## main 喂入：临时配件各行 + 枪名 + 是否有临时件在生效（每次开平板/换枪/点配件后刷）
func set_pad_fit(rows: Array, gun_name: String, trial := false) -> void:
	_pad_fit_rows = rows
	_pad_fit_gun_name = gun_name
	_pad_fit_trial = trial
	_rebuild_pad_fit()


## 按喂入数据重建临时配件各行：行 = [标签 62 宽 | 选项流]；选项为切换钮——
## 青色压下 = 当前装着，橙字 = 未拥有（免费试件），tooltip 带持有态与简介
func _rebuild_pad_fit() -> void:
	if _pad_fit_box == null:
		return   # 平板还没建：数据已存，_build_pad_gun_page 末尾会来灌
	if _pad_fit_title != null:
		_pad_fit_title.text = "临时配件 · %s%s" % [_pad_fit_gun_name,
				"（临时装配中）" if _pad_fit_trial else "（= 我的真实装配）"]
	# 延迟释放：点选项 → main 回调 set_pad_fit → 走到这里时，发信号的按钮还在发射
	# 链上，直接 free 会报「信号发射中对象被释放」（先标记再摘，帧末统一回收）
	for c in _pad_fit_box.get_children():
		_pad_fit_box.remove_child(c)
		c.queue_free()
	_pad_fit_btns.clear()
	for r0 in _pad_fit_rows:
		var r: Dictionary = r0
		var key := str(r.get("key", ""))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_pad_fit_box.add_child(row)
		var lab := Label.new()
		lab.text = str(r.get("label", key))
		lab.add_theme_font_size_override("font_size", 14)
		lab.custom_minimum_size = Vector2(62, 32)
		lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(lab)
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 6)
		flow.add_theme_constant_override("v_separation", 6)
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(flow)
		for it0 in (r.get("items", []) as Array):
			var it: Dictionary = it0
			var iid := str(it.get("id", ""))
			var owned := bool(it.get("owned", true))
			var b := Button.new()
			b.text = str(it.get("name", iid))
			b.toggle_mode = true
			b.set_pressed_no_signal(bool(it.get("on", false)))
			b.clip_text = true
			b.custom_minimum_size = Vector2(0, 32)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.add_theme_font_size_override("font_size", 14)
			b.add_theme_color_override("font_pressed_color", Color(0.3, 0.9, 0.8))
			if not owned:
				b.add_theme_color_override("font_color", COL_ACCENT)
				b.add_theme_color_override("font_hover_color", Color(1, 0.82, 0.56))
			b.tooltip_text = "%s · %s\n%s" % [str(it.get("name", iid)),
					"已拥有" if owned else "未拥有 · 靶场免费试件", str(it.get("desc", ""))]
			var k_cap := key
			b.pressed.connect(func(): pad_fit.emit(k_cap, iid))
			flow.add_child(b)
			_pad_fit_btns["%s|%s" % [key, iid]] = b


## main 开平板时喂入：分组枪册（含持有态/价格/短名）+ 当前上手的枪
func set_pad_gun_groups(groups: Array, cur_gid: String) -> void:
	if _pad == null:
		if _base == null:
			return
		_build_range_pad()
	_pad_gun_groups = groups
	_pad_gun_cur = cur_gid
	for c in _pad_gun_chips.get_children():
		_pad_gun_chips.remove_child(c)
		c.free()
	_pad_gun_chip_btns.clear()
	_pad_gun_chip_map.clear()
	for gi in groups.size():
		var gl: Array = (groups[gi] as Dictionary).get("guns", [])
		if gl.is_empty():
			continue
		var cb := Button.new()
		cb.text = "%s %d" % [str((groups[gi] as Dictionary).get("name", "")), gl.size()]
		cb.toggle_mode = true
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.custom_minimum_size = Vector2(0, 34)
		var g_cap: int = gi
		cb.pressed.connect(func(): _pad_show_group(g_cap))
		_pad_gun_chips.add_child(cb)
		_pad_gun_chip_btns.append(cb)
		_pad_gun_chip_map.append(gi)
	# 默认展开当前枪所在类目；找不到（空册）回第一类
	var cur_grp := 0
	for gidx in _pad_gun_chip_map:
		for ge0 in ((groups[gidx] as Dictionary)["guns"] as Array):
			if str((ge0 as Dictionary)["id"]) == cur_gid:
				cur_grp = gidx
	_pad_show_group(cur_grp)


## 展开某个类目：页签点亮 + 重建枪按钮格（橙字 = 未拥有；青色压下态 = 当前上手）
func _pad_show_group(gi: int) -> void:
	if _pad_gun_grid == null or gi >= _pad_gun_groups.size():
		return
	_pad_gun_grp = gi
	for ci in _pad_gun_chip_map.size():
		(_pad_gun_chip_btns[ci] as Button).set_pressed_no_signal(_pad_gun_chip_map[ci] == gi)
	for c in _pad_gun_grid.get_children():
		_pad_gun_grid.remove_child(c)
		c.free()
	_pad_gun_btns.clear()
	var gl: Array = (_pad_gun_groups[gi] as Dictionary)["guns"]
	for ge0 in gl:
		var ge: Dictionary = ge0
		var gid := str(ge["id"])
		var owned := bool(ge.get("owned", true))
		var price := int(ge.get("price", 0))
		var b := Button.new()
		b.text = str(ge.get("short", gid))
		b.toggle_mode = true
		b.clip_text = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 36)
		b.add_theme_font_size_override("font_size", 15)
		b.add_theme_color_override("font_pressed_color", Color(0.3, 0.9, 0.8))
		if not owned:
			b.add_theme_color_override("font_color", COL_ACCENT)
		b.tooltip_text = "%s · %s\n%s" % [str(ge.get("name", gid)),
				"已拥有" if owned else "未拥有 · 商店价 ₵%d" % price,
				str(ge.get("desc", ""))]
		var g_cap := gid
		b.pressed.connect(func(): pad_gun.emit(g_cap))
		b.mouse_entered.connect(func(): _pad_show_brief(g_cap, false))
		_pad_gun_grid.add_child(b)
		_pad_gun_btns[gid] = b
	_refresh_pad_gun()


## 换枪后由 main 回调：点亮新枪、速览切到新枪
func set_pad_gun(gid: String) -> void:
	_pad_gun_cur = gid
	_refresh_pad_gun()


func _refresh_pad_gun() -> void:
	for gid0 in _pad_gun_btns:
		var b: Button = _pad_gun_btns[gid0]
		b.set_pressed_no_signal(str(gid0) == _pad_gun_cur)
	_pad_show_brief(_pad_gun_cur, true)


## 速览：所指（鼠标悬停）或当前上手的枪——全名、持有与商店价、简介
func _pad_show_brief(gid: String, is_cur: bool) -> void:
	if _pad_gun_brief == null:
		return
	for grp0 in _pad_gun_groups:
		var grp: Dictionary = grp0
		for ge1 in (grp.get("guns", []) as Array):
			var ge: Dictionary = ge1
			if str(ge["id"]) != gid:
				continue
			var own_txt := "已拥有"
			if not bool(ge.get("owned", true)):
				own_txt = "未拥有 · 商店价 ₵%d（试打免费）" % int(ge.get("price", 0))
			_pad_gun_brief.text = "%s%s · %s\n%s" % ["当前上手：" if is_cur else "",
					str(ge.get("name", gid)), own_txt, str(ge.get("desc", ""))]
			return
	_pad_gun_brief.text = ""


## 刀刺程指示（2026-12-27 用户「又没有范围」）：on = 刀装上（准星下小字 +
## CenterLayer 准星点亮开关）；in_reach = 准星朝向刺程内可刺目标
var _melee_tip: Label

func set_melee_reach(on: bool, in_reach: bool) -> void:
	if _center == null:
		setup()
	_center.melee_reach = on and in_reach
	_center.queue_redraw()
	if on and _melee_tip == null:
		_melee_tip = _mk_label("刺程 3m · 贴身可刺", 12, Color(0.85, 0.87, 0.82, 0.8))
		_melee_tip.set_anchors_preset(Control.PRESET_CENTER)
		_melee_tip.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_melee_tip.offset_top = 18.0   # 准星下方 18px（跟随窗口缩放）
		_center.add_child(_melee_tip)
	if _melee_tip != null:
		_melee_tip.visible = on
		if on:
			_melee_tip.text = "可刺！" if in_reach else "刺程 3m"
			_melee_tip.add_theme_color_override("font_color",
					Color(1.0, 0.7, 0.36, 0.95) if in_reach
					else Color(0.85, 0.87, 0.82, 0.8))


## 翻滚冷却小字（2026-12-27 翻滚技能）：t > 0 = 冷却中显示「翻滚 x.xs」，
## 准星下第二行（刺程小字之下）；t ≤ 0 隐藏
var _roll_tip: Label

func set_roll_cd(t: float) -> void:
	if _center == null:
		setup()
	if t > 0.0 and _roll_tip == null:
		_roll_tip = _mk_label("翻滚 4.0s", 12, COL_ACCENT)
		_roll_tip.set_anchors_preset(Control.PRESET_CENTER)
		_roll_tip.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_roll_tip.offset_top = 36.0
		_center.add_child(_roll_tip)
	if _roll_tip != null:
		_roll_tip.visible = t > 0.0
		if t > 0.0:
			_roll_tip.text = "翻滚 %.1fs" % t


## 左上角 TTK（靶场专属，2026-11-01 用户需求）：空串隐藏；懒建标签
func set_ttk(text: String) -> void:
	if _ttk_label == null:
		if text == "":
			return
		if _base == null:
			setup()
		_ttk_label = Label.new()
		_ttk_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_ttk_label.offset_left = 14
		_ttk_label.offset_top = 8
		_ttk_label.add_theme_font_size_override("font_size", 20)
		_ttk_label.add_theme_color_override("font_color", Color(0.98, 0.82, 0.4))
		_base.add_child(_ttk_label)
	_ttk_label.text = text
	_ttk_label.visible = text != ""


## 计分条只属于靶场：行动模式显式关掉（_score_seen 一并复位）
func set_score_visible(on: bool) -> void:
	if _score_label == null:
		setup()
	_score_seen = on
	_score_label.visible = on


# ================= 暂停菜单 =================

## 模式感知（main 在 _start_mission/_enter_range/_back_to_lobby 同步）：
## mission=「行动暂停」三选项照旧；range=「靶场暂停」两选项——靶场里不出现
## 「行动/战斗/放弃」字样（用户反馈：靶场哪来的「放弃战斗」），2=离开靶场回大厅
func set_menu_mode(kind: String) -> void:
	_menu_kind = "range" if kind == "range" else "mission"
	_apply_menu_texts()

## 按 _menu_kind 刷菜单文案（setup 建完标签与 set_menu_mode 都走这里；
## 靶场两行：第三行隐藏而非重建——标签常驻只换字）
func _apply_menu_texts() -> void:
	if _menu_title == null:
		return
	var rows: Array = []
	if _menu_kind == "range":
		_menu_title.text = "靶场暂停"
		_menu_sub.text = "PAUSED · 靶场练习中断"
		rows = ["1 · 重开靶场", "2 · 离开靶场（回大厅）"]
		_menu_esc.text = "Esc 恢复练习 · 游戏内 Q/E 左右探头"
	else:
		_menu_title.text = "行动暂停"
		_menu_sub.text = "PAUSED · 离开行动将丢失随身装备与背包（安全箱保留）"
		rows = ["1 · 重开行动（视同阵亡）", "2 · 重开靶场（视同阵亡）", "3 · 放弃行动（视同阵亡 · 回大厅）"]
		_menu_esc.text = "Esc 恢复战斗 · 游戏内 Q/E 左右探头"
	for i in _menu_rows.size():
		var row := _menu_rows[i] as Label
		row.text = str(rows[i]) if i < rows.size() else ""
		row.visible = i < rows.size()
		var armed: bool = _menu_kind != "range" and _menu_arm_code == KEY_1 + i
		if armed:
			row.text = "再按一次 %d 确认 → %s" % [i + 1, str(rows[i]).substr(4)]
		row.add_theme_color_override("font_color", COL_LOSE if armed else COL_TEXT)

func show_menu() -> void:
	if _menu == null:
		setup()
	menu_visible = true
	_menu.visible = true
	_menu_open_ms = Time.get_ticks_msec()
	_menu_arm_code = -1
	_apply_menu_texts()


## 暂停菜单按键（HUD._input 与 main._route_key 兜底共用）：返回 true = 已消费。
## 靶场两项不丢东西，单按即执行；实战三项都视同阵亡，要同键二次确认
func menu_key(code: int) -> bool:
	var now := Time.get_ticks_msec()
	if code == KEY_ESCAPE:
		hide_menu()
		return true
	if code != KEY_1 and code != KEY_2 and code != KEY_3:
		return false
	if _menu_kind == "range" and code == KEY_3:
		return false   # 靶场菜单只有两项
	if now - _menu_open_ms < MENU_GRACE_MS:
		return true
	if _menu_kind != "range" and not (_menu_arm_code == code and now - _menu_arm_ms <= MENU_CONFIRM_MS):
		_menu_arm_code = code
		_menu_arm_ms = now
		_apply_menu_texts()
		return true
	_menu_arm_code = -1
	hide_menu()
	match code:
		KEY_1:
			menu_restart.emit()
		KEY_2:
			# 模式分化：靶场菜单 2=离开靶场（回大厅）；实战 2=重开靶场
			if _menu_kind == "range":
				menu_abort.emit()
			else:
				menu_range.emit()
		KEY_3:
			menu_abort.emit()
	return true


func hide_menu() -> void:
	menu_visible = false
	if _menu != null:
		_menu.visible = false


# ================= 结算页 =================

## s 含 {kills, value, time_sec, rank}；rank 缺省按 value 分 S/A/B/C
func show_result(win: bool, s: Dictionary) -> void:
	if _result == null:
		setup()
	_result_open_ms = Time.get_ticks_msec()
	var kills := maxi(0, int(s.get("kills", 0)))
	var value := float(s.get("value", 0.0))
	var tsec := maxf(0.0, float(s.get("time_sec", 0.0)))
	var rank := str(s.get("rank", ""))
	if rank == "":
		rank = _rank_for(value)
	var mm := int(floor(tsec / 60.0))
	var ss := int(tsec) - mm * 60
	_result_title.text = str(s.get("title", "撤离成功" if win else "行动失败"))
	_result_title.add_theme_color_override("font_color", COL_OK if win else COL_LOSE)
	_result_rank.text = rank
	if win:
		_result_stats.text = "击杀 %d\n带出价值 ₵%s\n用时 %d:%02d" % [
			kills, _fmt(int(round(value))), mm, ss]
	else:
		_result_stats.text = "击杀 %d\n用时 %d:%02d" % [kills, mm, ss]
	# 附加明细行（阵亡损失 / 安全箱保住等）：[[文字, 颜色], ...]
	for ch in _result_lines.get_children():
		_result_lines.remove_child(ch)
		ch.queue_free()
	for ln in s.get("lines", []):
		var row := _mk_label(str(ln[0]), 14, ln[1] if ln.size() > 1 else COL_TEXT)
		row.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_result_lines.add_child(row)
	hide_menu()
	result_visible = true
	_result.visible = true


func hide_result() -> void:
	result_visible = false
	if _result != null:
		_result.visible = false


## 按带出价值评级（show_result 未传 rank 时的兜底阈值；经济重定价后 ÷10）
static func _rank_for(v: float) -> String:
	if v >= 10000.0:
		return "S"
	if v >= 3000.0:
		return "A"
	if v >= 800.0:
		return "B"
	return "C"


# ================= 按键（菜单/结算自处理） =================

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if not k.pressed or k.echo:
		return
	var code := k.keycode
	if pad_open:
		# 靶场平板（2026-11-01）：F/Esc 收面板（面板打开时 main.paused，本层
		# process_mode=ALWAYS 仍收键——与暂停菜单同款自处理模式）
		if code == KEY_F or code == KEY_ESCAPE:
			pad_closed.emit()
			get_viewport().set_input_as_handled()
		return
	if inv_visible:
		match code:
			KEY_TAB, KEY_ESCAPE:
				inv_close.emit()
			KEY_X:
				_inv_act_drop()
			KEY_Z:
				_inv_act_move()
			KEY_U:
				_inv_act_use()
			KEY_LEFT:
				_inv_step(-1, 0)
			KEY_RIGHT:
				_inv_step(1, 0)
			KEY_UP:
				_inv_step(0, -1)
			KEY_DOWN:
				_inv_step(0, 1)
			_:
				return
		get_viewport().set_input_as_handled()
	elif menu_visible:
		if not menu_key(code):
			return
		get_viewport().set_input_as_handled()
	elif result_visible:
		if Time.get_ticks_msec() - _result_open_ms < RESULT_GRACE_MS:
			get_viewport().set_input_as_handled()
			return
		match code:
			KEY_R:
				result_restart.emit()
			KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE:
				result_lobby.emit()
			_:
				return
		get_viewport().set_input_as_handled()


# ================= Tab 背包 =================

## 三栏网格背包（三角洲式占格）：胸挂 / 背包 / 安全箱各一个自绘 GridBagView
## （_draw 网格线 + 跨格品质色块 + 徽标 + 选中框；GridContainer 无跨格合并）。
## 选中模型 = 栏 zone + 格坐标 (cx, cy)，选中格落在物品矩形内即选中该物品。
## 鼠标：左键点格选中、按住拖起（ghost 跟随）拖到任一栏目标格松手 → inv_place_item；
## 键盘：←→↑↓ 格坐标移动（不回绕，↑↓ 越栏顶/底切栏）· X 丢弃 · Z 移入下一容器
## · U 使用（胸挂件同权可用，安全箱拒用）· Tab/Esc 关
func _build_inventory() -> void:
	_inv = Control.new()
	_inv.set_anchors_preset(Control.PRESET_FULL_RECT)
	_inv.visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.03, 0.55)   # 半透：世界仍在跑，看得见周围
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_inv.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inv.add_child(cc)
	var panel := PanelContainer.new()
	var psb := _sb_flat(Color(0.04, 0.07, 0.05, 0.94), Color(COL_ACCENT.r, COL_ACCENT.g, COL_ACCENT.b, 0.55), 1)
	psb.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", psb)
	cc.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	_inv_title = _mk_label("背包", 18, COL_ACCENT)
	v.add_child(_inv_title)
	v.add_child(_mk_label("阵亡丢失背包与胸挂内容物（装备本体·安全箱保留） · 整理时敌人不会停手", 12, _dim(0.55)))
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 16)
	v.add_child(cols)
	# 三栏：胸挂 → 背包 → 安全箱（栏序同时是 ↑↓ 跨栏序与 Z 移件视野序）
	for meta in [{"zone": "rig", "name": "胸挂"}, {"zone": "bag", "name": "背包"},
			{"zone": "sec", "name": "安全箱"}]:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 4)
		cols.add_child(col)
		var head := _mk_label(String(meta["name"]), 14, COL_OK if meta["zone"] == "sec" else COL_TEXT)
		col.add_child(head)
		var view := GridBagView.new()
		view.setup(self, String(meta["zone"]))
		col.add_child(view)
		_inv_views[String(meta["zone"])] = view
		if meta["zone"] == "rig":
			_inv_rig_label = head
		elif meta["zone"] == "bag":
			_inv_bag_label = head
		else:
			_inv_sec_label = head
	_inv_detail = _mk_label("", 13, COL_TEXT)
	v.add_child(_inv_detail)
	_inv_help = _mk_label("←→↑↓ 选格（↑↓ 跨栏） · 左键拖放摆位 · X 丢弃 · Z 移入下一容器 · U 使用", 12, _dim(0.5))
	v.add_child(_inv_help)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 10)
	v.add_child(btns)
	var bdrop := _inv_btn("X · 丢到地上")
	bdrop.pressed.connect(_inv_act_drop)
	btns.add_child(bdrop)
	_inv_move_btn = _inv_btn("Z · 放入安全箱")
	_inv_move_btn.pressed.connect(_inv_act_move)
	btns.add_child(_inv_move_btn)
	var buse := _inv_btn("U · 使用")
	buse.pressed.connect(_inv_act_use)
	btns.add_child(buse)
	var bclose := _inv_btn("Tab · 关闭")
	bclose.pressed.connect(func(): inv_close.emit())
	btns.add_child(bclose)
	# 拖放落点兜底：松手在栏外（暗幕/面板缝隙）= 取消拖拽，物品原地放回
	dim.gui_input.connect(func(ev: InputEvent): _inv_cancel_on_release(ev))
	panel.gui_input.connect(func(ev: InputEvent): _inv_cancel_on_release(ev))
	# 拖放 ghost：最顶全屏覆盖层，只画不收鼠标（MOUSE_FILTER_IGNORE）
	var ghost := DragGhost.new()
	ghost.attach(self)
	_inv_ghost = ghost
	_inv.add_child(_inv_ghost)
	_base.add_child(_inv)


func _inv_btn(txt: String) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", COL_TEXT)
	var sb := _sb_flat(Color(0.08, 0.12, 0.09, 0.95), Color(COL_ACCENT.r, COL_ACCENT.g, COL_ACCENT.b, 0.6), 1)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	return b


## main 可在 loot.set_loadout 处同步装备档网格形状（bp2=5×4 / rg3=5×4 等）；
## 未同步时沿用上次形状（初始 bp0 4×3 / rg0 4×2），只影响栅格观感，
## 占用/容量计数以 set_backpack 的格数口径为准
func set_inv_dims(bag_dim: Vector2i, rig_dim: Vector2i) -> void:
	if bag_dim.x > 0 and bag_dim.y > 0:
		_inv_bp_dim = Vector2i(maxi(1, bag_dim.x), maxi(1, bag_dim.y))
	if rig_dim.x > 0 and rig_dim.y > 0:
		_inv_rig_dim = Vector2i(maxi(1, rig_dim.x), maxi(1, rig_dim.y))


func show_inventory(bag: Array, rig: Array, sec: Array, cap: int,
		bag_dim: Vector2i = Vector2i.ZERO, rig_dim: Vector2i = Vector2i.ZERO) -> void:
	if _inv == null:
		setup()
	inv_visible = true
	_inv.visible = true
	_inv_drag = {}
	_inv_drag_over = ""
	_inv_zone = "bag"
	_inv_cx = 0
	_inv_cy = 0
	refresh_inventory(bag, rig, sec, cap, bag_dim, rig_dim)


func hide_inventory() -> void:
	inv_visible = false
	_inv_drag = {}
	if _inv != null:
		_inv.visible = false


## 三栏刷新：可选尾参传 Vector2i 形状（ZERO = 沿用上次）。三个数组是 loot 的
## 引用——main 改完 loot 再调这里，重画零拷贝
func refresh_inventory(bag: Array, rig: Array, sec: Array, cap: int,
		bag_dim: Vector2i = Vector2i.ZERO, rig_dim: Vector2i = Vector2i.ZERO) -> void:
	_inv_bag = bag
	_inv_rig = rig
	_inv_sec = sec
	_inv_cap = maxi(1, cap)
	set_inv_dims(bag_dim, rig_dim)
	# 场上件锚格超出当前形状 → 长栅格容纳（防御：正常 loot 链不会越界摆放）
	_inv_bp_dim = _absorb_dims(bag, _inv_bp_dim)
	_inv_rig_dim = _absorb_dims(rig, _inv_rig_dim)
	var zd := _inv_zone_dims(_inv_zone)
	_inv_cx = clampi(_inv_cx, 0, maxi(0, zd.x - 1))
	_inv_cy = clampi(_inv_cy, 0, maxi(0, zd.y - 1))
	var dims := {"rig": _inv_rig_dim, "bag": _inv_bp_dim, "sec": HDData.secure_dims(_inv_cap)}
	var arrs := {"rig": rig, "bag": bag, "sec": sec}
	for z in dims:
		var view := _inv_views[z] as GridBagView
		view.set_dims(dims[z].x, dims[z].y, arrs[z])
		view.queue_redraw()
	_inv_rig_label.text = "胸挂 %d/%d 格 · ₵%s" % [HDData.grid_used_cells(rig),
			_inv_rig_dim.x * _inv_rig_dim.y, _fmt(_arr_value(rig))]
	_inv_bag_label.text = "背包 %d/%d 格 · ₵%s" % [HDData.grid_used_cells(bag),
			_inv_bp_dim.x * _inv_bp_dim.y, _fmt(_arr_value(bag))]
	_inv_sec_label.text = "安全箱 %d/%d 格 · ₵%s（阵亡保留）" % [HDData.grid_used_cells(sec),
			_inv_cap, _fmt(_arr_value(sec))]
	_inv_refresh_detail()
	match _inv_zone:
		"rig":
			_inv_move_btn.text = "Z · 移入背包"
		"sec":
			_inv_move_btn.text = "Z · 取回背包"
		_:
			_inv_move_btn.text = "Z · 放入安全箱"


## 栏名 → 网格形状（安全箱按格数推 secure_dims：cells==slots）
func _inv_zone_dims(zone: String) -> Vector2i:
	match zone:
		"rig":
			return _inv_rig_dim
		"sec":
			return HDData.secure_dims(_inv_cap)
	return _inv_bp_dim


## 栏名 → 内容数组（未知栏回背包）
func _inv_zone_arr(zone: String) -> Array:
	match zone:
		"rig":
			return _inv_rig
		"sec":
			return _inv_sec
	return _inv_bag


## 栏内格坐标 → 占住该格的物品下标（无 → -1）
func _inv_idx_at(zone: String, cx: int, cy: int) -> int:
	var arr := _inv_zone_arr(zone)
	for i in arr.size():
		var it := arr[i] as Dictionary
		var d := HDData.item_dims(it)
		var ix := int(it.get("x", 0))
		var iy := int(it.get("y", 0))
		if cx >= ix and cx < ix + d.x and cy >= iy and cy < iy + d.y:
			return i
	return -1


static func _arr_value(arr: Array) -> int:
	var tv := 0
	for it in arr:
		tv += int(float((it as Dictionary).get("value", 0)))
	return tv


## 场上件锚格+占格超出形状 → 长到能容纳（散件缺 x/y 按 (0,0) 计，不撑界）
static func _absorb_dims(arr: Array, d: Vector2i) -> Vector2i:
	var out := d
	for it in arr:
		if typeof(it) != TYPE_DICTIONARY:
			continue
		var dd := HDData.item_dims(it)
		var ix := maxi(0, int((it as Dictionary).get("x", 0)))
		var iy := maxi(0, int((it as Dictionary).get("y", 0)))
		out.x = maxi(out.x, ix + dd.x)
		out.y = maxi(out.y, iy + dd.y)
	return out


## 详情行：选中格落在某件矩形内 → 该件名称/品质/₵价/占格；空格 → 分栏提示
func _inv_refresh_detail() -> void:
	var arr := _inv_zone_arr(_inv_zone)
	var idx := _inv_idx_at(_inv_zone, _inv_cx, _inv_cy)
	if idx < 0:
		match _inv_zone:
			"rig":
				_inv_detail.text = "胸挂空 —— 钥匙·物资放胸挂同样认（开锁/快捷键同权）"
			"sec":
				_inv_detail.text = "安全箱空 —— 放进来阵亡也不丢"
			_:
				_inv_detail.text = "背包空空 —— 搜箱子去"
		_inv_detail.add_theme_color_override("font_color", _dim(0.5))
		return
	var cur: Dictionary = arr[idx]
	var rid := clampi(int(cur.get("rarity", 0)), 0, 6)
	var d := HDData.item_dims(cur)
	_inv_detail.text = "%s · %s · ₵%s · 占格 %d×%d%s" % [String(cur.get("name", "")),
			String(HDData.RARITY[rid]["name"]), _fmt(int(float(cur.get("value", 0)))),
			d.x, d.y, "（安全箱内 U 拒用）" if _inv_zone == "sec" else ""]
	_inv_detail.add_theme_color_override("font_color", HDData.RARITY[rid]["color"])


## 栏序：↑↓ 跨栏序 = Z 移件视野序（胸挂→背包→安全箱）
const INV_ZONES := ["rig", "bag", "sec"]


## 鼠标/键盘共用选中（view 松手或点击时回填）
func _inv_select(zone: String, cx: int, cy: int) -> void:
	_inv_zone = zone
	_inv_cx = cx
	_inv_cy = cy
	refresh_inventory(_inv_bag, _inv_rig, _inv_sec, _inv_cap)


func _inv_act_drop() -> void:
	var idx := _inv_idx_at(_inv_zone, _inv_cx, _inv_cy)
	if idx >= 0:
		inv_drop.emit(_inv_zone, idx)
		refresh_inventory(_inv_bag, _inv_rig, _inv_sec, _inv_cap)


## U 使用：胸挂件与背包件同权（main 走 _use_item(kind, zone) 精确扣）；安全箱拒用
func _inv_act_use() -> void:
	var idx := _inv_idx_at(_inv_zone, _inv_cx, _inv_cy)
	if idx < 0:
		return
	if _inv_zone == "sec":
		toast("安全箱里的物资不能直接用 —— 先 Z 取回背包", COL_LOW)
		return
	inv_use.emit(_inv_zone, idx)


## Z 移入下一容器：背包→安全箱、胸挂→背包、安全箱→背包（目标映射在 main）
func _inv_act_move() -> void:
	var idx := _inv_idx_at(_inv_zone, _inv_cx, _inv_cy)
	if idx < 0:
		return
	match _inv_zone:
		"rig":
			inv_move.emit("rig", idx)
		"sec":
			inv_move.emit("sec", idx)
		_:
			inv_move.emit("bag", idx)
	refresh_inventory(_inv_bag, _inv_rig, _inv_sec, _inv_cap)


## 键盘格坐标导航：←→ 栏内移动（边界不回绕）；↓ 栏底切下一栏、↑ 栏顶切上一栏
## （栏序 胸挂→背包→安全箱），切栏后 cx 钳进新栏宽、cy 落顶行/底行
func _inv_step(dx: int, dy: int) -> void:
	var zd := _inv_zone_dims(_inv_zone)
	var nx := clampi(_inv_cx + dx, 0, maxi(0, zd.x - 1))
	var ny := clampi(_inv_cy + dy, 0, maxi(0, zd.y - 1))
	if dy > 0 and _inv_cy >= zd.y - 1 and ny == _inv_cy:
		_inv_switch_zone(1, 0)          # 越栏底 → 下一栏顶行
	elif dy < 0 and _inv_cy <= 0 and ny == _inv_cy:
		_inv_switch_zone(-1, -1)        # 越栏顶 → 上一栏底行
	else:
		_inv_cx = nx
		_inv_cy = ny
	refresh_inventory(_inv_bag, _inv_rig, _inv_sec, _inv_cap)


func _inv_switch_zone(dir: int, cy_at: int) -> void:
	var i := INV_ZONES.find(_inv_zone) + dir
	if i < 0 or i >= INV_ZONES.size():
		return
	_inv_zone = INV_ZONES[i]
	var zd := _inv_zone_dims(_inv_zone)
	_inv_cx = clampi(_inv_cx, 0, maxi(0, zd.x - 1))
	_inv_cy = zd.y - 1 if cy_at < 0 else clampi(cy_at, 0, maxi(0, zd.y - 1))


# ---- 拖放（抓起 ghost → 目标格松手 → inv_place_item；失败原地放回 + 提示） ----

func _inv_begin_drag(zone: String, idx: int, grab_at: Vector2) -> void:
	var arr := _inv_zone_arr(zone)
	if idx < 0 or idx >= arr.size():
		return
	var it := arr[idx] as Dictionary
	var d := HDData.item_dims(it)
	_inv_drag = {"zone": zone, "idx": idx, "w": d.x, "h": d.y,
			"icon": HDData.norm_icon(String(it.get("icon", ""))),
			"rarity": clampi(int(it.get("rarity", 0)), 0, 6)}
	_inv_drag_off = Vector2(float(d.x), float(d.y)) * GridBagView.CELL * 0.5
	_inv_drag_pos = grab_at - _inv_drag_off
	_inv_drag_over = zone
	_inv_redraw_all()


## 松手在栏外（暗幕/面板缝隙）：取消拖拽（件从未离位 = 原地放回）
func _inv_cancel_on_release(ev: InputEvent) -> void:
	if _inv_drag.is_empty():
		return
	if ev is InputEventMouseButton and not (ev as InputEventMouseButton).pressed \
			and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_inv_cancel_drag()


func _inv_cancel_drag() -> void:
	_inv_drag = {}
	_inv_drag_over = ""
	_inv_redraw_all()


## 指针所在的拖放目标栏（"" = 三栏之外）。ghost 帧步维护 _inv_drag_over 用
## （2026-12-30 修「捡起的物品卡住」：旧实现跟手/预览只活在网格栏内 motion 上）
func _inv_over_zone_at(mp: Vector2) -> String:
	for z in INV_ZONES:
		var v := _inv_views.get(z) as GridBagView
		if v != null and v.get_global_rect().has_point(mp):
			return z
	return ""


## 全局松手路由（DragGhost._input 每次左键松开都调）：栏上 = 放置（_inv_end_drag
## 口径不变），栏外 = 取消原地放回。修「松手落在按钮/暗幕上没人接，物品一直拖起」
func _inv_release_at(mp: Vector2) -> void:
	if _inv_drag.is_empty():
		return
	var z := _inv_over_zone_at(mp)
	if z != "":
		var v := _inv_views[z] as GridBagView
		# Control 无 Node2D.to_local——用 get_global_transform 逆变换（与 _gui_input
		# 的正向 get_global_transform() * mb.position 精确互逆）
		_inv_end_drag(v, v.get_global_transform().affine_inverse() * mp)
	else:
		_inv_cancel_drag()


func _inv_redraw_all() -> void:
	for z in _inv_views:
		(_inv_views[z] as GridBagView).queue_redraw()
	if _inv_ghost != null:
		_inv_ghost.queue_redraw()


## 松手：目标格 = 指针格（钳位让 w×h 不出界）。HUD 先用 grid_fits_at 预检
## （与 loot.place_item 同口径：同栏挪位先摘自己再验）——不通过直接提示「放不下」
## 不发信号（物品原地放回）；通过则发 inv_place_item，loot 是唯一权威
func _inv_end_drag(view: GridBagView, at_local: Vector2) -> void:
	if _inv_drag.is_empty() or view == null:
		return
	var from := String(_inv_drag["zone"])
	var idx := int(_inv_drag["idx"])
	var dw := int(_inv_drag["w"])
	var dh := int(_inv_drag["h"])
	var cx := clampi(int(at_local.x / GridBagView.CELL), 0, maxi(0, view.gw - 1))
	var cy := clampi(int(at_local.y / GridBagView.CELL), 0, maxi(0, view.gh - 1))
	var ax := maxi(0, mini(cx, view.gw - dw))
	var ay := maxi(0, mini(cy, view.gh - dh))
	_inv_drag = {}
	_inv_drag_over = ""
	var dst := _inv_zone_arr(view.zone)
	var rest: Array = dst.duplicate()
	if view.zone == from and idx >= 0 and idx < rest.size():
		rest.remove_at(idx)   # 同栏挪位：先摘自己再验（防止被自身旧占格误判碰撞）
	if not HDData.grid_fits_at(view.gw, view.gh, rest, ax, ay, dw, dh):
		_inv_redraw_all()
		refresh_inventory(_inv_bag, _inv_rig, _inv_sec, _inv_cap)
		toast("放不下 —— 目标格被占或形状不通", COL_LOW)
		return
	inv_place_item.emit(from, idx, view.zone, ax, ay)
	refresh_inventory(_inv_bag, _inv_rig, _inv_sec, _inv_cap)


# ================= 每帧衰减 =================

func _process(dt: float) -> void:
	if _center != null and _center.hit_t > 0.0:
		_center.hit_t = maxf(0.0, _center.hit_t - dt)
		_center.queue_redraw()
	if _danger_panel != null and _danger_panel.visible:
		_pulse_t += dt
		_danger_panel.modulate.a = 0.72 + 0.28 * absf(sin(_pulse_t * 4.0))
	if _hit_ind != null and not _hit_ind.hits.is_empty():
		for h in _hit_ind.hits:
			h["t"] = float(h["t"]) - dt
		_hit_ind.hits = _hit_ind.hits.filter(func(h): return float(h["t"]) > 0.0)
		_hit_ind.queue_redraw()
	var fi := _feeds.size() - 1
	while fi >= 0:
		var fr: Dictionary = _feeds[fi]
		fr["t"] = float(fr["t"]) - dt
		var fnode := fr["node"] as Control
		fnode.modulate.a = clampf(float(fr["t"]) / 0.6, 0.0, 1.0)
		if float(fr["t"]) <= 0.0:
			_feeds.remove_at(fi)
			if fnode.get_parent() != null:
				fnode.get_parent().remove_child(fnode)
			fnode.queue_free()
		fi -= 1
	# 开局简报卡组寿元（尾段 1.5s 渐隐）
	if _brief_t > 0.0:
		_brief_t = maxf(0.0, _brief_t - dt)
		if _brief_box != null:
			_brief_box.modulate.a = clampf(_brief_t / 1.5, 0.0, 1.0)
			if _brief_t <= 0.0:
				_brief_box.visible = false
	var i := _toasts.size() - 1
	while i >= 0:
		var rec: Dictionary = _toasts[i]
		rec["t"] = float(rec["t"]) - dt
		var left := float(rec["t"])
		var node := rec["node"] as Control
		node.modulate.a = clampf(left / 0.4, 0.0, 1.0)
		if left <= 0.0:
			_toasts.remove_at(i)
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.queue_free()
		i -= 1


# ================= UI 小工具 =================

func _mk_label(txt: String, fsize: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _sb_flat(bg: Color, border: Color, bw: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(3)
	return sb


func _dim(a: float) -> Color:
	return Color(COL_TEXT.r, COL_TEXT.g, COL_TEXT.b, a)


## 金额千分位格式化：1234567 -> "1,234,567"
static func _fmt(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = "," + out
	return ("-" if n < 0 else "") + out


# ================= 自定义绘制控件 =================

## 屏幕中心层：四短线十字准星（开镜隐藏）+ X 命中标记 + 交互进度圈/文字
class CenterLayer extends Control:
	const COL_CROSS := Color(0.85, 1.0, 0.92, 0.95)
	const COL_ACCENT := Color(1, 0.7, 0.36)
	const COL_TEXT := Color(0.85, 0.87, 0.82)

	var ads_on := false           # true = 开镜，准星隐藏
	var melee_reach := false      # 刀装上且准星朝向刺程内目标 → 准星点亮琥珀
	var hit_t := 0.0              # 命中标记剩余寿命
	var hit_dur := 0.24
	var hit_kill := false
	var hit_head := false
	var hit_armor := false
	var prompt_text := ""         # 空 = 不显示
	var prompt_prog := -1.0       # <0 = 只显示文字不画圈

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		if not ads_on:
			var gap := 6.0
			var ln := 9.0
			var col_cross := COL_ACCENT if melee_reach else COL_CROSS
			draw_line(c + Vector2(gap, 0), c + Vector2(gap + ln, 0), col_cross, 2.0)
			draw_line(c - Vector2(gap, 0), c - Vector2(gap + ln, 0), col_cross, 2.0)
			draw_line(c + Vector2(0, gap), c + Vector2(0, gap + ln), col_cross, 2.0)
			draw_line(c - Vector2(0, gap), c - Vector2(0, gap + ln), col_cross, 2.0)
			draw_circle(c, 1.6, col_cross)
		if hit_t > 0.0:
			var a := clampf(hit_t / maxf(hit_dur, 0.01), 0.0, 1.0)
			var col := Color(1, 1, 1, a)
			if hit_kill:
				col = Color(1.0, 0.35, 0.25, a)
			elif hit_head:
				col = Color(1.0, 0.82, 0.34, a)
			elif hit_armor:
				col = Color(0.4, 0.72, 1.0, a)
			for i in 4:
				var dir := Vector2.RIGHT.rotated(PI * 0.25 + float(i) * PI * 0.5)
				draw_line(c + dir * 7.0, c + dir * 14.0, col, 2.0)
		if prompt_text != "":
			var f := get_theme_default_font()
			if f != null:
				if prompt_prog >= 0.0:
					draw_arc(c + Vector2(0, 46), 12.0, -PI * 0.5,
							-PI * 0.5 + TAU * clampf(prompt_prog, 0.0, 1.0),
							26, COL_ACCENT, 3.0)
				draw_string(f, c + Vector2(-170, 88), prompt_text,
						HORIZONTAL_ALIGNMENT_CENTER, 340, 14, COL_TEXT)


## 开镜覆盖层：按 kind 画分划（渐晕已按用户要求整体移除）
class ScopeOverlay extends Control:
	const COL_RETICLE := Color(0.92, 0.96, 0.86, 0.95)
	const COL_RED := Color(1.0, 0.3, 0.2)
	const COL_GREEN := Color(0.4, 1.0, 0.62)

	var kind := "iron"
	var zoom := 1.0

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_scope(k: String, z: float) -> void:
		kind = k
		zoom = z
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		# 高倍镜镜框（2026-10-30 用户报告「高倍镜没有镜框」）：optic/sniper/thermal
		# 画镜筒观感——圆形视场黑环 + 环外四角压暗。旧渐晕因「机瞄角更黑」被整体
		# 移除误伤了高倍镜（分划悬浮全屏读不出「在镜内」）；iron/reddot/holo 维持无框
		if kind == "optic" or kind == "sniper" or kind == "thermal":
			var r_scope: float = minf(size.x, size.y) * (0.36 if kind == "sniper" else 0.40)
			# 环外四角：径向渐变压黑（从环缘到屏角 0.88 不透明）
			var corner: Vector2 = Vector2(size.x, size.y)
			var r_max: float = c.length()
			for k in 12:
				var t0: float = lerp(r_scope, r_max, float(k) / 12.0)
				var t1: float = lerp(r_scope, r_max, float(k + 1) / 12.0)
				var a0: float = clampf((float(k) / 12.0) ** 1.6 * 0.88, 0.0, 0.88)
				draw_arc(c, (t0 + t1) * 0.5, 0.0, TAU, 48,
						Color(0.02, 0.02, 0.02, a0), t1 - t0 + 1.5)
			# 视场黑环边缘（细亮线内衬让环缘干净不锯齿）
			draw_arc(c, r_scope, 0.0, TAU, 96, Color(0.02, 0.02, 0.02, 0.97),
					maxf(6.0, size.y * 0.012))
			draw_arc(c, r_scope - maxf(3.0, size.y * 0.006), 0.0, TAU, 96,
					Color(0.12, 0.13, 0.12, 0.5), 2.0)
		match kind:
			"reddot":
				# 无框红点镜：镜体已无环框 → 分划只留中心红点（旧 26px 红圈
				# 是「镜环示形」，与无框窗冲突删除；点径 2.6→3.2 保开镜可见性，
				# 2026-10 镜窗改大 60×45mm 后随窗微调至 4.0——别夸张，留观察余量）
				draw_circle(c, 4.0, COL_RED)
			"holo":
				draw_rect(Rect2(c - Vector2(48, 36), Vector2(96, 72)),
						Color(COL_GREEN.r, COL_GREEN.g, COL_GREEN.b, 0.4), false, 1.6)
				draw_circle(c, 2.2, COL_GREEN)
				draw_line(c + Vector2(48, 0), c + Vector2(60, 0),
						Color(COL_GREEN.r, COL_GREEN.g, COL_GREEN.b, 0.5), 1.2)
			"optic":
				_mil_cross(c, COL_RETICLE, 150.0, 34.0)
			"sniper":
				_mil_cross(c, COL_RETICLE, 220.0, 46.0)
			"thermal":
				draw_rect(Rect2(Vector2.ZERO, size), Color(0.3, 0.85, 0.45, 0.12))
				_mil_cross(c, COL_RETICLE, 120.0, 28.0)
			_:
				pass   # iron：无覆盖层（渐晕已按用户要求移除）
		if zoom > 1.51:
			var f := get_theme_default_font()
			if f != null:
				draw_string(f, c + Vector2(-70, -180), "%.1f×" % zoom,
						HORIZONTAL_ALIGNMENT_CENTER, 140, 15,
						Color(0.92, 0.96, 0.86, 0.9))

	## 密位十字：中心留 gap，四向伸出 reach，带密位短杆
	func _mil_cross(c: Vector2, col: Color, reach: float, gap: float) -> void:
		draw_line(c + Vector2(0, gap), c + Vector2(0, reach), col, 1.6)
		draw_line(c - Vector2(0, gap), c - Vector2(0, reach), col, 1.6)
		draw_line(c + Vector2(gap, 0), c + Vector2(reach, 0), col, 1.6)
		draw_line(c - Vector2(gap, 0), c - Vector2(reach, 0), col, 1.6)
		for i in range(1, 5):
			var d := gap + (reach - gap) * 0.2 * float(i)
			draw_line(c + Vector2(-4, d), c + Vector2(4, d), col, 1.3)
			draw_line(c + Vector2(-4, -d), c + Vector2(4, -d), col, 1.3)
			draw_line(c + Vector2(d, -4), c + Vector2(d, 4), col, 1.3)
			draw_line(c + Vector2(-d, -4), c + Vector2(-d, 4), col, 1.3)



## 屏幕边缘红渐晕（危险区警示；可见性由宿主控制）
class EdgeVignette extends Control:
	## 危险区边缘红晕：屏幕中心透明、四角柔和渐红（径向 smoothstep）。
	## 原实现是四圈实心矩形且越往里越不透明——画面上读成一圈硬边红框，像渲染故障
	const TINT := Color(0.78, 0.16, 0.08)

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cr := ColorRect.new()
		cr.set_anchors_preset(Control.PRESET_FULL_RECT)
		cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sh := Shader.new()
		sh.code = """
shader_type canvas_item;
uniform vec4 tint : source_color = vec4(0.78, 0.16, 0.08, 1.0);
uniform float strength = 0.45;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p * vec2(0.92, 1.0));
	COLOR = vec4(tint.rgb, smoothstep(0.78, 1.42, d) * strength);
}
"""
		var sm := ShaderMaterial.new()
		sm.shader = sh
		sm.set_shader_parameter("tint", TINT)
		cr.material = sm
		add_child(cr)



## 顶部指南针（2026-10 改进方案第 4 节）：560 px 宽、视野 ±60°；每 5° 小刻度、
## 15° 中刻度、45° 方位字（北/东北…），中央朝向读数；撤离点等标记按方位角落在
## 刻度带上（超出视野贴边显示箭头），下挂距离
class CompassBar extends Control:
	const W := 560.0
	const H := 40.0
	const SPAN := 60.0                  # 半视野（度）
	const NAMES := {0: "北", 45: "东北", 90: "东", 135: "东南", 180: "南", 225: "西南", 270: "西", 315: "西北"}
	var heading := 0.0
	var markers: Array = []             # [{bearing, label, color}]

	func _init() -> void:
		set_anchors_preset(Control.PRESET_CENTER_TOP)
		offset_left = -W * 0.5
		offset_right = W * 0.5
		offset_top = 6
		offset_bottom = 6 + H + 44
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _wrap(d: float) -> float:
		return fposmod(d + 180.0, 360.0) - 180.0

	func _draw() -> void:
		var f := get_theme_default_font()
		var px := W / (SPAN * 2.0)
		var cx := W * 0.5
		draw_rect(Rect2(0, 0, W, H), Color(0.02, 0.05, 0.03, 0.45))
		var base := int(floor((heading - SPAN) / 5.0)) * 5
		var a := base
		while a <= heading + SPAN + 5:
			var d := _wrap(float(a) - heading)
			if absf(d) <= SPAN:
				var x := cx + d * px
				var deg := posmod(a, 360)
				var fade := 1.0 - absf(d) / SPAN * 0.6
				if deg % 45 == 0:
					draw_line(Vector2(x, H - 12), Vector2(x, H), Color(1, 1, 1, 0.9 * fade), 2.0)
					if f != null:
						var nm: String = NAMES.get(deg, str(deg))
						var col := Color(1.0, 0.7, 0.36, fade) if deg == 0 else Color(0.85, 0.87, 0.82, fade)
						var tw := f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
						draw_string(f, Vector2(x - tw * 0.5, 17), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)
				elif deg % 15 == 0:
					draw_line(Vector2(x, H - 9), Vector2(x, H), Color(1, 1, 1, 0.7 * fade), 1.5)
					if f != null:
						var ns := str(deg)
						var tw2 := f.get_string_size(ns, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
						draw_string(f, Vector2(x - tw2 * 0.5, 15), ns, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.85, 0.87, 0.82, 0.55 * fade))
				else:
					draw_line(Vector2(x, H - 5), Vector2(x, H), Color(1, 1, 1, 0.45 * fade), 1.0)
			a += 5
		# 中央朝向指针 + 读数
		draw_colored_polygon(PackedVector2Array([Vector2(cx - 6, H + 7), Vector2(cx + 6, H + 7), Vector2(cx, H + 1)]), Color(1.0, 0.7, 0.36))
		# 标记（撤离点等）：先画三角，标签按横向位置排布，撞上就换下一行（最多 3 行）
		var labels: Array = []
		for m in markers:
			var md := _wrap(float(m["bearing"]) - heading)
			var col2: Color = m.get("color", Color(0.49, 0.89, 0.66))
			var x2 := cx + clampf(md, -SPAN, SPAN) * px
			if absf(md) <= SPAN:
				draw_colored_polygon(PackedVector2Array([Vector2(x2 - 7, H - 22), Vector2(x2 + 7, H - 22), Vector2(x2, H - 12)]), col2)
			else:
				var sgn := signf(md)
				draw_colored_polygon(PackedVector2Array([Vector2(x2 - sgn * 2, H - 26), Vector2(x2 - sgn * 2, H - 10), Vector2(x2 + sgn * 9, H - 18)]), col2)
			if f != null:
				var lbl := str(m.get("label", ""))
				var tw3 := f.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
				labels.append({"x": clampf(x2 - tw3 * 0.5, 0.0, W - tw3), "w": tw3, "t": lbl, "c": col2})
		labels.sort_custom(func(p, q): return float(p["x"]) < float(q["x"]))
		var row_end := [-INF, -INF, -INF]
		for lb in labels:
			var row := 0
			while row < 2 and float(lb["x"]) < float(row_end[row]) + 6.0:
				row += 1
			row_end[row] = float(lb["x"]) + float(lb["w"])
			draw_string(f, Vector2(float(lb["x"]), H + 16 + row * 13), str(lb["t"]),
					HORIZONTAL_ALIGNMENT_LEFT, -1, 11, lb["c"])


## 受击方向弧：准星外圈 120 px 半径的红色弧段，指向来袭方向（相对视线），1.4 s 淡出
class HitIndicator extends Control:
	const LIFE := 1.4
	const R := 120.0
	var hits: Array = []                # [{a, t}]

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		for h in hits:
			var k := clampf(float(h["t"]) / LIFE, 0.0, 1.0)
			# 屏幕坐标：0 = 正上（前方），顺时针为正（右侧）
			var ang := float(h["a"]) - PI * 0.5
			draw_arc(c, R, ang - 0.32, ang + 0.32, 18, Color(1.0, 0.18, 0.12, 0.85 * k), 7.0, true)
			var tip := c + Vector2(cos(ang), sin(ang)) * (R + 14.0)
			var l := c + Vector2(cos(ang - 0.09), sin(ang - 0.09)) * (R + 4.0)
			var r := c + Vector2(cos(ang + 0.09), sin(ang + 0.09)) * (R + 4.0)
			draw_colored_polygon(PackedVector2Array([l, tip, r]), Color(1.0, 0.18, 0.12, 0.85 * k))


## 网格栏视图（Tab 背包三栏之一）：自绘网格线 + 跨格品质色块（低饱和底 + 描边）
## + 徽标/名称省略号 + 当前格橙色选中框 + 拖放落点预览（可行绿框/冲突红框）。
## GridContainer 无法跨格合并故手绘；CELL=44px（红包 6×6=264px，面板总高 ≈620px
## 装 810 设计高）。占格块按物品锚格 (x,y) 与 w×h 画
class GridBagView extends Control:
	const CELL := 44.0
	const COL_GRID := Color(1, 1, 1, 0.08)
	const COL_BG := Color(0.05, 0.08, 0.06, 0.9)
	const COL_NAME := Color(0.9, 0.92, 0.88)
	const COL_VALUE := Color(0.49, 0.89, 0.66)

	var hud: HDHud = null           # 外层 HUD（选中格/拖放态/信号 emit 的回查）
	var zone := "bag"
	var gw := 4
	var gh := 3
	var items: Array = []
	var _mouse := Vector2(-1, -1)   # 本地鼠标（出栏 = -1）

	func setup(owner: HDHud, z: String) -> void:
		hud = owner
		zone = z
		mouse_filter = Control.MOUSE_FILTER_STOP

	func set_dims(w: int, h: int, arr: Array) -> void:
		gw = maxi(1, w)
		gh = maxi(1, h)
		items = arr
		custom_minimum_size = Vector2(float(gw) * CELL, float(gh) * CELL)

	func _cell_of(local: Vector2) -> Vector2i:
		return Vector2i(clampi(int(local.x / CELL), 0, gw - 1),
				clampi(int(local.y / CELL), 0, gh - 1))

	func _item_idx_at(cell: Vector2i) -> int:
		for i in items.size():
			var it := items[i] as Dictionary
			var d := HDData.item_dims(it)
			var ix := int(it.get("x", 0))
			var iy := int(it.get("y", 0))
			if cell.x >= ix and cell.x < ix + d.x and cell.y >= iy and cell.y < iy + d.y:
				return i
		return -1

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			_mouse = event.position
			# ghost 位置/_inv_drag_over 由 DragGhost._process 帧步统一维护（此处
			# 只收本栏 motion——栏外事件不进视图，挂在这里就是「物品卡住」根因）
			queue_redraw()
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index != MOUSE_BUTTON_LEFT:
				return
			var cell := _cell_of(mb.position)
			if hud != null:
				hud._inv_select(zone, cell.x, cell.y)
				if mb.pressed:
					var idx := _item_idx_at(cell)
					if idx >= 0:
						hud._inv_begin_drag(zone, idx, get_global_transform() * mb.position)
				elif not hud._inv_drag.is_empty():
					hud._inv_end_drag(self, mb.position)
			queue_redraw()
			accept_event()

	func _draw() -> void:
		var w := float(gw) * CELL
		var h := float(gh) * CELL
		draw_rect(Rect2(0, 0, w, h), COL_BG)
		for x in gw + 1:
			draw_line(Vector2(float(x) * CELL, 0), Vector2(float(x) * CELL, h), COL_GRID, 1.0)
		for y in gh + 1:
			draw_line(Vector2(0, float(y) * CELL), Vector2(w, float(y) * CELL), COL_GRID, 1.0)
		var f := get_theme_default_font()
		var dragging: bool = hud != null and not hud._inv_drag.is_empty()
		for i in items.size():
			var it := items[i] as Dictionary
			var d := HDData.item_dims(it)
			var col: Color = HDData.RARITY[clampi(int(it.get("rarity", 0)), 0, 6)]["color"]
			var r := Rect2(float(int(it.get("x", 0))) * CELL, float(int(it.get("y", 0))) * CELL,
					float(d.x) * CELL, float(d.y) * CELL)
			# 拖起中的件半透明（挂起感）；同栏其余件不淡化
			var lifted: bool = dragging and String(hud._inv_drag["zone"]) == zone \
					and int(hud._inv_drag["idx"]) == i
			var fade := 0.35 if lifted else 1.0
			draw_rect(r, Color(col.r * 0.3 + 0.03, col.g * 0.3 + 0.05, col.b * 0.3 + 0.04, 0.92 * fade))
			draw_rect(r.grow(-1.5), Color(col.r, col.g, col.b, 0.85 * fade), false, 2.0)
			if f == null:
				continue
			draw_string(f, r.position + Vector2(5, 17), HDData.norm_icon(String(it.get("icon", ""))),
					HORIZONTAL_ALIGNMENT_LEFT, maxf(10.0, r.size.x - 10.0), 13,
					Color(col.r, col.g, col.b, fade))
			# 名称：块宽 ≥2 格才画（1×1 只有徽标），右缘省略号
			if d.x >= 2:
				var nm := _ellipsis(String(it.get("name", "")), f, 12, r.size.x - 28.0)
				draw_string(f, r.position + Vector2(26, 17), nm, HORIZONTAL_ALIGNMENT_LEFT,
						maxf(10.0, r.size.x - 28.0), 12, Color(COL_NAME.r, COL_NAME.g, COL_NAME.b, fade))
			# 价值：块高 ≥2 格画第二行（1×1 太挤不画，选中详情里有）
			if d.y >= 2:
				draw_string(f, r.position + Vector2(5, 34),
						"₵" + HDHud._fmt(int(float(it.get("value", 0)))),
						HORIZONTAL_ALIGNMENT_LEFT, maxf(10.0, r.size.x - 10.0), 11,
						Color(COL_VALUE.r, COL_VALUE.g, COL_VALUE.b, fade))
		# 当前格选中框（橙）
		if hud != null and hud._inv_zone == zone:
			var sc := Vector2(float(hud._inv_cx), float(hud._inv_cy)) * CELL
			draw_rect(Rect2(sc + Vector2(1, 1), Vector2(CELL - 2, CELL - 2)),
					Color(1, 0.7, 0.36, 0.95), false, 2.0)
		# 拖放落点预览：可行绿框 / 冲突红框（同栏挪位先摘自己再验，与 loot 同口径）
		if dragging and hud._inv_drag_over == zone and _mouse.x >= 0:
			var dg := hud._inv_drag
			var dw := int(dg["w"])
			var dh := int(dg["h"])
			var cell2 := _cell_of(_mouse)
			var ax := maxi(0, mini(cell2.x, gw - dw))
			var ay := maxi(0, mini(cell2.y, gh - dh))
			var rest: Array = items.duplicate()
			var di := int(dg["idx"])
			if String(dg["zone"]) == zone and di >= 0 and di < rest.size():
				rest.remove_at(di)
			var ok := HDData.grid_fits_at(gw, gh, rest, ax, ay, dw, dh)
			var rr := Rect2(float(ax) * CELL, float(ay) * CELL, float(dw) * CELL, float(dh) * CELL)
			var pc := Color(0.4, 1.0, 0.62, 0.9) if ok else Color(1.0, 0.35, 0.25, 0.9)
			draw_rect(rr.grow(-1.0), pc, false, 2.0)

	## 名称右缘省略号（draw_string 无自动截断，按字宽量取）
	func _ellipsis(txt: String, f: Font, fs: int, max_w: float) -> String:
		if max_w <= 0.0:
			return ""
		if float(f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x) <= max_w:
			return txt
		var t := txt
		while t.length() > 1:
			t = t.substr(0, t.length() - 1)
			if float(f.get_string_size(t + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x) <= max_w:
				return t + "…"
		return t


## 拖放 ghost：跟手的半透明占格块（品质底 + 徽标），全屏覆盖层只画不收鼠标
class DragGhost extends Control:
	var hud: HDHud = null

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func attach(owner: HDHud) -> void:
		hud = owner

	## 拖放全程跟手：每帧取全局鼠标。不再依赖悬停网格栏内的 motion 事件
	## （面板缝隙/标题/按钮上事件不进 GridBagView，旧实现 ghost 卡死在最后一格）
	func _process(_dt: float) -> void:
		if hud == null or hud._inv_drag.is_empty():
			return
		var mp := get_global_mouse_position()
		hud._inv_drag_pos = mp - hud._inv_drag_off
		var z := hud._inv_over_zone_at(mp)
		if hud._inv_drag_over != z:
			hud._inv_drag_over = z   # 出栏清空 = 预览不再残留
			hud._inv_redraw_all()
		else:
			queue_redraw()

	## 全局松手兜底：_input 先于 GUI 路由，任何位置松开都终结拖放（栏上放置 /
	## 栏外原地放回）。之后 GUI 再看到的 _inv_drag 已空——视图/暗幕分支自然 no-op
	func _input(event: InputEvent) -> void:
		if hud == null or hud._inv_drag.is_empty():
			return
		if event is InputEventMouseButton and not (event as InputEventMouseButton).pressed \
				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			hud._inv_release_at(get_global_mouse_position())

	func _draw() -> void:
		if hud == null or hud._inv_drag.is_empty():
			return
		var d := hud._inv_drag
		var col: Color = HDData.RARITY[clampi(int(d["rarity"]), 0, 6)]["color"]
		var sz := Vector2(float(d["w"]), float(d["h"])) * GridBagView.CELL
		var r := Rect2(hud._inv_drag_pos, sz)
		draw_rect(r, Color(col.r, col.g, col.b, 0.32))
		draw_rect(r, Color(col.r, col.g, col.b, 0.9), false, 2.0)
		var f := get_theme_default_font()
		if f != null:
			draw_string(f, r.position + Vector2(6, 18), String(d["icon"]),
					HORIZONTAL_ALIGNMENT_LEFT, maxf(10.0, sz.x - 12.0), 13, col)
