class_name HDWorld
extends Node3D
## 烽火地带 —— 世界装配（大地/光照/掩体/边界/撤离点/室内靶馆），一次性 build()。
## 移植自网页版 js/fps/layout.js（分区/摆位/撤离信标）+ rangeHall.js（室内靶馆）：
## 中心危险区（warehouse/house 核心建筑 + 集装箱/木箱/油桶/沙袋集群掩体）
## → 过渡带 → 荒野环带（dead_tree/rocks/tent/wreck 稀疏 POI）；
## 东北角室内靶馆（混凝土封闭壳 44×5×30：射击线在馆心 +Z 侧 11m、面朝 -Z，
## 靶道沿 -Z 延伸 10/16/22m，挡弹墙在最远端，入口门洞开在 +Z 墙）。
## 障碍契约：obstacles 元素 {cx,cz,hx,hz,top,bot}（onfoot push_out 同款轴对齐
## AABB，top/bot 显式给出；wall_hit 的 2D 线段-AABB + 高度过滤同源）。

const PROP_DIR := "res://assets/battle/props/"
## 大坝两件走路径 preload 不走全局类名缓存：--headless -s 回归不刷新
## global_script_class_cache.cfg，新 class_name（HDDam/HDDamBase）按名解析会
## 报「Identifier not found」→ hd_world 编译失败 → 回归 _run 访问 null 挂死
## （test_huodai.gd:9 GUN_LIB / main.gd:50 tracer_pool 同款先例）
const HDDAM_SCRIPT := preload("res://scripts/hd_dam.gd")
const HDDAM_BASE_SCRIPT := preload("res://scripts/hd_dam_base.gd")
## 四新区件（军营/大电/水泥厂/游客中心）同由路径 preload：新 class_name
## HDDamZones 在 --headless -s 回归下同样不进全局类名缓存，走路径最稳
const HDDAM_ZONES_SCRIPT := preload("res://scripts/hd_dam_zones.gd")
## 第二张图「航天基地」整图（hd_space_map.gd，同款路径 preload 先例）
const HDSPACE_SCRIPT := preload("res://scripts/hd_space_map.gd")
const BATCH := preload("res://scripts/hd_batch.gd")
const PBR := preload("res://scripts/hd_pbr.gd")   # 美术写实化：CC0 实拍 PBR 贴图（缺失自动回退纯色）
## 实拍 HDRI 天空（Poly Haven kloofendal_43d_clear_puresky，CC0）：天空本身 +
## 环境光 + 反射都取它；Git LFS 没拉到时回退物理天空（另一台电脑不崩）
const SKY_HDRI := "res://assets/pbr/hdri/kloofendal_43d_clear_puresky_2k.hdr"
## HDRI 里太阳的方位（离线量得：等距柱状图 u=0.600 v=0.262 → 仰角 42.9°）：
## 主光按它摆，影子方向与天空里的太阳一致
const HDRI_SUN_ROT := Vector3(-42.9, -35.9, 0.0)
const GROUND_SIZE := 300.0        # 大地平面边长（隐形边界墙收在地面之内）
const BOUND := 148.0              # 可行动边界半宽（地面 300 见方内收 2m）
const WILD_R := 112.0             # 荒野带下限（网页版 layout.js ZONE_BANDS.wildR）
const NEAR_R := 4.0               # obstacles_near 查询外扩半径
const TINTABLE := ["Paint", "Plaster", "Concrete", "TankPaint", "Canvas"]

## GLB 道具实测包围盒 W×H×D（原点在底面中心；js/fps/layout.js PROP_DIMS 同源）
const PROP_DIMS := {
	"barn": Vector3(12.7, 7.17, 8.74),
	"barrel": Vector3(0.6, 0.91, 0.61),
	"barrier": Vector3(4.16, 1.25, 0.75),
	"bunker": Vector3(14.1, 3.7, 9.58),
	"container": Vector3(2.46, 2.59, 6.12),
	"crate": Vector3(1.02, 1.02, 1.02),
	"dead_tree": Vector3(1.04, 4.88, 2.0),
	"fuel_tank": Vector3(11.98, 8.12, 10.16),
	"house": Vector3(7.1, 3.6, 6.92),
	"rocks": Vector3(13.6, 2.22, 3.29),
	"sandbags": Vector3(2.52, 1.61, 0.78),
	"tent": Vector3(6.3, 2.69, 4.31),
	"warehouse": Vector3(22.8, 8.2, 12.83),
	"wreck": Vector3(1.88, 1.44, 4.3),
}
## 美术写实化：这些道具换成 Poly Haven 实拍扫描级模型（CC0）。按原包围盒等比
## 塞进去——碰撞、点位、掩体尺寸全不变；模型缺失（另一台电脑没拉 LFS）回退原 GLB
const PH_SWAP := {
	"barrel": "res://assets/pbr/models/Barrel_01/Barrel_01_1k.gltf",
	"crate": "res://assets/pbr/models/wooden_crate_01/wooden_crate_01_1k.gltf",
	"rocks": "res://assets/pbr/models/boulder_01/boulder_01_1k.gltf",
	"covered_car": "res://assets/pbr/models/covered_car/covered_car_1k.gltf",
}
const PH_TYRE := "res://assets/pbr/models/old_tyre/old_tyre_1k.gltf"
const PH_JERRYCAN := "res://assets/pbr/models/metal_jerrycan/metal_jerrycan_1k.gltf"
## 道具 GLB 内材质名 → PBR 贴图类（木头/麻袋/帆布/树皮没有对应实拍贴图，保留原样）
const PROP_PBR := {"Plaster": "stucco", "Concrete": "concrete", "Paint": "paint_rust",
		"TankPaint": "paint_rust", "Rust": "paint_rust", "Metal": "paint_rust", "Rock": "rock",
		"Bark": "bark"}
## 地表点缀（实拍减面版）：枯枝丛 + 低矮灌丛，散布在中环/荒野空地
const GROUND_COVER := [
	{"path": "res://assets/pbr/models/dry_branches_medium_01/dry_branches_medium_01_lod.glb",
		"n": 190, "smin": 0.8, "smax": 1.35, "sy": 1.0},
	{"path": "res://assets/pbr/models/shrub_04/shrub_04_lod.glb",
		"n": 145, "smin": 1.8, "smax": 3.2, "sy": 1.25},
]
const COVER_CHUNK := 50.0          # 散布分块边长（分块才能按距离裁剪/切 LOD）
## GLB 失败时的兜底盒底色（贴合各道具材质气质）
const FALLBACK_COLOR := {
	"barrel": Color(0.44, 0.49, 0.53), "container": Color(0.48, 0.42, 0.35),
	"crate": Color(0.61, 0.49, 0.31), "dead_tree": Color(0.37, 0.29, 0.22),
	"house": Color(0.69, 0.63, 0.52), "rocks": Color(0.49, 0.45, 0.41),
	"sandbags": Color(0.61, 0.56, 0.42), "tent": Color(0.56, 0.54, 0.47),
	"warehouse": Color(0.54, 0.52, 0.47), "wreck": Color(0.42, 0.37, 0.34),
}

## 靶馆壳体（26 宽 ×5 高 ×225 深=210 靶道+15 后区；混凝土封闭；射击线在
## 馆心 +Z 侧 +11。2026-11-01 收窄：44→26（用户「靶场太宽了」）配合三道
## 拉开 ±6；玻璃/钢框隔断+射击台+横梁灯组+沙堆挡弹+涂鸦/橙光点缀）
const HALL_HX := 13.0
const HALL_BACK := 210.0         # -Z 靶道纵深（200m 最远靶 + 沙堆缓冲）
const HALL_FRONT := 15.0         # +Z 射击线后区（射击线 +11、+Z 墙 +15）
const HALL_H := 5.0
const HALL_WALL_T := 0.5          # 墙厚
const HALL_FIRE_DZ := 11.0        # 射击线距馆心（+Z 侧）
const HALL_FLOOR_Y := -6.94       # 地下馆地坪：馆顶 -1.94 覆土 1.94m；馆在图外独立空间（600,600），无地表入口，进出只走传送

## 撤离信标（绿色发光柱 + 地面绿环）
const EXTRACT_BEACON_H := 2.6

## set_indoor 前后对比（进靶馆：雾拉近/环境光压暗/漏进来的夕阳压弱）
## 雾密度红线：指数雾 exp(-d·dist)——第 3 轮 0.003→0.005：0.004 档下
## 150m 透射 ~55%（原 0.002 为 74%）、士兵赭红军装在浅暖霾中仍读作深色剪影
## （问题②结论复核仍守），>120m 才显著衰减换远山大气层次（评审 #9）
const FOG_MAX := 0.005              # 远景可见性红线
## 对照优化第 5 轮教训：0.004 在 204m 对位机位上累积 ~80% 雾遮蔽，把扶壁垛/泄洪管
## 全洗没（评审「缺扶壁垛」实为看不见）。目标图是晴朗白天——压到 0.0012：
## 200m 处透射 ~79%，大坝剪影清晰可辨，120m 内几乎无感。
## 第 3 轮判图 #1：0.0012×90m+ 仍把中环剪影糊掉——再降一档到 0.0008；
## 第 4 轮判图 #7：中远景仍灰霾、山脊白化断层——终值 0.0005（400m 透射 ~82%，
## 近中景 ≈0 衰减、远山仅留薄大气层；真「近0/中0.3/远0.6 分层」在 Godot 指数
## 雾模型内不可参数化——本值为程序化可达的最近似，配合体积雾压低实现分层感）
const OUTDOOR_FOG := 0.0005         # 晴天：中环剪影层干净（对照目标图）
## INDOOR_FOG 刻意压在红线内一格：fog_density 引擎侧按 float32 存储，
## 0.003 会舍入成 0.003000000026… 反超 double 红线（回归 15 踩过）；0.0029 双保险
const INDOOR_FOG := 0.0029          # 靶馆 22m 靶道只留薄雾感（原 0.02 把靶子糊成剪影）
## 第 3 轮判图 #1：环境光提亮半档（0.45→0.58）——上轮 −0.4EV 后暗面发灰，
## 提环境光比提曝光更保高光不炸
const OUTDOOR_AMB := 0.58
const INDOOR_AMB := 0.55
const OUTDOOR_SUN := 1.7
const INDOOR_SUN := 0.25

## 可搜刮容器锚点（x/z 手工排布贴障碍摆：中心 18 / 过渡 11 / 荒野 9 + 坝区 13
## 由 HDDamBase 追加 + 四新区 7 由 HDDamZones 追加 = 58；原 mid/wild 落在大坝
## 矩形内的 6 点已迁入坝区表；四新区轮两点微调：(96,0)→(104,−4) 挪入大电西院
## 当航空储物箱锚点（实测 mid）、(−84,44)→(−84,50) 让水泥厂宿舍 footprint
## （d=97.5 实测 mid）；(84,44) 原地保留=游客中心南广场北缘锚点（实测 mid））
const CONTAINER_XZ := {
	"center": [
		Vector2(-18, -32), Vector2(-30, -30), Vector2(-46, -44), Vector2(-24, -52),
		Vector2(-10, -44), Vector2(10, -50), Vector2(24, -40), Vector2(34, -20),
		Vector2(26, -12), Vector2(13, -19), Vector2(2, -6), Vector2(-8, 2),
		Vector2(-18, 10), Vector2(-4, 22), Vector2(10, 30), Vector2(-24, -12),
		Vector2(18, 6), Vector2(-34, 22),
	],
	"mid": [
		Vector2(0, 92), Vector2(44, 84), Vector2(84, 44), Vector2(104, -4),
		Vector2(84, -44), Vector2(-84, -44), Vector2(-96, 0), Vector2(-84, 50),
		Vector2(-44, 84), Vector2(60, -66), Vector2(-60, 70),
	],
	"wild": [
		Vector2(-130, 60), Vector2(-144, -10), Vector2(-120, -80),
		Vector2(140, -70), Vector2(144, 10), Vector2(60, 140), Vector2(0, 146),
		Vector2(-70, 130), Vector2(-140, 110),
	],
}

## 巡逻点（中心 10 / 过渡 4 / 荒野 5 + 坝区 7 由 HDDamBase 追加 = 26；
## 原荒野 3 点落在坝区带内已删，路线由 HDSoldiers 同 zone 过滤锁定分区内互连）
const PATROL_XZ := {
	"center": [
		Vector2(-20, -30), Vector2(10, -40), Vector2(30, -10), Vector2(0, -13),
		Vector2(-10, 15), Vector2(20, 20), Vector2(-30, 5), Vector2(15, -55),
		Vector2(-15, -55), Vector2(33, -40),
	],
	"mid": [Vector2(0, 100), Vector2(100, -20), Vector2(-95, 30), Vector2(-60, -80)],
	"wild": [
		Vector2(-140, 40), Vector2(144, -30), Vector2(120, 60), Vector2(40, 144),
		Vector2(-140, 95),
	],
}

