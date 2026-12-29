class_name HDSoldiers
extends Node3D
## 烽火地带敌兵 —— 网页版 js/fps/enemies.js 状态机的 Godot 移植：
## patrol 巡逻（沿巡逻点环形走）→ combat 交战（站定/小侧移 + 点射）→
## search 搜索最后目击点 → 超时回巡逻；死亡不重生（撤离玩法的损失感）。
## 加载/配色/命中球/点射节奏照抄 battlefield.gd（见各常量注）；
## 视距视锥/受击还击/死亡淡出对齐网页版 enemies.js。
## 契约（main.gd 装配）：build(world, player, audio) / update(dt, raid_active) /
## raycast / apply_hit / reset_all / alive_count / soldiers / player_hit / killed / all_dead。

signal player_hit(dmg: float, from: Vector3, pen: int)    # 敌弹命中玩家（main 接到 player.hit + 受击方向；pen = 该档敌人弹穿透）
signal killed(info: Dictionary)  # {i, dist} 击杀播报（dist = 玩家到目标的水平距离）
signal all_dead()                # 全灭（只发一次）
signal dropped(items: Array, pos: Vector3)   # 搜刮者/首领阵亡掉落（main 摆到地上）
signal scav_extracted(squad: int, n_items: int)   # 一支搜刮者小队撤离（带走 n 件）

const TracerPool := preload("res://scripts/tracer_pool.gd")
const NavGrid := preload("res://scripts/hd_nav.gd")

## 士兵模型与大战场共用；load 而非 preload：模型走 Git LFS，另一台电脑没拉到真文件
## 时 preload 会让脚本编译失败（battlefield.gd:43-46 同款兜底），失败退化胶囊人
const SOLDIER_PATH := "res://assets/battle/soldier.glb"
const SOLDIER_HD_PATH := "res://assets/pbr/models/soldier/soldier_hd.glb"   # huodai/tools/blender/make_soldier_hd.py
const SOLDIER_SCALE := 1.0                 # 模型/命中球统一倍率：1.0 = 真人 1.8m（写实化第三轮：1.1 的 1.98m 读成巨人，仍略高于玩家 1.55m 眼高）
                                           # 有压迫感但不畸形；1.5 是大战场遗产（AI 2.65m vs 玩家 1.55m）
const UNIFORM_COL := Color(0.7, 0.5, 0.4)  # 敌军赭红：军装（battlefield._apply_team_colors）
const GEAR_COL := Color(0.48, 0.41, 0.33)  # 敌军赭红：装具
## 写实士兵（布料贴图）用的同色系深一档：原赭红在实拍光照 + 写实人形上读成裸露
## 的粉色皮肤；压暗去粉成卡其棕，仍与蓝灰环境色相拉开、远处醒目
const UNIFORM_COL_HD := Color(0.56, 0.43, 0.32)
const GEAR_COL_HD := Color(0.4, 0.35, 0.28)
## 分级配色（第四阶段）：精英深灰黑作训服 + 黑装具；首领黑军装 + 暗红装具（远处一眼认出）
## 搜刮者：橄榄绿迷彩 + 黑装具（和守军赭红一眼区分——不是一伙的）
const TIER_UNIFORM := {"elite": Color(0.27, 0.28, 0.29), "boss": Color(0.14, 0.14, 0.15),
	"scav": Color(0.36, 0.41, 0.28)}
const TIER_GEAR := {"elite": Color(0.17, 0.18, 0.18), "boss": Color(0.46, 0.12, 0.1),
	"scav": Color(0.16, 0.17, 0.15)}
## 常规兵军装 5 套色（2026-12-20 用户「他们的建模太像了」：42 兵一个模子
## 一个色=克隆军团，无法辨认谁是谁）——按出生槽位 slot%5 确定分配（同槽
## 恒同色=同一张脸记得住），精英/首领/搜刮者的身份色不参与随机。
## 全部军规色域内、与干员深灰作训服（lobby OP_UNIFORM 0.33,0.35,0.4）拉开。
const UNIFORM_VARIANTS := [
	{"uniform": Color(0.56, 0.43, 0.32), "gear": Color(0.40, 0.35, 0.28)},   # 沙漠赭黄（原默认）
	{"uniform": Color(0.34, 0.40, 0.26), "gear": Color(0.28, 0.30, 0.22)},   # 橄榄绿
	{"uniform": Color(0.42, 0.47, 0.55), "gear": Color(0.28, 0.32, 0.38)},   # 蓝灰
	{"uniform": Color(0.45, 0.36, 0.28), "gear": Color(0.30, 0.25, 0.20)},   # 棕褐
	{"uniform": Color(0.30, 0.34, 0.30), "gear": Color(0.22, 0.24, 0.22)},   # 深灰绿
]
const BOSS_BODY_SCALE := 1.08
## 搜刮者挑箱子的分区额外代价（米）：先外围后中心，每搜到一件代价降 30%
const SCAV_ZONE_COST := {"center": 90.0, "dam": 60.0, "mid": 10.0, "wild": 0.0}
const UNIFORM_EMISSION := 0.06             # 仅保留少量环境反射，避免军装像发光目标

const AI_TICK := 1.0 / 60.0     # AI 定步（battlefield.gd:22，与渲染帧解耦）
const ENEMY_HP := 100.0
const PATROL_SPEED := 3.0       # 巡逻步行
const SEARCH_SPEED_MUL := 0.62  # 搜索小跑（enemies.js SEARCH_SPEED_MUL）
const ENGAGE_SPEED_MUL := 0.45  # 交战移速 ×0.45（小侧移，battlefield/enemies.js 同款）

const VIEW_DIST := 30.0         # 索敌视距（进战后 ENGAGE_DIST）——2026-10 用户定案：30 米内才会有反应
const _Throw := preload("res://scripts/hd_throw.gd")   # 烟雾遮蔽（阶段 D；仅静态表，无环依赖）


## 实效索敌视距（阶段 C 天气变体乘数：夜晚 0.6=18m / 浓雾 0.66=20m / 雨天 0.85）
func view_dist() -> float:
	return VIEW_DIST * HDData.v_f("sight", 1.0)
const ENGAGE_DIST := 30.0       # 进战视距 = 敌弹射程（与索敌同步 30：看得见才打得到）
const FOV_COS := 0.5736         # cos(55°)：视锥 110° 半角（背身看不见）
const LOS_RECHECK := 0.4        # 视线复测周期（battlefield.gd:388）
const LOSE_TIME := 6.0          # 玩家离开视距 6s 转 search
const SEARCH_TIME := 14.0       # 搜索超时回巡逻（enemies.js SEARCH_TIME）
const SEARCH_PICK_T := 3.0      # 搜索目标点换选周期（秒）
const SEARCH_WANDER := 9.0      # 搜索目标点在最后目击点附近的游走半径（米）

const BURST_MIN := 1            # 单发枪（2026-10 用户定案）：点射退化成单发，
const BURST_MAX := 1            # 每发之间走 BURST_PAUSE 间歇（FIRE_CD 不再触发）
const FIRE_CD := 0.13           # 点射内发弹间隔（单发枪下恒不触发，保留常量防连坐引用）
const BURST_PAUSE_MIN := 1.4    # 点射间歇（2026-10 温和削弱：1.1→1.4，多点喘息）
const BURST_PAUSE_MAX := 2.6
const MAG_SIZE := 30            # rifle 弹匣
const RELOAD_T := 2.2
const SPREAD_BASE := 0.045      # 基础散布 + 距离/60 × 0.05（削弱：0.03→0.045，中远距命中率降）
const SPREAD_PER_M := 0.05 / 60.0
## 2026-10 改进方案第 3 节（用户定案「30 m 主动发现 + 受击/听到枪声 120 m 内还击」）：
## 警觉后索敌/开火射程升到 ALERT_DIST；散布按 30 m 值封顶不再随距离放大——
## 命中率随距离平方自然衰减（离线 8 万发模型：30 m 36% / 60 m 9% / 120 m 2%），
## 远距离有风险但不致命；伤害再按距离 1.0 → 0.6 衰减
const ALERT_DIST := 120.0       # 警觉（受击/听到枪声）后的索敌与开火射程
const ALERT_TIME := 25.0        # 警觉持续秒数
const SPREAD_CAP_DIST := 30.0   # 散布增长封顶距离
const SHOT_HEAR_R := 60.0       # 玩家枪声传播半径（以后加消音器降到 20 m）
const SPRINT_HEAR_R := 14.0     # 玩家疾跑脚步被听见的半径（步行/蹲走听不见）
## 只知来弹方向的遇袭（2026-12-26 用户反馈「远处的人受击后能发现我」）：受击/近失
## 但这一发枪声听不见（超传播半径 / 消音器）——士兵只知道子弹从哪个方向来，
## 不知道射击者在哪。旧版受击即把玩家眼位写进 last_known、瞬间转身、直接进交战，
## 隔着墙也朝玩家精确跑过来。现在估一个 20~40 m 外、横向 ±10 m 的点当威胁点：
## 转身朝那边、找掩体、过去搜；不进交战、不拿玩家确切位置，看得见（视线复测）才还击
const HURT_GUESS_MIN := 20.0    # 估射击者距离下限（m）
const HURT_GUESS_MAX := 40.0    # 上限（真距离不参与——近了也不泄底）
const HURT_DIR_ERR := 10.0      # 横向误差（±m）
const HURT_SCAN_MIN := 1.0      # 受击转身后到第一次视线复测的最短秒数（远处找枪手要时间）
const HURT_SCAN_MAX := 1.6      # 上限；+首发反应 ≤1.0 s 仍落在「3 s 内还击」门槛内
const REACT_MIN := 0.35         # 警觉后首发反应时间
const REACT_MAX := 1.0
const COVER_SEARCH_R := 14.0    # 找掩体半径
const COVER_MIN_TOP := 1.2      # 掩体最低高度（挡住站姿胸口）
const COVER_MIN_DIST := 12.0    # 离玩家比这近就不找掩体（近战照旧侧移对射）
const RUN_SPEED := 4.2          # 跑向掩体
const STEP_HEAR_R := 22.0       # 敌人脚步声可闻半径（3D 音源 max_distance 同步）
const SPRINT_SPREAD_MUL := 1.4  # 玩家疾跑散布再放大
const SPRINT_SPEED := 8.0       # move_speed ≥ 此值视为疾跑（onfoot 步 6 / 跑 11.5）
const RIFLE_DMG := 20.0         # guns.gd rifle 单发伤害
const AI_DMG_MUL := 0.45        # AI 削弱（2026-10 用户反馈温和削弱：0.55→0.45，单发 11→9）
const HIT_R := 0.5              # 玩家命中球半径
const EYE_H := 1.5              # 敌弹出发点/视线高度（pos + 1.5）
const CHEST_Y := 1.05           # 玩家胸口：瞄准点 + 命中球心
# 枪口（GLB 模型单位）：battlefield.gd:48 的 1.5× 实测值 ÷1.5 换算回模型单位，
# 使用处乘 SOLDIER_SCALE——改比例常量枪口曳光不脱靶
const MUZZLE_LOCAL := Vector3(-0.08, 1.0, 0.633)

