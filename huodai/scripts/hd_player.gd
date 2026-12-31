class_name HDPlayer
extends Node3D
## 烽火地带玩家：第一人称移动/视角/血量（母本 onfoot.gd 模式：pos 变量 +
## 楼房 OBB 推出，不用物理引擎）。相机是本节点子节点、由 update 摆位；
## 后坐力（recoil_pitch/recoil_yaw）与开镜（ads/zoom）由 HDGuns 每发/每帧写入，
## 本模块只负责回落与 FOV 应用。
## 枪模视口：本模块还负责 viewmodel 独立视口（_build_vm）——枪模由 HDGuns
## 挂到 vm_cam（own_world_3d 独立世界）而非主相机，每帧 sync_vm 把主相机
## transform/FOV 钉进 vm 相机：投影一致=枪的屏幕落点与旧「挂主相机」逐像素
## 等价，而 vm 世界零场景几何，枪与掩体的深度交互物理消失（贴掩体「分裂」
## 与透明掩体盖枪两条病因同根除，见 HDGuns/HDPlayer 双头注释）。

signal died

const WALK := 3.0
const RUN := 6.5
const CROUCH_MUL := 0.45        # 蹲行移速倍率（蹲 0.45×）
const PRONE_MUL := 0.35         # 匍匐移速倍率（趴 0.35×，2026-12-27 用户「增加趴下的动作」）
const EYE_H := 1.55
const EYE_H_CROUCH := 0.95
const EYE_H_PRONE := 0.42       # 趴姿眼高（匍匐贴地）
const JUMP_V := 4.6             # 起跳竖直速度（跳高 ≈ V²/2G ≈ 0.92m——够不上 1.2m 掩体）
const JUMP_G := 11.5            # 空中重力（m/s²；滞空 ≈0.8s）
const JUMP_LEAP_MUL := 1.3      # 疾跑跳水平沿速倍率（2026-12-27 用户「急跑加跳跳得更远」：
															 #	 6.5×1.3=8.45 m/s 出膛，0.8s 滞空 ≈6.5m——步跳 2.4m）
const AIR_ACCEL := 5.0          # 空中操向加速度（地面 18 的弱化档——沿速保持、可轻纠向）
const AIR_DECEL := 3.5          # 空中松键减速度（地面 24 的弱化档——跳出去的动量不被瞬杀）
## 翻滚（2026-12-27 用户「增加一个翻滚技能，长按P键使用」；2026-12-28
## 「翻滚的距离得快一点，远一点」提速加远；2026-12-31「将翻滚键改为V」）：
## V 长按 ≥ROLL_HOLD 触发，朝移动方向（无输入 = 面向）快速翻滚；翻滚全程 =
## 闪避帧（敌弹不命中，soldiers/main 双侧闸门），CD ROLL_CD——躲弹节奏技，
## 位移 ≈ 4.0m
const ROLL_T := 0.5             # 翻滚时长（s）
const ROLL_SPEED := 12.0        # 翻滚初速（m/s，线性衰减到 ROLL_END）
const ROLL_END := 4.0           # 翻滚末速（位移 ≈ (12+4)/2×0.5 = 4.0m）
const ROLL_CD := 4.0            # 冷却（s）
const ROLL_HOLD := 0.25         # 长按阈值（s；短按不触发）
const EYE_H_ROLL := 0.75        # 翻滚眼高下潜（滚动观感）
const PUSH_R := 0.5             # 障碍推出半径（onfoot 同款）
const BASE_FOV := 75.0
const RECOIL_FALL := 45.0       # 停火 0.25s 后每秒回落角度（度）
const RECOIL_YAW_FALL := 10.0   # 水平漂移回落速度（度）
const RECOIL_MAX := 6.0         # 后坐上顶上限（度，防打天花板）
const LEAN_OFF := 0.42          # 探头侧移量（米：Q/E 左右探头）
const LEAN_ROLL := 11.0         # 探头侧滚（度：头跟着歪，地平线反向倾斜）
const LEAN_SPEED := 6.0         # 探头过渡速率（1/秒，≈0.17s 到位）
const LEAN_EYE_DROP := 0.05     # 探头时眼高微降（米：侧身压肩）
const MOVE_ACCEL := 18.0        # 起步/改变方向的水平加速度（m/s²）
const MOVE_DECEL := 24.0        # 松键后的水平减速度（m/s²）
const LEAN_CLEARANCE := 0.10    # 探头镜头与障碍物保留的安全距离（米）