## 中心危险区摆位表（js/fps/layout.js 巷道坐标移植；n/x/z 必填，
## r=朝向 t=染色 y=叠层离地 s=均匀缩放 chx/chz=碰撞覆盖半宽，枯树只挡树干）
const CENTER_PROPS := [
	# —— 西侧军火库（仓库为核心建筑 + 集装箱弹列 + 门前沙袋） ——
	{"n": "warehouse", "x": -24.0, "z": -44.0},
	{"n": "container", "x": -37.4, "z": -45.0, "r": 1.57, "t": Color(0.35, 0.44, 0.31)},   # 东移 1.6 m：旧位插进军火库锁房东北角约 1 m
	{"n": "container", "x": -39.0, "z": -39.0, "r": 1.55, "t": Color(0.54, 0.29, 0.27)},
	{"n": "container", "x": -8.5, "z": -48.0, "r": -1.57, "t": Color(0.25, 0.44, 0.56)},
	{"n": "crate", "x": -16.0, "z": -38.5, "r": 0.25},
	{"n": "crate", "x": -15.2, "z": -37.6, "r": -0.3},
	{"n": "barrel", "x": -33.0, "z": -37.0},
	{"n": "barrel", "x": -32.2, "z": -36.2},
	{"n": "sandbags", "x": -24.0, "z": -36.4, "r": 0.04},
	{"n": "wreck", "x": -8.0, "z": -52.0, "r": -1.1},
	# —— 核心巷道（集装箱巷道 + 沙袋 + 油桶群 + 残骸） ——
	{"n": "container", "x": -3.5, "z": -6.5, "r": 0.12, "t": Color(0.29, 0.43, 0.56)},
	{"n": "container", "x": -3.5, "z": -6.5, "r": 0.02, "y": 2.59, "t": Color(0.49, 0.35, 0.27)},
	{"n": "container", "x": -3.8, "z": 0.2, "r": -0.06, "t": Color(0.43, 0.42, 0.35)},
	{"n": "container", "x": 3.5, "z": -14.2, "r": 1.62, "t": Color(0.56, 0.29, 0.24)},
	{"n": "container", "x": 14.5, "z": -8.5, "r": -1.55, "t": Color(0.25, 0.48, 0.38)},
	{"n": "sandbags", "x": 8.5, "z": -1.5},
	{"n": "sandbags", "x": 11.5, "z": -16.5, "r": 1.25},
	{"n": "sandbags", "x": -7.5, "z": -17.5, "r": 0.55},
	{"n": "sandbags", "x": 5.0, "z": -21.0, "r": -0.15},
	{"n": "sandbags", "x": -9.0, "z": -3.0, "r": 1.35},
	{"n": "barrel", "x": 19.5, "z": -11.5},
	{"n": "barrel", "x": 20.3, "z": -12.3},
	{"n": "barrel", "x": 19.1, "z": -13.0},
	{"n": "barrel", "x": -5.5, "z": -20.5},
	{"n": "barrel", "x": -6.4, "z": -21.2},
	{"n": "barrel", "x": 8.0, "z": -6.2},
	{"n": "barrel", "x": 17.0, "z": -3.0},
	{"n": "barrel", "x": 16.4, "z": -3.8},
	{"n": "crate", "x": 6.8, "z": -4.6, "r": 0.25},
	{"n": "crate", "x": 6.8, "z": -4.6, "r": -0.15, "y": 1.02},
	{"n": "crate", "x": 12.0, "z": -11.2, "r": 0.5},
	{"n": "crate", "x": -1.5, "z": 3.5, "r": -0.4, "s": 0.9},
	{"n": "wreck", "x": 21.5, "z": -3.0, "r": 0.75},
	{"n": "wreck", "x": -9.5, "z": -13.5, "r": -0.55},
	# —— 东北小屋据点（house 为副核心建筑 + 帐篷营地散件） ——
	{"n": "house", "x": 32.0, "z": -32.5, "r": 0.06, "t": Color(0.78, 0.7, 0.58)},
	{"n": "tent", "x": 40.5, "z": -29.5, "r": -0.45},
	{"n": "crate", "x": 29.0, "z": -27.6, "r": 0.35},
	{"n": "barrel", "x": 36.2, "z": -26.4},
	{"n": "barrel", "x": 35.6, "z": -25.6},
	{"n": "sandbags", "x": 27.0, "z": -30.5, "r": 1.5},
	{"n": "wreck", "x": 38.5, "z": -37.5, "r": 2.2},
	{"n": "dead_tree", "x": 44.5, "z": -35.0, "r": 0.9, "chx": 0.35, "chz": 0.35},
	{"n": "dead_tree", "x": 26.5, "z": -38.5, "r": 2.6, "chx": 0.35, "chz": 0.35},
	# —— 南侧散件（巡逻掩体，避免开阔地一眼望穿） ——
	{"n": "container", "x": -26.0, "z": 20.0, "r": 0.1, "t": Color(0.29, 0.43, 0.56)},
	{"n": "sandbags", "x": -14.0, "z": 8.0, "r": 0.4},
	{"n": "crate", "x": -20.0, "z": 14.0, "r": 0.2},
	{"n": "barrel", "x": -19.0, "z": 15.0},
	{"n": "crate", "x": 12.0, "z": 24.0, "r": 0.1},
	{"n": "barrel", "x": 13.0, "z": 24.6},
	{"n": "sandbags", "x": 2.0, "z": 34.0, "r": 0.2},
]

## 过渡带散布（少量地标掩体；原 (0,-105) 枯树落坝区带内迁至西端 (-118,-106)）
const MID_PROPS := [
	{"n": "dead_tree", "x": 90.0, "z": 60.0, "r": 1.8, "chx": 0.35, "chz": 0.35},
	{"n": "dead_tree", "x": -95.0, "z": -40.0, "r": 3.4, "chx": 0.35, "chz": 0.35},
	{"n": "dead_tree", "x": -118.0, "z": -106.0, "r": 0.5, "chx": 0.35, "chz": 0.35},
	{"n": "rocks", "x": 40.0, "z": 95.0, "r": 4.3},
	{"n": "rocks", "x": -20.0, "z": 100.0, "r": 3.1},
	{"n": "wreck", "x": 95.0, "z": -20.0, "r": 1.6},
	{"n": "wreck", "x": -50.0, "z": 90.0, "r": 0.13},
]

## 荒野环带 POI（枯树/乱石/帐篷/残骸稀疏散布，全部分布在 d>112；原 5 件落在
## 坝区带/坝后山体内已删或外迁：dead_tree (-90,-120)→(-96,-76)、rocks (70,-120)→(118,-60)）
const WILD_PROPS := [
	{"n": "dead_tree", "x": -120.0, "z": 50.0, "r": 0.8, "chx": 0.35, "chz": 0.35},
	{"n": "dead_tree", "x": -135.0, "z": -30.0, "r": 0.3, "chx": 0.35, "chz": 0.35},
	{"n": "dead_tree", "x": -96.0, "z": -76.0, "r": 2.6, "chx": 0.35, "chz": 0.35},
	{"n": "dead_tree", "x": 60.0, "z": 120.0, "r": 0.6, "chx": 0.35, "chz": 0.35},
	{"n": "dead_tree", "x": -60.0, "z": 140.0, "r": 1.4, "chx": 0.35, "chz": 0.35},
	{"n": "dead_tree", "x": 130.0, "z": -20.0, "r": 5.3, "chx": 0.35, "chz": 0.35},
	{"n": "dead_tree", "x": -30.0, "z": 120.0, "r": 2.9, "chx": 0.35, "chz": 0.35},
	{"n": "dead_tree", "x": 110.0, "z": 40.0, "r": 0.25, "chx": 0.35, "chz": 0.35},
	{"n": "rocks", "x": -110.0, "z": -60.0, "r": 5.3},
	{"n": "rocks", "x": 118.0, "z": -60.0, "r": 0.5},
	{"n": "rocks", "x": -70.0, "z": 110.0, "r": 2.6},
	{"n": "wreck", "x": 120.0, "z": -60.0, "r": 1.5},
	{"n": "wreck", "x": -125.0, "z": 20.0, "r": 0.2},
	{"n": "wreck", "x": 135.0, "z": 35.0, "r": 1.35},
]

var obstacles: Array = []         # {cx,cz,hx,hz,top,bot}（onfoot push_out 契约）
var container_spots: Array = []   # {pos: Vector3, zone: String}（HDLoot 据此生成）
var patrol_spots: Array = []      # {pos: Vector3, zone: String}（AI 巡逻锚点）
var map_id := "dam"               # 当前地图（dam 零号大坝缺省 / space 航天基地）
var space_map: Node3D             # 航天基地整图（HDSpaceMap 实例：装配/点位同 dam 三件）
var spawn_pos := Vector3(-138.0, 0.0, 138.0)   # 本局出生点（main 每局从 spawn_points() 随机取）
var extract_pos: Vector3 = HDData.EXTRACT_POS  # 主撤离点（绿信标）
var extract2_pos: Vector3 = HDData.DAM_EXTRACT_POS   # 第二撤离点（大坝撤离广场，信标同款）
var paid_pos: Vector3 = HDData.PAID_EXTRACT_POS      # 付费撤离（金色信标）
var lever_ext_pos: Vector3 = HDData.LEVER_EXTRACT_POS   # 拉闸撤离（蓝色信标）
var lever_pos: Vector3 = HDData.LEVER_POS             # 电闸位置（拉闸撤离交互点）
var tunnel_pos: Vector3 = HDData.TUNNEL_EXTRACT_POS   # 军营北隧道撤离（绿信标常开，阶段 B）
var _extract_vis := {}            # id -> {mats:[StandardMaterial3D], light, col, nodes}
var _lever_handle: Node3D         # 电闸手柄（拉下后转角）
var dam: Node3D                   # 大坝硬结构（HDDam 实例：坝体/廊道/涂鸦/闸门排，视觉挂本类）
var dam_base: Node3D              # 坝底工业区（HDDamBase 实例：厂房/堆场/工地 + 坝区点位）
var batch_stats := {}             # 静态合批结果 {merged, meshes}（性能探针/测试读）
var dam_zones: Node3D             # 四新区（HDDamZones 实例：军营/大电/水泥厂/游客中心 + 新点位）

var _built := false               # env/大地/边界/靶馆等全局件已建（一次）
var _map_built := false           # 当前图内容已建（set_map 换图时可拆可重建）
var _prop_scenes := {}            # name -> PackedScene | null（load 缓存）
var _ph_scenes := {}              # path -> PackedScene | null（实拍模型缓存）
var _fallback_mats := {}          # name -> StandardMaterial3D（兜底盒共用）
var _sun: DirectionalLight3D
var _env: Environment
var _indoor := false            # 靶馆室内氛围态（set_indoor）
var _variant := "clear"         # 当前天气变体（apply_variant；晴朗缺省）
var _var_def: Dictionary = {}   # 变体参数（RAID_VARIANTS 条目）
var _rain: GPUParticles3D       # 雨粒子（跟玩家，rain 变体可见）
var _hdri_on := false   # 实拍 HDRI 天空是否加载成功（失败回退物理天空 + 噪声云带）


func build() -> void:
	if _built:
		return
	_built = true
	_build_env()
	_build_ground()
	_build_boundary()   # 隐形边界墙（两图同界）：一次建成、换图保留
	_build_hall()
	_build_map()


## 换图（2026-10 第二张图「航天基地」）：free 全部地图子树（保留天空/太阳/雨/
## env/大地/边界墙/地下靶馆等全局件）→ 清空 obstacles（保留边界/靶馆 keep 项）
## /容器/巡逻/撤离信标 → 按 map_id 走对应建造分支 → 重跑地表植被与静态合批。
## 同一实例原地重建，所有模块持有的 world 引用不变——main 侧在选图变化时另调
## locks.apply_map / loot.rebuild_map / soldiers.rebuild 复位，禁止换 HDWorld 实例
func set_map(id: String) -> void:
	if not _built or id == map_id:
		return
	map_id = id
	_teardown_map()
	_build_map()


func _teardown_map() -> void:
	for c in get_children():
		if c.has_meta("keep_map"):
			continue
		remove_child(c)
		c.queue_free()
	var kept: Array = []
	for ob in obstacles:
		if ob.has("keep_map"):
			kept.append(ob)
	obstacles = kept
	container_spots.clear()
	doors.clear()   # 互动门随图拆除（闭态障碍/门板节点都在地图子树内）
	patrol_spots.clear()
	_extract_vis.clear()
	_lever_handle = null
	dam = null
	dam_base = null
	dam_zones = null
	space_map = null
	_map_built = false


func _build_map() -> void:
	if _map_built:
		return
	_map_built = true
	if map_id == "dam":
		_build_dam_map()
	else:
		_build_space_map()
	# 撤离信标 ×5（槽位 id 两图一致：main 常开 / dam 槽=12:00 定时 / paid 付费 /
	# lever 拉闸 / tunnel 槽=常开第二点；点位与名称按图，开放状态 main 每局切）
	for eid in ["main", "dam", "paid", "lever", "tunnel"]:
		var pos := _extract_pos_of(eid)
		var col := Color(1.0, 0.78, 0.25) if eid == "paid" \
				else (Color(0.3, 0.7, 1.0) if eid == "lever" else Color(0.25, 1.0, 0.45))
		_extract_vis[eid] = _build_extract(pos, col)
	_build_lever(lever_pos)
	# 地表植被最后撒：本图障碍/点位都已登记，才能避开建筑与撤离位
	_scatter_ground_cover()
	# 静态陈设合批（第四阶段性能门槛 D：出生点绘制调用 < 800）——必须最后做：
	# 之前的装配/PBR 换皮都要先落定
	batch_stats = BATCH.run(self)


func _extract_pos_of(eid: String) -> Vector3:
	match eid:
		"main":
			return extract_pos
		"dam":
			return extract2_pos
		"paid":
			return paid_pos
		"lever":
			return lever_ext_pos
	return tunnel_pos