const SEP_DIST := 2.2           # 同队推挤（battlefield.gd:559-560）
const SEP_PUSH := 2.5
const MOVE_R := 0.4             # push_out 半径（battlefield._apply_move）
const MAP_EDGE := 165.0   # 不出地图 ±(MAP_HALF-5)，HDData.MAP_HALF=170
const DEATH_HOLD := 8.0         # 倒地停留后淡出
const FADE_TIME := 1.0

var soldiers: Array = []   # battlefield 风格 Dictionary 数组 {pos,yaw,hp,dead,state,moving,engaged,...}
var _world                 # HDWorld（鸭子）：patrol_spots/obstacles_near/ground_height/wall_hit
var _player                # HDPlayer（鸭子）：pos（可选 dead/health/move_speed 走 get() 探测）
var _audio                 # HDAudio（鸭子）：play_shot("rifle")
var _bodies: Array = []    # 每兵一个模型槽 {node,ap,mesh,mats,anim,fading,faded}
var frozen := false            # 审计冻结开关（2026-10-29：甲伤数值断言期停 AI tick）
var _tracers               # 曳光池（自己持有，敌弹橙色）
var _ai_acc := 0.0
var _all_dead_sent := false
var _loot                  # HDLoot（鸭子，main 装配后注入）：搜刮者抢箱子
var _nav                   # 步行寻路网格（hd_nav.gd；set_loot 时建——容器障碍也算进去）
var _scene: PackedScene    # 士兵模型（增援/搜刮者复用）
var _clock := 0.0          # 本局行动秒数（搜刮者撤离时机）
var _foes_on := false      # 场上有搜刮者活着 → 守军/搜刮者之间互相索敌
var exfil_points: Array = [HDData.EXTRACT_POS, HDData.DAM_EXTRACT_POS]   # 搜刮者撤离目标


## 装配：世界/玩家/声音引用 + 模型槽位 + 曳光池；巡逻点全部点各 1 兵
func build(world, player, audio) -> void:
	_world = world
	_player = player
	_audio = audio
	if _tracers == null:
		_tracers = TracerPool.new()
		add_child(_tracers)
		_tracers.setup(32, Color(1.0, 0.55, 0.35), 4.0, 0.03)
	# 美术写实化第二轮：优先用写实士兵（细分身体 + 布料/皮革 PBR + 装具细节，
	# 骨架/动画/材质名与旧模型完全一致）；没拉到 LFS 时退回旧模型
	var scene: PackedScene = load(SOLDIER_HD_PATH) if ResourceLoader.exists(SOLDIER_HD_PATH) else null
	if scene == null:
		scene = load(SOLDIER_PATH) if ResourceLoader.exists(SOLDIER_PATH) else null
	if scene == null:
		push_warning("[烽火地带] 士兵模型加载失败：%s —— 暂用胶囊人代替" % SOLDIER_PATH)
	_scene = scene
	_populate()


## 按当前 world.patrol_spots / 首领表布兵（build 与换图 rebuild 共用）
func _populate() -> void:
	soldiers.clear()
	var spots: Array = _world.patrol_spots
	var zone_n := {}   # 同区计数（精英轮次）
	for k in spots.size():
		var spot: Dictionary = spots[k]
		var sp: Vector3 = spot["pos"]
		var home := Vector3(sp.x, _ground_y(sp.x, sp.z), sp.z)
		# 路线 = 家门口 + 同分区最近的 2 个巡逻点（没有寻路，卡墙靠绕行兜底）；
		# 跨 zone 候选剔除：大坝 7 点锁坝底互连，mid/wild 各自内循环不外溢
		# （mid 4/wild 5 点互连候选 ≥3，满足 route 家点+2 邻域）
		var others: Array = []
		for j in spots.size():
			if j == k:
				continue
			if str(spots[j].get("zone", "mid")) != str(spot.get("zone", "mid")):
				continue
			var op: Vector3 = spots[j]["pos"]
			others.append({"p": op, "d": Vector2(op.x - home.x, op.z - home.z).length_squared()})
		others.sort_custom(func(a, b): return float(a["d"]) < float(b["d"]))
		var route: Array = [home]
		for j in mini(2, others.size()):
			route.append(others[j]["p"])
		# 精英：高价值区（中心/坝区）同区每 ELITE_EVERY 名里第 2 名
		var zone := str(spot.get("zone", "mid"))
		var tier := "regular"
		if zone in HDData.ELITE_ZONES:
			var zi := int(zone_n.get(zone, 0))
			zone_n[zone] = zi + 1
			if zi % HDData.ELITE_EVERY == 1:
				tier = "elite"
		_add_soldier(home, route, zone, tier, _scene)
	# 首领 ×2（第四阶段）：守首领保险柜，路线只有家门口（站岗不巡逻）——
	# 首领表按图分支（dam 军火商/坝区指挥官 · space 总装厂长/发射指挥官）
	var bosses: Array = HDData.BOSSES
	if _world != null and _world.has_method("boss_defs"):
		bosses = _world.boss_defs()
	for bd in bosses:
		var bp: Vector3 = bd["pos"]
		var bh := Vector3(bp.x, _ground_y(bp.x, bp.z), bp.z)
		_add_soldier(bh, [bh], str(bd["zone"]), "boss", _scene)
		soldiers[soldiers.size() - 1]["boss_id"] = str(bd["id"])
		soldiers[soldiers.size() - 1]["boss_name"] = str(bd["name"])
		# 面朝保险柜外侧（背靠宝箱守门）
		var vp: Vector3 = bd["vault"]
		soldiers[soldiers.size() - 1]["yaw"] = atan2(bh.x - vp.x, bh.z - vp.z)
	# 预留槽（不活跃，reset_all 不复活）：空投增援 3 + 搜刮者 2 队 × 3
	for k in HDData.REINFORCE_N:
		_add_soldier(Vector3.ZERO, [Vector3.ZERO], "mid", "elite" if k == 0 else "regular", _scene)
		soldiers[soldiers.size() - 1]["reserve"] = "reinforce"
	for q in HDData.SCAV_SQUADS:
		for k in HDData.SCAV_SIZE:
			_add_soldier(Vector3.ZERO, [Vector3.ZERO], "mid", "scav", _scene)
			var sc: Dictionary = soldiers[soldiers.size() - 1]
			sc["reserve"] = "scav"
			sc["faction"] = "scav"
			sc["squad"] = q
			sc["squad_k"] = k
	for s0 in soldiers:
		if s0.has("reserve"):
			_deactivate(s0)
	# 冷启动 LOD 预处理（2026-10 性能）：进图瞬间 31 兵全部挂树蒙皮，前 ~2s
	# 帧率腰斩（实测立即测 36 帧、稳定 57 帧）——build 末按玩家当前位预跑
	# 一遍 _write_pose，远兵在第一帧渲染前就已断链停蒙皮
	for i in soldiers.size():
		_write_pose(i)


## 换图重建（world.set_map 后由 main 调）：拆全部兵力/模型槽，按新图巡逻点与
## 首领表重灌；撤离目标与寻路网格随新图重算（loot 容器重建后再调本函数，
## 网格才含新容器障碍）
func rebuild() -> void:
	if _world == null or _player == null:
		return
	for b in _bodies:
		if is_instance_valid(b["node"]):
			(b["node"] as Node3D).queue_free()
	_bodies.clear()
	soldiers.clear()
	exfil_points = _world.extract_list()
	_populate()
	if _loot != null:
		_nav = NavGrid.new()
		_nav.build(_world)


## 新兵入列：tier = regular / elite / boss（HDData.ENEMY_TIERS）
func _add_soldier(home: Vector3, route: Array, zone: String, tier: String, scene: PackedScene) -> void:
	var wi := 1 if route.size() > 1 else 0
	var wp: Vector3 = route[wi]
	var td: Dictionary = HDData.ENEMY_TIERS[tier]
	soldiers.append({
		"slot": soldiers.size(), "tier": tier,
		"pos": home, "yaw": atan2(wp.x - home.x, wp.z - home.z) if wp != home else 0.0,
		"hp": float(td["hp"]), "armor": float(td["armor"]),
		"dead": false, "state": "patrol", "moving": false, "engaged": false,
		"zone": zone,
		"home": home, "route": route, "wp": wi,
		"fire_cd": randf_range(0.5, 1.5), "burst": 0, "mag": MAG_SIZE, "reload_t": 0.0,
		"los_ok": false, "los_t": randf_range(0.0, 0.4), "lost_t": 0.0,
		"last_known": home, "search_t": 0.0, "search_pick_t": 0.0, "search_goal": home,
		"strafe_t": 0.0, "strafe_dir": 1.0,
		"block_t": 0.0, "detour_t": 0.0, "detour_dir": Vector2.ZERO,
		"death_t": 0.0,
		"alert_t": 0.0, "shots": 0, "step_t": 0.0,
		"has_cover": false, "cover": home, "peek": home, "cover_phase": 0, "cover_t": 0.0,
		"faction": "guard", "tgt": -1, "gone": false,
		"loot": [], "picks": 0, "pick_goal": 0, "task": "", "goal_c": -1, "goal_t": 0.0,
		"loot_t": 0.0, "skip": [], "prog_d": INF, "prog_t": 0.0, "stuck_n": 0,
		"path": PackedVector3Array(), "pi": 0, "path_goal": Vector3(INF, 0, INF), "replan_t": 0.0,
	})
	_bodies.append(_make_body(scene, tier, soldiers.size()))


## 该兵的分级数值表
func _tier(s: Dictionary) -> Dictionary:
	return HDData.ENEMY_TIERS.get(str(s.get("tier", "regular")), HDData.ENEMY_TIERS["regular"])


