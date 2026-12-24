class_name HDGunAR
extends RefCounted
## 步枪册三枪（m4a1/akm/scarh）高模几何体：用 HDGunLib 工具件（倒角盒/螺纹
## 枪管/圆护木/环件/握把/弧匣）重建，替换原 hd_guns.gd 里的 BoxMesh 直角块
## 低模（考证特征逐条保留，见各枪头注释）。
##
## 契约（保持不动）：
## - 入口：hd_guns.gd `_ar_build(id)` 分发到本文件 build(id, mats)，语义不变
##   （未知 id 返回空 Node3D 防御不崩）；_ar_has/_ar_mag_of/_ar_scope_anchor
##   仍在 hd_guns.gd 分发表。
## - 弹匣：静置真匣 = 本文件枪身根下的独立命名节点（mag_stanag/mag_banana/
##   mag_wide，原点=匣顶中心、curved_mag 向下生长、弧向前），换弹动画匣仍由
##   hd_guns 统一挂 holder（_ar_mag_of 三把只切 show=false，pos/size 逐字
##   保留——换弹手锚与掉匣替身缩放沿用原值，同 MK4 先例）。
## - 材质：调用方传参注入（build 收 hd_guns._ar_mats() 字典），本文件零材质
##   创建——材质唯一出处纪律，与 HDGunLib 同约。
##
## 顶点账目（公式口径，循环展开；运行时以 HDGunLib.count_vertices 实测为准）：
##   m4a1   基线 1266（git HEAD 机械清点：29 盒×24 + 10 柱×57）→ 推算 15058
##   akm    基线  819（27 盒×24 +  3 柱×57）→ 推算  8876
##   scarh  基线  900（28 盒×24 +  4 柱×57）→ 推算  9971
##   m14    基线 1557（34 盒×24 + 13 柱×57）→ 公式推算 13837（目标 ≥10000，
##          红线 12456 = 8× 基线，见 HDGunLib.POLY_MIN["m14"]）
##   asval  基线 1878（45 盒×24 + 14 柱×57，新枪无旧模按建模调用清点，
##          逐行确权见 POLY_BASE 注）→ 公式推算 15820、实测 16022
##          （目标 ≥10000 达标，红线 15024 = 8× 基线，见 HDGunLib.POLY_MIN
##          ["asval"]）
##   k416   基线 2247（58 盒×24 + 15 柱×57，新枪无旧模按建模调用清点，
##          逐行确权见 POLY_BASE 注）→ 公式推算 21263、实测以
##          count_vertices 为准（目标 ≥10000，红线 17976 = 8× 基线，见
##          HDGunLib.POLY_MIN["k416"]）
##   an94   基线 3567（56 盒×24 + 39 柱×57，新枪无旧模按建模调用清点，
##          逐行确权见 POLY_BASE 注；柱多因制退器 20 排气孔环 + 星形盘
##          觇孔×5——识别件密度最高的一把）→ 实测以 count_vertices 为准
##          （目标 ≥10000，红线 28536 = 8× 基线，见 HDGunLib.POLY_MIN["an94"]）
##   sr25   基线 4073（2026-10-26 拆自带瞄准镜后按建模调用重清点：旧 4173
##          含镜体筒环件约 100 顶点调用；红线 POLY_MIN 同步 33384→32000，
##          拆镜后实测 32565 仍在红线上）→ 实测以 count_vertices 为准
##          （目标 ≥10000，红线 POLY_MIN["sr25"]）
##   k437   基线 2346（74 盒×24 + 8 柱×57，2026-10-29 商店枪·S4 现役 .300
##          BLK 突击步枪，新枪无旧模按建模调用清点，逐行确权见 POLY_BASE
##          注；柱少因枪管几乎全被护木包住、出厂裸冠——盒多柱少的布局）
##          → 实测以 count_vertices 为准（目标 ≥10000，红线 18776 =
##          8× 基线，见 HDGunLib.POLY_MIN["k437"]）
##   qcq171 基线 2361（77 盒×24 + 9 柱×57，2026-10-30 商店枪·9×19mm 冲锋枪
##          【册属冲锋枪 SMG_IDS，几何体按常规有托布局放本册——hd_guns
##          _smg_build 分发到 AR_LIB.build 同链】，新枪无旧模按建模调用清点，
##          逐行确权见 POLY_BASE 注）→ 实测以 count_vertices 为准（目标
##          ≥10000，红线 18888 = 8× 基线，见 HDGunLib.POLY_MIN["qcq171"]）
##   tenglong 基线 2193（70 盒×24 + 9 柱×57，2026-10-31 商店枪·5.8×42mm 国产
##          QBZ-191「腾龙」突击步枪，新枪无旧模按建模调用清点，逐行确权见
##          POLY_BASE 注；柱少因枪管仅短露段 + 消焰器短鸟笼——盒多柱少布局
##          同 k437/qcq171）→ 实测以 count_vertices 为准（目标 ≥10000，
##          红线 17544 = 8× 基线，见 HDGunLib.POLY_MIN["tenglong"]）
##   ash12  基线 3825（81 盒×24 + 33 柱×57，2026-11-01 商店枪·12.7×55mm
##          无托重弹突击步枪 ASh-12.7/ShAK-12，新枪无旧模按建模调用清点，
##          逐行确权见 POLY_BASE 注；柱多因双室制退器排气孔环×16——识别件
##          密度对照 an94）→ 实测以 count_vertices 为准（目标 ≥10000，
##          红线 30600 = 8× 基线，见 HDGunLib.POLY_MIN["ash12"]）
##   mcxlt  基线 2919（67 盒×24 + 23 柱×57，2026-11-05 商店枪·SIG MCX Spear
##          LT .300 BLK 9 寸 SBR 突击步枪，新枪无旧模按建模调用清点，逐行
##          确权见 POLY_BASE 注；柱多因消音器环带组 + 护木圆散热孔×8 + 双
##          功能托铰接钮销——盒柱均衡布局）→ 实测以 count_vertices 为准
##          （目标 ≥10000，红线 23352 = 8× 基线，见 HDGunLib.POLY_MIN
##          ["mcxlt"]）
##   ar57   基线 2661（80 盒×24 + 13 柱×57，2026-11-27 商店枪·三角洲 S9
##          「回响」赛季 AR57 突击步枪·现实原型 AR-57 上机匣转换套件，新枪
##          无旧模按建模调用清点，逐行确权见 POLY_BASE 注；柱少因枪管几乎
##          全被四面包皮护木包住、裸露段短 + 鸟笼消焰器——盒多柱少布局同
##          k437/tenglong；R1 验收返工 +2 盒〔贴腮板搓纹暗条〕+6 柱〔鸟笼
##          侧壁 3 孔环×2〕，CAL 铭文 Label3D 贴花不进顶点账）→ 实测以
##          count_vertices 为准（目标 ≥10000，红线 21288 = 8× 基线，见
##          HDGunLib.POLY_MIN["ar57"]）
##   kc17   基线 7536（238 盒×24 + 32 柱/环×57；2026-12-24 并册·2026-12-25 R2 看图
##          修订后清点，商店枪·三角洲 S5「破壁」KC17 突击步枪·AM-17 血统紧凑型
##          5.45×39mm，新枪无旧模按建模调用清点，逐行确权见 POLY_BASE 注；盒多因
##          护木真镂空三道通板 + 4 对侧壁肋 + 37 轨齿 seg6 + 枪托下沿连续结构 +
##          弹匣 10 段弧 + 匣侧横肋/方格 ×18 + K 形凸棱 ×10；柱/环 32 = 枪管/销轴/
##          轴座/圆盘 22 + 筒件 4 + 环件 6；含 GUN_LIB.grip 内部 5 盒；Label3D 贴花
##          不入账）→ 实测以 count_vertices 为准（红线 60288 = 8× 基线，见
##          HDGunLib.POLY_MIN["kc17"]）
##   门槛 = 8× 基线，见 HDGunLib.POLY_MIN（test_huodai.gd #27 实测断言）。

const GUN_LIB := preload("res://scripts/hd_gunlib.gd")


## 统一入口：按 id 拼一把枪身根；未知 id 返回空 Node3D（防御不崩）
static func build(id: String, mats: Dictionary) -> Node3D:
	var root := Node3D.new()
	match id:
		"m4a1":
			_m4a1(mats, root)
		"akm":
			_akm(mats, root)
		"scarh":
			_scarh(mats, root)
		"m14":
			_m14(mats, root)
		"asval":
			_ar_asval(mats, root)
		"k416":
			_ar_k416(mats, root)
		"an94":
			_ar_an94(mats, root)
		"sr25":
			_ar_sr25(mats, root)
		"k437":
			_ar_k437(mats, root)
		"qcq171":
			_ar_qcq171(mats, root)
		"tenglong":
			_ar_tenglong(mats, root)
		"ash12":
			_ar_ash12(mats, root)
		"mcxlt":
			_ar_mcxlt(mats, root)
		"ar57":
			_ar_ar57(mats, root)
		"mk47":
			_ar_mk47(mats, root)
		"kc17":
			_ar_kc17(mats, root)
		_:
			pass   # 未知 id：不落任何部件，返回空枪身根
	return root


## M4A1 突击步枪（柯尔特 M4A1 卡宾，5.56×45mm，平顶机匣）考证特征逐条落件
## （HDGunLib 高模重建——基线 1266 → 公式推算 15058，红线 POLY_MIN["m4a1"]）：
## ①全黑配色：黑机匣/黑护木/黑托（polymer 主体 + 近黑金属细节 + 亮钢小件，
##   与 M7 的 FDE 沙色形成枪册最大色差）——机匣/托体倒角盒 s12，直角棱线消除
## ②平顶机匣 + 可拆卸拱形提把（带后照门）：最强辨识件，装在顶轨上
## ③6 段伸缩聚合物托：开筒缓冲管（seg32 壁厚断面）+ 锁环/尾环双 torus +
##   倒角托体 + 侧面斜切楔（梯形侧影）+ 托底板 + 释放钮
## ④三角形准星座：宽基座 + 收顶窄段（三角收顶）+ 双护耳 + 准星柱（M16 血脉）
## ⑤圆形截面护木：seg48 圆管开筒（尾封前开）+ 散热环×3 + 尾部 delta 环
##   （全 torus 环件——「双环散热感」高模语言，对照 MK4 的 M-LOK 槽板）
## ⑥A2 鸟笼消焰器：36 段螺纹枪管 + 开筒消焰器 + 两侧纵槽口 + 前挡环
##   （短，非 M7 的长消音筒）
## ⑦微弯梯形 STANAG 30 发直匣：mag_stanag 独立命名节点 + curved_mag 三段
##   5° 微弧（_ar_mag_of 只切 show=false，pos/size 保留）
## ⑧顶部皮轨楔齿（提把座前后可见）+ 尾部 T 形拉机柄（杆+双翼三件）
static func _m4a1(mats: Dictionary, root: Node3D) -> void:
	var blk: StandardMaterial3D = mats["polymer"]   # ① 纯黑聚合物主体
	var met: StandardMaterial3D = mats["dark"]      # ① 近黑金属细节
	var stl: StandardMaterial3D = mats["steel"]     # ① 亮钢小件提层次
	# ① 平顶机匣上体 + 下机匣（上体顶面就是②⑧的平顶轨座）——倒角盒 s12
	GUN_LIB.chamfer_box(root, blk, Vector3(0.055, 0.065, 0.28),
			Vector3(0, 0.03, -0.01), Vector3.ZERO, 0.0035, 12)
	GUN_LIB.chamfer_box(root, blk, Vector3(0.05, 0.05, 0.18),
			Vector3(0, -0.02, 0.01), Vector3.ZERO, 0.003, 12)
	# ② 拱形提把：拱梁 + 前后支腿 + 提把顶后照门座 + 侧风偏钮（顶 0.103 不变）
	GUN_LIB.chamfer_box(root, met, Vector3(0.05, 0.012, 0.115),
			Vector3(0, 0.084, 0.045), Vector3.ZERO, 0.0015, 6)
	GUN_LIB.chamfer_box(root, met, Vector3(0.046, 0.03, 0.014),
			Vector3(0, 0.066, -0.005), Vector3.ZERO, 0.0012, 4)
	GUN_LIB.chamfer_box(root, met, Vector3(0.046, 0.028, 0.014),
			Vector3(0, 0.066, 0.095), Vector3.ZERO, 0.0012, 4)
	GUN_LIB.chamfer_box(root, met, Vector3(0.016, 0.014, 0.012),
			Vector3(0, 0.096, 0.07), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.01, 0.012, 0.012),
			Vector3(0.031, 0.084, 0.07), Vector3.ZERO, 0.0008, 2)
	# ⑧ 平顶皮轨：轨基 + 连续楔齿×5（提把座前后齿段均可见）
	GUN_LIB.chamfer_box(root, met, Vector3(0.028, 0.014, 0.27),
			Vector3(0, 0.067, -0.01), Vector3.ZERO, 0.0015, 6)
	for i in 5:
		GUN_LIB.chamfer_box(root, met, Vector3(0.031, 0.006, 0.016),
				Vector3(0, 0.077, -0.125 + 0.06 * float(i)), Vector3.ZERO,
				0.0012, 5)
	# ⑧ 尾部 T 形拉机柄（杆 + 双翼三件，区别于 AKM 右侧大柄 / MP5 左置小柄）
	GUN_LIB.chamfer_box(root, met, Vector3(0.03, 0.007, 0.018),
			Vector3(0, 0.064, 0.128), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.006, 0.012),
			Vector3(-0.017, 0.064, 0.128), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.006, 0.012),
			Vector3(0.017, 0.064, 0.128), Vector3.ZERO, 0.0008, 3)
	# ③ 伸缩托：开筒缓冲管（壁厚断面）+ 锁环/尾环双 torus + 倒角托体 +
	#    侧面斜切楔（梯形侧影）+ 托底板 + 释放钮
	GUN_LIB.tube(root, blk, 0.17, 0.038, Vector3(0, 0.012, 0.215),
			Vector3(90, 0, 0), 0.004, 0, null, 3, 32)
	GUN_LIB.torus_ring(root, stl, 0.016, 0.02, Vector3(0, 0.012, 0.148),
			Vector3(90, 0, 0))
	GUN_LIB.torus_ring(root, stl, 0.016, 0.019, Vector3(0, 0.012, 0.205),
			Vector3(90, 0, 0))
	GUN_LIB.chamfer_box(root, blk, Vector3(0.046, 0.08, 0.13),
			Vector3(0, -0.008, 0.28), Vector3.ZERO, 0.003, 12)
	GUN_LIB.chamfer_box(root, blk, Vector3(0.04, 0.05, 0.12),
			Vector3(0, -0.043, 0.285), Vector3(12, 0, 0), 0.002, 6)
	GUN_LIB.chamfer_box(root, met, Vector3(0.05, 0.096, 0.02),
			Vector3(0, -0.022, 0.345), Vector3.ZERO, 0.0015, 6)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.018, 0.028),
			Vector3(0.029, -0.02, 0.3), Vector3.ZERO, 0.0008, 3)
	# ⑤ 圆护木：seg48 圆管开筒（圆截面，尾封前开）+ 三道散热环 +
	#    尾部 delta 环（环件全 torus——「双环散热感」）
	GUN_LIB.tube(root, blk, 0.28, 0.054, Vector3(0, 0.02, -0.3),
			Vector3(90, 0, 0), 0.004, 0, null, 4, 48)
	for i in 3:
		GUN_LIB.torus_ring(root, met, 0.0265, 0.031,
				Vector3(0, 0.02, -0.21 - 0.09 * float(i)), Vector3(90, 0, 0))
	GUN_LIB.torus_ring(root, met, 0.0265, 0.0335, Vector3(0, 0.02, -0.155),
			Vector3(90, 0, 0))
	# ④ 三角形准星座：宽基座 + 收顶窄段（三角收顶）+ 双护耳 + 准星柱
	GUN_LIB.chamfer_box(root, met, Vector3(0.032, 0.028, 0.03),
			Vector3(0, 0.052, -0.455), Vector3.ZERO, 0.001, 4)
	GUN_LIB.chamfer_box(root, met, Vector3(0.02, 0.022, 0.024),
			Vector3(0, 0.077, -0.455), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.006, 0.02, 0.022),
			Vector3(-0.014, 0.072, -0.455), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.006, 0.02, 0.022),
			Vector3(0.014, 0.072, -0.455), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.004, 0.014, 0.005),
			Vector3(0, 0.082, -0.455), Vector3.ZERO, 0.0006, 2)
	# ⑥ 枪管（36 段高分段 + 枪口螺纹环×3 紧贴消焰器后）+ A2 鸟笼消焰器：
	#    开筒内衬亮钢膛 + 两侧纵槽口提示 + 前挡环（短于 M7 消音筒）
	GUN_LIB.barrel(root, met, 0.19, 0.024, Vector3(0, 0.03, -0.535),
			Vector3(90, 0, 0), 3, 36)
	GUN_LIB.tube(root, met, 0.058, 0.03, Vector3(0, 0.03, -0.655),
			Vector3(90, 0, 0), 0.003, 0, stl, 3, 32)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.004, 0.034),
			Vector3(-0.013, 0.03, -0.655), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.004, 0.034),
			Vector3(0.013, 0.03, -0.655), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.torus_ring(root, stl, 0.013, 0.018, Vector3(0, 0.03, -0.68),
			Vector3(90, 0, 0))
	# ⑦ 弹匣井（挂合同 STANAG 直匣：井口 y 顶 -0.092 对动画匣顶 -0.055）+
	#    直匣微弧（独立命名节点 mag_stanag：原点=匣顶中心，动画匣锚
	#    (0.02,-0.14,-0.16) 的匣顶 y=-0.055——5° 三段微弧，弧向前）
	GUN_LIB.chamfer_box(root, blk, Vector3(0.052, 0.092, 0.09),
			Vector3(0, -0.046, -0.16), Vector3.ZERO, 0.002, 6)
	var mag := Node3D.new()
	mag.name = "mag_stanag"
	mag.position = Vector3(0, -0.055, -0.16)
	root.add_child(mag)
	# 弹匣 polymer 近黑（2026-10 二轮判图「M4A1 银白弹匣」：dark 直射渲染
	# 0.4 左右在黑枪身上读作银白——黑聚合物匣通用语义）
	GUN_LIB.curved_mag(mag, mats["polymer"], Vector3(0.05, 0.17, 0.09),
			5.0, 3, 3)
	# 后握把（护圈正后、后倾 20°——A2 握把角，指棱高模握把）：grip() 顶锚
	# = 旋转支点，旧 _add_grip 中心锚迁移矢量式（含 z）：
	# pos = 旧盒心 (0,-0.072,0.085) + Rx(−20°)·(0, 0.044, 0) = (0,-0.0307,0.0700)
	GUN_LIB.grip(root, blk, 0.088, Vector3(0, -0.0307, 0.07), 20.0,
			0.036, 0.05, stl, 3)
	# 护圈 / 扳机 / 前助推器（右后侧 torus 侧钮）/ 抛壳口防挡板
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.008, 0.06),
			Vector3(0, -0.052, 0.03), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.008, 0.024, 0.008),
			Vector3(0, -0.043, 0.035), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.torus_ring(root, met, 0.006, 0.012, Vector3(0.031, 0.038, 0.06),
			Vector3(0, 0, 90))
	GUN_LIB.chamfer_box(root, met, Vector3(0.008, 0.022, 0.02),
			Vector3(0.029, 0.028, 0.015), Vector3.ZERO, 0.0008, 3)


## AKM 突击步枪（7.62×39mm，冲压机匣）考证特征逐条落件（HDGunLib 高模重建
## ——基线 819 → 公式推算 8876，红线 POLY_MIN["akm"]）：
## ①木质三件套：斜切贴腮枪托 + 上护木（包住导气管的通条状木段）+ 下护木
##   （带左右掌肚），胡桃木色——大件全 s12 倒角盒 + 前箍/背带环钢件
## ②大弧度弯月 30 发弹匣（7.62 弧度比 MP5 更大更前倾，「山羊角」）：
##   mag_banana 独立命名节点 + curved_mag 四段 12° 弧（mag_of 只切 show）
## ③斜切枪口制退器：开筒短筒 + 前端斜面楔块（斜切口朝前上，AKM 独有标志）
## ④冲压机匣 + 稍亮机匣盖（分层）+ 前凸弹匣井小盒，侧面铆钉×6
## ⑤右侧大型长杆拉机柄凸出（区别于 MP5 左置小柄 / M4 尾部 T 柄）
## ⑥气块上的准星座带两翼护圈（骑在枪管上方）+ 导气管外露段 + 枪口肩环
## ⑦深灰钢机匣 + 木色件双色分明；表尺座/表尺板（机匣前上方曲射照门）
## ⑧小而直的下置握把（bakelite 橙棕、后倾 16°）
static func _akm(mats: Dictionary, root: Node3D) -> void:
	var rcv: StandardMaterial3D = mats["blued"]    # ⑦ 深灰冲压钢机匣
	var wln: StandardMaterial3D = mats["walnut"]   # ① 胡桃木三件套
	var met: StandardMaterial3D = mats["dark"]     # 深色金属件
	var stl: StandardMaterial3D = mats["steel"]    # 亮钢小件（机匣盖/铆钉/拉机柄）
	var bkl: StandardMaterial3D = mats["bakelite"] # ⑧ 橙棕电木握把
	# ④ 冲压机匣 + 稍亮机匣盖（分层）+ 前凸弹匣井小盒 + 侧面铆钉×6（左右各 3）
	GUN_LIB.chamfer_box(root, rcv, Vector3(0.05, 0.075, 0.34),
			Vector3(0, 0.02, 0), Vector3.ZERO, 0.0035, 12)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.044, 0.022, 0.30),
			Vector3(0, 0.064, 0), Vector3.ZERO, 0.002, 12)
	GUN_LIB.chamfer_box(root, rcv, Vector3(0.052, 0.08, 0.07),
			Vector3(0, -0.055, -0.18), Vector3.ZERO, 0.002, 6)
	for i in 3:
		GUN_LIB.chamfer_box(root, stl, Vector3(0.004, 0.006, 0.006),
				Vector3(-0.026, 0.032, -0.13 + 0.1 * float(i)), Vector3.ZERO,
				0.0006, 3)
		GUN_LIB.chamfer_box(root, stl, Vector3(0.004, 0.006, 0.006),
				Vector3(0.026, 0.032, -0.13 + 0.1 * float(i)), Vector3.ZERO,
				0.0006, 3)
	# ① 下护木（带左右掌肚）+ 上护木（枪管上方通条状木段，包住导气管）+
	#    上护木前箍 / 下护木前箍（钢箍分层）+ 前背带环（竖环，护木下）
	GUN_LIB.chamfer_box(root, wln, Vector3(0.052, 0.052, 0.20),
			Vector3(0, -0.005, -0.27), Vector3.ZERO, 0.0035, 12)
	GUN_LIB.chamfer_box(root, wln, Vector3(0.006, 0.028, 0.09),
			Vector3(-0.0285, -0.014, -0.29), Vector3.ZERO, 0.0008, 4)
	GUN_LIB.chamfer_box(root, wln, Vector3(0.006, 0.028, 0.09),
			Vector3(0.0285, -0.014, -0.29), Vector3.ZERO, 0.0008, 4)
	GUN_LIB.chamfer_box(root, wln, Vector3(0.038, 0.032, 0.17),
			Vector3(0, 0.058, -0.28), Vector3.ZERO, 0.002, 6)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.042, 0.036, 0.012),
			Vector3(0, 0.058, -0.35), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.056, 0.056, 0.014),
			Vector3(0, -0.005, -0.355), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.torus_ring(root, stl, 0.004, 0.009, Vector3(0, -0.04, -0.345),
			Vector3(90, 0, 0))
	# ① 斜切贴腮枪托：托体（下斜贴腮线）+ 斜切钢托底板
	GUN_LIB.chamfer_box(root, wln, Vector3(0.042, 0.085, 0.25),
			Vector3(0, -0.045, 0.285), Vector3(-6, 0, 0), 0.003, 12)
	GUN_LIB.chamfer_box(root, met, Vector3(0.048, 0.105, 0.016),
			Vector3(0, -0.062, 0.395), Vector3(12, 0, 0), 0.0015, 12)
	# ⑦ 表尺座 + 表尺板（机匣前上方的曲射照门，与木件分色）
	GUN_LIB.chamfer_box(root, rcv, Vector3(0.034, 0.02, 0.03),
			Vector3(0, 0.055, -0.19), Vector3.ZERO, 0.001, 4)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.03, 0.012, 0.055),
			Vector3(0, 0.069, -0.205), Vector3.ZERO, 0.0008, 4)
	# ⑥ 导气系统：36 段枪管 + 枪口肩环（torus 阴线，制退器后露段）+
	#    气块 + 24 段导气管外露段 + 准星柱 + 两翼护圈（骑在枪管上方）
	GUN_LIB.barrel(root, rcv, 0.17, 0.022, Vector3(0, 0.03, -0.53),
			Vector3(90, 0, 0), 0, 36)
	GUN_LIB.torus_ring(root, rcv, 0.01, 0.0135, Vector3(0, 0.03, -0.575),
			Vector3(90, 0, 0))
	GUN_LIB.chamfer_box(root, rcv, Vector3(0.03, 0.036, 0.03),
			Vector3(0, 0.048, -0.44), Vector3.ZERO, 0.0015, 6)
	GUN_LIB.barrel(root, stl, 0.06, 0.016, Vector3(0, 0.058, -0.395),
			Vector3(90, 0, 0), 0, 24)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.01, 0.022, 0.01),
			Vector3(0, 0.072, -0.44), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.022, 0.022),
			Vector3(-0.014, 0.072, -0.44), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.022, 0.022),
			Vector3(0.014, 0.072, -0.44), Vector3.ZERO, 0.0006, 3)
	# ③ 斜切枪口制退器：开筒短筒（内衬亮钢膛）+ 前端斜面楔块（斜切口朝前上）
	GUN_LIB.tube(root, rcv, 0.06, 0.028, Vector3(0, 0.03, -0.625),
			Vector3(90, 0, 0), 0.003, 0, stl, 3, 32)
	GUN_LIB.chamfer_box(root, rcv, Vector3(0.024, 0.028, 0.02),
			Vector3(0, 0.034, -0.648), Vector3(20, 0, 0), 0.001, 4)
	# ⑤ 右侧大型长杆拉机柄（凸出机匣右侧面，z 在表尺座后方）
	GUN_LIB.chamfer_box(root, stl, Vector3(0.03, 0.018, 0.036),
			Vector3(0.039, 0.042, 0.03), Vector3.ZERO, 0.001, 3)
	# ② 弯月匣（独立命名节点 mag_banana：原点=匣顶中心，动画匣锚
	#    (0.02,-0.13,-0.15) 的匣顶 y=-0.035——12° 四段大弧，弧向前，
	#    「山羊角」弧度大于 MP5）
	var mag := Node3D.new()
	mag.name = "mag_banana"
	mag.position = Vector3(0, -0.035, -0.17)
	root.add_child(mag)
	# 弹匣 polymer 近黑（2026-10 二轮判图「AKM 银白弹匣」：blued 渲 0.49
	# 亮银灰——黑聚合物匣，木件/电木撞色不变）
	GUN_LIB.curved_mag(mag, mats["polymer"], Vector3(0.048, 0.19, 0.08),
			12.0, 4, 3)
	# ⑧ 小而直的下置握把（bakelite 橙棕、后倾 16°，电木同色指棱×2）：
	#    grip() 顶锚迁移矢量式：pos = 旧盒心 (0,-0.055,0.11) +
	#    Rx(−16°)·(0, 0.04, 0) = (0,-0.0165,0.0990)（8 角点偏差 ≤0.05mm）
	GUN_LIB.grip(root, bkl, 0.08, Vector3(0, -0.0165, 0.099), 16.0,
			0.03, 0.042, bkl, 2)
	# 右侧快慢机柄 / 护圈 / 扳机
	GUN_LIB.chamfer_box(root, stl, Vector3(0.004, 0.012, 0.032),
			Vector3(0.027, 0.008, 0.05), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, rcv, Vector3(0.012, 0.006, 0.06),
			Vector3(0, -0.05, 0.03), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.008, 0.022, 0.008),
			Vector3(0, -0.045, 0.035), Vector3.ZERO, 0.0006, 2)


## SCAR-H 战斗步枪（FN SCAR-H Mk17，7.62×51mm NATO）考证特征逐条落件
## （HDGunLib 高模重建——基线 900 → 公式推算 9971，红线 POLY_MIN["scarh"]）：
## ①沙 tan(FDE) 细长机匣：色近 M7 但轮廓细长（0.05 宽 × 0.44 长）——大件
##   全 s12 倒角盒
## ②全长一体顶轨：从机匣尾直通护木头的单根轨基 + 连续楔齿×9（无分段感）
## ③大尺寸侧折聚合物托：贴腮板（顶 0.080 与轨齿尖齐平的⑦狙击感直线侧影）+
##   倒角托体 + 托底板 + 折叠钮 + 铰链轴/端钮 + 托侧调节钮 + 托底斜楔
## ④细长枪管 + 长护木（约占全枪一半）：左右侧开槽轨板（轨基 + 横齿×4 =
##   「侧开槽」语言）+ 护木前导气座
## ⑤宽直体 20 发 7.62 弹匣：mag_wide 独立命名节点 + curved_mag 三段 4°
##   微弧（mag_of 只切 show）
## ⑥短鸟笼消焰器（对照 M7 的长双挡环消音筒）
static func _scarh(mats: Dictionary, root: Node3D) -> void:
	var fde: StandardMaterial3D = mats["fde"]   # ① 沙 tan 细长机匣/托体
	var met: StandardMaterial3D = mats["dark"]  # 黑色轨齿/握把
	var stl: StandardMaterial3D = mats["steel"] # 亮钢小件
	# ① 细长一体机匣 + 下机匣（比 M7 的 0.062×0.075×0.30 明显瘦长）
	GUN_LIB.chamfer_box(root, fde, Vector3(0.05, 0.068, 0.44),
			Vector3(0, 0.024, -0.12), Vector3.ZERO, 0.0035, 12)
	GUN_LIB.chamfer_box(root, fde, Vector3(0.046, 0.05, 0.18),
			Vector3(0, -0.035, 0.05), Vector3.ZERO, 0.003, 12)
	# ② 全长一体顶轨：单根轨基（机匣尾 z 0.23 直通护木前 z -0.51）+ 楔齿×9
	GUN_LIB.chamfer_box(root, met, Vector3(0.026, 0.016, 0.74),
			Vector3(0, 0.066, -0.14), Vector3.ZERO, 0.0015, 6)
	for i in 9:
		GUN_LIB.chamfer_box(root, met, Vector3(0.029, 0.006, 0.016),
				Vector3(0, 0.077, -0.48 + 0.085 * float(i)), Vector3.ZERO,
				0.0012, 5)
	# ④ 长护木（0.32，约占全长一半）+ 左右侧开槽轨板（轨基 + 横齿×4）+
	#    36 段细长枪管 + 护木前导气座
	GUN_LIB.chamfer_box(root, fde, Vector3(0.048, 0.064, 0.32),
			Vector3(0, 0.026, -0.36), Vector3.ZERO, 0.0035, 12)
	for sx in [-1.0, 1.0]:
		var fx := float(sx)
		GUN_LIB.chamfer_box(root, met, Vector3(0.008, 0.03, 0.12),
				Vector3(0.028 * fx, 0.012, -0.36), Vector3.ZERO, 0.0008, 3)
		for i in 4:
			GUN_LIB.chamfer_box(root, met, Vector3(0.005, 0.028, 0.014),
					Vector3(0.0305 * fx, 0.012, -0.405 + 0.03 * float(i)),
					Vector3.ZERO, 0.0006, 2)
	GUN_LIB.barrel(root, met, 0.16, 0.022, Vector3(0, 0.028, -0.6),
			Vector3(90, 0, 0), 0, 36)
	GUN_LIB.chamfer_box(root, met, Vector3(0.024, 0.026, 0.024),
			Vector3(0, 0.042, -0.505), Vector3.ZERO, 0.001, 4)
	# ⑥ 短鸟笼消焰器：开筒内衬亮钢膛 + 两侧纵槽口提示 + 后挡环
	GUN_LIB.tube(root, met, 0.055, 0.03, Vector3(0, 0.028, -0.675),
			Vector3(90, 0, 0), 0.003, 0, stl, 3, 32)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.004, 0.03),
			Vector3(-0.013, 0.028, -0.675), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.004, 0.03),
			Vector3(0.013, 0.028, -0.675), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.torus_ring(root, stl, 0.0135, 0.018, Vector3(0, 0.028, -0.65),
			Vector3(90, 0, 0))
	# ③ 大侧折托：托接颈（2026-10 判图「枪托衔接断缝」：机匣尾 z +0.10 与
	#    托体头 z +0.205 之间 105mm 空档只有悬空贴腮板——补 FDE 接颈盒两端
	#    各嵌入 5mm 连成一体）+ 贴腮板（⑦ 顶 0.080 与轨齿顶齐平）+ 倒角托体
	#    + 托底板 + 折叠钮 + 铰链轴（24 段）/ 端钮 torus + 托侧调节钮 torus
	#    + 托底斜楔（「大方托」，与 M7 的 Magpul 小托对照）
	GUN_LIB.chamfer_box(root, fde, Vector3(0.046, 0.055, 0.13),
			Vector3(0, 0.008, 0.157), Vector3.ZERO, 0.002, 8)
	GUN_LIB.chamfer_box(root, fde, Vector3(0.042, 0.026, 0.24),
			Vector3(0, 0.067, 0.28), Vector3.ZERO, 0.0015, 6)
	GUN_LIB.chamfer_box(root, fde, Vector3(0.046, 0.085, 0.19),
			Vector3(0, -0.005, 0.30), Vector3.ZERO, 0.003, 12)
	GUN_LIB.chamfer_box(root, met, Vector3(0.052, 0.105, 0.018),
			Vector3(0, -0.012, 0.40), Vector3.ZERO, 0.0015, 6)
	GUN_LIB.chamfer_box(root, met, Vector3(0.014, 0.026, 0.03),
			Vector3(0.032, 0.02, 0.225), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.barrel(root, stl, 0.05, 0.024, Vector3(0.03, 0.005, 0.19),
			Vector3(0, 0, 90), 0, 24)
	GUN_LIB.torus_ring(root, stl, 0.007, 0.012, Vector3(0.058, 0.005, 0.19),
			Vector3(0, 0, 90))
	GUN_LIB.torus_ring(root, stl, 0.005, 0.011, Vector3(0.027, -0.01, 0.3),
			Vector3(0, 0, 90))
	GUN_LIB.chamfer_box(root, fde, Vector3(0.04, 0.042, 0.11),
			Vector3(0, -0.052, 0.33), Vector3(10, 0, 0), 0.002, 6)
	# ⑤ 宽弹匣井（挂 mag_of 宽直匣：井口 y 顶 -0.0825 对动画匣顶 -0.03）+
	#    宽直匣微弧（独立命名节点 mag_wide：原点=匣顶中心，动画匣锚
	#    (0.02,-0.13,-0.16) 的匣顶 y=-0.03——4° 三段近直微弧）
	GUN_LIB.chamfer_box(root, fde, Vector3(0.056, 0.075, 0.085),
			Vector3(0, -0.045, -0.19), Vector3.ZERO, 0.002, 6)
	var mag := Node3D.new()
	mag.name = "mag_wide"
	mag.position = Vector3(0, -0.03, -0.175)
	root.add_child(mag)
	# 弹匣 polymer 近黑（2026-10 二轮判图「SCAR-H 银白弹匣」，同 M4A1 案）
	GUN_LIB.curved_mag(mag, mats["polymer"], Vector3(0.054, 0.2, 0.09),
			4.0, 3, 3)
	# 后握把（护圈正后、后倾 20°，指棱高模握把）：grip() 顶锚迁移矢量式：
	# pos = 旧盒心 (0,-0.07,0.075) + Rx(−20°)·(0, 0.0425, 0) = (0,-0.0301,0.0605)
	GUN_LIB.grip(root, met, 0.085, Vector3(0, -0.0301, 0.0605), 20.0,
			0.036, 0.05, stl, 3)
	# 护圈 / 扳机 / 前置左侧拉机柄（SCAR 位于护木后上左）
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.006, 0.055),
			Vector3(0, -0.052, 0.015), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.008, 0.02, 0.008),
			Vector3(0, -0.045, 0.02), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, met, Vector3(0.022, 0.012, 0.028),
			Vector3(-0.034, 0.03, -0.3), Vector3.ZERO, 0.0008, 3)


## M14 射手步枪（官方考证 DMR，7.62×51mm NATO 半自动）考证特征逐条落件
## （HDGunLib 高模重建——基线 1533 → 公式推算 12971，红线 POLY_MIN["m14"]；
## 枪体量比 SCAR-H 更长：枪口 -0.74 到托底板 +0.435 全长 ≈1.18m 模型尺，
## 对官方 1.12m 总长 + 559mm/22 英寸枪管——枪管轴线从枪托到枪口近乎通直，
## 轮廓是 M1 加兰德的弹匣供弹放大版、重心明显偏前）：
## ①整体布局：全尺寸战斗步枪，22 寸长枪管（0.56 模型尺）贯通前托直出枪口
## ②枪托形制：一体式全包胡桃木托从托底板直通前托端，直通式贴腮无鼓包
##   （托体后端 -4° 微抬出渐高的托尾线），握把颈部为和缓曲线收腰（14° 缓倾
##   +窄截面）；托底板深钢色金属 + 尾端铰接仓门
## ③上护木：棕色玻纤护木罩枪管前半段，顶/侧 5 条横向弧形凹槽搓纹，前端
##   被金属箍收口
## ④导气系统：枪管中段下方与枪管平行的圆柱导气活塞管（深钢色），向前插入
##   导气箍、端面露圆形活塞调节帽——枪身侧下方最醒目部件
## ⑤导气箍与背带环：枪管前端的金属箍环把枪管/活塞管/护木束成一体，箍下
##   挂椭圆钢背带环
## ⑥消焰器：枪口 5cm 多缝棱柱式（侧面长条排烟缝 + 端面圆孔内衬），其后为
##   裸露枪管段、无其他枪口件
## ⑦准星：消焰器后方立「大麦粒」柱状准星 + 两侧厚重护圈耳
## ⑧照门：机匣后上方导轨式照门座 + 两侧大直径规正轮（风偏/高低）+ 可放倒
##   觇孔照门板（真实机瞄为建模件——_finish_gun iron 分支跳过兜底机瞄片，
##   同 mp7 先例）
## ⑨机匣与拉机柄：长方形平顶深灰钢机匣 + 右侧弯钩形拉机柄 + 右后侧快慢机
##   小圆钮
## ⑩供弹具：黑色磷化 20 发钢直匣微前倾（mag_dmr 独立命名节点 + curved_mag
##   三段 5° 弧），匣底明显伸出木托底面以下
## ⑪扳机护圈：大尺寸钢质环形护圈与弹匣井/握把颈连成一体（加兰德式布局）
## ⑫背带点位：三处椭圆钢背带环——枪托左侧前部/导气箍正下方/托底板左下角
## ⑬配色分区：胡桃木棕托体+护木最大色块；机匣/枪管/导气管磷化深灰钢；
##   消焰器/弹匣/照门近黑；背带环/快慢机等小件哑光黑（专用五色见
##   hd_guns._ar_mats 的 m14* 键）
static func _m14(mats: Dictionary, root: Node3D) -> void:
	var stl: StandardMaterial3D = mats["m14steel"]    # ⑬ 磷化深灰钢（机匣/枪管/导气管）
	var wln: StandardMaterial3D = mats["m14walnut"]   # ⑬ 胡桃木（托体/前托/握把颈）
	var fgr: StandardMaterial3D = mats["m14fg"]       # ⑬ 玻纤棕（上护木）
	var blk: StandardMaterial3D = mats["m14black"]    # ⑬ 近黑（消焰器/弹匣/照门）
	var drk: StandardMaterial3D = mats["m14dark"]     # ⑬ 哑光黑（背带环/快慢机/扳机）
	# ⑨ 长方形平顶深灰钢机匣（上体顶面为⑧照门座轨面）+ 下机匣（护圈/弹匣
	#    井座，加兰德式一体布局）——大件 s16/s12 倒角盒；下机匣后端伸进②托
	#    尾桥体内（端面埋入木托，不在 vm_fill 补光灯 6cm 死区裸露）
	GUN_LIB.chamfer_box(root, stl, Vector3(0.052, 0.062, 0.30),
			Vector3(0, 0.045, -0.04), Vector3.ZERO, 0.003, 16)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.048, 0.048, 0.24),
			Vector3(0, 0.0, -0.045), Vector3.ZERO, 0.0025, 12)
	# ⑧ 导轨式照门座（机匣后上方）+ 大直径滚花规正轮×2（风偏/高低，48 段
	#    高分段读滚花）+ 可放倒觇孔照门板（后仰 12°）
	GUN_LIB.chamfer_box(root, blk, Vector3(0.034, 0.014, 0.08),
			Vector3(0, 0.083, 0.06), Vector3.ZERO, 0.001, 4)
	GUN_LIB.barrel(root, blk, 0.014, 0.028, Vector3(-0.023, 0.086, 0.06),
			Vector3(0, 0, 90), 0, 48)
	GUN_LIB.barrel(root, blk, 0.014, 0.028, Vector3(0.023, 0.086, 0.06),
			Vector3(0, 0, 90), 0, 48)
	GUN_LIB.chamfer_box(root, blk, Vector3(0.006, 0.024, 0.006),
			Vector3(0, 0.098, 0.085), Vector3(-12, 0, 0), 0.0008, 4)
	# ⑨ 右侧弯钩形拉机柄（杆 + 前下弯钩两件）+ 右后侧快慢机选择杆小圆钮
	GUN_LIB.chamfer_box(root, stl, Vector3(0.026, 0.013, 0.016),
			Vector3(0.034, 0.055, 0.01), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.01, 0.01, 0.026),
			Vector3(0.034, 0.048, -0.006), Vector3(15, 0, 0), 0.0008, 3)
	GUN_LIB.barrel(root, drk, 0.008, 0.013, Vector3(0.028, 0.032, 0.075),
			Vector3(0, 0, 90), 0, 16)
	# ① 22 寸长枪管（48 段高分段、无螺纹环——⑥裸管直出消焰器）
	GUN_LIB.barrel(root, stl, 0.56, 0.022, Vector3(0, 0.032, -0.41),
			Vector3(90, 0, 0), 0, 48)
	# ⑥ 多缝棱柱式消焰器：开筒内衬亮钢膛（端面圆孔）+ 侧面长条排烟缝×2
	#    （约 5cm，其后即裸露枪管段）
	GUN_LIB.tube(root, blk, 0.05, 0.026, Vector3(0, 0.032, -0.715),
			Vector3(90, 0, 0), 0.003, 0, stl, 3, 32)
	GUN_LIB.chamfer_box(root, blk, Vector3(0.004, 0.005, 0.034),
			Vector3(-0.011, 0.032, -0.715), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.chamfer_box(root, blk, Vector3(0.004, 0.005, 0.034),
			Vector3(0.011, 0.032, -0.715), Vector3.ZERO, 0.0006, 3)
	# ⑦ 「大麦粒」柱状准星（基座 + 圆顶柱）+ 两侧厚重护圈耳
	GUN_LIB.chamfer_box(root, stl, Vector3(0.014, 0.01, 0.016),
			Vector3(0, 0.038, -0.655), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.barrel(root, stl, 0.02, 0.007, Vector3(0, 0.052, -0.655),
			Vector3.ZERO, 0, 16)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.024, 0.012),
			Vector3(-0.012, 0.052, -0.655), Vector3.ZERO, 0.0008, 4)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.024, 0.012),
			Vector3(0.012, 0.052, -0.655), Vector3.ZERO, 0.0008, 4)
	# ④⑤ 导气系统：导气箍金属环（束枪管/活塞管/护木一体）+ 箍下椭圆钢
	#    背带环（⑫点位 2）+ 24 段导气活塞管（枪管中段下方平行前插）+
	#    端面圆形活塞调节帽（凸出箍前面可辨）
	GUN_LIB.barrel(root, stl, 0.024, 0.052, Vector3(0, 0.032, -0.575),
			Vector3(90, 0, 0), 0, 24)
	GUN_LIB.torus_ring(root, drk, 0.004, 0.011, Vector3(0, 0.0, -0.575),
			Vector3(0, 0, 90), 28, 18)
	GUN_LIB.barrel(root, stl, 0.26, 0.018, Vector3(0, 0.011, -0.445),
			Vector3(90, 0, 0), 0, 36)
	GUN_LIB.barrel(root, stl, 0.012, 0.021, Vector3(0, 0.011, -0.591),
			Vector3(90, 0, 0), 0, 16)
	# ③ 上护木：玻纤棕圆筒开筒（seg48 内衬露壁厚）+ 前端金属收口箍 +
	#    顶/侧横向弧形凹槽搓纹×5（暗色木纹槽影，防滑纹）
	GUN_LIB.tube(root, fgr, 0.36, 0.046, Vector3(0, 0.032, -0.39),
			Vector3(90, 0, 0), 0.004, 0, null, 3, 48)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.05, 0.05, 0.014),
			Vector3(0, 0.032, -0.563), Vector3.ZERO, 0.0008, 3)
	for i in 5:
		GUN_LIB.chamfer_box(root, wln, Vector3(0.048, 0.005, 0.008),
				Vector3(0, 0.032, -0.53 + 0.05 * float(i)), Vector3.ZERO,
				0.0008, 4)
	# ② 一体式全包胡桃木托：前托（从托底板直通前护木端，顶面留枪管嵌槽）
	#    + 托体（直通式贴腮无鼓包，后端 -4° 微抬出渐高托尾线）+ 握把颈
	#    过渡腰（和缓曲线收腰）
	GUN_LIB.chamfer_box(root, wln, Vector3(0.046, 0.04, 0.75),
			Vector3(0, -0.012, -0.205), Vector3.ZERO, 0.003, 16)
	GUN_LIB.chamfer_box(root, wln, Vector3(0.046, 0.088, 0.25),
			Vector3(0, 0.002, 0.295), Vector3(-4, 0, 0), 0.003, 16)
	GUN_LIB.chamfer_box(root, wln, Vector3(0.044, 0.055, 0.09),
			Vector3(0, -0.022, 0.205), Vector3(-6, 0, 0), 0.0025, 12)
	# ② 托尾桥（木托包机匣尾，M14 真车木托本就围住机匣后段）：从托体顶升至
	#    照门座底（y 0.076 与机匣顶齐平），把上/下机匣后端面整个埋进木托——
	#    2026-10 一轮自查判图硬伤：裸露后端面距 vm_fill 补光灯（挂握把锚
	#    原点，枪身局部 (0,-0.006,0.1568)）仅 4.5cm、正入射近距爆白成「白色
	#    大板」；桥体各面背向/侧向灯光，自身不进爆白死区（A/B 熄灯对照实证）。
	#    桥宽 0.052 与上机匣同宽：窄于机匣会在两侧露出 2mm 端面边条、补光下
	#    依旧爆白（二轮 A/B 实证后加宽盖满）
	GUN_LIB.chamfer_box(root, wln, Vector3(0.052, 0.07, 0.09),
			Vector3(0, 0.041, 0.115), Vector3.ZERO, 0.0025, 12)
	# ② 后握把（握把颈部和缓收腰：14° 缓倾 + 窄截面 0.034×0.046，木纹同色
	#    指棱×2 读检查纹）：grip() 顶锚=旋转支点，HOLD_DELTA 精算锚点
	#    （见 hd_guns.gd m14 条目：Δ = MK4 基准 − 本锚 (0,-0.028,0.155)）
	GUN_LIB.grip(root, wln, 0.09, Vector3(0, -0.028, 0.155), 14.0,
			0.034, 0.046, wln, 2)
	# ② 深钢色金属托底板（随托体 -4°）+ 尾端铰接仓门
	GUN_LIB.chamfer_box(root, stl, Vector3(0.05, 0.1, 0.016),
			Vector3(0, -0.006, 0.427), Vector3(-4, 0, 0), 0.0015, 12)
	GUN_LIB.chamfer_box(root, drk, Vector3(0.03, 0.03, 0.008),
			Vector3(0, -0.048, 0.424), Vector3.ZERO, 0.0008, 4)
	# ⑫ 背带点位 1/3：枪托左侧前部 + 托底板左下角（椭圆环面贴托侧）
	GUN_LIB.torus_ring(root, drk, 0.004, 0.011, Vector3(-0.026, -0.012, -0.5),
			Vector3(0, 0, 90), 28, 18)
	GUN_LIB.torus_ring(root, drk, 0.004, 0.011, Vector3(-0.026, -0.052, 0.42),
			Vector3(0, 0, 90), 28, 18)
	# ⑪ 大尺寸钢质环形扳机护圈（底梁 + 前后柱与弹匣井/握把颈连成一体）+
	#    扳机
	GUN_LIB.chamfer_box(root, stl, Vector3(0.014, 0.008, 0.10),
			Vector3(0, -0.062, 0.055), Vector3.ZERO, 0.0008, 4)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.014, 0.03, 0.01),
			Vector3(0, -0.047, 0.008), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.014, 0.026, 0.01),
			Vector3(0, -0.049, 0.102), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, drk, Vector3(0.008, 0.026, 0.008),
			Vector3(0, -0.04, 0.055), Vector3(8, 0, 0), 0.0006, 3)
	# ⑩ 20 发黑色磷化钢直匣（独立命名节点 mag_dmr：原点=匣顶中心，动画匣
	#    锚见 _ar_mag_of m14——5° 三段微弧微带前倾，匣底伸出木托底面以下）
	var mag := Node3D.new()
	mag.name = "mag_dmr"
	mag.position = Vector3(0, -0.02, -0.085)
	root.add_child(mag)
	GUN_LIB.curved_mag(mag, blk, Vector3(0.042, 0.15, 0.072), 5.0, 3, 3)
	# M14 专属配件（2026-10 用户定案，视觉件；解锁态由 hd_guns._m14_mod
	# 查询注入——build 时 mats 附 "_m14_mods" 字典键传递，缺省 = 原版）：
	# foregrip 战术护木（下挂导轨 + 垂直前握把，替代玻纤上护木段视觉升级）
	# extmag 30 发长匣（匣体加长 5cm + 底部扩容台阶）
	var mods: Dictionary = mats.get("_m14_mods", {})
	if bool(mods.get("foregrip", false)):
		# 战术护木：下挂短轨基条 + 垂直前握把（深灰聚合物，grip 高模件）
		GUN_LIB.chamfer_box(root, drk, Vector3(0.024, 0.008, 0.11),
				Vector3(0, -0.028, -0.23), Vector3.ZERO, 0.001, 4)
		GUN_LIB.grip(root, drk, 0.075, Vector3(0, -0.036, -0.24), 8.0,
				0.03, 0.038, blk, 3)
	if bool(mods.get("extmag", false)):
		# 30 发长匣：匣体向下加长（原匣 0.15 → 0.20）+ 底部扩容台阶
		GUN_LIB.chamfer_box(mag, blk, Vector3(0.046, 0.09, 0.076),
				Vector3(0, -0.19, 0.0), Vector3.ZERO, 0.001, 4)


## AS Val 特种突击步枪（官方考证 9×39mm 亚音速特种突击步枪，2026-10 商店枪）
## 考证特征逐条落件（HDGunLib 高模重建——基线 1878 → 公式推算 15820、实测
## 16022，红线 POLY_MIN["asval"]；整体布局照 ref_asval 实物参考图：短机匣后接
## 全长消音管，消音管约占全枪 1/2 长度，「半杆枪都是管子」——枪身 z -0.603
## (枪口) 到 +0.369(托底板) 全长 ≈0.97 模型尺，对官方展开 875mm）：
## ①整体布局：常规（非无托）布局，短机匣（z -0.14..+0.14）后接全长消音管
##   （含台阶座/锥罩的消音段 z -0.095..-0.60 ≈全枪 52%），侧折骨架托收尾
## ②一体消音器：等直径光滑圆柱粗管（tube seg48 外径 0.048），外壁无散热孔
##   （考证明确「外壁无散热孔」——高模语言用近枪口两道接缝环带刻线表达管节，
##   不开孔）；后端以一级台阶收进护木锥罩（d0.058 台阶座骑在 d0.048 管上）、
##   前端顶装准星抱箍，管面仅近枪口处一圈细微接缝环带
## ③照门：U 型缺口照门带滑动游标，装在机匣前缘/护木尾端上方的独立凸起座上，
##   与消音管前准星构成超长瞄准基线（-0.115 到 -0.52）
## ④准星：柱形准星带两侧半圆护翼，立在环抱消音管前段的圆形基座上
## ⑤上机匣与防尘盖：冲压钢板（vsteel），防尘盖面三条纵向加强肋，尾端连枪托
##   折叠铰链座，右侧面 AK 式大型杠杆保险
## ⑥聚合物下护木：锥形多面体罩壳（三段收张倒角盒读锥面）包住导气装置并
##   平滑过渡到消音器基座，老化梅棕色变体（考证「黑或老化梅棕」取梅棕——
##   苏系梅棕聚合物家具是 AS Val 的招牌识别色）
## ⑦侧折骨架枪托：圆管三角骨架（上管+斜撑）+ 矩形带钩底板，铰链块带解锁
##   拨杆（展开态建模，折叠贴靠机匣右侧的动态不表达）
## ⑧弹匣：聚合物弧形匣、背板平直、两面横向肋条——游戏按用户定案做 40 发
##   长匣（等比拉长匣体 0.245、肋条加密 4 道随弧排布），mag_val 独立命名
##   节点、动画匣 show:false 照 scarh 先例
## ⑨拉机柄：仅右侧、扁平杠杆式，位于弹匣口上方偏后位置
## ⑩快慢机：扳机护圈后端内藏双销点按式选择器（外观即护圈内两颗小圆销）
## ⑪扳机与握把：AK 式弯钩扳机 + 镂空护圈 + 后倾 18° 全尺寸聚合物握把
## ⑫背带环与配色：护木下方与枪托底板左侧各一背带环；全枪黑色磷化钢
##   （vsteel #1B1D1F）+ 哑光碳黑聚合物（vpolym #26282A），仅棱边磨损露
##   冷灰金属（vwear #6E7378）、防尘盖旧枪面磨损高光（vcover #3A3D40），
##   无木件、无花色涂装
static func _ar_asval(mats: Dictionary, root: Node3D) -> void:
	var stl: StandardMaterial3D = mats["vsteel"]    # ⑫ 黑色磷化钢（机匣/消音器/枪托骨架）
	var ply: StandardMaterial3D = mats["vpolym"]    # ⑫ 哑光碳黑聚合物（握把/弹匣/胶垫）
	var plm: StandardMaterial3D = mats["vplum"]     # ⑥ 老化梅棕聚合物（护木锥罩）
	var wear: StandardMaterial3D = mats["vwear"]    # ⑫ 冷灰磨损（棱边露金属/滑动游标）
	var cvr: StandardMaterial3D = mats["vcover"]    # ⑫ 防尘盖磨损高光（旧枪面）
	# ⑤ 上机匣（冲压钢板，s16 高分段）+ 下机匣（弹匣井/握把座一体）——大件
	#    高分段倒角盒：直角棱线消除、顶面轨线高光顺滑
	GUN_LIB.chamfer_box(root, stl, Vector3(0.050, 0.056, 0.28),
			Vector3(0, 0.040, 0.0), Vector3.ZERO, 0.003, 16)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.048, 0.048, 0.20),
			Vector3(0, -0.008, 0.02), Vector3.ZERO, 0.0025, 14)
	# ⑤ 防尘盖（旧枪面磨损高光 vcover 分色盖板，顶 0.078）+ 纵向加强肋×3
	#    （沿机匣纵向的冲压加强槽，左右对称+中线）
	GUN_LIB.chamfer_box(root, cvr, Vector3(0.046, 0.014, 0.24),
			Vector3(0, 0.071, 0.005), Vector3.ZERO, 0.0015, 12)
	for i in 3:
		GUN_LIB.chamfer_box(root, cvr, Vector3(0.005, 0.004, 0.22),
				Vector3(-0.014 + 0.014 * float(i), 0.080, 0.005), Vector3.ZERO,
				0.0006, 2)
	# ⑧ 弹匣井（下机匣前下、井口前缘 z -0.1225 在机匣内；井底 y -0.067
	#    对 mag_val 匣顶 -0.060 嵌入 7mm 防接缝）
	GUN_LIB.chamfer_box(root, stl, Vector3(0.052, 0.050, 0.075),
			Vector3(0, -0.042, -0.085), Vector3.ZERO, 0.002, 10)
	# ⑤ 右侧面 AK 式大型杠杆保险（长杆 + 轴销圆盘，x 正 = 右侧）
	GUN_LIB.chamfer_box(root, stl, Vector3(0.006, 0.016, 0.05),
			Vector3(0.028, 0.010, 0.055), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.barrel(root, stl, 0.030, 0.016, Vector3(0.0285, 0.010, 0.028),
			Vector3(0, 0, 90), 0, 24)
	# ⑨ 右侧扁平杠杆式拉机柄（弹匣口上方偏后：匣井前缘 z -0.0475，柄 z 0.0
	#    在其后、y 0.026 在机匣右侧面上段）
	GUN_LIB.chamfer_box(root, stl, Vector3(0.012, 0.007, 0.05),
			Vector3(0.029, 0.026, 0.0), Vector3.ZERO, 0.0008, 3)
	# ③ 照门凸起座（机匣前缘/护木尾端上方的独立凸起座）+ 照门基 + U 型缺口
	#    双耳 + 滑动游标（冷灰磨损色游标——照门上最常摩的滑动件）
	GUN_LIB.chamfer_box(root, stl, Vector3(0.032, 0.024, 0.05),
			Vector3(0, 0.088, -0.115), Vector3.ZERO, 0.0015, 8)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.030, 0.008, 0.045),
			Vector3(0, 0.103, -0.115), Vector3.ZERO, 0.001, 6)
	for sx in [-1.0, 1.0]:
		GUN_LIB.chamfer_box(root, stl, Vector3(0.007, 0.016, 0.010),
				Vector3(0.011 * sx, 0.114, -0.115), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, wear, Vector3(0.022, 0.005, 0.012),
			Vector3(0, 0.110, -0.100), Vector3.ZERO, 0.0006, 2)
	# ⑥ 聚合物下护木：锥形多面体罩壳三段收张（后段接机匣 → 中段包导气装置
	#    最宽 → 前唇过渡到消音器基座），梅棕聚合物哑光件
	GUN_LIB.chamfer_box(root, plm, Vector3(0.054, 0.050, 0.07),
			Vector3(0, 0.020, -0.125), Vector3.ZERO, 0.002, 12)
	GUN_LIB.chamfer_box(root, plm, Vector3(0.058, 0.056, 0.07),
			Vector3(0, 0.022, -0.19), Vector3.ZERO, 0.002, 12)
	GUN_LIB.chamfer_box(root, plm, Vector3(0.052, 0.048, 0.045),
			Vector3(0, 0.026, -0.242), Vector3.ZERO, 0.0015, 8)
	# ② 一级台阶收进座（d0.058 台阶骑在护木锥罩前，d0.048 消音管从座里
	#    穿出——「后端以一级台阶收进护木锥罩」的台阶语言）+ 一体消音主管
	#    （seg48 高分段等直径光滑圆柱粗管，尾盖藏台阶座内、枪口端开放由
	#    内衬探出露壁厚断面——沿轴视角见消音管腔）
	GUN_LIB.tube(root, stl, 0.05, 0.058, Vector3(0, 0.032, -0.285),
			Vector3(90, 0, 0), 0.004, 0, null, 3, 48)
	GUN_LIB.tube(root, stl, 0.30, 0.048, Vector3(0, 0.032, -0.45),
			Vector3(90, 0, 0), 0.004, 0, null, 3, 48)
	# ② 近枪口接缝环带×2（消音管管节的细微接缝环带，36×18 高密度环读细
	#    刻线；不开散热孔——考证明确外壁无孔）
	GUN_LIB.torus_ring(root, stl, 0.0235, 0.0255, Vector3(0, 0.032, -0.575),
			Vector3(90, 0, 0))
	GUN_LIB.torus_ring(root, stl, 0.0235, 0.0255, Vector3(0, 0.032, -0.555),
			Vector3(90, 0, 0))
	# ④ 前准星：环抱消音管前段的圆形基座（36 段短抱箍）+ 柱形准星 + 两侧
	#    半圆护翼（立抱箍上、略高于准星柱的保护翼）
	GUN_LIB.barrel(root, stl, 0.024, 0.056, Vector3(0, 0.032, -0.52),
			Vector3(90, 0, 0), 0, 36)
	GUN_LIB.barrel(root, stl, 0.02, 0.006, Vector3(0, 0.058, -0.52),
			Vector3.ZERO, 0, 48)
	for sx in [-1.0, 1.0]:
		GUN_LIB.chamfer_box(root, stl, Vector3(0.006, 0.024, 0.012),
				Vector3(0.008 * sx, 0.060, -0.52), Vector3.ZERO, 0.0008, 3)
	# ⑦ 侧折骨架枪托（展开态建模）：机匣尾铰链块 + 解锁拨杆（右）+ 铰链销
	#    + 圆管三角骨架（上管平直 / 斜撑下斜 Rx(105°) 入托底板下角）+
	#    矩形带钩底板（板顶钩唇 + 聚合物胶垫）
	GUN_LIB.chamfer_box(root, stl, Vector3(0.048, 0.050, 0.05),
			Vector3(0, 0.034, 0.165), Vector3.ZERO, 0.002, 12)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.010, 0.018, 0.028),
			Vector3(0.028, 0.024, 0.17), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.barrel(root, stl, 0.056, 0.012, Vector3(0, 0.034, 0.148),
			Vector3(0, 0, 90), 0, 36)
	GUN_LIB.barrel(root, stl, 0.185, 0.012, Vector3(0, 0.022, 0.275),
			Vector3(90, 0, 0), 0, 48)
	GUN_LIB.barrel(root, stl, 0.19, 0.012, Vector3(0, -0.008, 0.272),
			Vector3(105, 0, 0), 0, 48)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.050, 0.096, 0.014),
			Vector3(0, -0.009, 0.362), Vector3.ZERO, 0.0015, 12)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.046, 0.022, 0.018),
			Vector3(0, 0.049, 0.356), Vector3.ZERO, 0.001, 6)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.048, 0.018, 0.008),
			Vector3(0, -0.065, 0.363), Vector3.ZERO, 0.001, 8)
	# ⑪ 镂空护圈（底梁 + 前后柱）+ AK 弯钩扳机 + ⑩ 护圈后端双销点按式快慢机
	#    （护圈内两颗小圆销——后拉单发/前推连发）
	GUN_LIB.chamfer_box(root, stl, Vector3(0.012, 0.007, 0.075),
			Vector3(0, -0.055, 0.018), Vector3.ZERO, 0.0008, 6)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.012, 0.030, 0.008),
			Vector3(0, -0.038, -0.017), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.012, 0.026, 0.008),
			Vector3(0, -0.041, 0.053), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.008, 0.026, 0.008),
			Vector3(0, -0.034, 0.018), Vector3(14, 0, 0), 0.0006, 3)
	for sx in [-1.0, 1.0]:
		GUN_LIB.barrel(root, stl, 0.008, 0.006, Vector3(0.006 * sx, -0.046, 0.050),
				Vector3.ZERO, 0, 16)
	# ⑪ 后握把（AK 式后倾 18°、全尺寸聚合物握把 vpolym，钢指棱提层次）：
	#    grip() 顶锚=旋转支点，HOLD_DELTA 精算锚点（见 hd_guns.gd asval 条目：
	#    Δ = MK4 基准 (0,-0.022,-0.0018) − 本锚 (0,-0.028,0.075)）
	GUN_LIB.grip(root, ply, 0.092, Vector3(0, -0.028, 0.075), 18.0,
			0.034, 0.048, stl, 3)
	# ⑧ 40 发长弧匣（独立命名节点 mag_val：原点=匣顶中心，curved_mag 向下
	#    生长、6° 四段微弧弧向前、背板平直；匣体等比拉长到 0.245 读 40 发；
	#    动画匣 show:false 照 scarh 先例，见 _ar_mag_of）
	var mag := Node3D.new()
	mag.name = "mag_val"
	mag.position = Vector3(0, -0.060, -0.085)
	root.add_child(mag)
	GUN_LIB.curved_mag(mag, ply, Vector3(0.048, 0.245, 0.082), 6.0, 4, 3)
	# ⑧ 两面横向肋条×4（加密排布、随匣弧逐段转角 0/6/12/18°——肋条比匣身
	#    宽 4mm 两面同时出肋，碳黑同色靠几何凸起读影；步进/弧向逐段复刻
	#    curved_mag 的段心算法，肋条正贴每段段心）
	var cm_step := 0.245 / 4.0
	var cm_c := Vector3(0, -cm_step * 0.5, 0)
	for i in 4:
		if i > 0:
			var ra := deg_to_rad(6.0 * (float(i) - 0.5))
			cm_c += Vector3(0.0, -cos(ra), -sin(ra)) * cm_step
		GUN_LIB.chamfer_box(mag, ply, Vector3(0.052, 0.007, 0.086),
				cm_c, Vector3(6.0 * float(i), 0, 0), 0.0008, 3)
	# ⑫ 背带环×2（护木锥罩正下方 + 托底板左侧，环面 ⊥ X 竖环）
	GUN_LIB.torus_ring(root, stl, 0.004, 0.011, Vector3(0, -0.014, -0.17),
			Vector3(0, 0, 90), 28, 18)
	GUN_LIB.torus_ring(root, stl, 0.004, 0.011, Vector3(-0.031, -0.045, 0.345),
			Vector3(0, 0, 90), 28, 18)
	# ⑫ 棱边磨损×2（仅棱边露灰白金属、不整面做旧：机匣右上棱细条 + 台阶座
	#    前棱环线）
	GUN_LIB.chamfer_box(root, wear, Vector3(0.003, 0.005, 0.04),
			Vector3(0.0262, 0.060, -0.05), Vector3.ZERO, 0.0005, 3)
	GUN_LIB.chamfer_box(root, wear, Vector3(0.060, 0.003, 0.006),
			Vector3(0, 0.032, -0.262), Vector3.ZERO, 0.0005, 3)


## K416 突击步枪（官方考证 HK416 风格突击步枪，5.56×45mm，2026-10 商店枪）
## 考证特征逐条落件（HDGunLib 高模重建——基线 2247 → 公式推算 21229，红线
## POLY_MIN["k416"]；AR-15/M4 系上下机匣分体直托布局，默认通体黑色，枪身
## z -0.69(枪口) 到 +0.365(托底板) 全长 ≈1.05 模型尺，比 M4A1 略长——护木
## 较长 + 全长顶轨）：
## ①AR-15/M4 系布局：上机匣（平顶，顶面即全长轨座）+ 下机匣分体、直托结构，
##   全黑配色（黑阳极氧化铝机匣 + 黑聚合物护木/握把/枪托，polymer 主体 +
##   近黑金属细节 + 亮钢小件提层次）
## ②枪口鸟笼式消焰器：开筒内衬亮钢膛 + 两侧纵槽口 + 前挡环（A2 鸟笼同族）
## ③导气座 + 可折叠准星：护木前端导气座上立准星基座 + 圆柱准星 + 双护耳；
##   机匣后段轨上折叠照门（觇孔板 + 双耳）——真实机瞄为建模件（_finish_gun
##   iron 分支跳过兜底机瞄片，同 m14/asval 先例）
## ④长护木 + 全长皮卡汀尼顶轨（轨基从机匣尾直通护木头）+ 中部两节肋条状
##   滚花散热套筒（圆柱段 + 环件×3 读「滚花散热」）+ 左右侧面导轨贴片 +
##   底侧散热开孔
## ⑤AR 式 T 形拉机柄（机匣尾后置，杆 + 双翼三件）+ 机匣右侧带防尘盖抛壳窗
## ⑥机匣侧面白色刻字厂标：弹匣井左上 AMET 刻字条 + 编号刻印（白色 mrk 专用色）
## ⑦默认机械瞄具 = 折叠准星 + 照门组合（见③；红点/全息镜走 _scope_visual
##   既有链，挂点见 _ar_scope_anchor k416）
## ⑧STANAG 微弯聚合物弹匣 30 发：mag_k416 独立命名节点 + curved_mag 三段
##   5° 微弧 + 两面横向筋条刻度×3（随匣弧逐段转角，筋条比匣身宽 4mm 靠
##   几何凸起读影，asval 匣肋同法）
## ⑨手枪式握把（防滑指棱）+ 握把根部尾撑配重（亮钢配重块，ref_01 握把
##   底部浅色件）+ 下机匣保留 AR 标准控件：右侧弹匣卡笋 / 左侧空仓挂机杆 /
##   右侧快慢机 / 方形圆角扳机护圈 / 小握把与护木间下导轨衔接段
## ⑩HK416 风格多段伸缩骨架枪托：缓冲管 + 锁环 + 倒角托体 + 侧面漏空减重孔
##   ×4（暗件负形暗示）+ 斜切托底板 + 托下背带环
static func _ar_k416(mats: Dictionary, root: Node3D) -> void:
	var ply: StandardMaterial3D = mats["polymer"]   # ① 黑聚合物主体（机匣/护木/托/握把/弹匣）
	var met: StandardMaterial3D = mats["dark"]      # ① 近黑金属细节（轨/枪管/消焰器/控件）
	var stl: StandardMaterial3D = mats["steel"]     # ① 亮钢小件（准星/扳机/配重/环）
	var mrk: StandardMaterial3D = mats["kmark"]     # ⑥ 白色刻字厂标（AMET/编号）
	# ① 上机匣（平顶，s20 高分段：顶轨线高光顺滑直角棱消除）+ 下机匣——
	#    上下机匣分体、直托布局
	GUN_LIB.chamfer_box(root, ply, Vector3(0.055, 0.062, 0.26),
			Vector3(0, 0.034, -0.02), Vector3.ZERO, 0.003, 20)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.05, 0.052, 0.20),
			Vector3(0, -0.018, 0.01), Vector3.ZERO, 0.0025, 12)
	# ⑧ 弹匣井（下机匣前下，井底 y -0.0945 对 mag_k416 匣顶 -0.058 嵌入
	#    防接缝）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.054, 0.085, 0.09),
			Vector3(0, -0.052, -0.155), Vector3.ZERO, 0.002, 8)
	# ④ 全长皮卡汀尼顶轨：单根轨基（机匣尾 z +0.16 直通护木头 z -0.47）+
	#    连续楔齿×8（机匣段/护木段齿列连续无分段感）
	GUN_LIB.chamfer_box(root, met, Vector3(0.028, 0.012, 0.63),
			Vector3(0, 0.071, -0.155), Vector3.ZERO, 0.0015, 10)
	for i in 8:
		GUN_LIB.chamfer_box(root, met, Vector3(0.031, 0.006, 0.016),
				Vector3(0, 0.08, -0.44 + 0.075 * float(i)), Vector3.ZERO,
				0.0012, 5)
	# ⑤ AR 式 T 形拉机柄（机匣尾后置：杆 + 双翼三件，非侧拉）
	GUN_LIB.chamfer_box(root, met, Vector3(0.028, 0.007, 0.018),
			Vector3(0, 0.068, 0.105), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.006, 0.012),
			Vector3(-0.017, 0.068, 0.105), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.006, 0.012),
			Vector3(0.017, 0.068, 0.105), Vector3.ZERO, 0.0008, 3)
	# ⑤ 机匣右侧带防尘盖抛壳窗（盖板贴合右侧面）
	GUN_LIB.chamfer_box(root, met, Vector3(0.004, 0.024, 0.068),
			Vector3(0.0285, 0.032, -0.045), Vector3.ZERO, 0.0008, 3)
	# ⑥ 机匣侧面白色刻字厂标：AMET 刻字条 + 编号刻印（弹匣井左上）
	GUN_LIB.chamfer_box(root, mrk, Vector3(0.002, 0.005, 0.028),
			Vector3(-0.0283, -0.026, -0.135), Vector3.ZERO, 0.0005, 2)
	GUN_LIB.chamfer_box(root, mrk, Vector3(0.002, 0.003, 0.014),
			Vector3(-0.0283, -0.036, -0.14), Vector3.ZERO, 0.0004, 2)
	# ⑨ AR 标准控件：右侧弹匣卡笋 / 左侧空仓挂机杆 / 右侧快慢机 /
	#    下导轨衔接段（小握把与护木间）
	GUN_LIB.chamfer_box(root, met, Vector3(0.006, 0.012, 0.018),
			Vector3(0.029, -0.022, -0.105), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, met, Vector3(0.005, 0.013, 0.036),
			Vector3(-0.0285, 0.008, -0.035), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.004, 0.012, 0.028),
			Vector3(0.0285, 0.004, 0.03), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, met, Vector3(0.03, 0.008, 0.10),
			Vector3(0, -0.048, -0.14), Vector3.ZERO, 0.0008, 6)
	# ④ 长护木（0.33，顶面接全长轨）：主体倒角盒 + 左右侧导轨贴片（前段）+
	#    底侧散热开孔×3（前段底面）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.056, 0.06, 0.33),
			Vector3(0, 0.03, -0.305), Vector3.ZERO, 0.003, 20)
	for sx in [-1.0, 1.0]:
		GUN_LIB.chamfer_box(root, met, Vector3(0.006, 0.018, 0.065),
				Vector3(0.0305 * sx, 0.024, -0.43), Vector3.ZERO, 0.0008, 5)
	for i in 3:
		GUN_LIB.chamfer_box(root, met, Vector3(0.026, 0.006, 0.022),
				Vector3(0, -0.0025, -0.405 - 0.03 * float(i)), Vector3.ZERO,
				0.0006, 2)
	# ④ 中部肋条状滚花散热套筒两节：圆柱段（seg32）+ 环件×3 读「滚花散热」
	#    （筒 r 0.029 微凸护木侧面 1mm，环再凸 2.5mm——两节圆柱防滑散热段）
	GUN_LIB.barrel(root, met, 0.08, 0.058, Vector3(0, 0.03, -0.24),
			Vector3(90, 0, 0), 0, 32)
	GUN_LIB.torus_ring(root, met, 0.0285, 0.0315, Vector3(0, 0.03, -0.22),
			Vector3(90, 0, 0))
	GUN_LIB.torus_ring(root, met, 0.0285, 0.0315, Vector3(0, 0.03, -0.245),
			Vector3(90, 0, 0))
	GUN_LIB.torus_ring(root, met, 0.0285, 0.0315, Vector3(0, 0.03, -0.27),
			Vector3(90, 0, 0))
	GUN_LIB.barrel(root, met, 0.08, 0.058, Vector3(0, 0.03, -0.35),
			Vector3(90, 0, 0), 0, 32)
	GUN_LIB.torus_ring(root, met, 0.0285, 0.0315, Vector3(0, 0.03, -0.33),
			Vector3(90, 0, 0))
	GUN_LIB.torus_ring(root, met, 0.0285, 0.0315, Vector3(0, 0.03, -0.355),
			Vector3(90, 0, 0))
	GUN_LIB.torus_ring(root, met, 0.0285, 0.0315, Vector3(0, 0.03, -0.38),
			Vector3(90, 0, 0))
	# ③ 导气座（护木前端）+ 可折叠准星：基座 + 圆柱准星 + 双护耳
	GUN_LIB.chamfer_box(root, met, Vector3(0.03, 0.034, 0.032),
			Vector3(0, 0.044, -0.49), Vector3.ZERO, 0.001, 6)
	GUN_LIB.chamfer_box(root, met, Vector3(0.016, 0.01, 0.02),
			Vector3(0, 0.067, -0.49), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.barrel(root, stl, 0.014, 0.005, Vector3(0, 0.079, -0.49),
			Vector3.ZERO, 0, 16)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.02, 0.01),
			Vector3(-0.009, 0.077, -0.49), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.02, 0.01),
			Vector3(0.009, 0.077, -0.49), Vector3.ZERO, 0.0006, 3)
	# ③ 折叠照门（机匣后段轨上）：基座 + 觇孔板（后仰 10°）+ 双耳
	GUN_LIB.chamfer_box(root, met, Vector3(0.018, 0.008, 0.024),
			Vector3(0, 0.085, 0.075), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.005, 0.02, 0.006),
			Vector3(0, 0.098, 0.08), Vector3(-10, 0, 0), 0.0006, 3)
	# ② 枪管（36 段高分段，护木前裸露段）+ 鸟笼式消焰器：开筒内衬亮钢膛 +
	#    两侧纵槽口 + 前挡环
	GUN_LIB.barrel(root, met, 0.16, 0.022, Vector3(0, 0.03, -0.55),
			Vector3(90, 0, 0), 0, 36)
	GUN_LIB.tube(root, met, 0.06, 0.03, Vector3(0, 0.03, -0.66),
			Vector3(90, 0, 0), 0.003, 0, stl, 3, 32)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.004, 0.034),
			Vector3(-0.013, 0.03, -0.66), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.004, 0.034),
			Vector3(0.013, 0.03, -0.66), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.torus_ring(root, stl, 0.013, 0.018, Vector3(0, 0.03, -0.685),
			Vector3(90, 0, 0))
	# ⑨ 方形圆角扳机护圈（底梁 + 前后柱）+ 扳机
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.008, 0.07),
			Vector3(0, -0.065, 0.015), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.03, 0.008),
			Vector3(0, -0.047, -0.016), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.028, 0.008),
			Vector3(0, -0.048, 0.046), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.008, 0.024, 0.008),
			Vector3(0, -0.042, 0.014), Vector3(10, 0, 0), 0.0006, 2)
	# ⑨ 后握把（防滑指棱高模握把、后倾 20°，AR 握把角）：grip() 顶锚=旋转
	#    支点，HOLD_DELTA 精算锚点（见 hd_guns.gd k416 条目：Δ = MK4 基准
	#    (0,-0.022,-0.0018) − 本锚 (0,-0.030,0.075)）
	GUN_LIB.grip(root, ply, 0.092, Vector3(0, -0.03, 0.075), 20.0,
			0.036, 0.05, stl, 3)
	# ⑨ 握把根部尾撑配重（亮钢配重块，随握把 20° 后倾——ref_01 握把底部
	#    浅色件）：grip 本体底部 (0,-0.095,0) 局部 → 世界 (0,-0.119,0.108)，
	#    配重贴其下
	GUN_LIB.chamfer_box(root, stl, Vector3(0.044, 0.016, 0.062),
			Vector3(0, -0.127, 0.112), Vector3(-20, 0, 0), 0.001, 3)
	# ⑩ HK416 风格多段伸缩骨架枪托：缓冲管（seg32 开筒壁厚断面）+ 锁环 +
	#    倒角托体 + 侧面漏空减重孔×4 + 斜切托底板 + 托下背带环
	GUN_LIB.tube(root, met, 0.14, 0.034, Vector3(0, 0.014, 0.18),
			Vector3(90, 0, 0), 0.004, 0, null, 3, 32)
	GUN_LIB.torus_ring(root, stl, 0.016, 0.02, Vector3(0, 0.014, 0.125),
			Vector3(90, 0, 0))
	GUN_LIB.chamfer_box(root, ply, Vector3(0.046, 0.08, 0.15),
			Vector3(0, -0.002, 0.29), Vector3.ZERO, 0.003, 20)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.03, 0.016, 0.13),
			Vector3(0, 0.038, 0.28), Vector3.ZERO, 0.001, 6)
	for sy in [0.012, -0.018]:
		GUN_LIB.chamfer_box(root, met, Vector3(0.004, 0.024, 0.05),
				Vector3(-0.0253, float(sy), 0.285), Vector3.ZERO, 0.0006, 2)
		GUN_LIB.chamfer_box(root, met, Vector3(0.004, 0.024, 0.05),
				Vector3(0.0253, float(sy), 0.285), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, met, Vector3(0.052, 0.1, 0.016),
			Vector3(0, -0.016, 0.357), Vector3(12, 0, 0), 0.0015, 12)
	GUN_LIB.torus_ring(root, stl, 0.004, 0.011, Vector3(0, -0.03, 0.125),
			Vector3(0, 0, 90), 28, 18)
	# ⑧ 30 发 STANAG 微弯聚合物弹匣（独立命名节点 mag_k416：原点=匣顶中心，
	#    curved_mag 向下生长、5° 三段微弧弧向前；动画匣 show:false 照 m4a1
	#    先例，见 _ar_mag_of）
	var mag := Node3D.new()
	mag.name = "mag_k416"
	mag.position = Vector3(0, -0.058, -0.155)
	root.add_child(mag)
	GUN_LIB.curved_mag(mag, ply, Vector3(0.05, 0.175, 0.09), 5.0, 3, 3)
	# ⑧ 两面横向筋条刻度×3（随匣弧逐段转角 0/5/10°——筋条比匣身宽 4mm 两面
	#    同时出肋，黑聚合物同色靠几何凸起读影；步进/弧向逐段复刻 curved_mag
	#    的段心算法，asval 匣肋同法）
	var cm_step := 0.175 / 3.0
	var cm_c := Vector3(0, -cm_step * 0.5, 0)
	for i in 3:
		if i > 0:
			var ra := deg_to_rad(5.0 * (float(i) - 0.5))
			cm_c += Vector3(0.0, -cos(ra), -sin(ra)) * cm_step
		GUN_LIB.chamfer_box(mag, ply, Vector3(0.054, 0.007, 0.094),
				cm_c, Vector3(5.0 * float(i), 0, 0), 0.0008, 2)


## AN-94 突击步枪（官方考证 5.45×39mm「阿巴甘」，2026-10 商店枪·S12 微光赛季）
## 考证特征逐条落件（HDGunLib 高模重建——基线与红线见 HDGunLib.POLY_MIN["an94"]；
## 整体布局照 ref_03/ref_04（modernfirearms 左右整枪视图）：943mm 展开全长 →
## 枪身 z -0.706(喇叭口) 到 +0.276(托底胶垫) 全长 ≈0.98 模型尺；轮廓比 AK-74
## 更方正饱满——聚合物外壳上缘与枪管轴线近平行、等高贯穿）：
## ①大型双室制退/消焰器（第一识别件，快拆式）：侧视侧放「8」字双腔、两腔间
##   收腰、前缘外扩成喇叭口，直径明显大于枪管；侧壁多排圆形排气孔（每腔两排
##   ×两侧，torus 孔缘读「圆孔」）
## ②枪口装置后：准星基座带刺刀座，刺刀横置枪管右侧（水平贴放，ref_03 视觉）
## ③机匣顶部后端：回转式星形觇孔表尺——五角盘（barrel seg5 五棱柱）+ 沿盘缘
##   均布 5 觇孔（暗色短柱）+ 亮钢轴销，盘面立向（含枪管轴，ref_04 左侧见全盘）
## ④机匣左侧：俄式通用侧导轨座（燕尾槽基板+上下唇缘+后挡块）；原型无皮轨
## ⑤护木与上盖：黑玻纤增强聚合物整体外壳（外壳上体+下体+横向防滑凸棱×6+
##   上盖分缝条），将钢制内机匣整个包住——射击时内机匣在壳内后坐（延迟后坐）
## ⑥弹匣：AK-74 式 30 发弧匣竖直入井、弧度向前（2026-10-23 用户实测「匣歪了
##   没对齐井」定案去掉旧版 10° 侧倾——匣顶埋进井内对齐井口）：mag_an94
##   独立命名节点 + curved_mag 四段 13° 弧 + 横肋×3；弹匣井竖直
## ⑦枪托：右侧折叠骨架式塑料托（展开态建模）：铰链座+上骨架杆（续壳顶直线）+
##   斜撑+托底板+下钩唇+胶垫——中空大开孔（上杆与斜撑间的三角大孔，ref_03）
## ⑧一体化黑色聚合物握把（无木质部件，与枪身同材质同色）
## ⑨右侧长柄式三档快慢机（长杆+轴盘）+ 右侧拉机柄（杆+柄头，弹匣口上方偏后）
## ⑩通体哑光黑：聚合物黑壳（polymer）+磷化深灰钢（dark：枪管/准星座/弹匣井/
##   抛壳窗）+灰蓝钢识别件（blued：制退器/星形盘）+亮钢小件（steel：轴销/
##   扳机/背带环/刺刀），无木质色、无亮面大件
## ⑪扳机护圈镂空（底梁+前后柱）+ 右侧抛壳窗框（露出钢内机匣的暗窗）+
##   背带环×2（护木下+托底板左下）
## ⑫超点射机制（guns.cd_profile 射速档案：按压内首对 0.0333s/1800rpm、之后
##   0.1s/600rpm）——外观不受影响，手感件在 hd_guns.try_fire/BURST_SOFT_*
static func _ar_an94(mats: Dictionary, root: Node3D) -> void:
	var shell: StandardMaterial3D = mats["polymer"]   # ⑩ 黑玻纤聚合物外壳（护木+上盖整体件）
	var stl: StandardMaterial3D = mats["dark"]        # ⑩ 磷化深灰钢（枪管/准星座/弹匣井/抛壳窗）
	var mz: StandardMaterial3D = mats["blued"]        # ⑩ 灰蓝钢识别件（制退器/星形表尺盘）
	var brt: StandardMaterial3D = mats["steel"]       # ⑩ 亮钢小件（轴销/扳机/背带环/刺刀）
	# ⑤ 聚合物整体外壳上体（包钢内机匣；上缘 y 0.068 与枪管轴 0.03 平行等高
	#    贯穿 z -0.535..+0.085——「比 AK-74 方正饱满」的轮廓根）+ 下体（弹匣
	#    井区/握把座）+ 前段横向防滑凸棱×6 + 上盖分缝条 + 上盖凸棱×2
	GUN_LIB.chamfer_box(root, shell, Vector3(0.054, 0.068, 0.62),
			Vector3(0, 0.034, -0.225), Vector3.ZERO, 0.0035, 24)
	GUN_LIB.chamfer_box(root, shell, Vector3(0.050, 0.046, 0.30),
			Vector3(0, -0.021, -0.045), Vector3.ZERO, 0.003, 20)
	for i in 6:
		GUN_LIB.chamfer_box(root, shell, Vector3(0.058, 0.058, 0.006),
				Vector3(0, 0.032, -0.49 + 0.075 * float(i)), Vector3.ZERO,
				0.0008, 6)
	GUN_LIB.chamfer_box(root, shell, Vector3(0.050, 0.006, 0.60),
			Vector3(0, 0.0695, -0.22), Vector3.ZERO, 0.001, 20)
	for i in 2:
		GUN_LIB.chamfer_box(root, shell, Vector3(0.056, 0.010, 0.006),
				Vector3(0, 0.0715, -0.09 + 0.095 * float(i)), Vector3.ZERO,
				0.0008, 4)
	# ① 大型双室制退/消焰器（快拆式，灵魂件）：快拆锁环 → 后腔（d0.044）→
	#    收腰环带（d0.030 两腔间收腰）→ 前腔（d0.046 稍大）→ 前缘两级外扩
	#    喇叭口（torus 阶梯环读「外扩喇叭」）；直径全段明显大于枪管 d0.020
	GUN_LIB.tube(root, mz, 0.024, 0.035, Vector3(0, 0.03, -0.601),
			Vector3(90, 0, 0), 0.003, 0, null, 3, 36)
	GUN_LIB.tube(root, mz, 0.050, 0.044, Vector3(0, 0.03, -0.630),
			Vector3(90, 0, 0), 0.003, 0, stl, 3, 32)
	GUN_LIB.tube(root, mz, 0.016, 0.030, Vector3(0, 0.03, -0.652),
			Vector3(90, 0, 0), 0.003, 0, stl, 3, 24)
	GUN_LIB.tube(root, mz, 0.036, 0.046, Vector3(0, 0.03, -0.674),
			Vector3(90, 0, 0), 0.003, 0, stl, 3, 32)
	GUN_LIB.torus_ring(root, mz, 0.0175, 0.024, Vector3(0, 0.03, -0.691),
			Vector3(90, 0, 0))
	GUN_LIB.torus_ring(root, mz, 0.019, 0.0275, Vector3(0, 0.03, -0.700),
			Vector3(90, 0, 0))
	# ① 侧壁多排圆形排气孔：每腔两排（枪管轴上下 ±7.5/8mm）、左右两侧面，
	#    torus 孔缘（环轴沿 X 穿壁）读「圆孔」——后腔 3 孔/排、前腔 2 孔/排
	for sx in [-1.0, 1.0]:
		var fx := float(sx)
		for i in 3:
			for sy in [-0.0075, 0.0075]:
				GUN_LIB.torus_ring(root, stl, 0.0028, 0.0052,
						Vector3(0.022 * fx, 0.03 + sy, -0.617 - 0.013 * float(i)),
						Vector3(0, 0, 90), 24, 12)
		for i in 2:
			for sy in [-0.008, 0.008]:
				GUN_LIB.torus_ring(root, stl, 0.0028, 0.0052,
						Vector3(0.023 * fx, 0.03 + sy, -0.665 - 0.013 * float(i)),
						Vector3(0, 0, 90), 24, 12)
	# ② 枪管裸露段（外壳前缘 -0.535 到锁环 -0.589，36 段 + 近口螺纹环×2）+
	#    准星基座（骑枪管上方带护耳）+ 柱形准星 + 刺刀座 + 刺刀横置右侧
	GUN_LIB.barrel(root, stl, 0.056, 0.020, Vector3(0, 0.03, -0.562),
			Vector3(90, 0, 0), 2, 36)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.030, 0.034, 0.026),
			Vector3(0, 0.048, -0.556), Vector3.ZERO, 0.001, 6)
	GUN_LIB.barrel(root, mz, 0.018, 0.006, Vector3(0, 0.074, -0.556),
			Vector3.ZERO, 0, 16)
	for sx in [-1.0, 1.0]:
		GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.022, 0.014),
				Vector3(0.011 * sx, 0.072, -0.556), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.014, 0.012, 0.030),
			Vector3(0.014, 0.026, -0.552), Vector3.ZERO, 0.001, 4)
	GUN_LIB.chamfer_box(root, brt, Vector3(0.012, 0.016, 0.048),
			Vector3(0.026, 0.030, -0.478), Vector3.ZERO, 0.0008, 6)
	GUN_LIB.chamfer_box(root, brt, Vector3(0.012, 0.030, 0.008),
			Vector3(0.026, 0.030, -0.505), Vector3.ZERO, 0.0008, 4)
	GUN_LIB.chamfer_box(root, brt, Vector3(0.004, 0.016, 0.062),
			Vector3(0.026, 0.030, -0.540), Vector3.ZERO, 0.0008, 6)
	# ③ 回转式星形觇孔表尺（机匣顶部后端）：表尺座 + 盘侧护耳板×2 + 五角盘
	#    （barrel seg5 = 五棱柱，盘面立向含枪管轴——ref_04 左侧视图见全盘）+
	#    沿盘缘均布 5 觇孔（72° 步进，暗色短柱沿盘轴穿盘读「孔」）+ 亮钢轴销
	#    + 盘缘拨柄小块
	GUN_LIB.chamfer_box(root, stl, Vector3(0.036, 0.020, 0.054),
			Vector3(0, 0.078, 0.048), Vector3.ZERO, 0.001, 8)
	for sx in [-1.0, 1.0]:
		GUN_LIB.chamfer_box(root, stl, Vector3(0.004, 0.036, 0.040),
				Vector3(0.008 * sx, 0.102, 0.048), Vector3.ZERO, 0.0008, 4)
	GUN_LIB.barrel(root, mz, 0.007, 0.034, Vector3(0, 0.102, 0.048),
			Vector3(0, 0, 90), 0, 5)
	for k in 5:
		var sa := PI / 2.0 + TAU * float(k) / 5.0
		GUN_LIB.barrel(root, stl, 0.010, 0.0045,
				Vector3(0, 0.102 + 0.0105 * cos(sa), 0.048 + 0.0105 * sin(sa)),
				Vector3(0, 0, 90), 0, 10)
	GUN_LIB.barrel(root, brt, 0.016, 0.007, Vector3(0, 0.102, 0.048),
			Vector3(0, 0, 90), 0, 12)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.006, 0.008, 0.012),
			Vector3(0, 0.112, 0.066), Vector3.ZERO, 0.0006, 3)
	# ④ 机匣左侧俄式通用侧导轨座（燕尾槽）：基板 + 上唇缘 + 下支撑缘 + 后
	#    定位挡块（加挂瞄具的侧装接口——原型无皮卡汀尼顶轨）
	GUN_LIB.chamfer_box(root, stl, Vector3(0.010, 0.036, 0.15),
			Vector3(-0.031, 0.036, -0.02), Vector3.ZERO, 0.001, 8)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.008, 0.012, 0.14),
			Vector3(-0.0345, 0.050, -0.02), Vector3.ZERO, 0.0008, 6)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.008, 0.010, 0.14),
			Vector3(-0.0345, 0.024, -0.02), Vector3.ZERO, 0.0008, 6)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.010, 0.040, 0.014),
			Vector3(-0.031, 0.036, 0.062), Vector3.ZERO, 0.0008, 4)
	# ⑥ 弹匣井（磷化钢，竖直）+ AK-74 式 30 发弧匣竖直插入、弧度向前：
	#    旧版匣/井整体绕枪管轴侧倾 10°（两侧转心不同致匣口对不上井口，用户
	#    实测「弹匣歪了且没对齐弹匣井」）——修：井与匣都取正，匣顶埋进井内
	#    0.038 对齐井口（真实 AN-94 匣只有向前弧度，侧倾去掉）
	GUN_LIB.chamfer_box(root, stl, Vector3(0.050, 0.060, 0.086),
			Vector3(0, -0.050, -0.115), Vector3.ZERO, 0.002, 12)
	var mag := Node3D.new()
	mag.name = "mag_an94"
	mag.position = Vector3(0, -0.042, -0.115)
	mag.rotation_degrees = Vector3.ZERO
	root.add_child(mag)
	GUN_LIB.curved_mag(mag, shell, Vector3(0.048, 0.18, 0.076), 13.0, 4, 3)
	var cm_step := 0.18 / 3.0
	var cm_c := Vector3(0, -cm_step * 0.5, 0)
	for i in 3:
		if i > 0:
			var ra := deg_to_rad(13.0 * (float(i) - 0.5))
			cm_c += Vector3(0.0, -cos(ra), -sin(ra)) * cm_step
		GUN_LIB.chamfer_box(mag, shell, Vector3(0.052, 0.007, 0.080),
				cm_c, Vector3(13.0 * float(i), 0, 0), 0.0008, 2)
	# ⑦ 右侧折叠骨架式枪托（展开态建模，中空大开孔）：铰链座块 + 铰链销 +
	#    折叠释放钮（右）+ 上骨架杆（上缘续外壳顶线 y 0.068）+ 斜撑杆（前上
	#    后下——与上杆围出三角大孔）+ 托底板 + 底板下钩唇 + 托底胶垫
	GUN_LIB.chamfer_box(root, stl, Vector3(0.044, 0.050, 0.046),
			Vector3(0, 0.040, 0.108), Vector3.ZERO, 0.002, 12)
	GUN_LIB.barrel(root, brt, 0.050, 0.009, Vector3(0, 0.052, 0.118),
			Vector3(0, 0, 90), 0, 16)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.008, 0.016, 0.020),
			Vector3(0.027, 0.040, 0.118), Vector3.ZERO, 0.0008, 4)
	GUN_LIB.chamfer_box(root, shell, Vector3(0.018, 0.024, 0.145),
			Vector3(0, 0.056, 0.193), Vector3.ZERO, 0.0015, 8)
	GUN_LIB.chamfer_box(root, shell, Vector3(0.016, 0.018, 0.185),
			Vector3(0, -0.010, 0.185), Vector3(32, 0, 0), 0.0015, 8)
	GUN_LIB.chamfer_box(root, shell, Vector3(0.036, 0.118, 0.014),
			Vector3(0, 0.002, 0.262), Vector3.ZERO, 0.002, 12)
	GUN_LIB.chamfer_box(root, shell, Vector3(0.034, 0.020, 0.028),
			Vector3(0, -0.047, 0.251), Vector3.ZERO, 0.001, 6)
	GUN_LIB.chamfer_box(root, shell, Vector3(0.038, 0.120, 0.007),
			Vector3(0, 0.002, 0.2725), Vector3.ZERO, 0.001, 6)
	# ⑨ 右侧长柄式三档快慢机（保险/单发/连发长杆 + 轴盘）+ 右侧拉机柄
	#    （杆 + 柄头，弹匣口上方偏后）
	GUN_LIB.chamfer_box(root, stl, Vector3(0.006, 0.013, 0.088),
			Vector3(0.0295, 0.010, 0.028), Vector3.ZERO, 0.0008, 5)
	GUN_LIB.barrel(root, stl, 0.010, 0.014, Vector3(0.0295, 0.014, 0.072),
			Vector3(0, 0, 90), 0, 16)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.012, 0.008, 0.042),
			Vector3(0.030, 0.028, -0.03), Vector3.ZERO, 0.0008, 4)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.010, 0.014, 0.010),
			Vector3(0.034, 0.028, -0.048), Vector3.ZERO, 0.0006, 4)
	# ⑪ 右侧抛壳窗框（露出钢内机匣的暗窗——外壳右侧面开口）+ 镂空扳机护圈
	#    （底梁+前后柱）+ 扳机 + 背带环×2（护木下 + 托底板左下）
	GUN_LIB.chamfer_box(root, stl, Vector3(0.004, 0.020, 0.058),
			Vector3(0.0275, 0.040, -0.035), Vector3.ZERO, 0.0008, 5)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.012, 0.007, 0.088),
			Vector3(0, -0.056, -0.005), Vector3.ZERO, 0.0008, 6)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.012, 0.026, 0.008),
			Vector3(0, -0.040, -0.046), Vector3.ZERO, 0.0008, 4)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.012, 0.028, 0.008),
			Vector3(0, -0.040, 0.036), Vector3.ZERO, 0.0008, 4)
	GUN_LIB.chamfer_box(root, brt, Vector3(0.008, 0.024, 0.008),
			Vector3(0, -0.043, -0.003), Vector3(14, 0, 0), 0.0006, 3)
	GUN_LIB.torus_ring(root, brt, 0.004, 0.011, Vector3(0, -0.030, -0.36),
			Vector3(0, 0, 90), 28, 18)
	GUN_LIB.torus_ring(root, brt, 0.004, 0.011, Vector3(-0.024, -0.040, 0.250),
			Vector3(0, 0, 90), 28, 18)
	# ⑧ 一体化黑色聚合物握把（无木质、与枪身同材质同色，后倾 20° 指棱高模
	#    握把）：grip() 顶锚=旋转支点，HOLD_DELTA 精算锚点（见 hd_guns.gd
	#    an94 条目：Δ = MK4 基准 (0,-0.022,-0.0018) − 本锚 (0,-0.030,0.075)）
	GUN_LIB.grip(root, shell, 0.088, Vector3(0, -0.030, 0.075), 20.0,
			0.036, 0.050, brt, 3)


## SR25 射手步枪（官方考证 7.62×51mm 半自动 DMR，2026-10 商店枪·群星赛季）
## 考证特征逐条落件（HDGunLib 高模重建——基线 4173 → 实测以 count_vertices
## 为准，红线 POLY_MIN["sr25"]；整枪布局照 ref_01/ref_02/ref_05：AR-10/M110
## 系全尺寸半自动 DMR，上下机匣分体、弹匣井位于握把前方、尾部接伸缩枪托，
## 枪身 z -0.76(消音器口) 到 +0.39(托底垫) 全长 ≈1.15 模型尺——全枪册最长，
## 「整枪比突击步枪明显更长更重」。2026-10 首轮判图 7.5/11 返工：本轮补
## 特征11 瞄具/特征10 出筒脚架/特征9 前握把+握把座/特征14 放大铭牌/
## 特征13 分材质/特征8 骨架托减薄，并修复「顶轨与护木筒互吞」——旧版筒心
## y 0.030 外径 0.058（顶 0.088）盖过轨齿顶 0.083 与前置准星整段：护木段
## 顶轨/准星全部藏进筒内不可见；现筒降位缩径（心 0.024/外径 0.054，顶
## 0.051）+ 筒顶加 URX 桥接座，全长轨齿出露，准星改挂轨顶）：
## ①整体布局：AR-10 系上下机匣分体（平顶上机匣 + 弹匣井/握把座下机匣），
##   金属机匣 + 聚合物护木/弹匣/握把/托体分质（特征13：m14steel 磷化钢
##   机匣亮一档 vs polymer 哑光黑家具，ref_04 金属磨损面/聚合物哑光面对比）
## ②KAC 风格浮置式圆筒护木（第一识别件）：seg48 圆管开筒浮置（不触枪管）
##   + 外壁一圈圈横向肋条环×6（torus 环件——散热/防滑槽，ref_04 特写最
##   清晰）+ 前端收口环 + 筒顶 URX 桥接座（衔接轨基与筒身——轨筒不再互吞）
## ③全长 MIL-STD-1913 鱼骨导轨：单根轨基从机匣尾直通护木头 + 连续楔齿×8
##   （护木左右侧面铺导轨贴片+横齿×4×2、底面导轨+横齿×3——改装分解图
##   ref_01 的贴片/脚架/前握把安装位）
## ④机械瞄具：护木前端可折叠立式准星（轨顶基座+圆柱准星+双护耳，ref_04
##   竖起的准星翼）+ 机匣尾部轨上折叠觇孔照门——真实机瞄为建模件
##   （_finish_gun iron 分支跳过兜底机瞄片，同 k416 先例）
## ⑤细长重型枪管：护木前端浮置伸出（48 段高分段裸管段）
## ⑥大直径圆柱形战术消音器（第二识别件，常装）：d0.050 粗管 + 尾锁环 +
##   近口接缝环带×2 + 前挡环（ref_03/ref_05 特写；音效/火光仍走普通枪
##   路径——消音机制只认改枪台 sup_provider，本件为外观考证件）
## ⑦20 发 7.62×51 直-微弧弹匣：mag_sr25 独立命名节点 + curved_mag 三段
##   4° 微弧 + 两面横向加强筋×3（ref_01/02 侧视「平直略带弧度、侧面有
##   加强筋」；面板容量 20）
## ⑧伸缩式精准枪托（特征8 骨架化减薄返工）：缓冲管 + 锁环 + 骨架框架托
##   （顶板+前立柱+尾立板+下斜撑四边框——框内透空见缓冲管=骨架化，替代
##   旧版 0.048×0.085 实心厚托）+ 贴腮板独立升高 0.022 台阶（顶板上另起
##   一层，台阶清晰）+ 腮板搓纹×4 + 橡胶托底垫 + 托底钩 + 托侧/腮板调节钮
##   （ref_01 枪托放大：骨架框 + 升高贴腮板 + 厚胶垫）
## ⑨前握把 + 握把座（特征9 返工补件）：护木底轨前握把（连接座+前倾 8°
##   握把体+指槽×3，ref_01 前握把标注）+ 下机匣后握把座（握把前方金属座
##   块，ref_01 握把座标注）+ AR 式手枪握把（后倾 20° 指棱高模握把=后握把）
## ⑩导轨脚架（特征10 返工出筒）：护木底轨收拢双腿——旧版腿心 y -0.014
##   整段藏进筒内不可见；现挂座/双腿/足垫全挂底轨下方（y ≤ -0.019）出筒
##   可见 + 双腿轴钮（ref_01 导轨脚架标注）
## ⑪（2026-10-26 用户定案「这把枪原来不带瞄准镜」——旧版自带 2.5-8 倍镜+
##   45° 侧瞄已整段拆除，改装镜走 _finish_gun 通用 else 路径照常上轨）+
##   AR 系尾部 T 形拉机柄 + 右侧抛壳窗防尘盖/偏转楔 +
##   弹匣卡笋/快慢机 + 上机匣右侧白色刻印铭牌×3（特征14 返工放大：主
##   铭牌 0.035 长 + 编号行 + 二维块，ref_04 白色数据铭牌特写，kmark 色）
## ⑫配色材质（特征13 返工分质）：机匣/弹匣井/握把座 = m14steel 磷化深灰
##   钢（亮一档读「金属」）；护木筒/托体/贴腮板/握把/弹匣/前握把 = polymer
##   哑光黑聚合物；导轨/齿/肋环/脚架/镜筒 = dark 近黑金属；准星/镜环/
##   镜片/钮 = steel 亮钢；胶垫/目镜杯/指槽/足垫 = m14dark 橡胶；铭牌 =
##   kmark 白刻印——全部既有材质传参，零新材质
static func _ar_sr25(mats: Dictionary, root: Node3D) -> void:
	var rec: StandardMaterial3D = mats["m14steel"]  # ⑫ 磷化深灰钢（机匣/井/握把座）
	var ply: StandardMaterial3D = mats["polymer"]   # ⑫ 哑光黑聚合物（护木/托/握把/弹匣）
	var met: StandardMaterial3D = mats["dark"]      # ⑫ 近黑金属（导轨/枪管/消音器/脚架/镜体）
	var stl: StandardMaterial3D = mats["steel"]     # ⑫ 亮钢小件（准星/镜环/镜片/调节钮）
	var rub: StandardMaterial3D = mats["m14dark"]   # ⑫ 橡胶件（托底垫/目镜杯/指槽/足垫）
	var mrk: StandardMaterial3D = mats["kmark"]     # ⑪ 白色刻印铭牌（ref_04 特写）
	var bkl: StandardMaterial3D = mats["bakelite"]  # ⑪ 侧瞄红点评（暖橙读「通电红点」）
	# ① 上下机匣分体：平顶上机匣（s24 高分段：顶轨线高光顺滑直角棱消除，
	#    顶面即③全长轨座）+ 下机匣（弹匣井/握把座一体）——AR-10 系布局；
	#    磷化钢亮色与聚合物家具分质（特征13）
	GUN_LIB.chamfer_box(root, rec, Vector3(0.056, 0.066, 0.30),
			Vector3(0, 0.036, -0.03), Vector3.ZERO, 0.003, 24)
	GUN_LIB.chamfer_box(root, rec, Vector3(0.052, 0.054, 0.20),
			Vector3(0, -0.010, 0.02), Vector3.ZERO, 0.0025, 16)
	# ③ 全长 MIL-STD-1913 鱼骨顶轨：单根轨基（机匣尾 z +0.12 直通护木头
	#    z -0.46）+ 连续楔齿×8（机匣段/护木段齿列连续无分段感）
	GUN_LIB.chamfer_box(root, met, Vector3(0.028, 0.014, 0.58),
			Vector3(0, 0.071, -0.17), Vector3.ZERO, 0.0015, 12)
	for i in 8:
		GUN_LIB.chamfer_box(root, met, Vector3(0.031, 0.006, 0.016),
				Vector3(0, 0.080, -0.44 + 0.075 * float(i)), Vector3.ZERO,
				0.0012, 8)
	# ⑪ AR 系尾部 T 形拉机柄（机匣尾后置：杆 + 双翼三件，非侧拉杆——
	#    「采用AR系统」的拉机柄形制；游戏「枪机自动后拉」为手感配件不改外观）
	GUN_LIB.chamfer_box(root, met, Vector3(0.030, 0.007, 0.018),
			Vector3(0, 0.068, 0.105), Vector3.ZERO, 0.0008, 6)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.006, 0.012),
			Vector3(-0.018, 0.068, 0.105), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.006, 0.012),
			Vector3(0.018, 0.068, 0.105), Vector3.ZERO, 0.0008, 3)
	# ⑪ 右侧抛壳窗防尘盖 + 抛壳偏转楔（盖板贴合右侧面，k416 同族件）
	GUN_LIB.chamfer_box(root, met, Vector3(0.004, 0.024, 0.068),
			Vector3(0.0285, 0.036, -0.05), Vector3.ZERO, 0.0008, 5)
	GUN_LIB.chamfer_box(root, met, Vector3(0.008, 0.016, 0.014),
			Vector3(0.0285, 0.030, -0.005), Vector3.ZERO, 0.0006, 4)
	# ⑪ 上机匣右侧白色刻印铭牌×3（特征14 返工放大：主铭牌 0.035 长 +
	#    编号行 + 二维方块——ref_04 右下机匣白色数据铭牌特写，旧版 2mm
	#    细线暗场不可判读）
	GUN_LIB.chamfer_box(root, mrk, Vector3(0.002, 0.014, 0.035),
			Vector3(0.0287, 0.013, -0.1125), Vector3.ZERO, 0.0005, 3)
	GUN_LIB.chamfer_box(root, mrk, Vector3(0.002, 0.005, 0.030),
			Vector3(0.0287, 0.030, -0.135), Vector3.ZERO, 0.0005, 3)
	GUN_LIB.chamfer_box(root, mrk, Vector3(0.002, 0.010, 0.010),
			Vector3(0.0287, 0.013, -0.084), Vector3.ZERO, 0.0005, 3)
	# ② KAC 风格浮置式圆筒护木（第一识别件）：seg48 圆管开筒（尾封前开、
	#    内衬露壁厚断面）——浮置式不触枪管；降位缩径（心 y 0.024/外径
	#    0.054，顶 0.051）让出全长顶轨——修复旧版筒顶 0.088 吞轨齿/准星
	GUN_LIB.tube(root, ply, 0.36, 0.054, Vector3(0, 0.024, -0.31),
			Vector3(90, 0, 0), 0.004, 0, null, 3, 48)
	# ② 外壁一圈圈横向肋条环×6（散热/防滑槽——torus 环件沿筒身均布，
	#    ref_04 白板原厂护木特写最清晰的特征）
	for i in 6:
		GUN_LIB.torus_ring(root, met, 0.0245, 0.0295,
				Vector3(0, 0.024, -0.155 - 0.06 * float(i)), Vector3(90, 0, 0))
	# ② 护木前端收口环
	GUN_LIB.torus_ring(root, met, 0.0245, 0.029, Vector3(0, 0.024, -0.49),
			Vector3(90, 0, 0))
	# ② URX 桥接座：筒顶与轨基之间的全长桥（0.020 高——轨筒衔接件，
	#    ref_04/05 轨下整条桥体轮廓）
	GUN_LIB.chamfer_box(root, met, Vector3(0.028, 0.020, 0.34),
			Vector3(0, 0.055, -0.31), Vector3.ZERO, 0.0012, 12)
	# ③ 护木左右侧面导轨贴片（3/9 点位 3mm 出肋贴筒面）+ 横齿×4×2
	#    （改装贴片/侧瞄具安装位，ref_01 左右贴片标注）
	for sx in [-1.0, 1.0]:
		var fx := float(sx)
		GUN_LIB.chamfer_box(root, met, Vector3(0.006, 0.020, 0.24),
				Vector3(0.030 * fx, 0.024, -0.31), Vector3.ZERO, 0.0008, 5)
		for i in 4:
			GUN_LIB.chamfer_box(root, met, Vector3(0.005, 0.016, 0.014),
					Vector3(0.0325 * fx, 0.024, -0.405 + 0.03 * float(i)),
					Vector3.ZERO, 0.0006, 4)
	# ③ 护木底部导轨（前握把/脚架安装位）+ 横齿×3——贴筒底下沿出露
	#    （旧版心 y 0.003 整段藏进筒内不可见，现筒底 -0.003、轨心 -0.009）
	GUN_LIB.chamfer_box(root, met, Vector3(0.022, 0.008, 0.24),
			Vector3(0, -0.009, -0.31), Vector3.ZERO, 0.0008, 4)
	for i in 3:
		GUN_LIB.chamfer_box(root, met, Vector3(0.026, 0.006, 0.014),
				Vector3(0, -0.016, -0.405 + 0.03 * float(i)), Vector3.ZERO,
				0.0006, 4)
	# ④ 可折叠立式准星（护木前端轨顶，ref_04 竖起的准星翼）：基座 + 圆柱
	#    准星 + 双护耳——旧版心 y 0.048 藏进筒内，现改挂轨齿顶 0.083
	GUN_LIB.chamfer_box(root, met, Vector3(0.028, 0.024, 0.030),
			Vector3(0, 0.095, -0.45), Vector3.ZERO, 0.001, 10)
	for sx in [-1.0, 1.0]:
		GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.024, 0.012),
				Vector3(0.009 * float(sx), 0.117, -0.45), Vector3.ZERO,
				0.0006, 5)
	GUN_LIB.barrel(root, stl, 0.016, 0.014, Vector3(0, 0.117, -0.45),
			Vector3.ZERO, 0, 16)
	# ④ 折叠觇孔照门（机匣尾部轨上）：基座 + 觇孔板（后仰 10°）
	GUN_LIB.chamfer_box(root, met, Vector3(0.020, 0.008, 0.026),
			Vector3(0, 0.088, 0.075), Vector3.ZERO, 0.0008, 6)
	GUN_LIB.chamfer_box(root, met, Vector3(0.005, 0.020, 0.006),
			Vector3(0, 0.100, 0.080), Vector3(-10, 0, 0), 0.0006, 5)
	# ⑤ 细长重型枪管（护木前端浮置伸出段，48 段高分段）
	GUN_LIB.barrel(root, met, 0.09, 0.020, Vector3(0, 0.03, -0.535),
			Vector3(90, 0, 0), 0, 48)
	# ⑥ 大直径圆柱形战术消音器（第二识别件，常装）：尾锁环（骑裸管与
	#    消音器之间）+ d0.050 粗管（seg40 内衬亮钢膛）+ 近口接缝环带×2 +
	#    前挡环（ref_03/ref_05 特写；外观考证件——音效/火光仍走普通枪
	#    路径，消音机制只认改枪台 sup_provider）
	GUN_LIB.torus_ring(root, met, 0.021, 0.028, Vector3(0, 0.03, -0.565),
			Vector3(90, 0, 0))
	GUN_LIB.tube(root, met, 0.20, 0.050, Vector3(0, 0.03, -0.66),
			Vector3(90, 0, 0), 0.004, 0, stl, 3, 40)
	GUN_LIB.torus_ring(root, met, 0.0235, 0.0255, Vector3(0, 0.03, -0.735),
			Vector3(90, 0, 0), 24, 12)
	GUN_LIB.torus_ring(root, met, 0.0235, 0.0255, Vector3(0, 0.03, -0.715),
			Vector3(90, 0, 0), 24, 12)
	GUN_LIB.torus_ring(root, met, 0.017, 0.0245, Vector3(0, 0.03, -0.753),
			Vector3(90, 0, 0))
	# ⑦ 弹匣井（下机匣前下、握把前方——AR-10 系布局；井底 y -0.0875 对
	#    mag_sr25 匣顶 -0.048 嵌入防接缝）
	GUN_LIB.chamfer_box(root, rec, Vector3(0.056, 0.075, 0.088),
			Vector3(0, -0.050, -0.145), Vector3.ZERO, 0.002, 12)
	# ⑧ 伸缩式精准枪托（特征8 骨架化返工）：缓冲管（seg32 开筒壁厚断面）+
	#    锁环 + 骨架框架（顶板/前立柱/尾立板/下斜撑四边——框内透空见缓冲
	#    管，替代旧版实心厚托 0.048×0.085「偏厚笨重」）+ 贴腮板（顶板上另
	#    起一层 0.022 台阶——「贴腮板台阶不清」修复）+ 腮板搓纹×4 + 橡胶
	#    托底垫 + 托底钩 + 托侧/腮板调节钮（ref_01 枪托放大）
	GUN_LIB.tube(root, met, 0.22, 0.038, Vector3(0, 0.014, 0.21),
			Vector3(90, 0, 0), 0.004, 0, null, 3, 32)
	GUN_LIB.torus_ring(root, stl, 0.017, 0.021, Vector3(0, 0.014, 0.135),
			Vector3(90, 0, 0))
	GUN_LIB.chamfer_box(root, ply, Vector3(0.036, 0.020, 0.16),
			Vector3(0, 0.040, 0.295), Vector3.ZERO, 0.002, 12)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.036, 0.075, 0.016),
			Vector3(0, -0.008, 0.245), Vector3.ZERO, 0.0015, 8)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.036, 0.100, 0.024),
			Vector3(0, -0.010, 0.363), Vector3.ZERO, 0.002, 12)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.036, 0.016, 0.125),
			Vector3(0, -0.050, 0.305), Vector3(15, 0, 0), 0.0015, 8)
	GUN_LIB.chamfer_box(root, rub, Vector3(0.048, 0.088, 0.014),
			Vector3(0, -0.013, 0.381), Vector3.ZERO, 0.002, 10)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.034, 0.022, 0.055),
			Vector3(0, -0.066, 0.345), Vector3.ZERO, 0.0015, 4)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.040, 0.022, 0.11),
			Vector3(0, 0.061, 0.29), Vector3.ZERO, 0.0018, 10)
	for i in 4:
		GUN_LIB.chamfer_box(root, met, Vector3(0.044, 0.004, 0.008),
				Vector3(0, 0.074, 0.255 + 0.025 * float(i)), Vector3.ZERO,
				0.0006, 3)
	GUN_LIB.torus_ring(root, stl, 0.005, 0.011, Vector3(0.024, 0.040, 0.30),
			Vector3(0, 0, 90), 28, 18)
	GUN_LIB.torus_ring(root, stl, 0.004, 0.010,
			Vector3(-0.024, 0.061, 0.335), Vector3(0, 0, 90), 28, 18)
	# ⑩ 导轨脚架（特征10 返工出筒，ref_01 导轨脚架标注）：挂座骑底轨前段
	#    齿下（y -0.025）+ 双腿并拢指向后方贴底轨下侧（y -0.031 全段出筒
	#    可见——旧版腿心 -0.014 藏进筒内）+ 足垫×2 + 双腿轴钮
	GUN_LIB.chamfer_box(root, met, Vector3(0.030, 0.012, 0.05),
			Vector3(0, -0.025, -0.43), Vector3.ZERO, 0.001, 6)
	for sx in [-1.0, 1.0]:
		GUN_LIB.chamfer_box(root, met, Vector3(0.009, 0.012, 0.17),
				Vector3(0.0095 * float(sx), -0.031, -0.345), Vector3.ZERO,
				0.0008, 5)
		GUN_LIB.chamfer_box(root, rub, Vector3(0.011, 0.008, 0.016),
				Vector3(0.0095 * float(sx), -0.031, -0.262), Vector3.ZERO,
				0.0006, 4)
		GUN_LIB.barrel(root, stl, 0.008, 0.010,
				Vector3(0.016 * float(sx), -0.025, -0.43),
				Vector3(0, 0, 90), 0, 12)
	# ⑨ 前握把（特征9 返工补件，ref_01 前握把标注）：底轨连接座 + 前倾 8°
	#    握把体 + 前脸指槽×3——旧版缺失
	GUN_LIB.chamfer_box(root, met, Vector3(0.026, 0.010, 0.05),
			Vector3(0, -0.024, -0.24), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.030, 0.080, 0.040),
			Vector3(0, -0.069, -0.235), Vector3(8, 0, 0), 0.002, 6)
	for i in 3:
		GUN_LIB.chamfer_box(root, rub, Vector3(0.028, 0.006, 0.006),
				Vector3(0, -0.049 - 0.016 * float(i), -0.258),
				Vector3(8, 0, 0), 0.0006, 3)
	# ⑨ 后握把座（特征9 返工补件，ref_01 握把座标注）：下机匣后下金属座
	#    块——握把与前护圈之间的过渡件
	GUN_LIB.chamfer_box(root, rec, Vector3(0.044, 0.026, 0.050),
			Vector3(0, -0.036, 0.043), Vector3.ZERO, 0.0015, 4)
	# ⑨ AR 式手枪握把（后倾 20° 指棱高模握把=后握把）：grip() 顶锚=旋转
	#    支点，HOLD_DELTA 精算锚点（见 hd_guns.gd sr25 条目：Δ = MK4 基准
	#    (0,-0.022,-0.0018) − 本锚 (0,-0.030,0.075)，k416 同值）
	GUN_LIB.grip(root, ply, 0.092, Vector3(0, -0.030, 0.075), 20.0,
			0.036, 0.05, stl, 3)
	# ⑪ 右侧弹匣卡笋圆钮 + 快慢机杆（AR 标准控件）
	GUN_LIB.barrel(root, stl, 0.010, 0.012, Vector3(0.0285, -0.012, -0.105),
			Vector3(0, 0, 90), 0, 16)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.004, 0.012, 0.030),
			Vector3(0.0285, 0.006, 0.035), Vector3.ZERO, 0.0006, 4)
	# ⑪ 方形圆角扳机护圈（底梁 + 前后柱）+ 扳机
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.008, 0.075),
			Vector3(0, -0.060, 0.015), Vector3.ZERO, 0.0008, 5)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.030, 0.008),
			Vector3(0, -0.043, -0.020), Vector3.ZERO, 0.0008, 5)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.028, 0.008),
			Vector3(0, -0.044, 0.048), Vector3.ZERO, 0.0008, 5)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.008, 0.024, 0.008),
			Vector3(0, -0.040, 0.012), Vector3(10, 0, 0), 0.0006, 4)
	# ⑪ 背带环×2（底轨尾端下 + 托尾立板左侧，环面 ⊥ X 竖环——前环让位
	#    新增前握把，从护木下 -0.24 移到轨尾 -0.185）
	GUN_LIB.torus_ring(root, stl, 0.004, 0.011, Vector3(0, -0.026, -0.185),
			Vector3(0, 0, 90), 28, 18)
	GUN_LIB.torus_ring(root, stl, 0.004, 0.011,
			Vector3(-0.022, -0.030, 0.363), Vector3(0, 0, 90), 28, 18)
	# ⑦ 20 发 7.62×51 直-微弧弹匣（独立命名节点 mag_sr25：原点=匣顶中心，
	#    curved_mag 向下生长、4° 三段微弧弧向前——「平直略带弧度」；
	#    动画匣 show:false 照 k416 先例，见 _ar_mag_of）
	var mag := Node3D.new()
	mag.name = "mag_sr25"
	mag.position = Vector3(0, -0.048, -0.145)
	root.add_child(mag)
	GUN_LIB.curved_mag(mag, ply, Vector3(0.048, 0.155, 0.078), 4.0, 3, 3)
	# ⑦ 两面横向加强筋×3（随匣弧逐段转角 0/4/8°——筋条比匣身宽 4mm 两面
	#    同时出肋，「侧面有加强筋」；黑聚合物同色靠几何凸起读影，步进/
	#    弧向逐段复刻 curved_mag 的段心算法，an94 匣肋同法）
	var cm_step := 0.155 / 3.0
	var cm_c := Vector3(0, -cm_step * 0.5, 0)
	for i in 3:
		if i > 0:
			var ra := deg_to_rad(4.0 * (float(i) - 0.5))
			cm_c += Vector3(0.0, -cos(ra), -sin(ra)) * cm_step
		GUN_LIB.chamfer_box(mag, ply, Vector3(0.052, 0.007, 0.082),
				cm_c, Vector3(4.0 * float(i), 0, 0), 0.0008, 2)


## K437 突击步枪（烽火地带现役突击步枪考证，.300 BLK，2026-10-29 商店枪）
## 考证特征逐条落件（HDGunLib 高模重建——基线与红线见 HDGunLib.POLY_MIN
## ["k437"]；整体布局照 ref_01/ref_04/ref_07/ref_10：传统 AR 式上下机匣分体
## 中长卡宾、整机哑光石墨黑，枪身 z -0.615(裸冠口) 到 +0.369(托底垫) 全长
## ≈0.98 模型尺——比 K416（1.05）修长一档：中长管 + 骨架托收短）：
## ①整体布局：AR 式上/下机匣分体、非无托（平顶上机匣顶面即②全长轨座），
##   黑色阳极氧化铝机匣 + 黑聚合物护木/握把/弹匣（polymer 主体 + 近黑金属
##   细节 + 亮钢小件提层次，全枪哑光石墨黑 ref_01/04/07/10）
## ②全长皮卡汀尼顶轨：单根轨基从机匣尾直通护木前端 + 连续楔齿×8 + 轨基
##   减重镂空暗槽×3（ref_10「轨条带减重镂空」）；机匣尾部上方 AR 式顶部
##   拉机柄凸台（T 杆 + 双翼——样式为看图推断，未见侧拉柄）
## ③细长自由浮置护木（全枪最强识别件）：细长倒角盒主体 + 两侧各一排大型
##   斜向平行四边形散热开槽×4（Rx(35°) 斜置暗板读「斜槽」，ref_04/07/08/
##   10）+ 底部短导轨段（横齿×3，下挂前握把安装位）+ 顶轨衔接桥（轨基
##   骑护木顶）+ 前端收口环
## ④出厂翻折式机械瞄具（前后各一，展开态建模，ref_04/07/10）：护木前端
##   轨上翻折准星（基座 + 圆柱准星 + 双护耳）+ 机匣尾轨上翻折觇孔照门
##   （基座 + 后仰觇孔板 + 双耳）——真实机瞄为建模件（_finish_gun iron
##   分支跳过兜底机瞄片，同 k416/sr25 先例；改装镜走通用 else 挂载，
##   严禁 sr25 镜体丢失式 pass 分支回归）
## ⑤三角镂空骨架式折叠托（AAC 蜜獾/Q 系轮廓，ref_04/07 默认托）：铰链块
##   + 铰链销 + 折叠解锁钮 + 缓冲短管 + 托体上杆（微下斜）+ 贴腮板 + 下
##   斜撑（与上杆围出三角镂空）+ 托底板 + 橡胶抵肩垫 + 托底前钩；改装可
##   换骨架狙击枪托（社区满改标配——SKEL_STOCK 生态自动可装，不入厂）
## ⑥弹匣：.300 BLK 弧形聚合物匣（烟灰半透明按材质纪律读烟黑聚合物），
##   mag_k437 独立命名节点 + curved_mag 四段 8° 弧（弧度大于 STANAG 5°
##   微弧、小于 AK 13°——大弧烟灰匣 ref_02/05/07）+ 两面横肋×3 + 匣侧
##   DAF 白标（kmark）——30 发默认匣（45 发扩容匣为改装件不入册）
## ⑦机匣印字与红点缀：弹匣井上方 DAF 白标 + 机匣右侧白色枪号刻印（ref_01
##   /03「302-0436601」样式）+ 快慢机红点缀（bakelite 暖橙读红，sr25 侧瞄
##   红点同法）
## ⑧手枪握把：后倾 20° 带指槽人体工学聚合物握把（grip 高模件，指棱×3）+
##   一体式扳机护圈（底梁 + 前后柱与下机匣连成一体，ref_01/04）+ AR 标准
##   控件（弹匣卡笋/空仓挂机/下导轨衔接段）
## ⑨枪口：枪管几乎全被护木包住（裸露段仅 0.115）+ 出厂裸冠无消焰器
##   （口环读冠，ref_04；改装可装鸟笼消焰器/特工一体消音枪管——枪口配件
##   走改装生态，本件为出厂态）
static func _ar_k437(mats: Dictionary, root: Node3D) -> void:
	var ply: StandardMaterial3D = mats["polymer"]   # ① 黑聚合物主体（机匣/护木/托/握把/弹匣）
	var met: StandardMaterial3D = mats["dark"]      # ① 近黑金属细节（轨/枪管/斜槽/控件）
	var stl: StandardMaterial3D = mats["steel"]     # ① 亮钢小件（准星/销/扳机/背带环/冠环）
	var rub: StandardMaterial3D = mats["m14dark"]   # ⑤ 橡胶抵肩垫（sr25 托垫同件）
	var mrk: StandardMaterial3D = mats["kmark"]     # ⑦ 白色刻印（DAF 标/枪号）
	var bkl: StandardMaterial3D = mats["bakelite"]  # ⑦ 快慢机红点缀（暖橙读红）
	# ① AR 式上下机匣分体：平顶上机匣（s24 高分段：顶轨线高光顺滑直角棱
	#    消除，顶面即②全长轨座）+ 下机匣（弹匣井/握把座一体）——非无托
	GUN_LIB.chamfer_box(root, ply, Vector3(0.055, 0.062, 0.26),
			Vector3(0, 0.034, -0.02), Vector3.ZERO, 0.003, 24)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.05, 0.052, 0.20),
			Vector3(0, -0.018, 0.01), Vector3.ZERO, 0.0025, 16)
	# ⑥ 弹匣井（下机匣前下，井底 y -0.0945 对 mag_k437 匣顶 -0.058 嵌入
	#    防接缝，k416 同井位）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.054, 0.085, 0.09),
			Vector3(0, -0.052, -0.155), Vector3.ZERO, 0.002, 12)
	# ② 全长皮卡汀尼顶轨：单根轨基（机匣尾 z +0.16 直通护木头 z -0.47）+
	#    连续楔齿×8（机匣段/护木段齿列连续无分段感）
	GUN_LIB.chamfer_box(root, met, Vector3(0.028, 0.012, 0.63),
			Vector3(0, 0.071, -0.155), Vector3.ZERO, 0.0015, 10)
	for i in 8:
		GUN_LIB.chamfer_box(root, met, Vector3(0.031, 0.006, 0.016),
				Vector3(0, 0.08, -0.44 + 0.075 * float(i)), Vector3.ZERO,
				0.0012, 5)
	# ② 轨基减重镂空暗槽×3（ref_10 轨条镂空——聚合物暗板嵌轨基读「挖空」）
	for i in 3:
		GUN_LIB.chamfer_box(root, ply, Vector3(0.029, 0.006, 0.012),
				Vector3(0, 0.071, -0.325 + 0.15 * float(i)), Vector3.ZERO,
				0.0008, 2)
	# ② AR 式顶部拉机柄凸台（机匣尾：T 杆 + 双翼三件——看图推断样式）
	GUN_LIB.chamfer_box(root, met, Vector3(0.028, 0.007, 0.018),
			Vector3(0, 0.068, 0.105), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.006, 0.012),
			Vector3(-0.017, 0.068, 0.105), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.006, 0.012),
			Vector3(0.017, 0.068, 0.105), Vector3.ZERO, 0.0008, 3)
	# ① 机匣右侧带防尘盖抛壳窗（盖板贴合右侧面，AR 系同族件）
	GUN_LIB.chamfer_box(root, met, Vector3(0.004, 0.024, 0.068),
			Vector3(0.0285, 0.032, -0.045), Vector3.ZERO, 0.0008, 3)
	# ⑦ 弹匣井上方 DAF 白标 + 机匣右侧白色枪号刻印（ref_01/02/03 印字）
	GUN_LIB.chamfer_box(root, mrk, Vector3(0.002, 0.005, 0.028),
			Vector3(-0.0283, -0.026, -0.135), Vector3.ZERO, 0.0005, 2)
	GUN_LIB.chamfer_box(root, mrk, Vector3(0.002, 0.004, 0.030),
			Vector3(0.0283, 0.030, 0.015), Vector3.ZERO, 0.0005, 2)
	# ⑦ 快慢机红点缀（右侧控件暖橙小杆——ref_01/03 红色点缀）
	GUN_LIB.chamfer_box(root, bkl, Vector3(0.004, 0.010, 0.024),
			Vector3(0.0285, 0.006, 0.032), Vector3.ZERO, 0.0005, 2)
	# ⑧ AR 标准控件：右侧弹匣卡笋 / 左侧空仓挂机杆 / 下导轨衔接段
	GUN_LIB.chamfer_box(root, met, Vector3(0.006, 0.012, 0.018),
			Vector3(0.029, -0.022, -0.105), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, met, Vector3(0.005, 0.013, 0.036),
			Vector3(-0.0285, 0.008, -0.035), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, met, Vector3(0.03, 0.008, 0.10),
			Vector3(0, -0.048, -0.14), Vector3.ZERO, 0.0008, 6)
	# ③ 细长自由浮置护木（最强识别件）：细长倒角盒主体（0.052 宽比 k416
	#    0.056 窄——「更修长」）+ 顶轨衔接桥（轨基骑护木顶的过渡件）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.052, 0.058, 0.36),
			Vector3(0, 0.030, -0.32), Vector3.ZERO, 0.003, 24)
	GUN_LIB.chamfer_box(root, met, Vector3(0.030, 0.018, 0.36),
			Vector3(0, 0.062, -0.32), Vector3.ZERO, 0.0012, 12)
	# ③ 两侧各一排大型斜向平行四边形散热开槽×4（Rx(35°) 斜置暗板微凸侧面
	#    1mm 读「斜槽」——斜切口朝前上，ref_04/07/08/10 特征全枪最强）
	for sx in [-1.0, 1.0]:
		var fx := float(sx)
		for i in 4:
			GUN_LIB.chamfer_box(root, met, Vector3(0.005, 0.020, 0.058),
					Vector3(0.027 * fx, 0.020, -0.40 + 0.08 * float(i)),
					Vector3(35, 0, 0), 0.0008, 3)
	# ③ 底部短导轨段（下挂前握把安装位）+ 横齿×3——凸出护木底面
	GUN_LIB.chamfer_box(root, met, Vector3(0.024, 0.008, 0.12),
			Vector3(0, -0.004, -0.30), Vector3.ZERO, 0.0008, 4)
	for i in 3:
		GUN_LIB.chamfer_box(root, met, Vector3(0.026, 0.005, 0.014),
				Vector3(0, -0.011, -0.345 + 0.045 * float(i)), Vector3.ZERO,
				0.0006, 2)
	# ③ 护木前端收口环（浮置护木收口）
	GUN_LIB.chamfer_box(root, met, Vector3(0.056, 0.062, 0.014),
			Vector3(0, 0.030, -0.497), Vector3.ZERO, 0.001, 8)
	# ⑨ 枪管裸露段（护木前短露段 0.115，36 段高分段）+ 裸冠口环（出厂
	#    无消焰器的裸冠——亮钢口环读冠缘，ref_04）
	GUN_LIB.barrel(root, met, 0.115, 0.020, Vector3(0, 0.03, -0.5575),
			Vector3(90, 0, 0), 0, 36)
	GUN_LIB.torus_ring(root, stl, 0.0085, 0.0115, Vector3(0, 0.03, -0.608),
			Vector3(90, 0, 0))
	# ④ 前翻折准星（护木前端轨上，展开态）：基座 + 圆柱准星 + 双护耳
	GUN_LIB.chamfer_box(root, met, Vector3(0.02, 0.012, 0.026),
			Vector3(0, 0.086, -0.44), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.barrel(root, stl, 0.014, 0.005, Vector3(0, 0.098, -0.44),
			Vector3.ZERO, 0, 16)
	for sx in [-1.0, 1.0]:
		GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.018, 0.012),
				Vector3(0.008 * float(sx), 0.096, -0.44), Vector3.ZERO,
				0.0006, 3)
	# ④ 后翻折觇孔照门（机匣尾轨上，展开态）：基座 + 后仰觇孔板 + 双耳
	GUN_LIB.chamfer_box(root, met, Vector3(0.02, 0.012, 0.026),
			Vector3(0, 0.086, 0.085), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.005, 0.02, 0.006),
			Vector3(0, 0.098, 0.09), Vector3(-10, 0, 0), 0.0006, 3)
	for sx in [-1.0, 1.0]:
		GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.016, 0.010),
				Vector3(0.009 * float(sx), 0.095, 0.095), Vector3.ZERO,
				0.0006, 3)
	# ⑤ 三角镂空骨架式折叠托（AAC 蜜獾/Q 系轮廓，展开态）：铰链块 + 铰链
	#    销 + 折叠解锁钮 + 缓冲短管（seg32 开筒壁厚断面）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.044, 0.050, 0.045),
			Vector3(0, 0.034, 0.130), Vector3.ZERO, 0.002, 16)
	GUN_LIB.barrel(root, stl, 0.050, 0.010, Vector3(0, 0.038, 0.132),
			Vector3(0, 0, 90), 0, 16)
	GUN_LIB.chamfer_box(root, met, Vector3(0.008, 0.016, 0.020),
			Vector3(0.026, 0.030, 0.130), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.tube(root, met, 0.06, 0.036, Vector3(0, 0.020, 0.180),
			Vector3(90, 0, 0), 0.004, 0, null, 3, 32)
	# ⑤ 托体上杆（微下斜 Rx(5°)——托尾线向抵肩垫渐降）+ 贴腮板（顶杆上
	#    另起一层，随杆微倾）+ 下斜撑（Rx(28°) 从下机匣后斜插托底板下角
	#    ——与上杆围出三角镂空）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.024, 0.026, 0.17),
			Vector3(0, 0.030, 0.285), Vector3(5, 0, 0), 0.0015, 8)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.040, 0.014, 0.12),
			Vector3(0, 0.050, 0.27), Vector3(5, 0, 0), 0.001, 6)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.018, 0.018, 0.20),
			Vector3(0, -0.010, 0.26), Vector3(28, 0, 0), 0.0015, 8)
	# ⑤ 托底板 + 橡胶抵肩垫 + 托底前钩（三角托收尾三件）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.105, 0.014),
			Vector3(0, -0.008, 0.352), Vector3.ZERO, 0.0015, 12)
	GUN_LIB.chamfer_box(root, rub, Vector3(0.046, 0.100, 0.010),
			Vector3(0, -0.010, 0.364), Vector3.ZERO, 0.0012, 10)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.034, 0.020, 0.030),
			Vector3(0, -0.046, 0.336), Vector3.ZERO, 0.001, 4)
	# ⑦ 一体式扳机护圈（底梁 + 前后柱与下机匣连成一体）+ 扳机
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.008, 0.07),
			Vector3(0, -0.062, 0.015), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.030, 0.008),
			Vector3(0, -0.046, -0.016), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.028, 0.008),
			Vector3(0, -0.047, 0.046), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.008, 0.024, 0.008),
			Vector3(0, -0.041, 0.014), Vector3(10, 0, 0), 0.0006, 2)
	# ⑧ 后握把（后倾 20° 带指槽人体工学聚合物握把，指棱×3）：grip() 顶锚
	#    = 旋转支点，HOLD_DELTA 精算锚点（见 hd_guns.gd k437 条目：Δ =
	#    MK4 基准 (0,-0.022,-0.0018) − 本锚 (0,-0.030,0.075)，AR 式握把
	#    与 k416/an94/sr25 同锚）
	GUN_LIB.grip(root, ply, 0.092, Vector3(0, -0.030, 0.075), 20.0,
			0.036, 0.05, stl, 3)
	# ⑫ 背带环×2（护木底中段 + 托底板左下，环面 ⊥ X 竖环）
	GUN_LIB.torus_ring(root, stl, 0.004, 0.011, Vector3(0, -0.014, -0.20),
			Vector3(0, 0, 90), 28, 18)
	GUN_LIB.torus_ring(root, stl, 0.004, 0.011,
			Vector3(-0.022, -0.035, 0.335), Vector3(0, 0, 90), 28, 18)
	# ⑥ 30 发 .300 BLK 大弧烟灰匣（独立命名节点 mag_k437：原点=匣顶中心，
	#    curved_mag 向下生长、8° 四段弧弧向前——弧度大于 STANAG 5° 微弧、
	#    小于 AK 13°；动画匣 show:false 照 k416「匣形由枪身件表达」先例，
	#    见 _ar_mag_of）
	var mag := Node3D.new()
	mag.name = "mag_k437"
	mag.position = Vector3(0, -0.058, -0.155)
	root.add_child(mag)
	GUN_LIB.curved_mag(mag, ply, Vector3(0.05, 0.19, 0.085), 8.0, 4, 3)
	# ⑥ 两面横向肋条×3（随匣弧逐段转角 0/8/16°——肋条比匣身宽 4mm 两面
	#    同时出肋，黑聚合物同色靠几何凸起读影；步进/弧向逐段复刻
	#    curved_mag 的段心算法，asval/k416 匣肋同法）
	var cm_step := 0.19 / 4.0
	var cm_c := Vector3(0, -cm_step * 0.5, 0)
	for i in 3:
		if i > 0:
			var ra := deg_to_rad(8.0 * (float(i) - 0.5))
			cm_c += Vector3(0.0, -cos(ra), -sin(ra)) * cm_step
		GUN_LIB.chamfer_box(mag, ply, Vector3(0.054, 0.007, 0.089),
				cm_c, Vector3(8.0 * float(i), 0, 0), 0.0008, 2)
	# ⑥ 匣侧 DAF 白标（烟灰匣身白色印刷标——ref_02/05/07「DAF」）
	GUN_LIB.chamfer_box(mag, mrk, Vector3(0.002, 0.022, 0.034),
			Vector3(-0.0255, -0.052, 0.004), Vector3.ZERO, 0.0005, 2)


## QCQ171 冲锋枪（2026-10-30 商店枪·9×19mm，国产 QCQ-171 原外贸型 CS/LR-7
## 「出口转内销」列装高原部队单兵自卫）考证特征逐条落件（HDGunLib 高模重建
## ——基线 2361 与红线见 HDGunLib.POLY_MIN["qcq171"]；整体布局照用户图
## ref_00（首要）+ ref_01/03 三角洲游戏图 + ref_04 真枪照三源一致：紧凑方正
## 常规有托布局，枪身 z -0.475(消焰器口) 到 +0.320(托底板) 全长 ≈0.80 模型尺
## ——比 K437（0.98）短一档的紧凑冲锋枪，托伸 690mm 实枪按本作模型尺惯例
## ≈1.16×；册属冲锋枪（hd_guns SMG_IDS 分发到本册 AR_LIB 同链）：
## ①常规有托布局：弹匣直插握把前方的弹匣井（井 z -0.115 在握把 z +0.075
##   之前）、握把位于扳机正上方——非无托、非握把供弹（用户图 ref_00 铁证）
## ②伸缩式枪托（非侧折）：两根银灰金属伸缩杆（亮钢 barrel×2，x ±0.016）
##   各带 4 个长条形减重镂空孔（暗板负形读「长孔」）、末端黑聚合物方板托
##   底板略后倾 8°、无折叠铰链（部分网络资料描述真枪侧折托——冲突处以
##   用户图为准：只见双杆+方板，不见铰链）
## ③上机匣为金属平顶机匣 + 全长皮卡汀尼导轨：单根轨基从机匣尾 z +0.16
##   直通护木前端 z -0.37（连成一线无分段感）+ 连续楔齿×7（用户图 + ref_01/03
##   游戏图 + ref_04 真枪照三源一致）
## ④下机匣与护木为黑色聚合物、轮廓方正一体感强：护木中等偏短（0.21），
##   侧面开 M-LOK 风格散热镂空（横向长孔×3×2 暗板负形）+ 底部短接口条
## ⑤黑色聚合物直弹匣、不透明无余弹观察窗：30 发长度（匣体 0.165）、微
##   前倾 6°（mp7 先例）、两段 3° 近直微弧 + 横肋×2、无并联弹匣——
##   mag_qcq171 独立命名节点 + curved_mag（动画匣 show:false 照 k437 先例）
## ⑥独立聚合物握把：后倾 17°（考证 15-20° 取中）、表面点状防滑纹
##   （2 列×3 行点阵×2 侧，12 点暗色小方点）
## ⑦拉机柄为上置后拉式：机匣尾部上侧 T 形柄（杆+双翼三件，非随动——
##   ref_01/03 三角洲游戏图，用户图上看不清此条以网图为准）
## ⑧白板瞄具：翻转式觇孔照门（机匣尾轨上：基座+觇孔板+双耳）+ 护木前端
##   片状准星（薄片刃+双护耳）——真实机瞄为建模件（_finish_gun iron 分支
##   跳过兜底机瞄片，同 k437 先例）；顶部导轨可换红点/全息（ref_01 游戏
##   改装常态）走通用挂载
## ⑨枪口为短鸟笼式消焰器（开筒内衬亮钢膛 + 两侧纵槽口 + 前挡环），消焰器
##   后有一小段裸露枪管（36 段 + 肩环）；消音器为选配件不入厂（用户图枪口）
## ⑩配色全黑单色：聚合物黑主体 + 近黑金属上机匣/轨/枪管；仅快慢机标记点
##   为红色（bakelite 暖橙读红，k437 先例）、伸缩托杆为银灰金属色（steel）
## ⑪机匣左侧白色刻印编号（『DSU-**-018000』样式，用户图独有）：kmark 白
##   长条刻印贴上机匣左侧
## ⑫快慢机位于握把上方左侧、带红色标记点，支持单发/全自动（用户图 +
##   三角洲面板）：左侧选择杆 + 红点
## ⑬整体紧凑短小、线条方正平直，枪管轴线（y 0.030）与托底板同高形成直托
##   抵肩线（双杆 y 0.022、托底板中心 y 0.020 跨轴线——无下坠无上翘）
static func _ar_qcq171(mats: Dictionary, root: Node3D) -> void:
	var ply: StandardMaterial3D = mats["polymer"]   # ⑩ 黑聚合物（下机匣/护木/托底板/握把/弹匣）
	var met: StandardMaterial3D = mats["dark"]      # ⑩ 近黑金属（上机匣平顶/轨/枪管/消焰器/控件）
	var stl: StandardMaterial3D = mats["steel"]     # ⑩ 银灰金属（伸缩托双杆——全枪唯一银色件）
	var mrk: StandardMaterial3D = mats["kmark"]     # ⑪ 白色刻印（DSU-**-018000 编号）
	var bkl: StandardMaterial3D = mats["bakelite"]  # ⑫ 快慢机红标记点（暖橙读红）
	# ③① 上机匣（金属平顶，s24 高分段：顶面即③全长轨座，与下机匣分质读
	#    「金属上/聚合物下」）+ 下机匣（弹匣井/握把座一体，方正轮廓）
	GUN_LIB.chamfer_box(root, met, Vector3(0.050, 0.055, 0.30),
			Vector3(0, 0.033, 0.01), Vector3.ZERO, 0.003, 24)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.052, 0.050, 0.26),
			Vector3(0, -0.016, 0.0), Vector3.ZERO, 0.0025, 20)
	# ① 弹匣井（下机匣前下、握把前方——常规有托布局的合同件；井底 y -0.088
	#    对 mag_qcq171 匣顶 -0.055 嵌入 33mm 防接缝，k416 同口径）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.050, 0.080, 0.082),
			Vector3(0, -0.048, -0.115), Vector3.ZERO, 0.002, 8)
	# ② 机匣尾封板（伸缩托接口座——无折叠铰链，双杆直接从板后探出）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.046, 0.062, 0.022),
			Vector3(0, 0.022, 0.166), Vector3.ZERO, 0.002, 8)
	# ③ 全长皮卡汀尼顶轨：单根轨基（机匣尾 z +0.155 直通护木前端 z -0.365
	#    ——「导轨向前延伸与护木顶部连成一线」）+ 连续楔齿×7
	GUN_LIB.chamfer_box(root, met, Vector3(0.028, 0.012, 0.52),
			Vector3(0, 0.0665, -0.105), Vector3.ZERO, 0.0015, 10)
	for i in 7:
		GUN_LIB.chamfer_box(root, met, Vector3(0.031, 0.006, 0.016),
				Vector3(0, 0.0756, -0.345 + 0.065 * float(i)), Vector3.ZERO,
				0.0012, 5)
	# ⑦ 上置后拉式拉机柄（机匣尾部上侧 T 形柄：杆 + 双翼三件，非随动）
	GUN_LIB.chamfer_box(root, met, Vector3(0.028, 0.007, 0.018),
			Vector3(0, 0.0595, 0.125), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.006, 0.012),
			Vector3(-0.017, 0.0595, 0.125), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.006, 0.012),
			Vector3(0.017, 0.0595, 0.125), Vector3.ZERO, 0.0008, 3)
	# ⑩ 机匣右侧抛壳窗（暗腔盖板贴合右侧面，k437 同族件）
	GUN_LIB.chamfer_box(root, met, Vector3(0.004, 0.022, 0.060),
			Vector3(0.0265, 0.030, -0.035), Vector3.ZERO, 0.0008, 3)
	# ⑪ 机匣左侧白色刻印编号（『DSU-**-018000』样式长条白刻印，用户图独有）
	GUN_LIB.chamfer_box(root, mrk, Vector3(0.002, 0.006, 0.036),
			Vector3(-0.0265, 0.044, -0.055), Vector3.ZERO, 0.0005, 2)
	# ⑫ 左侧快慢机（握把上方）+ 红色标记点
	GUN_LIB.chamfer_box(root, met, Vector3(0.005, 0.012, 0.026),
			Vector3(-0.0275, 0.002, 0.038), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, bkl, Vector3(0.004, 0.006, 0.004),
			Vector3(-0.0285, 0.009, 0.030), Vector3.ZERO, 0.0005, 2)
	# AR 标准控件：右侧弹匣卡笋 / 左侧空仓挂机杆
	GUN_LIB.chamfer_box(root, met, Vector3(0.006, 0.012, 0.018),
			Vector3(0.027, -0.022, -0.075), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, met, Vector3(0.005, 0.013, 0.034),
			Vector3(-0.0275, 0.006, -0.030), Vector3.ZERO, 0.0006, 2)
	# ④ 聚合物护木（中等偏短 0.21、方正轮廓）+ 轨基衔接桥（轨基骑护木顶，
	#    轨线与护木顶连成一体不悬空）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.052, 0.056, 0.21),
			Vector3(0, 0.030, -0.245), Vector3.ZERO, 0.003, 24)
	GUN_LIB.chamfer_box(root, met, Vector3(0.030, 0.006, 0.21),
			Vector3(0, 0.0585, -0.245), Vector3.ZERO, 0.001, 8)
	# ④ 护木侧面 M-LOK 风格散热镂空（横向长孔×3×2，暗板负形微凸侧面读「槽」）
	for sx in [-1.0, 1.0]:
		var fx := float(sx)
		for i in 3:
			GUN_LIB.chamfer_box(root, met, Vector3(0.004, 0.013, 0.046),
					Vector3(0.027 * fx, 0.028, -0.283 + 0.055 * float(i)),
					Vector3.ZERO, 0.0008, 3)
	# ④ 护木底部短接口条（下挂件安装位的光条，不刻齿）
	GUN_LIB.chamfer_box(root, met, Vector3(0.024, 0.006, 0.16),
			Vector3(0, 0.000, -0.26), Vector3.ZERO, 0.0008, 4)
	# ⑧ 护木前端片状准星（轨顶基座 + 薄片刃 + 双护耳——「片状准星」的薄刃
	#    读法，区别于圆柱准星）
	GUN_LIB.chamfer_box(root, met, Vector3(0.020, 0.012, 0.026),
			Vector3(0, 0.079, -0.335), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.004, 0.022, 0.006),
			Vector3(0, 0.096, -0.338), Vector3.ZERO, 0.0006, 2)
	for sx in [-1.0, 1.0]:
		GUN_LIB.chamfer_box(root, met, Vector3(0.005, 0.020, 0.010),
				Vector3(0.008 * float(sx), 0.094, -0.335), Vector3.ZERO,
				0.0006, 3)
	# ⑧ 机匣尾轨上翻转觇孔照门（基座 + 后仰觇孔板 + 双耳，展开态建模）
	GUN_LIB.chamfer_box(root, met, Vector3(0.020, 0.010, 0.026),
			Vector3(0, 0.077, 0.10), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.005, 0.020, 0.006),
			Vector3(0, 0.092, 0.105), Vector3(-10, 0, 0), 0.0006, 3)
	for sx in [-1.0, 1.0]:
		GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.016, 0.010),
				Vector3(0.009 * float(sx), 0.089, 0.105), Vector3.ZERO,
				0.0006, 3)
	# ⑨ 裸露枪管段（消焰器后一小段，36 段高分段）+ 枪口肩环
	GUN_LIB.barrel(root, met, 0.07, 0.022, Vector3(0, 0.030, -0.375),
			Vector3(90, 0, 0), 0, 36)
	GUN_LIB.torus_ring(root, met, 0.0095, 0.0135, Vector3(0, 0.030, -0.412),
			Vector3(90, 0, 0))
	# ⑨ 短鸟笼式消焰器：开筒内衬亮钢膛 + 两侧纵槽口 + 前挡环（k416 同族短冠）
	GUN_LIB.tube(root, met, 0.055, 0.026, Vector3(0, 0.030, -0.438),
			Vector3(90, 0, 0), 0.003, 0, stl, 3, 32)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.004, 0.030),
			Vector3(-0.011, 0.030, -0.438), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.004, 0.030),
			Vector3(0.011, 0.030, -0.438), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.torus_ring(root, stl, 0.011, 0.014, Vector3(0, 0.030, -0.460),
			Vector3(90, 0, 0))
	# ② 伸缩式枪托（非侧折）：两根银灰金属伸缩杆（亮钢 barrel×2，x ±0.016
	#    沿 z 平直后伸 z 0.1675..0.3125 尾端 8.5mm 埋进托底板防接缝——⑬直托
	#    抵肩线：杆轴 y 0.022 与枪管轴 0.030 近同高）
	GUN_LIB.barrel(root, stl, 0.145, 0.016, Vector3(-0.016, 0.022, 0.24),
			Vector3(90, 0, 0), 0, 24)
	GUN_LIB.barrel(root, stl, 0.145, 0.016, Vector3(0.016, 0.022, 0.24),
			Vector3(90, 0, 0), 0, 24)
	# ② 每杆 4 个长条形减重镂空孔（外侧暗板负形读「长孔」，杆面开槽的
	#    高模语言——k416 托侧减重孔同法）
	for sx in [-1.0, 1.0]:
		var rx := float(sx)
		for i in 4:
			GUN_LIB.chamfer_box(root, met, Vector3(0.002, 0.0045, 0.020),
					Vector3(0.0245 * rx, 0.022, 0.196 + 0.026 * float(i)),
					Vector3.ZERO, 0.0006, 2)
	# ② 托杆伸缩锁扣钮（右侧、尾封板后）
	GUN_LIB.chamfer_box(root, met, Vector3(0.010, 0.012, 0.024),
			Vector3(0.022, 0.010, 0.185), Vector3.ZERO, 0.0008, 3)
	# ② 黑色聚合物方板托底板（略后倾 8°；⑬中心 y 0.020 跨枪管轴线——直托
	#    抵肩线无下坠）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.048, 0.088, 0.016),
			Vector3(0, 0.020, 0.312), Vector3(8, 0, 0), 0.002, 12)
	# 一体式扳机护圈（底梁 + 前后柱与下机匣连成一体）+ 扳机
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.007, 0.075),
			Vector3(0, -0.062, 0.015), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.030, 0.008),
			Vector3(0, -0.047, -0.020), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.028, 0.008),
			Vector3(0, -0.047, 0.048), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.008, 0.024, 0.008),
			Vector3(0, -0.041, 0.012), Vector3(10, 0, 0), 0.0006, 2)
	# ⑥ 独立聚合物握把（后倾 17°——考证 15-20° 取中；grip() 顶锚=旋转支点，
	#    HOLD_DELTA 精算锚点（见 hd_guns.gd qcq171 条目：Δ = MK4 基准
	#    (0,-0.022,-0.0018) − 本锚 (0,-0.030,0.075)，AR 式握把与 k416/k437
	#    同锚））
	var grp: Node3D = GUN_LIB.grip(root, ply, 0.088, Vector3(0, -0.030, 0.075),
			17.0, 0.036, 0.050, stl, 3)
	# ⑥ 握把表面点状防滑纹（2 列×3 行点阵×2 侧 = 12 点暗色小方点——「点状
	#    防滑纹」的点阵读法，区别于 k416 条状指棱）
	for sx in [-1.0, 1.0]:
		var gx := float(sx)
		for i in 3:
			for j in 2:
				GUN_LIB.chamfer_box(grp, met, Vector3(0.0025, 0.0025, 0.0025),
						Vector3(0.0185 * gx, -0.026 - 0.012 * float(i),
								-0.010 + 0.012 * float(j)), Vector3.ZERO,
						0.0004, 2)
	# ⑬ 背带环×2（护木下 + 托底板左下，环面 ⊥ X 竖环）
	GUN_LIB.torus_ring(root, stl, 0.004, 0.011, Vector3(0, -0.010, -0.31),
			Vector3(0, 0, 90), 28, 18)
	GUN_LIB.torus_ring(root, stl, 0.004, 0.011,
			Vector3(-0.026, -0.006, 0.300), Vector3(0, 0, 90), 28, 18)
	# ⑤ 黑色聚合物直弹匣（不透明无余弹观察窗、30 发长度、微前倾 6°：独立
	#    命名节点 mag_qcq171 + curved_mag 两段 3° 近直微弧弧向前——「直匣
	#    微前倾 5-10°」；动画匣 show:false 照 k437「匣形由枪身件表达」先例，
	#    见 hd_guns._smg_mag_of）
	var mag := Node3D.new()
	mag.name = "mag_qcq171"
	mag.position = Vector3(0, -0.055, -0.115)
	mag.rotation_degrees = Vector3(6, 0, 0)
	root.add_child(mag)
	GUN_LIB.curved_mag(mag, ply, Vector3(0.046, 0.165, 0.075), 3.0, 2, 3)
	# ⑤ 匣体横肋×2（随匣弧逐段转角 0/3°——肋条比匣身宽 4mm 两面同时出肋，
	#    黑聚合物同色靠几何凸起读影；步进/弧向逐段复刻 curved_mag 的段心
	#    算法，k416/k437 匣肋同法）
	var cm_step := 0.165 / 2.0
	var cm_c := Vector3(0, -cm_step * 0.5, 0)
	for i in 2:
		if i > 0:
			var ra := deg_to_rad(3.0 * (float(i) - 0.5))
			cm_c += Vector3(0.0, -cos(ra), -sin(ra)) * cm_step
		GUN_LIB.chamfer_box(mag, ply, Vector3(0.050, 0.007, 0.079),
				cm_c, Vector3(3.0 * float(i), 0, 0), 0.0008, 2)


## 腾龙突击步枪（2026-10-31 商店枪·5.8×42mm，国产 QBZ-191「191式」自动
## 步枪——游戏原名 191式后更名腾龙，维基 QBZ-191 词条 + gamersky/TapTap
## 多源一致）考证特征逐条落（HDGunLib 高模重建——基线 2217 与红线见
## HDGunLib.POLY_MIN["tenglong"]；整体布局照 ref_01 枪模整枪侧视 + ref_02/03
## 真枪展会照：常规有托细长低矮布局，枪身 z -0.645(消焰器口环) 到
## +0.376(后跟垫) 全长 ≈1.02 模型尺（实枪 720mm 级 + 368mm 枪管）——
## 枪管轴线笔直无隆起、无提把（与 95 式无托+提把的第一眼区分特征⑬）：
## ①常规有托布局：弹匣井位于握把正前方（井 z -0.145 在握把 z +0.075 之前）
##   ——彻底区别于 95 式无托；上/下铝合金机匣以双销连接（两根横向销轴
##   两侧露销头，维基「upper and lower receivers joined by two assembly
##   pins」——区别于 AR 系的张力销/浮置销语言）
## ②平顶机匣 + 全长皮卡汀尼导轨：单根银灰轨基自枪尾 z +0.155 直通护木顶
##   z -0.465、通体平齐连续无分段感 + 连续楔齿×9，无提把（ref_01/02/03；
##   维基「full-length Picatinny rail on the top」）
## ③游戏渲染双色调：银灰机匣（tlsteel 腾龙专用亮银灰铝合金上下机匣/弹匣
##   井/全长轨——R1 验收修复：原引 m14steel 磷化深灰在 vm 光照下读作深灰/
##   黑，双色调第一眼不可辨）+ 黑色护木/枪托/握把（polymer 哑光黑）——
##   QCQ171 同款国产枪渲染风格；真枪实物全黑（ref_02/03），色取 ref_01 枪
##   模银灰机匣 + ref_05 游戏渲染
## ④护木为聚合物多边形截面（大倒角 5mm 读八边形轮廓），真枪开长条形散热
##   孔（两侧 ×3 暗板负形长槽）、3/6/9 点位预留螺孔可加装短皮轨段（侧 2×2
##   + 底 2 暗色小方点读螺孔位，维基「provisions at 3, 6 and 9 o'clock
##   positions」）+ 底部短接口条
## ⑤枪托为 4 档可调聚合物伸缩托（带托腮板与后跟垫）：机匣尾银灰接环 +
##   托体前段 + 托主体 + 托腮板（顶面另起一层读「可调腮板」）+ 托底后跟垫
##   （橡胶）+ 伸缩锁扣钮 + 托侧档位点×3（4 档调节读法；游戏专属「共振
##   枪托」改件为三角洲改装生态不入厂）
## ⑥拉机柄右置且为随动式（射击随机框前后运动——本作静置建模取后位）：
##   机匣右上方长杆 + 柄头两件，位于抛壳窗上方（ref_01/03；维基
##   「reciprocating charging handle located on the right side」）
## ⑦弹匣为 30 发聚合物弧形匣、带透明余弹观察窗（PMAG 风格）+ 黄色底板：
##   mag_tenglong 独立命名节点 + curved_mag 三段 6° 微弧弧向前 + 横肋×2 +
##   两侧浅色观察窗条（kmark 浅灰读「透窗」）+ 沙黄底板（fde 读「黄色
##   底板」，ref_01 弹匣特写）；45 扩容匣/60 弹鼓为改装件不入册
## ⑧枪口为短鸟笼形消焰器（真枪标配）：开筒内衬亮钢膛 + 两侧纵槽口 +
##   前挡环（k416/qcq171 同族短冠，ref_02/03 真枪枪口）；消焰器后短露
##   枪管段 + 肩环；消音器/制退器为改装位生态不入厂
## ⑨顶部为翻折式机械瞄具（平时放倒让位光学镜）：护木前端轨上放倒准星
##   （基座 + 贴轨放平的薄片刃）+ 机匣尾轨上放倒照门（基座 + 贴轨放平的
##   觇孔板）——真实机瞄为建模件（_finish_gun iron 分支跳过兜底机瞄片，
##   同 k437/qcq171 先例）；列装标配 QMK-152 3× 棱镜镜为实枪口径，本作
##   非狙击枪绝不自带倍率（工程纪律），改装镜走通用挂载
## ⑩双侧可达快慢机（保险→全自动→半自动顺序，左右各一杆）+ 弹匣释放杆为
##   加长前置式、位于扳机护圈前方（左右各一片，维基「ambidextrous fire
##   selector、elongated magazine release lever」）
## ⑪机匣左侧白色序列号铭文（真枪 ref_02 直读「000235-21-296」样式）：kmark
##   白长条刻印贴上机匣左侧——国产制式枪识别件
## ⑫游戏专属识别配件「新式蛟龙战术长枪管」「高速导气/稳固导气」（装高速
##   导气射速 706→759rpm）为三角洲腾龙改装生态标志件——本作白板入册，
##   数值按 S7 面板 706rpm（desc 与 cd 换算 ±1% 机读）
## ⑬整枪轮廓细长低矮、枪管轴线笔直无隆起：上机匣高仅 0.060（k437 0.062
##   再收一档）、护木/机匣/枪管同轴线 y 0.030 贯穿、无提把无隆起件
static func _ar_tenglong(mats: Dictionary, root: Node3D) -> void:
	var rec: StandardMaterial3D = mats["tlsteel"]   # ③ 银灰铝合金机匣（上/下机匣/井/全长轨——腾龙专用亮银灰，R1 验收「明显银灰」修复）
	var ply: StandardMaterial3D = mats["polymer"]   # ③ 黑聚合物（护木/枪托/握把/弹匣）
	var met: StandardMaterial3D = mats["dark"]      # ③ 近黑金属（枪管/消焰器/控件/负形槽板）
	var stl: StandardMaterial3D = mats["steel"]     # ③ 亮钢小件（双销/扳机/背带环/准星片）
	var rub: StandardMaterial3D = mats["m14dark"]   # ⑤ 橡胶后跟垫（sr25/k437 托垫同件）
	var mrk: StandardMaterial3D = mats["kmark"]     # ⑪ 白色刻印（序列号）+ ⑦ 观察窗条
	var fde: StandardMaterial3D = mats["fde"]       # ⑦ 沙黄底板（PMAG 风格「黄色底板」）
	# ①⑬ 上机匣（银灰平顶，s24 高分段：顶面即②全长轨座，高仅 0.060——
	#    「细长低矮」）+ 下机匣（弹匣井座/握把座，银灰同质——上下铝合金
	#    机匣双销连接）
	GUN_LIB.chamfer_box(root, rec, Vector3(0.052, 0.060, 0.29),
			Vector3(0, 0.034, 0.015), Vector3.ZERO, 0.003, 24)
	GUN_LIB.chamfer_box(root, rec, Vector3(0.050, 0.052, 0.23),
			Vector3(0, -0.016, 0.02), Vector3.ZERO, 0.0025, 16)
	# ① 双销连接：上下机匣两根横向销轴（z -0.05 / +0.075，两侧露亮钢销头）
	GUN_LIB.barrel(root, stl, 0.058, 0.012, Vector3(0, 0.010, -0.05),
			Vector3(0, 0, 90), 0, 12)
	GUN_LIB.barrel(root, stl, 0.058, 0.012, Vector3(0, 0.010, 0.075),
			Vector3(0, 0, 90), 0, 12)
	# ① 弹匣井（下机匣前下、握把正前方——常规有托布局合同件；井底
	#    y -0.0945 对 mag_tenglong 匣顶 -0.058 嵌入 36.5mm 防接缝，k437 口径）
	GUN_LIB.chamfer_box(root, rec, Vector3(0.052, 0.085, 0.084),
			Vector3(0, -0.052, -0.145), Vector3.ZERO, 0.002, 8)
	# ② 全长皮卡汀尼顶轨（银灰——机匣顶直通护木顶通体平齐连续）：单根轨基
	#    （枪尾 z +0.155 直通护木前端 z -0.465）+ 连续楔齿×9（机匣段/护木段
	#    齿列连续无分段感，无提把）
	GUN_LIB.chamfer_box(root, rec, Vector3(0.028, 0.012, 0.62),
			Vector3(0, 0.071, -0.155), Vector3.ZERO, 0.0015, 10)
	for i in 9:
		GUN_LIB.chamfer_box(root, rec, Vector3(0.031, 0.006, 0.016),
				Vector3(0, 0.080, -0.44 + 0.075 * float(i)), Vector3.ZERO,
				0.0012, 5)
	# ⑥ 右置随动式拉机柄（机匣右上方：长杆贴右侧上段 + 后柄头两件——静置
	#    后位，随动语言由「凸出右侧的长杆」读出）
	GUN_LIB.chamfer_box(root, met, Vector3(0.010, 0.008, 0.11),
			Vector3(0.029, 0.052, -0.01), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.014, 0.012, 0.016),
			Vector3(0.031, 0.052, 0.048), Vector3.ZERO, 0.0006, 3)
	# 机匣右侧抛壳窗（拉机柄下方暗腔盖板）
	GUN_LIB.chamfer_box(root, met, Vector3(0.004, 0.022, 0.062),
			Vector3(0.0275, 0.030, -0.04), Vector3.ZERO, 0.0008, 3)
	# ⑪ 机匣左侧白色序列号铭文（「000235-21-296」样式长条白刻印）
	GUN_LIB.chamfer_box(root, mrk, Vector3(0.002, 0.005, 0.034),
			Vector3(-0.0275, 0.030, 0.02), Vector3.ZERO, 0.0005, 2)
	# ⑩ 双侧可达快慢机（保险→全自动→半自动，左右各一杆）
	for sx in [-1.0, 1.0]:
		GUN_LIB.chamfer_box(root, met, Vector3(0.005, 0.012, 0.030),
				Vector3(0.0285 * sx, 0.000, 0.045), Vector3.ZERO, 0.0006, 2)
	# ⑩ 加长前置式弹匣释放杆（扳机护圈前方、左右各一片——「加长」读法：
	#    竖长薄片凸出两侧）
	for sx in [-1.0, 1.0]:
		GUN_LIB.chamfer_box(root, met, Vector3(0.005, 0.020, 0.010),
				Vector3(0.0285 * sx, -0.038, -0.075), Vector3.ZERO, 0.0006, 3)
	# 下导轨衔接段（释放杆与护木间的底条，k437 同件）
	GUN_LIB.chamfer_box(root, met, Vector3(0.030, 0.008, 0.09),
			Vector3(0, -0.048, -0.10), Vector3.ZERO, 0.0008, 6)
	# ④ 聚合物多边形截面护木（大倒角 5mm 读八边形轮廓，s24 高分段）+
	#    轨基衔接桥（银灰，轨基骑护木顶与机匣轨连成一体不悬空）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.054, 0.058, 0.34),
			Vector3(0, 0.028, -0.30), Vector3.ZERO, 0.005, 24)
	GUN_LIB.chamfer_box(root, rec, Vector3(0.030, 0.018, 0.34),
			Vector3(0, 0.062, -0.30), Vector3.ZERO, 0.0012, 12)
	# ④ 真枪开长条形散热孔（两侧 ×3 暗板负形长槽读「长条孔」）
	for sx in [-1.0, 1.0]:
		var fx := float(sx)
		for i in 3:
			GUN_LIB.chamfer_box(root, met, Vector3(0.004, 0.014, 0.050),
					Vector3(0.0295 * fx, 0.026, -0.385 + 0.055 * float(i)),
					Vector3.ZERO, 0.0008, 3)
	# ④ 3/6/9 点位预留螺孔（侧 2×2 + 底 2 暗色小方点读螺孔位——可加装
	#    短皮轨段的接口预留）
	for sx in [-1.0, 1.0]:
		var hx := float(sx)
		for i in 2:
			GUN_LIB.chamfer_box(root, met, Vector3(0.003, 0.004, 0.004),
					Vector3(0.0285 * hx, 0.008, -0.36 + 0.12 * float(i)),
					Vector3.ZERO, 0.0004, 2)
	for i in 2:
		GUN_LIB.chamfer_box(root, met, Vector3(0.004, 0.003, 0.004),
				Vector3(0, -0.0025, -0.35 + 0.10 * float(i)), Vector3.ZERO,
				0.0004, 2)
	# ④ 底部短接口条（6 点位加装位光条，不刻齿）
	GUN_LIB.chamfer_box(root, met, Vector3(0.024, 0.006, 0.18),
			Vector3(0, 0.000, -0.28), Vector3.ZERO, 0.0008, 4)
	# ⑧ 枪管裸露段（护木前短露段 0.10，36 段高分段）+ 枪口肩环
	GUN_LIB.barrel(root, met, 0.10, 0.020, Vector3(0, 0.030, -0.51),
			Vector3(90, 0, 0), 0, 36)
	GUN_LIB.torus_ring(root, met, 0.0095, 0.0135, Vector3(0, 0.030, -0.565),
			Vector3(90, 0, 0))
	# ⑧ 短鸟笼形消焰器：开筒内衬亮钢膛 + 两侧纵槽口 + 前挡环（k416/qcq171
	#    同族短冠）
	GUN_LIB.tube(root, met, 0.055, 0.027, Vector3(0, 0.030, -0.5925),
			Vector3(90, 0, 0), 0.003, 0, stl, 3, 32)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.004, 0.030),
			Vector3(-0.0115, 0.030, -0.5925), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.004, 0.030),
			Vector3(0.0115, 0.030, -0.5925), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.torus_ring(root, stl, 0.0105, 0.0135, Vector3(0, 0.030, -0.6175),
			Vector3(90, 0, 0))
	# ⑨ 前翻折准星（护木前端轨上，放倒态）：基座 + 贴轨放平的薄片刃
	#    （「平时放倒让位光学镜」——放倒读法区别于 k437 的展开态）
	GUN_LIB.chamfer_box(root, met, Vector3(0.020, 0.010, 0.026),
			Vector3(0, 0.087, -0.435), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.004, 0.006, 0.030),
			Vector3(0, 0.092, -0.428), Vector3.ZERO, 0.0006, 2)
	# ⑨ 后翻折照门（机匣尾轨上，放倒态）：基座 + 贴轨放平的觇孔板
	GUN_LIB.chamfer_box(root, met, Vector3(0.020, 0.010, 0.026),
			Vector3(0, 0.087, 0.105), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.006, 0.028),
			Vector3(0, 0.092, 0.112), Vector3.ZERO, 0.0006, 2)
	# ⑤ 4 档可调聚合物伸缩托（非侧折、非双杆——整体聚合物托体）：机匣尾
	#    银灰接环 + 托体前段（银灰导轨槽读「伸缩接口」）+ 托主体 + 托腮板
	#    （顶面另起一层读「带托腮板」）+ 托底后跟垫（橡胶）+ 伸缩锁扣钮 +
	#    托侧档位点×3（4 档调节读法）
	GUN_LIB.chamfer_box(root, rec, Vector3(0.046, 0.052, 0.030),
			Vector3(0, 0.024, 0.175), Vector3.ZERO, 0.002, 6)
	GUN_LIB.chamfer_box(root, rec, Vector3(0.044, 0.056, 0.12),
			Vector3(0, 0.022, 0.235), Vector3.ZERO, 0.002, 8)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.046, 0.084, 0.15),
			Vector3(0, 0.006, 0.315), Vector3.ZERO, 0.003, 16)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.040, 0.016, 0.17),
			Vector3(0, 0.056, 0.30), Vector3.ZERO, 0.0018, 8)
	GUN_LIB.chamfer_box(root, rub, Vector3(0.050, 0.096, 0.016),
			Vector3(0, 0.004, 0.372), Vector3.ZERO, 0.002, 10)
	GUN_LIB.chamfer_box(root, met, Vector3(0.020, 0.010, 0.030),
			Vector3(0.024, -0.010, 0.21), Vector3.ZERO, 0.0008, 3)
	for i in 3:
		GUN_LIB.chamfer_box(root, met, Vector3(0.002, 0.004, 0.004),
				Vector3(0.0245, -0.002 + 0.008 * float(i), 0.205),
				Vector3.ZERO, 0.0004, 2)
	# ⑩⑦ 一体式扳机护圈（底梁 + 前后柱与下机匣连成一体）+ 扳机
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.007, 0.075),
			Vector3(0, -0.062, 0.015), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.030, 0.008),
			Vector3(0, -0.047, -0.020), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.028, 0.008),
			Vector3(0, -0.047, 0.048), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.008, 0.024, 0.008),
			Vector3(0, -0.041, 0.012), Vector3(10, 0, 0), 0.0006, 2)
	# ⑦ 后握把（后倾 19° 带指槽人体工学聚合物握把，指棱×3）：grip() 顶锚
	#    = 旋转支点，HOLD_DELTA 精算锚点（见 hd_guns.gd tenglong 条目：Δ =
	#    MK4 基准 (0,-0.022,-0.0018) − 本锚 (0,-0.030,0.075)，AR 式握把
	#    与 k416/k437/sr25/qcq171 同锚）
	GUN_LIB.grip(root, ply, 0.090, Vector3(0, -0.030, 0.075), 19.0,
			0.036, 0.05, stl, 3)
	# 背带环×2（护木底中段 + 托底左下，环面 ⊥ X 竖环）
	GUN_LIB.torus_ring(root, stl, 0.004, 0.011, Vector3(0, -0.004, -0.30),
			Vector3(0, 0, 90), 28, 18)
	GUN_LIB.torus_ring(root, stl, 0.004, 0.011,
			Vector3(-0.024, -0.028, 0.345), Vector3(0, 0, 90), 28, 18)
	# ⑦ 30 发聚合物弧形匣（PMAG 风格透明余弹观察窗 + 黄色底板）：独立命名
	#    节点 mag_tenglong + curved_mag 三段 6° 微弧弧向前；动画匣
	#    show:false 照 k437「匣形由枪身件表达」先例，见 _ar_mag_of
	var mag := Node3D.new()
	mag.name = "mag_tenglong"
	mag.position = Vector3(0, -0.058, -0.145)
	root.add_child(mag)
	GUN_LIB.curved_mag(mag, ply, Vector3(0.050, 0.175, 0.086), 6.0, 3, 3)
	# ⑦ 两面横向肋条×2（随匣弧逐段转角 0/6°——肋条比匣身宽 4mm 两面同时
	#    出肋，黑聚合物同色靠几何凸起读影；步进/弧向逐段复刻 curved_mag
	#    的段心算法，k416/k437 匣肋同法）
	var cm_step := 0.175 / 3.0
	var cm_c := Vector3(0, -cm_step * 0.5, 0)
	for i in 2:
		if i > 0:
			var ra := deg_to_rad(6.0 * (float(i) - 0.5))
			cm_c += Vector3(0.0, -cos(ra), -sin(ra)) * cm_step
		GUN_LIB.chamfer_box(mag, ply, Vector3(0.054, 0.007, 0.090),
				cm_c, Vector3(6.0 * float(i), 0, 0), 0.0008, 2)
	# ⑦ 透明余弹观察窗（PMAG 风格：末段两侧浅色竖长条，kmark 浅灰读
	#    「透窗」——黑匣身上的浅色窗带）
	var win_c := cm_c + Vector3(0.0, -cos(deg_to_rad(9.0)),
			-sin(deg_to_rad(9.0))) * (cm_step * 0.5)
	GUN_LIB.chamfer_box(mag, mrk, Vector3(0.052, 0.046, 0.020),
			win_c, Vector3(12.0, 0, 0), 0.0008, 2)
	# ⑦ 黄色底板（沙黄 fde 贴匣底的加厚底板——「PMAG 风格黄色底板」，随
	#    末段 12° 转角）
	var base_c := win_c + Vector3(0.0, -cos(deg_to_rad(12.0)),
			-sin(deg_to_rad(12.0))) * (cm_step * 0.5 + 0.008)
	GUN_LIB.chamfer_box(mag, fde, Vector3(0.054, 0.010, 0.092),
			base_c, Vector3(12.0, 0, 0), 0.001, 3)


## ASH-12 弹匣容器 mag_ash12 的枪身局部原点（_ar_ash12 建容器、hd_guns._mount_slot
## 给可拆弹鼓装配件算挂载变换，两处同源）
const ASH12_MAG_POS := Vector3(0, -0.058, 0.20)


## ASH-12 突击步枪（2026-11-01 商店枪·12.7×55mm 无托重弹突击步枪，现实
## 原型 ASh-12.7/ShAK-12——TsKIB SOO 研制、俄 FSB 特战 CQB 用枪）考证特征
## 逐条落件（HDGunLib 高模重建——基线与红线见 HDGunLib.POLY_MIN["ash12"]；
## 整体布局照三角洲官方物品图 ref_01 + 现实照片 ref_05/ref_06 三方一致：
## 无托（bullpup）布局——弹匣与枪机组件后置于手枪握把之后，全枪紧凑粗壮，
## 枪身 z -0.66(制退器口) 到 +0.44(托底垫) 全长 ≈1.10 模型尺，对现实 1020mm
## 全枪长；宽 0.060/高 0.075 的机匣比 AR 系（0.055×0.062）粗壮一档——
## 5.2-6.0kg 的「极厚重」轮廓读法）：
## ①无托布局：手枪握把在全枪中部（合同锚 z +0.075），弹匣井后置扳机护圈
##   正后方（井 z +0.20——弹匣与枪机组件在握把之后，与常规布局的弹匣井
##   前置【k437/tenglong】彻底反向；任务预设「常规布局」不成立，按三方
##   一致图考证据无托落件）
## ②粗壮一体式上机匣 + 顶部全长皮卡汀尼导轨（机匣尾 z +0.185 直通护木前
##   z -0.40）+ 后段提把式照门桥（ref_06 现实照片最强识别件：双立柱 + 顶梁
##   跨在机匣尾上方，桥内觇孔环——部分型别标配）
## ③两段式可上翻开机匣盖：前后两段盖板 + 中缝铰接凸条分界，盖顶两翼
##   长条形散热/减重压痕×8（ref_02 特征——压痕读成贴轨基两侧的纵长条）
## ④短粗多边形截面护木（大倒角 5mm 读八边形，0.22 短段）：两侧斜置散热
##   开孔×3×2 + 四面导轨（顶轨直通 + 左右轨贴片带横齿 + 底轨带横齿）+
##   下挂垂直前握把（sr25 前握把同法 chamfer_box 拼装——不占 grip() 的
##   grip_hold 持握锚名）
## ⑤大型圆筒形双室制退/消焰器（第一识别件/灵魂件）：明显粗于枪管的两大
##   腔（d0.056）中间收腰（d0.040）+ 根部锁环 + 前缘外扩喇叭环 + 端面
##   膛口开孔（内衬亮钢膛管凸出）+ 侧面圆形排气孔×16（每腔两排×两侧，
##   torus 孔缘，an94 制退器同法）——口径巨大的读法全靠件径对比（枪管
##   d0.024 vs 制退器 d0.056）
## ⑥大容量 20 发弧形（略弯）盒式弹匣：后置弹匣井竖直插入，mag_ash12 独立
##   命名节点 + curved_mag 三段 7° 微弧弧向前（12.7×55 直筒大弹「略弯」
##   ——弧度小于 AK 13°、大于 STANAG 5°）+ 两面横肋×2，动画匣 show:false
##   照 k437「匣形由枪身件表达」先例
## ⑦双握把配置：中部手枪式握把（grip 高模件 18° 后倾——合同锚
##   (0,-0.030,0.075)，HOLD_DELTA 与 k416/k437/tenglong 同锚）+ 护木下
##   垂直前握把（见④，ref_01 官方图前端小握把 + ref_05 现实图）
## ⑧拉机柄为非随动式：机匣右侧靠前位置（z -0.135，弹匣口/抛壳窗前方）
##   长杆 + 柄头两件，射击不随枪机运动（静置建模）
## ⑨机匣左侧白色铭文：主铭文「ASh-12」长条 + 第二行口径行（三角洲版印
##   「12.7×55 MM」）+ 快慢机旁俄文刻度点×2（kmark 白刻印，ref_06 左侧
##   直读样式）
## ⑩配色全枪哑光黑/深灰：近黑金属机匣（dark #1A1C20 系）+ 哑光黑聚合物
##   护木/握把/弹匣（polymer）同色系、灰蓝钢制退器（blued）+ 亮钢小件
##   （steel）+ 哑光黑橡胶托底垫（m14dark），无木质件无亮面大件
## ⑪扳机护圈一体式（底梁 + 前后柱）+ 扳机；背带环×2（护木下 + 托底左下）
static func _ar_ash12(mats: Dictionary, root: Node3D) -> void:
	var rec: StandardMaterial3D = mats["dark"]      # ⑩ 近黑金属机匣/轨/控件
	var ply: StandardMaterial3D = mats["polymer"]   # ⑩ 哑光黑聚合物（护木/握把/弹匣）
	var mz: StandardMaterial3D = mats["blued"]      # ⑩ 灰蓝钢识别件（双室制退器）
	var stl: StandardMaterial3D = mats["steel"]     # ⑩ 亮钢小件（准星/觇孔/膛口/背带环）
	var rub: StandardMaterial3D = mats["m14dark"]   # ⑩ 哑光黑橡胶（托底垫/前握把指槽）
	var mrk: StandardMaterial3D = mats["kmark"]     # ⑨ 白色刻印（ASh-12/口径行/快慢机点）
	# ① 粗壮一体式上机匣（s24 高分段：0.060 宽 × 0.075 高——比 AR 系 0.055×
	#    0.062 粗壮一档的「极厚重」根）+ 前下体（扳机组座）+ 后下体（无托
	#    弹匣井座）+ 托体（无托直通粗尾）——四段同质连成一根粗梁
	GUN_LIB.chamfer_box(root, rec, Vector3(0.060, 0.075, 0.50),
			Vector3(0, 0.028, 0.05), Vector3.ZERO, 0.0035, 24)
	GUN_LIB.chamfer_box(root, rec, Vector3(0.056, 0.055, 0.20),
			Vector3(0, -0.012, -0.02), Vector3.ZERO, 0.0025, 16)
	GUN_LIB.chamfer_box(root, rec, Vector3(0.058, 0.062, 0.17),
			Vector3(0, -0.018, 0.21), Vector3.ZERO, 0.0025, 16)
	GUN_LIB.chamfer_box(root, rec, Vector3(0.054, 0.078, 0.15),
			Vector3(0, 0.020, 0.345), Vector3.ZERO, 0.0025, 16)
	# ⑩ 哑光黑橡胶托底垫（无托粗尾收尾，略前倾 4° 贴肩）
	GUN_LIB.chamfer_box(root, rub, Vector3(0.058, 0.096, 0.020),
			Vector3(0, 0.014, 0.430), Vector3(4, 0, 0), 0.002, 10)
	# ③ 两段式可上翻开机匣盖：前段（z -0.18..-0.01）+ 后段（z -0.025..0.19，
	#    延到照门桥下）+ 中缝铰接凸条（两段分界线）——盖顶 y 0.0815 即②轨基
	#    安装面
	GUN_LIB.chamfer_box(root, rec, Vector3(0.052, 0.016, 0.17),
			Vector3(0, 0.0735, -0.095), Vector3.ZERO, 0.0015, 12)
	GUN_LIB.chamfer_box(root, rec, Vector3(0.052, 0.016, 0.215),
			Vector3(0, 0.0735, 0.0825), Vector3.ZERO, 0.0015, 12)
	GUN_LIB.chamfer_box(root, rec, Vector3(0.054, 0.020, 0.010),
			Vector3(0, 0.0735, -0.0175), Vector3.ZERO, 0.001, 6)
	# ③ 盖顶两翼长条形散热/减重压痕×8（贴轨基两侧的纵长条：前段 2 位×2 翼 +
	#    后段 2 位×2 翼——「表面有长条形压痕」的条读法）
	for i in 2:
		for sx in [-1.0, 1.0]:
			var fx := float(sx)
			GUN_LIB.chamfer_box(root, rec, Vector3(0.009, 0.0035, 0.040),
					Vector3(0.021 * fx, 0.0828, -0.145 + 0.075 * float(i)),
					Vector3.ZERO, 0.0006, 2)
			GUN_LIB.chamfer_box(root, rec, Vector3(0.009, 0.0035, 0.040),
					Vector3(0.021 * fx, 0.0828, 0.015 + 0.065 * float(i)),
					Vector3.ZERO, 0.0006, 2)
	# ② 顶部全长皮卡汀尼导轨：单根轨基（机匣尾 z +0.185 直通护木前 z -0.40，
	#    落盖顶 0.0815）+ 连续楔齿×8（机匣段/护木段齿列连续无分段感）
	GUN_LIB.chamfer_box(root, rec, Vector3(0.028, 0.012, 0.585),
			Vector3(0, 0.0875, -0.1075), Vector3.ZERO, 0.0015, 12)
	for i in 8:
		GUN_LIB.chamfer_box(root, rec, Vector3(0.031, 0.006, 0.016),
				Vector3(0, 0.0965, -0.36 + 0.075 * float(i)), Vector3.ZERO,
				0.0012, 5)
	# ② 提把式照门桥（ref_06 现实照片最强识别件）：双立柱（跨在机匣尾盖顶
	#    上、立在轨两侧让开齿列）+ 顶梁 + 桥内觇孔环（环轴沿枪管轴的立环）
	#    + 环前双护耳
	for sx in [-1.0, 1.0]:
		GUN_LIB.chamfer_box(root, rec, Vector3(0.007, 0.046, 0.085),
				Vector3(0.021 * float(sx), 0.1045, 0.225), Vector3.ZERO,
				0.0012, 6)
	GUN_LIB.chamfer_box(root, rec, Vector3(0.049, 0.016, 0.10),
			Vector3(0, 0.1285, 0.225), Vector3.ZERO, 0.0018, 8)
	GUN_LIB.torus_ring(root, stl, 0.0045, 0.0095, Vector3(0, 0.108, 0.235),
			Vector3(90, 0, 0))
	for sx in [-1.0, 1.0]:
		GUN_LIB.chamfer_box(root, stl, Vector3(0.004, 0.014, 0.010),
				Vector3(0.011 * float(sx), 0.110, 0.248), Vector3.ZERO,
				0.0006, 3)
	# ④ 短粗多边形截面护木（大倒角 0.005 读八边形，s24 高分段）+ 顶轨衔接桥
	#    （护木顶与轨基之间的过渡件——轨线直通护木不悬空）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.058, 0.070, 0.22),
			Vector3(0, 0.032, -0.31), Vector3.ZERO, 0.005, 24)
	GUN_LIB.chamfer_box(root, rec, Vector3(0.030, 0.018, 0.22),
			Vector3(0, 0.0725, -0.31), Vector3.ZERO, 0.0012, 8)
	# ④ 两侧斜置散热开孔×3×2（Rx(25°) 斜置暗板微凸侧面 1mm 读「斜槽」）
	for sx in [-1.0, 1.0]:
		var hx := float(sx)
		for i in 3:
			GUN_LIB.chamfer_box(root, rec, Vector3(0.005, 0.020, 0.050),
					Vector3(0.030 * hx, 0.028, -0.395 + 0.058 * float(i)),
					Vector3(25, 0, 0), 0.0008, 3)
	# ④ 四面导轨之左右轨贴片（3/9 点位）+ 横齿×2×2
	for sx in [-1.0, 1.0]:
		var lx := float(sx)
		GUN_LIB.chamfer_box(root, rec, Vector3(0.006, 0.020, 0.14),
				Vector3(0.0315 * lx, 0.028, -0.30), Vector3.ZERO, 0.0008, 4)
		for i in 2:
			GUN_LIB.chamfer_box(root, rec, Vector3(0.005, 0.017, 0.013),
					Vector3(0.0335 * lx, 0.028, -0.34 + 0.065 * float(i)),
					Vector3.ZERO, 0.0006, 2)
	# ④ 四面导轨之底轨（前握把安装位）+ 横齿×3 + 护木前端收口环
	GUN_LIB.chamfer_box(root, rec, Vector3(0.026, 0.010, 0.18),
			Vector3(0, 0.001, -0.29), Vector3.ZERO, 0.0008, 4)
	for i in 3:
		GUN_LIB.chamfer_box(root, rec, Vector3(0.028, 0.005, 0.013),
				Vector3(0, -0.0055, -0.345 + 0.05 * float(i)), Vector3.ZERO,
				0.0006, 2)
	GUN_LIB.chamfer_box(root, rec, Vector3(0.062, 0.074, 0.012),
			Vector3(0, 0.032, -0.414), Vector3.ZERO, 0.001, 6)
	# ⑦ 护木下垂直前握把（sr25 前握把同法拼装——不占 grip_hold 持握锚名）：
	#    底轨连接座 + 前倾 8° 握把体 + 前脸橡胶指槽×2
	GUN_LIB.chamfer_box(root, rec, Vector3(0.028, 0.012, 0.045),
			Vector3(0, -0.012, -0.30), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.032, 0.085, 0.042),
			Vector3(0, -0.058, -0.296), Vector3(8, 0, 0), 0.002, 6)
	for i in 2:
		GUN_LIB.chamfer_box(root, rub, Vector3(0.030, 0.006, 0.006),
				Vector3(0, -0.042 - 0.018 * float(i), -0.313),
				Vector3(8, 0, 0), 0.0006, 3)
	# ⑤ 枪管裸露段（护木前短露段，36 段高分段 + 螺纹环×2）——d0.024 细管
	#    与 d0.056 制退器的径差读「口径巨大」
	GUN_LIB.barrel(root, rec, 0.085, 0.024, Vector3(0, 0.030, -0.4625),
			Vector3(90, 0, 0), 2, 36)
	# ⑤ 大型圆筒形双室制退/消焰器（灵魂件）：根部锁环（d0.036）→ 后腔
	#    （d0.056）→ 收腰（d0.040 两腔间）→ 前腔（d0.056）→ 前缘外扩喇叭环
	#    → 端面膛口开孔（内衬亮钢膛管凸出端面——「端面开孔」读法）
	GUN_LIB.tube(root, mz, 0.020, 0.036, Vector3(0, 0.030, -0.515),
			Vector3(90, 0, 0), 0.003, 0, null, 3, 32)
	GUN_LIB.tube(root, mz, 0.062, 0.056, Vector3(0, 0.030, -0.556),
			Vector3(90, 0, 0), 0.003, 0, stl, 3, 32)
	GUN_LIB.tube(root, mz, 0.016, 0.040, Vector3(0, 0.030, -0.595),
			Vector3(90, 0, 0), 0.003, 0, stl, 3, 24)
	GUN_LIB.tube(root, mz, 0.050, 0.056, Vector3(0, 0.030, -0.628),
			Vector3(90, 0, 0), 0.003, 0, stl, 3, 32)
	GUN_LIB.torus_ring(root, mz, 0.019, 0.0285, Vector3(0, 0.030, -0.6545),
			Vector3(90, 0, 0))
	GUN_LIB.barrel(root, stl, 0.014, 0.016, Vector3(0, 0.030, -0.652),
			Vector3(90, 0, 0), 0, 20)
	# ⑤ 侧面圆形排气孔×16（每腔两排×两侧：后腔 2 列 + 前腔 2 列，torus 孔缘
	#    环轴沿 X 穿壁读「圆孔」，an94 制退器同法）
	for sx in [-1.0, 1.0]:
		var px := float(sx)
		for i in 2:
			for sy in [-0.0085, 0.0085]:
				GUN_LIB.torus_ring(root, stl, 0.0028, 0.0052,
						Vector3(0.0265 * px, 0.030 + sy,
								-0.541 - 0.031 * float(i)),
						Vector3(0, 0, 90), 24, 12)
				GUN_LIB.torus_ring(root, stl, 0.0028, 0.0052,
						Vector3(0.0265 * px, 0.030 + sy,
								-0.616 - 0.024 * float(i)),
						Vector3(0, 0, 90), 24, 12)
	# ⑤ 前翻折准星（护木前端轨上，展开态）：基座 + 圆柱准星 + 双护耳——
	#    与桥内觇孔环构成机械瞄具（真实机瞄为建模件，_finish_gun iron 分支
	#    跳过兜底机瞄片，见 hd_guns _finish_gun；改装镜走通用 else 挂载）
	GUN_LIB.chamfer_box(root, rec, Vector3(0.020, 0.012, 0.026),
			Vector3(0, 0.1055, -0.36), Vector3.ZERO, 0.0008, 4)
	GUN_LIB.barrel(root, stl, 0.014, 0.005, Vector3(0, 0.118, -0.36),
			Vector3.ZERO, 0, 16)
	for sx in [-1.0, 1.0]:
		GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.018, 0.012),
				Vector3(0.008 * float(sx), 0.116, -0.36), Vector3.ZERO,
				0.0006, 3)
	# ⑧ 右侧非随动拉机柄（机匣右侧靠前位置：长杆贴右侧上段 + 后柄头两件，
	#    z -0.135 在抛壳窗/弹匣口前方）+ 右侧抛壳窗
	GUN_LIB.chamfer_box(root, rec, Vector3(0.010, 0.009, 0.055),
			Vector3(0.0335, 0.052, -0.135), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, rec, Vector3(0.015, 0.013, 0.016),
			Vector3(0.036, 0.052, -0.107), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.chamfer_box(root, rec, Vector3(0.004, 0.022, 0.062),
			Vector3(0.0305, 0.030, -0.025), Vector3.ZERO, 0.0008, 3)
	# ⑨ 左侧快慢机（握把上方）+ 白色刻度点×2 + 机匣左侧白铭文两行（主铭文
	#    「ASh-12」长条 + 口径行「12.7×55 MM」——ref_06 左侧直读样式）
	GUN_LIB.chamfer_box(root, rec, Vector3(0.005, 0.012, 0.030),
			Vector3(-0.0305, 0.004, 0.115), Vector3.ZERO, 0.0006, 2)
	for i in 2:
		GUN_LIB.chamfer_box(root, mrk, Vector3(0.002, 0.004, 0.012),
				Vector3(-0.031, 0.014, 0.108 + 0.018 * float(i)),
				Vector3.ZERO, 0.0004, 2)
	GUN_LIB.chamfer_box(root, mrk, Vector3(0.002, 0.006, 0.046),
			Vector3(-0.0305, 0.042, 0.02), Vector3.ZERO, 0.0005, 2)
	GUN_LIB.chamfer_box(root, mrk, Vector3(0.002, 0.004, 0.036),
			Vector3(-0.0305, 0.032, 0.024), Vector3.ZERO, 0.0005, 2)
	# ⑪ 一体式扳机护圈（底梁 + 前后柱与下机匣连成一体）+ 扳机
	GUN_LIB.chamfer_box(root, rec, Vector3(0.012, 0.007, 0.075),
			Vector3(0, -0.062, 0.015), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, rec, Vector3(0.012, 0.030, 0.008),
			Vector3(0, -0.047, -0.020), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, rec, Vector3(0.012, 0.028, 0.008),
			Vector3(0, -0.047, 0.048), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.008, 0.024, 0.008),
			Vector3(0, -0.041, 0.012), Vector3(10, 0, 0), 0.0006, 2)
	# ⑦ 中部手枪式握把（无托布局的持握合同件：grip() 顶锚=旋转支点，
	#    HOLD_DELTA 精算锚点见 hd_guns.gd ash12 条目：Δ = MK4 基准
	#    (0,-0.022,-0.0018) − 本锚 (0,-0.030,0.075)，AR 式握把与
	#    k416/k437/tenglong 同锚）
	GUN_LIB.grip(root, ply, 0.092, Vector3(0, -0.030, 0.075), 18.0,
			0.038, 0.052, stl, 3)
	# ⑪ 背带环×2（护木底中段 + 托底左下，环面 ⊥ X 竖环）
	GUN_LIB.torus_ring(root, stl, 0.004, 0.011, Vector3(0, -0.006, -0.345),
			Vector3(0, 0, 90), 28, 18)
	GUN_LIB.torus_ring(root, stl, 0.004, 0.011,
			Vector3(-0.028, -0.012, 0.355), Vector3(0, 0, 90), 28, 18)
	# ⑥ 后置弹匣井（无托合同件：井在扳机护圈正后方——后柱 z 0.048 与井前缘
	#    z 0.151 之间即无托的握把-井间隔；井底 y -0.092 对 mag_ash12 匣顶
	#    -0.046 嵌入 46mm 防接缝，k416 口径）
	GUN_LIB.chamfer_box(root, rec, Vector3(0.058, 0.080, 0.098),
			Vector3(0, -0.052, 0.20), Vector3.ZERO, 0.002, 10)
	# ⑥ 20 发大容量弧形（略弯）盒式弹匣（12.7×55 直筒大弹：独立命名节点
	#    mag_ash12 + curved_mag 三段 7° 微弧弧向前 + 两面横肋×2；动画匣
	#    show:false 照 k437「匣形由枪身件表达」先例，见 _ar_mag_of）
	# 专属配件「强化高速旋风导气」（2026-12-20 用户定案，id cyclone；解锁态由
	# hd_guns._ar_build 把 HD_M14_MODS 环境变量解析进 mats["_ash12_mods"]，缺省 =
	# 原版）：装上后 20 发弧匣自动换 60 发弹鼓（容器节点名 mag_ash12 不变——换弹
	# 手锚/掉匣替身走 _ar_mag_of 的 pos/size，不按子件名找；弹鼓主体另立命名节点
	# ash12_drum）+ 护木前端落旋风导气件（命名节点 ash12_cyclone_gas）。原厂分支
	# 一行不进：改码前后 probe_stock_fp 指纹逐字相同
	var mag := Node3D.new()
	mag.name = "mag_ash12"
	mag.position = ASH12_MAG_POS
	root.add_child(mag)
	var mods: Dictionary = mats.get("_ash12_mods", {})
	var kit := bool(mods.get("cyclone", false))
	if not kit:
		GUN_LIB.curved_mag(mag, ply, Vector3(0.054, 0.155, 0.102), 7.0, 3, 3)
		# ⑥ 两面横向肋条×2（随匣弧逐段转角 0/7°——肋条比匣身宽 4mm 两面同时
		#    出肋，黑聚合物同色靠几何凸起读影；步进/弧向逐段复刻 curved_mag
		#    的段心算法，k416/k437 匣肋同法）
		var cm_step := 0.155 / 3.0
		var cm_c := Vector3(0, -cm_step * 0.5, 0)
		for i in 2:
			if i > 0:
				var ra := deg_to_rad(7.0 * (float(i) - 0.5))
				cm_c += Vector3(0.0, -cos(ra), -sin(ra)) * cm_step
			GUN_LIB.chamfer_box(mag, ply, Vector3(0.058, 0.007, 0.106),
					cm_c, Vector3(7.0 * float(i), 0, 0), 0.0008, 2)
	else:
		# 局内枪架走「可拆弹鼓」（hd_guns._mount_slot 经 _ar_build_ex 传
		# _ash12_drum_detached）：枪身不建鼓（原厂弹匣井是枪身件，照常在），弹鼓由
		# ash12_drum_detached 另建、挂换弹动画节点；预览/探针/静态工厂照常整枪。
		# 鼓与枪身之间没有任何套件自加的连接件（2026-12-22 用户定案「增高架去掉」）
		if not bool(mats.get("_ash12_drum_detached", false)):
			_ar_ash12_drum(mats, mag)
		_ar_ash12_cyclone(mats, root)


## ASH-12 旋风导气套件·60 发弹鼓（2026-12-21 造型件；_ar_ash12 的 cyclone 解锁分支
## 调用，容器节点 mag_ash12 原点 = 枪身局部 (0,-0.058,0.20)，下列坐标都是容器局部）。
## 比例依据（先算再建；工程比例尺 1 模型尺 = 927mm，见 _ar_ash12 头注 1020mm）：
## - 弹药 12.7×55mm：PS-12 重弹全弹长 73mm、壳底径 14.86mm（英文维基信息框）——鼓厚
##   只需容纳 73mm 弹，取 0.102（94.6mm）与原厂 20 发匣深度齐平；
## - 60 发单层盘绕、弹轴平行鼓轴：每发占节距 p≈16mm 方格，r60 = √(r0²+60·p²/π)，
##   轮毂半径 r0 = 30mm → 外径 158mm；RPD 100 发鼓（商品页直径 160mm、装 7.62×39）
##   按面积 ∝ N·p² 等比换算到 60 发 12.7×55 → 151~156mm——两者同量级，取外径
##   0.165（153mm）；
## - 落位（2026-12-21 用户定案「弹鼓的弹匣颈那里不用加长，直接放到弹匣井就可以
##   了」→ 2026-12-22 追加「我让你把弹鼓的增高架去掉」——鼓与枪身之间套件自加的
##   件一件不留：输弹塔/喉口/卡笋/颈座/井套全部撤掉，弹鼓直接顶到原厂弹匣井底）：
##   鼓轴沿枪身横向 X，鼓心枪身局部 (0,-0.176,0.20) = 容器局部 (0,-0.118,0)——正对
##   原厂弹匣井（枪身件 rec 0.058×0.080×0.098 @ (0,-0.052,0.20)，井底 y -0.092），
##   鼓顶 y -0.0915 压进井底 0.5mm。与枪身不穿插：握把底盖后角 (y -0.116, z 0.134)
##   到鼓心 0.0892 > 轮缘 0.0845（间隙 4.7mm——再抬 3mm 以上就碰握把底盖，所以鼓
##   只能顶到这里）；井后下体/枪托下沿 y ≥ -0.049，高出鼓顶 42mm。鼓底 y -0.2605
##   （比原厂匣底 -0.234 垂 2.7cm）。鼓顶是弧的，井底前后缘（z 0.151/0.249）处鼓面
##   比井底低 17mm，侧视有两道月牙缝——这是圆鼓直接顶平井底的本来形状，不另加件去
##   填（用户要的就是「不加架子」；我曾留 18mm 颈座 + 井套被用户判为增高架）
## 为什么这样做形：三角洲没有 ASH-12 弹鼓（现实 ASh-12.7 也只有 10/20 发盒匣），本件
## 是工程原创。第二轮验收判「6 辐条 + 12 减重孔 + 分段蓝环」读成汽车轮毂盖，改照
## 真实弹鼓的读法（RPD 鼓盖同心压筋 / DP 弹盘一圈小孔 / 鼓身卷制铆钉 / 汤普森鼓
## 背面上弦扳手 / 三角洲 M14 50 发鼓图标「圆盘 + 中央轮毂 + 输弹塔」）：鼓面不出
## 辐条；鼓体做「外圈薄盘 + 中段收腰」并在腰上出一道蓝带 + 两排铆钉，压掉「罐头/
## 卷盘」感。
## 独立终审（2026-12-21，没看过前几轮）再改三处：
## - 鼓面「一整块平圆盘 + 纯黑圆点，远看像平圆盘」：凸起轮鼓由 0.27 鼓径放大到 0.45
##   （两级台阶凸台 r 0.038→0.030 + 顶面一圈圆孔×8，借三角洲 M14 50 发鼓图标「凸起
##   齿状轮鼓约占直径一半」）；外圈黑点改成「凸台环 + 沉孔 + 亮钢螺栓头」×9（下半
##   90° 留给容量刻字）；鼓面另立 drumface（比鼓体 drumsteel 提亮一档——侧视图里
##   鼓面亮度曾与背景墙一样）
## - 输弹塔「黑段 + 白箍 + 银段三截，像原匣没拆干净」：那截黑段是原厂弹匣井本身
##   （枪身件 rec 0.058×0.080×0.098 @ (0,-0.052,0.20)），用银色井套（每边大 2mm）
##   包住，塔体从井底一通到鼓体，去掉白箍，正面出一道亮钢卡笋——井口到鼓是一整件
##   （历史方案；2026-12-21/22 用户定案后塔/喉口/卡笋/颈座/井套全部撤掉，见「落位」）
## - 上弦摇柄保留「转轴座对准轮毂中心 + 过中心双臂 + 加粗柄头」（汤普森 C 鼓背面
##   上弦扳手的读法）
## 只建鼓体，坐标是容器 mag_ash12 局部（整枪构建与可拆装配件 ash12_drum_detached
## 共用这一份；局内「可拆弹鼓」的枪身不调本函数——见 _ar_ash12 的 cyclone 分支）
static func _ar_ash12_drum(mats: Dictionary, mag: Node3D) -> void:
	var drs: StandardMaterial3D = mats["drumsteel"]   # 深灰钢（鼓腰/凸台）
	var drf: StandardMaterial3D = mats["drumface"]    # 中灰钢鼓面（比鼓体亮一档）
	var cyc: StandardMaterial3D = mats["cycsteel"]    # 钛白亮钢（轮缘/螺栓头/轮毂盖）
	var blu: StandardMaterial3D = mats["cycblue"]     # 套件强调蓝（轮毂蓝环 + 鼓腰蓝带）
	var rec: StandardMaterial3D = mats["dark"]        # 近黑（沉孔/圆孔/铆钉/摇柄头/一字槽）
	# 弹鼓主体：命名节点 ash12_drum 原点 = 鼓轴心（容器局部 (0,-0.118,0) =
	# 枪身局部 (0,-0.176,0.20)——正对原厂弹匣井，鼓顶 y -0.0915 压进井底 0.5mm），
	# 下列坐标都以鼓心为原点、鼓轴沿 X
	var drum := Node3D.new()
	drum.name = "ash12_drum"
	drum.position = Vector3(0, -0.118, 0)
	mag.add_child(drum)
	# 鼓体「外圈薄盘 + 中段收腰」：两端外径 0.165 的薄盘各 13mm + 中段外径 0.156
	# 的收腰筒 78mm，总厚 0.102
	GUN_LIB.barrel(drum, drs, 0.078, 0.156, Vector3.ZERO, Vector3(0, 0, 90), 0, 64)
	for sx in [-1.0, 1.0]:
		var hx := float(sx)
		# 外侧薄盘 = 鼓面（中灰钢）
		GUN_LIB.barrel(drum, drf, 0.013, 0.165, Vector3(0.0445 * hx, 0, 0),
				Vector3(0, 0, 90), 0, 64)
		# 轮缘亮环（两端卷边——靠亮轮缘在暗场景勾出「圆盘」轮廓）
		GUN_LIB.torus_ring(drum, cyc, 0.0795, 0.0845,
				Vector3(0.0505 * hx, 0, 0), Vector3(0, 0, 90), 48, 12)
		# 同心压筋×2（深灰细环落在中灰鼓面上 = 两道暗线，RPD 鼓盖冲压环筋的读法）
		GUN_LIB.torus_ring(drum, drs, 0.0480, 0.0500,
				Vector3(0.0515 * hx, 0, 0), Vector3(0, 0, 90), 48, 8)
		GUN_LIB.torus_ring(drum, drs, 0.0700, 0.0720,
				Vector3(0.0515 * hx, 0, 0), Vector3(0, 0, 90), 48, 8)
		# 沉孔螺栓×9（r 0.061 一圈，下半 90° 留给容量刻字）：深灰凸台环 + 近黑沉孔
		# + 探出的亮钢螺栓头——终审「外圈黑点改成有深度的沉孔/螺栓」
		for bi in [0, 1, 2, 3, 4, 8, 9, 10, 11]:
			var bp := deg_to_rad(30.0 * float(bi))
			var by := 0.061 * cos(bp)
			var bz := 0.061 * sin(bp)
			GUN_LIB.torus_ring(drum, drs, 0.0052, 0.0078,
					Vector3(0.0515 * hx, by, bz), Vector3(0, 0, 90), 16, 8)
			GUN_LIB.barrel(drum, rec, 0.0025, 0.0104,
					Vector3(0.0520 * hx, by, bz), Vector3(0, 0, 90), 0, 16)
			GUN_LIB.barrel(drum, cyc, 0.0030, 0.0060,
					Vector3(0.0535 * hx, by, bz), Vector3(0, 0, 90), 0, 10)
		# 凸起轮鼓（直径 0.076 = 0.45 鼓径）：两级台阶凸台 r 0.038 → r 0.030
		GUN_LIB.barrel(drum, drs, 0.004, 0.076, Vector3(0.0530 * hx, 0, 0),
				Vector3(0, 0, 90), 0, 48)
		GUN_LIB.barrel(drum, drs, 0.003, 0.060, Vector3(0.0565 * hx, 0, 0),
				Vector3(0, 0, 90), 0, 40)
		# 轮毂蓝环（轮鼓根部一整圈，与导气调节器蓝环同色——两件读成一套）
		GUN_LIB.torus_ring(drum, blu, 0.0380, 0.0420,
				Vector3(0.0520 * hx, 0, 0), Vector3(0, 0, 90), 40, 10)
		# 轮鼓顶面一圈圆孔×8
		for hi in 8:
			var hp := deg_to_rad(45.0 * float(hi))
			GUN_LIB.barrel(drum, rec, 0.002, 0.008,
					Vector3(0.0585 * hx, 0.021 * cos(hp), 0.021 * sin(hp)),
					Vector3(0, 0, 90), 0, 12)
		# 轮毂盖（亮钢）
		GUN_LIB.barrel(drum, cyc, 0.0035, 0.025, Vector3(0.05975 * hx, 0, 0),
				Vector3(0, 0, 90), 0, 24)
	# 鼓腰蓝带（鼓面蓝环在腰射机位是侧向看不见的——玩家眼睛到鼓的视线几乎贴着
	#   鼓面；第二轮验收备选「蓝环/亮边放到上半圈」→ 收腰中段一道 8mm 蓝带，
	#   腰射图里读成「亮轮缘-灰-蓝带-灰-亮轮缘」）
	GUN_LIB.barrel(drum, blu, 0.008, 0.1575, Vector3.ZERO, Vector3(0, 0, 90), 0, 64)
	# 鼓腰铆钉两排×16（卷制钢板接缝铆钉：径向朝外的近黑小柱，分列蓝带两侧，
	#   3/4 机位沿腰读成两排点）
	for i in 16:
		var rv := deg_to_rad(22.5 * float(i))
		for rx in [-0.026, 0.026]:
			GUN_LIB.barrel(drum, rec, 0.003, 0.0044,
					Vector3(rx, 0.0785 * cos(rv), 0.0785 * sin(rv)),
					Vector3(22.5 * float(i), 0, 0), 0, 8)
	# 容量刻字（左侧鼓面下半、压筋与蓝环之间：口径 + 弹数；Label3D 贴花照
	#   GUN_LIB.mark_label——rot_y -90 = 左壁外正向，读向 +Z 在左侧视图里从枪口
	#   指向枪托；对中靠节点原点）
	var cap_lb: Label3D = GUN_LIB.mark_label(drum, "12.7×55\n60",
			Vector3(-0.0516, -0.056, 0.0), Vector3(0, -90, 0), 0.00016,
			Color(0.78, 0.81, 0.85))
	cap_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap_lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# 上弦摇柄（右侧轮毂盖上：转轴座对准轮毂中心 + 左右对称两根柄臂 + 加粗柄头
	#   ——汤普森 C 鼓背面上弦扳手的读法；收在鼓盘轮廓内不外伸）
	GUN_LIB.barrel(drum, cyc, 0.005, 0.022, Vector3(0.0625, 0, 0),
			Vector3(0, 0, 90), 0, 24)
	for ka in [-1.0, 1.0]:
		var kz := float(ka)
		GUN_LIB.chamfer_box(drum, cyc, Vector3(0.0045, 0.008, 0.026),
				Vector3(0.0645, 0, 0.020 * kz), Vector3.ZERO, 0.001, 3)
		GUN_LIB.barrel(drum, rec, 0.014, 0.015, Vector3(0.0705, 0, 0.034 * kz),
				Vector3(0, 0, 90), 0, 16)
	# 左侧轮毂盖：一字槽（上弦备用口——对称面不装摇柄，读「盖」）
	GUN_LIB.chamfer_box(drum, rec, Vector3(0.0015, 0.014, 0.003),
			Vector3(-0.0615, 0, 0), Vector3.ZERO, 0.0003, 1)


## 可拆弹鼓装配件（2026-12-21 主会话复核补修）：局内换弹动画节点下挂的弹鼓整体
## ——只有鼓体，鼓与枪身之间没有任何套件自加的连接件（2026-12-22 用户定案）。
## 节点原点与容器 mag_ash12 同位（件坐标与 _ar_ash12_drum 同一份代码，不存在两套
## 数值），挂载变换由 hd_guns._attach_drum_assy 负责；静置位必须与「烤进枪身」时
## 逐值相同（回归锁两态包围盒）。
## 为什么拆：_build_gun_visual 把全枪零件 merge 成单一 unibody 网格，鼓烤在枪身里
## 就只能是「换弹全程鼓留在枪上、掉一个方盒替身」——全册「枪身建模弹匣」的既有
## 口径（k437 先例），鼓体积大所以观感最差。拆成独立件挂动画匣节点后，换弹的
## 「脱手隐去 → 世界空间掉落鼓形替身 → 新鼓自下滑入归位」全程跟手
static func ash12_drum_detached(mats: Dictionary) -> Node3D:
	var assy := Node3D.new()
	assy.name = "ash12_drum_assy"
	_ar_ash12_drum(mats, assy)
	return assy


## ASH-12 旋风导气套件·强化高速旋风导气件（2026-12-21 造型件；_ar_ash12 的 cyclone
## 解锁分支调用，坐标都是枪身局部）。落位与让位：
## - 调节器骑在护木前端与制退器之间的裸管段（z -0.505..-0.420，枪管轴 y 0.030）：
##   z -0.5020..-0.4310，前缘与制退器根部锁环前缘 -0.505 留 3mm 不穿插；原螺纹环
##   （z -0.470/-0.478/-0.486，半径 0.0145）藏进筒心（半径 0.024）；
## - 独立终审（2026-12-21）「腰射图里导气件只余枪口一个蓝点、叶片看不见」→
##   涡轮加大：前后法兰外径 0.054→0.064，叶片外缘探到外径 0.076（略超护木高
##   0.070，法兰本身仍低于护木轮廓），两道蓝环管径 2mm→4~5mm；叶片顶 y 0.068、
##   全件顶 0.0798 仍低于顶轨轨基底面 0.0815——装件后 ADS 摆位的 top 不变；
## - 叶片两端分别插进前后法兰（终审「像叶片没装到位」）：弦长 0.065，z -0.4985..
##   -0.4335；改成「径向剪切片」——叶片始终过枪管轴、只沿周向错开（斜角 26°），
##   任意斜角都不互穿（绕自身径向轴旋转的叶片斜角大了会在筒心附近相交）；
## - 集气座（z -0.445..-0.409，y 0.030..0.066）→ 亮钢多切面集气块（x ±0.034，
##   y 0.046..0.060，z -0.428..-0.398）+ 横向集气管（沿 X 贯通、亮钢环 + 近黑孔盘读壁厚
##   与近黑孔底 = 「贯通大圆孔」，外径 0.022，比块两侧各探出 2mm）+ 块两侧周缘
##   螺钉各 4（借三角洲 CI19 新式高速导气箍图标「块状多切面 + 贯通大圆孔 + 周缘
##   螺钉」；上一版是银色平板 + 黑色菱形嵌块 + 导管出口亮色小弯钩，终审判读不出
##   功能，已全部换掉）；
## - 导气管（外径 0.009，深灰钢）：从集气块尾面探出，沿护木上侧倒角露出约 2/3
##   （圆心 x ±0.0265、y 0.0665），z -0.404..-0.192；每根两道近黑管卡 + 亮钢螺栓
##   （读「管卡」而不是「小弯钩」）；左侧导管中段一个调节阀（深灰阀体 + 亮钢阀帽，
##   顶 0.0798——腰射机位看得到护木左上有一个亮点）；机匣前段接口块收管尾
##   （z -0.215..-0.189，拉机柄在 z ≥ -0.1625 之后不碰）；
## - 调节杆改成前法兰右侧的亮钢调节旋钮（沿 X 轴外伸 12mm + 近黑指示销）——终审
##   「涡轮前环上的黑色小柱认不出是什么」；
## - 枪口最前端几何不动（_muzzle_point 装/不装实测相同，_muzzle_cache 不用并键）。
## 明度分工：亮钢 = 调节器法兰 + 旋叶片 + 集气块 + 横向集气管 + 旋钮 + 管卡螺栓；深灰钢 = 筒心 +
## 集气座 + 导气管 + 接口块（固定「座/管」）；近黑 = 刻度/螺钉/沉孔/
## 管卡；蓝 = 前锁紧环 + 后蓝环。
static func _ar_ash12_cyclone(mats: Dictionary, root: Node3D) -> void:
	var cyc: StandardMaterial3D = mats["cycsteel"]    # 钛白亮钢（法兰/旋叶片/集气块/旋钮）
	var drs: StandardMaterial3D = mats["drumsteel"]   # 深灰钢（筒心/集气座/横管/导管/接口块）
	var rec: StandardMaterial3D = mats["dark"]        # 近黑（刻度/螺钉/孔底/管卡）
	var blu: StandardMaterial3D = mats["cycblue"]     # 套件强调蓝（前锁紧环 + 后蓝环）
	var gas := Node3D.new()
	gas.name = "ash12_cyclone_gas"
	root.add_child(gas)
	var y0 := 0.030   # 枪管轴高
	# 调节器筒体（同轴叠装，rot(90,0,0) 躺平沿枪管）：前锁紧环（蓝）→ 前法兰（亮）
	# → 筒心（深灰）→ 后蓝环 → 后法兰（亮）
	GUN_LIB.torus_ring(gas, blu, 0.0300, 0.0380, Vector3(0, y0, -0.4980),
			Vector3(90, 0, 0), 40, 14)
	GUN_LIB.barrel(gas, cyc, 0.010, 0.064, Vector3(0, y0, -0.4960),
			Vector3(90, 0, 0), 0, 48)
	GUN_LIB.barrel(gas, drs, 0.050, 0.048, Vector3(0, y0, -0.4660),
			Vector3(90, 0, 0), 0, 48)
	GUN_LIB.torus_ring(gas, blu, 0.0235, 0.0340, Vector3(0, y0, -0.4435),
			Vector3(90, 0, 0), 36, 12)
	GUN_LIB.barrel(gas, cyc, 0.010, 0.064, Vector3(0, y0, -0.4360),
			Vector3(90, 0, 0), 0, 48)
	# 径向剪切片旋叶片×6：薄板（厚 3 切向 / 径向 16 / 弦长 65），r 0.022..0.038，
	# 两端各插进前后法兰 7.5mm。局部 X=切向 e_t、局部 Y=径向 e_r、局部 Z=弦向
	# e_z+tanβ·e_t——叶片在任意高度都是「过轴的径向片」，只沿周向错开（斜角 β 在
	# 各半径相同），相邻叶片只在离轴 3mm 以内才可能相遇（藏在筒心里）。chamfer_box
	# 只收欧拉角（正交基），所以建完直接覆写含剪切的 transform（合并器按 Transform3D
	# 原样累计，剪切不丢——iso_probe 合并态出图核对过斜率在）
	var v_l := 0.065
	var v_r := 0.016
	var v_mid := 0.030
	var v_beta := deg_to_rad(26.0)
	for i in 6:
		var a := deg_to_rad(60.0 * float(i))
		var e_r := Vector3(sin(a), cos(a), 0.0)
		var e_t := Vector3(cos(a), -sin(a), 0.0)
		var vc := e_r * v_mid + Vector3(0.0, y0, -0.4660)
		var vb := GUN_LIB.chamfer_box(gas, cyc, Vector3(0.0030, v_r, v_l), vc,
				Vector3.ZERO, 0.0005, 2)
		vb.transform = Transform3D(Basis(e_t, e_r, Vector3(0.0, 0.0, 1.0) + e_t * tan(v_beta)), vc)
	# 端面刻度×8（前法兰前端面、蓝环之内一周的短刻线——导气调节档位刻度）
	for i in 8:
		var tc := deg_to_rad(45.0 * float(i))
		GUN_LIB.chamfer_box(gas, rec, Vector3(0.0012, 0.0030, 0.0008),
				Vector3(0.0265 * sin(tc), y0 + 0.0265 * cos(tc), -0.5012),
				Vector3(0, 0, -45.0 * float(i)), 0.0002, 1)
	# 调节旋钮（前法兰右侧、沿 X 外伸的亮钢圆柱 + 近黑指示销——导气调节旋钮的读法）
	GUN_LIB.barrel(gas, cyc, 0.014, 0.013, Vector3(0.0375, y0, -0.4960),
			Vector3(0, 0, 90), 0, 16)
	GUN_LIB.barrel(gas, rec, 0.003, 0.005, Vector3(0.0455, y0 + 0.0030, -0.4960),
			Vector3(0, 0, 90), 0, 10)
	# 集气座：骑在调节器后方枪管上方的鞍形块，前端压进后法兰、后端接横向集气管
	GUN_LIB.chamfer_box(gas, drs, Vector3(0.026, 0.036, 0.036),
			Vector3(0, 0.048, -0.427), Vector3.ZERO, 0.002, 6)
	# 亮钢集气块（大倒角 3.5mm 读多切面）：横跨护木前收口环顶面，只压住顶面、不包
	# 侧壁下半（护木前段下半与斜向散热槽照常露出；块底 y 0.046 远高于护木底 -0.003，
	# 仰视机位不露底棱亮线）
	GUN_LIB.chamfer_box(gas, cyc, Vector3(0.068, 0.014, 0.030),
			Vector3(0, 0.053, -0.413), Vector3.ZERO, 0.0035, 6)
	# 横向集气管：沿 X 贯通集气块上方、比块两侧各探出 2mm；两端「亮钢环 + 近黑
	# 孔」= 亮钢实心管 + 两端各一片微凸 1mm 的近黑孔盘，读成有壁厚的贯通大圆孔
	# （原 tube() 件端面近黑/深灰同色，近景读成实心堵盖——2026-12-21 看图改）
	GUN_LIB.barrel(gas, cyc, 0.072, 0.022, Vector3(0, 0.064, -0.421),
			Vector3(0, 0, 90), 0, 28)
	for sx in [-1.0, 1.0]:
		GUN_LIB.barrel(gas, rec, 0.003, 0.015, Vector3(0.0355 * float(sx), 0.064, -0.421),
				Vector3(0, 0, 90), 0, 24)
	for sx in [-1.0, 1.0]:
		var px := float(sx)
		# 集气块两侧周缘螺钉各 4（圆孔下方）
		for bz in [-0.4225, -0.4035]:
			for by in [0.0495, 0.0565]:
				GUN_LIB.barrel(gas, rec, 0.0016, 0.0044,
						Vector3(0.0343 * px, by, bz), Vector3(0, 0, 90), 0, 10)
		# 集气座侧面螺钉
		GUN_LIB.barrel(gas, rec, 0.002, 0.005, Vector3(0.0135 * px, 0.0520, -0.4320),
				Vector3(0, 0, 90), 0, 10)
		# 导气管（外径 0.009，深灰钢）：集气块尾面 → 机匣前段，坐在护木上倒角里
		# 露出约 2/3
		GUN_LIB.barrel(gas, drs, 0.212, 0.009, Vector3(0.0265 * px, 0.0665, -0.298),
				Vector3(90, 0, 0), 0, 24)
		# 管卡×2（近黑卡块 + 外侧亮钢螺栓）
		for cz in [-0.372, -0.262]:
			GUN_LIB.chamfer_box(gas, rec, Vector3(0.016, 0.015, 0.009),
					Vector3(0.0265 * px, 0.0655, cz), Vector3.ZERO, 0.0015, 3)
			GUN_LIB.barrel(gas, cyc, 0.004, 0.0044,
					Vector3(0.0360 * px, 0.0655, cz), Vector3(0, 0, 90), 0, 10)
		# 左侧导管中段调节阀（深灰阀体 + 亮钢阀帽）
		if px < 0.0:
			GUN_LIB.barrel(gas, drs, 0.008, 0.011, Vector3(-0.0265, 0.0725, -0.312),
					Vector3.ZERO, 0, 12)
			GUN_LIB.barrel(gas, cyc, 0.0035, 0.014, Vector3(-0.0265, 0.0780, -0.312),
					Vector3.ZERO, 0, 12)
		# 机匣前段接口块：包住机匣前上角与导管尾端（不碰机匣盖前段 z -0.18 起；
		# 轨基 x ±0.14 之外）
		GUN_LIB.chamfer_box(gas, drs, Vector3(0.020, 0.024, 0.026),
				Vector3(0.0270 * px, 0.0600, -0.202), Vector3.ZERO, 0.0025, 6)
		# 螺钉×2（接口块外侧面）
		GUN_LIB.barrel(gas, rec, 0.002, 0.005, Vector3(0.0375 * px, 0.0550, -0.208),
				Vector3(0, 0, 90), 0, 10)
		GUN_LIB.barrel(gas, rec, 0.002, 0.005, Vector3(0.0375 * px, 0.0650, -0.196),
				Vector3(0, 0, 90), 0, 10)


## MCX-LT 突击步枪（2026-11-05 商店枪·三角洲 MCX-LT，现实原型 SIG MCX Spear
## LT 第三代 MCX「Light」轻量化——.300 BLK 9 英寸(228.6mm) SBR 碳钢管 1:5
## 缠距重弹头亚音速优化、短行程气体活塞、可快速换枪管、两道火比赛级扳机；
## 百度百科：LT=Light 轻量化、机匣稍短）考证特征逐件落（HDGunLib 高模重建
## ——基线 2919 与红线见 HDGunLib.POLY_MIN["mcxlt"]；整体布局照三角洲
## ref_01/03/04/05 游戏图 + 现实 ref_02/06/07/08/09 白底照：常规有托 SBR +
## 默认大消音器剪影，枪身 z -0.625(消音器口) 到 +0.369(抵肩垫) 全长 ≈0.99
## 模型尺——「短枪管+长消音管」：机匣+护木合计仅 0.44，消音器长 0.20 几乎
## 与护木 0.23 等长）：
## ①【最醒目①】全长一体皮卡汀尼顶部导轨：单根轨基自机匣尾 z +0.11 直通
##   护木前 z -0.345 + 连续楔齿×7——贯穿枪身上缘的连续直线，无分段无提把
##   无隆起（三角洲 ref_01/03/04 + 现实 ref_06/07/08/09 完全一致）
## ②【最醒目②】细长八边形截面护木（大倒角 8mm 读八边——R2 验收「棱面感
##   不特别锐利」5→8mm，Spear LT 第三代招牌护木）：侧面长条 M-LOK 槽×3×2
##   + 底面长条 M-LOK 槽×3 + 侧面圆形散热孔×4×2（torus 孔缘读「圆孔」，
##   an94/ash12 同法；R2 验收「小暗点清晰度一般」——孔径 ⌀5.6→6.8mm +
##   孔缘环改亮钢提对比）+ 前端收口环
## ③【最醒目③】侧折叠+可伸缩双功能枪托：机匣尾大颗折叠铰接钮（横向大径
##   钮头 ⌀32 亮钢——R2 验收「主图/特写都读不出、连接处一体化块状」：
##   ⌀26→32 放大 + 近黑金属改亮钢提对比 + 铰链销 + 右侧释放拨片）
##   + 双段外露伸缩管（暗外套管 + 亮钢内杆——R2 验收「伸缩管不可辨」：
##   内杆亮钢在暗套管与暗托体之间读「外露伸缩」，上杆起点后移让位）
##   + 大三角镂空托体（上杆微下斜 + 贴腮板 + 下斜撑围出三角）
##   + 托底立板网格镂空孔×2×2 + 橡胶抵肩垫 + 托底前钩（现实 ref_06/07/09
##   轻量托；游戏 ref_01/04 同形）
## ④机匣方正紧凑、上下机匣分体结构、圆角过渡轮廓（s20/s16 高分段倒角盒）：
##   上机匣仅 0.21 长（k437 0.26 收短一档——「机匣稍短」）+ 右侧抛壳口暗腔
## ⑤拉机柄上机匣右侧前部、前倾式非随动（MCX 平台识别点——区别于 AR-15
##   尾部随动 T 柄：前倾 -30° 短杆 + 柄头两件，z -0.055 在抛壳口前上方；
##   R2 验收「主图仅读小突起、位置存疑」——杆加粗 10→14mm + 柄头放大
##   改亮钢，前倾形态可辨）
## ⑥游戏定位『适合搭配消音器的近战暗杀武器』：默认挂大型圆柱形消音器
##   （d0.050 粗管长 0.20 几乎与护木等长——「短枪管+长消音管」剪影；尾锁环
##   + 近口接缝环带×2 + 前挡环，sr25 同族件）；现实 .300 BLK 原生 QD 消焰
##   器快拆消音底座（QD 肩环 + 短裸管段）——消音器为外观考证件：音效/火光
##   走普通枪路径，消音机制只认改枪台 sup_provider（同 sr25 先例）
## ⑦弧形黑色聚合物弹匣（近似 STANAG 但弧度略大）：mag_mcxlt 独立命名节点 +
##   curved_mag 四段 8.5° 弧（R2 验收「主图读作比 STANAG 略直」——7° 提到
##   8.5°，落在验收指定 8-9° 档、仍近似 STANAG 弧形家族）+ 两面横肋×3；
##   45/60 扩容匣为改装件不入册
## ⑧短枪管紧凑 SBR 比例：9 寸枪管几乎全被护木包住（裸露段仅 0.075）、护木
##   前端到消音器座距离极短、机匣紧凑——全枪短小（现实 ref_07/08 白底侧视）
## ⑨游戏默认配色黑色枪身（荧光绿/金描边皮肤款为变体不入册）：黑聚合物机匣/
##   护木/托/握把/弹匣 + 近黑金属轨/枪管/消音器 + 亮钢小件——全黑单色系
## ⑩标准 AR 式小握把（20° 后倾指棱高模件）+ 右侧弹匣释放钮 + 左右手保险
##   拨杆（双侧各一片）+ MCX 标志性握把销（握把根横向销轴）与 Extension
##   尾仓接口（握把底部储仓门板）
## ⑪放倒翻折机械瞄具（前后各一、平时放倒让位光学镜——tenglong 放倒先例，
##   护木全长轨直线剪影不被竖起件打断；【看图推断】游戏图常态挂红点未见
##   竖起机瞄，MCX 生态折叠 BUS 为标配配件按放倒态落）：真实机瞄为建模件
##   （_finish_gun iron 分支跳过兜底机瞄片）；改装镜走通用 else 挂载（严禁
##   sr25 式 pass 分支吞镜）；机匣左侧 SIG 风格白刻印一行（ref_06/07 铭文带）
static func _ar_mcxlt(mats: Dictionary, root: Node3D) -> void:
	var ply: StandardMaterial3D = mats["polymer"]   # ⑨ 黑聚合物（机匣/护木/托/握把/弹匣）
	var met: StandardMaterial3D = mats["dark"]      # ⑨ 近黑金属（轨/枪管/消音器/控件/负形槽板）
	var stl: StandardMaterial3D = mats["steel"]     # ⑨ 亮钢小件（放倒瞄具片/扳机/销/背带环）
	var rub: StandardMaterial3D = mats["m14dark"]   # ⑨ 哑光黑橡胶（抵肩垫）
	var mrk: StandardMaterial3D = mats["kmark"]     # ⑪ 白色刻印（SIG 风格枪号行）
	# ④ 方正紧凑上下机匣分体（s20/s16 高分段圆角过渡——上机匣仅 0.21「机匣
	#    稍短」+ 下机匣弹匣井/握把座一体）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.055, 0.060, 0.21),
			Vector3(0, 0.034, 0.0), Vector3.ZERO, 0.003, 20)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.050, 0.052, 0.19),
			Vector3(0, -0.018, 0.01), Vector3.ZERO, 0.0025, 16)
	# ⑦ 弹匣井（下机匣前下、井底 y -0.0945 对 mag_mcxlt 匣顶 -0.058 嵌入
	#    防接缝；2026-11-05 用户报告「弹匣弹匣井没对齐」——机匣做短后井仍
	#    留在 k437 原位，井后壁 z-0.11 与下机匣前缘 z-0.085 间悬 25mm 空气
	#    层（读作匣浮在井外）；井+匣整体后移 35mm，尾段 10mm 插进下机匣
	#    实体，接缝消除）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.054, 0.085, 0.09),
			Vector3(0, -0.052, -0.12), Vector3.ZERO, 0.002, 8)
	# ① 全长一体皮卡汀尼顶轨（第一识别件）：单根轨基自机匣尾 z +0.11 直通
	#    护木前 z -0.345（连成一线无分段感——「贯穿枪身上缘的连续直线」）+
	#    连续楔齿×7（机匣段/护木段齿列连续无分段感）
	GUN_LIB.chamfer_box(root, met, Vector3(0.028, 0.012, 0.455),
			Vector3(0, 0.070, -0.1175), Vector3.ZERO, 0.0015, 10)
	for i in 7:
		GUN_LIB.chamfer_box(root, met, Vector3(0.031, 0.006, 0.016),
				Vector3(0, 0.079, -0.315 + 0.070 * float(i)), Vector3.ZERO,
				0.0012, 5)
	# ⑤ 上机匣右侧前部前倾式非随动拉机柄（MCX 平台识别点：前倾 -30° 短杆 +
	#    柄头两件——z -0.055 在抛壳口前上方，区别于 AR-15 尾部随动 T 柄；
	#    R2 验收「主图仅读右侧小突起」——杆 10→14mm 加粗 + 柄头放大改亮钢）
	GUN_LIB.chamfer_box(root, met, Vector3(0.014, 0.011, 0.056),
			Vector3(0.031, 0.056, -0.055), Vector3(-30, 0, 0), 0.0012, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.017, 0.014, 0.022),
			Vector3(0.034, 0.050, -0.083), Vector3.ZERO, 0.0008, 3)
	# ④ 机匣右侧抛壳口（暗腔盖板贴合右侧面，AR 系同族件）
	GUN_LIB.chamfer_box(root, met, Vector3(0.004, 0.022, 0.065),
			Vector3(0.0285, 0.034, -0.040), Vector3.ZERO, 0.0008, 3)
	# ⑪ 机匣左侧 SIG 风格白刻印（现实 ref_06/07 左侧铭文带）
	GUN_LIB.chamfer_box(root, mrk, Vector3(0.002, 0.005, 0.032),
			Vector3(-0.0285, 0.030, 0.010), Vector3.ZERO, 0.0005, 2)
	# ⑩ AR 标准控件：右侧弹匣释放钮 / 左右手保险拨杆（双侧各一片——「左右
	#    手保险拨杆」）/ 下导轨衔接段
	GUN_LIB.chamfer_box(root, met, Vector3(0.006, 0.012, 0.018),
			Vector3(0.029, -0.022, -0.105), Vector3.ZERO, 0.0006, 2)
	for sx in [-1.0, 1.0]:
		GUN_LIB.chamfer_box(root, met, Vector3(0.005, 0.012, 0.030),
				Vector3(0.0285 * sx, 0.000, 0.045), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, met, Vector3(0.030, 0.008, 0.09),
			Vector3(0, -0.048, -0.10), Vector3.ZERO, 0.0008, 6)
	# ② 细长八边形截面护木（大倒角 8mm 读八边形——R2 验收「棱面感不特别
	#    锐利」5→8mm 加深棱面，Spear LT 第三代招牌，s28 高分段；0.23 细长
	#    段几乎包住 9 寸枪管）+ ①轨基衔接桥（轨基骑护木顶与机匣轨连成一体
	#    不悬空）+ 前端收口环
	GUN_LIB.chamfer_box(root, ply, Vector3(0.052, 0.056, 0.23),
			Vector3(0, 0.030, -0.22), Vector3.ZERO, 0.008, 28)
	GUN_LIB.chamfer_box(root, met, Vector3(0.030, 0.010, 0.23),
			Vector3(0, 0.061, -0.22), Vector3.ZERO, 0.001, 8)
	GUN_LIB.chamfer_box(root, met, Vector3(0.056, 0.060, 0.012),
			Vector3(0, 0.030, -0.330), Vector3.ZERO, 0.001, 8)
	# ② 侧面长条 M-LOK 槽×3×2 + 底面长条 M-LOK 槽×3（暗板负形微凸面读「槽」
	#    ——侧面与底面开长条 M-LOK 槽）
	for sx in [-1.0, 1.0]:
		var fx := float(sx)
		for i in 3:
			GUN_LIB.chamfer_box(root, met, Vector3(0.004, 0.014, 0.050),
					Vector3(0.027 * fx, 0.024, -0.28 + 0.062 * float(i)),
					Vector3.ZERO, 0.0008, 3)
	for i in 3:
		GUN_LIB.chamfer_box(root, met, Vector3(0.026, 0.005, 0.050),
				Vector3(0, 0.001, -0.28 + 0.062 * float(i)), Vector3.ZERO,
				0.0008, 3)
	# ② 侧面圆形散热孔×4×2（M-LOK 行上方沿上棱带，torus 孔缘环轴沿 X 穿壁
	#    读「圆孔」，an94/ash12 同法；R2 验收「小暗点清晰度一般」——孔径
	#    ⌀5.6→6.8mm + 孔缘环近黑金属改亮钢提对比）
	for sx in [-1.0, 1.0]:
		var hx := float(sx)
		for i in 4:
			GUN_LIB.torus_ring(root, stl, 0.0034, 0.0060,
					Vector3(0.0265 * hx, 0.044, -0.298 + 0.052 * float(i)),
					Vector3(0, 0, 90), 24, 12)
	# ⑪ 前后放倒翻折机械瞄具（平时放倒让位光学镜——tenglong 放倒先例）：
	#    前准星（护木前端轨上：基座 + 贴轨放平的薄片刃）+ 后照门（机匣尾
	#    轨上：基座 + 贴轨放平的觇孔板）
	GUN_LIB.chamfer_box(root, met, Vector3(0.020, 0.010, 0.026),
			Vector3(0, 0.087, -0.29), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.004, 0.006, 0.030),
			Vector3(0, 0.092, -0.283), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, met, Vector3(0.020, 0.010, 0.026),
			Vector3(0, 0.087, 0.075), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.006, 0.028),
			Vector3(0, 0.092, 0.082), Vector3.ZERO, 0.0006, 2)
	# ⑥⑧ 9 寸枪管裸露段（仅 0.075——SBR「护木前端到枪口距离极短」）+ QD
	#    消焰器快拆底座肩环（.300 BLK 原生 QD 消音就绪接口，36 段高分段）
	GUN_LIB.barrel(root, met, 0.075, 0.020, Vector3(0, 0.030, -0.3725),
			Vector3(90, 0, 0), 2, 36)
	GUN_LIB.torus_ring(root, met, 0.0095, 0.0135, Vector3(0, 0.030, -0.342),
			Vector3(90, 0, 0))
	# ⑥ 大型圆柱形消音器（游戏默认形态第二剪影件，长 0.20 几乎与护木 0.23
	#    等长）：尾锁环（骑 QD 座与消音器之间）+ d0.050 粗管（seg40 内衬亮
	#    钢膛）+ 近口接缝环带×2 + 前挡环（sr25 同族件；外观考证件——音效/
	#    火光走普通枪路径，消音机制只认改枪台 sup_provider）
	GUN_LIB.torus_ring(root, met, 0.020, 0.028, Vector3(0, 0.030, -0.425),
			Vector3(90, 0, 0))
	GUN_LIB.tube(root, met, 0.20, 0.050, Vector3(0, 0.030, -0.525),
			Vector3(90, 0, 0), 0.004, 0, stl, 3, 40)
	GUN_LIB.torus_ring(root, met, 0.0235, 0.0255, Vector3(0, 0.030, -0.575),
			Vector3(90, 0, 0), 24, 12)
	GUN_LIB.torus_ring(root, met, 0.0235, 0.0255, Vector3(0, 0.030, -0.597),
			Vector3(90, 0, 0), 24, 12)
	GUN_LIB.torus_ring(root, met, 0.017, 0.0245, Vector3(0, 0.030, -0.618),
			Vector3(90, 0, 0))
	# ③ 侧折叠+可伸缩双功能枪托（第三识别件）：铰链块 + 大颗折叠铰接钮
	#    （横向大径钮头 ⌀32 亮钢——R2 验收「主图/特写都读不出、连接处呈
	#    一体化块状」：⌀26→32 放大 + 近黑金属改亮钢提对比 + 铰链销加粗）
	#    + 右侧释放拨片 + 双段外露伸缩管（R2 验收「伸缩管不可辨」：暗外
	#    套管 ⌀30 + 亮钢内杆 ⌀18——内杆在暗管与暗托体之间外露 ~40mm 读
	#    「伸缩」，seg32 开筒壁厚断面）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.044, 0.050, 0.045),
			Vector3(0, 0.030, 0.130), Vector3.ZERO, 0.002, 12)
	GUN_LIB.barrel(root, stl, 0.056, 0.012, Vector3(0, 0.032, 0.152),
			Vector3(0, 0, 90), 0, 16)
	GUN_LIB.barrel(root, stl, 0.020, 0.032, Vector3(-0.032, 0.032, 0.152),
			Vector3(0, 0, 90), 0, 24)
	GUN_LIB.chamfer_box(root, met, Vector3(0.010, 0.018, 0.022),
			Vector3(0.026, 0.024, 0.150), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.tube(root, met, 0.055, 0.030, Vector3(0, 0.030, 0.178),
			Vector3(90, 0, 0), 0.004, 0, null, 3, 32)
	GUN_LIB.tube(root, stl, 0.052, 0.018, Vector3(0, 0.027, 0.226),
			Vector3(90, 0, 0), 0.003, 0, null, 2, 24)
	# ③ 大三角镂空托体（轻量托）：上杆（微下斜 Rx(4°)——托尾线向抵肩垫
	#    渐降；起点 0.215→0.245 后移让亮钢内杆外露，R2 验收「伸缩管不可辨」）
	#    + 贴腮板（上杆顶另起一层）+ 下斜撑（Rx(30°) 自铰链下后斜插
	#    托底——与上杆围出大三角镂空）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.024, 0.026, 0.12),
			Vector3(0, 0.034, 0.305), Vector3(4, 0, 0), 0.0015, 8)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.040, 0.012, 0.11),
			Vector3(0, 0.052, 0.300), Vector3(4, 0, 0), 0.001, 6)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.018, 0.018, 0.20),
			Vector3(0, -0.004, 0.27), Vector3(30, 0, 0), 0.0015, 8)
	# ③ 托底立板（大三角收尾）+ 托底网格镂空孔×2×2（「网格镂空轻量托」的
	#    孔阵读法，暗板负形）+ 橡胶抵肩垫 + 托底前钩
	GUN_LIB.chamfer_box(root, ply, Vector3(0.036, 0.096, 0.014),
			Vector3(0, 0.0, 0.352), Vector3.ZERO, 0.002, 12)
	for sx in [-1.0, 1.0]:
		var gx := float(sx)
		for i in 2:
			GUN_LIB.chamfer_box(root, met, Vector3(0.002, 0.020, 0.024),
					Vector3(0.0185 * gx, 0.022 - 0.032 * float(i), 0.352),
					Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, rub, Vector3(0.044, 0.092, 0.010),
			Vector3(0, 0.0, 0.364), Vector3.ZERO, 0.0012, 10)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.030, 0.020, 0.028),
			Vector3(0, -0.040, 0.335), Vector3.ZERO, 0.001, 4)
	# ③ 伸缩锁扣钮（外套管上的位置锁定钮——R2 改管后随管心 z 0.192→0.178）
	GUN_LIB.chamfer_box(root, met, Vector3(0.018, 0.010, 0.026),
			Vector3(0.022, 0.012, 0.180), Vector3.ZERO, 0.0008, 3)
	# ⑩ 一体式扳机护圈（底梁 + 前后柱与下机匣连成一体）+ 扳机
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.007, 0.075),
			Vector3(0, -0.062, 0.015), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.030, 0.008),
			Vector3(0, -0.047, -0.020), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.028, 0.008),
			Vector3(0, -0.047, 0.048), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.008, 0.024, 0.008),
			Vector3(0, -0.041, 0.012), Vector3(10, 0, 0), 0.0006, 2)
	# ⑩ 标准 AR 式小握把（后倾 20° 指棱高模握把）：grip() 顶锚=旋转支点，
	#    HOLD_DELTA 精算锚点（见 hd_guns.gd mcxlt 条目：Δ = MK4 基准
	#    (0,-0.022,-0.0018) − 本锚 (0,-0.030,0.075)，AR 式握把与
	#    k416/k437/tenglong/ash12 同锚）
	GUN_LIB.grip(root, ply, 0.090, Vector3(0, -0.030, 0.075), 20.0,
			0.036, 0.05, stl, 3)
	# ⑩ MCX 标志性握把销（握把根横向销轴、两侧露亮钢销头）+ Extension 尾仓
	#    接口（握把底部储仓门板——MCX 系列模块化握把仓，随握把 20° 后倾）
	GUN_LIB.barrel(root, stl, 0.054, 0.008, Vector3(0, -0.042, 0.062),
			Vector3(0, 0, 90), 0, 12)
	GUN_LIB.chamfer_box(root, met, Vector3(0.030, 0.012, 0.034),
			Vector3(0, -0.126, 0.106), Vector3(-20, 0, 0), 0.0008, 3)
	# 背带环×2（护木底中段 + 托底左下，环面 ⊥ X 竖环）
	GUN_LIB.torus_ring(root, stl, 0.004, 0.011, Vector3(0, -0.004, -0.22),
			Vector3(0, 0, 90), 28, 18)
	GUN_LIB.torus_ring(root, stl, 0.004, 0.011,
			Vector3(-0.022, 0.0, 0.335), Vector3(0, 0, 90), 28, 18)
	# ⑦ 30 发 .300 BLK 弧形黑聚合物匣（近似 STANAG 但弧度略大）：独立命名
	#    节点 mag_mcxlt + curved_mag 四段 8.5° 弧弧向前（R2 验收「主图读作
	#    比 STANAG 略直」——7° 提到 8.5° 落验收指定 8-9° 档）；动画匣
	#    show:false 照 k437「匣形由枪身件表达」先例，见 _ar_mag_of
	var mag := Node3D.new()
	mag.name = "mag_mcxlt"
	mag.position = Vector3(0, -0.058, -0.12)   # 随井后移（井匣同 z，见⑦注）
	root.add_child(mag)
	GUN_LIB.curved_mag(mag, ply, Vector3(0.050, 0.180, 0.088), 8.5, 4, 3)
	# ⑦ 两面横向肋条×3（随匣弧逐段转角 0/8.5/17°——肋条比匣身宽 4mm 两面
	#    同时出肋，黑聚合物同色靠几何凸起读影；步进/弧向逐段复刻 curved_mag
	#    的段心算法，k416/k437 匣肋同法）
	var cm_step := 0.180 / 4.0
	var cm_c := Vector3(0, -cm_step * 0.5, 0)
	for i in 3:
		if i > 0:
			var ra := deg_to_rad(8.5 * (float(i) - 0.5))
			cm_c += Vector3(0.0, -cos(ra), -sin(ra)) * cm_step
		GUN_LIB.chamfer_box(mag, ply, Vector3(0.054, 0.007, 0.092),
				cm_c, Vector3(8.5 * float(i), 0, 0), 0.0008, 2)


## AR57 突击步枪（三角洲 S9「回响 Echo」赛季新 AR，现实原型 AR-57 上机匣
## 转换套件——Rhodesian Arms「AR five-seven」：替换 AR-15 上机匣改发
## 5.7×28mm，P90 50 发弹匣自机匣顶部插入、空壳经原弹匣井向下前方抛出）
## 考证特征逐条落件（HDGunLib 高模重建——基线 2271，红线 POLY_MIN["ar57"]；
## 整体布局照 ref_01/02/03 官方渲染 + ref_05/06 真枪照：机匣顶部即长条弹匣
## 盒、护木约占全长一半、顶部弹匣使上轮廓成一条直线——「上供弹无托化」
## 辨识度，全长 ≈0.97 模型尺）：
## ①【识别特征一】P90 式 50 发弹匣从机匣顶部横向插入：mag_ar57 独立命名
##   节点（原点=匣顶中心，弹匣在机匣上方——全枪册唯一顶插匣 AR，下插匣
##   枪 mag 节点 y 全负对照）+ 扁平压低长匣盒（0.056 宽 × 0.038 高 × 0.30
##   长，与机匣等长、截面不挡视线）+ 两面黄铜条（ref_05 半透明弹匣内 5.7
##   弹一排铜壳的读法）+ CAL 5.7×28MM 白刻印两侧（ref_03/ref_06）+ 型号
##   编号短刻 + 匣盖接缝线
## ②【识别特征二】下机匣保留 AR-15/M4 布局：下机匣盒（护圈/握把座一体）
##   + 原 5.56 弹匣井空置（下置井改抛壳通道——井底暗腔板 + 前倾抛壳坡板）
##   + 扳机护圈/弹匣卡笋/快慢机/空仓挂机杆全在位
## ③【识别特征三】抛壳口改位：机匣右侧原抛壳窗封闭盖板（ref_06 右壁无
##   抛壳窗开口——平贴盖板读「封闭」，弹壳走②的原弹匣井向下前方抛出）
## ④ 拉机柄上置后移：机匣顶部后端、弹匣盒之后的尾轨台块上 T 形拉机柄
##   （杆+双翼三件——上机匣改造后从 AR 原后拉位置前移上置；ref_03 顶部
##   后段小型拉机柄块/ref_05 弹匣后方突出柄）
## ⑤ 四面包皮卡汀尼导轨护木（官方裸枪渲染全导轨+梯形散热段，ref_01/02）：
##   高护木方块直通顶轨等高（上轮廓一条直线的载体）+ 左右侧轨基+横齿×4
##   ×2 + 底面轨基+横齿×3 + 侧面梯形散热段×3×2（斜置暗板读梯形）
## ⑥ 前后折叠机械瞄具：前准星直立轨最前端（基座+柱）+ 后照门折叠平贴
##   弹匣盒后方（基座+贴轨放平薄片——真实机瞄为建模件，_finish_gun iron
##   分支跳过兜底机瞄片，同 mcxlt 先例）
## ⑦ 侧折托带贴腮板+外撇托底垫（官方渲染贴腮板折叠托 ref_02 + 海报三角
##   镂空骨架托 ref_01 双特征合一；2026-11-27 R1 验收「素板状斜托缺贴腮板/
##   镂空/托底板外撇」返工：①贴腮板=托上杆顶另起一层的独立凸台（顶面高出
##   上杆 14mm 读「贴腮面」+ 两道搓纹暗条）②镂空=上杆压细抬高 + 下斜撑压
##   细下移，两者侧面净空隙 ≥30mm 围出真三角开孔（旧版上杆底缘与斜撑顶缘
##   相触——侧面读作整块斜板，验收原话「素板状斜托」）③托底板外撇=橡胶垫
##   加宽到比托底立板宽 16mm + 后倾 -18°（旧 -12°），侧后看垫面外张）
## ⑧ AR 式握把带防滑纹（ref_02/07）：18° 略前倾指棱高模握把（AR 式握把
##   角内较直一档——ref_02/07 握把近直），握把顶锚 (0,-0.030,0.075) 与
##   k416/k437/tenglong/ash12/mcxlt 同锚（HOLD_DELTA ±1.5mm 断言同链）
## ⑨ 鸟笼式消焰器（真枪照 3 孔鸟笼，ref_05/06——2026-11-27 R1 验收
##   「只有双节圆柱轮廓无开孔」返工：两侧壁各 3 孔环（an94 排气孔环同语言，
##   torus 孔缘读「圆孔」）+ 两侧纵槽口 + 前挡环）；枪口初速 525m/s 高初速档
## ⑩ 双色分层（2026-11-27 R1 验收「整机单色纯黑无明度/粗糙度区分」返工）：
##   铝合金转换段上机匣=磷化深灰钢（m14steel #3A3D40，比聚合物亮一档+
##   高粗糙 0.95 读金属机匣）/ 黑聚合物护木/托/握把/弹匣=polymer 压暗哑光
##   （#121315 rough 0.85）/ 近黑金属轨/枪管/控件 + 亮钢小件 + 白刻印——
##   官方渲染同构双色（ref_02 上机匣灰黑金属 vs 下机匣/托聚合物黑）
static func _ar_ar57(mats: Dictionary, root: Node3D) -> void:
	var ply: StandardMaterial3D = mats["polymer"]   # ⑩ 黑聚合物（护木/下机匣/托/握把/弹匣）
	var rcv: StandardMaterial3D = mats["m14steel"]  # ⑩ 磷化深灰钢（转换段上机匣——铝合金件提亮分层）
	var met: StandardMaterial3D = mats["dark"]      # ⑩ 近黑金属（轨/枪管/控件/负形板）
	var stl: StandardMaterial3D = mats["steel"]     # ⑩ 亮钢小件（拉机柄翼/扳机/销/背带环/孔环）
	var rub: StandardMaterial3D = mats["m14dark"]   # ⑩ 哑光黑橡胶（托底垫）
	var mrk: StandardMaterial3D = mats["kmark"]     # ① 白刻印（CAL 5.7×28MM + 型号编号）
	var bkl: StandardMaterial3D = mats["bakelite"]  # ① 黄铜条（半透明匣内 5.7 弹铜壳读法）
	# ② AR-57 转换段上机匣（s16 高分段圆角，顶面 0.079 为顶匣嵌入面）——
	#    ⑩ 铝合金转换段用磷化深灰钢提亮（对照聚合物黑护木/托/握把分层）
	GUN_LIB.chamfer_box(root, rcv, Vector3(0.056, 0.078, 0.22),
			Vector3(0, 0.040, -0.010), Vector3.ZERO, 0.003, 16)
	# ② 下机匣（AR-15 布局：护圈/握把座一体，聚合物黑——原 AR-15 下机匣
	#    常见聚合物/阳极铝二选一，本模取黑聚合物压哑光与上机匣分层）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.050, 0.048, 0.18),
			Vector3(0, -0.018, 0.030), Vector3.ZERO, 0.0025, 16)
	# ② 尾接托块（下机匣尾 → 托铰链块衔接，端面互埋 7mm 无悬缝）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.046, 0.052, 0.05),
			Vector3(0, 0.028, 0.138), Vector3.ZERO, 0.002, 12)
	# ② 原 5.56 弹匣井空置改抛壳通道（下置井：井顶 -0.036 嵌入下机匣底
	#    -0.042 防悬空——MCX-LT 匣井悬空教训：井/匣同源对齐）+ 井底暗腔板
	#    （弹壳出口暗读）+ 前倾抛壳坡板（「向下前方抛出」的坡面提示）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.052, 0.055, 0.085),
			Vector3(0, -0.0635, -0.115), Vector3.ZERO, 0.002, 12)
	GUN_LIB.chamfer_box(root, met, Vector3(0.056, 0.006, 0.089),
			Vector3(0, -0.0925, -0.115), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.048, 0.036, 0.008),
			Vector3(0, -0.072, -0.160), Vector3(-18, 0, 0), 0.0008, 3)
	# ② AR 标准控件：空仓挂机杆（右）/ 快慢机（右）/ 弹匣卡笋钮（右）
	GUN_LIB.chamfer_box(root, stl, Vector3(0.006, 0.012, 0.024),
			Vector3(0.0285, -0.008, -0.075), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.004, 0.012, 0.028),
			Vector3(0.027, 0.002, 0.055), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, met, Vector3(0.006, 0.010, 0.014),
			Vector3(0.028, -0.030, -0.105), Vector3.ZERO, 0.0006, 2)
	# ③ 机匣右侧原抛壳窗封闭盖板（ref_06 右壁无抛壳窗开口——平贴暗板读
	#    「封闭」，抛壳改道②的原弹匣井）
	GUN_LIB.chamfer_box(root, met, Vector3(0.004, 0.024, 0.065),
			Vector3(0.0295, 0.032, -0.020), Vector3.ZERO, 0.0008, 3)
	# ⑤ 全长皮卡汀尼顶轨（四面包皮导轨的顶面：单根轨基自护木前 z -0.4225
	#    直通机匣尾台块 z +0.1125，弹匣盒顶从轨基底嵌入 9mm——「弹匣盒与
	#    机匣等长、上轮廓一条直线」轨走匣顶）+ 连续楔齿×9
	GUN_LIB.chamfer_box(root, met, Vector3(0.028, 0.012, 0.535),
			Vector3(0, 0.114, -0.155), Vector3.ZERO, 0.0015, 14)
	for i in 9:
		GUN_LIB.chamfer_box(root, met, Vector3(0.031, 0.006, 0.016),
				Vector3(0, 0.123, -0.40 + 0.06125 * float(i)), Vector3.ZERO,
				0.0012, 5)
	# ④ 机匣顶部后端尾轨台块（弹匣盒 +0.09 之后补齐轨面高度到机匣尾——
	#    拉机柄/折叠照门的搭载台）+ T 形拉机柄（杆+双翼三件，弹匣盒之后）
	GUN_LIB.chamfer_box(root, met, Vector3(0.030, 0.030, 0.05),
			Vector3(0, 0.094, 0.115), Vector3.ZERO, 0.0012, 12)
	GUN_LIB.chamfer_box(root, met, Vector3(0.03, 0.007, 0.018),
			Vector3(0, 0.1125, 0.128), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.012, 0.006, 0.012),
			Vector3(-0.017, 0.1125, 0.128), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.012, 0.006, 0.012),
			Vector3(0.017, 0.1125, 0.128), Vector3.ZERO, 0.0008, 3)
	# ⑥ 后照门折叠平贴弹匣盒后方（基座 + 贴轨放平薄片——折叠态，ref_05
	#    弹匣后方平贴觇孔板）
	GUN_LIB.chamfer_box(root, met, Vector3(0.020, 0.010, 0.024),
			Vector3(0, 0.113, 0.100), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.006, 0.028),
			Vector3(0, 0.119, 0.106), Vector3.ZERO, 0.0006, 2)
	# ⑥ 前准星直立导轨最前端（基座 + 柱——ref_02 官方渲染前端准照）
	GUN_LIB.chamfer_box(root, met, Vector3(0.020, 0.010, 0.026),
			Vector3(0, 0.125, -0.410), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.004, 0.014, 0.006),
			Vector3(0, 0.136, -0.410), Vector3.ZERO, 0.0006, 2)
	# ① P90 式 50 发顶部横插弹匣（独立命名节点 mag_ar57：原点=匣顶中心
	#    (0,0.117,-0.06)——匣在机匣上方=第一识别特征的节点级断言锚；主匣
	#    扁平压低 0.038 高，与机匣等长 0.30，前端越过机匣前缘伸到护木接缝
	#    （ref_03 顶匣前伸形态），顶面嵌入轨基底 9mm 无浮缝）
	var mag := Node3D.new()
	mag.name = "mag_ar57"
	mag.position = Vector3(0, 0.117, -0.06)
	root.add_child(mag)
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.056, 0.038, 0.30),
			Vector3(0, -0.019, 0), Vector3.ZERO, 0.003, 12)
	# ① 两面黄铜条（ref_05 半透明弹匣内 5.7 弹一排铜壳——弹匣侧壁中上带
	#    铜色观察条，bakelite 铜棕读「余弹」）
	GUN_LIB.chamfer_box(mag, bkl, Vector3(0.003, 0.007, 0.27),
			Vector3(-0.0285, -0.032, 0), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(mag, bkl, Vector3(0.003, 0.007, 0.27),
			Vector3(0.0285, -0.032, 0), Vector3.ZERO, 0.0006, 2)
	# ① CAL 5.7×28MM 白色铭文条两侧（ref_03 改装大图/ref_06 真枪同位置；
	#    2026-11-27 R1 验收「口径铭文不可辨——加白色铭文条」返工：细短刻印
	#    条改 0.12 长通条 + Label3D 真实字形「CAL 5.7×28MM」叠条面（mark_label
	#    透明贴花 opaque pre-pass，两侧各自正向；真字形字高 ~19mm 特写可读，
	#    贴花本体不进顶点账）；底条用近黑金属凹带——白字落在浅灰底条上无
	#    反差（复拍实测白条糊字），ref_06 真枪即黑底白字）
	GUN_LIB.chamfer_box(mag, met, Vector3(0.002, 0.006, 0.12),
			Vector3(-0.0285, -0.017, -0.04), Vector3.ZERO, 0.0005, 2)
	GUN_LIB.chamfer_box(mag, met, Vector3(0.002, 0.006, 0.12),
			Vector3(0.0285, -0.017, -0.04), Vector3.ZERO, 0.0005, 2)
	GUN_LIB.mark_label(mag, "CAL 5.7×28MM",
			Vector3(-0.0297, -0.0165, -0.04), Vector3(0, -90, 0))
	GUN_LIB.mark_label(mag, "CAL 5.7×28MM",
			Vector3(0.0297, -0.0165, -0.04), Vector3(0, 90, 0))
	# ① 型号编号短刻（左侧铭文条下第二行——旧版 z -0.155 悬出匣前缘 14mm
	#    的浮空 chip 随本次铭文返工收进匣内）
	GUN_LIB.chamfer_box(mag, mrk, Vector3(0.002, 0.004, 0.018),
			Vector3(-0.0285, -0.028, -0.115), Vector3.ZERO, 0.0005, 2)
	# ① 匣盖接缝线×2（P90 式顶匣的上下盖合缝，紧贴铜条下缘读分层）
	GUN_LIB.chamfer_box(mag, met, Vector3(0.003, 0.034, 0.005),
			Vector3(-0.0285, -0.019, -0.145), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(mag, met, Vector3(0.003, 0.034, 0.005),
			Vector3(0.0285, -0.019, -0.145), Vector3.ZERO, 0.0006, 2)
	# ⑤ 四面包皮卡汀尼导轨护木（高护木方块直通顶轨等高——「护木约占全长
	#    一半、顶部弹匣使上轮廓成一条直线」的载体，s16 高分段；0.34 长包
	#    住枪管全裸露段之前的护木段）+ 左右侧轨基 + 底面轨基
	GUN_LIB.chamfer_box(root, ply, Vector3(0.052, 0.100, 0.34),
			Vector3(0, 0.058, -0.29), Vector3.ZERO, 0.003, 16)
	for sx in [-1.0, 1.0]:
		var fx := float(sx)
		GUN_LIB.chamfer_box(root, met, Vector3(0.006, 0.024, 0.30),
				Vector3(0.029 * fx, 0.082, -0.29), Vector3.ZERO, 0.0008, 4)
		for i in 4:
			GUN_LIB.chamfer_box(root, met, Vector3(0.005, 0.020, 0.016),
					Vector3(0.0325 * fx, 0.082, -0.40 + 0.058 * float(i)),
					Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, met, Vector3(0.024, 0.006, 0.30),
			Vector3(0, 0.005, -0.29), Vector3.ZERO, 0.0008, 4)
	for i in 3:
		GUN_LIB.chamfer_box(root, met, Vector3(0.020, 0.005, 0.014),
				Vector3(0, 0.002, -0.395 + 0.075 * float(i)), Vector3.ZERO,
				0.0006, 2)
	# ⑤ 侧面梯形散热段×3×2（斜置暗板 Rx(8°) 读「梯形散热」——官方裸枪
	#    渲染 ref_01/02 导轨下的梯形段，负形暗板微凸面同 an94/ash12 语言）
	for sx in [-1.0, 1.0]:
		var hx := float(sx)
		for i in 3:
			GUN_LIB.chamfer_box(root, met, Vector3(0.004, 0.026, 0.045),
					Vector3(0.0265 * hx, 0.038, -0.38 + 0.09 * float(i)),
					Vector3(8, 0, 0), 0.0008, 3)
	# ⑨ 裸露枪管段（36 段高分段 + 螺纹环×2 紧贴消焰器后）+ 鸟笼式消焰器：
	#    开筒内衬亮钢膛 + 两侧纵槽口 + 侧壁 3 孔环×2（R1 验收「只有双节圆柱
	#    轮廓无开孔」返工——ref_05/06 真枪照鸟笼侧面圆孔排：每侧 3 孔沿笼身
	#    纵向均布，torus 孔缘沿 X 穿壁读「圆孔」，an94 排气孔环同语言）+
	#    前挡环
	GUN_LIB.barrel(root, met, 0.12, 0.022, Vector3(0, 0.043, -0.52),
			Vector3(90, 0, 0), 2, 36)
	GUN_LIB.tube(root, met, 0.055, 0.026, Vector3(0, 0.043, -0.6075),
			Vector3(90, 0, 0), 0.003, 0, stl, 3, 32)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.004, 0.034),
			Vector3(-0.012, 0.043, -0.6075), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.004, 0.034),
			Vector3(0.012, 0.043, -0.6075), Vector3.ZERO, 0.0006, 3)
	for hx in [-1.0, 1.0]:
		var hfx := float(hx)
		for i in 3:
			GUN_LIB.torus_ring(root, stl, 0.0026, 0.0050,
					Vector3(0.0130 * hfx, 0.043, -0.594 - 0.0135 * float(i)),
					Vector3(0, 0, 90), 24, 12)
	GUN_LIB.torus_ring(root, stl, 0.012, 0.017, Vector3(0, 0.043, -0.632),
			Vector3(90, 0, 0))
	# ⑦ 侧折托（铰链块 + 铰接销轴 X 向贯穿 + 端钮 torus + 右释放拨片 +
	#    伸缩锁扣钮——「侧折托」折叠机构三件）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.044, 0.050, 0.045),
			Vector3(0, 0.028, 0.155), Vector3.ZERO, 0.002, 12)
	GUN_LIB.barrel(root, stl, 0.056, 0.012, Vector3(0, 0.032, 0.158),
			Vector3(0, 0, 90), 0, 16)
	GUN_LIB.torus_ring(root, stl, 0.008, 0.013, Vector3(-0.031, 0.032, 0.158),
			Vector3(0, 0, 90))
	GUN_LIB.chamfer_box(root, met, Vector3(0.010, 0.018, 0.022),
			Vector3(0.026, 0.024, 0.150), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.018, 0.010, 0.026),
			Vector3(0.024, 0.006, 0.175), Vector3.ZERO, 0.0008, 3)
	# ⑦ 骨架托体（真三角镂空 + 独立贴腮凸台，R1 验收「素板状斜托」返工）：
	#    上杆（压细 0.020 抬高 y 0.044——托尾线 Rx(3°) 微降）+ 下斜撑（压细
	#    0.014 下移 Rx(28°) 自铰链下后斜插托底——前入铰链块、中段与上杆底缘
	#    净空 ≥30mm、尾端落托底立板下角，围出真三角开孔，ref_01 海报骨架托）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.024, 0.020, 0.15),
			Vector3(0, 0.044, 0.245), Vector3(3, 0, 0), 0.0015, 6)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.014, 0.014, 0.20),
			Vector3(0, -0.006, 0.245), Vector3(28, 0, 0), 0.0012, 6)
	# ⑦ 贴腮板凸台（上杆顶另起一层：顶面高出上杆 14mm 读「贴腮面」+ 顶面
	#    两道搓纹暗条——R1 验收「缺贴腮板」返工）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.042, 0.012, 0.085),
			Vector3(0, 0.062, 0.268), Vector3(3, 0, 0), 0.0012, 6)
	GUN_LIB.chamfer_box(root, met, Vector3(0.030, 0.002, 0.005),
			Vector3(0, 0.0692, 0.248), Vector3(3, 0, 0), 0.0004, 2)
	GUN_LIB.chamfer_box(root, met, Vector3(0.030, 0.002, 0.005),
			Vector3(0, 0.0692, 0.285), Vector3(3, 0, 0), 0.0004, 2)
	# ⑦ 托底立板（大三角收尾，加高到与托上杆顶线相接）+ 橡胶托底垫
	#    （Rx(-18°) + 加宽 16mm——「托底板外撇」R1 验收返工：比立板宽出的
	#    垫缘侧后看外张）+ 托底前钩
	GUN_LIB.chamfer_box(root, ply, Vector3(0.036, 0.116, 0.014),
			Vector3(0, 0.005, 0.318), Vector3.ZERO, 0.002, 12)
	GUN_LIB.chamfer_box(root, rub, Vector3(0.052, 0.104, 0.010),
			Vector3(0, -0.008, 0.330), Vector3(-18, 0, 0), 0.0012, 10)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.030, 0.020, 0.028),
			Vector3(0, -0.042, 0.298), Vector3.ZERO, 0.001, 4)
	# ⑧ AR 式握把（防滑纹指棱高模件，18° 略前倾——ref_02/07 近直握把角）：
	#    grip() 顶锚=旋转支点，HOLD_DELTA 精算锚点（见 hd_guns.gd ar57 条目：
	#    Δ = MK4 基准 (0,-0.022,-0.0018) − 本锚 (0,-0.030,0.075)，AR 式握把
	#    与 k416/k437/tenglong/ash12/mcxlt 同锚）
	GUN_LIB.grip(root, ply, 0.090, Vector3(0, -0.030, 0.075), 18.0,
			0.036, 0.05, stl, 3)
	# ② 一体式扳机护圈（底梁 + 前后柱与下机匣连成一体）+ 扳机
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.007, 0.075),
			Vector3(0, -0.062, 0.015), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.030, 0.008),
			Vector3(0, -0.047, -0.020), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, met, Vector3(0.012, 0.028, 0.008),
			Vector3(0, -0.047, 0.048), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.008, 0.024, 0.008),
			Vector3(0, -0.041, 0.012), Vector3(10, 0, 0), 0.0006, 2)
	# 背带环×2（护木底中段 + 托底左下，环面 ⊥ X 竖环）
	GUN_LIB.torus_ring(root, stl, 0.004, 0.011, Vector3(0, -0.006, -0.24),
			Vector3(0, 0, 90), 28, 18)
	GUN_LIB.torus_ring(root, stl, 0.004, 0.011,
			Vector3(-0.022, -0.004, 0.298), Vector3(0, 0, 90), 28, 18)

## ===== MK47 突击步枪（CMMG Mutant 系混血，7.62×39mm，三角洲 S6 在册）=====
## R34 重建版（2026-12-06）：hd_gun_ar.gd 曾被误清空为 0 字节，本函数自
## HEAD blob 恢复 19 枪后按 R33 影棚终态参数 + R34 判官清单逐件重建——
## ①一体成型：上机匣底 -0.006 与下机匣顶 0.009 重叠搭接、托底板 pad 前
##   缘 0.368 嵌托体尾 0.386 搭接 18mm，任意侧视机位无背景透缝（R34 一票
##   否决项修复落件）
## ②★尾段：托体 0.276@0.248 前伸包裹缓冲管托段、上缘 0.106 与轨基顶
##   0.105 齐平、托底 -15° 斜切楔形垫
## ③★弹匣：R34 匣宽 0.055→0.047 收薄 15%、浅嵌线横筋 5 条 + 纵棱 2×5
## ④★导轨：楔齿 26→52 条加密一倍，步距 0.0135、齿高 0.004（seg8 密排）
## ⑤AK 大拨杆快慢机七件（右机匣后上方桨柄圆头，probe lever 机位对准）
## ⑥AK 斜切消焰器：端面盘 Rx65 斜切 + 两侧泄槽（R31 三环已拆不复活）
## ⑦握把 38° AK 后掠角 + 侧面板/凸点 2×3×2/横纹/背脊弧板/底帽
## ⑧三处连坐锚：弹匣井 @(0,-0.034,-0.055) Rx14 / mag_mk47 节点
##   @(0,-0.034,-0.060) Rx12 / hd_guns._ar_mag_of 手锚 (0,-0.115,-0.133)
## 识别特征（features img_01/img_04）：AK 弯匣 + AR 上机匣/护木/托混血
## 三段一条侧视线；大弧度长弯弹匣（总包络 28° 弧向前）；平直贯通顶轨。
## 顶点账（虚拟口径 盒×24+柱×57）：162 盒 + 11 柱 → POLY_BASE 4515
## （R32 版 4401 只增；运行时以 HDGunLib.count_vertices 实测 ≥ POLY_MIN
## 40104 为准——52 齿 seg8 + 双主匣 seg20 实测远超红线）
static func _ar_mk47(mats: Dictionary, root: Node3D) -> void:
	# 条6（R40）全枪哑光：三材质运行时副本调粗糙度/降镜面（只影响
	#    mk47 实例——不污染 _ar_mats 全枪册共享材质；机匣保留微金属）
	var gmt: StandardMaterial3D = mats["dark"].duplicate()
	gmt.roughness = 0.88
	gmt.metallic_specular = 0.28
	var ply: StandardMaterial3D = mats["polymer"].duplicate()
	ply.roughness = 0.92
	ply.metallic_specular = 0.12
	var stl: StandardMaterial3D = mats["steel"].duplicate()
	stl.roughness = 0.55
	stl.metallic_specular = 0.30
	# ① 机匣堆叠（上下重叠搭接：上底 -0.006 / 下顶 0.009 重叠 15mm）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.038, 0.100, 0.260),
			Vector3(0, 0.044, -0.028), Vector3.ZERO, 0.010, 20)
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.036, 0.030, 0.19),
			Vector3(0, -0.006, 0.02), Vector3.ZERO, 0.003, 20)
	# 上下机匣分割线（接缝亮钢细线，y 0.010 落在重叠带正中）
	GUN_LIB.chamfer_box(root, stl, Vector3(0.053, 0.002, 0.185),
			Vector3(0, 0.010, -0.025), Vector3.ZERO, 0.0006, 6)
	# 机匣-托过渡尾接块（顶 0.095 与上机匣顶 0.094 齐平，前嵌下机匣尾）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.040, 0.084, 0.05),
			Vector3(0, 0.053, 0.105), Vector3.ZERO, 0.003, 8)
	# ④ 平直贯通顶轨（★③：轨基 -0.67..0.09 一条直线）+ 楔齿 52 条
	#    （R34 加密一倍：步距 0.0135、齿高 0.004、seg8 密排——R28 口径）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.024, 0.011, 0.76),
			Vector3(0, 0.0995, -0.29), Vector3.ZERO, 0.002, 8)
	for k in 52:
		GUN_LIB.chamfer_box(root, gmt, Vector3(0.026, 0.004, 0.018),
				Vector3(0, 0.106, -0.646 + 0.0135 * float(k)),
				Vector3.ZERO, 0.0006, 8)
	# ⑤ 右机匣控件带：抛壳口亮钢框 + 内凹暗槽 + 黄铜挡壳板 + 弹匣卡笋
	#    （x 随 R31 机匣收薄 0.038 同步贴壁——R29 旧值 0.024 悬空已修正）
	GUN_LIB.chamfer_box(root, stl, Vector3(0.005, 0.030, 0.066),
			Vector3(0.0205, 0.040, -0.095), Vector3.ZERO, 0.0008, 4)
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.003, 0.020, 0.052),
			Vector3(0.020, 0.040, -0.095), Vector3.ZERO, 0.0006, 4)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.008, 0.024, 0.024),
			Vector3(0.0225, 0.028, -0.052), Vector3.ZERO, 0.0008, 4)
	# 条6 哑光黑统一（R36）：弹匣卡笋亮银→近黑
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.006, 0.014, 0.024),
			Vector3(0.0205, -0.016, -0.055), Vector3.ZERO, 0.0008, 4)
	# 机匣两侧贴片钢条（R29 语言，x ±0.0205 贴 0.038 壁——修正悬空）
	GUN_LIB.chamfer_box(root, stl, Vector3(0.003, 0.020, 0.084),
			Vector3(0.0205, 0.062, -0.03), Vector3.ZERO, 0.0006, 4)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.003, 0.020, 0.084),
			Vector3(-0.0205, 0.062, -0.03), Vector3.ZERO, 0.0006, 4)
	# 白铭底条 ×2 + Label3D 铭文（features ⑫：机匣左右白色小字；y 0.024
	# 快慢机带上方——probe mark 机位同带）
	GUN_LIB.chamfer_box(root, stl, Vector3(0.002, 0.005, 0.035),
			Vector3(0.020, 0.024, -0.020), Vector3.ZERO, 0.0005, 2)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.002, 0.005, 0.035),
			Vector3(-0.020, 0.024, -0.020), Vector3.ZERO, 0.0005, 2)
	# 条8（R35）：钢印化——字号 0.00024→0.00014、降亮灰白、移到机匣
	#    后段贴近抛壳窗（z -0.020→-0.055）
	# 条6（R39）铭文可读化：改枪名短句 MK47 MUTANT 7.62x39、字号
	#    0.00014→0.00016（影棚远距可读）
	GUN_LIB.mark_label(root, "MK47 MUTANT 7.62x39",
			Vector3(0.0207, 0.024, -0.055),
			Vector3(0, 90, 0), 0.00016, Color(0.78, 0.78, 0.80))
	GUN_LIB.mark_label(root, "MK47 MUTANT 7.62x39",
			Vector3(-0.0207, 0.024, -0.055),
			Vector3(0, -90, 0), 0.00016, Color(0.78, 0.78, 0.80))
	# AR 拉机柄（T 形：杆 + 双翼——R37 前移 0.048 避让后移照门、y
	#    0.1085 浮齿顶嵌 3.5mm）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.034, 0.008, 0.020),
			Vector3(0, 0.1085, 0.048), Vector3.ZERO, 0.0015, 4)
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.014, 0.007, 0.014),
			Vector3(0.019, 0.1085, 0.048), Vector3.ZERO, 0.0012, 4)
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.014, 0.007, 0.014),
			Vector3(-0.019, 0.1085, 0.048), Vector3.ZERO, 0.0012, 4)
	# ③ 前准星（R31 单塔）——条6（R37）瞄具组哑光黑 stl→gmt（img_01
	#    近全黑单色；柱顶高光消除）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.030, 0.014, 0.036),
			Vector3(0, 0.109, -0.605), Vector3.ZERO, 0.002, 6)
	# ★3 开口式护圈（R36）：双耳加高加厚 + 顶横梁——环形护圈开口式
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.007, 0.044, 0.009),
			Vector3(0.0115, 0.133, -0.605), Vector3.ZERO, 0.0008, 4)
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.007, 0.044, 0.009),
			Vector3(-0.0115, 0.133, -0.605), Vector3.ZERO, 0.0008, 4)
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.030, 0.006, 0.010),
			Vector3(0, 0.153, -0.605), Vector3.ZERO, 0.0008, 4)
	# 条7（R39）准星改细柱（img_01 细柱式）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.004, 0.048, 0.006),
			Vector3(0, 0.137, -0.605), Vector3.ZERO, 0.0006, 4)
	# ★3 后照门后移（R37）：z 0.055→0.085 机匣尾端近托颈（img_01 位
	#    置口径）；基座 y 0.105→0.103 垫机匣盖顶（后段出轨基托机匣）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.034, 0.016, 0.052),
			Vector3(0, 0.103, 0.085), Vector3.ZERO, 0.002, 6)
	# ★3（R38）座片形照门：立板加宽加高成座片 0.020x0.040、觇孔环
	#    加大 0.008/0.0035、护翼随立板加宽——与准星座呼应
	# 条7（R39）照门改薄板翻起式（R38 座片判过厚——本轮薄板口径）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.016, 0.042, 0.006),
			Vector3(0, 0.123, 0.085), Vector3.ZERO, 0.0008, 4)
	# 立板双护翼（随薄板收窄）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.003, 0.024, 0.008),
			Vector3(0.011, 0.132, 0.085), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.003, 0.024, 0.008),
			Vector3(-0.011, 0.132, 0.085), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.torus_ring(root, gmt, 0.008, 0.0035, Vector3(0, 0.139, 0.085),
			Vector3(90, 0, 0), 24, 12)
	# ⑧ 连坐锚 1：弹匣井（前倾 14° 浅喉井体 + 喇叭口沿 + 两侧包边 +
	#    井底扩出卡铁座——下机匣一体外露弹匣座，features ⑨）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.050, 0.034, 0.09),
			Vector3(0, -0.034, -0.055), Vector3(14, 0, 0), 0.002, 8)
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.060, 0.010, 0.104),
			Vector3(0, -0.030, -0.055), Vector3(14, 0, 0), 0.0015, 8)
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.004, 0.038, 0.098),
			Vector3(0.0265, -0.038, -0.055), Vector3(14, 0, 0), 0.001, 6)
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.004, 0.038, 0.098),
			Vector3(-0.0265, -0.038, -0.055), Vector3(14, 0, 0), 0.001, 6)
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.064, 0.024, 0.034),
			Vector3(0, -0.057, -0.102), Vector3(14, 0, 0), 0.002, 8)
	# ⑤ AK 大拨杆快慢机七件（右壁凸出 x 0.029——轴环/水平段/22° 斜段/
	#    杆尾下落卡铁/拇指垫/桨柄圆头 + 左壁行程槽；probe lever 机位）
	GUN_LIB.chamfer_box(root, stl, Vector3(0.002, 0.006, 0.075),
			Vector3(0.0195, 0.002, 0.052), Vector3.ZERO, 0.0005, 2)
	GUN_LIB.torus_ring(root, stl, 0.008, 0.004, Vector3(0.026, 0.004, 0.015),
			Vector3(0, 0, 90), 24, 12)
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.006, 0.020, 0.056),
			Vector3(0.029, 0.003, 0.038), Vector3.ZERO, 0.0008, 4)
	# 条4（R41）AK 长拨杆：斜段+桥合并为一根长杆（轴环后上方斜上
	#    28° 到桨柄——img_05 AK 式长柄剪影）
	GUN_LIB.chamfer_box(root, stl, Vector3(0.006, 0.014, 0.090),
			Vector3(0.029, 0.000, 0.090), Vector3(28, 0, 0), 0.0008, 4)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.007, 0.020, 0.016),
			Vector3(0.029, -0.008, 0.068), Vector3.ZERO, 0.0008, 4)
	GUN_LIB.torus_ring(root, stl, 0.014, 0.0075, Vector3(0.029, 0.002, 0.128),
			Vector3(0, 0, 90), 28, 14)
	# 一体式扳机护圈（底梁 + 前后柱与下机匣连成一体）+ 扳机
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.012, 0.007, 0.075),
			Vector3(0, -0.048, 0.015), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.012, 0.026, 0.008),
			Vector3(0, -0.032, -0.020), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.012, 0.028, 0.008),
			Vector3(0, -0.032, 0.048), Vector3.ZERO, 0.0008, 3)
	# 条6 哑光黑统一（R36）：扳机亮银→近黑
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.008, 0.024, 0.008),
			Vector3(0, -0.034, 0.012), Vector3(10, 0, 0), 0.0006, 2)
	# ⑦+条4 AR 式握把（R36）：38° 后掠角保留（grip_hold 命名锚——
	#    HOLD_DELTA 断言对齐点）+ 平滑侧板/细握持纹×4/背脊弧板/底帽——
	#    去粗横肋与凸点（AK 感来源，img_01/img_04 为 AR 平滑侧板）
	GUN_LIB.grip(root, ply, 0.112, Vector3(0, -0.030, 0.075), 38.0,
			0.030, 0.05, stl, 4)
	var gp: Node3D = root.get_node("grip_hold")
	GUN_LIB.chamfer_box(gp, ply, Vector3(0.004, 0.056, 0.066),
			Vector3(0.0155, -0.052, 0.004), Vector3.ZERO, 0.001, 4)
	GUN_LIB.chamfer_box(gp, ply, Vector3(0.004, 0.056, 0.066),
			Vector3(-0.0155, -0.052, 0.004), Vector3.ZERO, 0.001, 4)
	for r in 4:
		GUN_LIB.chamfer_box(gp, ply, Vector3(0.024, 0.003, 0.005),
				Vector3(0, -0.040 - 0.017 * float(r), 0.024),
				Vector3.ZERO, 0.0004, 2)
	GUN_LIB.chamfer_box(gp, ply, Vector3(0.036, 0.028, 0.024),
			Vector3(0, -0.014, -0.018), Vector3(14, 0, 0), 0.002, 4)
	GUN_LIB.chamfer_box(gp, ply, Vector3(0.034, 0.022, 0.020),
			Vector3(0, -0.048, -0.014), Vector3(22, 0, 0), 0.002, 4)
	GUN_LIB.chamfer_box(gp, ply, Vector3(0.032, 0.010, 0.044),
			Vector3(0, -0.1075, 0.006), Vector3(16, 0, 0), 0.0015, 4)
	GUN_LIB.chamfer_box(gp, ply, Vector3(0.026, 0.003, 0.005),
			Vector3(0, -0.101, 0.023), Vector3.ZERO, 0.0004, 2)
	GUN_LIB.chamfer_box(gp, ply, Vector3(0.026, 0.003, 0.005),
			Vector3(0, -0.104, 0.023), Vector3.ZERO, 0.0004, 2)
	# ★1 AR 伸缩托（R37 拉长收薄）：上带平顶压平至 0.104（≤轨基顶
	#    0.105——与机匣盖同一线）+ 托段 0.246→0.280 拉长（托占比
	#    21.5%→23.6%≈参考 22%）+ 托底板 0.080→0.062 收薄 + 保留管下
	#    三角镂空窗（缓冲管穿窗）
	GUN_LIB.tube(root, gmt, 0.17, 0.030, Vector3(0, 0.082, 0.21),
			Vector3(90, 0, 0), 0.004, 0, null, 4, 24)
	# 条5（R39）删缓冲管锁环（判官「机匣后下外凸灰色吊环」——img_01
	#    裸枪无此件，缓冲管裸段直接可见）
	# ★1（R41）托管语言重做：删宽上带（判官「上下方盒堆叠」来源）
	#    ——缓冲管 0.030 裸管即托上缘主管（img_01 细长托管）+ 细托颈
	#    板连机匣-尾块（顶 0.105 与机匣盖齐平），托=管+颈+尾块+底缘
	#    斜切+大镂空窗=细长框架托
	GUN_LIB.chamfer_box(root, ply, Vector3(0.028, 0.020, 0.180),
			Vector3(0, 0.0950, 0.200), Vector3.ZERO, 0.003, 8)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.040, 0.052, 0.060),
			Vector3(0, 0.070, 0.141), Vector3.ZERO, 0.004, 8)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.040, 0.074, 0.098),
			Vector3(0, 0.069, 0.319), Vector3.ZERO, 0.005, 10)
	# 尾缘上收楔（Rx-22——托尾斜削面）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.040, 0.074, 0.022),
			Vector3(0, 0.072, 0.376), Vector3(-22, 0, 0), 0.004, 8)
	# ★2（R39）删独立斜撑杆（判官误读骨架托）——底缘斜切改尾块前
	#    面下部斜切楔（嵌尾块体内成面，非独立杆）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.040, 0.030, 0.048),
			Vector3(0, 0.049, 0.290), Vector3(-20, 0, 0), 0.003, 6)
	# 镂空窗前后竖框（嵌前腿尾面/尾块前面各 3~6mm——框条语言）
	for sz in [0.172, 0.272]:
		GUN_LIB.chamfer_box(root, ply, Vector3(0.003, 0.036, 0.008),
				Vector3(0.0215, 0.060, float(sz)), Vector3.ZERO, 0.0008, 2)
		GUN_LIB.chamfer_box(root, ply, Vector3(0.003, 0.036, 0.008),
				Vector3(-0.0215, 0.060, float(sz)), Vector3.ZERO, 0.0008, 2)
	# 尾块贴壁减重浅槽 ×2 + 上带下缘浅槽 ×2 + 前腿加强筋 ×2 + 斜杆线
	for sx2 in [-1, 1]:
		GUN_LIB.chamfer_box(root, gmt, Vector3(0.003, 0.030, 0.050),
				Vector3(0.0215 * float(sx2), 0.052, 0.330),
				Vector3.ZERO, 0.0006, 2)
		GUN_LIB.chamfer_box(root, ply, Vector3(0.004, 0.010, 0.052),
				Vector3(0.0215 * float(sx2), 0.049, 0.141),
				Vector3.ZERO, 0.0008, 2)

	# ★2（R39）调节孔一列三对（尾块侧贴壁暗板）+ 壁刻槽
	for sz in [0.290, 0.318, 0.344]:
		GUN_LIB.chamfer_box(root, gmt, Vector3(0.003, 0.018, 0.026),
				Vector3(0.0215, 0.066, float(sz)), Vector3.ZERO, 0.0008, 2)
		GUN_LIB.chamfer_box(root, gmt, Vector3(0.003, 0.016, 0.022),
				Vector3(-0.0215, 0.066, float(sz)), Vector3.ZERO, 0.0008, 2)
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.002, 0.004, 0.036),
			Vector3(0.0215, 0.070, 0.310), Vector3.ZERO, 0.0005, 2)
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.002, 0.004, 0.036),
			Vector3(-0.0215, 0.070, 0.310), Vector3.ZERO, 0.0005, 2)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.042, 0.006, 0.104),
			Vector3(0, 0.1065, 0.300), Vector3.ZERO, 0.0015, 6)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.042, 0.010, 0.090),
			Vector3(0, 0.1025, 0.295), Vector3(-12, 0, 0), 0.002, 6)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.042, 0.008, 0.060),
			Vector3(0, 0.0965, 0.260), Vector3(-24, 0, 0), 0.002, 4)
	# 托底板缓冲垫斜面加大（R38：厚 0.016、Rx-18）——前缘 0.354 嵌
	# 尾块/后楔搭接 34mm（一票否决修复保持：任意侧视无透缝）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.044, 0.062, 0.012),
			Vector3(0, 0.072, 0.362), Vector3(-18, 0, 0), 0.002, 10)
	# ②+条6 方形 M-LOK 铝护木（R35 截面收窄 0.044x0.056→0.038x0.049
	#    约 -14%/-12%——img_01 护木明显细于机匣；条1 前段拉回一半：长
	#    0.510→0.532 前缘 -0.668→-0.690 裸管 1.6cm；减重孔改圆角长条
	#    ch0.005 + 下缘通长散热筋 ×2）
	# ★3（R39）护木顶面抬平 y 0.066→0.0695（顶 0.094=机匣盖顶——
	#    侧视顶线一条直线无台阶；全部随动件 +0.0035）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.049, 0.532),
			Vector3(0, 0.0695, -0.424), Vector3.ZERO, 0.006, 12)
	# 条1（R40）img_01 两排语言：上排大椭圆孔 ×3（圆角 ch0.008）+
	#    下排小孔 ×6（错位短槽）——替代三排贯通槽
	for i in 3:
		GUN_LIB.chamfer_box(root, gmt, Vector3(0.048, 0.020, 0.075),
				Vector3(0, 0.0805, -0.610 + 0.105 * float(i)),
				Vector3.ZERO, 0.008, 4)
		GUN_LIB.chamfer_box(root, ply, Vector3(0.036, 0.016, 0.062),
				Vector3(0, 0.0805, -0.610 + 0.105 * float(i)),
				Vector3.ZERO, 0.006, 4)
	for i in 6:
		GUN_LIB.chamfer_box(root, gmt, Vector3(0.048, 0.008, 0.030),
				Vector3(0, 0.0525, -0.645 + 0.077 * float(i)),
				Vector3.ZERO, 0.004, 2)
		GUN_LIB.chamfer_box(root, ply, Vector3(0.036, 0.005, 0.024),
				Vector3(0, 0.0525, -0.645 + 0.077 * float(i)),
				Vector3.ZERO, 0.003, 2)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.003, 0.004, 0.44),
			Vector3(0.0195, 0.0415, -0.405), Vector3.ZERO, 0.0005, 2)
	GUN_LIB.chamfer_box(root, stl, Vector3(0.003, 0.004, 0.44),
			Vector3(-0.0195, 0.0415, -0.405), Vector3.ZERO, 0.0005, 2)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.004, 0.005, 0.46),
			Vector3(0.0195, 0.0475, -0.405), Vector3.ZERO, 0.0008, 2)
	GUN_LIB.chamfer_box(root, ply, Vector3(0.004, 0.005, 0.46),
			Vector3(-0.0195, 0.0475, -0.405), Vector3.ZERO, 0.0008, 2)
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.024, 0.006, 0.46),
			Vector3(0, 0.044, -0.396), Vector3.ZERO, 0.0015, 6)
	for i in 3:
		GUN_LIB.chamfer_box(root, gmt, Vector3(0.020, 0.005, 0.014),
				Vector3(0, 0.039, -0.531 + 0.12 * float(i)),
				Vector3.ZERO, 0.0006, 2)
		GUN_LIB.chamfer_box(root, gmt, Vector3(0.003, 0.006, 0.040),
				Vector3(0.0115, 0.044, -0.556 + 0.105 * float(i)),
				Vector3.ZERO, 0.0005, 2)
		GUN_LIB.chamfer_box(root, gmt, Vector3(0.003, 0.006, 0.040),
				Vector3(-0.0115, 0.044, -0.556 + 0.105 * float(i)),
				Vector3.ZERO, 0.0005, 2)
	# ⑥ 枪管组（R33 枪口组随护木加长前移 18mm）：短裸管 + AK 斜切消焰
	#    器 + 端面盘 Rx65 斜切 + 两侧泄槽（R31 三环已拆——不再复活）
	GUN_LIB.barrel(root, gmt, 0.06, 0.021, Vector3(0, 0.043, -0.676),
			Vector3(90, 0, 0), 0, 16)
	# 条6（R38）消焰筒再加长 0.090→0.110、斜切角 Rx55→Rx50 更陡——
	#    img_04 左端长斜切消焰器
	# 条6（R41）斜切筒再加长 0.125→0.135（R39 影棚后判官仍嫌短——
	#    img_01 长斜切筒语言）
	GUN_LIB.tube(root, gmt, 0.135, 0.026, Vector3(0, 0.043, -0.7535),
			Vector3(90, 0, 0), 0.005, 0, null, 4, 20)
	GUN_LIB.barrel(root, gmt, 0.030, 0.028, Vector3(0, 0.043, -0.826),
			Vector3(45, 0, 0), 0, 16)
	GUN_LIB.barrel(root, stl, 0.046, 0.004, Vector3(0.0148, 0.043, -0.762),
			Vector3(90, 0, 0), 0, 8)
	GUN_LIB.barrel(root, stl, 0.046, 0.004, Vector3(-0.0148, 0.043, -0.762),
			Vector3(90, 0, 0), 0, 8)
	# 背带环 ×2（护木底中段竖环嵌护木底 5mm + 托尾左侧——环面 ⊥ X）
	GUN_LIB.torus_ring(root, stl, 0.004, 0.011, Vector3(0, 0.0395, -0.26),
			Vector3(0, 0, 90), 24, 12)
	GUN_LIB.torus_ring(root, stl, 0.004, 0.011,
			Vector3(-0.026, 0.048, 0.348), Vector3(0, 0, 90), 24, 12)
	# ⑧ 连坐锚 2+3：★大弧度长弯弹匣（mag_mk47 独立命名节点，前倾 12°
	#    + curved_mag 五段 7° 弧弧向前总包络 28° + 匣底封板）——R34 匣
	#    宽 0.055→0.047 收薄 15%（features ②：弯曲半径全突击步枪前列）
	var mag := Node3D.new()
	mag.name = "mag_mk47"
	mag.position = Vector3(0, -0.034, -0.060)
	mag.rotation_degrees = Vector3(12, 0, 0)
	root.add_child(mag)
	# 条2 平滑大弧（R35）：curved_mag 5 段 7°→9 段 3.5°——分段台阶折
	#    线加密一倍消块状棱角（总包络 28° 弧向前不变，img_01 连续平滑
	#    大弧）；★2（R37）分段密度 9→13 段（折角 2.2° 近连续弧——消
	#    段块阶梯感）+ 横筋改细凸条 0.049x0.0015（等宽细筋 img_01）；
	#    匣长 0.180/匣深 0.068 保持（R36 口径）
	# ★2（R40）匣长再加 22%：0.205→0.250、前倾弯率加大（折角
	#    1.9→2.4°×13=31.2° 包络——img_01 大弧长弯全枪最抢眼下半轮廓；
	#    匣底下探至握把底缘约 2 倍落差）
	GUN_LIB.curved_mag(mag, ply, Vector3(0.047, 0.250, 0.068), 2.4, 14, 4)
	var cm_step := 0.250 / 14.0
	for k in 5:
		var si := 3 * k                       # 段 0/3/6/9/12
		var a := deg_to_rad(2.4 * float(si))
		var d := cm_step * (float(si) + 0.5)
		GUN_LIB.chamfer_box(mag, ply, Vector3(0.049, 0.0015, 0.072),
				Vector3(0, -d * cos(a), -d * sin(a)),
				Vector3(2.4 * float(si), 0, 0), 0.0005, 2)
	for sx in [-1, 1]:
		for k in 5:
			var si2 := 3 * k
			var a2 := deg_to_rad(2.4 * float(si2))
			var d2 := cm_step * (float(si2) + 0.5)
			GUN_LIB.chamfer_box(mag, ply, Vector3(0.003, 0.048, 0.066),
					Vector3(0.0255 * float(sx), -d2 * cos(a2),
							-d2 * sin(a2)),
					Vector3(2.4 * float(si2), 0, 0), 0.0006, 2)
		# ★2（R41）交叉格：竖筋 ×4/侧（横筋段间——XP/Mutant 匣纹）
		for k2 in 4:
			var si3 := 3 * k2 + 1          # 段 1/4/7/10
			var a3 := deg_to_rad(2.4 * float(si3))
			var d3 := cm_step * (float(si3) + 0.5)
			GUN_LIB.chamfer_box(mag, ply, Vector3(0.004, 0.020, 0.062),
					Vector3(0.0255 * float(sx), -d3 * cos(a3),
							-d3 * sin(a3)),
					Vector3(2.4 * float(si3), 0, 0), 0.0005, 2)

## ===== KC17 突击步枪（AM-17 血统紧凑型，5.45×39mm，三角洲 S5「破壁」在册）=====
## 首建版（2026-12-24）：全部几何自本函数连贯起建（不往模板枪上贴补丁件）。
## 造型按 out/ref_gun/kc17/img_01.png（1200×600 官方物品渲染·枪口朝左 = 几何上的左侧视；
## img_02 弹匣刻度 10/15/20/25/30 正读，图未镜像）逐段量取：
## 像素→米 k = 0.90/1157（全枪长 0.90m）、枪口 −Z、枪膛轴 y 0.0124；轮廓用
## 「模型剪影 vs 参考 alpha」逐行逐列对位（R2 后漏 0.86% / 多 1.34%，残差为 1–3px 边线）。
## ①机匣：大平面方形机匣（宽 0.048）+ 下段 + 底后斜角 + 顶后斜面两段 + 顶后角填芯
##   + 前上盖块；左侧面（img 所见面，R2 更正）：拉机柄槽板、拉机柄（轴座/杆/圆头
##   旋钮）、内凹长方面板、螺钉、枪托释放钮、小铭牌、贯通大轴销；右侧面（参考图
##   未见）：抛壳窗 + 同形快慢机 D 形座/大拨片
## ②贯通皮卡汀尼导轨：轨基长 0.481（护木前帽 → 机匣尾）+ 37 楔齿，齿距 0.0114
## ③快慢机（R2 更正到 img 所见的左侧面）：拇指拨片 + D 形座（平顶条 + 下半圆盘 +
##   两下角圆角）+ 轴座圆台 + 白色保险图标/保险标 + 两处红框标（kred）；右侧面只留
##   同形 D 形座 + 大拨片（无标记）
## ④一体式聚合物护木（真镂空）：上/中/下三道通板 + 4 对侧壁肋 = 上下两排各 3 个
##   通槽；上排槽顶内沿暗檐 ×3×2（挂进上板）、上排槽端部内填块 ×3、前/中段内芯
##   （按 img 行扫窗位定透光段）；前帽 + 前上斜切两段
## ⑤短枪管 + 鸟笼消焰器（筒 + 口环 + 侧长槽板）+ 后定位环筒（上凸耳/台阶、下挂耳）
## ⑥折叠机械瞄具：准星座/斜坡/后平台/护耳/准星柱/铰接销；照门座梯形（芯 + 前后
##   斜边）/护耳/缺口底梁/座销
## ⑦弹匣井：井体（井心 (0,-0.00825,-0.0950)）+ 前斜壁
## ⑧扳机护圈组：前板/底梁/后扬段/后立柱/销 + 弯刀扳机两段 + 下小拨杆
## ⑨手枪握把：GUN_LIB.grip（= grip_hold 命名锚，顶锚 (0,-0.0338,0.0458)、后倾 25°）
##   + 上前块 + 后背板三段 + 底沿薄填板 + 后跟圆角 + 侧面板 + 指槽细棱
## ⑩套管式枪托：螺纹环筒 + 螺纹环 ×3 + 套管 + 前块/前中块 + 下沿前段折线贴板 +
##   托板（大平板）+ 底凹带芯（内缩 2mm 暗带，右段下延到 y_img 254，x 1079→1121
##   留通光窗）+ 前横沿 + 斜撑（外缘板/内侧加厚/陡缘板/下尖块）+ 分缝槽底 ×2 +
##   后斜块（陡缘板/芯 ×3/外缘板/内侧加厚）+ 后下块/浅凹/尾段/竖缝填芯 + 侧面
##   K 形凸棱 ×5 + 小螺钉 + 竖槽 + 托底板 + 底面短筋 + 铰接轴/轴环 + 同色铭牌
## ⑪AK 式前弯 30 发弹匣：mag_kc17 命名节点 @(0,-0.0194,-0.1126) Rx8.64，10 段
##   倒角盒沿弧线下行（段步 0.019、每段折角 2.5° 累进到 22.5°）+ 下部 6 件塑形 +
##   匣底前圆棱 + 两侧面横向通肋 ×4×2 + 前后两列方格凸面 ×5×2 + 余弹刻度 10~30 ×5×2
## 看图修订（2026-12-25 影棚九机位 + 实机三帧复核；只动材质、握把底三小件与机匣接缝
##   填条，不动整体比例/连坐锚）：
##   · 影棚顶灯下首版钢件（roughness 0.55 / specular 0.30）反成白点白条，img 里是黑件：
##     照门/准星护耳·柱·梁、扳机、螺钉、托侧铭牌底条、机匣小铭牌底条全改哑光深灰
##     gmt；销钉/铰接轴/轴环/托释放钮/快慢机轴心改哑光磷化钢 pin（roughness 0.62 /
##     specular 0.14——深色带一点柔和高光）；握把指槽细棱与 GUN_LIB.grip 指棱（ridge_mat
##     = null）改聚合物同色——img 指槽为暗槽不发亮（别的枪习惯传 stl 提亮，本枪照 img）。
##   · 薄贴板被顶灯照成凸起亮条：抛壳窗槽板、拉机柄轴孔盘、内凹面板（首版在右面，R2
##     改到左面）、护木上排槽顶暗檐、消焰器侧长槽板改凹槽黑 rec（近黑 + 极低镜面 +
##     自发光压到 0.08——影棚顶灯下不反成亮条，靶场暗处也读作凹面）；托体分缝暗线
##     （首版位置/角度都没对上 img，R2 撤掉换成真分缝槽）。
##   · 机匣上段底倒角与下段顶倒角叠出一条 4.75mm 高的 V 形槽，槽下壁朝上外，顶灯下沿
##     机匣两侧读成一条亮线（img 机匣侧面 y_img 236–252 无此线）：左右各加一条接缝
##     填条（内半埋进上下段盒体 2.7~3.4mm，外表面比机匣侧面凸 0.2mm）。
##   · 握把底：撤「底掌心段平底 / 底帽 / 底后斜掌跟」三件（近摄里读成握把底部的独立
##     凸块 + 亮边），只留贴 img 底沿的 6mm 薄填板 + 后跟小圆盘，各自嵌进 grip 底板
##     与后背板下段端头（嵌入余量 2.1~4.3mm）。
##   · 机匣左刻印改中灰、机匣小铭牌刻字缩小（首版整片发白、字过大）。
## R2 看图修订（2026-12-25 第 1 轮验收返工；只动几何，比例/连坐锚不变）：
##   · 左右更正：img_01/02/04/07 全是枪口朝左视图 = 左侧面。首版把拇指快慢机/SA·红标/
##     内凹面板/拉机柄/托释放钮/小铭牌放在右侧面、左侧面放燕尾导轨座和大白字——镜像
##     错位。现全部改到左侧面；右侧面只留同形 D 形座 + AK 式大拨片与抛壳窗；燕尾导轨座、左刻印
##     大白字撤掉。标记照 img：白色保险图标 + 两处红框标（kred 红，内嵌 rec 暗芯留 1.2mm
##     红边），不再用橙块/白字。
##   · 弹匣侧面：首版是光板。现两侧面各加 4 道横向通肋（沿匣弧逐段跟弧）+ 前后两列
##     各 5 格方格凸面（行位 36/70/104/138/172mm 弧长），方格上印灰白余弹数字 10~30。
##   · 枪托下沿：首版「托体盒一通到底 + 几块盒子拼下沿 + 中段小悬块」，cu_rear_quarter 里
##     沿托体下沿漏出一串等距 1px 白点（同宽贴板与托体共面、接缝倒角互切出透光细缝）。
##     现按 img alpha 行扫/列扫 + 行亮度 + 7× 放大重排：托板下是比两侧面各内缩 2mm 的
##     整条暗带（rec），暗带整条托住下方各件的接缝；前横沿（x 937→1028）→ 斜撑（左缘
##     46° 斜线一条板定边、右缘 50° 陡线、下探尖）→ 2mm 分缝槽（带 30mm 宽槽底）→ 后斜块
##     （顶 y_img 254，左下斜线一条板定边）；x 1079→1121 行 248→254 留 alpha 实测的通光窗，
##     斜撑尖右侧行 294→303 留通光缝。各件顶面伸进暗带 ≥1.5mm、彼此互搭 ≥1.6mm。
##     后斜块侧面照 img 加 K 形凸棱 ×5、小螺钉、竖槽。
##   · 铭文：托侧「KC-17」铭牌底条与机匣小铭牌改成与本体同色、只凸 0.2mm，刻字缩成
##     暗灰/灰白小字（首版是凸起 1mm 的浅灰条 + 白字）。
## 三处连坐锚（同源对齐）：弹匣井心 (0,-0.00825,-0.0950) / mag_kc17 节点
##   @(0,-0.0194,-0.1126) Rx8.64（匣顶面隐入井体 8.7~20.1mm）/ hd_guns._ar_mag_of
##   手锚 (0,-0.0230,-0.1160)（= 握持点 (0,-0.1257,-0.1387)·GUN_SCALE −
##   HAND_GRIP_OFF，握持点取匣身中段、匣轴面上）
## 咬合：全枪 270 个展开件互相嵌套成单一连通体（无悬浮件；贴板嵌入主件
##   余量 ≥0.5mm——自检口径），相邻件不留侧开缝。
## 顶点账（虚拟口径 盒×24 + 柱/环×57）：238 盒 + 32 柱/环 → POLY_BASE 7536
##   （含 GUN_LIB.grip 内部 5 盒；Label3D 贴花不入账）；运行时以
##   HDGunLib.count_vertices 实测 ≥ POLY_MIN 60288 为准（按件公式预估 67432）。
static func _ar_kc17(mats: Dictionary, root: Node3D) -> void:
	# ---- 材质：枪身金属件哑光深灰 / 聚合物低高光 / 销钉哑光磷化钢（看图修订：首版钢件 roughness
	#      0.55 + specular 0.30 在影棚顶灯下反成白点白条，img 里销钉是深色带一点柔和高光）----
	var gmt: StandardMaterial3D = mats["dark"].duplicate()
	gmt.roughness = 0.88
	gmt.metallic_specular = 0.28
	var ply: StandardMaterial3D = mats["polymer"].duplicate()
	ply.roughness = 0.92
	ply.metallic_specular = 0.12
	var pin: StandardMaterial3D = mats["steel"].duplicate()
	pin.roughness = 0.62
	pin.metallic_specular = 0.14
	# 凹槽黑：槽/缝/内凹面板专用——近黑 + 极低镜面，影棚顶灯下读作「凹进去的暗面」而不反成亮条
	var rec: StandardMaterial3D = mats["dark"].duplicate()
	rec.albedo_color = Color(0.016, 0.017, 0.02)
	rec.roughness = 0.97
	rec.metallic_specular = 0.04
	rec.emission_energy_multiplier = 0.08
	var mrk: StandardMaterial3D = mats["kmark"]
	# 标记红：快慢机两处红框标专用（img 是暗红描边小图标；首版借电木橙读成橙块，R2 改真红）
	var kred: StandardMaterial3D = mats["bakelite"].duplicate()
	kred.albedo_color = Color(0.42, 0.055, 0.065)
	kred.emission = Color(0.30, 0.04, 0.05)
	# 护圈黑：扳机护圈组专用——细杆小件倒角面多、朝上的面在靶场顶灯下读成浅灰杆
	# （主会话复核实机腰射图实锤：护圈前板/底梁中灰，机匣近黑；img 护圈与机匣同黑）
	var tgm: StandardMaterial3D = mats["dark"].duplicate()
	tgm.albedo_color = Color(0.022, 0.022, 0.024)
	tgm.roughness = 0.96
	tgm.metallic_specular = 0.05

	# 弹匣命名锚节点（merge_unibody 会把它重建成空节点，局部变换原样保留）：
	#   Rx 8.64° = 匣体入井倾角；第 0 段顶面（局部 y +0.006）前上角落在
	#   (y -0.00785, z -0.1487)、后上角 (y -0.01927, z -0.0735)，都在弹匣井体 W2
	#   （井心 (0, -0.00825, -0.0950)，y -0.028~0.0115 / z -0.150~-0.040 / x ±0.022）内——
	#   匣顶隐入井内 8.7~20.1mm，不悬空。
	var mag := Node3D.new()
	mag.name = "mag_kc17"
	mag.position = Vector3(0, -0.0194, -0.1126)
	mag.rotation_degrees = Vector3(8.64, 0, 0)
	root.add_child(mag)

	# ==== ① 机匣：大平面方形机匣 + 下段 + 尾块 + 顶后/底后斜面 + 左侧面（img 枪口朝左视图所见面）：拉机柄槽/拉机柄/内凹面板/螺钉/托释放钮/小铭牌 + 贯通大轴销 ====
	# 机匣主体（上段）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.048, 0.0705, 0.3141), Vector3(0, 0.0271, -0.0651), Vector3(0, 0, 0), 0.004, 20)
	# 机匣下段（弹匣段底沿 y_img 260）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.048, 0.0184, 0.2933), Vector3(0, -0.0151, -0.0577), Vector3(0, 0, 0), 0.003, 12)
	# 机匣上下段接缝填条（左右；填掉上段底倒角与下段顶倒角间的 V 形槽——影棚里读成一条亮线，img 机匣侧面无此线；外表面比机匣侧面凸 0.2mm，两端各缩 3mm）
	for sx in [-1, 1]:
		GUN_LIB.chamfer_box(root, gmt, Vector3(0.0042, 0.0052, 0.2873), Vector3(0.0221 * float(sx), -0.0066, -0.0577), Vector3(0, 0, 0), 0.0002, 3)
	# 下沿低带（握把/护圈段底沿 y_img 273）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.048, 0.0126, 0.22694), Vector3(0, -0.0277, -0.03653), Vector3(0, 0, 0), 0.002, 12)
	# 机匣前下小台阶唇（y_img 263）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.048, 0.005, 0.0072), Vector3(0, -0.0245, -0.19687), Vector3(0, 0, 0), 0.001, 6)
	# 机匣下前角斜楔（护木下沿 y_img 240.5 → 机匣底沿 263.5）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.048, 0.01, 0.03541), Vector3(0, -0.01359, -0.2121), Vector3(37.47618, 0, 0), 0.003, 8)
	# 机匣尾块（套管枪托接口）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.048, 0.0524, 0.0432), Vector3(0, 0.0181, 0.1016), Vector3(0, 0, 0), 0.003, 12)
	# 机匣顶后斜面（上段，y_img 136→154）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.048, 0.012, 0.02951), Vector3(0, 0.06112, 0.09171), Vector3(40.60129, 0, 0), 0.002, 8)
	# 机匣顶后斜面（下段，y_img 154→172）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.048, 0.012, 0.03862), Vector3(0, 0.04634, 0.11465), Vector3(27.21611, 0, 0), 0.002, 8)
	# 顶后斜面下填块（焊住斜面板翼下楔形缝）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.048, 0.012, 0.0115), Vector3(0, 0.0664, 0.0837), Vector3(0, 0, 0), 0.0015, 6)
	# 机匣顶后角填芯（img x 765→782.5 y 160→174；填住机匣后立面/尾块顶/斜面板底面之间的楔形侧开缝）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.048, 0.01089, 0.01361), Vector3(0, 0.04857, 0.09347), Vector3(0, 0, 0), 0.0008, 4)
	# 机匣底后斜角（y_img 262→239.5）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.048, 0.012, 0.03971), Vector3(0, -0.01158, 0.08647), Vector3(-33.49518, 0, 0), 0.002, 8)
	# 机匣前上盖块（护木/机匣交界铰接盖）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.0492, 0.014, 0.0529), Vector3(0, 0.0338, -0.1973), Vector3(0, 0, 0), 0.003, 8)
	# 机匣左上侧细长拉机柄槽板（左侧面，紧贴导轨下沿；凹槽黑——读作凹槽不反光）
	GUN_LIB.chamfer_box(root, rec, Vector3(0.003, 0.0082, 0.1525), Vector3(-0.0235, 0.0522, -0.1288), Vector3(0, 0, 0), 0.0005, 4)
	# 拉机柄轴座（带孔圆盘；左侧面）
	GUN_LIB.barrel(root, gmt, 0.008, 0.0112, Vector3(-0.025, 0.0448, -0.1947), Vector3(0, 0, 90), 0, 24)
	# 拉机柄轴孔（轴座面黑盘；凹槽黑）
	GUN_LIB.barrel(root, rec, 0.0086, 0.005, Vector3(-0.025, 0.0448, -0.1947), Vector3(0, 0, 90), 0, 16)
	# 拉机柄杆（自轴座斜向后下；左侧面）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.006, 0.042, 0.0065), Vector3(-0.0265, 0.03495, -0.18205), Vector3(-52.1, 0, 0), 0.0015, 6)
	# 拉机柄圆头旋钮（左侧面）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.011, 0.0117, 0.0136), Vector3(-0.029, 0.0251, -0.1694), Vector3(0, 0, 0), 0.004, 6)
	# 机匣前下大轴销（贯穿，两端各露 1mm）
	GUN_LIB.barrel(root, pin, 0.0504, 0.0125, Vector3(0, -0.0067, -0.1864), Vector3(0, 0, 90), 0, 24)
	# 机匣左侧内凹长方面板（左侧面，img (465–650,228–257)；暗板；凹槽黑——读作内凹）
	GUN_LIB.chamfer_box(root, rec, Vector3(0.003, 0.0216, 0.142), Vector3(-0.0235, -0.0092, -0.0765), Vector3(0, 0, 0), 0.0005, 4)
	# 左面板后端小螺钉（哑光深灰，不抢眼）
	GUN_LIB.barrel(root, gmt, 0.005, 0.0047, Vector3(-0.0245, -0.0122, -0.0425), Vector3(0, 0, 90), 0, 12)
	# 左后上圆钮（枪托释放钮）
	GUN_LIB.barrel(root, pin, 0.006, 0.0109, Vector3(-0.0245, 0.0159, 0.0789), Vector3(0, 0, 90), 0, 20)
	# 机匣右侧抛壳窗（右侧面，参考图未见；按实枪方位置于导轨下/拉机柄座后/快慢机座上；凹槽黑——读作开窗）
	GUN_LIB.chamfer_box(root, rec, Vector3(0.0024, 0.02, 0.052), Vector3(0.0235, 0.0385, -0.125), Vector3(0, 0, 0), 0.0004, 3)
	# 左后上小铭牌底板（与机匣同色、只凸 0.2mm——img 为同色压印小字）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.0024, 0.00622, 0.03111), Vector3(-0.023, 0.0292, 0.09017), Vector3(0, 0, 0), 0.0004, 3)
	# 左后上小铭牌刻字（灰白小字）
	GUN_LIB.mark_label(root, "KC-17 C80017", Vector3(-0.0245, 0.0292, 0.09017), Vector3(0, -90, 0), 0.00006, Color(0.56, 0.57, 0.59))

	# ==== ② 贯通皮卡汀尼导轨：轨基 + 37 楔齿（齿距 0.0114） ====
	# 贯通皮卡汀尼轨基（y_img 140 一条直线）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.024, 0.01275, 0.481), Vector3(0, 0.06473, -0.1515), Vector3(0, 0, 0), 0.0015, 12)
	# 轨楔齿 ×37（步距 0.0114 = img 齿距 14.7px）
	for k in 37:
		GUN_LIB.chamfer_box(root, gmt, Vector3(0.026, 0.0048, 0.0078), Vector3(0, 0.07035, -0.3317 + 0.0114 * float(k)), Vector3(0, 0, 0), 0.0005, 6)

	# ==== ③ 快慢机：左侧面（img 枪口朝左视图所见面）D 形座（平顶条 + 下半圆 + 两下角圆角）+ 拇指拨片 + 轴座圆台 + 轴座白色保险标 + 白色保险图标 + 两处红框标；右侧面参考图未见，只保留同形 AK 大拨片（无标记） ====
	# 快慢机 D 形座平顶条（img x 659.5→724.5、y 220.5→234.5；左右各一）
	# 快慢机 D 形座下半圆盘（圆心 img (692.25,234.5)、径 0.0412、底下沿 y 261；左右各一）
	# 快慢机 D 形座下角圆角·前角（img (663.2,234.2)；左右各一）
	# 快慢机 D 形座下角圆角·后角（img (721.3,234.2)；左右各一）
	# 快慢机拇指拨片（img x 659.5→678、y 222.3→234.3；左右各一）
	# 快慢机拨片轴座圆台（img 圆心 (688.5,230.3) 径 0.0172；左右各一）
	for sx in [-1, 1]:
		GUN_LIB.chamfer_box(root, gmt, Vector3(0.005, 0.01089, 0.05056), Vector3(0.0245 * float(sx), 0.0015, 0.02988), Vector3(0, 0, 0), 0.0012, 6)
		GUN_LIB.barrel(root, gmt, 0.005, 0.0412, Vector3(0.0245 * float(sx), -0.00394, 0.03008), Vector3(0, 0, 90), 0, 32)
		GUN_LIB.barrel(root, gmt, 0.005, 0.0068, Vector3(0.0245 * float(sx), -0.00371, 0.00748), Vector3(0, 0, 90), 0, 12)
		GUN_LIB.barrel(root, gmt, 0.005, 0.0068, Vector3(0.0245 * float(sx), -0.00371, 0.05268), Vector3(0, 0, 90), 0, 12)
		GUN_LIB.chamfer_box(root, gmt, Vector3(0.006, 0.00933, 0.01439), Vector3(0.0275 * float(sx), 0.00088, 0.0118), Vector3(0, 0, 0), 0.0018, 6)
		GUN_LIB.barrel(root, gmt, 0.006, 0.0172, Vector3(0.0275 * float(sx), -0.00067, 0.02716), Vector3(0, 0, 90), 0, 24)
	# 轴座上的白色保险标（img (691–695.5,225.3–229.7)；小白块贴在轴座圆台外表面）
	GUN_LIB.chamfer_box(root, mrk, Vector3(0.003, 0.00342, 0.0035), Vector3(-0.03, 0.0015, 0.03086), Vector3(0, 0, 0), 0.0003, 3)
	# 白色保险图标（img (654–665,211–218)）
	GUN_LIB.chamfer_box(root, mrk, Vector3(0.003, 0.00545, 0.00856), Vector3(-0.0235, 0.01162, 0.0046), Vector3(0, 0, 0), 0.0003, 3)
	# 白色保险图标内暗纹
	GUN_LIB.chamfer_box(root, rec, Vector3(0.003, 0.0012, 0.00545), Vector3(-0.024, 0.01162, 0.0046), Vector3(0, 0, 0), 0.0002, 3)
	# 红框标 1 红底（img (689–699,211–218)）
	GUN_LIB.chamfer_box(root, kred, Vector3(0.003, 0.00545, 0.00778), Vector3(-0.0235, 0.01162, 0.03144), Vector3(0, 0, 0), 0.0003, 3)
	# 红框标 1 内暗芯（留 1.2mm 红边）
	GUN_LIB.chamfer_box(root, rec, Vector3(0.003, 0.00311, 0.00467), Vector3(-0.024, 0.01162, 0.03144), Vector3(0, 0, 0), 0.0002, 3)
	# 红框标 2 红底（img (710–725,211–217.5)）
	GUN_LIB.chamfer_box(root, kred, Vector3(0.003, 0.00506, 0.01167), Vector3(-0.0235, 0.01181, 0.04972), Vector3(0, 0, 0), 0.0003, 3)
	# 红框标 2 内暗芯（留 1.2mm 红边）
	GUN_LIB.chamfer_box(root, rec, Vector3(0.003, 0.00272, 0.00856), Vector3(-0.024, 0.01181, 0.04972), Vector3(0, 0, 0), 0.0002, 3)

	# ==== ④ 一体式聚合物护木（真镂空：上/中/下三道通板 + 侧壁肋 + 上排槽顶内沿暗檐 + 内芯；前帽/前上斜切） ====
	# 护木上板（上排槽顶 → 护木顶；槽为真镂空）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.046, 0.02621, 0.19202), Vector3(0, 0.04689, -0.30816), Vector3(0, 0, 0), 0.004, 20)
	# 护木中板（上排槽底 → 下排槽顶）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.046, 0.01867, 0.19202), Vector3(0, 0.01667, -0.30816), Vector3(0, 0, 0), 0.003, 16)
	# 护木下板（下排槽底 → 护木底）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.046, 0.00949, 0.19202), Vector3(0, -0.00425, -0.30816), Vector3(0, 0, 0), 0.002, 12)
	# 护木侧壁前肋（左右成对——真镂空双排长槽的槽壁）
	# 护木侧壁槽间肋 1（左右成对——真镂空双排长槽的槽壁）
	# 护木侧壁槽间肋 2（左右成对——真镂空双排长槽的槽壁）
	# 护木侧壁后肋（左右成对——真镂空双排长槽的槽壁）
	# 上排槽 1/3 顶内沿暗檐（挂进护木上板底面 2.3mm、下探 3.9mm、外表面内缩 2mm——img 上排槽上半 186–191 不透光；凹槽黑）
	# 上排槽 2/3 顶内沿暗檐（挂进护木上板底面 2.3mm、下探 3.9mm、外表面内缩 2mm——img 上排槽上半 186–191 不透光；凹槽黑）
	# 上排槽 3/3 顶内沿暗檐（挂进护木上板底面 2.3mm、下探 3.9mm、外表面内缩 2mm——img 上排槽上半 186–191 不透光；凹槽黑）
	for sx in [-1, 1]:
		GUN_LIB.chamfer_box(root, ply, Vector3(0.005, 0.04356, 0.01195), Vector3(0.0205 * float(sx), 0.01278, -0.38903), Vector3(0, 0, 0), 0.0015, 6)
		GUN_LIB.chamfer_box(root, ply, Vector3(0.005, 0.04356, 0.0109), Vector3(0.0205 * float(sx), 0.01278, -0.34315), Vector3(0, 0, 0), 0.0015, 6)
		GUN_LIB.chamfer_box(root, ply, Vector3(0.005, 0.04356, 0.0116), Vector3(0.0205 * float(sx), 0.01278, -0.2883), Vector3(0, 0, 0), 0.0015, 6)
		GUN_LIB.chamfer_box(root, ply, Vector3(0.005, 0.04356, 0.02865), Vector3(0.0205 * float(sx), 0.01278, -0.22537), Vector3(0, 0, 0), 0.0015, 6)
		GUN_LIB.chamfer_box(root, rec, Vector3(0.003, 0.00622, 0.03845), Vector3(0.0195 * float(sx), 0.03301, -0.36583), Vector3(0, 0, 0), 0.0004, 3)
		GUN_LIB.chamfer_box(root, rec, Vector3(0.003, 0.00622, 0.0476), Vector3(0.0195 * float(sx), 0.03301, -0.3159), Vector3(0, 0, 0), 0.0004, 3)
		GUN_LIB.chamfer_box(root, rec, Vector3(0.003, 0.00622, 0.0468), Vector3(0.0195 * float(sx), 0.03301, -0.2611), Vector3(0, 0, 0), 0.0004, 3)
	# 护木前帽（前脸 x_img 131）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.046, 0.056, 0.01556), Vector3(0, 0.0198, -0.39873), Vector3(0, 0, 0), 0.006, 12)
	# 护木前段内芯（前排槽整段 + 中排槽左 18px 不透光——img y 192/226 行窗）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.0356, 0.0404, 0.06745), Vector3(0, 0.013, -0.36127), Vector3(0, 0, 0), 0.002, 8)
	# 护木中段内芯（后排槽左 18px 不透光）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.0356, 0.0404, 0.00856), Vector3(0, 0.013, -0.27854), Vector3(0, 0, 0), 0.002, 6)
	# 上排槽前排槽前端内填块（img 上排槽窗比下排槽短——上/下板各咬 1.2mm）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.0356, 0.01011, 0.00428), Vector3(0, 0.0299, -0.32658), Vector3(0, 0, 0), 0.0005, 3)
	# 上排槽中排槽前端内填块（img 上排槽窗比下排槽短——上/下板各咬 1.2mm）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.0356, 0.01011, 0.00622), Vector3(0, 0.0299, -0.27232), Vector3(0, 0, 0), 0.0005, 3)
	# 上排槽后排槽后端内填块（img 上排槽窗比下排槽短——上/下板各咬 1.2mm）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.0356, 0.01011, 0.0035), Vector3(0, 0.0299, -0.24023), Vector3(0, 0, 0), 0.0005, 3)
	# 护木前上斜切板（缓段，x_img 134→152）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.046, 0.01, 0.02699), Vector3(0, 0.06258, -0.39379), Vector3(-42.51045, 0, 0), 0.001, 8)
	# 护木前上角圆角板（陡段，x_img 131.5→134.2）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.046, 0.008, 0.01433), Vector3(0, 0.05397, -0.40115), Vector3(-78.26692, 0, 0), 0.001, 6)
	# 护木上侧细棱线（左右）
	for sx in [-1, 1]:
		GUN_LIB.chamfer_box(root, gmt, Vector3(0.003, 0.004, 0.18), Vector3(0.0225 * float(sx), 0.0517, -0.3047), Vector3(0, 0, 0), 0.0004, 4)

	# ==== ⑤ 枪管组：短枪管 + 鸟笼消焰器（筒 + 侧长槽板 + 口环）+ 后定位环筒 + 上凸耳/台阶 + 下挂耳 ====
	# 枪管（无螺纹环——原厂鸟笼消焰器压在前端）
	GUN_LIB.barrel(root, gmt, 0.262, 0.019, Vector3(0, 0.0124, -0.311), Vector3(90, 0, 0), 0, 16)
	# 鸟笼消焰器筒
	GUN_LIB.tube(root, gmt, 0.06, 0.0206, Vector3(0, 0.0124, -0.4594), Vector3(90, 0, 0), 0.004, 0, null, 4, 32)
	# 消焰器侧长槽板（左右；外表面与筒壁齐平、凹槽黑——读作纵向长槽）
	for sx in [-1, 1]:
		GUN_LIB.chamfer_box(root, rec, Vector3(0.0024, 0.006, 0.036), Vector3(0.0091 * float(sx), 0.0124, -0.4628), Vector3(0, 0, 0), 0.0004, 3)
	# 消焰器口环
	GUN_LIB.torus_ring(root, gmt, 0.007, 0.0108, Vector3(0, 0.0124, -0.4878), Vector3(90, 0, 0), 24, 12)
	# 消焰器后定位环筒
	GUN_LIB.tube(root, gmt, 0.0163, 0.028, Vector3(0, 0.0089, -0.4217), Vector3(90, 0, 0), 0.0055, 0, null, 4, 32)
	# 定位环上凸耳
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.01, 0.0085, 0.0047), Vector3(0, 0.0242, -0.42128), Vector3(0, 0, 0), 0.001, 4)
	# 定位环上小台阶
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.01, 0.0066, 0.0156), Vector3(0, 0.0232, -0.41817), Vector3(0, 0, 0), 0.001, 4)
	# 定位环下前后伸耳
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.012, 0.0093, 0.02256), Vector3(0, -0.00045, -0.42167), Vector3(0, 0, 0), 0.001, 4)

	# ==== ⑥ 折叠机械瞄具：准星座/斜坡/护耳/准星柱 + 照门座梯形芯/两侧斜边/护耳/缺口底梁 + 座销 ====
	# 准星座（顶与轨齿平齐）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.028, 0.0082, 0.049), Vector3(0, 0.0686, -0.3642), Vector3(0, 0, 0), 0.0015, 8)
	# 准星斜坡（x_img 169.5→183）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.028, 0.01, 0.01862), Vector3(0, 0.07319, -0.36853), Vector3(-33.69007, 0, 0), 0.0015, 6)
	# 准星斜坡后平台（x_img 181→192）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.028, 0.00716, 0.00856), Vector3(0, 0.07626, -0.36333), Vector3(0, 0, 0), 0.0008, 4)
	# 准星护耳（左右；哑光深灰——img 全黑瞄具）
	for sx in [-1, 1]:
		GUN_LIB.chamfer_box(root, gmt, Vector3(0.003, 0.0423, 0.0135), Vector3(0.0065 * float(sx), 0.08515, -0.3521), Vector3(0, 0, 0), 0.0006, 4)
	# 准星柱（哑光深灰）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.004, 0.0423, 0.005), Vector3(0, 0.08515, -0.3521), Vector3(0, 0, 0), 0.0004, 4)
	# 准星座铰接销
	GUN_LIB.barrel(root, pin, 0.03, 0.0055, Vector3(0, 0.0805, -0.3545), Vector3(0, 0, 90), 0, 16)
	# 照门座梯形芯（img x 686→706、顶 y_img 125.5；底伸进轨基）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.028, 0.01439, 0.01556), Vector3(0, 0.07365, 0.03299), Vector3(0, 0, 0), 0.0008, 6)
	# 照门座梯形前斜边（img (673.5,136.5)→(686,125.5)）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.028, 0.008, 0.01695), Vector3(0, 0.07357, 0.023), Vector3(-41.34778, 0, 0), 0.0008, 4)
	# 照门座梯形后斜边（img (706,125)→(716,136.5)）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.028, 0.008, 0.01585), Vector3(0, 0.07414, 0.04164), Vector3(48.99091, 0, 0), 0.0008, 4)
	# 照门护耳（左右，中间 U 形缺口；哑光深灰）
	for sx in [-1, 1]:
		GUN_LIB.chamfer_box(root, gmt, Vector3(0.005, 0.0295, 0.009), Vector3(0.0095 * float(sx), 0.09875, 0.0346), Vector3(0, 0, 0), 0.0006, 4)
	# 照门缺口底梁（哑光深灰）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.024, 0.009, 0.008), Vector3(0, 0.084, 0.0346), Vector3(0, 0, 0), 0.0006, 4)
	# 照门座销
	GUN_LIB.barrel(root, pin, 0.03, 0.004, Vector3(0, 0.0735, 0.018), Vector3(0, 0, 90), 0, 12)

	# ==== ⑦ 弹匣井：井体（井心 WELL_C）+ 前斜壁——匣顶嵌入其中 ====
	# 弹匣井体（井心 (0,-0.00825,-0.0950)；匣顶嵌入其中）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.044, 0.0395, 0.11), Vector3(0, -0.00825, -0.095), Vector3(0, 0, 0), 0.002, 10)
	# 弹匣井前斜壁（匣前唇）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.044, 0.0457, 0.012), Vector3(0, -0.0189, -0.1372), Vector3(35.4, 0, 0), 0.002, 8)

	# ==== ⑧ 扳机护圈组：前板 + 底梁 + 后扬段 + 后立柱 + 销 + 弯刀扳机两段 + 下小拨杆（护圈件用护圈黑 tgm）====
	# 扳机护圈前板
	GUN_LIB.chamfer_box(root, tgm, Vector3(0.016, 0.0445, 0.026), Vector3(0, -0.04825, -0.0614), Vector3(0, 0, 0), 0.003, 8)
	# 护圈前板上后角圆角填块（img x 590–599 y 274–280）
	GUN_LIB.chamfer_box(root, tgm, Vector3(0.016, 0.0065, 0.00972), Vector3(0, -0.03625, -0.04693), Vector3(0, 0, 0), 0.0015, 4)
	# 扳机护圈底梁（平段）
	GUN_LIB.chamfer_box(root, tgm, Vector3(0.016, 0.004, 0.05601), Vector3(0, -0.07045, -0.02924), Vector3(0, 0, 0), 0.0015, 6)
	# 扳机护圈后扬段（上翘接入握把上前块）
	GUN_LIB.chamfer_box(root, tgm, Vector3(0.016, 0.0046, 0.03731), Vector3(0, -0.06378, 0.00964), Vector3(-25.70995, 0, 0), 0.0015, 6)
	# 扳机护圈后立柱（img x 674–683）
	GUN_LIB.chamfer_box(root, tgm, Vector3(0.014, 0.0332, 0.007), Vector3(0, -0.0466, 0.01938), Vector3(0, 0, 0), 0.0015, 6)
	# 护圈前板销
	GUN_LIB.barrel(root, pin, 0.02, 0.008, Vector3(0, -0.0511, -0.0611), Vector3(0, 0, 90), 0, 16)
	# 弯刀扳机上段（近直，顶端嵌机匣底；哑光深灰——img 黑扳机）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.007, 0.022, 0.0075), Vector3(0, -0.03972, -0.00427), Vector3(5.4, 0, 0), 0.0008, 4)
	# 弯刀扳机下段（前弯刀尖；哑光深灰）
	GUN_LIB.chamfer_box(root, gmt, Vector3(0.006, 0.02, 0.0065), Vector3(0, -0.05567, -0.00885), Vector3(26.6, 0, 0), 0.0008, 4)
	# 护圈下小拨杆
	GUN_LIB.chamfer_box(root, tgm, Vector3(0.005, 0.005, 0.032), Vector3(0, -0.0823, -0.0533), Vector3(69.3, 0, 0), 0.0008, 4)

	# ==== ⑨ 手枪握把：GUN_LIB.grip 高模件（= grip_hold 命名锚）+ 上前块 + 后背板三段 + 底沿薄填板 + 后跟圆角 + 侧面板 + 指槽细棱 ====
	# GUN_LIB.grip 高模件：核心盒(seg6) + 顶垫(seg2) + 前缘指棱×4(seg2，同色聚合物——img 指槽为暗槽) + 底板(seg3)，
	#    全部挂在这个节点下，
	# 节点名 grip_hold = 握持命名锚（merge_unibody 重建为空节点，保留局部变换）：
	#   顶锚 (0, -0.0338, 0.0458)、后倾 25°（rotation_degrees.x = -25）——hd_guns HOLD_DELTA["kc17"] 由本锚精算。
	var gp: Node3D = GUN_LIB.grip(root, ply, 0.104, Vector3(0, -0.0338, 0.0458), 25, 0.034, 0.05, null, 4)
	# 握把上前块（护圈后立柱之后、机匣底沿之下）
	GUN_LIB.chamfer_box(gp, ply, Vector3(0.034, 0.03423, 0.05445), Vector3(0, -0.01356, -0.00243), Vector3(25, 0, 0), 0.004, 8)
	# 握把后背板上段（y_img 285→334）
	GUN_LIB.chamfer_box(gp, ply, Vector3(0.034, 0.014, 0.05752), Vector3(0, -0.04506, 0.02019), Vector3(81.853, 0, 0), 0.004, 8)
	# 握把后背板下段（y_img 328→371）
	GUN_LIB.chamfer_box(gp, ply, Vector3(0.034, 0.014, 0.04957), Vector3(0, -0.08058, 0.02424), Vector3(87.90445, 0, 0), 0.004, 8)
	# 握把后背板下段圆角（y_img 371→387.5）
	GUN_LIB.chamfer_box(gp, ply, Vector3(0.034, 0.014, 0.02505), Vector3(0, -0.10363, 0.0235), Vector3(104.69515, 0, 0), 0.004, 8)
	# 握把底沿薄填板（img 底沿 (742,418)→(794,397)；前端埋在 grip 底板里、上段嵌进底板、后端埋进后背板下段端头）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.034, 0.006, 0.04962), Vector3(0, -0.13573, 0.08788), Vector3(-21.99113, 0, 0), 0.0015, 6)
	# 握把后跟圆角（小圆盘，img 圆心 (805.5,386.5) 径 0.007；前半嵌在后背板下段端头里）
	GUN_LIB.barrel(root, ply, 0.034, 0.007, Vector3(0, -0.12218, 0.11817), Vector3(0, 0, 90), 0, 16)
	# 握把侧面板（左右）
	for sx in [-1, 1]:
		GUN_LIB.chamfer_box(gp, ply, Vector3(0.004, 0.072, 0.04), Vector3(0.0175 * float(sx), -0.062, 0.004), Vector3(0, 0, 0), 0.001, 6)
	# 握把前缘指槽细棱 4×2（聚合物同色——img 指槽为暗槽不发亮）
	for sx in [-1, 1]:
		for k in 4:
			GUN_LIB.chamfer_box(gp, ply, Vector3(0.003, 0.003, 0.03), Vector3(0.0190 * float(sx), -0.040 - 0.017 * float(k), -0.008), Vector3(0, 0, 0), 0.0003, 3)

	# ==== ⑩ 套管式枪托：螺纹环筒 + 螺纹环 ×3 + 套管 + 前块/前中块 + 下沿前段折线贴板 + 托板 + 底凹带芯 + 前横沿 + 斜撑 + 分缝槽底 + 后斜块/后下块 + K 形凸棱/小螺钉/竖槽 + 托底板 + 短筋 + 铰接轴/轴环 + 同色铭牌 ====
	# 枪托连接螺纹环筒
	GUN_LIB.tube(root, gmt, 0.0169, 0.034, Vector3(0, 0.0265, 0.1265), Vector3(90, 0, 0), 0.0045, 0, null, 4, 32)
	# 螺纹环 ×3
	for k in 3:
		GUN_LIB.torus_ring(root, gmt, 0.0155, 0.018, Vector3(0, 0.0265, 0.1205 + 0.005 * float(k)), Vector3(90, 0, 0), 28, 14)
	# 枪托套管
	GUN_LIB.tube(root, gmt, 0.105, 0.0319, Vector3(0, 0.0265, 0.1625), Vector3(90, 0, 0), 0.0045, 0, null, 4, 32)
	# 枪托前块（套管后、托体前立面；顶 y_img 173）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.0315, 0.01167), Vector3(0, 0.02776, 0.1734), Vector3(0, 0, 0), 0.003, 8)
	# 枪托下沿前段陡降段 x 867→878
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.016, 0.01785), Vector3(0, 0.01111, 0.17658), Vector3(51.84277, 0, 0), 0.003, 8)
	# 枪托下沿前段缓平段 x 878→893
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.016, 0.01583), Vector3(0, 0.00764, 0.18172), Vector3(9.46232, 0, 0), 0.003, 8)
	# 枪托下沿前段主斜段 x 893→921
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.016, 0.03826), Vector3(0, -0.00596, 0.20268), Vector3(43.95837, 0, 0), 0.003, 8)
	# 枪托下沿前段缓斜段 x 921→934
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.016, 0.01514), Vector3(0, -0.01729, 0.21643), Vector3(24.77514, 0, 0), 0.003, 8)
	# 枪托下沿前段收口陡段 x 934→938
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.016, 0.0051), Vector3(0, -0.02403, 0.22603), Vector3(52.43141, 0, 0), 0.003, 8)
	# 枪托下沿前段主斜段内侧加厚
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.016, 0.02867), Vector3(0, 0.00293, 0.21649), Vector3(43.8876, 0, 0), 0.003, 8)
	# 枪托下沿前段缓斜段内侧加厚
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.016, 0.01688), Vector3(0, -0.0032, 0.224), Vector3(25.01689, 0, 0), 0.003, 8)
	# 枪托前中块
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.03967, 0.04512), Vector3(0, 0.02951, 0.20024), Vector3(0, 0, 0), 0.003, 10)
	# 枪托前中块下延（填实缓斜段上方）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.02022, 0.01789), Vector3(0, 0.01278, 0.21385), Vector3(0, 0, 0), 0.003, 6)
	# 枪托托板（顶 y_img 166，底 y_img 237——img 大平板下沿）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.05523, 0.18047), Vector3(0, 0.02173, 0.30992), Vector3(0, 0, 0), 0.003, 20)
	# 枪托底凹带芯（托板下方，比托板两侧面各内缩 2mm——img 托板下沿的暗带；整条托住下方各件的接缝）
	GUN_LIB.chamfer_box(root, rec, Vector3(0.034, 0.01089, 0.17891), Vector3(0, -0.009, 0.30992), Vector3(0, 0, 0), 0.002, 16)
	# 枪托底凹带芯横沿右段加长（暗带在横沿以右下延到行 254；顶伸进凹带 1.6mm）
	GUN_LIB.chamfer_box(root, rec, Vector3(0.034, 0.00622, 0.03889), Vector3(0, -0.016, 0.31147), Vector3(0, 0, 0), 0.0015, 10)
	# 枪托底凹带芯窗右段加长（暗带在通光窗以右下延到行 254；顶伸进凹带 1.6mm）
	GUN_LIB.chamfer_box(root, rec, Vector3(0.034, 0.00622, 0.03578), Vector3(0, -0.016, 0.38148), Vector3(0, 0, 0), 0.0015, 10)
	# 枪托前横沿（img x 937→1028、行 246→270.5；顶伸进凹带 1.6mm）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.01906, 0.07079), Vector3(0, -0.02242, 0.25586), Vector3(0, 0, 0), 0.003, 14)
	# 枪托斜撑外缘板（左缘 = img 下沿斜线 行扫 (1013,274)→(1040,302)，同一条线向上延伸到前横沿底上方 1.4mm 处起——与横沿底连成一条连续线；厚 16mm）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.016, 0.03768), Vector3(0, -0.03802, 0.29319), Vector3(44.41452, 0, 0), 0.003, 6)
	# 枪托斜撑内侧加厚（同线、自外缘板内侧 12mm 处再厚 6mm——与外缘板重叠 4mm；上端伸进前横沿与凹带）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.006, 0.04568), Vector3(0, -0.03302, 0.29809), Vector3(44.41452, 0, 0), 0.003, 6)
	# 枪托斜撑陡缘板（右缘 = img 陡分缝线 (1027.5,248)→(1056.4,283.5)；上端埋进前横沿 12mm，下端压住下尖块）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.018, 0.03561), Vector3(0, -0.03393, 0.29512), Vector3(50.8515, 0, 0), 0.003, 6)
	# 枪托斜撑下尖块（img 行 283→303.5、x 1040→1056.4；右缘 x 1056.4 以右 行 294→303 是 alpha 实测的通光缝）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.01595, 0.01276), Vector3(0, -0.04964, 0.30696), Vector3(0, 0, 0), 0.003, 10)
	# 枪托斜撑/后斜块分缝槽底·陡段（img 陡暗线 (1028.5,247)→(1057.4,283)）
	GUN_LIB.chamfer_box(root, rec, Vector3(0.03, 0.0375, 0.004), Vector3(0, -0.02763, 0.30288), Vector3(-39.16, 0, 0), 0.0003, 3)
	# 枪托斜撑/后斜块分缝槽底·竖段（img x 1055.4→1061.1、行 282→293.5；行 294→303 留通光缝）
	GUN_LIB.chamfer_box(root, rec, Vector3(0.03, 0.00895, 0.00443), Vector3(0, -0.04536, 0.31478), Vector3(0, 0, 0), 0.0003, 3)
	# 枪托后斜块陡缘板（左面 = img 后斜块左缘，比斜撑陡缘板右面偏右 2mm；厚 20mm 向右并入后斜块芯）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.02, 0.03961), Vector3(0, -0.02069, 0.31141), Vector3(50.8515, 0, 0), 0.003, 6)
	# 枪托后斜块芯·前段（x 1060→1079、行 252→294；顶伸进暗带 1.6mm）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.03267, 0.01478), Vector3(0, -0.03389, 0.32353), Vector3(0, 0, 0), 0.003, 10)
	# 枪托后斜块芯·窗下段（x 1077→1123、行 254.1→294——顶面即通光窗下沿；两端各压进前后段 2px）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.03104, 0.03578), Vector3(0, -0.03471, 0.34726), Vector3(0, 0, 0), 0.003, 12)
	# 枪托后斜块芯·后段（x 1121→1167、行 252→294；顶伸进暗带 1.6mm）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.03267, 0.03578), Vector3(0, -0.03389, 0.38148), Vector3(0, 0, 0), 0.003, 12)
	# 枪托后斜块外缘板（img (1059,293.8)→(1120,328.7)）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.016, 0.05867), Vector3(0, -0.0567, 0.34306), Vector3(29.77522, 0, 0), 0.003, 8)
	# 枪托后斜块内侧加厚（同线、自外缘板内侧 12mm 处再厚 16mm——与外缘板重叠 4mm）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.016, 0.05575), Vector3(0, -0.04594, 0.3485), Vector3(29.33899, 0, 0), 0.003, 6)
	# 枪托后下块（托底前 y_img 329 平底）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.0529, 0.02489), Vector3(0, -0.05178, 0.3737), Vector3(0, 0, 0), 0.003, 10)
	# 枪托后下块浅凹（y_img 331）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.03267, 0.007), Vector3(0, -0.06345, 0.38887), Vector3(0, 0, 0), 0.0015, 10)
	# 枪托后下块/尾段竖缝填芯（浅凹 y_img 290 之上闭合）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.02334, 0.00856), Vector3(0, -0.037, 0.38887), Vector3(0, 0, 0), 0.0008, 8)
	# 枪托后下块尾段（y_img 330）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.03967, 0.00933), Vector3(0, -0.05917, 0.39548), Vector3(0, 0, 0), 0.003, 10)
	# 枪托后下角斜切板（x 1165→1172.5）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.012, 0.01253), Vector3(0, -0.07148, 0.39636), Vector3(-46.84761, 0, 0), 0.003, 6)
	# 枪托后下角陡切板（x 1172.5→1178.6）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.038, 0.012, 0.01952), Vector3(0, -0.06403, 0.40031), Vector3(-72.20064, 0, 0), 0.003, 6)
	# 托底板（聚合物，后上下角大倒角圆角）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.04, 0.10424, 0.012), Vector3(0, -0.00355, 0.40241), Vector3(0, 0, 0), 0.0055, 12)
	# 枪托底面短筋（img (969.5–982.5,270–275) 托在横沿下的小凸块；顶伸进前横沿 2.3mm）
	GUN_LIB.chamfer_box(root, ply, Vector3(0.03, 0.00545, 0.01011), Vector3(0, -0.03272, 0.2508), Vector3(0, 0, 0), 0.0015, 4)
	# 枪托铰接轴
	GUN_LIB.barrel(root, pin, 0.0416, 0.013, Vector3(0, -0.0377, 0.3628), Vector3(0, 0, 90), 0, 24)
	# 铰接轴环（左右）
	# 枪托后斜块侧面凸棱·斜棱（img (1054,259.5)→(1091,290)）
	# 枪托后斜块侧面凸棱·上右棱（img (1091,290)→(1120,277.5)，到铰接轴）
	# 枪托后斜块侧面凸棱·上后棱（img (1121,276)→(1157,259)）
	# 枪托后斜块侧面凸棱·下前棱（img (1118,280)→(1104,296.5)）
	# 枪托后斜块侧面凸棱·下后棱（img (1104,296.5)→(1156,316)）
	# 枪托后斜块小螺钉（img 圆心 (1140.7,296.7) 径 5mm；凸出 1.2mm）
	# 枪托后斜块侧面竖槽（img x 1143→1146.5、行 307→318.5；凹槽黑）
	# 枪托侧面铭牌底板（左右；与托体同色、只凸 0.2mm——img 为同色压印小字）
	# 枪托侧面铭牌刻字（左右；暗灰小字）
	for sx in [-1, 1]:
		GUN_LIB.torus_ring(root, pin, 0.0058, 0.0075, Vector3(0.0199 * float(sx), -0.0377, 0.3628), Vector3(0, 0, 90), 20, 10)
		GUN_LIB.chamfer_box(root, ply, Vector3(0.0024, 0.0024, 0.0413), Vector3(0.0188 * float(sx), -0.03525, 0.32586), Vector3(39.49959, 0, 0), 0.0004, 3)
		GUN_LIB.chamfer_box(root, ply, Vector3(0.0024, 0.0024, 0.02856), Vector3(0.0188 * float(sx), -0.04225, 0.35153), Vector3(-23.31771, 0, 0), 0.0004, 3)
		GUN_LIB.chamfer_box(root, ply, Vector3(0.0024, 0.0024, 0.03497), Vector3(0.0188 * float(sx), -0.02961, 0.37759), Vector3(-25.27772, 0, 0), 0.0004, 3)
		GUN_LIB.chamfer_box(root, ply, Vector3(0.0024, 0.0024, 0.02083), Vector3(0.0188 * float(sx), -0.04575, 0.35581), Vector3(130.3141, 0, 0), 0.0004, 3)
		GUN_LIB.chamfer_box(root, ply, Vector3(0.0024, 0.0024, 0.0472), Vector3(0.0188 * float(sx), -0.05975, 0.37059), Vector3(20.55605, 0, 0), 0.0004, 3)
		GUN_LIB.barrel(root, pin, 0.006, 0.005, Vector3(0.0172 * float(sx), -0.05232, 0.37892), Vector3(0, 0, 90), 0, 12)
		GUN_LIB.chamfer_box(root, rec, Vector3(0.0024, 0.00895, 0.00272), Vector3(0.0188 * float(sx), -0.06481, 0.38207), Vector3(0, 0, 0), 0.0003, 3)
		GUN_LIB.chamfer_box(root, ply, Vector3(0.0024, 0.00545, 0.06768), Vector3(0.0180 * float(sx), 0.01551, 0.31575), Vector3(0, 0, 0), 0.0004, 3)
		GUN_LIB.mark_label(root, "KC-17  CAL 5.45x39  No.0017", Vector3(0.0194 * float(sx), 0.01551, 0.31575), Vector3(0, 90 * float(sx), 0), 0.00005, Color(0.42, 0.43, 0.45))

	# ==== ⑪ 弹匣（全部挂在命名锚 mag_kc17 节点下）：AK 式前弯匣 10 段 + 下部 6 件塑形 + 匣底前圆棱 + 两侧面横向通肋 ×4 + 前后两列方格 ×5 + 余弹刻度 ×5 ====
	# AK 式前弯匣：10 段倒角盒（段高 0.031、步距 0.019）沿弧线下行，段心算法同 GUN_LIB.curved_mag；
	# 每段折角 2.5° 累进到 22.5°，无底盖板——匣底端由下面的下部塑形件收口；
	# 匣体中心相对段心后移 0.0006（img 行扫：下段匣前后缘同向对位）。
	var mc := Vector2(0, -0.0095)
	for k in 10:
		if k > 0:
			var ma := deg_to_rad(2.5 * (float(k) - 0.5))
			mc += Vector2(-cos(ma), -sin(ma)) * 0.019
		GUN_LIB.chamfer_box(mag, ply, Vector3(0.03, 0.031, 0.076),
				Vector3(0, mc.x, mc.y + 0.0006), Vector3(2.5 * float(k), 0, 0), 0.0015, 8)
	# 匣后上卡铁
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.032, 0.043, 0.04), Vector3(0, -0.0155, 0.0241), Vector3(0, 0, 0), 0.0015, 6)
	# 匣底前斜段
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.03, 0.0509, 0.04), Vector3(0, -0.1644, -0.0104), Vector3(20, 0, 0), 0.0015, 6)
	# 匣底前缘小件
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.03, 0.0163, 0.0179), Vector3(0, -0.1823, -0.0638), Vector3(-8.6, 0, 0), 0.0015, 4)
	# 匣底斜刃
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.03, 0.034, 0.047), Vector3(0, -0.1873, -0.0427), Vector3(27.4, 0, 0), 0.0015, 6)
	# 匣底中块
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.03, 0.0342, 0.0264), Vector3(0, -0.1841, -0.0207), Vector3(-8.6, 0, 0), 0.0015, 6)
	# 匣底板（加宽）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.034, 0.012, 0.0288), Vector3(0, -0.2051, -0.0171), Vector3(-8.6, 0, 0), 0.005, 6)
	# 匣底前圆棱
	GUN_LIB.barrel(mag, ply, 0.03, 0.011, Vector3(0, -0.1842, -0.073), Vector3(0, 0, 90), 0, 16)
	# 匣侧横向通肋 1/4（左面；凸 1.2mm，前列格与后列格之间留 4mm 竖槽）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.003, 0.005, 0.064), Vector3(-0.0147, -0.06213, -0.00571), Vector3(7.5, 0, 0), 0.0006, 3)
	# 匣侧横向通肋 2/4（左面；凸 1.2mm，前列格与后列格之间留 4mm 竖槽）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.003, 0.005, 0.064), Vector3(-0.0147, -0.09542, -0.01198), Vector3(12.5, 0, 0), 0.0006, 3)
	# 匣侧横向通肋 3/4（左面；凸 1.2mm，前列格与后列格之间留 4mm 竖槽）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.003, 0.005, 0.064), Vector3(-0.0147, -0.12813, -0.02079), Vector3(17.5, 0, 0), 0.0006, 3)
	# 匣侧横向通肋 4/4（左面；凸 1.2mm，前列格与后列格之间留 4mm 竖槽）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.003, 0.005, 0.064), Vector3(-0.0147, -0.16006, -0.03209), Vector3(22.5, 0, 0), 0.0006, 3)
	# 匣侧前列方格 1/5（左面；凸 0.8mm，格上印余弹刻度）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.0024, 0.026, 0.022), Vector3(-0.0146, -0.04349, -0.02446), Vector3(5, 0, 0), 0.0008, 4)
	# 匣侧后列方格 1/5（左面；凸 0.8mm）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.0024, 0.026, 0.037), Vector3(-0.0146, -0.04649, 0.00991), Vector3(5, 0, 0), 0.0008, 4)
	# 匣侧前列方格 2/5（左面；凸 0.8mm，格上印余弹刻度）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.0024, 0.026, 0.022), Vector3(-0.0146, -0.07519, -0.02921), Vector3(10, 0, 0), 0.0008, 4)
	# 匣侧后列方格 2/5（左面；凸 0.8mm）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.0024, 0.026, 0.037), Vector3(-0.0146, -0.08118, 0.00477), Vector3(10, 0, 0), 0.0008, 4)
	# 匣侧前列方格 3/5（左面；凸 0.8mm，格上印余弹刻度）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.0024, 0.026, 0.022), Vector3(-0.0146, -0.10643, -0.03636), Vector3(15, 0, 0), 0.0008, 4)
	# 匣侧后列方格 3/5（左面；凸 0.8mm）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.0024, 0.026, 0.037), Vector3(-0.0146, -0.11536, -0.00303), Vector3(15, 0, 0), 0.0008, 4)
	# 匣侧前列方格 4/5（左面；凸 0.8mm，格上印余弹刻度）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.0024, 0.026, 0.022), Vector3(-0.0146, -0.13702, -0.04587), Vector3(20, 0, 0), 0.0008, 4)
	# 匣侧后列方格 4/5（左面；凸 0.8mm）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.0024, 0.026, 0.037), Vector3(-0.0146, -0.14882, -0.01345), Vector3(20, 0, 0), 0.0008, 4)
	# 匣侧前列方格 5/5（左面；凸 0.8mm，格上印余弹刻度）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.0024, 0.026, 0.022), Vector3(-0.0146, -0.1668, -0.05768), Vector3(25, 0, 0), 0.0008, 4)
	# 匣侧后列方格 5/5（左面；凸 0.8mm）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.0024, 0.026, 0.037), Vector3(-0.0146, -0.18138, -0.02641), Vector3(25, 0, 0), 0.0008, 4)
	# 匣侧横向通肋 1/4（右面；凸 1.2mm，前列格与后列格之间留 4mm 竖槽）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.003, 0.005, 0.064), Vector3(0.0147, -0.06213, -0.00571), Vector3(7.5, 0, 0), 0.0006, 3)
	# 匣侧横向通肋 2/4（右面；凸 1.2mm，前列格与后列格之间留 4mm 竖槽）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.003, 0.005, 0.064), Vector3(0.0147, -0.09542, -0.01198), Vector3(12.5, 0, 0), 0.0006, 3)
	# 匣侧横向通肋 3/4（右面；凸 1.2mm，前列格与后列格之间留 4mm 竖槽）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.003, 0.005, 0.064), Vector3(0.0147, -0.12813, -0.02079), Vector3(17.5, 0, 0), 0.0006, 3)
	# 匣侧横向通肋 4/4（右面；凸 1.2mm，前列格与后列格之间留 4mm 竖槽）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.003, 0.005, 0.064), Vector3(0.0147, -0.16006, -0.03209), Vector3(22.5, 0, 0), 0.0006, 3)
	# 匣侧前列方格 1/5（右面；凸 0.8mm，格上印余弹刻度）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.0024, 0.026, 0.022), Vector3(0.0146, -0.04349, -0.02446), Vector3(5, 0, 0), 0.0008, 4)
	# 匣侧后列方格 1/5（右面；凸 0.8mm）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.0024, 0.026, 0.037), Vector3(0.0146, -0.04649, 0.00991), Vector3(5, 0, 0), 0.0008, 4)
	# 匣侧前列方格 2/5（右面；凸 0.8mm，格上印余弹刻度）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.0024, 0.026, 0.022), Vector3(0.0146, -0.07519, -0.02921), Vector3(10, 0, 0), 0.0008, 4)
	# 匣侧后列方格 2/5（右面；凸 0.8mm）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.0024, 0.026, 0.037), Vector3(0.0146, -0.08118, 0.00477), Vector3(10, 0, 0), 0.0008, 4)
	# 匣侧前列方格 3/5（右面；凸 0.8mm，格上印余弹刻度）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.0024, 0.026, 0.022), Vector3(0.0146, -0.10643, -0.03636), Vector3(15, 0, 0), 0.0008, 4)
	# 匣侧后列方格 3/5（右面；凸 0.8mm）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.0024, 0.026, 0.037), Vector3(0.0146, -0.11536, -0.00303), Vector3(15, 0, 0), 0.0008, 4)
	# 匣侧前列方格 4/5（右面；凸 0.8mm，格上印余弹刻度）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.0024, 0.026, 0.022), Vector3(0.0146, -0.13702, -0.04587), Vector3(20, 0, 0), 0.0008, 4)
	# 匣侧后列方格 4/5（右面；凸 0.8mm）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.0024, 0.026, 0.037), Vector3(0.0146, -0.14882, -0.01345), Vector3(20, 0, 0), 0.0008, 4)
	# 匣侧前列方格 5/5（右面；凸 0.8mm，格上印余弹刻度）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.0024, 0.026, 0.022), Vector3(0.0146, -0.1668, -0.05768), Vector3(25, 0, 0), 0.0008, 4)
	# 匣侧后列方格 5/5（右面；凸 0.8mm）
	GUN_LIB.chamfer_box(mag, ply, Vector3(0.0024, 0.026, 0.037), Vector3(0.0146, -0.18138, -0.02641), Vector3(25, 0, 0), 0.0008, 4)
	# 匣侧余弹刻度 10（左面，贴前列方格外表面）
	GUN_LIB.mark_label(mag, "10", Vector3(-0.016, -0.04349, -0.02446), Vector3(0, -90, -5), 0.00005, Color(0.52, 0.53, 0.55))
	# 匣侧余弹刻度 10（右面，贴前列方格外表面）
	GUN_LIB.mark_label(mag, "10", Vector3(0.016, -0.04349, -0.02446), Vector3(0, 90, 5), 0.00005, Color(0.52, 0.53, 0.55))
	# 匣侧余弹刻度 15（左面，贴前列方格外表面）
	GUN_LIB.mark_label(mag, "15", Vector3(-0.016, -0.07519, -0.02921), Vector3(0, -90, -10), 0.00005, Color(0.52, 0.53, 0.55))
	# 匣侧余弹刻度 15（右面，贴前列方格外表面）
	GUN_LIB.mark_label(mag, "15", Vector3(0.016, -0.07519, -0.02921), Vector3(0, 90, 10), 0.00005, Color(0.52, 0.53, 0.55))
	# 匣侧余弹刻度 20（左面，贴前列方格外表面）
	GUN_LIB.mark_label(mag, "20", Vector3(-0.016, -0.10643, -0.03636), Vector3(0, -90, -15), 0.00005, Color(0.52, 0.53, 0.55))
	# 匣侧余弹刻度 20（右面，贴前列方格外表面）
	GUN_LIB.mark_label(mag, "20", Vector3(0.016, -0.10643, -0.03636), Vector3(0, 90, 15), 0.00005, Color(0.52, 0.53, 0.55))
	# 匣侧余弹刻度 25（左面，贴前列方格外表面）
	GUN_LIB.mark_label(mag, "25", Vector3(-0.016, -0.13702, -0.04587), Vector3(0, -90, -20), 0.00005, Color(0.52, 0.53, 0.55))
	# 匣侧余弹刻度 25（右面，贴前列方格外表面）
	GUN_LIB.mark_label(mag, "25", Vector3(0.016, -0.13702, -0.04587), Vector3(0, 90, 20), 0.00005, Color(0.52, 0.53, 0.55))
	# 匣侧余弹刻度 30（左面，贴前列方格外表面）
	GUN_LIB.mark_label(mag, "30", Vector3(-0.016, -0.1668, -0.05768), Vector3(0, -90, -25), 0.00005, Color(0.52, 0.53, 0.55))
	# 匣侧余弹刻度 30（右面，贴前列方格外表面）
	GUN_LIB.mark_label(mag, "30", Vector3(0.016, -0.1668, -0.05768), Vector3(0, 90, 25), 0.00005, Color(0.52, 0.53, 0.55))