## 零号大坝（缺省图）：中心巷道/过渡/荒野道具 + 坝体三件 + 大坝五处撤离位
func _build_dam_map() -> void:
	for e in CENTER_PROPS:
		_place_prop(e)
	for e in MID_PROPS:
		_place_prop(e)
	for e in WILD_PROPS:
		_place_prop(e)
	_scatter_decor()
	for zone in CONTAINER_XZ:
		for p in CONTAINER_XZ[zone]:
			var v: Vector2 = p
			container_spots.append({"pos": Vector3(v.x, 0.0, v.y), "zone": zone})
	for zone in PATROL_XZ:
		for p in PATROL_XZ[zone]:
			var v: Vector2 = p
			patrol_spots.append({"pos": Vector3(v.x, 0.0, v.y), "zone": zone})
	# 大坝分区（北缘地标，坝轴线东西向）：硬结构 HDDam 先装配、坝底陈设 HDDamBase 后
	# （建造计划契约 DAM 先 BASE 后）；两件自带 _built 幂等护栏，重复 build() 不翻倍。
	# 视觉 add_child(self)，障碍/容器点/巡逻点由两件 append 进本类容器
	# （hd_loot.gd:141-143 同款鸭子注入），随后 main.gd loot/soldiers build 消费
	dam = HDDAM_SCRIPT.new()
	add_child(dam)
	dam.build(self)
	dam_base = HDDAM_BASE_SCRIPT.new()
	add_child(dam_base)
	dam_base.build(self)
	# 四新区最后装配（DAM→BASE→ZONES 次序：中环四区陈设在坝体/坝底之后，
	# 障碍与点位 append 顺序不影响 wall_hit/搜索语义，只保证节点树层级稳定）
	dam_zones = HDDAM_ZONES_SCRIPT.new()
	add_child(dam_zones)
	dam_zones.build(self)
	extract_pos = HDData.EXTRACT_POS
	extract2_pos = HDData.DAM_EXTRACT_POS
	paid_pos = HDData.PAID_EXTRACT_POS
	lever_ext_pos = HDData.LEVER_EXTRACT_POS
	tunnel_pos = HDData.TUNNEL_EXTRACT_POS
	lever_pos = HDData.LEVER_POS
	spawn_pos = HDData.SPAWN_POINTS[0]
	# 攀爬点 + 互动门（2026-12-29 用户「地图增加可跳跃攀爬的地方 + 互动的门」）
	# ——主撤离广场 / 大坝撤离广场两处攀爬箱堆；主撤离必经检查门（闭态出厂，
	# 教开门）+ 军营隧道口门（开态，AI 路径不挡）+ 付费撤离大门（闭态）
	add_climb_stack(133.5, 20.0, 0.0)
	add_climb_stack(97.0, -90.0, 90.0)
	add_door(124.0, 24.0, 0.0, false)
	add_door(-118.0, -38.4, 90.0, true)
	add_door(-137.0, -90.0, 0.0, false)


## 航天基地（第二图）：整图建造归 hd_space_map.gd（照 hd_dam_zones 先例：
## 视觉挂本类、障碍/点位 append）；撤离五处 = 中控楼北常开 / 观景坪 12:00 定时 /
## 绝密通道付费 / 试车场尾门拉闸（电闸在试车场中控室）/ 宿舍停车场常开
func _build_space_map() -> void:
	space_map = HDSPACE_SCRIPT.new()
	add_child(space_map)
	space_map.build(self)
	extract_pos = HDData.SPACE_EXTRACT_MAIN
	extract2_pos = HDData.SPACE_EXTRACT_TIMED
	paid_pos = HDData.SPACE_EXTRACT_PAID
	lever_ext_pos = HDData.SPACE_EXTRACT_LEVER
	tunnel_pos = HDData.SPACE_EXTRACT_DORM
	lever_pos = HDData.SPACE_LEVER_POS
	spawn_pos = HDData.SPACE_SPAWN_POINTS[0]
	# 攀爬点 + 互动门（航天基地）：中控楼北门广场箱堆 / 宿舍停车场箱堆；
	# 中控楼北门检查门（闭态）+ 绝密通道大门（闭态——付费撤离的门面）
	add_climb_stack(4.5, -93.0, 0.0)
	add_climb_stack(-113.0, -71.0, 90.0)
	add_door(0.0, -93.0, 0.0, false)
	add_door(135.0, 112.0, 0.0, false)


## 按图取表（main/大厅消费；dam 返回值与旧全局表逐项一致——缺省行为零变化）
func map_name() -> String:
	return str(HDData.MAP_NAMES.get(map_id, map_id))


func spawn_points() -> Array:
	return HDData.SPAWN_POINTS if map_id == "dam" else HDData.SPACE_SPAWN_POINTS


func airdrop_points() -> Array:
	return HDData.AIRDROP_POINTS if map_id == "dam" else HDData.SPACE_AIRDROP_POINTS


func boss_defs() -> Array:
	return HDData.BOSSES if map_id == "dam" else HDData.SPACE_BOSSES


## 进靶馆模式：雾拉近/环境光稍暗/夕阳压弱（室内氛围）；回大厅/行动恢复。
## 集成者用 has_method("set_indoor") 探测调用。户外值随天气变体乘数走（阶段 C）。
func set_indoor(on: bool) -> void:
	if _env == null:
		return
	_indoor = on
	_apply_atmos()


## 应用昼夜/天气变体（阶段 C）：HDData.RAID_VARIANTS[id]——太阳能量/色/俯角、
## 环境光、雾密度乘户外常量；雨变体挂雨粒子（update_rain 每帧跟玩家）。
## 未知 id 回落晴朗。室内（靶馆）优先保持室内氛围，变体乘数在出馆时生效。
func apply_variant(id: String) -> void:
	_variant = id
	_var_def = HDData.RAID_VARIANTS.get(id, {}) if HDData.RAID_VARIANTS.has(id) else {}
	_apply_atmos()
	if _rain != null:
		_rain.visible = bool(_var_def.get("rain", false)) and not _indoor


## 大气三件套统一落点：indoor 用室内常量；户外 = OUTDOOR_* × 变体乘数
func _apply_atmos() -> void:
	if _env == null:
		return
	if _indoor:
		_env.fog_density = INDOOR_FOG
		_env.ambient_light_energy = INDOOR_AMB
		if _sun != null:
			_sun.light_energy = INDOOR_SUN
		return
	var fog_m := float(_var_def.get("fog", 1.0))
	var amb_m := float(_var_def.get("amb", 1.0))
	var sun_m := float(_var_def.get("sun", 1.0))
	_env.fog_density = OUTDOOR_FOG * fog_m
	_env.ambient_light_energy = OUTDOOR_AMB * amb_m
	if _sun != null:
		_sun.light_energy = OUTDOOR_SUN * sun_m
		if _var_def.has("sun_color"):
			_sun.light_color = _var_def["sun_color"]
		else:
			_sun.light_color = Color(1.0, 0.96, 0.9)
		if _var_def.has("sun_rot_x"):
			_sun.rotation_degrees = Vector3(float(_var_def["sun_rot_x"]),
					_sun.rotation_degrees.y, 0.0)
		else:
			_sun.rotation_degrees = Vector3(-40.0, _sun.rotation_degrees.y, 0.0)


## 雨粒子跟玩家（main._process 调）：发射盒罩住玩家周围 26m，进馆隐藏
func update_rain(player_pos: Vector3) -> void:
	if _rain == null or not _rain.visible:
		return
	_rain.position = Vector3(player_pos.x, player_pos.y + 12.0, player_pos.z)


## 分区（合同/品质/精英/危险横幅共用）：dam = 距原点 d<=80 中心危险区 /
## 大坝矩形 / d>112 荒野 / 其间过渡（HDData.DANGER_R 同源）；大坝矩形分支优先于
## wild 裁决（矩形西北角距原点 >112 仍判 dam，防坝区点漏进荒野表）。
## space = 核心区围墙院 + 发射工位坪（center 高价值区）→ 东侧工业带 L 形 +
## 北部控制点中控楼/桥（dam 厂区带）→ d>135 图缘荒野（wild）→ 其间过渡（mid）
func zone_at(x: float, z: float) -> String:
	if map_id != "dam":
		return _zone_space(x, z)
	var d := Vector2(x, z).length()
	if d <= HDData.DANGER_R:
		return "center"
	if x >= -130.0 and x <= 105.0 and z >= -118.0 and z <= -84.0:
		return "dam"
	if d > WILD_R:
		return "wild"
	return "mid"


## 航天基地分区矩形（hd_space_map.gd 落位同源）：
## center = 核心区围墙院 x∈[-37,37]×z∈[-37,41] + 发射工位坪 x∈[-35,35]×z∈[91,141]
## dam = 东侧工业带 x∈[56,116]×z∈[-60,98] + 北部控制点 x∈[-17,17]×z∈[-95,-33]
func _zone_space(x: float, z: float) -> String:
	if x >= -37.0 and x <= 37.0 and z >= -37.0 and z <= 41.0:
		return "center"
	if x >= -35.0 and x <= 35.0 and z >= 91.0 and z <= 141.0:
		return "center"
	if x >= 56.0 and x <= 116.0 and z >= -60.0 and z <= 98.0:
		return "dam"
	if x >= -17.0 and x <= 17.0 and z >= -95.0 and z <= -33.0:
		return "dam"
	if Vector2(x, z).length() > 135.0:
		return "wild"
	return "mid"


## 撤离点列表（主撤离 + 大坝广场第二撤离）：main._step_mission 取最近点判定读条，
## 开局/离场逻辑不改——圈内距离判定与单点语义一致（test 断言 size==2）
func extract_list() -> Array:
	return [extract_pos, extract2_pos]


## 全部撤离点定义（槽位机制两图一致；名称/点位按图——指南针/简报/罗盘读它）
func extract_defs() -> Array:
	if map_id != "dam":
		return [
			{"id": "main", "pos": extract_pos, "name": "中控楼北"},
			{"id": "dam", "pos": extract2_pos, "name": "观景坪"},
			{"id": "paid", "pos": paid_pos, "name": "绝密通道"},
			{"id": "lever", "pos": lever_ext_pos, "name": "试车场尾门"},
			{"id": "tunnel", "pos": tunnel_pos, "name": "宿舍停车场"},
		]
	return [
		{"id": "main", "pos": extract_pos, "name": "撤离"},
		{"id": "dam", "pos": extract2_pos, "name": "大坝撤离"},
		{"id": "paid", "pos": paid_pos, "name": "付费撤离"},
		{"id": "lever", "pos": lever_ext_pos, "name": "拉闸撤离"},
		{"id": "tunnel", "pos": tunnel_pos, "name": "隧道撤离"},
	]


## 撤离信标状态：open 原色常亮 / closed 暗红（本局有但尚未开放）/ off 全灭（本局不开）
func set_extract_state(id: String, state: String) -> void:
	if not _extract_vis.has(id):
		return
	var v: Dictionary = _extract_vis[id]
	var col: Color = v["col"]
	var on := state != "off"
	for n in v["nodes"]:
		(n as Node3D).visible = on
	if not on:
		return
	var c := col if state == "open" else Color(0.75, 0.18, 0.12)
	for m in v["mats"]:
		var sm := m as StandardMaterial3D
		sm.emission = c
		sm.albedo_color = c * 0.2
	var lt := v["light"] as OmniLight3D
	lt.light_color = c
	lt.light_energy = 2.4 if state == "open" else 0.8


## 电闸手柄：拉下（pulled）后向下转 100°
func set_lever_pulled(pulled: bool) -> void:
	if _lever_handle != null:
		_lever_handle.rotation.z = deg_to_rad(100.0) if pulled else 0.0   # 朝屋内扳下


## 是否在靶馆矩形内（含墙体；-Z 纵深 210 / +Z 后区 15 非对称）
func in_hall(x: float, z: float) -> bool:
	var c := HDData.HALL_CENTER
	return absf(x - c.x) <= HALL_HX \
			and z >= c.z - HALL_BACK and z <= c.z + HALL_FRONT


## 是否处于图外独立空间（靶馆，2026-10-31 用户定案「独立空间，不与任何地图
## 连在一起」）：馆体在 ±170 图界外 (1100,1100)，馆内必须豁免地图钳制
## （hd_player.update 调用——否则馆内出生的玩家每帧被拽回地图角，相机跟飞）；
## 馆体四墙+吊顶全是障碍，封闭空间内不跑钳制也出不去
func in_separate_space(p: Vector3) -> bool:
	return in_hall(p.x, p.z)


## 是否处于地下域（y 低于馆顶 -1.94）：语义判断保留（ground_height 的
## hint 守卫阈值同源）
func in_underground(p: Vector3) -> bool:
	return p.y < HALL_FLOOR_Y + HALL_H - 0.5


## 地面高度（分层采样）：地表 0 / 馆体矩形带 y_hint 守卫（馆在图外，
## 守卫仍保留——探针/传送先落地下域再采样，语义与地表行走分层不变）
func ground_height(x: float, z: float, y_hint := 100.0) -> float:
	# 馆体矩形：仅地下域生效（hint ≥ 馆顶 = 地表行走不受脚下馆体影响）
	if in_hall(x, z):
		if y_hint < HALL_FLOOR_Y + HALL_H - 0.5:
			return HALL_FLOOR_Y
		return 0.0
	# solid 攀爬顶面（2026-12-29 攀爬系统）：采样点脚下 solid 障碍（箱堆/平台）
	# 顶面在 hint+0.3 步高容差以内的最高者 = 地面——跳上箱顶落地、箱顶行走、
	# 走边坠落（pos.y > gh 走空中重力支）全链消费。非 solid 障碍不参与
	# （老道具保留地面可穿行的既有语义）；hint 高于顶面 = 站在其上
	var g := 0.0
	for ob in obstacles:
		if not ob.get("solid", false) or ob.get("off", false):
			continue
		if absf(x - float(ob["cx"])) > float(ob["hx"]) \
				or absf(z - float(ob["cz"])) > float(ob["hz"]):
			continue
		var top := float(ob["top"])
		if top <= y_hint + 0.3 and top > g:
			g = top
	return g


## 附近障碍子集（onfoot push_out 每帧调用，线性扫 + 外扩矩形快筛）
func obstacles_near(x: float, z: float) -> Array:
	var arr: Array = []
	for ob in obstacles:
		if absf(x - float(ob["cx"])) > float(ob["hx"]) + NEAR_R:
			continue
		if absf(z - float(ob["cz"])) > float(ob["hz"]) + NEAR_R:
			continue
		arr.append(ob)
	return arr


## 射线对全部障碍做 2D(xz) 线段-AABB 相交 + 高度过滤，返回命中距离（无墙 = max_d）
func wall_hit(from: Vector3, dir: Vector3, max_d: float) -> float:
	var best := max_d
	for ob in obstacles:
		if ob.get("off", false):
			continue   # 互动门开态：门板障碍旁路（可穿过/可看见）
		var d := _ray_aabb(from, dir, ob, best)
		if d < best:
			best = d
	return best