func update(dt: float, raid_active: bool) -> void:
	if frozen:
		return   # 审计冻结（2026-10-29）：甲伤数值断言期停 AI 互战噪声
	if _tracers != null:
		_tracers.tick(dt)
	if raid_active:
		_clock += dt
		_hear_sprint()
	_foes_on = false
	for s0 in soldiers:
		if str(s0["faction"]) == "scav" and not s0["dead"]:
			_foes_on = true
			break
	_ai_acc += dt
	var steps := 0
	while _ai_acc >= AI_TICK and steps < 3:
		_ai_acc -= AI_TICK
		steps += 1
		for i in soldiers.size():
			_update_soldier(i, AI_TICK, raid_active)
	_tick_deaths(dt)


## 玩家子弹射线（battlefield.raycast 同契约）：士兵头/胸命中球，死兵不挡弹。
## 只判士兵：墙体命中由持 world 的调用方合成（wall_hit 距离更近则吞弹）
func raycast(from: Vector3, dir: Vector3, max_d: float) -> Dictionary:
	var best := {"type": "", "i": -1, "d": max_d, "point": from + dir * max_d}
	for i in soldiers.size():
		var s: Dictionary = soldiers[i]
		if s["dead"]:
			continue
		# 命中球半径同步 SOLDIER_SCALE（模型放大后按原半径判会「看着打中没判定」）
		var hc: Vector3 = s["pos"] + Vector3(0, 1.65 * SOLDIER_SCALE, 0)   # 头盔中心
		var th: float = (hc - from).dot(dir)
		if th > 0.5 and th < best["d"] and (hc - from - dir * th).length() < 0.2 * SOLDIER_SCALE:
			best = {"type": "soldier_head", "i": i, "d": th, "point": from + dir * th}
			continue
		var c: Vector3 = s["pos"] + Vector3(0, 1.05 * SOLDIER_SCALE, 0)    # 胸口
		var t: float = (c - from).dot(dir)
		if t > 0.5 and t < best["d"] and (c - from - dir * t).length() < 0.5 * SOLDIER_SCALE:
			best = {"type": "soldier", "i": i, "d": t, "point": from + dir * t}
	return best


## 玩家子弹结算（爆头 ×2 已在 guns 侧乘好）；打死了发 death 动画 + killed 播报。
## hear_r = 这一发的枪声传播半径（main 按消音器/天气算；刀/手雷走缺省 60 m）——
## 听得见的受击照旧「即还击」，听不见的只知来弹方向（见 _hurt_alert）
func apply_hit(i: int, dmg: float, head: bool, ad := 0.0, pen := 2,
		hear_r: float = SHOT_HEAR_R) -> Dictionary:
	if i < 0 or i >= soldiers.size():
		return {"killed": false}
	var s: Dictionary = soldiers[i]
	if s["dead"]:
		return {"killed": false}
	# 护甲结算（2026-10-29 三角洲式）：有甲（alv>0）身体命中 → 甲伤削耐久
	# （击穿与否不影响削甲量）+ 入肉按穿透系数；碎甲溢出按剩余比例 100% 入肉；
	# 爆头照旧无视护甲
	var armor_hit := false
	var alv := int(_tier(s).get("alv", 0))
	if not head and alv > 0 and float(s.get("armor", 0.0)) > 0.0:
		armor_hit = true
		var armor_dur := float(s["armor"])
		var coef := HDData.pen_coef(pen, alv)
		var flesh := dmg * coef
		var armor_dmg := maxf(0.0, ad)
		if armor_dur <= armor_dmg:
			# 碎甲（三角洲公式）：被甲吃掉的份额（ratio）按穿透系数打折入肉，
			# 溢出份额（1-ratio）全额入肉
			var ratio := armor_dur / maxf(armor_dmg, 0.01)
			s["armor"] = 0.0
			s["alv"] = 0
			dmg = dmg * coef * ratio + dmg * (1.0 - ratio)
		else:
			s["armor"] = armor_dur - armor_dmg
			dmg = flesh
	s["hp"] = float(s["hp"]) - dmg
	if float(s["hp"]) > 0.0:
		_hurt_alert(s, _peye(), hear_r)
		return {"killed": false, "armor": armor_hit}
	_die(i, true)
	return {"killed": true}


## 受击后的警觉（threat = 射击者真实位置，只用于算方向/距离，不直接下发）：
## ① 已在交战（看得见/早知道我）或这一发听得见（距玩家 ≤ hear_r）→ 受击即还击：
##    确切威胁点、转向玩家、进交战、找掩体（原行为，近战口径不变）；
## ② 听不见（远处 / 消音器）→ 只知来弹方向：威胁点换成 _dir_guess 的估点，走
##    「听到」分支去搜（不进交战、los 不伪造），第一次视线复测延后 HURT_SCAN——
##    转身找 1~1.6 s 后才可能看见玩家，看得见才还击
func _hurt_alert(s: Dictionary, threat: Vector3, hear_r: float) -> void:
	if str(s["state"]) == "combat" or _pdist(s) <= hear_r:
		_alert(s, threat, true)
		return
	_alert(s, _dir_guess(s, threat, hear_r), false)
	if not s["dead"] and str(s["state"]) != "combat":
		s["los_t"] = maxf(float(s["los_t"]), randf_range(HURT_SCAN_MIN, HURT_SCAN_MAX))


## 射击者的威胁点：这一发听得见（≤ hear_r）= 真实位置；听不见 = 只知方向——
## 从士兵位置沿来弹方向量 20~40 m、横向偏 ±10 m 的估点（高度照射击者眼高）
func _dir_guess(s: Dictionary, threat: Vector3, hear_r: float) -> Vector3:
	var off := Vector2(threat.x - s["pos"].x, threat.z - s["pos"].z)
	var d := off.length()
	if d <= hear_r:
		return threat
	var dir := off / maxf(d, 0.01)
	var lat := Vector2(-dir.y, dir.x)
	var along := randf_range(HURT_GUESS_MIN, HURT_GUESS_MAX)
	var side := lat * randf_range(-HURT_DIR_ERR, HURT_DIR_ERR)
	return Vector3(s["pos"].x + dir.x * along + side.x, threat.y,
			s["pos"].z + dir.y * along + side.y)


## 随身枪（2026-12-29 用户「人机也会拿枪，打败他时应该也有枪，只不过是些
## 很垃圾的。比如说野牛冲锋枪」）：兵种 → Guns.AI_GUNS 垃圾枪——守军/搜刮者
## 野牛冲锋枪、精英老式卡宾枪、首领双管老猎枪；击杀掉落为变卖物
func _carry_gun(s: Dictionary) -> Dictionary:
	var tier := str(s.get("tier", "regular"))
	var gid := "bizon"
	if tier == "elite":
		gid = "junk_carbine"
	elif tier == "boss":
		gid = "junk_double"
	return Guns.ai_gun_by_id(gid)


## 阵亡结算（玩家击杀 by_player=true 才发 killed 播报）：搜刮者掉落身上全部
## 战利品、首领掉一件金色及以上（dropped → main 摆到尸体旁地上）；
## 2026-12-29 起所有兵种随身枪一并掉落（垃圾枪变卖物，value = AI_GUNS.price）
func _die(i: int, by_player: bool) -> void:
	var s: Dictionary = soldiers[i]
	s["dead"] = true
	s["state"] = "dead"
	s["moving"] = false
	s["engaged"] = false
	s["death_t"] = 0.0
	_write_pose(i)
	var drops: Array = []
	var cg := _carry_gun(s)
	if not cg.is_empty():
		drops.append({"name": str(cg["name"]), "icon": "", "rarity": 1,
				"value": int(cg["price"])})   # 随身垃圾枪一并掉落
	if str(s["faction"]) == "scav":
		drops = (s["loot"] as Array).duplicate()
		(s["loot"] as Array).clear()
		if randf() < 0.5:
			drops.append(HDData.make_consumable(HDData.USE_KEYS[randi() % HDData.USE_KEYS.size()]))
	elif str(s["tier"]) == "elite":
		drops.append(HDData.make_consumable("armor4"))   # 精英必掉四级甲（高级甲主来源）
	elif str(s["tier"]) == "boss":
		drops.append(HDData.roll_min(str(s["zone"]), HDData.BOSS_DROP_MIN))
		drops.append(HDData.make_consumable("armor5"))   # 首领加掉五级甲
	if not drops.is_empty():
		dropped.emit(drops, s["pos"])
	if by_player:
		var pp: Vector3 = _ppos()
		var dist: float = Vector2(pp.x - s["pos"].x, pp.z - s["pos"].z).length()
		killed.emit({"i": i, "dist": dist, "tier": str(s.get("tier", "regular")),
				"name": str(s.get("boss_name", _tier(s)["name"])), "pos": s["pos"]})
	if soldiers.size() > 0 and alive_count() == 0 and not _all_dead_sent:
		_all_dead_sent = true
		all_dead.emit()


## 守军/搜刮者互射命中（NPC 之间，身体中弹走护甲）：没死就转向射手交战，
## 搜刮者同队一起警觉
func _npc_hit(i: int, dmg: float, shooter: int) -> void:
	var s: Dictionary = soldiers[i]
	if s["dead"]:
		return
	if float(s.get("armor", 0.0)) > 0.0:
		var ab := minf(float(s["armor"]), dmg * HDData.ENEMY_ARMOR_ABSORB)
		s["armor"] = float(s["armor"]) - ab
		dmg -= ab
	s["hp"] = float(s["hp"]) - dmg
	if float(s["hp"]) > 0.0:
		var sh: Dictionary = soldiers[shooter]
		_alert(s, sh["pos"] + Vector3(0, EYE_H, 0), true, shooter)
		return
	_die(i, false)