## —— viewmodel 独立视口常量 ——
## VM_LAYER=5 的层序契约：3D 世界 < 5 枪模合成层 < 10 HUD < 20 大厅——
## 枪永远压在世界之上（旧「挂相机」的本意），又永远被 HUD 分划/大厅盖住
const VM_LAYER := 5
## vm 专属定向光能量：恒定档（介于主世界室外 1.7 与室内 0.25 之间）——
## 枪可读性从此不依赖站位遮阳，这正是「不再一味补光、让分裂物理不可能」
## 之后光照侧的收口：独立世界没有遮挡，一盏恒光 + vm_fill 就处处可读
# 0.55（2026-10 三/四轮判图「银白件/发光面」终审收敛）：vm_sun 是 viewmodel
# 专属定向光（挂 vm_cam 只照枪），降它只影响枪的受光亮度、场景/掩体/玩法
# 零影响。A/B/C 三分支对照实证：分件+引擎排序、unibody+物理深度的枪区
# 亮度像素级相同（平均 0.201/最大 0.871），「银白件」是枪专属光照绝对强度
# （vm_sun 1.05+vm_fill+ambient 叠加 ~2.4×）把 alb 0.2+ 的面顶到 0.5+——
# 1.05→0.55 全枪亮面降约一半（0.87→0.48 中灰），暗部由 emission 0.32+
# vm_fill 0.5 锁线兜底保可读；vm_fill energy ≥0.5 锁线不动（29f②）
const VM_SUN_ENERGY := 0.55

var cam: Camera3D
var vm_viewport: SubViewport   # 枪模独立视口（own_world_3d：独立 World3D）
var vm_cam: Camera3D           # vm 世界相机：每帧同步主相机 transform/FOV
var vm_layer: CanvasLayer      # 合成层：全屏 TextureRect 直贴 vm 画面
var pos := Vector3.ZERO
var yaw := 0.0
var pitch := 0.0
var health := 100.0
var armor := 0.0          # 护甲耐久（上限随 armor_lv 等级耐久走）
var armor_lv := 0         # 护甲等级 0-6（0=无甲；CONSUMABLES armor2..6 穿上）
var dead := false
var recoil_pitch := 0.0   # HDGuns 每发写入（视角上顶，rad）
var recoil_yaw := 0.0     # HDGuns 每发写入（水平漂移，rad）
var recoil_cool := 0.0    # 停火计时：HDGuns 开火清零，>0.25s 开始回落
var ads := 0.0            # HDGuns 每帧写入（开镜过渡 0..1）
var zoom := 1.0           # HDGuns 每帧写入（当前倍率，FOV=75/zoom）
var sprinting := false
var crouching := false
var proning := false      # 趴下（Z 按住；匍匐慢移 + 眼高贴地，AI 眼位/胸位跟随）
var airborne := false     # 跳跃滞空（true = pos.y 高于地面、重力整合中）
var _jump_v := 0.0        # 竖直速度（起跳 +JUMP_V，空中每帧 -JUMP_G·dt）
var _jump_prev := false   # Space 边沿检测
var rolling := false      # 翻滚中（dodge = 闪避帧：敌弹不命中）
var dodge := false
var _roll_t := 0.0        # 翻滚剩余时长
var _roll_dir := Vector3.ZERO   # 翻滚方向（移动输入方向，无输入 = 面向）
var _roll_cd := 0.0       # 翻滚冷却剩余
var _roll_hold := 0.0        # 翻滚键长按累计（V，2026-12-31 改键）
var _roll_used := false      # 本次长按已触发（防按住连滚）
var lean := 0.0            # 探头目标（-1 左 / 0 中 / +1 右，Q/E 按住）
var lean_cur := 0.0        # 探头平滑值（向 lean 过渡；相机侧移/侧滚都吃它）