# ================= 环境与大地 =================

## 白天光照架构 v2（第 5 轮架构级重做）——四层渲染体系对位目标图实拍观感：
## ① PhysicalSkyMaterial 物理大气散射天空（瑞利/米氏：天顶饱和蓝连续渐变到
##    地平暖白、太阳方向自然光晕——替换三色渐变插值的 ProceduralSky 塑料感）；
## ② 双色温打光：暖主阳 (-40,25) + 冷天光补光 (无阴影反向)——阴影偏冷蓝、
##    受光面偏暖的电影级对比；
## ③ 全局间接光 SSIL（暗面获得周围暖沙色反弹，混凝土读作实体而非平涂）+
##    SSAO（垛间凹槽竖条纹）；
## ④ 体积雾（低密度暖色前向散射：坝脚与远区大气纵深、逆光发亮）+ 普通指数雾
##    （远山变浅）+ 调色分级（饱和 1.18/对比 1.06——评审「暖沙色调高饱和」直接解）
func _build_env() -> void:
	# —— 暖主阳（唯一投影光源，天空太阳绑定此节点方向） ——
	_sun = DirectionalLight3D.new()
	_sun.light_color = Color(1.0, 0.96, 0.9)   # 正午偏暖白（强日照）
	_sun.light_energy = OUTDOOR_SUN
	_sun.rotation_degrees = Vector3(-40.0, 25.0, 0.0)   # 中午偏斜：阴影落画面左侧
	var hdri: Texture2D = load(SKY_HDRI) if ResourceLoader.exists(SKY_HDRI) else null
	_hdri_on = hdri != null
	if _hdri_on:
		_sun.rotation_degrees = HDRI_SUN_ROT
	_sun.shadow_enabled = true
	# 2026-10 性能定案（用户要求 ≥55 帧）：spawn 朝坝 16→36 帧的元凶是阴影
	# 渲染——300m 阴影距离 + 默认 4096 贴图让上千坝体分件全量进 shadow pass。
	# 三刀：①阴影距离 300→160（坝顶远景阴影本就看不清，明暗由 AOsuffice）
	# ②blur 1.0→0.6（贴图带宽减负）③PSSM 斜切 2 段（默认 4 段对大静态场景
	# 过度细分）；阴影视觉质量靠 bias/opacity 维持，判图以截图回归兜底
	_sun.directional_shadow_max_distance = 120.0
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.shadow_bias = 0.06
	_sun.shadow_blur = 0.6
	_sun.shadow_opacity = 0.9
	# 阴影贴图 4096→2048（ProjectSettings 只能启动前改——main.gd _ready 里
	# 通过 project_settings 无效，改在 project.godot；此处兜底再设一次）
	add_child(_sun)
	_sun.set_meta("keep_map", true)   # 全局件：换图保留
	# —— 冷天光补光（第 5 轮双色温架构）：从主阳反向的半空铺冷蓝天光，
	#    阴影面偏蓝、受光面偏暖——无阴影、低能量，只做暗部染色
	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.62, 0.72, 0.92)
	fill.light_energy = 0.32
	fill.rotation_degrees = Vector3(-38.0, 155.0, 0.0)
	fill.shadow_enabled = false
	fill.visible = not _hdri_on   # HDRI 天空下天光来自真实环境光，假补光会把阴影洗蓝
	add_child(fill)
	fill.set_meta("keep_map", true)
	# —— 雨粒子（阶段 C 雨天变体）：细长雨丝盒发射 26×22×26 罩玩家（update_rain
	#    跟人）、重力下坠；晴朗/夜晚/浓雾不显示——构建一次按变体切可见
	_rain = GPUParticles3D.new()
	_rain.amount = 420
	_rain.lifetime = 1.1
	_rain.visibility_aabb = AABB(Vector3(-14.0, -13.0, -14.0), Vector3(28.0, 26.0, 28.0))
	var rmat := ParticleProcessMaterial.new()
	rmat.direction = Vector3(0.06, -1.0, 0.03)
	rmat.spread = 4.0
	rmat.initial_velocity_min = 17.0
	rmat.initial_velocity_max = 21.0
	rmat.gravity = Vector3(0.0, -6.0, 0.0)
	rmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	rmat.emission_box_extents = Vector3(13.0, 11.0, 13.0)
	_rain.process_material = rmat
	var rq := QuadMesh.new()
	rq.size = Vector2(0.012, 0.55)
	rq.material = StandardMaterial3D.new()
	(rq.material as StandardMaterial3D).albedo_color = Color(0.65, 0.72, 0.8, 0.42)
	(rq.material as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	(rq.material as StandardMaterial3D).billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_rain.draw_pass_1 = rq
	_rain.visible = false
	add_child(_rain)
	_rain.set_meta("keep_map", true)

	# —— 物理大气散射天空（第 3 轮判图 #1：上轮 turbidity 6 把天读成死板灰蓝
	#    一块——回落到 3.5 保地平过渡带，同时瑞利 2.5 拉开天顶饱和蓝↔地平微暖
	#    的连续渐变，配 ground_color 暖一档）——
	var sky_mat := PhysicalSkyMaterial.new()
	sky_mat.rayleigh_coefficient = 2.5    # 瑞利散射：天顶饱和蓝→地平暖白的连续渐变
	sky_mat.mie_coefficient = 0.008       # 米氏散射：太阳方向光晕
	sky_mat.mie_eccentricity = 0.75
	sky_mat.turbidity = 3.5               # 干燥晴天：宽渐变带但不发灰
	sky_mat.ground_color = Color(0.55, 0.47, 0.36)   # 地平暖沙色衔接大地（物理天空单色地面）
	sky_mat.energy_multiplier = 1.1
	var sky := Sky.new()
	sky.sky_material = sky_mat
	if _hdri_on:
		var pano := PanoramaSkyMaterial.new()
		pano.panorama = hdri
		pano.energy_multiplier = 1.0
		sky.sky_material = pano
		sky.radiance_size = Sky.RADIANCE_SIZE_256
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	# 曝光迭代史：第 2 轮判图 #18 过曝死白降 0.4EV（1.1→0.83）；第 3 轮判图 #1
	# 反馈整体偏暗发灰——回调到 −0.22EV（0.92），配环境光提亮半档，保高光不炸
	env.tonemap_exposure = 0.92
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = OUTDOOR_FOG
	# 冷蓝大气透视（对照目标图：远山偏蓝、天空保持蓝天不被雾染）——
	# 原暖霾色 + fog_sky_affect 0.08 是第 5 轮「米色洗白」的元凶之一
	env.fog_light_color = Color(0.72, 0.78, 0.88)
	env.fog_sky_affect = 0.0
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.57, 0.5)
	env.ambient_light_energy = OUTDOOR_AMB
	if _hdri_on:
		# 写实化：环境光/反射取实拍天空（不再是一块固定米色），
		# SDFGI 实时全局光照——墙角、门洞、厂房内部按真实遮挡变暗，
		# 地面暖沙色反弹到墙面（代码场景无需烘焙，Forward+ 可用）
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_sky_contribution = 1.0
		env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		env.sdfgi_enabled = true
		env.sdfgi_use_occlusion = true
		env.sdfgi_cascades = 4
		env.sdfgi_min_cell_size = 0.2
		env.sdfgi_energy = 1.0
		env.sdfgi_bounce_feedback = 0.5
		env.tonemap_exposure = 0.85
	env.ssao_enabled = true          # 垛间凹槽/洞龛深色竖条纹（评审 #8）
	env.ssao_intensity = 2.6         # 第 2 轮判图 #18：上调补接触阴影（帐篷/设备底部悬浮感）
	env.ssil_enabled = true          # 屏幕空间间接光：暗面暖沙色反弹（第 5 轮架构）
	env.ssil_intensity = 0.6
	# 体积雾：只留低密度冷白前向散射做坝脚纵深（0.012 暖沙色曾把全帧洗成米色）；
	# 第 4 轮判图 #7：0.004×160m 在中景叠出「灰霾」且远山白化断层——密度减半、
	# 深度推远到 260m：近景≈0、中景薄散射、远山保轮廓（分层感的另一半）
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0018
	env.volumetric_fog_albedo = Color(0.88, 0.92, 1.0)
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 260.0
	# 调色分级（第 5 轮架构）：饱和/对比一键对位「暖沙色高饱和」（评审 #6 终解）
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.18
	if _hdri_on:
		# 写实化：去掉「高饱和」调色（实拍贴图自带真实色彩，再 +18% 饱和就是卡通感）
		env.adjustment_contrast = 1.0
		env.adjustment_saturation = 1.0
	env.glow_enabled = true          # 信标/灯板泛光
	env.glow_intensity = 0.5
	env.glow_hdr_threshold = 1.05
	_env = env
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	we.set_meta("keep_map", true)
	# —— 全图大盒反射探针（第 3 轮判图 #2：玻璃幕墙 metallic 材质在纯 ambient
	#    环境下是死色——一个大范围 ONCE 烘焙探针让 sky 渐变进玻璃/金属反射，
	#    一次性烘焙零每帧开销；游客中心幕墙「上半幅映天色」由它兑现）——
	var probe := ReflectionProbe.new()
	probe.size = Vector3(320.0, 120.0, 320.0)
	probe.position = Vector3(0.0, 60.0, 0.0)
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.intensity = 0.8
	probe.box_projection = true
	add_child(probe)
	probe.set_meta("keep_map", true)
	if not _hdri_on:
		_build_clouds()   # 噪声云带只给物理天空兜底用；实拍天空自带真实云


## 高空云带 ×3（评审 #7 丝缕白云的工程内替代：ProceduralSkyMaterial 无
## sky_cover 属性——4.7 运行时报 Invalid assignment 曾致回归挂死，见上）。
## unshaded 半透明噪声 PlaneMesh 平铺高空：cast_shadow OFF 不投地面影，
## 距 ref 相机 250~350m 经暖霾（fog 0.004）衰减成淡丝缕，正对目标图
## 左上/中上天区；远高于山脊顶 72 与塔吊顶 80，不遮挡
const CLOUD_BANDS := [
	{"y": 155.0, "x": 10.0, "z": -170.0, "w": 420.0, "d": 60.0},
	{"y": 175.0, "x": -90.0, "z": -240.0, "w": 520.0, "d": 80.0},
	{"y": 165.0, "x": 130.0, "z": -210.0, "w": 380.0, "d": 55.0},
	# 第 3 轮判图 #11：第 4 条低空近侧带（y120,z+40）在 new1 低机位读出水平
	# 拉伸贴片——抬升并挪到坝后中景纵深位（y145/z-100），拉伸读法消失
	{"y": 145.0, "x": -20.0, "z": -100.0, "w": 300.0, "d": 46.0},
]

func _build_clouds() -> void:
	var cn := FastNoiseLite.new()
	cn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	cn.frequency = 0.008
	cn.fractal_octaves = 4
	cn.seed = 20261013
	var ctex := NoiseTexture2D.new()
	ctex.width = 512
	ctex.height = 512
	ctex.seamless = true
	ctex.noise = cn
	var cramp := Gradient.new()
	cramp.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
	cramp.set_color(1, Color(1.0, 1.0, 1.0, 0.92))   # 第 2 轮判图 #20：云可读性上调
	ctex.color_ramp = cramp
	var cm := StandardMaterial3D.new()
	cm.albedo_texture = ctex
	cm.albedo_color = Color(0.98, 0.98, 1.0, 0.95)
	cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	for cb in CLOUD_BANDS:
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(cb["w"], cb["d"])
		pm.material = cm
		mi.mesh = pm
		mi.position = Vector3(cb["x"], cb["y"], cb["z"])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.set_meta("keep_map", true)


## 大地平面：300×300 浅色戈壁滩 + 程序化细噪点（battle_map.gd 同款 NoiseTexture2D）
## 白天对位提亮：目标图地面是日照下的浅沙色，albedo 乘噪点后约原色
func _build_ground() -> void:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.02
	n.fractal_octaves = 4
	n.seed = 20261006
	var tex := NoiseTexture2D.new()
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	tex.noise = n
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.68, 0.63, 0.53))
	ramp.set_color(1, Color(1.0, 1.0, 1.0))
	tex.color_ramp = ramp
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.52, 0.45, 0.35)   # 浅沙色戈壁（第 2 轮判图 #18：
	# 0.6,0.52,0.4 过曝死白——压暗一档防「白模」感，乘噪点后仍读浅沙）
	mat.albedo_texture = tex
	mat.uv1_scale = Vector3(7.0, 7.0, 1.0)   # 低频大尺度斑块破纯色（第 2 轮 20→7）
	mat.roughness = 1.0
	mat.metallic_specular = 0.0   # 干燥地面不反射天空
	var plane := PlaneMesh.new()
	plane.size = Vector2(GROUND_SIZE, GROUND_SIZE)
	plane.material = mat
	var sand := PBR.maps("sand")
	if not sand.is_empty():
		# 写实化：实拍砾沙 PBR（颜色/法线/ARM）。两种尺度叠加 + 60m 大斑块明暗，
		# 打散 2.5m 周期的重复感；原噪声图降级为大斑块遮罩
		var sm := ShaderMaterial.new()
		sm.shader = _ground_shader()
		sm.set_shader_parameter("albedo_tex", sand["diff"])
		sm.set_shader_parameter("normal_tex", sand["nor"])
		sm.set_shader_parameter("arm_tex", sand["arm"])
		sm.set_shader_parameter("macro_tex", tex)
		plane.material = sm
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	add_child(mi)
	mi.set_meta("keep_map", true)   # 大地平面：全局件，换图保留