## 重开一局：全员重生于各自巡逻点（局内死亡不复活，重开是例外）
func reset_all() -> void:
	_all_dead_sent = false
	if _tracers != null:
		_tracers.hide_all()
	_clock = 0.0
	for i in soldiers.size():
		var s: Dictionary = soldiers[i]
		s["tgt"] = -1
		s["loot"] = []
		if s.has("reserve"):
			_deactivate(s)   # 增援/搜刮者槽：等空投 / spawn_scavs 激活
			continue
		var home: Vector3 = s["home"]
		s["pos"] = Vector3(home.x, _ground_y(home.x, home.z), home.z)
		var route: Array = s["route"]
		s["wp"] = 1 if route.size() > 1 else 0
		var fw: Vector3 = route[int(s["wp"])]
		s["yaw"] = atan2(fw.x - s["pos"].x, fw.z - s["pos"].z)
		s["hp"] = float(_tier(s)["hp"])
		s["armor"] = float(_tier(s)["armor"])
		s["dead"] = false
		s["state"] = "patrol"
		s["moving"] = false
		s["engaged"] = false
		s["fire_cd"] = randf_range(0.5, 1.5)
		s["burst"] = 0
		s["mag"] = MAG_SIZE
		s["reload_t"] = 0.0
		s["los_ok"] = false
		s["los_t"] = randf_range(0.0, 0.4)
		s["lost_t"] = 0.0
		s["last_known"] = s["pos"]
		s["search_t"] = 0.0
		s["search_pick_t"] = 0.0
		s["search_goal"] = s["pos"]
		s["death_t"] = 0.0
		s["block_t"] = 0.0
		s["detour_t"] = 0.0
		s["alert_t"] = 0.0
		s["shots"] = 0
		s["has_cover"] = false
		s["cover_phase"] = 0
		# 上局淡出过的材质复原
		var b: Dictionary = _bodies[i]
		b["fading"] = false
		b["faded"] = false
		for m in b["mats"]:
			var sm: StandardMaterial3D = m
			sm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			sm.albedo_color.a = 1.0
		_write_pose(i)


func alive_count() -> int:
	var n := 0
	for s in soldiers:
		if not s["dead"]:
			n += 1
	return n


# ================= 士兵 AI（1/60 定步） =================

func _update_soldier(i: int, dt: float, raid_active: bool) -> void:
	var s: Dictionary = soldiers[i]
	if s["dead"]:
		return   # 死亡表现（death 动画已定格，淡出）走 _tick_deaths
	# 视线/可见性复测（错峰 0.4s；非行动期一律视为丢失：大厅/靶场不索敌不开火）
	if raid_active:
		s["los_t"] = float(s["los_t"]) - dt
		if float(s["los_t"]) <= 0.0:
			s["los_t"] = LOS_RECHECK
			_retarget(s)
	else:
		s["los_ok"] = false
	var state: String = s["state"]
	var dist := _tdist(s)
	var engaged := false
	var alerted: bool = float(s["alert_t"]) > 0.0
	if alerted:
		s["alert_t"] = float(s["alert_t"]) - dt
	if float(s.get("blind_t", 0.0)) > 0.0:   # 闪光致盲倒计时（阶段 D）
		s["blind_t"] = float(s["blind_t"]) - dt
	var fire_range: float = ALERT_DIST if alerted else ENGAGE_DIST
	if state == "combat":
		if not _talive(s):
			s["has_cover"] = false
			s["tgt"] = -1
			_to_search(s)
		else:
			if s["los_ok"] and dist < fire_range:
				engaged = true
				s["lost_t"] = 0.0
				s["last_known"] = _teye(s)
			elif not (bool(s["has_cover"]) and alerted):
				# 掩体后蹲守/探身期间看不见是主动的，不算「跟丢」
				s["lost_t"] = float(s["lost_t"]) + dt
			if bool(s["has_cover"]) and alerted:
				_cover_move(s, dt)          # 跑掩体 → 掩体后 ⇄ 探身对射
			elif engaged:
				_combat_move(s, dist, dt)   # 站定/小侧移，面向玩家
			else:
				_move_toward(s, _leash(s, s["last_known"]), PATROL_SPEED * ENGAGE_SPEED_MUL, dt)
			if float(s["lost_t"]) > LOSE_TIME or (bool(s["has_cover"]) and not alerted):
				s["has_cover"] = false
				_to_search(s)
	elif state == "search":
		if s["los_ok"]:
			_to_combat(s)
			engaged = dist < fire_range
		else:
			s["search_t"] = float(s["search_t"]) - dt
			s["search_pick_t"] = float(s["search_pick_t"]) - dt
			if float(s["search_pick_t"]) <= 0.0:
				_pick_search_goal(s)
			var spd: float = PATROL_SPEED * (SEARCH_SPEED_MUL * 1.4 if alerted else SEARCH_SPEED_MUL)
			if _move_toward(s, s["search_goal"], spd, dt) \
					or float(s["search_t"]) <= 0.0:
				if alerted:
					_pick_search_goal(s)    # 警觉中搜到点不收兵，继续在附近找
				else:
					_to_patrol(s)
	else:
		if s["los_ok"]:
			_to_combat(s)
			engaged = true
		elif str(s["faction"]) == "scav":
			_scav_move(s, dt)
		else:
			_patrol_move(s, dt)
	s["engaged"] = engaged
	_step_sound(s, dt)
	_write_pose(i)
	if engaged:
		_try_fire(s, dt, dist)


func _to_combat(s: Dictionary) -> void:
	s["state"] = "combat"
	s["los_ok"] = true
	s["lost_t"] = 0.0
	s["last_known"] = _teye(s)


func _to_search(s: Dictionary) -> void:
	s["state"] = "search"
	s["engaged"] = false
	s["search_t"] = SEARCH_TIME
	s["search_pick_t"] = 0.0
	_pick_search_goal(s)


## 搜索目标点：在最后目击点附近随机游走（周期由 search_pick_t 控制），不出地图
func _pick_search_goal(s: Dictionary) -> void:
	s["search_pick_t"] = SEARCH_PICK_T
	var lk: Vector3 = s["last_known"]
	var off := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * SEARCH_WANDER
	var g := lk + off
	g.x = clampf(g.x, -MAP_EDGE, MAP_EDGE)
	g.z = clampf(g.z, -MAP_EDGE, MAP_EDGE)
	g.y = 0.0
	s["search_goal"] = _leash(s, g)


## 首领拴绳：目标点离家超过 BOSS_LEASH 就收回到拴绳圈上（首领守宝箱，不追出去）
func _leash(s: Dictionary, g: Vector3) -> Vector3:
	if str(s.get("tier", "")) != "boss":
		return g
	var home: Vector3 = s["home"]
	var off := Vector2(g.x - home.x, g.z - home.z)
	if off.length() <= HDData.BOSS_LEASH:
		return g
	off = off.normalized() * HDData.BOSS_LEASH
	return Vector3(home.x + off.x, g.y, home.z + off.y)


func _to_patrol(s: Dictionary) -> void:
	s["state"] = "patrol"
	s["engaged"] = false
	# 回最近的巡逻点接着走
	var route: Array = s["route"]
	var bi := 0
	var bd := INF
	for k in route.size():
		var wp: Vector3 = route[k]
		var d := Vector2(wp.x - s["pos"].x, wp.z - s["pos"].z).length_squared()
		if d < bd:
			bd = d
			bi = k
	s["wp"] = bi


## 受击即还击：立即（不 lerp）转向玩家并进入交战，最后目击点同步为玩家眼位
func _agro(s: Dictionary) -> void:
	_alert(s, _peye(), true)


## 警觉（2026-10 改进方案第 3 节）：受击（hurt）或听到枪声/疾跑脚步时调用。
## 立即转向威胁点、警觉 ALERT_TIME 秒（索敌/开火射程升到 120 m）、下一拍就复测
## 视线、首发反应 0.35–1.0 s；受击直接进交战，听到则去声源附近搜索。
## 离玩家 12 m 外时先找最近掩体（掩体后 ⇄ 探身对射，_cover_move）
func _alert(s: Dictionary, threat: Vector3, hurt: bool, src: int = -1, team: bool = true) -> void:
	if s["dead"]:
		return
	s["tgt"] = src   # -1 = 玩家；≥0 = 打我的那名守军/搜刮者
	if team and str(s["faction"]) == "scav":
		# 搜刮者小队：一人遇袭全队警觉（40 m 内队友去威胁点附近搜）
		for m in soldiers:
			if int(m["slot"]) == int(s["slot"]) or m["dead"] or str(m["faction"]) != "scav" \
					or int(m["squad"]) != int(s["squad"]):
				continue
			if Vector2(m["pos"].x - s["pos"].x, m["pos"].z - s["pos"].z).length() < 40.0:
				_alert(m, threat, false, src, false)
	var fresh: bool = float(s["alert_t"]) <= 0.0
	s["alert_t"] = ALERT_TIME
	s["last_known"] = threat
	s["yaw"] = atan2(threat.x - s["pos"].x, threat.z - s["pos"].z)
	s["los_t"] = 0.0
	s["fire_cd"] = minf(float(s["fire_cd"]), randf_range(REACT_MIN, REACT_MAX) * float(_tier(s)["react"]))
	if hurt:
		s["state"] = "combat"
		s["los_ok"] = true
		s["lost_t"] = 0.0
	elif str(s["state"]) != "combat":
		s["state"] = "search"
		s["search_t"] = SEARCH_TIME
		s["search_pick_t"] = SEARCH_PICK_T
		s["search_goal"] = Vector3(threat.x, 0.0, threat.z)
	if fresh or not bool(s["has_cover"]):
		var d := Vector2(threat.x - s["pos"].x, threat.z - s["pos"].z).length()
		s["has_cover"] = d > COVER_MIN_DIST and _find_cover(s, threat)


## 玩家开枪：SHOT_HEAR_R 内的活兵全部警觉（声源带 ±3 m 误差——听声辨位不是透视）
func hear_shot(src: Vector3, radius: float = SHOT_HEAR_R) -> void:
	for s in soldiers:
		if s["dead"]:
			continue
		var d := Vector2(src.x - s["pos"].x, src.z - s["pos"].z).length()
		if d > radius:
			continue
		if str(s["state"]) == "combat" and bool(s["los_ok"]):
			s["alert_t"] = ALERT_TIME   # 已在对射：只续警觉
			continue
		var err := Vector3(randf_range(-3.0, 3.0), 0.0, randf_range(-3.0, 3.0)) \
				* clampf(d / radius, 0.2, 1.0)
		_alert(s, src + err, false)


## 子弹破空：玩家子弹从身边 BULLET_SNAP_R 内飞过（未被墙挡）——60 m 外听不见
## 枪声，但近失弹的破空声一定听得见，同样警觉。威胁点照 _dir_guess：听见了枪声
## （≤ hear_r）= 射手位置；只听见破空 = 只知来弹方向的估点（不透视射手）
const BULLET_SNAP_R := 4.0