var _world                # 烽火地带世界（鸭子类型：obstacles_near/ground_height）
var _eye_h := EYE_H
var _speed := 0.0
var _move_velocity := Vector3.ZERO
var _bob_t := 0.0


func setup(world) -> void:
	_world = world
	# 相机构造时 new：near 压到 0.02 保枪模贴脸不穿帮，far 600 覆盖全图
	cam = Camera3D.new()
	cam.near = 0.02
	cam.far = 600.0
	cam.fov = BASE_FOV
	cam.current = true
	add_child(cam)
	_build_vm()


## —— viewmodel 独立视口装配（架构定案见类头与 HDGuns 头注）——
## 为什么是 own_world_3d SubViewport：枪「分裂」从来不是枪本身裂——枪一直
## 是一体渲染的，裂的是枪与场景的深度交互：贴掩体时枪管穿透薄墙，穿出段
## 被 no_depth_test 叠画在墙上读成两截；透明掩体（玻璃）在 transparent pass
## 整层盖过枪模。独立 World3D 里没有任何场景几何，这两条病因物理消失——
## 用户定案「不要一味补光，必须让枪物理上不可能分裂」的兑现。
## 合成链：vm_viewport（transparent_bg 清屏透明）→ vm_layer(5) 全屏
## TextureRect——探针/窗口截图拍根视口必拍到合成结果。
func _build_vm() -> void:
	var main_vp := get_viewport()
	vm_viewport = SubViewport.new()
	vm_viewport.own_world_3d = true   # 独立 World3D：零场景几何=分裂物理不可能
	vm_viewport.transparent_bg = true   # 清屏透明：枪像素叠加在世界画面之上
	vm_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# MSAA 对齐主视口：枪的边缘抗锯齿与世界一致，合成不露「两层采样感」
	vm_viewport.msaa_3d = main_vp.msaa_3d
	vm_viewport.size = main_vp.size
	add_child(vm_viewport)
	# vm 相机：transform/fov/near/far 每帧同步主相机（sync_vm）——投影矩阵
	# 一致，holder 局部摆位渲染出的屏幕落点与旧「挂主相机」完全等价，
	# ADS/开镜 FOV 缩放与 HIDE_ZOOM 藏枪逻辑零改动
	vm_cam = Camera3D.new()
	vm_cam.near = cam.near
	vm_cam.far = cam.far
	vm_cam.fov = BASE_FOV
	vm_cam.current = true
	vm_viewport.add_child(vm_cam)
	# vm 专属光照（定案：不做雾——枪贴相机，雾贡献可忽略；set_indoor 的
	# 室内/室外雾切换只属于主世界）：
	# 一盏跟随相机的暖定向光（挂 vm_cam 下=相对枪方向恒定，可读性不随
	# 站位/朝向塌陷——补光三连补丁要解决的「暗部塌陷」从此无载体）+
	# 中性 ambient；阴影关（vm 世界无几何，无影可投）。
	# 调色/泛光与主世界同参（ACES 0.92 / contrast 1.06 / saturation 1.18 /
	# glow 0.5）：枪像素走同一条渲染管线，合成进画面不显「贴片感」。
	var vm_env := Environment.new()
	vm_env.background_mode = Environment.BG_COLOR
	vm_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	vm_env.tonemap_exposure = 0.92
	vm_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	vm_env.ambient_light_color = Color(0.6, 0.57, 0.5)   # 中性暖灰，同主世界 ambient 色
	vm_env.ambient_light_energy = 0.58                   # 同 HDWorld.OUTDOOR_AMB 档
	vm_env.adjustment_enabled = true
	vm_env.adjustment_brightness = 1.0
	vm_env.adjustment_contrast = 1.06
	vm_env.adjustment_saturation = 1.18
	vm_env.glow_enabled = true          # 枪口火光片的泛光观感与世界一致
	vm_env.glow_intensity = 0.5
	vm_env.glow_hdr_threshold = 1.05
	var vm_we := WorldEnvironment.new()
	vm_we.environment = vm_env
	vm_viewport.add_child(vm_we)
	var vm_sun := DirectionalLight3D.new()
	vm_sun.light_color = Color(1.0, 0.96, 0.9)   # 同主世界太阳暖白
	vm_sun.light_energy = VM_SUN_ENERGY
	# 挂 vm_cam 下：transform 随相机走（跟随相机），相对枪的受光方向恒定
	vm_sun.rotation_degrees = Vector3(-40.0, 25.0, 0.0)
	vm_sun.shadow_enabled = false
	vm_cam.add_child(vm_sun)
	# 合成层：全屏 TextureRect 直贴 vm 画面。mouse_filter 必须 IGNORE——
	# 否则整屏 Control 以 STOP 吃掉鼠标位移事件，_unhandled_input 的视角
	# 链当场锁死（全屏 UI 吃输入是本方案唯一的交互陷阱）
	vm_layer = CanvasLayer.new()
	vm_layer.layer = VM_LAYER
	add_child(vm_layer)
	var rect := TextureRect.new()
	rect.texture = vm_viewport.get_texture()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vm_layer.add_child(rect)
	# resize 跟随：子视口尺寸钉住主视口，合成恒 1:1 不拉伸不裁切
	main_vp.size_changed.connect(func() -> void:
		if vm_viewport != null and main_vp != null:
			vm_viewport.size = main_vp.size
	)


