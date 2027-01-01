class_name HuoDaiMain
extends Node3D
## 烽火地带（Godot 版）主装配与模式状态机 —— 网页版 fps.html 的移植
## 模式：LOBBY 大厅（出发/仓库/改枪台/交易行/签到）→ MISSION 行动（搜刮→撤离）→ RANGE 靶馆
## 全部节点代码装配（工程约定：无 .tscn 拼场景）；模块间鸭子类型注入，契约见 hd_data.gd

enum Mode { LOBBY, MISSION, RANGE }

## 靶场练习备弹（虚拟弹药）：每枪固定大额，与 stash 库存完全无关——
## 取 9999 而非 999 是为了让单次练习会话几乎不可能打空（HUD 显示 ∞，
## 若内部真耗尽会「显示 ∞ 却拒绝换弹」自相矛盾）；离场/重开一律丢弃，
## 绝不回写库存（回写=靶场无限刷弹漏洞，经济红线）
const RANGE_RESERVE := 9999

var mode: int = Mode.LOBBY
var paused: bool = false

var stash: HDStash
var world: HDWorld
var targets: HDTargets
var player: HDPlayer
var guns: HDGuns
var soldiers: HDSoldiers
var loot: HDLoot
var hud: HDHud
var lobby: HDLobby
var lobby_scene   # 3D 出发大厅（hd_lobby_scene.gd，preload 常量见下；新脚本不设 class_name）
var audio: HDAudio
var tracers   # TracerPool（无 class_name，preload）
var airdrop   # 空投事件（hd_airdrop.gd，无 class_name，preload）
var locks     # 钥匙锁房（hd_locks.gd，无 class_name，preload——「更好玩」阶段 B）
var thrower   # 投掷物（hd_throw.gd，无 class_name，preload——「更好玩」阶段 D）

## 新脚本一律 preload（-s 测试/探针跑法不刷新全局类缓存，class_name 会编译失败）
const LobbyScene := preload("res://scripts/hd_lobby_scene.gd")

var _kills: int = 0
var _raid_t: float = 0.0
var _extract_t: float = 0.0
## 带入即风险（2026-10）：局内且未结算 = 放弃/重开视同阵亡；结算后置 false
## （结算页 R/Enter 再走 _restart_current/_back_to_lobby 不会二次结算）
var _raid_live := false
var _raid_loadout: Dictionary = {}   # 本局实际带进来的主副武器（阵亡按它丢）
var _step_acc := 0.0                 # 玩家脚步：累计步行距离（够一步就响一声）
var _last_ppos := Vector3.ZERO
## 第三阶段（改进方案第 5/6 节）：撤离点开放状态 / 拉闸进度 / 物资使用 / 局时提醒
var _extracts := {}                  # id -> {"enabled": bool, "open": bool}
var _lever_t := 0.0
var _using := {}                     # 正在使用的物资 {kind, t, dur}
var _regen_left := 0.0               # 止痛药待缓回血量
var _warned := {}                    # 局时提醒（已提示的剩余秒档）
var _airdrop_fired := false          # 本局空投已投放
var _raid_wear := {}                 # 本局各枪磨损（开火发数 × DUR_PER_SHOT，局终写回 stash）
var _kit_id := ""                    # 本局制式套（"" = 自备；花券换套内预组装备，2026-12-31）
var _raid_insured := false           # 本局出发时投了保
var _last_deploy := {}               # 上次出发参数（重开沿用地图/天气/保险，不退回默认晴天裸局）
var _range_gun := ""                 # 靶场试枪的主武器（空 = 出发配装；免费试打不需要拥有，离场清）
# 靶场临时配件（2026-12-25 用户「可以临时装瞄具、握把这类配件」）：覆盖层——所有
# 配件查询（_eff_*）先看它、没有才读真实装配。键 = scope/grip/rear_grip（配件 id）、
# sup/riser（bool）、mods（该枪专属件已装 id 数组）、ammo（弹种 id）；只属于当前试枪
# （换枪清空），不写 stash——持有/装配/现金一概不动，离场即忘
var _range_fit: Dictionary = {}
var _range_fit_gun := ""             # 临时配件属于哪把试枪
var _tut := -1                       # 首局引导步骤：-1 关 / 0 搜箱 / 1 看指南针 / 2 撤离
var _tut_face_t := 0.0               # 第 2 步：对准撤离点的持续秒数
const TUT_TEXT := [
	"搜一个箱子：走到亮着琥珀色小灯的箱子旁，按住 F 搜索（指南针上「箱子」标记指路）",
	"看指南针：顶部指南针上的绿色标记是撤离点——转身，让它对准正中",
	"去撤离：跟着指南针走进绿色光柱，站满 5 秒读条就带着战利品回家",
]

func _ready() -> void:
	_register_inputs()
	randomize()

	audio = HDAudio.new()
	add_child(audio)

	world = HDWorld.new()
	add_child(world)
	world.build()

	targets = HDTargets.new()
	add_child(targets)
	targets.build(HDData.HALL_CENTER)

	player = HDPlayer.new()
	add_child(player)
	player.setup(world)
	player.enter(world.spawn_pos)
	player.died.connect(_on_player_died)

	tracers = preload("res://scripts/tracer_pool.gd").new()

	guns = HDGuns.new()
	add_child(guns)
	guns.setup(player, world, audio, tracers)
	guns.soldiers = null      # 士兵 build 后注入（避免 build 前引用空转）
	guns.targets = targets
	guns.scope_provider = _scope_for
	guns.reserve_provider = _reserve_for
	# 通用配件键（2026-12-25）：瞄具/前握把/后握把/增高架——enter 同枪复用枪架时
	# 比对，变了就重挂枪模（大厅换镜再出击旧版不换镜体；靶场临时配件同链）
	guns.fit_key_provider = _fit_key
	# M14 专属配件解锁态（2026-10）：查询闭包 + 环境变量（静态工厂视觉件用）；
	# 2026-12-25 起经 _fit_mod_on（靶场试枪临时清单优先，否则 stash 解锁态）
	guns.m14_mods_provider = _fit_mod_on
	# 通用前握把（GRIPS）查询闭包——2026-10-27 接活（此前 provider 悬空）；
	# 第二参 = 有效握把（靶场临时件），空则 stash 内部读真实装配
	guns.grip_muls_provider = func(gid: String): return stash.grip_muls(gid, _eff_grip(gid))
	guns.grip_vy_provider = func(gid: String): return stash.grip_vy_mul(gid, _eff_grip(gid))
	guns.riser_provider = func(gid: String): return _eff_riser(gid)
	# 后握把（2026-10-29 幻影后握把）：per-gun 装配 id 查询（视觉挂件 + ads_mul 同源）
	guns.rear_grip_provider = func(gid: String): return _eff_rear_grip(gid)
	guns.hit_enemy.connect(_on_hit_enemy)
	guns.fired.connect(_on_player_fired)
	# 靶场 2.0：假人血量制命中反馈（hitmark + 倒靶播报）
	targets.dummy_hit.connect(_on_dummy_hit)
	# 第四阶段：耐久（库存耐久 − 本局磨损）/ 消音器（stash 按枪查）/ 卡壳播报
	guns.dur_provider = func(gid: String) -> float:
		return stash.dur_of(gid) - float(_raid_wear.get(gid, 0.0))
	guns.sup_provider = func(gid: String) -> bool: return _eff_sup(gid)
	guns.jammed.connect(func(): hud.feed("卡壳！%s 耐久 %d%% —— 回大厅改枪台维修" % [
		str(Guns.gun_by_id(guns.cur_id).get("name", guns.cur_id)),
		int(stash.dur_of(guns.cur_id) - float(_raid_wear.get(guns.cur_id, 0.0)))],
		Color(1.0, 0.48, 0.27)))
	guns.melee_reach.connect(func(on: bool, in_reach: bool):
		hud.set_melee_reach(on, in_reach))   # 刀刺程：准星点亮 + 刺程小字

	soldiers = HDSoldiers.new()
	add_child(soldiers)
	soldiers.build(world, player, audio)
	soldiers.player_hit.connect(_on_player_hit)
	soldiers.killed.connect(_on_soldier_killed)
	guns.soldiers = soldiers

	loot = HDLoot.new()
	add_child(loot)
	loot.build(world)
	loot.picked.connect(_on_loot_picked)
	loot.searched.connect(_on_loot_searched)   # 合同推进（阶段 A）：玩家搜完容器
	loot.notice.connect(func(text: String, col: Color): hud.feed(text, col))
	loot.prompt.connect(func(text: String, prog: float): hud.set_prompt(text, prog))
	soldiers.set_loot(loot)
	soldiers.dropped.connect(_on_soldier_dropped)
	soldiers.scav_extracted.connect(_on_scav_extracted)

	airdrop = preload("res://scripts/hd_airdrop.gd").new()
	add_child(airdrop)
	airdrop.setup(world, loot, soldiers)

	# 钥匙锁房（阶段 B）：建房 + 开锁生成房内容器；钥匙每局刷在容器点位旁
	locks = preload("res://scripts/hd_locks.gd").new()
	add_child(locks)
	locks.setup(world, loot)
	locks.unlocked.connect(_on_lock_unlocked)
	locks.prompt.connect(func(text: String, prog: float): hud.set_prompt(text, prog))
	airdrop.landed.connect(_on_airdrop_landed)

	hud = HDHud.new()
	add_child(hud)
	hud.setup()
	hud.menu_restart.connect(func(): _restart_current())
	hud.menu_range.connect(func(): _enter_range())
	hud.menu_abort.connect(_back_to_lobby)
	hud.result_restart.connect(func(): _restart_current())
	hud.result_lobby.connect(_back_to_lobby)
	hud.inv_close.connect(_close_inventory)
	hud.inv_use.connect(_on_inv_use)
	hud.inv_drop.connect(_on_inv_drop)
	hud.inv_move.connect(_on_inv_move)
	hud.inv_place_item.connect(_on_inv_place_item)   # Tab 拖放精确锚（网格化新增第五链）
	# 靶场平板（2026-11-01 用户定案：射击台桌面平板 F 开、鼠标拖调数据）
	hud.pad_dist.connect(func(v: float): targets.set_range_dist(v))
	hud.pad_mover.connect(func(v: float): targets.set_mover_dist(v))
	hud.pad_mode.connect(func(i: int): targets.swing_mode = i)
	hud.pad_armor.connect(func(lv: int): targets.set_armor_lv(lv))
	hud.pad_hp.connect(func(v: float): targets.set_dummy_hp(v))
	hud.pad_gun.connect(_range_pick_gun)
	hud.pad_fit.connect(_range_set_fit)
	hud.pad_fit_reset.connect(_range_reset_fit)
	hud.pad_closed.connect(_close_range_pad)
	# 弹种信息（靶场假人甲结算与士兵同源：dmg_mul/pen；靶场临时弹种经 _eff_ammo）
	guns.ammo_provider = func(gid: String) -> Dictionary:
		return Guns.ammo_by_id(_eff_ammo(gid))
	# 枪械皮肤重涂表（2026-11-08 疾光魅影首枪；合体后按原色匹配）
	guns.skin_paint_provider = func(gid: String) -> Dictionary:
		return stash.skin_paint_of(gid)
	# 引擎组装配查询（2026-11-20 MK4「极光魅影」I 检视引擎启动演出）：当前
	# 装配皮肤归属 mk4_speed 系（系列本体或抽奖随机流光变体 base）才挂
	# engine_group——stash 查 skin_fit/skin_var；未装配/他枪 false
	guns.engine_provider = func(gid: String) -> bool:
		var fit := stash.skin_fit_of(gid)
		if fit == "mk4_speed":
			return true
		return stash.skin_var.has(fit) \
				and str(stash.skin_var[fit].get("base", "")) == "mk4_speed"
	# 专属枪托装配查询（2026-11-27 MK4「疾光魅影」专属托改模）：skin 系归属
	# 判定照 engine_provider 同款——mk4_speed 系（系列本体/抽奖流光变体/
	# 钻石典藏变体 base）都换装专属托；未装配/他枪 false（原托零改动）
	guns.stock_skin_provider = func(gid: String) -> bool:
		var fit := stash.skin_fit_of(gid)
		if fit == "mk4_speed":
			return true
		return stash.skin_var.has(fit) \
				and str(stash.skin_var[fit].get("base", "")) == "mk4_speed"
	# 钻石极品变体装配查询（2026-11-20 抽奖低概率稀有档 12%）：当前装配
	# 变体 paint.diamond 才挂 diamond_group 棱面件——stash 查 skin_fit/
	# skin_var；未装配流光变体/系列本体/他枪 false
	guns.diamond_provider = func(gid: String) -> bool:
		return stash.skin_fit_is_diamond(gid)
	# 钻石典藏铭牌文案（2026-11-20 R1 验收「★//唯一编号+成色值」）：装配
	# 钻石变体才给文案（变体序号+耐久成色），非钻石装配回 "" 不挂铭牌
	guns.diamond_plate_provider = func(gid: String) -> String:
		return stash.diamond_plate_of(gid)

	stash = HDStash.new()
	# 专属配件解锁态 → 环境变量的自动同步（2026-12-21 ASH-12 旋风导气）：接在
	# lobby.setup 之前——Godot 信号按连接顺序同步调用，买配件时先刷 HD_M14_MODS，
	# 大厅 _refresh_all 随后建手持枪/预览才读得到新态（连在 207 之后 = 先建枪后
	# 刷变量，买完大厅图不更新）。此前只在进局/进靶场前手动 _sync，大厅里买了
	# 配件要进一次局才生效
	if not stash.changed.is_connected(_sync_m14_mods_env):
		stash.changed.connect(_sync_m14_mods_env)
	# 投掷物（阶段 D）：雷/烟/闪 弹道与起爆；7/8/9 键投掷（_route_key）——
	# 装配在 hud 之后（setup 要传 hud 引用）
	thrower = preload("res://scripts/hd_throw.gd").new()
	add_child(thrower)
	thrower.setup(world, player, soldiers, hud)
	thrower.targets_ref = targets   # 靶场练习雷破片喂假人（practice 时 _detonate 消费）
	_sync_m14_mods_env()   # stash 建好后才有解锁态（之前调会读空 stash 报脚本错）
	lobby = HDLobby.new()
	add_child(lobby)
	lobby.setup(stash)
	lobby.gun_preview_provider = func(gid: String) -> Node3D: return guns.build_preview(gid)
	# 大厅卡片实物图（离屏拍局内同一套枪模/镜体，见 hd_thumbs.gd）
	var thumbs = preload("res://scripts/hd_thumbs.gd").new()
	add_child(thumbs)
	lobby.scope_preview_provider = func(kind: String) -> Node3D: return guns.build_scope_preview(kind)
	lobby.set_thumbs(thumbs)
	lobby.deploy_requested.connect(_start_mission)
	lobby.range_requested.connect(_enter_range)
	# 3D 出发大厅（三角洲式改版）：机库场景走 own_world_3d 独立视口
	# （照 player._build_vm 先例），枪模工厂复用局内 build_preview——
	# 大厅里换枪，画面里的人当场换手持枪（同一套 unibody 枪模）
	lobby_scene = LobbyScene.new()
	add_child(lobby_scene)
	lobby_scene.setup(stash)
	lobby_scene.gun_preview_provider = func(gid: String) -> Node3D: return guns.build_preview(gid)
	lobby.attach_scene(lobby_scene)

	lobby.show_lobby()
	_apply_mode_visuals()