func hear_bullet(from: Vector3, dir: Vector3, hear_r: float = SHOT_HEAR_R) -> void:
	var d := dir.normalized()
	for s in soldiers:
		if s["dead"]:
			continue
		var c: Vector3 = s["pos"] + Vector3(0, 1.2, 0)
		var t := (c - from).dot(d)
		if t < 1.0 or t > ALERT_DIST:
			continue
		if (c - from - d * t).length() > BULLET_SNAP_R:
			continue
		if _world.wall_hit(from, d, t) < t - 0.5:
			continue   # 子弹先打在墙上了
		if str(s["state"]) == "combat" and bool(s["los_ok"]):
			s["alert_t"] = ALERT_TIME
			continue
		_alert(s, _dir_guess(s, from, hear_r), false)


## 玩家疾跑脚步：SPRINT_HEAR_R 内巡逻中的兵听见 → 警觉转身搜过来
func _hear_sprint() -> void:
	if _player == null or not _player_alive() or not _player_sprinting():
		return
	var pp: Vector3 = _ppos()
	for s in soldiers:
		if s["dead"] or str(s["state"]) != "patrol":
			continue
		if Vector2(pp.x - s["pos"].x, pp.z - s["pos"].z).length() <= SPRINT_HEAR_R:
			_alert(s, pp + Vector3(0, EYE_H, 0), false)


## 找掩体：COVER_SEARCH_R 内高 ≥1.2 m 的障碍，取「威胁点 → 障碍」延长线背面的
## 点（掩体点），要求该点胸口高度对威胁点视线被挡、点位不在障碍里；同时给出
## 探身点（障碍侧沿外 0.6 m，视线须通）。长墙不躲中间，躲在离边沿 0.9 m 处，
## 探身只横跨 1.8 m。没找到返回 false（照旧站桩/侧移对射）
func _find_cover(s: Dictionary, threat: Vector3) -> bool:
	var sp := Vector2(s["pos"].x, s["pos"].z)
	var tp := Vector2(threat.x, threat.z)
	var best_d := COVER_SEARCH_R
	var found := false
	for ob in _world.obstacles:
		if float(ob.get("top", 3.0)) < COVER_MIN_TOP or float(ob.get("bot", 0.0)) > 0.3:
			continue
		var hx := float(ob["hx"])
		var hz := float(ob["hz"])
		var c := Vector2(float(ob["cx"]), float(ob["cz"]))
		if c.distance_to(sp) > COVER_SEARCH_R + maxf(hx, hz):
			continue
		var away := (c - tp)
		if away.length() < 1.0:
			continue
		away = away.normalized()
		var lat := Vector2(-away.y, away.x)
		var ext := absf(away.x) * hx + absf(away.y) * hz
		var lat_ext := absf(lat.x) * hx + absf(lat.y) * hz
		for side in [1.0, -1.0]:
			var cp: Vector2
			var pk: Vector2
			if lat_ext > 1.5:
				cp = c + away * (ext + 0.7) + lat * side * (lat_ext - 0.9)
				pk = cp + lat * side * 1.8
			else:
				cp = c + away * (ext + 0.7)
				pk = cp + lat * side * (lat_ext + 0.7)
			var d := cp.distance_to(sp)
			if d >= best_d:
				continue
			if _push_out(cp, MOVE_R).distance_to(cp) > 0.05 or _push_out(pk, MOVE_R).distance_to(pk) > 0.05:
				continue
			var cy := _ground_y(cp.x, cp.y)
			if not _blocked(threat, Vector3(cp.x, cy + CHEST_Y, cp.y)):
				continue   # 躲在这儿还是被看见：不算掩体
			var py := _ground_y(pk.x, pk.y)
			if _blocked(Vector3(pk.x, py + EYE_H, pk.y), threat):
				continue   # 探身也看不见威胁点：这一侧没法对射
			best_d = d
			found = true
			s["cover"] = Vector3(cp.x, cy, cp.y)
			s["peek"] = Vector3(pk.x, py, pk.y)
	if found:
		s["cover_phase"] = 0
		s["cover_t"] = 0.0
	return found


## 掩体战术：0 跑向掩体（跑动中有视线照样开火压制）→ 1 掩体后蹲守 0.8–1.6 s →
## 2 探身对射 1.8–3.0 s → 回 1 …；全程面朝玩家
func _cover_move(s: Dictionary, dt: float) -> void:
	var to_p: Vector3 = _tpos(s) - s["pos"]
	var face := Vector2(to_p.x, to_p.z)
	face = face / maxf(face.length(), 0.01)
	var phase := int(s["cover_phase"])
	var goal: Vector3 = s["peek"] if phase == 2 else s["cover"]
	var to: Vector3 = goal - s["pos"]
	var d := Vector2(to.x, to.z).length()
	if d > 0.35:
		var spd: float = RUN_SPEED if phase == 0 else PATROL_SPEED * 0.6
		_apply_move(s, Vector2(to.x, to.z) / d, face, spd, dt)
		return
	s["moving"] = false
	_apply_move(s, Vector2.ZERO, face, 0.0, dt)
	s["cover_t"] = float(s["cover_t"]) - dt
	if phase == 0:
		s["cover_phase"] = 1
		s["cover_t"] = randf_range(0.8, 1.6)
	elif float(s["cover_t"]) <= 0.0:
		s["cover_phase"] = 2 if phase == 1 else 1
		s["cover_t"] = randf_range(1.8, 3.0) if phase == 1 else randf_range(0.8, 1.6)


## 敌人脚步（3D 音源，22 m 内可闻）：移动中按速度踩点，跑动更密
func _step_sound(s: Dictionary, dt: float) -> void:
	if not bool(s["moving"]) or _audio == null or not _audio.has_method("play_step_3d"):
		return
	s["step_t"] = float(s["step_t"]) - dt
	if float(s["step_t"]) > 0.0:
		return
	var running: bool = bool(s["has_cover"]) and int(s["cover_phase"]) == 0
	s["step_t"] = 0.32 if running else 0.5
	if _pdist(s) <= STEP_HEAR_R:
		_audio.play_step_3d(s["pos"], running)


## 索敌：视距（巡逻 55 / 进战 70）+ 视锥 110° + wall_hit 未挡
func _can_see_player(s: Dictionary) -> bool:
	if not _player_alive():
		return false
	var se: Vector3 = s["pos"] + Vector3(0, EYE_H, 0)
	var pe: Vector3 = _peye()
	var to: Vector3 = pe - se
	var dist := Vector2(to.x, to.z).length()
	if float(s.get("blind_t", 0.0)) > 0.0:
		return false   # 闪光致盲（阶段 D）：致盲期谁也看不见
	var vd: float = ENGAGE_DIST if str(s["state"]) == "combat" else view_dist()
	if float(s["alert_t"]) > 0.0:
		vd = ALERT_DIST   # 警觉中：120 m 内看得见就打
	if dist > vd:
		return false
	if dist > 0.5:   # 视锥：面朝基 (sin yaw, cos yaw)，背身 110° 外看不见
		var dir2 := Vector2(to.x, to.z) / dist
		var fwd := Vector2(sin(float(s["yaw"])), cos(float(s["yaw"])))
		if fwd.dot(dir2) < FOV_COS:
			return false
	return not _blocked(se, pe)


## 巡逻：沿巡逻点环形走
func _patrol_move(s: Dictionary, dt: float) -> void:
	var route: Array = s["route"]
	if route.is_empty():
		s["moving"] = false
		return
	var wi := int(s["wp"]) % route.size()
	if _move_toward(s, route[wi], PATROL_SPEED, dt):
		s["wp"] = (wi + 1) % route.size()


## 交战走位：近距小侧移 / 远距站定（契约：站定/小侧移），始终面向玩家
func _combat_move(s: Dictionary, dist: float, dt: float) -> void:
	var to_p: Vector3 = _tpos(s) - s["pos"]
	var tdir := Vector2(to_p.x, to_p.z) / maxf(Vector2(to_p.x, to_p.z).length(), 0.01)
	var move := Vector2.ZERO
	if dist < 22.0:
		s["strafe_t"] = float(s["strafe_t"]) - dt
		if float(s["strafe_t"]) <= 0.0:
			s["strafe_t"] = randf_range(1.5, 3.5)
			s["strafe_dir"] = -float(s["strafe_dir"])
		move = Vector2(-tdir.y, tdir.x) * float(s["strafe_dir"])
	_apply_move(s, move, tdir, PATROL_SPEED * ENGAGE_SPEED_MUL, dt)


## 朝目标点走（XZ），到点返回 true
func _move_toward(s: Dictionary, goal: Vector3, speed: float, dt: float) -> bool:
	var to: Vector3 = goal - s["pos"]
	var d := Vector2(to.x, to.z).length()
	if d < 1.2:
		s["moving"] = false
		return true
	var dir2 := Vector2(to.x, to.z) / d
	_apply_move(s, dir2, dir2, speed, dt)
	return false


## 移动执行（battlefield._apply_move 同款）：同队推挤 + 卡墙绕行 + 障碍推出 + 贴地
func _apply_move(s: Dictionary, move: Vector2, face: Vector2, speed: float, dt: float) -> void:
	var vel := move * speed
	# 同队间隔（全场一伙，防止叠成一坨）
	var sp := Vector2(s["pos"].x, s["pos"].z)
	for o in soldiers:
		if o["dead"] or o["slot"] == s["slot"]:
			continue
		var dv: Vector2 = sp - Vector2(o["pos"].x, o["pos"].z)
		var d := dv.length()
		if d > 0.01 and d < SEP_DIST:
			vel += dv / d * (SEP_DIST - d) * SEP_PUSH
	# 绕行：被墙挡住时沿垂直方向横移一阵
	if float(s["detour_t"]) > 0.0:
		s["detour_t"] = float(s["detour_t"]) - dt
		vel = Vector2(s["detour_dir"]) * speed
	var want_step := vel.length() * dt
	var np := sp + vel * dt
	np.x = clampf(np.x, -MAP_EDGE, MAP_EDGE)
	np.y = clampf(np.y, -MAP_EDGE, MAP_EDGE)
	np = _push_out(np, MOVE_R)
	# 卡墙判定：想走却只走出不到 30%，累计 0.4s 就开始绕（battlefield.gd:571-581）
	if want_step > 0.02 and np.distance_to(sp) < want_step * 0.3:
		s["block_t"] = float(s["block_t"]) + dt
		if float(s["block_t"]) > 0.4 and float(s["detour_t"]) <= 0.0:
			s["block_t"] = 0.0
			var side := 1.0 if randf() < 0.5 else -1.0
			s["detour_dir"] = Vector2(-move.y, move.x).normalized() * side \
					if move.length_squared() > 0.01 else Vector2(side, 0)
			s["detour_t"] = randf_range(0.8, 1.6)
	else:
		s["block_t"] = maxf(0.0, float(s["block_t"]) - dt)
	s["pos"] = Vector3(np.x, _ground_y(np.x, np.y), np.y)
	s["moving"] = move.length_squared() > 0.01
	if face.length_squared() > 0.0001:
		var want := atan2(face.x, face.y)
		s["yaw"] = lerp_angle(float(s["yaw"]), want, 1.0 - exp(-10.0 * dt))