## vm 相机同步：transform/FOV/裁剪面逐帧拷贝主相机。这条不变量是全链
## 「数学不变」的地基——vm 相机 transform == 主相机 transform 时，holder
## 在 vm 世界的 to_global 数值 == 主世界坐标（曳光起点 muzzle_world、掉匣
## 落点 _drop_mag、换弹手锚 mag.to_global 全部零改动照旧成立）
func sync_vm() -> void:
	if cam == null or vm_cam == null:
		return
	vm_cam.global_transform = cam.global_transform
	vm_cam.fov = cam.fov
	vm_cam.near = cam.near
	vm_cam.far = cam.far


## 渲染发生在全部 _process 之后：这里兜底同步，保证主循环不跑 update 的
## 帧（大厅/暂停/探针 set_process(false) 冻结摆拍直改 cam）vm 相机也钉住
## 主相机最新摆位——探针截图协议（冻结后直改 cam.position/rotation 再拍）
## 因此零改动照跑
func _process(_delta: float) -> void:
	sync_vm()


## 进场/重生：满血、清后坐与开镜状态、摆位到出生点
func enter(spawn: Vector3) -> void:
	pos = spawn
	health = 100.0
	dead = false
	recoil_pitch = 0.0
	recoil_yaw = 0.0
	recoil_cool = 0.0
	ads = 0.0
	zoom = 1.0
	sprinting = false
	crouching = false
	proning = false
	airborne = false
	_jump_v = 0.0
	rolling = false
	dodge = false
	_roll_t = 0.0
	_roll_cd = 0.0
	_roll_hold = 0.0
	_roll_used = false
	lean = 0.0
	lean_cur = 0.0
	pitch = 0.0
	_eye_h = EYE_H
	_speed = 0.0
	_move_velocity = Vector3.ZERO
	if cam != null:
		cam.position = pos + Vector3(0, EYE_H, 0)
		cam.rotation = Vector3(pitch, yaw + PI, 0)
		cam.fov = BASE_FOV
		sync_vm()   # 出生摆位即刻进 vm 相机：首帧渲染不等 _process 兜底