## ---- 输入注册（hd_ 前缀，不与赛车工程 rr_ 冲突） ----
func _register_inputs() -> void:
	var defs := {
		"hd_fire": [],
		"hd_scope": [],
		"hd_slot1": [KEY_1], "hd_slot2": [KEY_2], "hd_melee": [KEY_X],
		"hd_reload": [KEY_R], "hd_interact": [KEY_F],
		"hd_lean_left": [KEY_Q], "hd_lean_right": [KEY_E],
		# 姿态（2026-12-27 用户「增加一个趴下的动作还有跳」）：Space 跳 / Z 按住趴；
		# 翻滚技能（2026-12-27「长按P键使用」→ 2026-12-31 用户「将翻滚键改为V」）：
		# V 长按 ≥0.25s 触发——V 局内空闲（大厅 V=出发页天气/改枪台消音器，
		# 都在 lobby 页签内消费不进局），P 解绑
		"hd_jump": [KEY_SPACE], "hd_prone": [KEY_Z], "hd_roll": [KEY_V],
		# 检视（2026-11-20 MK4「极光魅影」「引擎启动检视」——考证 item5：端游
		# 2026-11-20 用户点名「J 触发」——检视键定 KEY_J（第 1 轮验收曾
		# 按「三角洲默认 I」纠偏，用户实测按 J 无反应后定回 J）；
		# hd_guns 只读动作名不认物理键；大厅 KEY_I 保险开关只在 lobby 页签
		# 消费，局内不冲突
		"hd_inspect": [KEY_J],
	}
	for action in defs:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for keycode in defs[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = keycode
			InputMap.action_add_event(action, ev)
	if not InputMap.has_action("hd_fire"):
		pass
	var fire_ev := InputEventMouseButton.new()
	fire_ev.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("hd_fire", fire_ev)
	var scope_ev := InputEventMouseButton.new()
	scope_ev.button_index = MOUSE_BUTTON_RIGHT
	InputMap.action_add_event("hd_scope", scope_ev)

## ---- 瞄具注入链（对齐 onfoot.scope_provider 约定） ----
## 语义（问题①）：狙击枪自带 6× 原厂镜；其余枪倍率只来自改枪台装配的瞄具，
## 未装镜（""/iron/旧存档脏值）一律回机瞄 1.0×——分划与 FOV 都不得自带缩放
func _scope_for(gun_id: String) -> Dictionary:
	if gun_id == "sniper":
		return {"kind": "sniper", "zoom": 6.0}
	var fit: String = _eff_scope(gun_id)
	# 靶场临时瞄具不需要拥有（试枪用）；真实装配仍须持有才算装上
	var trial: bool = _fit_trial(gun_id) and _range_fit.has("scope")
	if fit != "iron" and fit != "" and (trial or stash.owns_scope(fit)):
		var sc: Dictionary = Guns.scope_by_id(fit)
		if not sc.is_empty():
			return {"kind": str(sc.get("kind", "iron")), "zoom": float(sc.get("zoom", 1.0))}
	return {"kind": "iron", "zoom": 1.0}

## ---- 靶场临时配件覆盖层（2026-12-25 用户「可以临时装瞄具、握把这类配件」）----
## 试枪中且问的正是带临时配件的那把枪 = 试枪态；其余（大厅/实战/别的枪）一律读
## stash 真实装配。覆盖字典只装「被临时改过的项」，没改的项沿用真实值
func _fit_trial(gid: String) -> bool:
	return mode == Mode.RANGE and gid != "" and gid == _range_fit_gun


func _eff_scope(gid: String) -> String:
	if _fit_trial(gid) and _range_fit.has("scope"):
		return str(_range_fit["scope"])
	return str(stash.scope_fit.get(gid, "iron"))


func _eff_grip(gid: String) -> String:
	if _fit_trial(gid) and _range_fit.has("grip"):
		return str(_range_fit["grip"])
	return str(stash.grip_fit.get(gid, "none"))


func _eff_rear_grip(gid: String) -> String:
	if _fit_trial(gid) and _range_fit.has("rear_grip"):
		return str(_range_fit["rear_grip"])
	return stash.rear_grip_id(gid)


func _eff_riser(gid: String) -> bool:
	if _fit_trial(gid) and _range_fit.has("riser"):
		return bool(_range_fit["riser"])
	return stash.riser_on(gid)


func _eff_sup(gid: String) -> bool:
	if _fit_trial(gid) and _range_fit.has("sup"):
		return bool(_range_fit["sup"])
	return stash.suppressed(gid)


func _eff_ammo(gid: String) -> String:
	if _fit_trial(gid) and _range_fit.has("ammo"):
		return str(_range_fit["ammo"])
	# 制式套局：套内枪用套内弹种（不改 stash 弹种档——自己的配装留守不动；
	# mode 门防局后残留 _kit_id 污染靶场试枪弹种）
	if mode == Mode.MISSION and _kit_id != "" and gid == _kit_gun():
		return str(HDData.kit_by_id(_kit_id).get("ammo", "lv1"))
	return stash.ammo_kind_of(gid)


## 专属配件是否装着（hd_guns 数值/弹容/重挂键都经它）：归试枪所有的件以临时
## 清单为准，其余件照 stash 解锁态。专属件 id 全局唯一（Guns.mod_def 注）
func _fit_mod_on(mid: String) -> bool:
	if _fit_trial(_range_fit_gun) and _range_fit.has("mods") \
			and Guns.mods_of_gun(_range_fit_gun).has(mid):
		return (_range_fit["mods"] as Array).has(mid)
	return stash.m14_mods_on(mid)


## 通用配件装配键（hd_guns.enter 同枪复用枪架的比对项；见 fit_key_provider 注）
func _fit_key(gid: String) -> String:
	return "%s|%s|%s|%s" % [_eff_scope(gid), _eff_grip(gid), _eff_rear_grip(gid),
			"1" if _eff_riser(gid) else "0"]

## ---- 极致备弹弹药源（对齐 scope_provider 注入约定）----
## 实战（MISSION）：备弹取 stash 库存（首读缺键 = 一次性送满额礼物），局终回收；
## 靶场（RANGE）：发固定大额练习弹，与库存零往来——打掉的弹不扣库存，
## 剩余的也绝不回写（否则靶场变成无限刷弹机）。mode 在 guns.enter 前已就位
func _reserve_for(gun_id: String) -> int:
	if mode == Mode.RANGE:
		return RANGE_RESERVE
	# 制式套局：套内枪发满额套内备弹（不读库存——首读礼物/扣账全不发生）；
	# mode 门防套内配置泄漏进靶场（局后 _kit_id 不清，靶场读它就是旧弹种假象）
	if mode == Mode.MISSION and _kit_id != "" and gun_id == _kit_gun():
		return maxi(0, int(HDData.RESERVE.get(gun_id, 0)))
	return stash.ammo_of(gun_id)

## M14 专属配件解锁态 → 环境变量（静态枪匠工厂 _ar_build 读它挂视觉件；
## stash.changed 时刷新——购买配件后下次建枪即带件）。靶场试枪改过专属件时，
## 该枪的件换成临时清单（试枪件不必拥有；真实解锁的那件临时卸了也不挂）——
## 只动环境变量，不动 stash
func _sync_m14_mods_env() -> void:
	if stash == null:
		return
	var trial_mods: bool = _fit_trial(_range_fit_gun) and _range_fit.has("mods")
	var env := ""
	for mid in stash.m14_mods:
		if trial_mods and Guns.mods_of_gun(_range_fit_gun).has(str(mid)):
			continue
		env += str(mid) + ","
	if trial_mods:
		for mid in _range_fit["mods"]:
			env += str(mid) + ","
	OS.set_environment("HD_M14_MODS", env)

## 撤离回收：把两把枪剩余备弹写回库存并存档（「买多少就用多少」）。
## 阵亡/放弃不走这里——所带备弹随装备一起丢（stash.lose_carried 清零）
func _reclaim_ammo() -> void:
	var snap := guns.slot_snapshots()
	for slot in snap.keys():
		var s: Dictionary = snap[slot]
		stash.set_ammo(str(s["id"]), int(s["reserve"]))

## ---- 模式流转 ----
func _start_mission(loadout: Dictionary) -> void:
	mode = Mode.MISSION
	_range_gun = ""   # 靶场试枪记忆不跨模式
	_range_clear_fit()   # 临时配件同理：实战只认真实装配
	hud.set_ttk("")   # TTK 只属于靶场（左上角标签离场清空）
	# 天气变体（阶段 C）：先设全局（AI 视距/枪声半径/战利品运气都读它）再重置世界
	HDData.variant = str(loadout.get("variant", "clear"))
	world.apply_variant(HDData.variant)
	# 地图切换（2026-10 第二张图「航天基地」）：选图与当前不同才原地重建 +
	# 各模块复位（锁房门控 / 容器重生成 / 兵力重灌——同一 world 实例引用不变）
	var want_map := str(loadout.get("map", world.map_id))
	if want_map != world.map_id:
		world.set_map(want_map)
		locks.apply_map(want_map)
		loot.rebuild_map()
		soldiers.rebuild()
	_kills = 0
	_raid_t = 0.0
	_extract_t = 0.0
	paused = false
	_raid_live = true
	# 制式套（2026-12-31 三角洲制式装备券规则）：出发花一张券 = 本局免钱借装
	# ——套内枪满备弹上场、自有配装/现金/库存零动；券没了自动回落自备（出发页
	# 已按券量净化，这里是重开等旁路的兜底）。覆盖 primary 后快照才是真实携行
	_kit_id = ""
	var kit_req := str(loadout.get("kit", ""))
	if kit_req != "" and not HDData.kit_by_id(kit_req).is_empty() \
			and stash.consume_voucher(kit_req):
		_kit_id = kit_req
		loadout["primary"] = str(HDData.kit_by_id(_kit_id)["gun"])
		loadout["secondary"] = ""
		loadout["insured"] = false   # 套内局不带自有装备，保险无从谈起
	_raid_loadout = loadout.duplicate()
	_last_deploy = loadout.duplicate()
	_raid_wear = {}
	# 保险（出发页勾选）：按所带装备价值 30% 预付；现金不够就不保
	_raid_insured = false
	if bool(loadout.get("insured", false)):
		var ip: int = stash.insurance_price(loadout)
		if ip > 0 and stash.cash >= ip:
			stash.cash -= ip
			stash.save()
			stash.changed.emit()
			_raid_insured = true
	soldiers.reset_all()
	loot.reset_all()
	loot.secure_cap = stash.secure_slots
	# 装备档网格形状进局（终审 R2：买 bp5 6×6 局内容量必须生效——缺此调用
	# loot 恒默认 4×3/4×2，与 HUD show_inventory 画的 stash 形状失配）
	loot.set_loadout(stash.backpack_dims(), stash.rig_dims())
	hud.set_inv_dims(stash.backpack_dims(), stash.rig_dims())
	hud.hide_inventory()
	targets.reset_all()
	thrower.reset_all()   # 投掷物清场（阶段 D；库存件数在 stash 不动）
	# 锁房复位（门关灯红）+ 钥匙按局种子刷在随机容器点位旁（60%/把，地面拾取）
	# ——锁房是大坝地图专属：space 局不建不刷不注入（钥匙卡购买照常，库存保留）
	locks.reset_all()
	if world.map_id == "dam":
		for drop in locks.roll_key_drops(randi(), world.container_spots):
			loot._spawn_ground(drop["item"], drop["pos"])
		_inject_keycards()
	_inject_consumables()   # 医疗物资两图通用（钥匙卡仅 dam 锁房才有意义）
	if _kit_id != "":
		_inject_kit_meds()   # 制式套医疗：套内配发（uid kit_ 前缀，与自购同链使用）
	# 起始甲（③区购买档）满耐久上场；没买 = 无甲（level 0）。必须每局都设：
	# 旧版只在买了时才设，局内穿上的五/六级甲会免费带进之后每一局
	# 制式套局：穿套内甲（不走 armor_buy_lv，自己的甲档留守不动）
	player.wear_armor(int(HDData.kit_by_id(_kit_id).get("armor", 0))
			if _kit_id != "" else stash.armor_buy_lv)
	# 随机出生（每图 5 处图缘，改进方案第 6 节）
	var sp_list: Array = world.spawn_points()
	var sp: Vector3 = sp_list[randi() % sp_list.size()]
	world.spawn_pos = Vector3(sp.x, world.ground_height(sp.x, sp.z), sp.z)
	player.enter(world.spawn_pos)
	_setup_extracts()
	# 首局引导（从没完成过才出现）
	_tut = -1 if stash.tutorial_done else 0
	_tut_face_t = 0.0
	_sync_tut()
	# AI 搜刮者小队：从玩家以外的出生点进图；空投复位
	soldiers.spawn_scavs(world.spawn_pos)
	airdrop.reset()
	_airdrop_fired = false
	_using = {}
	_regen_left = 0.0
	_warned = {}
	_last_ppos = player.pos
	_step_acc = 0.0
	# 面朝地图中心（出生在西南角，前向 = (sin yaw, 0, cos yaw) → yaw = atan2(dx, dz)）
	var to_c := Vector3(-world.spawn_pos.x, 0.0, -world.spawn_pos.z)
	if to_c.length() > 0.01:
		player.yaw = atan2(to_c.x, to_c.z)
		player.pitch = 0.0
	_sync_m14_mods_env()   # 枪模重建前刷配件视觉态（进局/进靶场两路都过这）
	guns.enter(loadout)
	lobby.hide_lobby()
	hud.hide_result()
	hud.set_menu_mode("mission")   # 暂停菜单/弹药 HUD 按模式分化：实战=行动暂停+真实备弹数
	hud.set_raid_visible(true)
	hud.set_score_visible(false)   # 计分条只属于靶场
	hud.set_danger(false)
	hud.set_extract(0.0, 1.0)
	hud.set_backpack(loot.bag_used(), loot.bag_cap(), loot.secure.size(), loot.secure_cap,
			loot.rig_used(), loot.rig_cap())
	# 开局简报卡组（2026-10-24 用户定案「开局内容分小卡片、去口水话」）：
	# 撤离/天气/合同/风险 各一张短句卡，右上角 12s——替代旧三连长 toast
	hud.show_briefing(_briefing_cards())
	_apply_mode_visuals()
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


## 开局简报卡数据（纯函数：测试/探针复用）——短句化，一行一件事
func _briefing_cards() -> Array:
	var col_ok := Color(0.49, 0.89, 0.66)
	var names := {}
	for d in world.extract_defs():
		names[str(d["id"])] = str(d["name"])
	var ext_lines := [
		"地图 · %s" % world.map_name(),
		"主撤离 · 常开",
		"%s · 12:00 后" % names.get("dam", "大坝"),
		"%s · 常开" % names.get("tunnel", "隧道"),
	]
	if bool(_extracts["paid"]["enabled"]):
		ext_lines.append("付费 · ₵%d" % HDData.PAID_PRICE)
	if bool(_extracts["lever"]["enabled"]):
		ext_lines.append("拉闸 · %s" % ("变电站电闸" if world.map_id == "dam" else "试车场中控室"))
	var cards: Array = [
		{"title": "撤离 · 25 分钟内", "color": col_ok, "lines": ext_lines},
	]
	var v_tips := {"night": "敌视距 30→18m · 战利品上浮",
		"rain": "枪声警觉 60→36m · 战利品上浮",
		"fog": "全员视距 30→20m · 战利品上浮"}
	if v_tips.has(HDData.variant):
		cards.append({"title": "天气 · %s" % HDData.variant_name(),
			"color": Color(0.6, 0.8, 1.0), "lines": [v_tips[HDData.variant]]})
	var ct_lines := []
	for ct in stash.daily_contracts():
		var defc := stash.contract_def(str(ct["id"]))
		if defc.is_empty():
			continue
		ct_lines.append("%s %d/%d · ₵%s" % [str(defc["title"]),
				int(ct.get("prog", 0)), int(defc["n"]), HDHud._fmt(int(defc["reward"]))])
	if not ct_lines.is_empty():
		cards.append({"title": "今日合同 · 撤离结算", "color": Color(0.95, 0.85, 0.4),
			"lines": ct_lines})
	# 制式套卡（2026-12-31）：套内局亮出套内配置——撤离发制式券的玩法提示一并带出
	if _kit_id != "":
		var kit: Dictionary = HDData.kit_by_id(_kit_id)
		cards.append({"title": "制式套 · %s" % str(kit.get("name", _kit_id)),
			"color": Color(0.6, 0.9, 1.0), "lines": [str(kit.get("desc", ""))]})
	cards.append({"title": "风险", "color": Color(1.0, 0.7, 0.36),
		"lines": ["阵亡丢随身装备与背包", "贵重小件入安全箱（Tab）"]})
	return cards


## 已购钥匙卡注入背包（2026-10-24 用户定案「钥匙卡需要购买」）：库存清零、
## 带入即风险（阵亡随包丢——与局内拾取的钥匙同通道消耗/变卖）
func _inject_keycards() -> void:
	var kc_i := 0
	for ld in HDData.LOCKS:
		var lid := str(ld["id"])
		for k0 in stash.keycards_of(lid):
			kc_i += 1
			_inject_carry({"uid": "kc_%s_%d" % [lid, Time.get_ticks_msec() + kc_i],
					"name": str(ld["key"]), "icon": "钥匙", "rarity": 3,
					"value": HDData.KEY_VALUE, "key": lid})
	stash.keycards = {}
	stash.save()


## 已购医疗物资注入背包（2026-12-20 用户「交易行买血包/止痛」）：库存清零、
## 带入即风险（阵亡随包丢——与局内拾取的医疗品同通道消耗）
func _inject_consumables() -> void:
	var cs_i := 0
	for kind in HDData.USE_KEYS:
		for k0 in stash.consumables_of(kind):
			cs_i += 1
			var c: Dictionary = HDData.make_consumable(kind)
			c["uid"] = "%s_cs%d" % [str(c["uid"]), cs_i]
			_inject_carry(c)
	if not stash.consumables.is_empty():
		stash.consumables = {}
		stash.save()


## 开局注入单件（终审 R2：裸 append 无 w/h/x/y——N 件全叠 (0,0) 互占，
## grid 容量虚估可超载、HUD 网格叠画）。契约链：背包 first-fit → 胸挂 →
## 兜底落地（包/挂全满时落地不丢，落地件走近仍可捡）
func _inject_carry(it: Dictionary) -> void:
	if loot.try_add_bag(it):
		return
	if loot.try_add_rig(it):
		return
	loot._spawn_ground(it, player.pos)


## ---- 制式套（2026-12-31 三角洲制式装备券）----

## 本局套内枪 id（自备局 ""）
func _kit_gun() -> String:
	return str(HDData.kit_by_id(_kit_id).get("gun", ""))


## 套内医疗注入（背包 first-fit → 胸挂 → 落地兜底）：套内配发与自购同链使用，
## 阵亡随包丢（本来就不是你的——零自有风险语义自洽）
func _inject_kit_meds() -> void:
	var ms: Dictionary = HDData.kit_by_id(_kit_id).get("meds", {})
	var ki := 0
	for kind in ms.keys():
		for n in int(ms[kind]):
			ki += 1
			var c: Dictionary = HDData.make_consumable(str(kind))
			c["uid"] = "kit_%s_%d" % [str(kind), ki]
			_inject_carry(c)

func _enter_range() -> void:
	# 从实战转靶场（暂停菜单「2 重开靶场」）= 放弃行动，视同阵亡（装备与背包丢失）；
	# 靶场练习弹另发、与库存无关
	_abandon_if_live()
	hud.hide_inventory()
	mode = Mode.RANGE
	# 靶场恒晴朗（阶段 C）：变体是实战专属，AI/战利品参数回缺省
	HDData.variant = "clear"
	world.apply_variant("clear")
	paused = false
	soldiers.reset_all()
	loot.reset_all()
	targets.reset_all()
	thrower.reset_all()
	player.wear_armor(0)
	# 靶场里别残留上一局的局时/指南针/物资栏/引导卡（旧版进靶场原样挂着）
	_tut = -1
	hud.set_tutorial(-1, 0, "")
	hud.set_raid_timer(-1.0)
	hud.set_compass(0.0, [])
	hud.set_uses({})
	hud.set_armor(0.0, 0)
	airdrop.reset()
	var lane := HDData.HALL_CENTER + Vector3(0.0, 0.0, 11.0)   # 中间射位（馆内射击线，-Z 朝靶道）
	# 出生 y 贴地下馆地坪（-6.94）：带地下域 hint 采样（默认 hint 会返回地表 0）
	lane.y = world.ground_height(lane.x, lane.z, -10.0)
	player.enter(lane)
	player.yaw = PI          # 面朝 -Z 靶道
	player.pitch = 0.0
	_sync_m14_mods_env()   # 靶场枪模重建前同步（见 _start_mission 同注）
	guns.enter(_range_loadout())   # 试枪中重开靶场沿用试的那把（见 _range_pick_gun）
	lobby.hide_lobby()
	hud.hide_result()
	hud.set_menu_mode("range")    # 暂停菜单/弹药 HUD 按模式分化：靶场=靶场暂停+备弹 ∞
	if hud.pad_open:
		hud.set_pad_gun(guns.cur_id)   # 平板开着重进靶场（探针/异常路径）：选枪页亮点跟上
		hud.set_pad_fit(_pad_fit_rows(_range_fit_target()), _pad_fit_title(),
				not _range_fit.is_empty())   # 临时配件页同步
	hud.set_raid_visible(true)
	hud.set_score_visible(true)
	hud.set_score(targets.score, targets.best)
	hud.set_danger(false)
	hud.set_extract(0.0, 1.0)
	# 进场即点破语义：靶场是练习、弹药免费，与实战消耗分清（用户反馈「分不清」）
	hud.toast("靶场练习 · 弹药免费不耗库存", Color(0.49, 0.89, 0.66))
	_apply_mode_visuals()
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _back_to_lobby() -> void:
	# 放弃回大厅 = 视同阵亡（局内未结算时）；结算页回大厅已结算过，不再处理；
	# 靶场离场绝不回收——练习弹是虚拟弹药，回写库存=靶场无限刷弹漏洞
	_abandon_if_live()
	hud.hide_inventory()
	thrower.reset_all()   # 闪光白屏/烟雾不带回大厅
	mode = Mode.LOBBY
	hud.set_ttk("")   # TTK 只属于靶场（左上角标签离场清空）
	# 回大厅恢复晴朗（阶段 C）：大厅期间世界背景与 AI 参数都回缺省态
	HDData.variant = "clear"
	world.apply_variant("clear")
	paused = false
	hud.set_raid_visible(false)
	hud.hide_result()
	hud.set_menu_mode("mission")   # 复位默认（实战文案）：菜单只在对局内出现
	hud.hide_menu()
	hud.set_danger(false)
	hud.set_extract(0.0, 1.0)
	_range_gun = ""   # 试枪记忆不带出靶场：大厅仍持出发配装
	_range_clear_fit()   # 临时配件同理（大厅持枪/改枪台预览都读真实装配）
	lobby.show_lobby()
	_apply_mode_visuals()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func _restart_current() -> void:
	# 局内重开 = 放弃当局，视同阵亡（之后按修复后的出发配置重开）；
	# 靶场重开不回收——练习弹与库存无关，直接重发一轮满额
	_abandon_if_live()
	if mode == Mode.RANGE:
		_enter_range()
	else:
		# 沿用上次的地图/天气/保险勾选；枪按（阵亡后已修复的）当前出发配置
		var lo := _last_deploy.duplicate()
		lo["primary"] = stash.loadout.get("primary", "")
		lo["secondary"] = stash.loadout.get("secondary", "")
		_start_mission(lo)

## 靶馆氛围：进 RANGE 时收雾收紧些（室内感由世界侧灯光承担，这里只做节奏差异）
func _apply_mode_visuals() -> void:
	var indoor := mode == Mode.RANGE
	if world.has_method("set_indoor"):
		world.set_indoor(indoor)

## ---- 结算 ----

## 行动失败（阵亡/放弃）：背包丢失、安全箱入库、带进局的装备丢失（侦察手枪
## 除外）、记一次阵亡。返回结算明细供结算页/提示用
func _lose_raid() -> Dictionary:
	_raid_live = false
	thrower.reset_all()
	# 制式套局：套内备弹/磨损不回写（租借制——阵亡本来就只丢套内装备）
	if _kit_id == "":
		_reclaim_ammo()   # 先按实际剩余备弹记账（保险退回的是真剩下的那些发数）
		_apply_wear()
	var bag_v := 0
	var bag := loot.drain()
	bag.append_array(loot.drain_rig())   # 胸挂内容物计入阵亡损失明细（本体阵亡丢弃语义不变）
	for it in bag:
		bag_v += int(float((it as Dictionary).get("value", 0)))
	var kept := loot.drain_secure()
	var kept_v := 0
	for it in kept:
		kept_v += int(float((it as Dictionary).get("value", 0)))
	stash.deposit(kept)
	var gear: Dictionary = stash.lose_carried(_raid_loadout, _raid_insured)
	stash.record_raid(false, _kills, _raid_t)
	hud.hide_inventory()
	return {"gear": gear, "bag_n": bag.size(), "bag_v": bag_v,
		"kept_n": kept.size(), "kept_v": kept_v}

## 局内未结算时的放弃/重开/转靶场：视同阵亡，顶部提示损失
func _abandon_if_live() -> void:
	if mode != Mode.MISSION or not _raid_live:
		return
	var r := _lose_raid()
	hud.toast("放弃行动（视同阵亡）· " + _gear_text(r["gear"]), Color(1.0, 0.35, 0.25))

## 本局磨损写回库存耐久（撤离/阵亡/放弃都结算；丢掉的枪耐久随枪清掉）
func _apply_wear() -> void:
	for gid in _raid_wear.keys():
		stash.wear(str(gid), float(_raid_wear[gid]))
	_raid_wear = {}

## 「M4A1、3.5× 光学镜、备弹 300 发（₵5,400）」
func _gear_text(g: Dictionary) -> String:
	var parts: Array = []
	parts.append_array(g.get("guns", []))
	parts.append_array(g.get("scopes", []))
	if int(g.get("sups", 0)) > 0:
		parts.append("消音器 ×%d" % int(g["sups"]))
	if int(g.get("ammo", 0)) > 0:
		parts.append("备弹 %d 发" % int(g["ammo"]))
	if parts.is_empty():
		return "随身无装备损失"
	return "丢失 %s（₵%s）" % ["、".join(PackedStringArray(parts)),
		HDHud._fmt(int(g.get("value", 0)))]

func _on_player_died() -> void:
	_fail_raid("行动失败")

## 局时耗尽未撤离 = 失踪（MIA），按阵亡结算
func _mia() -> void:
	_fail_raid("行动超时 · 失踪")

func _fail_raid(title: String) -> void:
	if mode != Mode.MISSION or not _raid_live:
		return
	_using = {}
	var r := _lose_raid()
	hud.set_raid_visible(false)
	var lines: Array = [[_gear_text(r["gear"]), HDHud.COL_LOSE]]
	var back: Array = (r["gear"] as Dictionary).get("back", [])
	if not back.is_empty():
		lines.append(["保险退回：%s（₵%s）" % ["、".join(PackedStringArray(back)),
			HDHud._fmt(int(r["gear"].get("back_value", 0)))], HDHud.COL_OK])
	elif _raid_insured:
		lines.append(["已投保 · 这次运气不好，一件也没退回", HDHud.COL_LOSE])
	lines.append(["背包丢失 %d 件（₵%s）" % [int(r["bag_n"]), HDHud._fmt(int(r["bag_v"]))],
		HDHud.COL_LOSE])
	if int(r["kept_n"]) > 0:
		lines.append(["安全箱保住 %d 件（₵%s）· 已入仓库" % [int(r["kept_n"]),
			HDHud._fmt(int(r["kept_v"]))], HDHud.COL_OK])
	hud.show_result(false, {
		"kills": _kills, "value": 0.0, "title": title,
		"time_sec": _raid_t, "rank": "—", "lines": lines,
	})
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func _win_raid(via: String = "main") -> void:
	if mode != Mode.MISSION or not _raid_live:
		return   # 同一帧先阵亡（_fail_raid 已结算）再读满撤离：不能二次结算
	_raid_live = false
	thrower.reset_all()
	if _tut >= 0:
		_tut_finish("新手引导完成 —— 第一次活着撤出来了")
	_using = {}
	hud.hide_inventory()
	var value := float(loot.bag_value())
	var bag := loot.drain()
	bag.append_array(loot.drain_rig())   # 胸挂与背包同权入库（终审 R2：缺此胸挂内容物直接丢失）
	bag.append_array(loot.drain_secure())
	var n := stash.deposit(bag)
	# 制式套局：备弹/磨损不回写库存——套内枪是租的（否则套内高级弹白嫖进自家库存）
	if _kit_id == "":
		_reclaim_ammo()   # 撤离：战利品入库 + 剩余备弹写回库存
		_apply_wear()
	stash.record_raid(true, _kills, _raid_t)
	# 合同结算（阶段 A）：value 类按带出价值判定 + 所有已完成合同发奖金
	var paid_ct: Array = stash.settle_contracts(int(value))
	var ct_total := 0
	for pc in paid_ct:
		ct_total += int(pc.get("reward", 0))
	hud.set_raid_visible(false)
	var lines: Array = []
	if via == "paid":
		lines.append(["付费撤离 · 已付 ₵%s" % HDHud._fmt(HDData.PAID_PRICE), HDHud.COL_ACCENT])
	if not paid_ct.is_empty():
		lines.append(["合同 ×%d · 奖金 ₵%s" % [paid_ct.size(), HDHud._fmt(ct_total)],
				HDHud.COL_ACCENT])
		# 制式券播报（2026-12-31）：合同发券（easy→新兵/med→标准/hard→精锐/首领→特种）
		var vk_names := {}
		for pc in paid_ct:
			vk_names[str(pc.get("voucher_name", ""))] = true
		vk_names.erase("")
		if not vk_names.is_empty():
			lines.append(["制式券 +%d · %s" % [paid_ct.size(), "、".join(vk_names.keys())],
					Color(0.6, 0.9, 1.0)])
	hud.show_result(true, {
		"kills": _kills, "value": value, "deposited": n,
		"time_sec": _raid_t, "rank": _rank_of(value), "lines": lines,
	})
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

## 评级阈值随经济重定价 ÷10（中位局约 ₵7,400）
func _rank_of(v: float) -> String:
	if v >= 30000.0:
		return "S"
	if v >= 10000.0:
		return "A"
	if v >= 3000.0:
		return "B"
	return "C"

func _on_hit_enemy(kind: String, idx: int, point: Vector3, dmg: float, head: bool) -> void:
	# 弹种（2026-11-01 改 1~6 级弹）：伤害倍率 + 穿透等级随枪结算；
	# 枪甲伤 ad 一并接进实弹路径——此前缺省 ad=0 甲永不耗尽，精英 4 甲
	# 身体部位恒 0% 入肉只剩爆头可打的失衡就此修复
	# 近战匕首（2026-11-01）：不吃弹种倍率——pen 99 = 无视护甲等级全程足额
	# 入肉（2026-12-27 用户「刀没有正式伤害」：旧 pen6 对满耐久 6 级甲只有
	# 75% 入肉，与简介「无视护甲等级」文实不符；照双头弹 pen≥90 哨兵先例），
	# 甲伤 = 伤害值（每刀另削 60 甲耐久，反甲近战定位）
	if guns.cur_id == "knife":
		var rk: Dictionary = soldiers.apply_hit(idx, dmg, head, dmg, 99)
		hud.hitmark(head, bool(rk.get("killed", false)), bool(rk.get("armor", false)))
		audio.play_hit()
		return
	var ammo: Dictionary = Guns.ammo_by_id(_eff_ammo(guns.cur_id))   # 靶场临时弹种经 _eff_ammo
	# 这一发枪声的传播半径随弹带上：受击的兵听得见 = 受击即还击，听不见（远处/
	# 消音器）= 只知来弹方向（2026-12-26 用户反馈「远处的人受击后能发现我」）
	var hear_r: float = _shot_hear_r()
	# 双头弹（pen≥90）：无视护甲全额直伤——甲不磨损不折减
	if int(ammo.get("pen", 2)) >= 90:
		var rb: Dictionary = soldiers.apply_hit(idx, dmg * float(ammo.get("dmg_mul", 1.0)),
				head, 0.0, 99, hear_r)
		hud.hitmark(head, bool(rb.get("killed", false)), false)
		audio.play_hit()
		return
	# 多弹丸（霰弹）：枪甲伤按弹丸数均摊——旧版每颗弹丸都吃满 28 甲伤，一枪 6 颗
	# = 168 甲伤，五/六级甲一发清空
	var gd: Dictionary = Guns.gun_by_id(guns.cur_id)
	var pel := maxi(1, int(ammo.get("pellets", gd.get("pellets", 1))))
	var res: Dictionary = soldiers.apply_hit(idx, dmg * float(ammo.get("dmg_mul", 1.0)),
			head, float(gd.get("ad", 0.0)) / float(pel),
			int(ammo.get("pen", 2)), hear_r)
	hud.hitmark(head, bool(res.get("killed", false)), bool(res.get("armor", false)))
	audio.play_hit()

## 靶场假人命中反馈（2026-10-31 血量制）：每次命中 hitmark；
## 血量打空倒靶时播报距离与得分
## 靶场控制平板开/收（2026-11-01）：开=暂停+显鼠标；收=回对局+捕获鼠标
func _open_range_pad() -> void:
	paused = true
	hud.set_prompt("", 0.0)
	hud.open_range_pad(targets.range_dist, targets.mover_dist, targets.swing_mode,
			targets.armor_lv, targets.dummy_hp_max)
	hud.set_pad_gun_groups(_pad_gun_groups(), guns.cur_id)   # 「自由选枪」页按当前持有态刷新
	hud.set_pad_fit(_pad_fit_rows(_range_fit_target()), _pad_fit_title(),
				not _range_fit.is_empty())   # 临时配件页按有效装配刷新
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _close_range_pad() -> void:
	if mode == Mode.RANGE:
		paused = false
	hud.close_range_pad()
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


## ---- 靶场自由选枪（2026-12-25 用户「在靶场能自由选枪，不用买了之后再装备才能在靶场
## 试枪」）：全枪册任意点选即换到手上，不需要先购买、装备；只改靶场里的枪——
## 出发配装、持有、库存一概不动，备弹走 RANGE_RESERVE 练习弹，离场即忘 ----

## 靶场建枪用的配装：试枪中主武器换成试的那把，副武器照出发配装
func _range_loadout() -> Dictionary:
	var lo: Dictionary = stash.loadout.duplicate()
	if _range_gun != "":
		lo["primary"] = _range_gun
	return lo


## 平板「自由选枪」页点枪：重建枪模并上手（平板保持打开，可连着试）
func _range_pick_gun(gid: String) -> void:
	if mode != Mode.RANGE or gid == "":
		return
	if gid != guns.cur_id:
		_range_gun = gid
		_range_fit = {}   # 临时配件只属于上一把试枪，换枪即清（新枪按真实装配上）
		_range_fit_gun = ""
		_sync_m14_mods_env()   # 上一把的临时专属件从环境变量撤掉（枪匠视觉件读它）
		guns.enter(_range_loadout())
	hud.set_pad_gun(gid)
	hud.set_pad_fit(_pad_fit_rows(_range_fit_target()), _pad_fit_title(), not _range_fit.is_empty())
	if not stash.guns_owned.has(gid):
		hud.toast("靶场试枪：%s（未拥有 · 免费试打，不改配装）"
				% String(Guns.gun_by_id(gid).get("name", gid)), Color(0.49, 0.89, 0.66))


## 临时配件清空（离场/进实战/换枪）：环境变量同步还原成真实解锁态
func _range_clear_fit() -> void:
	_range_fit = {}
	_range_fit_gun = ""
	_sync_m14_mods_env()


## 临时配件的作用对象 = 靶场主武器（试枪那把；没点过枪就是出发配装的主武器）
func _range_fit_target() -> String:
	if mode != Mode.RANGE:
		return ""
	return str(_range_loadout().get("primary", ""))


## 平板临时配件页标题：当前试枪名
func _pad_fit_title() -> String:
	var gid := _range_fit_target()
	return "" if gid == "" else String(Guns.gun_by_id(gid).get("name", gid))


## 平板「临时配件」点选：该项在临时层里切换（瞄具/握把类 = 选哪件，消音器/增高架/
## 专属件 = 开关），随即重挂枪模——平板保持打开。只写 _range_fit，不碰 stash
func _range_set_fit(key: String, id: String) -> void:
	var gid := _range_fit_target()
	if gid == "":
		return
	_range_fit_gun = gid
	if key == "mods":
		var arr: Array = (_range_fit["mods"] as Array).duplicate() if _range_fit.has("mods") \
				else _range_real_mods(gid)
		if arr.has(id):
			arr.erase(id)
		else:
			arr.append(id)
		_range_fit["mods"] = arr
	elif key == "sup" or key == "riser":
		_range_fit[key] = id == "1"
	else:
		_range_fit[key] = id
	_sync_m14_mods_env()
	guns.enter(_range_loadout())
	hud.set_pad_fit(_pad_fit_rows(gid), _pad_fit_title(), not _range_fit.is_empty())


## 「恢复我的真实装配」：临时层整层撤掉，枪模回真实装配
func _range_reset_fit() -> void:
	var gid := _range_fit_target()
	if gid == "":
		return
	_range_fit = {}
	_range_fit_gun = ""
	_sync_m14_mods_env()
	guns.enter(_range_loadout())
	hud.set_pad_fit(_pad_fit_rows(gid), _pad_fit_title(), not _range_fit.is_empty())


## 该枪真实装着的专属件 id（临时层「专属件」行的起点）
func _range_real_mods(gid: String) -> Array:
	var out: Array = []
	for mid in stash.m14_mods:
		if Guns.mods_of_gun(gid).has(str(mid)):
			out.append(str(mid))
	return out


## 平板临时配件各行（hd_hud.set_pad_fit 消费）：每行 {key, label, items:[{id, name,
## owned, on, desc}]}，自上而下 瞄具/前握把/后握把/专属配件/枪口/镜架/弹种。行按枪的
## 可改装范围出：狙击枪原厂镜不可换不出瞄具/镜架行、后握把只给可装的枪、霰弹枪/
## AS Val 不能装消音器、弹种按 only 门控。owned = 真实持有（未拥有的橙字，提示这是
## 免费试件）；on = 当前有效装配（临时层优先，见 _eff_*）
func _pad_fit_rows(gid: String) -> Array:
	var rows: Array = []
	if gid == "" or gid == "knife":
		return rows
	var scope_fit: String = _eff_scope(gid)
	if gid != "sniper":
		var items: Array = [{"id": "iron", "name": "机瞄",
			"owned": true, "on": scope_fit == "iron" or scope_fit == "",
			"desc": "机械瞄具 · 1.0×"}]
		for sc in Guns.SCOPES:
			items.append({"id": str(sc["id"]), "name": str(sc["name"]),
				"owned": stash.owns_scope(str(sc["id"])), "on": scope_fit == str(sc["id"]),
				"desc": str(sc.get("desc", ""))})
		rows.append({"key": "scope", "label": "瞄具", "items": items})
	var grip_fit: String = _eff_grip(gid)
	var gitems: Array = []
	for gr in Guns.GRIPS:
		gitems.append({"id": str(gr["id"]), "name": str(gr["name"]),
			"owned": gr["id"] == "none" or stash.owns_grip(str(gr["id"])),
			"on": grip_fit == str(gr["id"]), "desc": str(gr.get("desc", ""))})
	rows.append({"key": "grip", "label": "前握把", "items": gitems})
	if HDGuns.rear_grip_ok(gid):
		var rg_fit: String = _eff_rear_grip(gid)
		var ritems: Array = []
		for rg in Guns.REAR_GRIPS:
			ritems.append({"id": str(rg["id"]), "name": str(rg["name"]),
				"owned": rg["id"] == "none" or stash.owns_rear_grip(str(rg["id"])),
				"on": rg_fit == str(rg["id"]), "desc": str(rg.get("desc", ""))})
		rows.append({"key": "rear_grip", "label": "后握把", "items": ritems})
	var mods: Dictionary = Guns.mods_of_gun(gid)
	if not mods.is_empty():
		var mitems: Array = []
		for mid in mods.keys():
			var md: Dictionary = mods[mid]
			mitems.append({"id": str(mid), "name": str(md.get("name", mid)),
				"owned": stash.m14_mods.has(str(mid)), "on": _fit_mod_on(str(mid)),
				"desc": str(md.get("desc", ""))})
		rows.append({"key": "mods", "label": "专属配件", "items": mitems})
	if stash.sup_allowed(gid):
		rows.append({"key": "sup", "label": "枪口", "items": [
			{"id": "0", "name": "裸枪口", "owned": true, "on": not _eff_sup(gid), "desc": "不装消音器"},
			{"id": "1", "name": "消音器", "owned": stash.sup_owned.has(gid), "on": _eff_sup(gid),
				"desc": "枪声只惊动 20 m · 伤害 ×%s" % str(HDData.SUP_DMG_MUL)}]})
	if gid != "sniper":
		rows.append({"key": "riser", "label": "镜架", "items": [
			{"id": "0", "name": "贴轨", "owned": true, "on": not _eff_riser(gid),
				"desc": "瞄具直接装导轨"},
			{"id": "1", "name": "增高架", "owned": stash.owns_riser(), "on": _eff_riser(gid),
				"desc": "红点/全息抬高 · ADS 自动对位"}]})
	var a_fit: String = _eff_ammo(gid)
	var aitems: Array = []
	var inh := Guns.inherent_kind(gid)
	for ad in Guns.AMMO:
		var only := str(ad.get("only", ""))
		if only != "" and only != gid:
			continue
		if inh != "lv1" and str(ad["id"]) != inh:
			continue   # inherent 弹种枪（awm 只有七级蛋）：面板只出专属弹
		var kinds: Array = stash.ammo_kinds_owned.get(gid, [inh])
		aitems.append({"id": str(ad["id"]), "name": str(ad["name"]),
			"owned": str(ad["id"]) == inh or kinds.has(str(ad["id"])),
			"on": a_fit == str(ad["id"]), "desc": str(ad.get("desc", ""))})
	rows.append({"key": "ammo", "label": "弹种", "items": aitems})
	return rows


## 选枪分组（新枪并册自动出现）：冲锋枪/机枪按 hd_guns 册表或名称（老五枪「汤姆逊
## 冲锋枪」不在 SMG_IDS 里），霰弹/狙击按名称，其余归「步枪」；副武器手枪不进列表。
## short 去掉类目后缀给按钮用（类目页签已说明）
func _pad_gun_groups() -> Array:
	var buckets: Dictionary = {"步枪": [], "冲锋枪": [], "机枪": [], "霰弹枪": [], "狙击步枪": []}
	for g in Guns.GUNS:
		var gid := str(g["id"])
		if gid == "pistol":
			continue
		var full := String(g.get("name", gid))
		var cat := "步枪"
		if HDGuns.SMG_IDS.has(gid) or full.contains("冲锋枪"):
			cat = "冲锋枪"
		elif HDGuns.LMG_IDS.has(gid) or full.contains("机枪"):
			cat = "机枪"
		elif full.contains("霰弹"):
			cat = "霰弹枪"
		elif full.contains("狙击"):
			cat = "狙击步枪"
		var short := full
		for suf in ["特种突击步枪", "突击步枪", "战斗步枪", "射手步枪", "冲锋枪",
				"通用机枪", "机枪", "霰弹枪", "狙击步枪"]:
			if short.ends_with(suf):
				short = short.substr(0, short.length() - suf.length()).rstrip(" ")
				break
		if short == "":
			short = full
		(buckets[cat] as Array).append({"id": gid, "name": full, "short": short,
				"price": int(g.get("price", 0)), "owned": stash.guns_owned.has(gid),
				"desc": str(g.get("desc", ""))})
	var out: Array = []
	for k in ["步枪", "冲锋枪", "机枪", "霰弹枪", "狙击步枪"]:
		if not (buckets[k] as Array).is_empty():
			out.append({"name": k, "guns": buckets[k]})
	return out


func _on_dummy_hit(_hp_left: float, killed: bool) -> void:
	hud.hitmark(false, killed, false)
	audio.play_hit()
	if killed:
		hud.feed("假人击倒 · %dm · +%d 分" % [int(targets.range_dist),
				int(round(targets.range_dist))], Color(0.95, 0.85, 0.4))


func _on_soldier_killed(info: Dictionary) -> void:
	_kills += 1
	var dist: float = float(info.get("dist", 0.0))
	var tier := str(info.get("tier", "regular"))
	# 阵亡补给盒（2026-11-01 用户定案）：小兵/首领阵亡原地出盒，内含变卖物
	loot.add_drop_box(Vector3(info.get("pos", player.pos)), tier)
	if tier == "boss":
		hud.feed("击杀首领 %s · %dm · 尸体旁有贵重掉落" % [str(info.get("name", "")), int(dist)],
				Color(1.0, 0.4, 0.3))
	elif tier == "elite":
		hud.feed("击杀精英 · %dm" % int(dist), Color(0.6, 0.78, 1.0))
	elif tier == "scav":
		hud.feed("击杀搜刮者 · %dm · 搜他的尸体" % int(dist), Color(0.62, 0.8, 0.45))
	else:
		hud.feed("击杀 · %dm" % int(dist), Color(1.0, 0.7, 0.36))
	# 合同推进（阶段 A）：击杀类（boss 单列一类）；完成即播报，撤离时发奖金
	if mode == Mode.MISSION and _raid_live:
		_feed_contract_done(stash.contract_add(
				"kill_boss" if tier == "boss" else "kill", "", 1))


## 玩家搜完一个容器（合同推进）：safe/vault 计保险箱类，其余计所在分区容器
func _on_loot_searched(cls: String, zone: String) -> void:
	if mode != Mode.MISSION or not _raid_live or cls == "dropbox":
		return   # 阵亡补给盒不算「搜容器」合同（否则打死人就能刷搜索类合同）
	_feed_contract_done(stash.contract_add(
			"safe" if cls == "safe" or cls == "vault" else "zone", zone, 1))


## 合同刚完成的即时播报（奖金撤离结算时发——先报喜不打断战斗）
func _feed_contract_done(finished: Array) -> void:
	for defc in finished:
		hud.feed("合同完成 · %s · 撤离后结算 ₵%s" % [str(defc["title"]),
				HDHud._fmt(int(defc["reward"]))], Color(0.95, 0.85, 0.4))

## 搜刮者/首领阵亡掉落：摆在尸体旁地上（谁打死的都掉——捡漏也算）
func _on_soldier_dropped(items: Array, at: Vector3) -> void:
	for it in items:
		loot._spawn_ground(it, at)

func _on_scav_extracted(_squad: int, n_items: int) -> void:
	if mode == Mode.MISSION and _raid_live:
		hud.feed("一支搜刮者小队已撤离（带走 %d 件）" % n_items, Color(0.62, 0.8, 0.45))

## 空投落地：提示 + 增援已由 airdrop 模块召唤
func _on_airdrop_landed(at: Vector3) -> void:
	if mode == Mode.MISSION and _raid_live:
		hud.feed("空投已落地 · 守军增援正在赶往落点", Color(0.75, 0.45, 1.0))


## 锁房开锁（阶段 B）：生成房内容器（safe/物资箱——开锁前不存在，不隔墙搜索）
func _on_lock_unlocked(lock_id: String) -> void:
	for def in HDData.LOCKS:
		if str(def["id"]) != lock_id:
			continue
		for c in def["containers"]:
			var pos := Vector3(float(def["cx"]) + float(c[1]), 0.0,
					float(def["cz"]) + float(c[2]))
			loot.add_container(pos, str(c[0]))
		hud.feed("%s 已开锁 —— 里面的箱子可以搜了" % str(def["room"]),
				Color(0.95, 0.85, 0.4))

## 敌弹命中：扣血 + 受击方向弧（来袭方向相对视线：0 正前、+ 右侧）
func _on_player_hit(dmg: float, from: Vector3, pen: int = HDData.ENEMY_GUN_PEN) -> void:
	if player.rolling:
		return   # 翻滚闪避帧兜底（主闸在 soldiers._try_fire：曳光走 miss）
	player.hit(dmg, HDData.ENEMY_GUN_AD, pen)
	var to := from - player.pos
	var fwd := Vector2(sin(player.yaw), cos(player.yaw))
	var right := Vector2(-cos(player.yaw), sin(player.yaw))
	var t2 := Vector2(to.x, to.z)
	hud.hit_from(atan2(t2.dot(right), t2.dot(fwd)))

## 玩家开枪：枪声传播，60 m 内的敌人警觉（改进方案第 3 节；靶场不传播）
func _on_player_fired() -> void:
	if guns.cur_id == "knife":
		# 刀：不磨枪、不响枪声——只惊动贴身 4 m 内（旧版按 60 m 枪声全图拉仇恨）
		if mode == Mode.MISSION and _raid_live:
			soldiers.hear_shot(player.pos + Vector3(0.0, 1.5, 0.0), 4.0)
		return
	if mode == Mode.MISSION and _raid_live:
		_raid_wear[guns.cur_id] = float(_raid_wear.get(guns.cur_id, 0.0)) + HDData.DUR_PER_SHOT
		var hr: float = _shot_hear_r()
		soldiers.hear_shot(player.pos + Vector3(0.0, 1.5, 0.0), hr)
		# 远处听不到枪声的兵：子弹从身边飞过也会警觉（破空声）——威胁点按听没
		# 听见这一发分流（听见 = 射手位置；只听见破空 = 来弹方向估点）
		soldiers.hear_bullet(player.cam.global_position, -player.cam.global_transform.basis.z, hr)

## 当前这一发的枪声传播半径：消音器 60 → 20 m，雨天等变体再乘掩声系数
## （0.6 → 36/12 m）。开火警觉与命中结算共用同一口径——受击的兵听没听见这一发
## 按它判。靶场临时消音器只属于靶场（_fit_trial 守着模式），实战仍是真实装配
func _shot_hear_r() -> float:
	var quiet: bool = _eff_sup(guns.cur_id) \
			or bool(Guns.gun_by_id(guns.cur_id).get("integral_sup", false))   # AS Val 一体消音
	return (HDData.SUP_HEAR_R if quiet else HDSoldiers.SHOT_HEAR_R) * HDData.v_f("hear", 1.0)

## 方位角（度，北 = -Z 为 0、顺时针，东 = +X 为 90）
static func _bearing(dx: float, dz: float) -> float:
	return fposmod(rad_to_deg(atan2(dx, -dz)), 360.0)

## ---- 首局引导（第四阶段，改进方案第 7 节：搜箱 → 看指南针 → 撤离，三步完成；H 跳过）----
func _sync_tut() -> void:
	hud.set_tutorial(_tut, TUT_TEXT.size(), str(TUT_TEXT[_tut]) if _tut >= 0 else "")

func _tut_advance(from: int) -> void:
	if _tut != from:
		return
	_tut += 1
	_tut_face_t = 0.0
	if _tut >= TUT_TEXT.size():
		_tut_finish("新手引导完成 —— 之后每局自己来")
		return
	hud.feed("引导 %d/%d 完成" % [_tut, TUT_TEXT.size()], HDHud.COL_OK)
	_sync_tut()

func _tut_finish(msg: String) -> void:
	_tut = -1
	stash.tutorial_done = true
	stash.save()
	_sync_tut()
	hud.feed(msg, HDHud.COL_OK)

## 第 2 步：面向最近一个已开放撤离点（方位差 < 12° 持续 0.6 s）
func _step_tut(dt: float) -> void:
	if _tut != 1:
		return
	var best := INF
	var want := 0.0
	for def in world.extract_defs():
		var e: Dictionary = _extracts.get(str(def["id"]), {})
		if not bool(e.get("enabled", false)) or not bool(e.get("open", false)):
			continue
		var ep: Vector3 = def["pos"]
		var d := Vector2(ep.x - player.pos.x, ep.z - player.pos.z).length()
		if d < best:
			best = d
			want = _bearing(ep.x - player.pos.x, ep.z - player.pos.z)
	var face := _bearing(sin(player.yaw), cos(player.yaw))
	var diff := absf(fposmod(want - face + 180.0, 360.0) - 180.0)
	_tut_face_t = _tut_face_t + dt if diff < 12.0 else 0.0
	if _tut_face_t >= 0.6:
		_tut_advance(1)

func _on_loot_picked(item: Dictionary) -> void:
	_tut_advance(0)
	hud.set_backpack(loot.bag_used(), loot.bag_cap(), loot.secure.size(), loot.secure_cap,
			loot.rig_used(), loot.rig_cap())
	var col: Color = HDData.RARITY[int(item.get("rarity", 0))]["color"]
	hud.feed("拾取 %s %s +₵%d" % [item.get("icon", ""), item.get("name", ""), int(item.get("value", 0))], col)

## ---- Tab 背包（2026-10 改进方案第 5 节：弃件 / 安全箱）----
## 打开时世界照常运转（敌人照打），玩家原地不动、不能开火——整理背包是有风险的
func _open_inventory() -> void:
	hud.set_prompt("", 0.0)
	hud.show_inventory(loot.backpack, loot.rig, loot.secure, loot.secure_cap,
			stash.backpack_dims(), stash.rig_dims())
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func _close_inventory() -> void:
	hud.hide_inventory()
	if mode == Mode.MISSION and not hud.result_visible and not hud.menu_visible:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

## Tab 面板信号（终审 R2：HUD 发 (zone:String, idx)，旧 bool 签名运行时
## String→bool 转换炸、处理器不被调——X/Z/U 全失效，zone ∈ "bag"/"rig"/"sec"）
func _on_inv_drop(zone: String, idx: int) -> void:
	var fwd := Vector3(sin(player.yaw), 0.0, cos(player.yaw))
	var it: Dictionary = loot.drop_from(zone, idx, player.pos + fwd * 0.7)
	if not it.is_empty():
		hud.toast("丢弃 %s（₵%d）· 走近按住 F 可捡回" % [String(it.get("name", "")),
			int(float(it.get("value", 0)))], Color(0.85, 0.87, 0.82))
	_refresh_bag_hud()

func _on_inv_move(zone: String, idx: int) -> void:
	# Z 移入下一容器：bag→安全箱、rig/sec→背包（与 HUD 切栏钮视野序同映射）
	if not loot.transfer(zone, idx, "sec" if zone == "bag" else "bag"):
		hud.toast("安全箱已满（大厅交易行可扩容）" if zone == "bag" else "背包已满",
			Color(1.0, 0.55, 0.3))
	_refresh_bag_hud()

func _on_inv_place_item(from_zone: String, idx: int, to_zone: String, x: int, y: int) -> void:
	# Tab 拖放摆位（HUD 已 grid_fits_at 预检过才 emit；loot 是唯一权威——
	# 预检过仍拒属罕见竞态，兜底提示与 HUD 同文案）
	if not loot.place_item(from_zone, idx, to_zone, x, y):
		hud.toast("放不下 —— 目标格被占或形状不通", Color(1.0, 0.48, 0.27))
	_refresh_bag_hud()

func _refresh_bag_hud() -> void:
	hud.set_backpack(loot.bag_used(), loot.bag_cap(), loot.secure.size(), loot.secure_cap,
			loot.rig_used(), loot.rig_cap())
	if hud.inv_visible:
		hud.refresh_inventory(loot.backpack, loot.rig, loot.secure, loot.secure_cap,
			stash.backpack_dims(), stash.rig_dims())

## ---- 每帧 ----
func _process(delta: float) -> void:
	# HUD 的 Esc 关菜单不发信号（自处理按键）：这里同步恢复对局
	# （pad_open 门：靶场平板打开时 paused 不可被这里误清——2026-11-01
	# 实机「不能点击只能开枪」根因：面板开了但下帧被解除暂停+鼠标抢回）
	if paused and not hud.menu_visible and not hud.result_visible and not hud.pad_open:
		paused = false
		if mode != Mode.LOBBY:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	var dt: float = minf(delta, 0.05)
	if lobby.lobby_visible:
		player.update(0.0)   # 大厅盖场：世界静止，只摆相机（dt=0 不移动）
		return   # 经济 UI 全在 CanvasLayer
	world.update_rain(player.pos)   # 雨粒子跟玩家（阶段 C；不可见时零开销）
	if hud.result_visible:
		return   # 结算页冻结战场
	if hud.menu_visible or hud.pad_open:
		return   # 暂停菜单 / 靶场平板（paused 本身不挡步进——门在这里）
	if mode == Mode.MISSION and hud.inv_visible:
		_step_world_only(dt)   # 背包打开：世界照常，玩家不动
		return
	if mode == Mode.MISSION:
		_step_mission(dt)
	elif mode == Mode.RANGE:
		_step_range(dt)

func _step_mission(dt: float) -> void:
	_raid_t += dt
	if _tick_raid_clock():
		return
	player.update(dt)
	hud.set_roll_cd(player.roll_cd_left())   # 翻滚冷却小字（准星下）
	if _using.is_empty():
		guns.update(dt)          # 使用物资时收枪：不能开火/换弹
	soldiers.update(dt, true)
	loot.update(dt, player.pos, Input.is_action_pressed("hd_interact"))
	var dp := world.door_prompt(player.pos)
	if dp != "":
		hud.set_prompt(dp, -1.0)   # 互动门提示（近门时优先于搜刮提示）
	locks.update(dt, player.pos, Input.is_action_pressed("hd_interact"))   # 锁房门（阶段 B；后接=门边提示优先）
	thrower.update(dt)   # 投掷物弹道/起爆/特效（阶段 D）
	targets.update(dt)
	airdrop.update(dt)
	_step_lever(dt)
	_step_tut(dt)
	_step_use(dt)
	hud.set_armor(player.armor, player.armor_lv)
	hud.set_uses(loot.use_counts())
	# 危险区横幅（中心与大坝同为高危红区；坝兵横幅走玩家 zone_at 实时裁决）
	var pz: String = world.zone_at(player.pos.x, player.pos.z)
	hud.set_danger(pz == "center" or pz == "dam")
	# 弹药/血量/背包同步
	hud.set_ammo(guns.ammo, guns.reserve)
	hud.set_caliber(Guns.caliber_of(guns.cur_id))   # 口径铭牌（AR57 验收特征12）
	hud.set_health(player.health, 100.0)
	hud.set_backpack(loot.bag_used(), loot.bag_cap(), loot.secure.size(), loot.secure_cap,
			loot.rig_used(), loot.rig_cap())
	# 开镜分划
	var sc: Dictionary = _scope_for(guns.cur_id)
	hud.set_scope(str(sc.get("kind", "iron")), float(sc.get("zoom", 1.0)), player.ads > 0.5)
	hud.set_compass(_bearing(sin(player.yaw), cos(player.yaw)), _compass_marks())
	_step_footsteps()
	# 撤离读条：只在本局启用且已开放的撤离点（主 / 大坝 12:00 后 / 付费 / 拉闸后）
	# 取最近点，圈内累计/离圈回退；付费撤离现金不足不读条
	var d := HDData.EXTRACT_R + 1.0
	var best_id := ""
	for def in world.extract_defs():
		var eid := str(def["id"])
		var e: Dictionary = _extracts.get(eid, {})
		if not bool(e.get("enabled", false)) or not bool(e.get("open", false)):
			continue
		var dd := player.pos.distance_to(def["pos"])
		if dd < d:
			d = dd
			best_id = eid
	if d <= HDData.EXTRACT_R and best_id == "paid" and stash.cash < HDData.PAID_PRICE:
		hud.set_prompt("付费撤离需 ₵%s —— 现金不足" % HDHud._fmt(HDData.PAID_PRICE), -1.0)
		_extract_t = maxf(0.0, _extract_t - dt * 2.0)
	elif d <= HDData.EXTRACT_R and _raid_live and not player.dead:
		_extract_t += dt
		if _extract_t >= HDData.EXTRACT_HOLD:
			_extract_t = 0.0
			if best_id == "paid":
				stash.cash -= HDData.PAID_PRICE
				stash.save()
				stash.changed.emit()
			_win_raid(best_id)
			return
	else:
		_extract_t = maxf(0.0, _extract_t - dt * 2.0)
	hud.set_extract(_extract_t, HDData.EXTRACT_HOLD)

## 背包打开时：敌人与靶子照常推进、局时照走；玩家/枪/搜刮/撤离读条暂停
func _step_world_only(dt: float) -> void:
	_raid_t += dt
	if _tick_raid_clock():
		return
	player.update(0.0)
	soldiers.update(dt, true)
	targets.update(dt)
	airdrop.update(dt)
	thrower.update(dt)   # 背包开着也照常飞/炸/散烟（旧版冻在半空）
	_step_use(dt)
	hud.set_health(player.health, 100.0)
	_extract_t = maxf(0.0, _extract_t - dt * 2.0)
	hud.set_extract(_extract_t, HDData.EXTRACT_HOLD)

## 玩家脚步（2D 轻声）：每走一步响一声，疾跑更响更密、蹲走几乎无声；
## 脚下不是沙漠地面（地下靶馆地坪）换混凝土脚步
func _step_footsteps() -> void:
	var mv := Vector2(player.pos.x - _last_ppos.x, player.pos.z - _last_ppos.z).length()
	_last_ppos = player.pos
	if mv >= 1.0:   # 传送（进场/探针摆位）不算步子
		return
	_step_acc += mv
	var stride := 2.0 if player.sprinting else 1.5
	if _step_acc >= stride:
		_step_acc = 0.0
		# 航天基地全图铺装 → 混凝土；大坝野外沙地，脚下不是地表平面（靶场地坪）才算硬地
		var hard: bool = world.map_id == "space" \
				or absf(world.ground_height(player.pos.x, player.pos.z, player.pos.y + 0.5)) > 0.02
		audio.play_step(0.12 if player.crouching else (0.6 if player.sprinting else 0.32),
				"concrete" if hard else "sand")

func _step_range(dt: float) -> void:
	player.update(dt)
	hud.set_roll_cd(player.roll_cd_left())   # 翻滚冷却小字（准星下）
	_step_footsteps()
	guns.update(dt)
	targets.update(dt)
	thrower.update(dt)   # 练习投掷：弹道/起爆/特效（2027-01-01 靶场可用道具）
	_step_use(dt)        # 练习用物资读条（不扣包不扣库存；提示信道经 _using 门接管）
	hud.set_ammo(guns.ammo, guns.reserve)
	hud.set_caliber(Guns.caliber_of(guns.cur_id))   # 口径铭牌（AR57 验收特征12）
	hud.set_health(player.health, 100.0)
	hud.set_score(targets.score, targets.best, "靶距 %dm · 移动 %dm %s · 台上平板可调"
			% [int(targets.range_dist), int(targets.mover_dist),
				HDTargets.SWING_MODE_NAMES[targets.swing_mode]])
	# 平板近距提示（闲置时的提示写者；练习用物资读条期间信道让给 _step_use）
	if _using.is_empty():
		if targets.pad_near(player.pos):
			hud.set_prompt("按 F 打开靶场平板（选枪 · 临时配件 · 调靶）", -1.0)
		else:
			hud.set_prompt("", 0.0)
	# 左上角 TTK（2026-11-01 用户需求）：当前枪+弹种+假人甲/血实时推演
	hud.set_ttk(_range_ttk_text())
	var sc: Dictionary = _scope_for(guns.cur_id)
	hud.set_scope(str(sc.get("kind", "iron")), float(sc.get("zoom", 1.0)), player.ads > 0.5)


## 靶场 TTK 推演：与假人 on_hit 同公式模拟击杀发数，×稳定射速
## （cd_profile 取末档稳态、含扳机蓄力），文本带假人甲/血上下文
func _range_ttk_text() -> String:
	if guns.cur_id == "":
		return ""
	var g: Dictionary = Guns.gun_by_id(guns.cur_id)
	var melee := bool(g.get("melee", false))
	var ammo: Dictionary = {} if melee else Guns.ammo_by_id(_eff_ammo(guns.cur_id))
	# 与实战同口径（2026-11 合理性检查）：弹丸数取弹种覆盖或枪自带（霰弹 6 颗——
	# 旧版只看弹种，霰弹按 1 颗算出 9 发 6.4 s，实际 2 发）、消音器 ×0.92、
	# 匕首按六级穿透且甲伤 = 伤害
	var pel := float(ammo.get("pellets", g.get("pellets", 1)))
	var dmg: float = float(g.get("dmg", 20.0)) * float(ammo.get("dmg_mul", 1.0)) * pel
	if not melee and _eff_sup(guns.cur_id):
		dmg *= HDData.SUP_DMG_MUL
	var ad: float = dmg if melee else float(g.get("ad", 0.0))
	var pen: int = 99 if melee else int(ammo.get("pen", 2))   # 刀无视护甲等级
	var cd: float = float(g.get("cd", 0.1))
	var prof: Array = g.get("cd_profile", [])
	if not prof.is_empty():
		cd = float(prof.back())
	# ASH-12 旋风导气（2026-12-20 用户定案）：装了配件射速按 cd_to 推演（0.05s =
	# 1200 发每分，伤害不变）；只做 cyclone 判定，不顺带动 SR25 套件（不在本次范围）
	if guns.cur_id == "ash12" and _fit_mod_on("cyclone"):
		cd = float(Guns.ASH12_MODS["cyclone"]["cd_to"])
	var sim: Dictionary = targets.ttk_sim(dmg, ad, pen, cd, float(g.get("trigger_delay", 0.0)))
	var ttk := float(sim["ttk"])
	if not prof.is_empty():
		# 射速档案（AN-94 前三发 1800）：按发逐档累加间隔，别全按稳态算
		ttk = float(g.get("trigger_delay", 0.0))
		for k in maxi(0, int(sim["shots"]) - 1):
			ttk += float(prof[mini(k, prof.size() - 1)])
	return "TTK %.2fs · %d 发 · 假人 %d血/%d甲 · %s" % [
			ttk, int(sim["shots"]), int(targets.dummy_hp_max),
			targets.armor_lv, String(g.get("name", guns.cur_id))]

## ---- 第三阶段：局时 / 撤离点 / 电闸 / 物资 ----

## 局时：剩余时间上 HUD；剩 5 分钟、1 分钟各提醒一次；耗尽 = 失踪。返回 true = 本帧已结算
func _tick_raid_clock() -> bool:
	var left := HDData.RAID_TIME - _raid_t
	hud.set_raid_timer(left)
	for w in [300, 60]:
		if left <= float(w) and not _warned.has(w):
			_warned[w] = true
			hud.toast("撤离窗口还剩 %d 分钟 —— 超时未撤出 = 失踪" % (w / 60), Color(1.0, 0.35, 0.25))
	if left <= 0.0:
		_mia()
		return true
	# 第 10 分钟空投：随机落点冒红烟，约 18 s 后伞降落地（落点表按图分支）
	if not _airdrop_fired and _raid_t >= HDData.AIRDROP_T:
		_airdrop_fired = true
		var ad_pts: Array = world.airdrop_points()
		var ap: Vector3 = ad_pts[randi() % ad_pts.size()]
		airdrop.trigger(ap)
		var dir_names := ["北", "东北", "东", "东南", "南", "西南", "西", "西北"]
		var bdeg := _bearing(ap.x - player.pos.x, ap.z - player.pos.z)
		hud.toast("空投已投放 · %s方向 %dm · 红色烟雾标记落点（紫色及以上 + 物资）" % [
			dir_names[int(round(bdeg / 45.0)) % 8],
			int(Vector2(ap.x - player.pos.x, ap.z - player.pos.z).length())], Color(0.75, 0.45, 1.0))
	# 定时撤离槽（dam 槽位）12 分钟后开放——名称按图（大坝撤离/观景坪）
	var dam: Dictionary = _extracts.get("dam", {})
	if bool(dam.get("enabled", false)) and not bool(dam.get("open", false)) \
			and _raid_t >= HDData.DAM_OPEN_T:
		dam["open"] = true
		_sync_extract_vis()
		hud.toast("%s撤离点已开放" % _ext_short("dam"), Color(0.49, 0.89, 0.66))
	return false

## 撤离槽显示名（extract_defs 按图）：罗盘/简报/播报共用
func _ext_name(eid: String) -> String:
	for d in world.extract_defs():
		if str(d["id"]) == eid:
			return str(d["name"])
	return eid

## 短名（去掉「撤离」后缀，对齐旧文案「大坝 3:00 后开放」的字面）
func _ext_short(eid: String) -> String:
	return _ext_name(eid).replace("撤离", "")

## 每局撤离点：主撤离常开；大坝定时；付费 / 拉闸各按概率启用（每局组合不同）
func _setup_extracts() -> void:
	_extracts = {
		"main": {"enabled": true, "open": true},
		"dam": {"enabled": true, "open": false},
		"paid": {"enabled": randf() < float(HDData.EXTRACT_ODDS["paid"]), "open": true},
		"lever": {"enabled": randf() < float(HDData.EXTRACT_ODDS["lever"]), "open": false},
		"tunnel": {"enabled": true, "open": true},   # 军营北隧道（阶段 B，常开）
	}
	_lever_t = 0.0
	world.set_lever_pulled(false)
	_sync_extract_vis()

func _sync_extract_vis() -> void:
	for eid in _extracts:
		var e: Dictionary = _extracts[eid]
		var st := "off"
		if bool(e["enabled"]):
			st = "open" if bool(e["open"]) else "closed"
		world.set_extract_state(str(eid), st)

## 电闸：启用拉闸撤离的局，到电闸处按住 F 2 s 拉下 → 对应撤离点开放，
## 动静惊动 80 m 内敌人（电闸位置按图：dam 变电站主控楼 / space 试车场中控室）
func _step_lever(dt: float) -> void:
	var lev: Dictionary = _extracts.get("lever", {})
	if not bool(lev.get("enabled", false)) or bool(lev.get("open", false)):
		return
	var lp := world.lever_pos
	if Vector2(player.pos.x - lp.x, player.pos.z - lp.z).length() > 1.6:
		_lever_t = 0.0
		return
	if Input.is_action_pressed("hd_interact"):
		_lever_t += dt
		if _lever_t >= HDData.LEVER_HOLD:
			_pull_lever()
			return
	else:
		_lever_t = maxf(0.0, _lever_t - dt)
	hud.set_prompt("按住 F 拉闸 —— 打开%s撤离（动静很大）" % _ext_short("lever"),
			_lever_t / HDData.LEVER_HOLD)

func _pull_lever() -> void:
	_extracts["lever"]["open"] = true
	_lever_t = 0.0
	world.set_lever_pulled(true)
	_sync_extract_vis()
	soldiers.hear_shot(world.lever_pos + Vector3(0.0, 1.5, 0.0), HDData.LEVER_ALERT_R)
	hud.set_prompt("", 0.0)
	hud.toast("电闸已拉下 · %s撤离点开放 —— 附近敌人被惊动了" % _ext_short("lever"),
			Color(0.3, 0.7, 1.0))

## 指南针标记：本局启用的撤离点（开放 / 未开放倒计时 / 付费价 / 待拉闸）+ 电闸位置
func _compass_marks() -> Array:
	var marks: Array = []
	for def in world.extract_defs():
		var eid := str(def["id"])
		var e: Dictionary = _extracts.get(eid, {})
		if not bool(e.get("enabled", false)):
			continue
		var ep: Vector3 = def["pos"]
		var dx := ep.x - player.pos.x
		var dz := ep.z - player.pos.z
		var dist := int(Vector2(dx, dz).length())
		var col := Color(0.49, 0.89, 0.66)
		var label := "%s %dm" % [str(def["name"]), dist]
		if eid == "paid":
			col = Color(1.0, 0.78, 0.25)
			label = "付费 ₵%d · %dm" % [HDData.PAID_PRICE, dist]
		elif eid == "lever":
			col = Color(0.3, 0.7, 1.0)
		if not bool(e.get("open", false)):
			col = Color(0.62, 0.62, 0.62)
			if eid == "dam":
				var wait := maxf(0.0, HDData.DAM_OPEN_T - _raid_t)
				label = "%s %d:%02d 后开放" % [_ext_short("dam"), int(wait) / 60, int(wait) % 60]
			elif eid == "lever":
				label = "%s · 未通电" % str(def["name"])   # 按图取名（航天基地叫试车场尾门）
		marks.append({"bearing": _bearing(dx, dz), "label": label, "color": col})
	var lev: Dictionary = _extracts.get("lever", {})
	if bool(lev.get("enabled", false)) and not bool(lev.get("open", false)):
		var lp := world.lever_pos
		marks.append({"bearing": _bearing(lp.x - player.pos.x, lp.z - player.pos.z),
			"label": "电闸 %dm" % int(Vector2(lp.x - player.pos.x, lp.z - player.pos.z).length()),
			"color": Color(0.3, 0.7, 1.0)})
	# 地上钥匙（2026-10-25 用户定案「钥匙地点也要在方向标显示」）：本局刷出的
	# 钥匙落地件实时标向（捡起即从 _ground 消失 → 标记自动消失，无需另存状态；
	# 钥匙落地件只存在于局内，大厅期间 _ground 为空、零开销）
	for g0 in loot._ground:
		var gi: Dictionary = g0["item"]
		if str(gi.get("key", "")) == "":
			continue
		var gp: Vector3 = g0["pos"]
		marks.append({"bearing": _bearing(gp.x - player.pos.x, gp.z - player.pos.z),
			"label": "钥匙 %dm" % int(Vector2(gp.x - player.pos.x, gp.z - player.pos.z).length()),
			"color": Color(0.95, 0.85, 0.4)})
	# 首局引导第 1 步：最近一个未搜容器
	if _tut == 0:
		var bd := INF
		var bp := Vector3.ZERO
		for c in loot._containers:
			if bool(c["searched"]) or str(c["cls"]) == "vault":
				continue
			var cp: Vector3 = c["pos"]
			var dd := Vector2(cp.x - player.pos.x, cp.z - player.pos.z).length()
			if dd < bd:
				bd = dd
				bp = cp
		if bd < INF:
			marks.append({"bearing": _bearing(bp.x - player.pos.x, bp.z - player.pos.z),
				"label": "箱子 %dm" % int(bd), "color": Color(1.0, 0.66, 0.3)})
	# 空投（投放后到搜空前）：紫色标记 + 距离
	if airdrop != null and str(airdrop.state) != "idle" and not _airdrop_looted():
		var adp: Vector3 = airdrop.pos
		marks.append({"bearing": _bearing(adp.x - player.pos.x, adp.z - player.pos.z),
			"label": "空投 %dm" % int(Vector2(adp.x - player.pos.x, adp.z - player.pos.z).length()),
			"color": Color(0.75, 0.45, 1.0)})
	return marks

func _airdrop_looted() -> bool:
	for c in loot._containers:
		if str(c["cls"]) == "airdrop":
			return bool(c["searched"])
	return false

## 用物资（3/4/5/6 或背包「使用」）：读条期间收枪；医疗包满血/护甲满拒用
## 用物资（读条）：实战扣背包件；靶场=练习用（2027-01-01）——不扣包不扣库存，
## 读条/效果照走（房卡不在 USE_KEYS：靶场天然不可用，实战才随开门消耗）
func _use_item(kind: String, prefer_zone: String = "") -> void:
	var practice := mode == Mode.RANGE
	if not _using.is_empty() or player.dead or (not _raid_live and not practice):
		return
	var c: Dictionary = HDData.CONSUMABLES.get(kind, {})
	if c.is_empty():
		return
	if not practice and int(loot.use_counts().get(kind, 0)) <= 0:
		hud.feed("背包里没有%s" % str(c["name"]), Color(0.85, 0.87, 0.82))
		return
	if kind == "medkit" and player.health >= 100.0:
		hud.feed("血量已满", Color(0.85, 0.87, 0.82))
		return
	if kind == "plate" and player.armor_lv > 0 and player.armor >= player.armor_max():
		hud.feed("护甲已满", Color(0.85, 0.87, 0.82))
		return
	if kind.begins_with("armor"):
		# 高级护甲（2026-10-29 护甲机制）：读条完成穿上（效果在 _step_use
		# match 分支——照 plate 模式，这里只守卫同甲级满耐久）
		var lv := int(kind.trim_prefix("armor"))
		if player.armor_lv >= lv and player.armor >= player.armor_max():
			hud.feed("%s 耐久已满" % str(HDData.ARMOR_CLASSES[lv]["name"]),
					Color(0.85, 0.87, 0.82))
			return
	if kind == "ammo" and guns.cur_id == "knife":
		hud.feed("刀不用子弹 —— 先切回枪再用弹药盒", Color(0.85, 0.87, 0.82))
		return
	# 用物资要收枪：先退出开镜（旧版读条 3 s 期间镜头卡在 6× 镜里退不出来）
	player.ads = 0.0
	player.zoom = 1.0
	_using = {"kind": kind, "t": 0.0, "dur": float(c["use_t"]), "zone": prefer_zone,
		"practice": practice}

func _step_use(dt: float) -> void:
	if _regen_left > 0.0:
		var r := minf(_regen_left, HDData.PILLS_HEAL / HDData.PILLS_TIME * dt)
		player.heal(r)
		_regen_left -= r
	if _using.is_empty():
		return
	_using["t"] = float(_using["t"]) + dt
	var kind := str(_using["kind"])
	var c: Dictionary = HDData.CONSUMABLES[kind]
	hud.set_prompt("使用%s…" % str(c["name"]), float(_using["t"]) / float(_using["dur"]))
	if float(_using["t"]) < float(_using["dur"]):
		return
	var use_zone := str(_using.get("zone", ""))   # 先取 prefer 再清态（Tab U 精确扣选中容器件）
	var practice_u := bool(_using.get("practice", false))   # 先取练习旗再清态
	_using = {}
	hud.set_prompt("", 0.0)
	# 练习用（靶场）：不扣包不扣库存，效果照走
	if not practice_u and not loot.consume(kind, use_zone):
		return
	match kind:
		"medkit":
			player.heal(HDData.MEDKIT_HEAL)
		"pills":
			_regen_left += HDData.PILLS_HEAL
		"plate":
			if player.armor_lv <= 0:
				# 没穿甲：护甲板单插当简易二级防护（旧版无甲时插板被判「护甲已满」白占格）
				player.wear_armor(2)
				player.armor = minf(player.armor_max(), HDData.PLATE_ARMOR)
			else:
				player.armor = minf(player.armor_max(), player.armor + HDData.PLATE_ARMOR)
		"ammo":
			var mag := int(Guns.gun_by_id(guns.cur_id).get("mag", 30))
			if practice_u:
				guns.reserve = mini(guns.reserve + mag * HDData.AMMO_BOX_MAGS, RANGE_RESERVE)
			else:
				guns.reserve += mag * HDData.AMMO_BOX_MAGS
		"armor4", "armor5", "armor6":
			player.wear_armor(int(kind.trim_prefix("armor")))
			hud.feed("已穿上%s（耐久 %d）" % [str(HDData.ARMOR_CLASSES[int(kind.trim_prefix("armor"))]["name"]),
					int(player.armor_max())], Color(0.49, 0.89, 0.66))
	if practice_u:
		hud.feed("%s 练习使用 · 库存不动" % str(c["name"]), Color(0.95, 0.85, 0.4))
	else:
		hud.feed("用掉 %s" % str(c["name"]), HDData.RARITY[int(c["rarity"])]["color"])
	_refresh_bag_hud()

func _on_inv_use(zone: String, idx: int) -> void:
	# U 精确扣选中容器件：bag/rig 同权（sec 由 HUD 拒用，这里兜底同文案）
	if zone == "sec":
		hud.feed("先把它从安全箱取回背包再用", Color(0.85, 0.87, 0.82))
		return
	var lst: Array = loot.backpack if zone == "bag" else loot.rig
	if idx < 0 or idx >= lst.size():
		return
	var kind := str((lst[idx] as Dictionary).get("use", ""))
	if kind == "":
		hud.feed("这件不能用 —— 只能带出去卖", Color(0.85, 0.87, 0.82))
		return
	_close_inventory()
	_use_item(kind, zone)

## ---- 输入分发 ----
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		player.add_look(event.relative)
		return
	if event is InputEventKey and event.pressed and not event.echo:
		_route_key((event as InputEventKey).keycode)

## 关窗/Cmd+Q：局内未结算按放弃结算（旧版直接退出 = 不记阵亡、不扣弹、不磨损，免费重来）
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_abandon_if_live()

func _route_key(code: int) -> void:
	# 结算页：R 再来 / Enter 回大厅
	if hud.result_visible:
		if code == KEY_R:
			_restart_current()
		elif code == KEY_ENTER:
			_back_to_lobby()
		return
	# 暂停菜单：1/2/3（按模式分化——实战 2=重开靶场 3=放弃行动；
	# 靶场 2=离开靶场回大厅、3 不存在；HUD._input 已先处理并标记消费，
	# 此处是与 HUD 同口径的兜底分发）
	if hud.menu_visible:
		# 与 HUD._input 同一套（实战三项同键二次确认，见 HUD.menu_key）
		hud.menu_key(code)
		if code == KEY_ESCAPE:
			paused = false
			if mode != Mode.LOBBY:
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		return
	# 大厅：全部转发给 lobby
	if lobby.lobby_visible:
		lobby.handle_key(code)
		return
	# 背包开着：其余按键一律不作用到局内（旧版 3-6 物资 / 7-9 投掷 / B / H 照常触发）
	if hud.inv_visible:
		return
	# 对局内：Tab 背包（只在实战；打开后的按键由 HUD 自处理并消费）
	if code == KEY_TAB and mode == Mode.MISSION:
		_open_inventory()
		return
	if code == KEY_H and mode == Mode.MISSION and _tut >= 0:
		_tut_finish("已跳过新手引导")
		return
	# 对局内：3/4/5/6 用医疗包 / 止痛药 / 护甲板 / 弹药盒
	# 靶场同键=练习用（2027-01-01 用户「靶场里还可以使用道具……但是不可以使用
	# 房卡」：不扣库存不扣包——照 RANGE_RESERVE 练习弹口径；房卡不在此列）
	if (mode == Mode.MISSION or mode == Mode.RANGE) and code >= KEY_3 and code <= KEY_6:
		_use_item(str(HDData.USE_KEYS[code - KEY_3]))
		return
	# 对局内：7/8/9 投破片雷 / 烟雾弹 / 闪光弹（阶段 D）；靶场同键=练习投掷
	if mode == Mode.MISSION or mode == Mode.RANGE:
		for tk in HDData.THROW_KEYS:
			if code == int(HDData.THROW_KEYS[tk]):
				_throw_item(str(tk))
				return
	# 对局内：B 切换 SR25 全自动套件开火模式（2026-10-26 用户三次定案：
	# 默认全自动，B→三连发，再 B→全自动；靶场也可切——练习模式切换）
	if code == KEY_B and (mode == Mode.MISSION or mode == Mode.RANGE):
		# B 键开火模式切换（2026-10-31 扩展）：AN-94 枪自带三连发切换；
		# SR25 需全自动套件——播报按当前枪组织
		var fmode := guns.toggle_fire_mode()
		if fmode != "":
			var gname := String(Guns.gun_by_id(guns.cur_id).get("name", guns.cur_id))
			var default_name := "全自动" if guns.cur_id != "an94" else "超点射（前三发 1800）"
			hud.feed("%s 开火模式：%s" % [gname, "三连发（1800rpm）" if fmode == "burst" else default_name],
					Color(0.95, 0.85, 0.4))
			return
	# 靶场平板（2026-11-01）：站射击台平板边按 F 开控制面板（打开即暂停，
	# 鼠标拖滑条/点按钮；收起回对局）——F 在靶场无其他消费方
	if mode == Mode.RANGE and code == KEY_F and not hud.pad_open \
			and targets.pad_near(player.pos):
		_open_range_pad()
		return
	# 靶场 2.0（2026-10-31）：T/Y 调靶距（±5m，钳制 1~200）、G 循环移动
	# 模式（慢/中/快/随机）——两键只挂 RANGE（T/Y/G 对局内空闲）
	if mode == Mode.RANGE and (code == KEY_T or code == KEY_Y):
		targets.set_range_dist(targets.range_dist
				+ (HDTargets.DIST_STEP if code == KEY_Y else -HDTargets.DIST_STEP))
		hud.toast("靶距 %dm（T 调近 · Y 调远）" % int(targets.range_dist),
				Color(0.55, 0.9, 0.75))
		return
	if mode == Mode.RANGE and code == KEY_G:
		targets.cycle_swing_mode()
		hud.toast("移动靶：%s（G 切换）"
				% HDTargets.SWING_MODE_NAMES[targets.swing_mode], Color(0.55, 0.9, 0.75))
		return
	# 互动门（2026-12-29）：靠近门时 F 开/关（优先于投掷键后的空闲 F）
	if mode == Mode.MISSION and code == KEY_F:
		if world.toggle_door_near(player.pos):
			return
	# 对局内：Esc 菜单
	if code == KEY_ESCAPE:
		paused = true
		hud.show_menu()
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


## 投掷（阶段 D）：库存扣件 → 眼位沿视线抛出（读条中的医疗/换弹互斥）。
## 靶场=练习投掷（2027-01-01）：库存零往来、不自伤、破片喂假人（practice 链）
func _throw_item(kind: String) -> void:
	if player.dead or paused:
		return
	if not _using.is_empty():
		return
	var from := player.pos + Vector3(0.0, 1.55, 0.0)
	var dir := -player.cam.global_transform.basis.z
	if mode == Mode.RANGE:
		thrower.practice = true
		thrower.throw_one(kind, from, dir)
		hud.feed("%s 练习投掷 · 库存不动" % str(HDData.THROWABLES[kind]["name"]),
				Color(0.95, 0.85, 0.4))
		return
	if not _raid_live:
		return
	if not stash.consume_throwable(kind):
		var def: Dictionary = HDData.THROWABLES.get(kind, {})
		hud.feed("没有%s了 —— 交易行⑥区可购" % str(def.get("name", kind)),
				Color(0.85, 0.87, 0.82))
		return
	thrower.practice = false
	thrower.throw_one(kind, from, dir)
	hud.feed("%s 出手 · 剩 %d" % [str(HDData.THROWABLES[kind]["name"]),
			stash.throwables_of(kind)], Color(0.95, 0.85, 0.4))