## 圆（半径 r）从障碍物中推出（onfoot.push_out 同款；HDWorld 障碍为轴对齐 {cx,cz,hx,hz,top,bot}）
func _push_out(np: Vector2, r: float) -> Vector2:
	for ob in _world.obstacles_near(np.x, np.y):
		if ob.has("top") and 0.0 > float(ob["top"]) - 1.0:
			continue
		if ob.has("bot") and 1.6 < float(ob["bot"]):
			continue
		var cx: float = float(ob["cx"])
		var cz: float = float(ob["cz"])
		var dx: float = np.x - cx
		var dz: float = np.y - cz
		var px: float = float(ob["hx"]) + r - absf(dx)
		var pz: float = float(ob["hz"]) + r - absf(dz)
		if px > 0.0 and pz > 0.0:
			if px < pz:
				np.x = cx + signf(dx) * (float(ob["hx"]) + r)
			else:
				np.y = cz + signf(dz) * (float(ob["hz"]) + r)
	return np


# ================= 开火：点射 + 距离精度衰减 =================

func _try_fire(s: Dictionary, dt: float, dist: float) -> void:
	s["fire_cd"] = float(s["fire_cd"]) - dt
	if float(s["fire_cd"]) > 0.0:
		return
	if float(s["reload_t"]) > 0.0:
		s["reload_t"] = float(s["reload_t"]) - dt
		return
	if int(s["mag"]) <= 0:
		s["reload_t"] = RELOAD_T
		s["mag"] = MAG_SIZE
		return
	if int(s["burst"]) <= 0:
		s["burst"] = randi_range(BURST_MIN, BURST_MAX)
	s["burst"] = int(s["burst"]) - 1
	s["mag"] = int(s["mag"]) - 1
	var td := _tier(s)
	s["fire_cd"] = FIRE_CD if int(s["burst"]) > 0 \
			else randf_range(BURST_PAUSE_MIN, BURST_PAUSE_MAX) * float(td["pause"])
	# 弹道：from = pos+(0,1.5,0)，朝玩家胸口 + 散布抖动（基础 0.03 + 距离/60×0.05，疾跑 ×1.4）
	# 胸位随姿态：趴下（2026-12-27 姿态系统）胸口贴地 → 瞄准点下移 0.45——
	# 远距离弹道从趴姿头顶掠过（趴下 = 真实的被弹率下降）
	var eye: Vector3 = s["pos"] + Vector3(0, EYE_H, 0)
	var tgt := int(s["tgt"])
	var chest_y := 0.45 if (_player != null and bool(_player.get("proning"))) \
			else CHEST_Y
	var aim: Vector3 = _tpos(s) + Vector3(0, chest_y, 0)
	var dir: Vector3 = (aim - eye).normalized()
	var spread: float = (SPREAD_BASE + minf(dist, SPREAD_CAP_DIST) * SPREAD_PER_M) * float(td["spread"])
	if tgt < 0 and _player_sprinting():
		spread *= SPRINT_SPREAD_MUL
	dir = (dir + Vector3(randf() - 0.5, (randf() - 0.5) * 0.5, randf() - 0.5) * spread).normalized()
	# 命中判定：射程内 + 未被墙挡 + 射线与玩家命中球（r=0.5 @ 胸口）相交。
	# 翻滚闪避帧（2026-12-27 翻滚技能）：玩家翻滚中敌弹全 miss——曳光从身边
	# 掠过（hit=false 走 miss 曳光），不进 player_hit
	var pc: Vector3 = aim
	var hit := false
	var rng: float = ALERT_DIST if float(s["alert_t"]) > 0.0 else ENGAGE_DIST
	var end_d: float = rng
	var t: float = (pc - eye).dot(dir)
	var dodge_shot: bool = tgt < 0 and _player != null \
			and bool(_player.get("rolling"))
	if t > 0.5 and t < rng and (pc - eye - dir * t).length() < HIT_R:
		var wd: float = _world.wall_hit(eye, dir, t - 0.2)
		if wd >= t - 0.2 and not dodge_shot:
			hit = true
			end_d = t
	if not hit:
		var wd2: float = _world.wall_hit(eye, dir, end_d)
		if wd2 < end_d:
			end_d = wd2
	var muzzle: Vector3 = s["pos"] + Basis(Vector3.UP, float(s["yaw"])) \
			* (MUZZLE_LOCAL * SOLDIER_SCALE)
	_tracers.spawn(muzzle, eye + dir * end_d, hit)
	s["shots"] = int(s["shots"]) + 1
	# 敌人枪声走 3D 音源（距离衰减 + 左右方位 + 远处闷）；老接口兜底
	if _audio.has_method("play_shot_3d"):
		_audio.play_shot_3d("rifle", muzzle)
	else:
		_audio.play_shot("rifle")
	if hit:
		# 伤害 = rifle 20 × 0.45 × 距离衰减（贴脸 1.0 → 120 m 0.6）
		var fade: float = 1.0 - 0.4 * clampf(dist / ALERT_DIST, 0.0, 1.0)
		var dmg: float = RIFLE_DMG * AI_DMG_MUL * fade * float(td["dmg"])
		if tgt >= 0:
			_npc_hit(tgt, dmg * HDData.NPC_DMG_MUL, int(s["slot"]))
		else:
			player_hit.emit(dmg, eye, int(td.get("pen", HDData.ENEMY_GUN_PEN)))


# ================= 渲染：士兵模型（骨骼动画 / 胶囊兜底） =================

## 单兵模型槽：GLB 实例化（scale = SOLDIER_SCALE）；材质逐兵 duplicate 上敌军赭红——
## 死亡淡出只影响自己（网页版每兵独立加载 GLB 的材质天然隔离，这里用 duplicate 等价）
func _make_body(scene: PackedScene, tier: String = "regular", variant := -1) -> Dictionary:
	var node: Node3D
	var ap: AnimationPlayer = null
	var mi: MeshInstance3D = null
	if scene != null:
		node = scene.instantiate()
		node.scale = Vector3.ONE * SOLDIER_SCALE
		var apl: Array = node.find_children("*", "AnimationPlayer", true, false)
		if not apl.is_empty():
			ap = apl[0]
		var mil: Array = node.find_children("*", "MeshInstance3D", true, false)
		if not mil.is_empty():
			mi = mil[0]
	else:
		node = Node3D.new()
	if mi == null:
		mi = MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.28
		cap.height = 1.75
		mi.mesh = cap
		mi.position = Vector3(0, 0.875, 0)
		node.add_child(mi)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if tier == "boss":
		node.scale *= BOSS_BODY_SCALE   # 首领身形略大（命中球不变，纯辨识）
	node.visible = false
	add_child(node)
	var mats: Array = []
	if ap != null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
		var src: Mesh = mi.mesh
		for si in src.get_surface_count():
			var m: Material = src.surface_get_material(si)
			if m is StandardMaterial3D:
				var t: StandardMaterial3D = m.duplicate()
				var hd := t.albedo_texture != null and t.normal_enabled
				if t.resource_name == "Uniform":
					if tier == "regular" and variant >= 0:
						# 常规兵 5 套军装色（克隆军团定案修复）：slot%5 确定分配
						var uv: Dictionary = UNIFORM_VARIANTS[variant % UNIFORM_VARIANTS.size()]
						t.albedo_color = uv["uniform"]
					else:
						t.albedo_color = TIER_UNIFORM.get(tier, UNIFORM_COL_HD if hd else UNIFORM_COL)
					_emissive(t)   # 远景可见性：暖雾里赭红会隐身，微自发光提对比
				elif t.resource_name == "Gear":
					if tier == "regular" and variant >= 0:
						var gv: Dictionary = UNIFORM_VARIANTS[variant % UNIFORM_VARIANTS.size()]
						t.albedo_color = gv["gear"]
					else:
						t.albedo_color = TIER_GEAR.get(tier, GEAR_COL_HD if hd else GEAR_COL)
					_emissive(t)
				mi.set_surface_override_material(si, t)
				mats.append(t)
	if mats.is_empty():
		# 胶囊人替身：整体赭红
		var fb := StandardMaterial3D.new()
		fb.albedo_color = TIER_UNIFORM.get(tier, UNIFORM_COL)
		_emissive(fb)
		mi.material_override = fb
		mats.append(fb)
	return {"node": node, "ap": ap, "mesh": mi, "mats": mats, "anim": "",
			"fading": false, "faded": false, "lod_on": true}


## 军装/装具微自发光（UNIFORM_EMISSION）：远景把人形从雾与暗部里提出来；
## emission 跟随 albedo 同色，只加能量不加色相（问题②，宁少勿假）
func _emissive(m: StandardMaterial3D) -> void:
	m.emission_enabled = true
	m.emission = m.albedo_color
	# 写实士兵（带布料贴图）自发光减到 1/3：实拍天空 + 全局光下已足够醒目，
	# 原 0.18 会把织纹压平成一块发光的纯色
	m.emission_energy_multiplier = UNIFORM_EMISSION * (0.22 if m.albedo_texture != null else 1.0)