## 鼠标视角（main 转发已捕获的鼠标相对位移）：0.0023 灵敏度，pitch ±1.35
func add_look(rel: Vector2) -> void:
	yaw -= rel.x * 0.0023
	pitch = clampf(pitch - rel.y * 0.0023, -1.35, 1.35)


func update(dt: float) -> void:
	if dead or cam == null:
		return
	_bob_t += dt * (2.2 if _speed > 0.1 else 0.8)
	# 蹲（C 按住）：压眼高 + 减速；趴（Z 按住）：眼高贴地 + 匍匐慢移（蹲/趴
	# 互斥——趴优先）；疾跑（Shift）只在移动且不蹲不趴时生效
	crouching = Input.is_physical_key_pressed(KEY_C) and not proning
	proning = Input.is_action_pressed("hd_prone")
	var mf := 0.0
	var ms := 0.0
	if Input.is_physical_key_pressed(KEY_W):
		mf += 1.0
	if Input.is_physical_key_pressed(KEY_S):
		mf -= 1.0   # 后退（前向轴；2026-12-27 姿态改写时误写成 ms 平移轴——
					#	 后退键变成向左平移，用户实锤 + WASD 映射回归锁补上）
	if Input.is_physical_key_pressed(KEY_D):
		ms += 1.0
	if Input.is_physical_key_pressed(KEY_A):
		ms -= 1.0
	var moving := mf != 0.0 or ms != 0.0
	sprinting = Input.is_physical_key_pressed(KEY_SHIFT) and moving \
			and not crouching and not proning
	# 跳（Space 边沿）：站/蹲可跳，趴姿禁跳；滞空中不二段。疾跑中起跳 =
	# 长跳：水平速度 ×1.3 沿出膛（动量在空中低速衰减，见 AIR_ACCEL/DECEL）。
	# 起跳沿速门槛 = 疾跑标记 或 水平速 ≥ RUN×0.85（高速即长跳，测试/异常
	# 高速态同样成立，不单绑 Shift 物理键）
	var j_now := Input.is_action_pressed("hd_jump")
	if j_now and not _jump_prev and not proning and not airborne and _jump_v <= 0.0:
		_jump_v = JUMP_V
		if sprinting or _speed >= RUN * 0.85:
			_move_velocity *= JUMP_LEAP_MUL
	_jump_prev = j_now
	# 翻滚（长按 ≥0.25s 触发，2026-12-31 改绑 V）：趴姿/滞空/冷却中不触发；
	# 触发后 _roll_used 锁住本次按住（防按住连滚），松键复位
	if _roll_cd > 0.0:
		_roll_cd = maxf(0.0, _roll_cd - dt)
	var roll_now := Input.is_action_pressed("hd_roll")
	if roll_now and not proning and not airborne and not rolling \
			and _roll_cd <= 0.0 and _roll_t <= 0.0:
		_roll_hold += dt
		if _roll_hold >= ROLL_HOLD and not _roll_used:
			_roll_used = true
			rolling = true
			dodge = true
			_roll_t = ROLL_T
			_roll_cd = ROLL_CD
			var rd := Vector2(mf, ms)
			_roll_dir = ((Vector3(sin(yaw), 0, cos(yaw)) * mf
					+ Vector3(-cos(yaw), 0, sin(yaw)) * ms).normalized()
				if rd.length() > 0.01 else Vector3(sin(yaw), 0, cos(yaw)))
	else:
		_roll_hold = 0.0
		_roll_used = false
	# 探头（Q/E 按住，疾跑/趴姿收头）：目标 ±1，lean_cur 平滑过渡（≈0.17s）
	var lean_t := 0.0
	if not sprinting and not proning and not rolling:
		if Input.is_action_pressed("hd_lean_left"):
			lean_t -= 1.0
		if Input.is_action_pressed("hd_lean_right"):
			lean_t += 1.0
	lean = lean_t
	# 探头不能只改相机坐标。先测横向净空，贴墙时把目标偏移缩短到安全距离，
	# 避免镜头穿过薄墙或掩体边角。
	var safe_lean_t := lean_t
	if _world != null and lean_t != 0.0 and _world.has_method("wall_hit"):
		var lean_right := Vector3(-cos(yaw), 0, sin(yaw))
		var lean_dir := lean_right * signf(lean_t)
		var eye_base := pos + Vector3(0, _eye_h, 0)
		var clear := float(_world.wall_hit(eye_base, lean_dir,
				LEAN_OFF + LEAN_CLEARANCE))
		var max_side := clampf(clear - LEAN_CLEARANCE, 0.0, LEAN_OFF)
		safe_lean_t = signf(lean_t) * (max_side / LEAN_OFF)
	lean_cur = move_toward(lean_cur, safe_lean_t, LEAN_SPEED * dt)
	if lean_t == 0.0:
		lean_cur = move_toward(lean_cur, 0.0, LEAN_SPEED * dt)
	if _roll_t > 0.0:
		# 翻滚中：速度由翻滚接管（输入不介入），初速→末速线性衰减
		_roll_t -= dt
		var k := clampf(_roll_t / ROLL_T, 0.0, 1.0)
		_move_velocity = _roll_dir * lerpf(ROLL_END, ROLL_SPEED, k)
		if _roll_t <= 0.0:
			rolling = false
			dodge = false
	elif moving:
		# 常态步行 3.0 / Shift 疾跑 6.5 / 蹲再乘 0.45 / 趴乘 0.35；斜向不超速
		var spd := (RUN if sprinting else WALK) \
				* (PRONE_MUL if proning else (CROUCH_MUL if crouching else 1.0))
		var desired_speed := spd * clampf(Vector2(mf, ms).length(), 0.0, 1.0)
		var fwd := Vector3(sin(yaw), 0, cos(yaw))
		# 屏幕右 = 前向 × 上。onfoot 踩过的坑：写成 (cos,0,-sin) 是屏幕左
		var right := Vector3(-cos(yaw), 0, sin(yaw))
		var dir := (fwd * mf + right * ms).normalized()
		# 空中：低速操向/低速衰减（长跳动量不被地面加速度/减速度瞬杀）
		var accel := (AIR_ACCEL if airborne else MOVE_ACCEL)
		_move_velocity = _move_velocity.move_toward(dir * desired_speed,
				accel * dt)
	else:
		var decel := (AIR_DECEL if airborne else MOVE_DECEL)
		_move_velocity = _move_velocity.move_toward(Vector3.ZERO, decel * dt)
	_speed = Vector2(_move_velocity.x, _move_velocity.z).length()
	pos += _move_velocity * dt
	if _world != null:
		_push_out_obstacles()
		# 竖直：跳/落整合（2026-12-27 用户「增加跳」）——空中不贴地吸附，
		# 重力收腿落回地面才 snap；地面常态照旧直接采样贴地
		var gh := float(_world.ground_height(pos.x, pos.z, pos.y))
		if _jump_v > 0.0 or pos.y > gh + 0.02:
			airborne = true
			_jump_v -= JUMP_G * dt
			pos.y += _jump_v * dt
			if pos.y <= gh:
				pos.y = gh   # 落地
				_jump_v = 0.0
				airborne = false
		else:
			pos.y = gh
			airborne = false
	# 图边界（HDData：340m 见方）。地图外独立空间（靶馆，e515451 迁图外、2026-12-26 定 (1100,1100)）
	# 必须豁免：钳制曾把馆内出生的玩家每帧拽回地图角 (170,·,170)、相机跟飞
	# ——靶馆室内景永远看不见（复验「幽灵活影+黑屏」的根因，诊断 diag 实证
	# 出生第 0 帧即被拽走）。馆体是封闭空间（四墙=障碍推出），独立空间内
	# 不跑地图钳制也出不了世界；实战出生在图内，钳制照常兜底防走出图
	var in_separate: bool = _world != null \
			and _world.has_method("in_separate_space") \
			and _world.in_separate_space(pos)
	if not in_separate:
		pos.x = clampf(pos.x, -HDData.MAP_HALF, HDData.MAP_HALF)
		pos.z = clampf(pos.z, -HDData.MAP_HALF, HDData.MAP_HALF)
	# 相机：眼高（翻滚 0.75 下潜 / 趴 0.42 / 蹲 0.95 / 站 1.55）+ 走动轻微点头
	# （空中不点头）
	var eye_target := EYE_H_ROLL if rolling else (EYE_H_PRONE if proning
			else (EYE_H_CROUCH if crouching else EYE_H))
	_eye_h = lerpf(_eye_h, eye_target, 1.0 - exp(-14.0 * dt))
	var bob := 0.0 if airborne else sin(_bob_t) * 0.02 * minf(_speed, 1.0)
	# 相机：眼高（蹲 0.95）+ 走动轻微点头 + 探头侧移/压肩（沿屏幕右向量）
	var lean_right := Vector3(-cos(yaw), 0, sin(yaw))
	cam.position = pos + Vector3(0, _eye_h + bob - absf(lean_cur) * LEAN_EYE_DROP, 0) \
			+ lean_right * (lean_cur * LEAN_OFF)
	# 后坐回落：停火 0.25s 后每秒 45° 压回，水平漂移同步归零，上限 6°
	recoil_cool += dt
	if recoil_cool > 0.25:
		recoil_pitch = maxf(0.0, recoil_pitch - deg_to_rad(RECOIL_FALL) * dt)
		recoil_yaw = move_toward(recoil_yaw, 0.0, deg_to_rad(RECOIL_YAW_FALL) * dt)
	recoil_pitch = minf(recoil_pitch, deg_to_rad(RECOIL_MAX))
	# 侧滚符号：右探头头向右歪 = 绕 +Z 负转（+Y 倒向 +X），地平线在视野里左高右低
	cam.rotation = Vector3(pitch + recoil_pitch, yaw + recoil_yaw + PI,
			-deg_to_rad(LEAN_ROLL) * lean_cur)
	cam.fov = lerpf(cam.fov, BASE_FOV / maxf(zoom, 1.0), 1.0 - exp(-14.0 * dt))
	# 摆位落定即同步 vm 相机：main 同帧随后就跑 guns.update（try_fire 的
	# 曳光起点/掉匣落点读 holder.to_global），不等引擎 _process 兜底，
	# 快速甩视角也不出一帧滞后
	sync_vm()