## 地表着色器：世界 XZ 平铺（与 PlaneMesh 的 UV/切线同向，法线贴图方向正确）
func _ground_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float tile_m = 2.6;
uniform float macro_m = 70.0;
uniform vec3 tint = vec3(1.02, 0.98, 0.92);
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 uv = wpos.xz / tile_m;
	vec2 uv2 = wpos.xz / (tile_m * 3.3) + vec2(0.37, 0.71);
	float far = smoothstep(12.0, 70.0, length(VERTEX));
	vec3 a1 = texture(albedo_tex, uv).rgb;
	vec3 a2 = texture(albedo_tex, uv2).rgb;
	float macro = texture(macro_tex, wpos.xz / macro_m).r;
	ALBEDO = mix(a1, a1 * 0.5 + a2 * 0.5, far) * tint * mix(0.82, 1.1, macro);
	vec3 arm = texture(arm_tex, uv).rgb;
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = mix(arm.g, 0.95, far);
	METALLIC = 0.0;
	SPECULAR = 0.35;
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = mix(1.2, 0.4, far);
}
"""
	return sh


# ================= 边界与登记 =================

## 地图边界四面隐形高墙（只登记 obstacles，无视觉）——两图同界，keep 保留
func _build_boundary() -> void:
	_add_obstacle(0.0, -(BOUND + 1.0), BOUND + 2.0, 1.0, 40.0, 0.0, true)
	_add_obstacle(0.0, BOUND + 1.0, BOUND + 2.0, 1.0, 40.0, 0.0, true)
	_add_obstacle(-(BOUND + 1.0), 0.0, 1.0, BOUND + 2.0, 40.0, 0.0, true)
	_add_obstacle(BOUND + 1.0, 0.0, 1.0, BOUND + 2.0, 40.0, 0.0, true)


func _add_obstacle(cx: float, cz: float, hx: float, hz: float,
		top := 40.0, bot := 0.0, keep := false, solid := false) -> void:
	var ob := {"cx": cx, "cz": cz, "hx": hx, "hz": hz, "top": top, "bot": bot}
	if keep:
		ob["keep_map"] = true
	if solid:
		ob["solid"] = true   # 攀爬顶面：ground_height 站立 + 推出 on-top 豁免
	obstacles.append(ob)


## 摆一个道具条目（摆位表 Dictionary → 实例 + 保守 AABB 登记）
func _place_prop(e: Dictionary) -> void:
	var scl := Vector3.ONE
	if e.has("s"):
		var s := float(e["s"])
		scl = Vector3(s, s, s)
	_prop_place(String(e["n"]), float(e["x"]), float(e["z"]), float(e.get("r", 0.0)),
			scl, e.get("t", Color.WHITE), float(e.get("y", 0.0)),
			float(e.get("chx", -1.0)), float(e.get("chz", -1.0)))


## 摆一个 Blender 道具：贴地、绕 Y 旋转、缩放；GLB 失败退化同尺寸兜底盒。
## chx/chz>=0 时碰撞用覆盖值（枯树只挡树干）；朝向旋转的道具取保守 AABB。
func _prop_place(name: String, x: float, z: float, rot_y: float, scl: Vector3,
		tint := Color.WHITE, y_off := 0.0, col_hx := -1.0, col_hz := -1.0) -> Node3D:
	var dims: Vector3 = PROP_DIMS[name]
	var node: Node3D
	var ps: PackedScene = _prop_scene(name)
	# 残骸里每隔一辆换成盖布旧车（同尺寸车位：1.8×1.4×4.4 m），工业区更有生活痕迹
	var swap_name := name
	if name == "wreck" and int(absf(x * 7.0 + z * 3.0)) % 2 == 0:
		swap_name = "covered_car"
	var ph: PackedScene = _ph_scene(str(PH_SWAP.get(swap_name, "")))
	if ph != null:
		node = Node3D.new()
		node.position = Vector3(x, y_off, z)
		node.rotation.y = rot_y
		node.scale = scl
		if name == "rocks":
			# 原岩堆是 13.6m 长条：三块巨石沿长轴错落拼出同样的轮廓
			_fit_into(node, ph.instantiate(), Vector3(4.6, 2.2, 3.3), Vector3(-4.5, 0, 0.2), 0.4)
			_fit_into(node, ph.instantiate(), Vector3(4.2, 1.7, 3.0), Vector3(0.2, 0, -0.3), 2.1)
			_fit_into(node, ph.instantiate(), Vector3(4.6, 2.0, 3.2), Vector3(4.4, 0, 0.1), 4.0)
		else:
			_fit_into(node, ph.instantiate(), dims, Vector3.ZERO, 0.0)
		add_child(node)
	elif ps != null:
		node = ps.instantiate()
		node.position = Vector3(x, y_off, z)
		node.rotation.y = rot_y
		node.scale = scl
		_dress_prop(node, name, tint)
		add_child(node)
	else:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(dims.x * scl.x, dims.y * scl.y, dims.z * scl.z)
		bm.material = _fallback_mat(name)
		mi.mesh = bm
		mi.position = Vector3(x, y_off + dims.y * 0.5 * scl.y, z)
		mi.rotation.y = rot_y
		add_child(mi)
		node = mi
	# 碰撞：默认全包围盒，朝向取保守 AABB（注册进 obstacles）
	var hx := dims.x * 0.5 * scl.x
	var hz := dims.z * 0.5 * scl.z
	if col_hx >= 0.0:
		hx = col_hx
	if col_hz >= 0.0:
		hz = col_hz
	var c := absf(cos(rot_y))
	var s := absf(sin(rot_y))
	_add_obstacle(x, z, hx * c + hz * s, hx * s + hz * c, y_off + dims.y * scl.y, y_off)
	return node


## GLB 预载缓存（battlefield.gd 存在性检查同款：load 失败退化兜底盒不炸）
## 地表植被点缀：只撒在中环/荒野空地（避开障碍物外扩 1.5m、出生点、撤离点、
## 靶馆入口），固定种子可复现；按 50m 分块建 MultiMesh，120m 外淡出
func _scatter_ground_cover() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261017
	var keep_out: Array = [spawn_pos, extract_pos, extract2_pos, paid_pos, lever_ext_pos, tunnel_pos,
			Vector3(120.0, 0.0, 154.0)]
	keep_out.append_array(spawn_points())
	for spec in GROUND_COVER:
		var ps := PBR.scene(str(spec["path"]))
		if ps == null:
			continue
		var parts: Array = PBR.meshes_of(ps)
		var chunks := {}   # Vector2i -> Array[Transform3D]
		var placed := 0
		var tries := 0
		while placed < int(spec["n"]) and tries < int(spec["n"]) * 12:
			tries += 1
			var x := rng.randf_range(-BOUND + 4.0, BOUND - 4.0)
			var z := rng.randf_range(-BOUND + 4.0, BOUND - 4.0)
			var zone := zone_at(x, z)
			if zone != "mid" and zone != "wild":
				continue
			var ok := true
			for kp in keep_out:
				if Vector2(x - kp.x, z - kp.z).length() < 7.0:
					ok = false
					break
			if ok:
				for ob in obstacles:
					if absf(x - float(ob["cx"])) < float(ob["hx"]) + 1.5 \
							and absf(z - float(ob["cz"])) < float(ob["hz"]) + 1.5 \
							and float(ob["top"]) < 30.0:
						ok = false
						break
			if not ok:
				continue
			var sc := rng.randf_range(float(spec["smin"]), float(spec["smax"]))
			var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU)
					.scaled(Vector3(sc, sc * float(spec["sy"]), sc)), Vector3(x, 0.0, z))
			var key := Vector2i(int(floor(x / COVER_CHUNK)), int(floor(z / COVER_CHUNK)))
			if not chunks.has(key):
				chunks[key] = []
			chunks[key].append(xf)
			placed += 1
		for key in chunks:
			var xfs: Array = chunks[key]
			for part in parts:
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = part["mesh"]
				mm.instance_count = xfs.size()
				for i in xfs.size():
					mm.set_instance_transform(i, (xfs[i] as Transform3D) * (part["xf"] as Transform3D))
				var mmi := MultiMeshInstance3D.new()
				mmi.multimesh = mm
				mmi.visibility_range_end = 120.0
				mmi.visibility_range_end_margin = 15.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
				add_child(mmi)


## 写实化小件点缀（纯装饰、不登记碰撞）：每辆残骸/盖布车旁一只旧轮胎，
## 每隔一个木箱放一个铁油壶——生活痕迹，不改任何掩体与点位
func _scatter_decor() -> void:
	var tyre := _ph_scene(PH_TYRE)
	var can := _ph_scene(PH_JERRYCAN)
	var k := 0
	for list in [CENTER_PROPS, MID_PROPS, WILD_PROPS]:
		for e in list:
			var n: String = e["n"]
			var r: float = float(e.get("r", 0.0))
			var off := Vector3.ZERO
			var ps: PackedScene = null
			var size := 0.75
			if n == "wreck" and tyre != null:
				off = Vector3(1.7, 0.0, -1.2)
				ps = tyre
			elif n == "crate" and can != null and k % 2 == 0:
				off = Vector3(0.9, 0.0, 0.5)
				ps = can
				size = 0.5
			if n == "crate":
				k += 1
			if ps == null:
				continue
			var holder := Node3D.new()
			holder.position = Vector3(float(e["x"]), 0.0, float(e["z"])) \
					+ off.rotated(Vector3.UP, r)
			add_child(holder)
			_fit_into(holder, ps.instantiate(), Vector3.ONE * size, Vector3.ZERO,
					r + 0.7 + float(k) * 1.3)


## 实拍模型（gltf）加载缓存；路径空或加载失败返回 null（调用方回退原 GLB）
func _ph_scene(path: String) -> PackedScene:
	if path == "":
		return null
	if not _ph_scenes.has(path):
		_ph_scenes[path] = load(path) if ResourceLoader.exists(path) else null
		if _ph_scenes[path] == null:
			push_warning("[烽火地带] 实拍模型缺失：%s（另一台电脑请 git lfs pull，暂用原模型）" % path)
	return _ph_scenes[path]


## 把模型等比缩放进 box（宽×高×深）里：底面贴地、XZ 居中于 offset，绕 Y 转 yaw
func _fit_into(parent: Node3D, inst: Node3D, box: Vector3, offset: Vector3,
		yaw: float) -> void:
	var bb := _local_aabb(inst)
	var sz := bb.size
	var k := minf(box.y / maxf(sz.y, 0.001),
			minf(box.x / maxf(sz.x, 0.001), box.z / maxf(sz.z, 0.001)))
	var pivot := Node3D.new()
	pivot.position = offset
	pivot.rotation.y = yaw
	parent.add_child(pivot)
	var c := bb.get_center()
	inst.scale = Vector3.ONE * k
	inst.position = Vector3(-c.x * k, -bb.position.y * k, -c.z * k)
	pivot.add_child(inst)
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## 子网格在 root 本地空间的合并包围盒（不依赖入树）
func _local_aabb(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		if m.mesh == null:
			continue
		var t := Transform3D()
		var q: Node = m
		while q != root and q != null:
			if q is Node3D:
				t = (q as Node3D).transform * t
			q = q.get_parent()
		var a: AABB = t * m.get_aabb()
		out = a if first else out.merge(a)
		first = false
	return out


## 道具材质写实化：按材质名换实拍 PBR（集装箱漆面用中性铁皮按原色着色），
## 同时乘上摆放色 tint；贴图缺失时退回原来的纯乘色逻辑
func _dress_prop(node: Node3D, name: String, tint: Color) -> void:
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		for si in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(si)
			if not (m is StandardMaterial3D):
				continue
			var sm := m as StandardMaterial3D
			var kind: String = str(PROP_PBR.get(sm.resource_name, ""))
			if name == "container" and sm.resource_name == "Paint":
				kind = "container"
			if name in ["barn", "warehouse"] and sm.resource_name == "Paint":
				kind = "corrugated"
			var t: StandardMaterial3D = sm.duplicate()
			if sm.resource_name in TINTABLE:
				t.albedo_color = sm.albedo_color * tint
			var dressed := kind != "" and PBR.dress(t, kind)
			if dressed or sm.resource_name in TINTABLE and tint != Color.WHITE:
				mi.set_surface_override_material(si, t)


func _prop_scene(name: String) -> PackedScene:
	if not _prop_scenes.has(name):
		var path: String = PROP_DIR + name + ".glb"
		_prop_scenes[name] = load(path) if ResourceLoader.exists(path) else null
		if _prop_scenes[name] == null:
			push_warning("[烽火地带] 道具模型加载失败：%s（暂用盒子代替）" % path)
	return _prop_scenes[name]


## 可染色材质（Paint/Plaster/Concrete/TankPaint/Canvas）克隆后乘色（battle_map 同款）
func _tint(node: Node3D, tint: Color) -> void:
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		for si in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(si)
			if m is StandardMaterial3D and (m as StandardMaterial3D).resource_name in TINTABLE:
				var t: StandardMaterial3D = (m as StandardMaterial3D).duplicate()
				t.albedo_color = (m as StandardMaterial3D).albedo_color * tint
				mi.set_surface_override_material(si, t)


func _fallback_mat(name: String) -> StandardMaterial3D:
	if not _fallback_mats.has(name):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = FALLBACK_COLOR.get(name, Color(0.54, 0.51, 0.45))
		mat.roughness = 0.95
		_fallback_mats[name] = mat
	return _fallback_mats[name]


# ================= 撤离点 =================

## 撤离信标（参数化点位，主撤离/大坝第二撤离复用）：绿色发光柱 + 地面绿环 + 绿光点光
func _build_extract(p: Vector3, col: Color = Color(0.25, 1.0, 0.45)) -> Dictionary:
	var pole := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.12
	cm.bottom_radius = 0.12
	cm.height = EXTRACT_BEACON_H
	pole.mesh = cm
	var pm := StandardMaterial3D.new()
	pm.albedo_color = col * 0.2
	pm.emission_enabled = true
	pm.emission = col
	pm.emission_energy_multiplier = 2.2
	cm.material = pm
	pole.position = p + Vector3(1.6, EXTRACT_BEACON_H * 0.5, 1.2)
	add_child(pole)
	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = 2.4
	light.omni_range = 9.0
	light.position = p + Vector3(1.6, EXTRACT_BEACON_H + 0.3, 1.2)
	add_child(light)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 2.6
	tm.outer_radius = 3.0
	var rm := StandardMaterial3D.new()
	rm.albedo_color = col * 0.25
	rm.emission_enabled = true
	rm.emission = col
	rm.emission_energy_multiplier = 1.1
	tm.material = rm
	ring.mesh = tm
	ring.position = p + Vector3(0.0, 0.06, 0.0)
	add_child(ring)
	pole.set_meta("no_batch", true)   # 局内按开关改色/显隐：不进静态合批
	ring.set_meta("no_batch", true)
	return {"mats": [pm, rm], "light": light, "col": col, "nodes": [pole, light, ring]}


## 电闸（变电站主控楼内东墙）：配电箱 + 黄黑警示框 + 手柄（拉下后转角，set_lever_pulled）
func _build_lever(p: Vector3) -> void:
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.18, 0.9, 0.6)
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.32, 0.35, 0.3)
	bmat.roughness = 0.6
	bmat.metallic = 0.5
	bm.material = bmat
	box.mesh = bm
	box.position = Vector3(p.x + 0.8, 1.35, p.z)
	add_child(box)
	var frame := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(0.02, 1.0, 0.7)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.9, 0.72, 0.1)
	fmat.emission_enabled = true
	fmat.emission = Color(0.9, 0.72, 0.1)
	fmat.emission_energy_multiplier = 0.4
	fm.material = fmat
	frame.mesh = fm
	frame.position = Vector3(p.x + 0.9, 1.35, p.z)
	add_child(frame)
	_lever_handle = Node3D.new()
	_lever_handle.set_meta("no_batch", true)   # 拉闸时转动：不进静态合批
	_lever_handle.position = Vector3(p.x + 0.68, 1.45, p.z)
	add_child(_lever_handle)
	var hm := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.025
	cm.bottom_radius = 0.025
	cm.height = 0.36
	var hmat := StandardMaterial3D.new()
	hmat.albedo_color = Color(0.75, 0.12, 0.08)
	cm.material = hmat
	hm.mesh = cm
	hm.position = Vector3(0.0, 0.18, 0.0)
	_lever_handle.add_child(hm)

# ================= 室内靶馆 =================

## 靶场 2.0 参考图重做（2026-10-31）：混凝土壳 44×5×225（-Z 210 靶道 +
## +Z 15 后区）+ 玻璃/钢框隔断 ×3 + 青绿台面射击台 ×3 + 横梁与成排长条
## 灯组 + 黄色射道标线/编号 + 25~200m 距离标记 + 尽端沙堆挡弹坡 + 涂鸦/
## 红牌/橙光龛/缆线卷/弹药箱/监控点缀。壳体/隔断/射击台注册 obstacles
## （射击台 0.95m、隔断 2.2m——眼高 1.62 的弹道从台上方过）；完全封闭，
## 独立空间只靠传送进出。
func _build_hall() -> void:
	var c := HDData.HALL_CENTER
	var cx := c.x
	var cz := c.z
	# ---- 材质族（参考图：冷灰蓝主调 + 黄/橙点缀 + 青绿台面）----
	var mat_concrete := StandardMaterial3D.new()
	mat_concrete.albedo_color = Color(0.56, 0.55, 0.53)
	mat_concrete.roughness = 0.95
	var mat_steel := StandardMaterial3D.new()
	mat_steel.albedo_color = Color(0.24, 0.25, 0.27)
	mat_steel.roughness = 0.55
	mat_steel.metallic = 0.45
	var mat_glass := StandardMaterial3D.new()
	mat_glass.albedo_color = Color(0.62, 0.8, 0.78, 0.26)
	mat_glass.roughness = 0.15
	mat_glass.metallic = 0.1
	mat_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mat_sand := StandardMaterial3D.new()
	mat_sand.albedo_color = Color(0.63, 0.53, 0.34)
	mat_sand.roughness = 1.0
	var mat_yellow := StandardMaterial3D.new()
	mat_yellow.albedo_color = Color(0.85, 0.66, 0.1)
	mat_yellow.roughness = 0.8
	var mat_white := StandardMaterial3D.new()
	mat_white.albedo_color = Color(0.9, 0.9, 0.88)
	mat_white.roughness = 0.9
	var mat_bench := StandardMaterial3D.new()
	mat_bench.albedo_color = Color(0.3, 0.62, 0.54)
	mat_bench.roughness = 0.6
	var mat_olive := StandardMaterial3D.new()
	mat_olive.albedo_color = Color(0.36, 0.38, 0.24)
	mat_olive.roughness = 0.85
	var mat_cable := StandardMaterial3D.new()
	mat_cable.albedo_color = Color(0.72, 0.58, 0.12)
	mat_cable.roughness = 0.8
	var mat_orange := StandardMaterial3D.new()
	mat_orange.albedo_color = Color(0.5, 0.24, 0.06)
	mat_orange.emission_enabled = true
	mat_orange.emission = Color(1.0, 0.5, 0.16)
	mat_orange.emission_energy_multiplier = 1.1
	var mat_red := StandardMaterial3D.new()
	mat_red.albedo_color = Color(0.42, 0.1, 0.08)
	mat_red.emission_enabled = true
	mat_red.emission = Color(0.8, 0.14, 0.1)
	mat_red.emission_energy_multiplier = 0.5
	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.albedo_color = Color(0.9, 0.88, 0.8)
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color(0.98, 0.95, 0.85)
	lamp_mat.emission_energy_multiplier = 2.0
	# 三角洲新靶场涂装族（2026-12-26 用户「内部要鲜艳」）：G.T.I. 招牌配色
	# 橙 + 蓝 + 白，灯箱/光带用发光材质
	var mat_orange_p := StandardMaterial3D.new()
	mat_orange_p.albedo_color = Color(0.93, 0.36, 0.09)
	mat_orange_p.roughness = 0.5
	var mat_blue_p := StandardMaterial3D.new()
	mat_blue_p.albedo_color = Color(0.16, 0.40, 0.75)
	mat_blue_p.roughness = 0.55
	var mat_white_p := StandardMaterial3D.new()
	mat_white_p.albedo_color = Color(0.92, 0.92, 0.9)
	mat_white_p.roughness = 0.7
	var mat_upper_p := StandardMaterial3D.new()
	mat_upper_p.albedo_color = Color(0.82, 0.82, 0.80)   # 上半墙暖白（亮馆主调）
	mat_upper_p.roughness = 0.85
	var mat_floor_blue := StandardMaterial3D.new()
	mat_floor_blue.albedo_color = Color(0.3, 0.55, 0.85)
	mat_floor_blue.roughness = 0.8
	var mat_dark_pad := StandardMaterial3D.new()
	mat_dark_pad.albedo_color = Color(0.2, 0.21, 0.23)   # CQB 房深色胶垫地坪
	mat_dark_pad.roughness = 0.9
	var mat_glow_teal := StandardMaterial3D.new()
	mat_glow_teal.albedo_color = Color(0.08, 0.26, 0.24)
	mat_glow_teal.emission_enabled = true
	mat_glow_teal.emission = Color(0.3, 0.9, 0.8)
	mat_glow_teal.emission_energy_multiplier = 1.1
	var mat_glow_orange := StandardMaterial3D.new()
	mat_glow_orange.albedo_color = Color(0.5, 0.2, 0.04)
	mat_glow_orange.emission_enabled = true
	mat_glow_orange.emission = Color(1.0, 0.45, 0.1)
	mat_glow_orange.emission_energy_multiplier = 1.3

	# ---- 地坪 / 吊顶 / 四面墙（225 全长；-Z 尽端墙 + 沙堆挡弹坡）----
	var z_mid := cz + (HALL_FRONT - HALL_BACK) * 0.5
	var z_len := HALL_BACK + HALL_FRONT
	_hall_box(cx, HALL_FLOOR_Y - 0.15, z_mid, HALL_HX * 2.0, 0.3, z_len, mat_concrete)
	_hall_box(cx, HALL_FLOOR_Y + HALL_H + 0.15, z_mid,
			HALL_HX * 2.0, 0.3, z_len, mat_concrete)
	_add_obstacle(cx, z_mid, HALL_HX, z_len * 0.5,
			HALL_FLOOR_Y + HALL_H + 0.3, HALL_FLOOR_Y + HALL_H, true)
	_hall_box(cx, HALL_FLOOR_Y + HALL_H * 0.5, cz - HALL_BACK + HALL_WALL_T * 0.5,
			HALL_HX * 2.0, HALL_H, HALL_WALL_T, mat_concrete)
	_add_obstacle(cx, cz - HALL_BACK + HALL_WALL_T * 0.5, HALL_HX,
			HALL_WALL_T * 0.5, HALL_FLOOR_Y + HALL_H, HALL_FLOOR_Y - 0.3, true)
	# +Z 墙（射击线后方整面无门——独立空间只走传送）/ 西东墙 + 立柱节奏
	_hall_box(cx, HALL_FLOOR_Y + HALL_H * 0.5, cz + HALL_FRONT - HALL_WALL_T * 0.5,
			HALL_HX * 2.0, HALL_H, HALL_WALL_T, mat_concrete)
	_add_obstacle(cx, cz + HALL_FRONT - HALL_WALL_T * 0.5, HALL_HX,
			HALL_WALL_T * 0.5, HALL_FLOOR_Y + HALL_H, HALL_FLOOR_Y - 0.3, true)
	for side in [-1.0, 1.0]:
		var wx: float = cx + side * (HALL_HX - HALL_WALL_T * 0.5)
		_hall_box(wx, HALL_FLOOR_Y + HALL_H * 0.5, z_mid,
				HALL_WALL_T, HALL_H, z_len, mat_concrete)
		_add_obstacle(wx, z_mid, HALL_WALL_T * 0.5, z_len * 0.5,
				HALL_FLOOR_Y + HALL_H, HALL_FLOOR_Y - 0.3, true)
		var pz0 := cz + 8.0
		var pi_n := 0
		while pz0 > cz - HALL_BACK + 6.0:
			# 立柱蓝橙交替 + 白顶帽（涂装节奏；柱体仍在墙带内，无新增障碍）
			_hall_box(wx, HALL_FLOOR_Y + HALL_H * 0.5, pz0, 0.62, HALL_H, 0.62,
					mat_blue_p if pi_n % 2 == 0 else mat_orange_p)
			_hall_box(wx, HALL_FLOOR_Y + HALL_H - 0.45, pz0, 0.68, 0.5, 0.68, mat_white_p)
			pi_n += 1
			pz0 -= 14.0

	# ---- 尽端沙堆挡弹坡（参考图土黄挡土坡：沙带 + 斜坡板）----
	_hall_box(cx, HALL_FLOOR_Y + 0.06, cz - HALL_BACK + 3.2,
			HALL_HX * 2.0, 0.12, 6.0, mat_sand)
	var berm := MeshInstance3D.new()
	var berm_m := BoxMesh.new()
	berm_m.size = Vector3(HALL_HX * 2.0, 0.5, 9.0)
	berm_m.material = mat_sand
	berm.mesh = berm_m
	berm.rotation.x = deg_to_rad(-54.0)
	berm.position = Vector3(cx, HALL_FLOOR_Y + 2.1, cz - HALL_BACK + 4.6)
	add_child(berm)
	berm.set_meta("keep_map", true)

	# ---- 横梁（每 12m）+ 长条灯组（3 列 × 每 14m）+ 暖白点光（每 30m）----
	var bz := cz + 9.0
	while bz > cz - HALL_BACK + 5.0:
		_hall_box(cx, HALL_FLOOR_Y + HALL_H - 0.35, bz,
				HALL_HX * 2.0 - 1.0, 0.35, 0.35, mat_steel)
		bz -= 12.0
	var lz := cz + 7.0
	while lz > cz - HALL_BACK + 5.0:
		for lx in [-7.0, 0.0, 7.0]:
			_hall_box(cx + lx, HALL_FLOOR_Y + HALL_H - 0.12, lz, 0.5, 0.08, 9.5, lamp_mat)
		lz -= 14.0
	var oz := cz + 5.0
	while oz > cz - HALL_BACK + 10.0:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.96, 0.88)
		l.light_energy = 1.15
		l.omni_range = 32.0
		l.position = Vector3(cx, HALL_FLOOR_Y + HALL_H - 0.6, oz)
		add_child(l)
		l.set_meta("keep_map", true)
		oz -= 30.0

	# ---- 玻璃/钢框隔断 ×2（射击线分道；玻璃不登记障碍=子弹可穿，
	#      整体一道障碍挡人；2.2m 高金属框+青绿玻璃；道距拉开后 ±3 分道）----
	for dx in [-3.0, 3.0]:
		var px: float = cx + dx
		_hall_box(px, HALL_FLOOR_Y + 1.25, cz + HALL_FIRE_DZ, 0.05, 1.9, 5.7, mat_glass)
		_hall_box(px, HALL_FLOOR_Y + 2.22, cz + HALL_FIRE_DZ, 0.12, 0.14, 6.0, mat_orange_p)
		_hall_box(px, HALL_FLOOR_Y + 0.3, cz + HALL_FIRE_DZ, 0.5, 0.6, 6.0, mat_steel)
		_hall_box(px, HALL_FLOOR_Y + 0.625, cz + HALL_FIRE_DZ, 0.2, 0.05, 5.7,
				mat_glow_teal,   # 分道青绿光带（S12 电子屏同色，夜/雾里也读得出道位）
				"lane_glow_l" if dx < 0.0 else "lane_glow_r")
		for pz in [cz + HALL_FIRE_DZ - 3.0, cz + HALL_FIRE_DZ + 3.0]:
			_hall_box(px, HALL_FLOOR_Y + 1.1, pz, 0.14, 2.2, 0.14, mat_steel)
		_add_obstacle(px, cz + HALL_FIRE_DZ, 0.12, 3.0, HALL_FLOOR_Y + 2.2,
				HALL_FLOOR_Y - 0.1, true)

	# ---- 射击台 ×3（青绿台面 0.95m 高，眼高弹道从上方过；橙架腿；随道距 ±6 摆）----
	for lx in [-6.0, 0.0, 6.0]:
		var bx: float = cx + lx
		_hall_box(bx, HALL_FLOOR_Y + 0.91, cz + HALL_FIRE_DZ - 1.0, 0.9, 0.08, 0.7, mat_bench)
		for lz2 in [-0.25, 0.25]:
			_hall_box(bx, HALL_FLOOR_Y + 0.44, cz + HALL_FIRE_DZ - 1.0 + lz2,
					0.08, 0.88, 0.08, mat_orange_p)
		_add_obstacle(bx, cz + HALL_FIRE_DZ - 1.0, 0.45, 0.35,
				HALL_FLOOR_Y + 0.95, HALL_FLOOR_Y - 0.1, true)

	# ---- 地面：射击线黄黑警示条 + 黄色射道纵线 ×3 + 射道编号 1/2/3 ----
	var hy := HALL_FLOOR_Y + 0.02
	for k in 13:
		var sx := cx - 12.0 + float(k) * 2.0
		var bm := StandardMaterial3D.new()
		bm.albedo_color = Color(0.78, 0.6, 0.12) if k % 2 == 0 else Color(0.12, 0.12, 0.12)
		bm.roughness = 0.85
		_hall_box(sx, hy, cz + HALL_FIRE_DZ + 1.6, 2.0, 0.02, 0.4, bm)
	for dx in [-3.0, 3.0]:
		_hall_box(cx + dx, HALL_FLOOR_Y + 0.02, cz - 26.0, 0.09, 0.02, 68.0, mat_yellow)
	for i in 3:
		var lane_no := Label3D.new()
		lane_no.text = "%d" % (i + 1)
		lane_no.font_size = 240
		lane_no.pixel_size = 0.006
		lane_no.modulate = Color(0.9, 0.72, 0.1)
		lane_no.outline_size = 12
		lane_no.rotation.x = -PI * 0.5
		lane_no.position = Vector3(cx + float(i) * 6.0 - 6.0,
				HALL_FLOOR_Y + 0.03, cz + HALL_FIRE_DZ + 3.2)
		add_child(lane_no)
		lane_no.set_meta("keep_map", true)

	# ---- 距离标记（25/50/100/150/200m：白色横线 + 西侧地面数字）----
	for d in [25, 50, 100, 150, 200]:
		var mz := cz + HALL_FIRE_DZ - float(d)
		_hall_box(cx, HALL_FLOOR_Y + 0.025, mz, HALL_HX * 2.0 - 2.0, 0.02, 0.14, mat_white)
		var dm := Label3D.new()
		dm.text = "%dm" % d
		dm.font_size = 200
		dm.pixel_size = 0.01
		dm.modulate = Color(0.92, 0.92, 0.9)
		dm.outline_size = 10
		dm.rotation.x = -PI * 0.5
		dm.position = Vector3(cx - 9.5, HALL_FLOOR_Y + 0.035, mz + 0.9)
		add_child(dm)
		dm.set_meta("keep_map", true)

	# ---- 内墙涂装（三角洲训练馆配色，鲜艳主调）：橙墙裙 1.1m + 蓝腰带 +
	#      白顶带（两侧墙全长；前后墙同裙带）；尽端墙蓝底挡弹背板（沙堆上方）。
	#      贴墙 7cm 薄板纯视觉，不登记障碍（墙体本身已是障碍）----
	for side in [-1.0, 1.0]:
		var px2: float = cx + side * (HALL_HX - HALL_WALL_T - 0.035)
		_hall_box(px2, HALL_FLOOR_Y + 0.55, z_mid, 0.07, 1.1, z_len - 1.0, mat_orange_p,
				"paint_skirt_l" if side < 0.0 else "paint_skirt_r")
		_hall_box(px2, HALL_FLOOR_Y + 1.22, z_mid, 0.07, 0.24, z_len - 1.0, mat_blue_p)
		# 上半墙暖白大板（1.34..4.30，浅 2cm 贴墙——与裙/带不同面无 z-fight；
		# 立柱前脸 12.44 比板面 12.445 凸 5mm 同样无共面）
		_hall_box(px2, HALL_FLOOR_Y + 2.82, z_mid, 0.07, 2.96, z_len - 1.0, mat_upper_p)
	for wz2 in [cz - HALL_BACK + HALL_WALL_T + 0.035, cz + HALL_FRONT - HALL_WALL_T - 0.035]:
		_hall_box(cx, HALL_FLOOR_Y + 0.55, wz2, HALL_HX * 2.0 - 1.2, 1.1, 0.07, mat_orange_p)
		_hall_box(cx, HALL_FLOOR_Y + 1.22, wz2, HALL_HX * 2.0 - 1.2, 0.24, 0.07, mat_blue_p)
		_hall_box(cx, HALL_FLOOR_Y + 2.82, wz2, HALL_HX * 2.0 - 1.2, 2.96, 0.07, mat_upper_p)
	_hall_box(cx, HALL_FLOOR_Y + 3.0, cz - HALL_BACK + HALL_WALL_T + 0.035,
			HALL_HX * 2.0 - 1.2, 2.4, 0.07, mat_blue_p)   # 尽端挡弹背板（200m 处也有颜色锚）
	# ---- 背墙标语（射击线后 +Z 墙，转身即见）：白底板 + 橙 G.T.I. + 蓝底白字
	#      「射击训练场」（S12 靶场电子屏同款青绿在分道光带）----
	var bwall_z: float = cz + HALL_FRONT - HALL_WALL_T - 0.06
	_hall_box(cx, HALL_FLOOR_Y + 2.5, bwall_z, HALL_HX * 2.0 - 2.4, 2.6, 0.1, mat_white_p)
	var gti := Label3D.new()
	gti.text = "G.T.I."
	gti.font_size = 560
	gti.pixel_size = 0.01
	gti.modulate = Color(0.95, 0.42, 0.08)
	gti.outline_size = 20
	gti.rotation.y = PI
	gti.position = Vector3(cx, HALL_FLOOR_Y + 2.75, bwall_z - 0.12)
	add_child(gti)
	gti.set_meta("keep_map", true)
	var gti_sub := Label3D.new()
	gti_sub.text = "射击训练场 · FIRE TRAINING RANGE"
	gti_sub.font_size = 90
	gti_sub.pixel_size = 0.008
	gti_sub.modulate = Color(0.95, 0.95, 0.93)
	gti_sub.outline_size = 6
	gti_sub.rotation.y = PI
	gti_sub.position = Vector3(cx, HALL_FLOOR_Y + 1.72, bwall_z - 0.12)
	add_child(gti_sub)
	gti_sub.set_meta("keep_map", true)
	_hall_box(cx, HALL_FLOOR_Y + 1.72, bwall_z - 0.05, 6.4, 0.55, 0.04, mat_blue_p)
	# ---- 射道灯箱编号 ×3（射击线上方吊装：橙发光箱 + 白字，面朝 -Z 射手）----
	for li in 3:
		var lx3: float = cx + float(li) * 6.0 - 6.0
		_hall_box(lx3, HALL_FLOOR_Y + 4.55, cz + HALL_FIRE_DZ, 0.05, 0.9, 0.05, mat_steel)
		var lbox := MeshInstance3D.new()
		var lbm2 := BoxMesh.new()
		lbm2.size = Vector3(0.55, 0.55, 0.1)
		lbm2.material = mat_glow_orange
		lbox.mesh = lbm2
		lbox.name = "pad_lightbox_%d" % (li + 1)
		lbox.set_meta("no_batch", true)   # 回归寻址件：不进静态合批
		lbox.position = Vector3(lx3, HALL_FLOOR_Y + 3.75, cz + HALL_FIRE_DZ)
		add_child(lbox)
		lbox.set_meta("keep_map", true)
		var lb_no := Label3D.new()
		lb_no.text = str(li + 1)
		lb_no.font_size = 210
		lb_no.pixel_size = 0.004
		lb_no.modulate = Color(0.99, 0.97, 0.93)
		lb_no.rotation.y = PI
		lb_no.position = Vector3(lx3, HALL_FLOOR_Y + 3.75, cz + HALL_FIRE_DZ - 0.056)
		add_child(lb_no)
		lb_no.set_meta("keep_map", true)
	# ---- 地面待射区（射击线身后浅蓝带，与黄黑警示条/黄纵线分层）----
	_hall_box(cx, HALL_FLOOR_Y + 0.015, cz + HALL_FIRE_DZ + 3.4,
			HALL_HX * 2.0 - 1.6, 0.02, 1.6, mat_floor_blue)

	# ---- 墙面点缀（参考图）：西墙涂鸦「A」红圈 + 东墙橙光龛/红牌 ----
	var graff := Label3D.new()
	graff.text = "A"
	graff.font_size = 900
	graff.pixel_size = 0.004
	graff.modulate = Color(0.55, 0.18, 0.14)
	graff.outline_size = 20
	graff.rotation.y = PI * 0.5
	graff.position = Vector3(cx - HALL_HX + 0.7, HALL_FLOOR_Y + 2.8, cz - 4.0)
	add_child(graff)
	graff.set_meta("keep_map", true)
	var g_ring := MeshInstance3D.new()
	var g_tm := TorusMesh.new()
	g_tm.inner_radius = 1.15
	g_tm.outer_radius = 1.32
	g_tm.material = mat_red
	g_ring.mesh = g_tm
	g_ring.rotation.y = PI * 0.5
	g_ring.position = Vector3(cx - HALL_HX + 0.62, HALL_FLOOR_Y + 2.8, cz - 4.0)
	add_child(g_ring)
	g_ring.set_meta("keep_map", true)
	_hall_box(cx + HALL_HX - 0.35, HALL_FLOOR_Y + 2.3, cz - 6.0, 0.2, 1.4, 2.6, mat_orange)
	var ol := OmniLight3D.new()
	ol.light_color = Color(1.0, 0.55, 0.25)
	ol.light_energy = 0.8
	ol.omni_range = 12.0
	ol.position = Vector3(cx + HALL_HX - 2.0, HALL_FLOOR_Y + 2.6, cz - 6.0)
	add_child(ol)
	ol.set_meta("keep_map", true)
	_hall_box(cx + HALL_HX - 0.32, HALL_FLOOR_Y + 3.4, cz + 2.0, 0.16, 0.55, 1.5, mat_red)
	var sign := Label3D.new()
	sign.text = "A-7"
	sign.font_size = 90
	sign.pixel_size = 0.004
	sign.modulate = Color(0.95, 0.9, 0.85)
	sign.outline_size = 8
	sign.rotation.y = -PI * 0.5
	sign.position = Vector3(cx + HALL_HX - 0.45, HALL_FLOOR_Y + 3.4, cz + 2.0)
	add_child(sign)
	sign.set_meta("keep_map", true)

	# ---- CQB 室内近战房（后区东侧，2026-12-26 用户「后面专门还有一个小房间，
	#      里面也有几个小人」）：矩形/门洞见 HDData.CQB_*——三面墙 + 门楣 +
	#      平顶 + 深色地垫 + 室内暖灯，房内 3 个假人在 hd_targets.CQB_DUMMIES。
	#      墙/楣/顶登记障碍（人与子弹都挡，门口视线通）；门洞净宽 2m 可走进 ----
	var qx0: float = cx + HDData.CQB_X0
	var qx1: float = cx + HDData.CQB_X1
	var qz0: float = cz + HDData.CQB_Z0
	var qz1: float = cz + HDData.CQB_Z1
	var qwt := 0.15
	var qh := HALL_H
	var qd_a: float = cz + HDData.CQB_DOOR_C - HDData.CQB_DOOR_W * 0.5
	var qd_b: float = cz + HDData.CQB_DOOR_C + HDData.CQB_DOOR_W * 0.5
	var qtop: float = HALL_FLOOR_Y + qh
	_hall_box((qx0 + qx1) * 0.5, HALL_FLOOR_Y + qh * 0.5, qz0 - qwt * 0.5,
			qx1 - qx0 + qwt * 2.0, qh, qwt, mat_upper_p, "cqb_wall_n")
	_add_obstacle((qx0 + qx1) * 0.5, qz0 - qwt * 0.5, (qx1 - qx0 + qwt * 2.0) * 0.5,
			qwt * 0.5, qtop, HALL_FLOOR_Y - 0.3, true)
	_hall_box((qx0 + qx1) * 0.5, HALL_FLOOR_Y + qh * 0.5, qz1 + qwt * 0.5,
			qx1 - qx0 + qwt * 2.0, qh, qwt, mat_upper_p, "cqb_wall_s")
	_add_obstacle((qx0 + qx1) * 0.5, qz1 + qwt * 0.5, (qx1 - qx0 + qwt * 2.0) * 0.5,
			qwt * 0.5, qtop, HALL_FLOOR_Y - 0.3, true)
	_hall_box(qx0 - qwt * 0.5, HALL_FLOOR_Y + qh * 0.5, (qz0 - qwt + qd_a) * 0.5,
			qwt, qh, qd_a - qz0 + qwt, mat_upper_p, "cqb_wall_w1")
	_add_obstacle(qx0 - qwt * 0.5, (qz0 - qwt + qd_a) * 0.5, qwt * 0.5,
			(qd_a - qz0 + qwt) * 0.5, qtop, HALL_FLOOR_Y - 0.3, true)
	_hall_box(qx0 - qwt * 0.5, HALL_FLOOR_Y + qh * 0.5, (qd_b + qz1 + qwt) * 0.5,
			qwt, qh, qz1 + qwt - qd_b, mat_upper_p, "cqb_wall_w2")
	_add_obstacle(qx0 - qwt * 0.5, (qd_b + qz1 + qwt) * 0.5, qwt * 0.5,
			(qz1 + qwt - qd_b) * 0.5, qtop, HALL_FLOOR_Y - 0.3, true)
	_hall_box(qx0 - qwt * 0.5, HALL_FLOOR_Y + qh - 0.5, cz + HDData.CQB_DOOR_C,
			qwt, 1.0, HDData.CQB_DOOR_W, mat_steel, "cqb_lintel")
	_add_obstacle(qx0 - qwt * 0.5, cz + HDData.CQB_DOOR_C, qwt * 0.5,
			HDData.CQB_DOOR_W * 0.5, qtop, HALL_FLOOR_Y + qh - 1.0, true)
	_hall_box((qx0 + qx1) * 0.5, HALL_FLOOR_Y + qh - 0.12, (qz0 + qz1) * 0.5,
			qx1 - qx0 + qwt * 2.0, 0.24, qz1 - qz0 + qwt * 2.0, mat_concrete,
			"cqb_roof")
	_add_obstacle((qx0 + qx1) * 0.5, (qz0 + qz1) * 0.5, (qx1 - qx0 + qwt * 2.0) * 0.5,
			(qz1 - qz0 + qwt * 2.0) * 0.5, qtop + 0.12, qtop - 0.12, true)
	# 深色胶垫地坪 + 室内暖光 + 门口蓝底白字招牌（面朝射击线）
	_hall_box((qx0 + qx1) * 0.5, HALL_FLOOR_Y + 0.015, (qz0 + qz1) * 0.5,
			qx1 - qx0 - 0.2, 0.02, qz1 - qz0 - 0.2, mat_dark_pad)
	var qlight := OmniLight3D.new()
	qlight.light_color = Color(1.0, 0.95, 0.86)
	qlight.light_energy = 1.1
	qlight.omni_range = 11.0
	qlight.position = Vector3((qx0 + qx1) * 0.5, HALL_FLOOR_Y + qh - 0.9,
			(qz0 + qz1) * 0.5)
	add_child(qlight)
	qlight.set_meta("keep_map", true)
	_hall_box(qx0 - qwt - 0.04, HALL_FLOOR_Y + 3.3, cz + HDData.CQB_DOOR_C,
			0.04, 0.5, 2.2, mat_blue_p, "cqb_sign_board")
	var qsign := Label3D.new()
	qsign.text = "CQB 训练房"
	qsign.font_size = 88
	qsign.pixel_size = 0.004   # 字高 0.35m × 6 字 ≈ 2.2m，与 2.2m 蓝底板同宽
	qsign.modulate = Color(0.96, 0.96, 0.94)
	qsign.rotation.y = -PI * 0.5
	qsign.position = Vector3(qx0 - qwt - 0.09, HALL_FLOOR_Y + 3.3,
			cz + HDData.CQB_DOOR_C)
	add_child(qsign)
	qsign.set_meta("keep_map", true)

	# ---- 道具点缀：缆线卷 ×2 + 弹药箱堆 + 监控摄像头 ×2 ----
	for dz2 in [3.2, 0.8]:
		var drum := MeshInstance3D.new()
		var drum_m := TorusMesh.new()
		drum_m.inner_radius = 0.3
		drum_m.outer_radius = 0.58
		drum_m.material = mat_cable
		drum.mesh = drum_m
		drum.rotation.x = PI * 0.5
		drum.position = Vector3(cx - 10.5, HALL_FLOOR_Y + 0.58, cz + dz2)
		add_child(drum)
		drum.set_meta("keep_map", true)
	for bp in [Vector3(-10.0, 0.25, 5.5), Vector3(-9.2, 0.25, 5.2),
			Vector3(-9.6, 0.75, 5.35)]:
		_hall_box(cx + bp.x, HALL_FLOOR_Y + bp.y, cz + bp.z, 0.85, 0.5, 0.55, mat_olive)
	for cam_x in [-11.8, 11.8]:
		var cam := MeshInstance3D.new()
		var cam_m := BoxMesh.new()
		cam_m.size = Vector3(0.36, 0.16, 0.22)
		cam_m.material = mat_steel
		cam.mesh = cam_m
		cam.rotation.y = PI + (0.5 if cam_x < 0.0 else -0.5)
		cam.rotation.x = 0.45
		cam.position = Vector3(cx + cam_x, HALL_FLOOR_Y + HALL_H - 0.5, cz + HALL_FRONT - 1.4)
		add_child(cam)
		cam.set_meta("keep_map", true)


## 靶馆构件盒体（纯视觉，不登记 obstacles——由调用方按需登记）；馆体
## 两图同坐标共享（keep_map：set_map 换图保留）。nm 非空 = 挂名字并豁免静态
## 合批（回归按名找涂装件读材质/发光态——不豁免会被 BATCH 合并后连名带节点
## 一起释放，2026-12-26 实锤：灯箱/墙裙节点消失、断言全空）
func _hall_box(x: float, y: float, z: float, w: float, h: float, d: float,
		mat: StandardMaterial3D, nm := "") -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w, h, d)
	bm.material = mat
	mi.mesh = bm
	mi.position = Vector3(x, y, z)
	if nm != "":
		mi.name = nm
		mi.set_meta("no_batch", true)
	add_child(mi)
	mi.set_meta("keep_map", true)


# ================= 互动门 + 攀爬点（2026-12-29 用户「地图增加可跳跃攀爬的地方，
#                              还要有一些可以互动的门」） =================

## 互动门注册表：{pivot, ob, open, x, z}——ob 为门板闭合态障碍（开态 off=true
## 旁路推挡/弹道），pivot 旋转开合（no_batch 豁免合批）；门按图拆除（无 keep_map）
var doors: Array = []


## 互动门：门框（双柱+横梁）+ 门板（合页在左柱，开态绕铰旋转 -110°）+
## 闭合态障碍（挡人/挡弹/挡 AI 视线）。start_open = 初始开态（AI 不可开门，
## 布在巡逻路径上的门一律开态出厂，玩家可 F 关门做掩体）
func add_door(x: float, z: float, yaw_deg: float, start_open := false) -> void:
	var yaw := deg_to_rad(yaw_deg)
	var ax := Vector3(cos(yaw), 0.0, sin(yaw))       # 门轴向（门板横跨方向）
	var w := 2.0
	var h := 2.55
	var door_mat := StandardMaterial3D.new()
	door_mat.albedo_color = Color(0.42, 0.45, 0.47)
	door_mat.roughness = 0.55
	door_mat.metallic = 0.5
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.2, 0.22, 0.24)
	frame_mat.roughness = 0.6
	frame_mat.metallic = 0.4
	# 门框：双柱 + 横梁（视觉件，可进合批）
	for side in [-1.0, 1.0]:
		_hall_box(x + ax.x * side * (w * 0.5 + 0.14), 1.4,
				z + ax.z * side * (w * 0.5 + 0.14), 0.3, 2.8, 0.3, frame_mat)
	_hall_box(x, h + 0.14, z, w + 0.6, 0.28, 0.3, frame_mat)
	# 门板：合页铰支（左柱内沿），闭态横跨门洞；开态绕铰 -110°
	var pivot := Node3D.new()
	pivot.position = Vector3(x - ax.x * w * 0.5, 0.0, z - ax.z * w * 0.5)
	pivot.set_meta("no_batch", true)
	var panel := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(w, h, 0.12)
	pm.material = door_mat
	panel.mesh = pm
	panel.position = Vector3(ax.x * w * 0.5, h * 0.5, ax.z * w * 0.5)
	panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(panel)
	# 门把手 + 琥珀警示条（可读性：一眼认出「这是能动的门」）
	var handle := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.26, 0.05, 0.05)
	hm.material = frame_mat
	handle.mesh = hm
	handle.position = Vector3(ax.x * (w - 0.28), 1.15, ax.z * (w - 0.28))
	pivot.add_child(handle)
	var stripe := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(w - 0.12, 0.09, 0.02)
	var stripe_mat := StandardMaterial3D.new()
	stripe_mat.albedo_color = Color(0.5, 0.2, 0.04)
	stripe_mat.emission_enabled = true
	stripe_mat.emission = Color(1.0, 0.45, 0.1)
	stripe_mat.emission_energy_multiplier = 0.7
	sm.material = stripe_mat
	stripe.mesh = sm
	stripe.position = Vector3(ax.x * w * 0.5, h - 0.28, ax.z * w * 0.5)
	pivot.add_child(stripe)
	add_child(pivot)
	if start_open:
		pivot.rotation.y = deg_to_rad(-110.0)
	# 闭合态障碍（门板横跨门洞；AABB 按轴对齐近似——门只布 0/90/180°）
	var hx: float = absf(ax.x) * w * 0.5 + absf(ax.z) * 0.15
	var hz: float = absf(ax.z) * w * 0.5 + absf(ax.x) * 0.15
	_add_obstacle(x, z, hx, hz, h, 0.0, false)
	var ob: Dictionary = obstacles.back()
	ob["off"] = start_open
	doors.append({"pivot": pivot, "ob": ob, "open": start_open, "x": x, "z": z})


## 最近互动门（水平距离 ≤ r）；无 = -1
func door_near(pos: Vector3, r := 2.3) -> int:
	var best := -1
	var bd := r
	for i in doors.size():
		var d: Dictionary = doors[i]
		var dd := Vector2(pos.x - float(d["x"]), pos.z - float(d["z"])).length()
		if dd <= bd:
			bd = dd
			best = i
	return best


## F 开/关最近的门（r 内有门才动）；有门动了返回 true（main 路由消费）
func toggle_door_near(pos: Vector3, r := 2.3) -> bool:
	var i := door_near(pos, r)
	if i < 0:
		return false
	var d: Dictionary = doors[i]
	d["open"] = not bool(d["open"])
	(d["ob"] as Dictionary)["off"] = bool(d["open"])
	(d["pivot"] as Node3D).rotation.y = deg_to_rad(-110.0) if bool(d["open"]) else 0.0
	return true


## 攀爬箱堆（阶梯三档 0.8/1.6/2.4，沿 yaw 方向排布，末档顶为可站立小平台）：
## 每档独立 solid 障碍——跳上 0.8 档 → 蹲跳/长跳上 1.6 → 上 2.4 平台（跳高
## 0.92m 逐档够格）；solid 顶面 = ground_height 可站立面（见 ground_height）
func add_climb_stack(x: float, z: float, yaw_deg := 0.0) -> void:
	var yaw := deg_to_rad(yaw_deg)
	var ax := Vector3(cos(yaw), 0.0, sin(yaw))
	var crate_mat := StandardMaterial3D.new()
	crate_mat.albedo_color = Color(0.5, 0.38, 0.2)
	crate_mat.roughness = 0.85
	var edge_mat := StandardMaterial3D.new()
	edge_mat.albedo_color = Color(0.5, 0.2, 0.04)
	edge_mat.emission_enabled = true
	edge_mat.emission = Color(1.0, 0.45, 0.1)
	edge_mat.emission_energy_multiplier = 0.55
	var tiers: Array = [0.8, 1.6, 2.4]
	for i in tiers.size():
		var th: float = tiers[i]
		var cx := x + ax.x * float(i) * 1.15
		var cz := z + ax.z * float(i) * 1.15
		var box := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.15, th, 1.15)
		bm.material = crate_mat
		box.mesh = bm
		box.position = Vector3(cx, th * 0.5, cz)
		add_child(box)
		_add_obstacle(cx, cz, 0.575, 0.575, th, 0.0, false, true)
		# 顶面琥珀沿条（攀爬点辨识：一眼看出「这里能上」）
		var edge := MeshInstance3D.new()
		var em := BoxMesh.new()
		em.size = Vector3(1.15, 0.05, 1.15)
		em.material = edge_mat
		edge.mesh = em
		edge.position = Vector3(cx, th + 0.02, cz)
		add_child(edge)


## 附近互动门提示文本（main 每帧喂 prompt；无门 = 空串）
func door_prompt(pos: Vector3, r := 2.3) -> String:
	var i := door_near(pos, r)
	if i < 0:
		return ""
	return "按 F %s门" % ("关" if bool(doors[i]["open"]) else "开")


# ================= 射线 =================

## 射线 vs 单个障碍：2D(xz) 平板求交 + 高度过滤（矮障碍可从上方射过），
## 无命中返回传入的 lim（调用方层层收紧取最近墙）
func _ray_aabb(from: Vector3, dir: Vector3, ob: Dictionary, lim: float) -> float:
	var t0 := 0.0
	var t1 := lim
	var ox := from.x - float(ob["cx"])
	var oz := from.z - float(ob["cz"])
	# X 轴平板
	if absf(dir.x) < 0.000001:
		if absf(ox) > float(ob["hx"]):
			return lim
	else:
		var tax := (-float(ob["hx"]) - ox) / dir.x
		var tbx := (float(ob["hx"]) - ox) / dir.x
		if tax > tbx:
			var tx := tax
			tax = tbx
			tbx = tx
		t0 = maxf(t0, tax)
		t1 = minf(t1, tbx)
		if t0 > t1:
			return lim
	# Z 轴平板
	if absf(dir.z) < 0.000001:
		if absf(oz) > float(ob["hz"]):
			return lim
	else:
		var taz := (-float(ob["hz"]) - oz) / dir.z
		var tbz := (float(ob["hz"]) - oz) / dir.z
		if taz > tbz:
			var tz := taz
			taz = tbz
			tbz = tz
		t0 = maxf(t0, taz)
		t1 = minf(t1, tbz)
		if t0 > t1:
			return lim
	# 高度过滤：弹道在 [t0,t1] 的 y 区间与障碍 [bot,top] 无交集则穿过
	var top: float = float(ob.get("top", 1000.0))
	var bot: float = float(ob.get("bot", 0.0))
	var ya := from.y + dir.y * t0
	var yb := from.y + dir.y * t1
	if minf(ya, yb) > top or maxf(ya, yb) < bot:
		return lim
	return maxf(t0, 0.0)