## 同步模型位置朝向 + 按状态切动画：death / 移动交火 walk / 移动 run / 原地交火 aim / idle
## LOD 三连定案史（2026-12-13~15）：①10 月性能优化 >40m 直接隐藏——12 月
## 用户「40m 外看不见人」推翻；②Tier2 保持可见+姿态冻结（speed_scale=0）
## ——用户「无法辨认（是）真人」推翻（节流/冻结把写实士兵做成木偶）；
## ③**终案=全兵可见+全速动画**：实测 HD_LOD_FULL 旁路节流后 42 兵 60.0 帧
## = 节流版 60.0 帧完全相同——节流零收益，十月「31 兵 19.5 帧」灾难在
## 两个月优化后（静态合批 590-740DC/vm 独立视口/阴影降档）不复现；
## 60 ≥ 55 红线达标，真人观感优先。fps_lod.gd 探针背书。

func _write_pose(i: int) -> void:
	var s: Dictionary = soldiers[i]
	var b: Dictionary = _bodies[i]
	var node: Node3D = b["node"]
	if bool(s.get("gone", false)):
		node.visible = false   # 未激活的预留槽 / 已撤离的搜刮者
		return
	node.visible = true
	node.position = s["pos"]
	node.rotation = Vector3(0, float(s["yaw"]), 0)
	var want := "idle"
	if s["dead"]:
		want = "death"
	elif s["moving"]:
		want = "walk" if s["engaged"] else "run"
	elif s["engaged"]:
		want = "aim"
	var ap: AnimationPlayer = b["ap"]
	if ap == null:   # 胶囊人替身：阵亡放倒
		node.rotation.x = PI * 0.5 if s["dead"] else 0.0
		return
	if want != b["anim"]:
		b["anim"] = want
		ap.play(want, 0.18)
	ap.speed_scale = PATROL_SPEED / 6.5 if want == "run" else 1.0


## 死亡表现：倒地 8s 后材质透明渐隐，隐没后不再出现（不重生）
func _tick_deaths(dt: float) -> void:
	for i in soldiers.size():
		var s: Dictionary = soldiers[i]
		if not s["dead"]:
			continue
		s["death_t"] = float(s["death_t"]) + dt
		var b: Dictionary = _bodies[i]
		if bool(b["faded"]) or float(s["death_t"]) < DEATH_HOLD:
			continue
		var k: float = clampf((float(s["death_t"]) - DEATH_HOLD) / FADE_TIME, 0.0, 1.0)
		if k >= 1.0:
			b["faded"] = true
			var node: Node3D = b["node"]
			node.visible = false
			continue
		if not bool(b["fading"]):
			b["fading"] = true
			for m in b["mats"]:
				var sm0: StandardMaterial3D = m
				sm0.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		for m in b["mats"]:
			var sm: StandardMaterial3D = m
			sm.albedo_color.a = 1.0 - k


# ================= 第四阶段：三方混战 / 搜刮者 / 空投增援 =================

## main 装配 loot 后注入（搜刮者抢箱子要用）
func set_loot(loot) -> void:
	_loot = loot
	_nav = NavGrid.new()
	_nav.build(_world)


## 当前目标位置 / 眼位 / 水平距离 / 存活：tgt -1 = 玩家，≥0 = 另一名士兵
func _tpos(s: Dictionary) -> Vector3:
	var t := int(s.get("tgt", -1))
	if t >= 0 and t < soldiers.size():
		return soldiers[t]["pos"]
	return _ppos()


func _teye(s: Dictionary) -> Vector3:
	var t := int(s.get("tgt", -1))
	if t >= 0 and t < soldiers.size():
		return soldiers[t]["pos"] + Vector3(0, EYE_H, 0)
	return _peye()


func _tdist(s: Dictionary) -> float:
	var tp := _tpos(s)
	return Vector2(tp.x - s["pos"].x, tp.z - s["pos"].z).length()


func _talive(s: Dictionary) -> bool:
	var t := int(s.get("tgt", -1))
	if t >= 0 and t < soldiers.size():
		return not soldiers[t]["dead"]
	return _player_alive()


## 视线复测：玩家优先；看不见玩家时（场上有搜刮者）找视野里最近的敌对士兵
func _retarget(s: Dictionary) -> void:
	if _can_see_player(s):
		s["tgt"] = -1
		s["los_ok"] = true
		return
	if _foes_on:
		var o := _find_foe(s)
		if o >= 0:
			s["tgt"] = o
			s["los_ok"] = true
			return
	s["los_ok"] = false


## 敌对阵营（守军 ⇄ 搜刮者）里视距 + 视锥 + 无遮挡的最近一名；没有返回 -1
func _find_foe(s: Dictionary) -> int:
	var fac := str(s["faction"])
	var se: Vector3 = s["pos"] + Vector3(0, EYE_H, 0)
	var bd: float = ALERT_DIST if float(s["alert_t"]) > 0.0 else view_dist()
	var fwd := Vector2(sin(float(s["yaw"])), cos(float(s["yaw"])))
	var best := -1
	for j in soldiers.size():
		var o: Dictionary = soldiers[j]
		if o["dead"] or str(o["faction"]) == fac:
			continue
		var to: Vector3 = o["pos"] - s["pos"]
		var d := Vector2(to.x, to.z).length()
		if d >= bd:
			continue
		if d > 0.5 and fwd.dot(Vector2(to.x, to.z) / d) < FOV_COS:
			continue
		if _blocked(se, o["pos"] + Vector3(0, EYE_H, 0)):
			continue
		bd = d
		best = j
	return best


## 预留槽休眠：不参与 AI/命中/渲染（dead 让全部循环跳过，gone 让 reset 不复活）
func _deactivate(s: Dictionary) -> void:
	s["dead"] = true
	s["gone"] = true
	s["state"] = "dead"
	s["moving"] = false
	s["engaged"] = false
	var i := int(s["slot"])
	if i >= 0 and i < _bodies.size():
		var b: Dictionary = _bodies[i]
		b["faded"] = true
		(b["node"] as Node3D).visible = false


## 预留槽上场：满血满甲站在 at（路线 route），材质复原
func _activate(i: int, at: Vector3, route: Array) -> void:
	var s: Dictionary = soldiers[i]
	var p := Vector3(at.x, _ground_y(at.x, at.z), at.z)
	var pp := _push_out(Vector2(p.x, p.z), MOVE_R)
	p = Vector3(pp.x, p.y, pp.y)
	s["pos"] = p
	s["home"] = route[0] if not route.is_empty() else p
	s["route"] = route
	s["wp"] = 0
	s["hp"] = float(_tier(s)["hp"])
	s["armor"] = float(_tier(s)["armor"])
	s["dead"] = false
	s["gone"] = false
	s["state"] = "patrol"
	s["tgt"] = -1
	s["alert_t"] = 0.0
	s["los_ok"] = false
	s["lost_t"] = 0.0
	s["has_cover"] = false
	s["cover_phase"] = 0
	s["mag"] = MAG_SIZE
	s["reload_t"] = 0.0
	s["death_t"] = 0.0
	s["loot"] = []
	s["picks"] = 0
	s["task"] = ""
	s["goal_c"] = -1
	s["goal_t"] = 0.0
	s["loot_t"] = 0.0
	s["skip"] = []
	s["prog_d"] = INF
	s["prog_t"] = 0.0
	s["stuck_n"] = 0
	s["path"] = PackedVector3Array()
	s["pi"] = 0
	s["path_goal"] = Vector3(INF, 0, INF)
	s["replan_t"] = 0.0
	var b: Dictionary = _bodies[i]
	b["fading"] = false
	b["faded"] = false
	for m in b["mats"]:
		var sm: StandardMaterial3D = m
		sm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		sm.albedo_color.a = 1.0
	_write_pose(i)


## 开局放搜刮者：每队一个出生点（避开玩家出生点，最远的优先），队员围着队长站开
## ——出生点表按图分支（dam 五点 / space 图缘荒野五点）
func spawn_scavs(avoid: Vector3) -> void:
	var pts: Array = HDData.SPAWN_POINTS
	if _world != null and _world.has_method("spawn_points"):
		pts = _world.spawn_points()
	pts = pts.duplicate()
	pts.sort_custom(func(a, b): return Vector2(a.x - avoid.x, a.z - avoid.z).length() \
			> Vector2(b.x - avoid.x, b.z - avoid.z).length())
	for i in soldiers.size():
		var s: Dictionary = soldiers[i]
		if str(s.get("reserve", "")) != "scav":
			continue
		var q := int(s["squad"])
		var sp: Vector3 = pts[q % pts.size()]
		var k := int(s["squad_k"])
		var at := sp + Vector3(float(k % 2) * 2.5 - 1.2, 0.0, float(k) * 2.0 - 2.0)
		_activate(i, at, [at])
		s["task"] = "loot"
		s["pick_goal"] = randi_range(HDData.SCAV_PICKS[0], HDData.SCAV_PICKS[1])
		s["yaw"] = atan2(-sp.x, -sp.z)   # 面朝地图中心


## 空投增援：预留守军从落点外 REINFORCE_DIST 处进场，警觉跑向落点、之后绕箱巡逻；
## 落点附近的守军也赶过去
func call_reinforcements(at: Vector3) -> void:
	var a0 := randf() * TAU
	var n := 0
	for i in soldiers.size():
		var s: Dictionary = soldiers[i]
		if str(s.get("reserve", "")) != "reinforce":
			continue
		var ang := a0 + float(n) * 0.35
		var from := at + Vector3(cos(ang), 0.0, sin(ang)) * HDData.REINFORCE_DIST
		from.x = clampf(from.x, -HDWorld.BOUND + 2.0, HDWorld.BOUND - 2.0)
		from.z = clampf(from.z, -HDWorld.BOUND + 2.0, HDWorld.BOUND - 2.0)
		var ring: Array = []
		for k in 3:
			var ra := a0 + float(n) * 2.1 + float(k) * TAU / 3.0
			ring.append(at + Vector3(cos(ra), 0.0, sin(ra)) * 6.0)
		_activate(i, from, ring)
		s["yaw"] = atan2(at.x - from.x, at.z - from.z)
		_alert(s, at + Vector3(0, EYE_H, 0), false)
		n += 1
	for s in soldiers:
		if s["dead"] or s.has("reserve") or str(s["tier"]) == "boss":
			continue
		if Vector2(s["pos"].x - at.x, s["pos"].z - at.z).length() < HDData.AIRDROP_ALERT_R \
				and str(s["state"]) == "patrol":
			_alert(s, at + Vector3(0, EYE_H, 0), false)