## 回血（医疗包/止痛药），上限 100
func heal(v: float) -> void:
	if dead:
		return
	health = minf(100.0, health + maxf(0.0, v))


func eye_pos() -> Vector3:
	return cam.global_position


## 当前眼高（趴 0.42 / 蹲 0.95 / 站 1.55，含过渡值）——士兵 AI 的玩家眼位/
## 胸位消费（趴下 = 更难被看见/被击中）；eye_pos 相机同源
func eye_h() -> float:
	return _eye_h


## 翻滚冷却剩余（s；≤0 = 可翻滚）——main 每帧喂 HUD 冷却小字
func roll_cd_left() -> float:
	return _roll_cd


## 中弹：先过护甲（吸收 60%，吸多少扣多少护甲），余量扣血，归零判死（died 只发一次）
## 当前护甲等级的耐久上限（armor_lv 0=无甲；三角洲 ARMOR_CLASSES）
func armor_max() -> float:
	if armor_lv <= 0:
		return 0.0
	var c: Dictionary = HDData.ARMOR_CLASSES.get(armor_lv, {})
	return float(c.get("dur", 0.0))


## 穿上护甲（新甲满耐久；旧甲替换作废）
func wear_armor(lv: int) -> void:
	armor_lv = lv
	armor = armor_max()