## 搜刮者小队队长（同队第一个活着的）；全灭返回 -1
func _squad_leader(q: int) -> int:
	for i in soldiers.size():
		var s: Dictionary = soldiers[i]
		if not s["dead"] and str(s["faction"]) == "scav" and int(s["squad"]) == q:
			return i
	return -1


func _squad_alive(q: int) -> int:
	var n := 0
	for s in soldiers:
		if not s["dead"] and str(s["faction"]) == "scav" and int(s["squad"]) == q:
			n += 1
	return n


## 搜刮者非交战行动：队长去搜箱 / 撤离，队员跟在队长身后两侧
func _scav_move(s: Dictionary, dt: float) -> void:
	var li := _squad_leader(int(s["squad"]))
	if li >= 0 and li != int(s["slot"]):
		var ld: Dictionary = soldiers[li]
		var side := -1.0 if int(s["squad_k"]) % 2 == 0 else 1.0
		var goal: Vector3 = ld["pos"] + Basis(Vector3.UP, float(ld["yaw"])) * Vector3(side * 2.2, 0.0, -2.6)
		if Vector2(goal.x - s["pos"].x, goal.z - s["pos"].z).length() > 1.6:
			_nav_toward(s, goal, PATROL_SPEED * 1.3, dt)
		else:
			s["moving"] = false
			s["yaw"] = lerp_angle(float(s["yaw"]), float(ld["yaw"]) + side * 0.9, minf(dt * 3.0, 1.0))
		return
	var alive_n := _squad_alive(int(s["squad"]))
	var carry := (s["loot"] as Array).size()
	if str(s["task"]) == "loot" and (_clock >= HDData.SCAV_EXFIL_T or _loot == null \
			or (alive_n <= 1 and carry >= 1) or (alive_n < HDData.SCAV_SIZE and carry >= 2)):
		s["task"] = "exfil"   # 到点 / 减员且有货：见好就收
	if str(s["task"]) == "exfil":
		# 往一个撤离点反复卡路（≥4 次绕行）就换另一个
		var ep := _nearest_exfil(s["pos"], int(s["stuck_n"]) >= 4)
		if _nav_toward(s, ep, PATROL_SPEED * 1.2, dt):
			_scav_extract(int(s["squad"]))
		return
	var ci := int(s["goal_c"])
	if ci < 0 or bool(_loot._containers[ci]["searched"]):
		ci = _pick_container(s)
		s["goal_c"] = ci
		s["goal_t"] = 0.0
		s["loot_t"] = 0.0
		s["prog_d"] = INF
		s["stuck_n"] = 0
		if ci < 0:
			s["task"] = "exfil"
			return
	var c: Dictionary = _loot._containers[ci]
	var cp: Vector3 = c["pos"]
	s["goal_t"] = float(s["goal_t"]) + dt
	if Vector2(cp.x - s["pos"].x, cp.z - s["pos"].z).length() > 1.9:
		if float(s["goal_t"]) > HDData.SCAV_STUCK_T or int(s["stuck_n"]) >= 3:
			(s["skip"] as Array).append(ci)   # 走不过去（没有寻路）：换一个
			s["goal_c"] = -1
			return
		_nav_toward(s, cp, PATROL_SPEED * 1.15, dt)
		return
	s["moving"] = false
	s["yaw"] = atan2(cp.x - s["pos"].x, cp.z - s["pos"].z)
	s["loot_t"] = float(s["loot_t"]) + dt
	var need: float = HDData.SCAV_SEARCH_T * (2.0 if str(c["cls"]) in ["safe", "airdrop"] else 1.0)
	if float(s["loot_t"]) >= need:
		var it: Dictionary = _loot.npc_take(ci)
		if not it.is_empty():
			(s["loot"] as Array).append(it)
			s["picks"] = int(s["picks"]) + 1
		s["goal_c"] = -1
		if int(s["picks"]) >= int(s["pick_goal"]):
			s["task"] = "exfil"


## 搜刮者挑箱子：最近的未搜容器（不碰首领保险柜；空投箱优先——和玩家抢空投）
func _pick_container(s: Dictionary) -> int:
	var best := -1
	var bd := INF
	var skip: Array = s["skip"]
	for ci in _loot._containers.size():
		var c: Dictionary = _loot._containers[ci]
		if bool(c["searched"]) or str(c["cls"]) == "vault" or ci in skip:
			continue
		var cp: Vector3 = c["pos"]
		if _nav != null and not _nav.reachable(s["pos"], cp):
			continue   # 封闭院落/楼里走不到的箱子：不去
		var d := Vector2(cp.x - s["pos"].x, cp.z - s["pos"].z).length()
		if str(c["cls"]) == "airdrop":
			d *= 0.3
		# 先搜外围（中心/坝区守军密集，像真人一样先在外圈攒一点再往里摸）
		d += float(SCAV_ZONE_COST.get(str(_world.zone_at(cp.x, cp.z)), 0.0)) \
				* maxf(0.0, 1.0 - float(s["picks"]) * 0.3)
		# 别和另一支队抢同一个箱子
		for o in soldiers:
			if int(o["slot"]) != int(s["slot"]) and not o["dead"] and str(o["faction"]) == "scav" \
					and int(o["goal_c"]) == ci:
				d += 200.0
		if d < bd:
			bd = d
			best = ci
	return best


## 最近的撤离点（alt=true 取第二近：最近那个走不过去时换路）
func _nearest_exfil(p: Vector3, alt: bool = false) -> Vector3:
	var pts: Array = exfil_points.duplicate()
	pts.sort_custom(func(a, b): return Vector2(a.x - p.x, a.z - p.z).length() \
			< Vector2(b.x - p.x, b.z - p.z).length())
	return pts[1] if alt and pts.size() > 1 else pts[0]


## 寻路走向（AStarGrid2D，绕开围墙大院）：目标挪动 >2.5 m 才重算（≤1 次/秒）；
## 5 s 没向目标靠近 1 m = 卡住 → 从当前位置重算并累计 stuck_n。到点返回 true
func _nav_toward(s: Dictionary, goal: Vector3, speed: float, dt: float) -> bool:
	var d := Vector2(goal.x - s["pos"].x, goal.z - s["pos"].z).length()
	if d < 1.2:
		s["moving"] = false
		return true
	if _nav == null:
		return _move_toward(s, goal, speed, dt)
	s["replan_t"] = float(s["replan_t"]) - dt
	var pg: Vector3 = s["path_goal"]
	if Vector2(goal.x - pg.x, goal.z - pg.z).length() > 2.5 and float(s["replan_t"]) <= 0.0:
		_plan(s, goal)
	if d < float(s["prog_d"]) - 1.0:
		s["prog_d"] = d
		s["prog_t"] = 0.0
	else:
		s["prog_t"] = float(s["prog_t"]) + dt
	if float(s["prog_t"]) > 5.0 and d > 2.0:
		s["prog_t"] = 0.0
		s["prog_d"] = d
		s["stuck_n"] = int(s["stuck_n"]) + 1
		_plan(s, goal)
	var pth: PackedVector3Array = s["path"]
	var pi := int(s["pi"])
	while pi < pth.size() and Vector2(pth[pi].x - s["pos"].x, pth[pi].z - s["pos"].z).length() < 0.9:
		pi += 1
	s["pi"] = pi
	var tgt: Vector3 = pth[pi] if pi < pth.size() else goal
	var to := Vector2(tgt.x - s["pos"].x, tgt.z - s["pos"].z)
	var dir := to / maxf(to.length(), 0.01)
	_apply_move(s, dir, dir, speed, dt)
	return false


func _plan(s: Dictionary, goal: Vector3) -> void:
	s["path"] = _nav.path(s["pos"], goal)
	s["pi"] = 0
	s["path_goal"] = goal
	s["replan_t"] = 1.0


## 小队撤离：活着的队员全部离场（带走身上的战利品）
func _scav_extract(q: int) -> void:
	var n := 0
	for s in soldiers:
		if s["dead"] or str(s["faction"]) != "scav" or int(s["squad"]) != q:
			continue
		n += (s["loot"] as Array).size()
		s["loot"] = []
		_deactivate(s)
	scav_extracted.emit(q, n)


## 活着的搜刮者人数（HUD/测试）
func scav_alive() -> int:
	var n := 0
	for s in soldiers:
		if not s["dead"] and str(s["faction"]) == "scav":
			n += 1
	return n


# ================= 玩家/世界鸭子访问 =================

func _ppos() -> Vector3:
	return _player.pos   # 契约保证存在


## 玩家眼位：稳妥起见一律 pos + 1.55（契约建议，不依赖 eye_pos 的存在）
func _peye() -> Vector3:
	var eh := 1.55   # 契约缺省（玩家未暴露眼高时）
	if _player != null and _player.has_method("eye_h"):
		eh = float(_player.eye_h())   # 趴/蹲姿态真实眼高（趴下 = 视线更低更难被看见）
	return _ppos() + Vector3(0, eh, 0)


func _pdist(s: Dictionary) -> float:
	var pp: Vector3 = _ppos()
	return Vector2(pp.x - s["pos"].x, pp.z - s["pos"].z).length()


## 玩家存活（鸭子字段探测，缺失视为存活）：dead 优先，退回 health
func _player_alive() -> bool:
	var d = _player.get("dead")
	if d != null and bool(d):
		return false
	var h = _player.get("health")
	if h != null and float(h) <= 0.0:
		return false
	return true


## 玩家疾跑：move_speed ≥ 8（onfoot WALK 6 / RUN 11.5 之间），敌弹散布 ×1.4
func _player_sprinting() -> bool:
	# HDPlayer 暴露 sprinting（Shift + 移动且未蹲）；旧契约 move_speed 兜底
	var sp = _player.get("sprinting")
	if sp != null:
		return bool(sp)
	var ms = _player.get("move_speed")
	return ms != null and float(ms) >= SPRINT_SPEED


## 视线遮挡：对目标方向的 wall_hit 距离 < 剩余距离 = 被挡（契约约定）
func _blocked(from: Vector3, to: Vector3) -> bool:
	var d := from.distance_to(to)
	if d < 0.5:
		return false
	var wd: float = _world.wall_hit(from, (to - from) / d, d - 0.5)
	if wd < d - 0.5:
		return true
	return _Throw.blocks_sight(from, to)   # 烟雾弹遮蔽（阶段 D；静态表本局活烟球）


func _ground_y(x: float, z: float) -> float:
	var v = _world.ground_height(x, z)
	return 0.0 if v == null else float(v)