## 受击三角洲结算（2026-10-29）：有甲 → 甲伤削耐久 + 入肉按穿透系数；
## 碎甲溢出按剩余比例全额入肉；无甲全额入肉
func hit(dmg: float, ad := 0.0, pen := 2) -> void:
	if dead:
		return
	if armor_lv > 0 and armor > 0.0:
		var coef := HDData.pen_coef(pen, armor_lv)
		var armor_dmg := maxf(0.0, ad)
		if armor <= armor_dmg:
			var ratio := armor / maxf(armor_dmg, 0.01)
			armor = 0.0   # 碎甲：耐久清零但甲等级保留（armor>0 才走护甲分支）——旧版顺手把
			              # armor_lv 归 0，armor_max 跟着变 0，之后护甲板永远「护甲已满」插不上
			dmg = dmg * coef * ratio + dmg * (1.0 - ratio)
		else:
			armor -= armor_dmg
			dmg *= coef
	health = maxf(0.0, health - dmg)
	if health <= 0.0:
		dead = true
		died.emit()


## 障碍推出（onfoot 的 OBB push_out：半径 0.5，含 top/bot 高度过滤——
## 高处栏杆等带 bot 的障碍只在其高度区间生效，脚下可正常通行）。
## 障碍字典鸭子类型：HDWorld 给 {cx,cz,hx,hz,top,bot}（轴对齐无旋转），
## 兼容 onfoot 式 {c:Vector2, rot}——缺 rot 按轴对齐（ca=1/sa=0 退化）
func _push_out_obstacles() -> void:
	for ob in _world.obstacles_near(pos.x, pos.z):
		if ob.get("off", false):
			continue
		if ob.has("top"):
			if ob.get("solid", false):
				# solid 攀爬顶（箱堆/平台）：脚到顶面即豁免侧推——跳上箱顶的
				# 空中穿越窗（feet ≥ top-0.05 到顶）+ 站顶行走（pos.y = top）
				if pos.y >= float(ob["top"]) - 0.05:
					continue
			elif pos.y > float(ob["top"]) - 1.0:
				continue
		if ob.has("bot") and pos.y + 1.6 < float(ob["bot"]):
			continue
		var ox: float = ob["c"].x if ob.has("c") else float(ob["cx"])
		var oz: float = ob["c"].y if ob.has("c") else float(ob["cz"])
		var rot: float = float(ob["rot"]) if ob.has("rot") else 0.0
		var dx: float = pos.x - ox
		var dz: float = pos.z - oz
		# 旧 40m 中心距守卫已删（2026-12-26 用户「靶场角落卡出靶场」根因）：它按
		# 障碍「中心」距离粗筛，是为小道具写的——靶馆四墙是 225m 长 slab，中心
		# 远在馆心，玩家贴墙段中心距 >40m → 推出被跳过 → 直穿馆墙进虚空，地图
		# 钳制再把人瞬移到 ±170 图角。obstacles_near 已按 hx/hz+NEAR_R(4m) 预筛，
		# 这里无需再筛（士兵 _push_out 同口径：按 AABB 求穿出，无中心距守卫）
		var ca: float = cos(rot)
		var sa: float = sin(rot)
		var lx: float = ca * dx + sa * dz
		var lz: float = -sa * dx + ca * dz
		var cx := clampf(lx, -ob["hx"], ob["hx"])
		var cz := clampf(lz, -ob["hz"], ob["hz"])
		var ddx := lx - cx
		var ddz := lz - cz
		var d2 := ddx * ddx + ddz * ddz
		if d2 > 0.25:
			continue
		var d := sqrt(d2)
		if d > 0.001:
			pos.x += (ddx / d) * (PUSH_R - d) * ca - (ddz / d) * (PUSH_R - d) * sa
			pos.z += (ddx / d) * (PUSH_R - d) * sa + (ddz / d) * (PUSH_R - d) * ca
		# 中心陷入 AABB（d=0）不推：正常移动每帧 ≤0.19m 进不了 0.5m 推出带，
		# 板内只可能是传送/探针落点；径向方向不可判（顶错面=直接出馆触发钳制），
		# 保持原样（板内 in_hall 仍真，不触发地图钳制）
