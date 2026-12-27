class_name HDGuns
extends Node3D
## 烽火地带枪械：双槽（primary/secondary）程序化拼枪 + ADS + 换弹（弹匣三段
## 掉落动画 + 程序化手套拔匣/插匣跟随）+ hitscan 结算。
## 输入动作名由 main 注册，本模块只读："hd_fire"/"hd_scope"/"hd_slot1"/
## "hd_slot2"/"hd_reload"。
## 枪模挂载（2026-10 架构定案）：不再挂主相机渲染进主世界，而是挂
## player.vm_cam——own_world_3d 独立视口（HDPlayer._build_vm 装配），vm 世界
## 零场景几何，枪与掩体的深度交互物理消失（贴掩体枪管穿墙叠画成两截、
## 透明掩体 transparent pass 整层盖枪，两条「分裂」病因同根除）。vm 相机
## 每帧同步主相机 transform/FOV（HDPlayer.sync_vm），故 holder 在 vm 世界
## 的 to_global 数值 == 主世界坐标——曳光起点/掉匣落点/换弹手锚全部零改动。
## 射线结算仍走主相机（player.cam.global_position/-basis.z），命中特效
## （曳光池/火花/掉落弹匣）留在主世界照常与世界交互。

signal fired
signal reloaded
signal jammed      # 耐久过低卡壳（第四阶段：枪械耐久）
signal melee_reach(on: bool, in_reach: bool)   # 刀刺程指示（main 接 hud.set_melee_reach）
signal hit_enemy(kind: String, idx: int, point: Vector3, dmg: float, head: bool)


const GUN_HIP_POS := Vector3(0.26, -0.22, -0.55)   # 腰射枪架位（onfoot 同款）
# ADS 沿轴端面视图收敛（2026-10 判图「贴掩体开镜枪模塌缩成小黑条」）：
# 物理深度下沿枪轴只能看到枪尾端面（几何事实），-0.45→-0.38 让端面投影
# 放大 ~18%、端面细节可辨；只动枪-相机距离这一个观感参数，握把锚对齐
# 体系（HOLD_DELTA）与镜窗对齐（aim_y）零改动
const GUN_ADS_Z := -0.38
const GUN_HIP_ROT := Vector3(2.5, 4.0, 3.0)
# 装专属弹鼓时的腰射枪架位偏移（2026-12-21 ASH-12 旋风导气 60 发弹鼓）：鼓径
# 169mm、鼓底比原厂弧匣低 2.9cm，按通用腰射位摆时弹鼓只露出上半——鼓面/蓝带/
# 轮毂一半在画面下缘之外（腰射位候选连拍图证 pose_F_stock）。
# 偏移只加在腰射位、随 _ads 插值淡出到瞄准位（开镜摆位零改动）；表外的枪恒
# ZERO——加零向量不改变任何浮点分量，其余枪的腰射位逐位不变。
# 偏移量：抬 3cm + 前移 2cm（2026-12-21 用户定案弹鼓贴弹匣井后重拍腰射位候选
# A~F 定值 pose_C：整鼓进画面、枪口仍压在「按 F」提示行附近不上窜；鼓吊在输弹塔
# 下的上一版是抬 5.5cm + 前移 4cm，鼓上移 4.8cm 后同步收小）；鼓面本身靠下面的
# KIT_HIP_ROT 内撇露出
const KIT_HIP_OFF := {"ash12": Vector3(0.0, 0.03, -0.02)}

## 套件腰射转角（2026-12-21 独立终审「腰射图里弹鼓只余银圈 + 灰体 + 蓝带，鼓面细
## 节读不出」）：鼓盘面法线朝枪身 -X，通用腰射位里枪身几乎正对屏幕、眼睛到鼓的
## 视线与盘面法线夹 66°，盘面投影宽度只有鼓径的 40%，盘面细节在这个机位读不出。
## 装鼓时枪身绕竖轴内撇 8°（枪口向画面中线偏，仍在准星右下不挡分划）：视线夹角
## 降到约 58°，腰射图鼓面细节可读（图证 pose_C / gal_ash12_kit_hip；弹鼓贴弹匣井
## 后由 10° 收到 8°——鼓离握把更近、离相机更近，同转角下枪口偏得更多）。
## 只加在腰射位、随 _ads 淡出到瞄准位；表外的枪恒 ZERO——加零向量不改变任何浮点
## 分量，其余枪的摆位逐位不变。弹道取相机 -Z 前向（try_fire），不随枪架转角变，
## 纯摆位
const KIT_HIP_ROT := {"ash12": Vector3(0.0, 8.0, 0.0)}


## 该枪腰射位偏移（见 KIT_HIP_OFF 注）：与枪匠读环境变量同口径——静态工厂按
## HD_M14_MODS 挂视觉件，这里按同一环境变量判定（挂枪时刻两者一致，同枪重挂由
## enter 的 mods_key 条件保证）；未装/表外的枪回零向量
static func _hip_off(gid: String) -> Vector3:
	if gid == "ash12" and OS.get_environment("HD_M14_MODS").contains("cyclone"):
		return KIT_HIP_OFF["ash12"] as Vector3
	return Vector3.ZERO

## 该枪腰射转角（见 KIT_HIP_ROT 注）：判定口径同 _hip_off；未装/表外的枪回零向量
static func _hip_rot(gid: String) -> Vector3:
	if gid == "ash12" and OS.get_environment("HD_M14_MODS").contains("cyclone"):
		return KIT_HIP_ROT["ash12"] as Vector3
	return Vector3.ZERO


const GUN_SCALE := 0.62
const MAG_POS := Vector3(0.02, -0.14, -0.16)       # 枪上弹匣位（枪架局部）
const MUZZLE_OFF := Vector3(0.02, 0.06, -0.62)     # 枪口点（枪架局部，火光同位）
const HEADSHOT_MUL := 2.0                          # 爆头伤害倍率
const ADS_SPREAD := 0.1                            # 开镜散布倍率（onfoot 惯例）
const ADS_SPEED := 5.0
const MAG_REST_T := 4.0                            # 落地弹匣停留秒数（之后渐隐回收）
## 弹链供弹滑动条（2026-11-03 用户「机枪弹链要有真实滑动效果」）：机枪开火
## 时弹链逐节喂入——unibody 合并把静态弹链烘死，滑动条=合体后追加的独立
## 链节组（同色黄铜、同弧向），每发沿 dir 前进一个链距、走满一距棘轮回跳
## （链节 identical+等距 → 回跳不可见 = 连续供弹错觉）。坐标=枪身局部
## （_mount_slot 追加时补 HOLD_DELTA）。
const BELT_FEED := {
	"m250": {"a": Vector3(-0.037, 0.026, -0.146), "c": Vector3(-0.037, 0.026, -0.118),
		"b": Vector3(-0.037, 0.026, -0.091), "links": 4,
		"size": Vector3(0.012, 0.013, 0.02)},
	"qjb201": {"a": Vector3(-0.046, -0.018, -0.124), "c": Vector3(-0.066, 0.004, -0.112),
		"b": Vector3(-0.040, 0.018, -0.098), "links": 10,
		"size": Vector3(0.012, 0.011, 0.024)},
	"m3": {"a": Vector3(-0.052, -0.008, -0.100), "c": Vector3(-0.086, 0.024, -0.082),
		"b": Vector3(-0.042, 0.020, -0.058), "links": 11,
		"size": Vector3(0.016, 0.013, 0.034)},
}
const BELT_FEED_SPEED := 0.55                      # 链条棘轮前进速度（m/s——
                                                   # 一个链距 ~50ms 内走完）
## 抛壳口（2026-11-03 用户「狙击枪要有抛壳」）：枪身局部坐标（_mount_slot
## 补 HOLD_DELTA）；开火后 EJECT_DELAY 模拟栓机循环再抛
const EJECT_PORTS := {"sniper": Vector3(0.032, 0.055, 0.02)}
const EJECT_DELAY := 0.28
const EJECT_LIFE := 1.1                            # 弹壳存活秒数（末 0.3s 缩隐）

## 引擎组参数表（2026-11-20 MK4「极光魅影」皮肤专属视觉件，I 检视「引擎启动」
## 演出）：直列四缸并排横列（缸体/散热鳍/活塞头可动/排气管——第 1 轮验收
## 纠偏：旧版 V 型双缸是考证四缸的「刻意减半」演绎，验收判图按 ref_07/ref_11
## 逐帧定读「四缸筒并排横列」，改回 4 缸；缸径/缸高维持真实比例零放大失真）。
## 位置=机匣顶面中后段（考证「瞄具正下方开舱段」——镜座挂载域 z<-0.09 与后照
## 门基座 z≥0.096 之间的空档，装镜/机瞄都不打架）。坐标=枪身局部
## （_mount_engine 补 HOLD_DELTA 烘焙），尺寸真实比例可辨不放大：
##   cyl_r/cyl_h 缸筒半径/高（半透明银白，筒内铜橙活塞头可见——考证逐帧目视
##   + 第 1 轮验收「活塞可辨化」：旧银白活塞+0.55 透明缸筒三帧全不可辨）；
##   cyl_dx 缸心距（×1.5/×0.5 得四缸横列位，缸心距=1.13×缸径——直列机真实
##   比例档）；stroke 活塞 sin 往复全行程（旧 0.008 加大 0.013=±6.5mm——三帧
##   肉眼可辨，活塞顶仍在筒内不穿缸头）；dur 检视总时长（秒）——实机普通
##   检视为 8~13s 加长演出（BV1CzEV6ZEiJ P3 逐帧），本作取 9.5s 三段演出
##   （第 1 轮验收纠偏：旧 2.6s 与考证冲突；顶面展示→侧面翻转→流光扫过，
##   含起检 1.3s 爬升 + 末 1.1s 回落的转速包络）
const ENGINE_PARTS := {
	"mk4": {
		# 2026-11-24 用户「改在弹匣上面一点的位置」：舱体从机匣中后段前移到
		# 弹匣正上方（弹匣井心 z -0.115，舱底骑顶轨 y 0.070 之上）
		"pos": Vector3(0.0, 0.072, -0.090),
		"cyl_dx": 0.0192,
		"cyl_r": 0.0085,
		"cyl_h": 0.020,
		"stroke": 0.013,
		"dur": 9.5,
	},
}
## 专属枪托改模参数表（2026-11-27 MK4「疾光魅影」专属托——整段换模非重涂，
## 照 skel_stock 程序化原托替换先例 + engine_provider 皮肤系归属判定）。
## 考证（ref_01-08 裁剪图 crop_ref01-08）：楔形斜梁骨架托（前高后低硬折线
## 楔形上梁 + 梁下大矩形镂空 + 镂空内银色金属避震/悬挂连杆总成带网纹调节环
## + 竖置深色碳纤纹角状肩垫（后倾、网格防滑纹）+ 银色垂直铰接块+销钉衔接
## + 「MK-4 DELTA」拉花/Limited 手写体贴花/竞速条码带 + 梁尾 chevron 色带
## + 上梁顶棱贯穿镀铬高光折线 + 近机匣段碳纤纹理带）——与默认托（AR 式圆
## 管伸缩托+聚合物壳+椭圆橡胶贴腮）五处结构差异全落 _mount_stock_skin。
## 配色：托主涂=官方疾光魅影粉白对标档（R8②提亮 0.97/0.905/0.955+金属
## 0.2+粗糙 0.38——本体态/provider 缺席恒钉；抽奖流光变体态经 paint
## ["variant"] 分支恢复五参跟变体色=R8①；流光条/点缀环 emission 两态都
## 跟 em），独立材质实例不参与整枪重涂污染（重涂在 _build_gun_visual
## merge 后、专属托在 _mount_slot 重涂后追加——天然不冲突）。
## 键值：pos=托组锚（枪身局部；件体坐标全在枪身系，锚只承担 HOLD_DELTA
## 烘焙）；cut_z=写实枪模（mk4.glb 单网格）托段摘除判线——缓冲管起点
## 实测 z 0.15（R1 验收返工轮顶点级实测订正：「机匣尾面 ≤0.13」是误读——
## z 0.119..0.13 一带的「尾面」实为托壳鼻环，它连通的是托体三角簇而非机
## 匣簇；机匣主壳连通簇尾端实测 z≈0.045，顶条带（z 0.039..0.176）三角形
## 都是长跨片、被「任一顶点 z≥cut_z 整片摘除」反噬全摘 → 机匣可视尾面
## 就是主壳尾端 0.045。判据收在 0.145 防管前缘 0.149 级顶点漏留；托尾
## 0.379）；keep_z=孤立簇补摘判线（R1「托壳残片悬浮」返工新增）——过线
## 摘除后凡不向前伸入机匣主壳（连通簇全部顶点 z>keep_z）的孤立三角簇判
## 托壳余段补摘：托壳鼻环（z 0.119..0.128，顶 y 0.0558 会顶穿新上梁顶面）
## + 缓冲管鼻 + 4 条机匣中心线内部细长片（z 0.05..0.124，悬在衔接套空腔
## 里）——机匣主壳簇向枪口方向连通、min_z 远小于 keep_z 天然豁免
const SKIN_STOCK := {
	"mk4": {
		"pos": Vector3.ZERO,
		"cut_z": 0.145,
		"keep_z": 0.048,
	},
}
const ENGINE_RPM_HZ := 14.0     # 转速满档活塞往复频率（Hz）——怠速 0.15 档
                                # ≈2.1Hz 可辨慢怠速，满档 14Hz 高转嘶吼
const ENGINE_JOLT_DECAY := 6.5  # 开火颤动能量衰减（/s，1.0 起步指数衰减）
const INSPECT_OFF := Vector3(-0.13, 0.14, 0.30)      # 检视·顶面展示位姿偏移（枪架
                                                     # 局部）：收向屏幕中心+上抬+拉近
                                                     # （第 1 轮门禁修复定稿——tune5_b
                                                     # 实测；旧值 z=-0.07 号称拉近实
                                                     # 为把枪推远）
const INSPECT_ROT := Vector3(50.0, 26.0, 12.0)       # 顶面展示姿态角（度）：前倾+回转
                                                     # +滚转让机匣顶引擎舱正对镜（四
                                                     # 缸筒+筒内铜橙活塞+点火灯组+红
                                                     # 格栅满幅可辨；probe tune2_p2 实
                                                     # 测 58/26/12 特写档收全枪用 50 档）
const INSPECT_SIDE_OFF := Vector3(-0.12, 0.10, 0.24)  # 侧面展示位姿偏移（翻转段终点：
                                                      # 枪侧面对镜——拉花/流光条/尾翼
                                                      # 侧面轮廓满幅可辨）
const INSPECT_SIDE_ROT := Vector3(8.0, 74.0, -2.0)    # 侧面展示姿态角（度）：小前倾+
                                                      # 大回转（yaw 74+hip4≈78° 枪身
                                                      # 横平展侧视——首拍 32° 枪头仍
                                                      # 指向屏深处判图读不出侧轮廓，
                                                      # probe 实拍纠偏）
const INSPECT_WING_OFF := Vector3(-0.04, 0.10, 0.28)  # 尾翼段展示位姿偏移（2026-11-27
                                                      # 手拉尾翼段：收向屏幕中央+拉近
                                                      # ——probe 实拍判图四轮：平持位
                                                      # 翼在右下角外；翼沉画面下沿外；
                                                      # yaw18 翼甩右下角；yaw6 翼贴右
                                                      # 缘中下，此档抬高归正收中）
const INSPECT_WING_ROT := Vector3(-24.0, 0.0, -4.0)   # 尾翼段展示姿态角（度）：后仰
                                                      # 24° 枪口上抬+枪尾下压——枪尾
                                                      # 翼横贯画面下沿（考证清单12
                                                      # 「第一人称下横贯画面下沿」；
                                                      # 30° 翼出画面下沿、yaw 档翼甩
                                                      # 右侧——实拍三轮收档）
const INSP_RAISE_PH := 0.14     # 检视演出：起检上举段占比（顶面展示到位）
const INSP_FLIP_PH := 0.40      # 顶面→侧面翻转段起点占比
const INSP_FLIP_END_PH := 0.56  # 翻转段终点占比（侧面展示起）
const INSP_RET_PH := 0.88       # 末段回落起点占比（缓出收枪）
const INSP_CARD_WIN := Vector2(0.10, 0.42)   # 车钥匙遥控卡入画窗口（顶面展示段，
                                             # 翻转前离场——考证「检视携钥匙卡演出」）
const INSP_SWEEP_WIN := Vector2(0.56, 0.88)  # 流光沿车体扫过窗口（侧面展示段）
const BLOW_PH := 0.34           # 空仓特殊检视：机械增压拉满→爆缸点（占比）
const FLAME_END_PH := 0.86      # 空仓特殊检视：尾排喷火收熄点（占比）

## 手拉尾翼互动段（2026-11-27 用户定案「手拉两下可以动的那个尾翼」：检视
## 扩展两段式——引擎启动段（ENGINE_PARTS.dur，行为零改动）→ 尾翼段（本表，
## 仅普通有弹检视追加；空仓特殊分支整段定格顶面爆缸演出，无手拉段）。
## 考证：TapTap 评测 raw HTML「枪托收成超跑尾翼轮廓，你的每一次拉动都能感
## 觉到引擎在回应」「拉动『尾翼』还会有大量气体在流线型的枪身两侧喷涌而出」
## （多次拉拽+每次有效+喷气反馈）；17173 官方「有弹状态…大排量引擎启动检
## 视动作」在前、拉动尾翼在后（衔接顺序）。拉翼帧未入帖内两段检视 GIF（各
## 约 2.7s 只截到钥匙/引擎段），拉拽节奏（快拉慢回/间隔短促）与翼面回落晃
## 动次数为推断（features 已如实标注，本表取快拉 0.18s+慢回弹簧晃停档）：
const WING_DUR := 3.0           # 尾翼段总时长（秒）：入场 0.5+两拉 1.5+离场 1.0
const WING_IN_T := 0.50         # 手入场毕=第一拉起点（右手越枪身上方伸向枪尾）
const WING_P1_END_T := 0.68     # 第一拉下压毕（快拉 0.18s——节奏推断档）
const WING_P2_T := 1.25         # 第二拉起点（与拉1 间隔短促，回弹窗口 0.57s）
const WING_P2_END_T := 1.43     # 第二拉下压毕
const WING_OUT_T := 2.00        # 手离场起点（松翼沿枪身上方收回握把）
const WING_HIDE_T := 2.55       # 手隐（先于段毕，与换弹手 HAND_HIDE_T 同思路）
const WING_PULL_DEG := 10.0     # 拉拽偏转角（度，rotation.x 正角=+z 翼端下沉；
                                # 考证偏转 8~12° 档取中）
const WING_STIFF := 180.0       # 翼面回弹弹簧刚度（ω≈13.4rad/s≈2.1Hz 晃动）
const WING_DAMP := 9.0          # 翼面阻尼（ζ≈0.34 欠阻尼——回弹晃 2~3 次衰减
                                # 停稳，晃动次数物理推断见上）
const WING_RELEASE_VEL := -60.0 # 松手瞬间回弹初速（度/s，快回弹手感）
const WING_JOLT := 0.9          # 拉拽引擎回应注入颤动能量（_engine_jolt 同槽：
                                # 活塞高频抖+喷气锥爆亮+灯组增亮——「每一次拉
                                # 动都能感觉到引擎在回应」的视觉/声学载体）
## 尾翼段手锚（wing 节点局部偏移——wing 枢轴在 eng z 0.148，翼面三段铺
## z' -0.018~0.080、后缘流光条 z'=0.0805；把握翼点压在后段近后缘（第 1 轮
## 验收修复：旧 z'=0.047 中段握翼+0.55 手罩住翼板主体只剩翼尖与 TF 一角，
## 实拍判图改后挪——指勾后缘、翼面中前段+TF 标全程可读）；
## 入场/离场沿枪身上方走（ref_04 B站封面手越枪尾上沿+GIF1 f63-f66 回位路径）
const WHAND_ENTRY_OFF := Vector3(0.14, 0.02, -0.10)  # 入画起点（握把右上方画面外）
const WHAND_GRIP_OFF := Vector3(0.0, 0.012, 0.072)   # 握翼点（翼后段上沿近后缘）
const WHAND_PULL_OFF := Vector3(0.0, -0.024, 0.078)  # 下拉最低点（手行程>翼行程）
const WHAND_OVER_OFF := Vector3(0.0, 0.075, 0.02)    # 离场中转（枪身上方）
const WHAND_EXIT_OFF := Vector3(0.13, -0.18, -0.12)  # 收回终点（握把右下画面外）
const WHAND_ENTRY_ROT := Vector3(-30.0, 15.0, 0.0)   # 手姿态角（手模型局部，
const WHAND_GRIP_ROT := Vector3(-88.0, 8.0, -6.0)    #   指端朝下勾翼上沿——
const WHAND_PULL_ROT := Vector3(-78.0, 8.0, -6.0)    #   probe 实拍校参定稿）
const WHAND_OVER_ROT := Vector3(-40.0, 10.0, 0.0)
const WHAND_EXIT_ROT := Vector3(20.0, -15.0, 0.0)
const WHAND_SCALE := 0.42       # 拉翼手近距缩放：尾翼段枪拉近后枪尾离相机
                                # ~0.2m，0.16m 手低模贴镜占半屏（probe 实拍
                                # 判图）——旧 0.55 深色手罩住翼板主体（第 1
                                # 轮验收），再缩 42% 让偏转全程可读
const HIDE_ZOOM := 3.0                             # 开镜倍率≥3 且到位 → 藏枪模
const RD_WIN_W := 0.06     # 红点镜玻璃窗宽（枪身局部 m）——无框反射式大窗
const RISER_H := 0.024            # 镜体增高架抬高量（2026-10-28；rd_aim_y/AABB 顶自动跟随）
const RD_WIN_H := 0.045    # 红点镜玻璃窗高：窗顶=全镜最高件（_local_aabb 顶即窗顶）
const FIRE_GATE := 1e-6    # 开火门残差容差（秒）：60·cd 为整数帧的枪（如 vector
                           # 0.05=3 帧）IEEE 双精度 3f 与 cd 差 ~1e-18，曾把节拍
                           # 多推 1 帧（1200rpm 掉到 900）；容差远小于任何非整除
                           # 余量（最小 ~0.008），只吸收残差不偷跑
const BURST_SOFT_SHOTS := 3   # 射速档案（cd_profile）枪按压内「前三发」判定数
                              # （2026-10-31 用户定案：超点射前三发 1800rpm，软后坐随动）：
                              # 超点射对射窗口（AN-94 现实 2 发点射管）
const BURST_SOFT_MUL := 0.35  # 超点射前三发后坐乘数（AN-94 延迟后坐的真实弹道
                              # 特征：钢制内机匣在聚合物外壳内后坐吸掉对射冲量，
                              # 扣扳机打出的头两发垂直跳动极小——三角洲爆料
                              # 「前两发射速极快、后坐力极低」同源）

## 换弹手部动画（reload 进度 prog 关键帧，照 _reload_off/_reload_rot 的插值
## 模式，不引入新状态机）：0.15-0.30 手入画伸匣 → 0.30-0.55 握匣下拉拔出
## → 0.55-0.75 托新匣上抬 → 0.75-0.85 对准插入拍合 → 0.85-0.97 离场回位。
## 偏移均为枪架局部（锚定枪上弹匣节点，to_global 转世界跟随枪体倾斜）
const HAND_IN_T := 0.15                            # 手开始入画伸向弹匣
const HAND_GRIP_T := 0.30                          # 到达弹匣（开始握匣下拉）
const HAND_OUT_T := 0.55                           # 旧匣拔出脱手（与掉落窗口对齐）
const HAND_NEW_T := 0.75                           # 新匣托举到弹匣井正下
const HAND_SEAT_T := 0.85                          # 插入拍合（与新匣滑入终点同步）
const HAND_HIDE_T := 0.97                          # 末段提前隐手（先于换弹结束）
const HAND_ENTRY_OFF := Vector3(0.06, -0.30, 0.14) # 入画起点（弹匣位右下、画面外）
const HAND_GRIP_OFF := Vector3(0.0, -0.055, 0.03)  # 握匣点（匣中偏下偏后）
const HAND_PULL_OFF := Vector3(0.015, -0.24, 0.10) # 拔出终点（向下抽出再甩开）
const HAND_HOLD_OFF := Vector3(0.0, -0.095, 0.03)  # 托新匣掌心（匣底正下）

## 常驻第一人称双手：枪保持肩射时，画面下方持续能看到前臂和手套，避免
## 武器像悬浮在镜头前。双手在独立 viewmodel 世界中跟随 ADS 收拢，换弹时
## 由专用换弹手接管，检视和高倍镜藏枪时自动隐藏。
const IDLE_HAND_SCALE := 0.78
const IDLE_HAND_HIP_L := Vector3(-0.15, -0.28, -0.49)
const IDLE_HAND_HIP_R := Vector3(0.18, -0.25, -0.44)
const IDLE_HAND_ADS_L := Vector3(-0.085, -0.19, -0.40)
const IDLE_HAND_ADS_R := Vector3(0.10, -0.18, -0.38)
const IDLE_SLEEVE_HIP_L := Vector3(-0.27, -0.34, -0.18)
const IDLE_SLEEVE_HIP_R := Vector3(0.29, -0.32, -0.12)
const IDLE_SLEEVE_ADS_L := Vector3(-0.18, -0.23, -0.15)
const IDLE_SLEEVE_ADS_R := Vector3(0.20, -0.22, -0.12)

## 胸前提枪姿态（已移除：枪常驻肩射位；双手只作为常驻第一人称支撑模型）

## 每发后坐力（度）：[基础上抬, 连发累增系数, 水平漂移幅度]（onfoot 同表）。
## 2026-10 扩充七枪：vector 最柔（Super V 卖点）/ akm·scarh 大后坐（7.62 世界观）；
## mk4 同 mp5 档（4.6×30 低后坐轻弹，缺键会吃 [0.4,0.2,0.25] 兜底后坐爆炸）；
## m250 机枪（6.8×51 弹链）：机枪更沉档（比 lmg 略收——重枪管+消音器压制）；
## m14 全自动 DMR（7.62 NATO，2026-10-19 用户定案改全自动 730rpm）：高单发
## 后坐最沉档、水平漂移最窄
const RECOIL := {
	"knife": [0.35, 0.06, 0.03],   # 近战突刺：小上挑 + 微水平
	"pistol": [0.22, 0.14, 0.08],
	"smg": [0.13, 0.06, 0.09],
	# M7 6.8×51 全威力战斗步枪（2026-12-07 三角洲重做同步）：单发推力 0.19
	# ——比 5.56 档 k416/m4a1（0.16/0.17）沉半档、与 .300 BLK 档 k437（0.20）
	# 基本同档略柔（三角洲面板「后坐力控制 34」中低控制档；重弹冲量比小口径
	# 大一档，粗重枪体+消音筒吃掉一部分）；连发累增 0.09（649rpm 中快节拍，
	# 全威力弹连发冲量累积在 5.56 档 0.08 之上）；水平漂移 0.10 不变
	"rifle": [0.19, 0.09, 0.10],
	"shotgun": [0.9, 0.0, 0.32],
	# fs12 半自动/泵动双模式（2026-12-06 新增）：单发推力比泵动 shotgun
	# (0.9) 温和一档（半自动导气式后坐分散）、水平漂移同霰弹宽幅档收窄
	"fs12": [0.6, 0.0, 0.22],
	"sniper": [1.3, 0.0, 0.2],
	# awm .338 Lapua Magnum（2026-12-06 新增）：全枪册最沉单发推力
	# （.338 大口径弹+最重枪体——超 sniper (1.3) 一档），水平漂移最窄
	"awm": [1.45, 0.0, 0.12],
	"lmg": [0.20, 0.08, 0.14],
	"uzi": [0.15, 0.07, 0.11],
	"mp5": [0.12, 0.05, 0.07],
	"p90": [0.11, 0.05, 0.08],
	"vector": [0.09, 0.03, 0.08],
	"m4a1": [0.16, 0.08, 0.09],
	"akm": [0.24, 0.12, 0.14],
	"scarh": [0.26, 0.13, 0.12],
	"mk4": [0.12, 0.05, 0.08],
	"m250": [0.16, 0.06, 0.10],
	"mp7": [0.10, 0.05, 0.07],
	# m14 大口径全自动（7.62 NATO DMR 高单发，2026-10-19 定案 730rpm）：
	# 单发推力比 scarh 更沉、水平漂移收窄（连发累增温和，精度优先）
	"m14": [0.30, 0.10, 0.06],
	# asval 亚音速重弹（9×39 低膛压 + 一体消音器，2026-10 定案 972rpm 连发
	# 快）：单发后坐温和（重弹比 5.56 沉、低膛压抵消——比 m4a1 略沉一档）、
	# 连发累增中等、水平漂移窄（消音特种枪精度定位）
	"asval": [0.18, 0.07, 0.08],
	# k416 5.56 步枪档（HK416 高射速 880rpm，2026-10 定案）：单发后坐 m4a1
	# 同族略沉一档（气体短行程活塞系统比直吹稳）、连发累增同 5.56 档、
	# 水平漂移窄（高射速枪横漂放大就压不住）
	"k416": [0.17, 0.08, 0.09],
	# an94 超点射 5.45 步枪（2026-10 商店枪，S12 微光赛季）：延迟后坐机制档
	# ——按压前两发由 try_fire 的 BURST_SOFT_MUL 软乘数吃掉大半垂直跳动
	# （带 cd_profile 才触发，真实弹道特征=后坐延迟到对射之后），基表给稳态
	# 600rpm 档：单发推力 5.45 轻弹 + 3.85kg 重枪体（比 k416 略沉）、连发
	# 累增温和、水平漂移窄（前两发高精度是本枪卖点）
	"an94": [0.19, 0.06, 0.09],
	# sr25 7.62 半自动 DMR（2026-10 商店枪，群星赛季）：单发推力全枪册
	# 最沉一档（7.62 NATO 重弹 + dmg 50 单发重击——比 m14 [0.30] 更沉，
	# 仅次于狙击栓动）；半自动 tap 门单发结算、无连发累增（累增系数只在
	# 按住连发时消费，auto=false 枪实际不触达）；水平漂移最窄同 m14
	# （DMR 精度定位，重枪体 + 浮置护木吸振）
	"sr25": [0.32, 0.10, 0.06],
	# k437 .300 BLK 中口径步枪（2026-10-29 商店枪，S4 现役）：单发推力
	# k416（5.56 0.17）与 scarh（7.62 0.26）之间——重弹比 5.56 沉一档、
	# 轻装药比 7.62 NATO 温和；连发累增同 5.56 档（780rpm 比 k416 880rpm
	# 慢、冲量累积更缓）；水平漂移窄一档（三角洲「压枪稳」定位 + 考证
	# 垂直 35/水平 28 比值）
	"k437": [0.20, 0.08, 0.10],
	# qcq171 9mm 冲锋枪（2026-10-30 商店枪·9×19mm，763rpm 全自动）：单发
	# 推力比 mp5（9mm 0.12）沉一档、比 uzi（0.15）稍柔——9×19 重弹头打出
	# dmg 25（全冲锋枪册最高单发）但低膛压手枪弹冲量有限 + 2.70kg 直托抵肩
	# 线（三角洲「后坐力控制 47」中位档）；连发累增 9mm 档温和；水平漂移
	# 9mm 冲锋枪窄档（763rpm 比 uzi 600rpm 快，横漂放大就压不住）
	"qcq171": [0.14, 0.06, 0.09],
	# tenglong 5.8×42mm 国产小口径步枪（2026-10-31 商店枪·QBZ-191「腾龙」，
	# 706rpm 全自动）：单发推力 m4a1/k416（5.56 0.16/0.17）与 k437
	# （.300 0.20）之间——5.8×42 DBP-191 弹能量比 5.56 沉一档（重弹头）、
	# 但 3.1kg 实枪全重 + 4 档可调托直托抵肩线抵消（三角洲面板「后坐力
	# 控制 42」中位偏稳档）；连发累增 5.56 档温和（706rpm 节拍比 k416 880
	# 慢、冲量累积更缓）；水平漂移窄档（dmg 25 低单发高弹密度的压制定位，
	# 横漂放大就压不住）
	"tenglong": [0.18, 0.07, 0.10],
	# ash12 12.7×55mm 无托重弹步枪（2026-11-01 商店枪·ASh-12，510rpm 全自动）：
	# 重弹大手感的 RECOIL 档（用户定案硬指标——单发上顶大、水平中等，对照
	# m250/shotgun 之间）：单发推力 0.42——12.7×55 亚音速重弹（33g 弹头/
	# 1655J）单发动能全枪册自动武器最沉（sr25 7.62 DMR 0.32 之上、霰弹
	# 0.9 之下的重弹档），双室制退器泄掉一部分但压不进中口径档；水平漂移
	# 0.15 中等（无托构型力臂短横摆温和、重弹侧冲大——两者相抵取中位，
	# 高于 7.62 档 0.06-0.12、低于霰弹 0.32）；连发累增 0.08 温和（510rpm
	# 慢档节拍 + 5.2-6.0kg 极厚重枪体吸能，泼水可控是三角洲 S 级评价的
	# 手感根）
	"ash12": [0.42, 0.08, 0.15],
	# qjb201 5.8×42mm 班用机枪（2026-11-02 商店枪·QJB-201，785rpm 全自动）：
	# 机枪压制档（脚架/重量压制感：上顶中低、连发累增温和——任务定案口径）：
	# 单发推力 0.14——5.8×42 小口径弹比 m250（6.8×51 0.16）轻一档，4.4kg
	# 空枪 + 两脚架 + 机枪级重型枪管抵肩持续压制（三角洲面板「后坐力控制
	# 52」中位偏好）；连发累增 0.06 温和（m250 同值——785rpm 快节拍靠
	# 重枪体+脚架压住冲量累积，泼水可控是班用机枪定位）；水平漂移 0.10
	# 与 m250 同档（弹链供弹横向拉扯 + 高射速横漂放大，机枪标准漂移）
	"qjb201": [0.14, 0.06, 0.10],
	# mcxlt .300 BLK SBR（2026-11-05 商店枪·SIG MCX Spear LT，840rpm
	# 全自动 S8 季中调整后档）：单发推力 0.19——.300 BLK 重弹头比 k416
	# （5.56 0.17）沉一档、与 k437（.300 0.20）基本同档略柔（三角洲面板
	# 「后坐力控制 44」中位偏好 + 两道火比赛级扳机 + 短行程活塞稳推——
	# 后坐控制 44 比 k437 考证 35 高一档读「更压得住」）；连发累增 0.07
	# 温和（840rpm 快节拍冲量累积被 LT 轻量化枪体的复进簧组吃住——
	# 后坐控制中位档的压制感）；水平漂移 0.09 窄档（腰射精度 57 中位
	# 偏好 + 直托抵肩线，横漂放大就压不住）
	"mcxlt": [0.19, 0.07, 0.09],
	# m3 7.62×51mm 弹链机枪（2026-11-06 商店枪·三角洲 S12「微光」赛季 M3，
	# 970rpm 全自动高射速）：机枪高射速压制档（用户定案口径——单发上顶中低、
	# 连发累增明显压制感）：单发推力 0.17——7.62 NATO 弹比 m250（6.8×51
	# 0.16）沉一档、比 scarh 步枪（7.62 0.26）轻半档（10.5kg 全枪重 + 两脚
	# 架 + 弹链机枪的持续压制构型吃掉大半冲量，三角洲面板「后坐力控制 67」
	# 机枪档偏好）；连发累增 0.07（970rpm 全枪册机枪最快节拍——比 m250/qjb201
	# 0.06 抬一档，连发累增明显才有「撕布机」压制感，靠枪重+脚架压住）；
	# 水平漂移 0.11 与 m250 0.10 同档略抬（弹链供弹横向拉扯 + 970rpm 快节拍
	# 横漂放大，机枪标准漂移）
	"m3": [0.17, 0.07, 0.11],
	# ar57 5.7×28mm 高射速步枪（2026-11-27 商店枪·三角洲 S9「回响」赛季
	# AR57，用户定案 950rpm〔面板 900〕全自动）：5.7 高初速轻弹快节拍档：
	# 单发推力 0.15——5.7×28mm 弹能量小于 5.56（k416 0.17）半档、步枪平台
	# 直托抵肩比 P90 同弹冲锋枪（0.11）沉半档（转换套件上机匣 + AR 下机匣
	# 的全尺寸枪体，三角洲面板「后坐力控制 41」中位档）；连发累增 0.07
	# （950rpm 快节拍冲量累积与 mcxlt 840rpm 同档——复进簧组吃住，弹匣在
	# 顶部的重心高沿线不影响垂直冲量）；水平漂移 0.09 窄档（腰射精度 60
	# 偏好 + 直托抵肩线，高射速横漂放大就压不住）
	"ar57": [0.15, 0.07, 0.09],
	# mk47 7.62×39mm 混血步枪（2026-12-06 商店枪·三角洲 S6 赛季 MK47，
	# CMMG Mutant 系 AK 机匣+AR 上机匣，625rpm 全自动）：7.62×39 中口径档
	# 比 akm（同弹 0.24）柔一档——AR 系直托抵肩线 + 缓冲托吃后坐（三角洲
	# 官方文案「后坐力较大」但枪体架构比木托 AKM 可控，单发上顶取 7.62
	# 步枪档低位）；连发累增 0.08（625rpm 慢节拍冲量累积温和、介于 scarh
	# 0.07 与 akm 档之间——中口径连发仍有推背感）；水平漂移 0.12（7.62×39
	# 弹侧冲比 5.56 宽一档、AR 托直线抵肩压住——官方「后坐力较大」落位）
	"mk47": [0.22, 0.08, 0.12],
	# kc17 5.45×39mm 紧凑突击步枪（2026-12-24 商店枪·三角洲 S5「破壁」KC17，
	# 原型 AM-17，740rpm 全自动/单发）：5.45 小口径低冲量——单发上顶 0.20
	# （比 akm 0.24 低一档、比 5.56 的 k416 0.17 高：三角洲面板后坐力控制
	# 53 < AKM 同级，紧凑短托抵肩更硬）；连发累增 0.08（740rpm 高射速冲量
	# 密集，取 AR 档中位）；水平漂移 0.11（ref img_10 弹道：整体向右上爬、
	# 前几发偏右——比 k416 0.09 多一档，改装后聚拢）
	"kc17": [0.20, 0.08, 0.11],
}

var player           # HDPlayer（鸭子类型：读 cam/dead，写 recoil_pitch/recoil_yaw/ads/zoom）
var world            # 世界（鸭子类型：wall_hit / ground_height）
var audio            # HDAudio（play_shot/play_reload）
var tracers          # TracerPool 实例（main 创建传入，本模块 setup+tick）
var soldiers = null  # HDSoldiers 实例（main 注入）：raycast 用它的 battlefield 契约
var _bullets: Array = []   # 飞行中的弹丸（枪口初速机制，见 try_fire/_tick_bullets）
var targets = null   # HDTargets 实例（main 注入）：命中时直接调 targets.on_hit(i) 倒靶计分
var scope_provider: Callable   # main 注入 func(gun_id)->Dictionary{"kind","zoom"}
var reserve_provider: Callable # main 注入 func(gun_id)->int：备弹弹药源（极致备弹经济，stash 库存）

var cur_id: String = ""
var ammo: int = 0
var reserve: int = 0
var reloading: float = 0.0
## 本次换弹的总时长秒（表 reload + 专属配件换弹加时；只在 start_reload 写，
## 0 = 未在换弹）——update 用它归一化换弹进度（2026-12-21 ASH-12 旋风导气）。
## 旧版按表 reload 归一化：带加时的件（M14 扩容匣 +0.4 / 旋风导气弹鼓 +0.8）
## 按下 R 后开头一段 reloading 大于表值，进度被钳在 0——观感是「按 R 后枪先
## 静止 0.4/0.8 秒才动」；现在动画铺满总时长，进度即时起步
var _reload_total: float = 0.0

var _slots := {}        # "primary"/"secondary" -> {"id","ammo","reserve"}
var _cur_slot := ""
var _guns := {}         # slot -> {"id","holder","mag","show_mag","flash","flash_mesh","top","cx"}
var _g := {}            # 当前枪数值（Guns.gun_by_id）
var fire_cd := 0.0
var _aiming := false
var _ads := 0.0
var _reload_off := Vector3.ZERO     # 换弹动画的枪体偏移/倾斜
var _reload_rot := Vector3.ZERO
var _falling_box: BoxMesh            # 掉落替身基准盒网格（非弹鼓枪；_drop_mag 每次按枪换回）
var _drum_fall: CylinderMesh         # 可拆弹鼓的鼓形掉落替身（惰性建一次，见 _drum_fall_mesh）
var _falling_mag: MeshInstance3D    # 掉落弹匣替身（主世界空间——落地后要与地面交互，留在主世界；queue_free 惰性重建）
var _belt_slide: Node3D             # 弹链滑动条（合体后追加的独立链节组，随 holder 重建）
var _engine: Node3D                 # 引擎组（极光魅影皮肤专属——合体后追加的独立
                                    # 节点；引用刷新唯一入口在 _equip，照 _belt_slide 教训）
var _stock_skin: Node3D             # 专属枪托（疾光魅影改模件——stock_mkgin，2026-11-27；
                                    # 引用刷新唯一入口在 _equip，同款教训）
var _pistons: Array = []            # 活塞头×4 可动子节点（直列四缸沿缸轴 sin 往复，
                                    # meta phase=点火相位——1&4 同相、2&3 反相）
var _engine_fx: Array = []          # 引擎发光件材质表 [{m, base, fire}]（engine_group
                                    # meta 持有，_equip 随引擎引用一并刷新）
var _insp_card: Node3D              # 白色车钥匙遥控卡道具（检视演出入画，空态隐藏）
var _exh_flame: Node3D              # 尾排喷火锥（空仓特殊检视爆缸后点亮）
var _sweep_nodes: Array = []        # 流光扫过彗星段×3（顶面→侧面演出侧面段沿车体跑）
var _sweep_mats: Array = []         # 彗星段发光材质（头亮尾淡，能量由 _tick_fx 驱动）
var _jet_nodes: Array = []          # 尾翼两侧喷气锥×2（检视高转/开火颤动点亮——拉动
                                    # 尾翼喷气互动）
var _jet_m: StandardMaterial3D      # 喷气锥发光材质（共享一枚，能量脉冲）
var _jet_trail_m: StandardMaterial3D  # 喷气拖尾半透明材质（第 2 轮验收加，
                                    #   同一 jet_e·0.8 联动）
var _blow_lamp: MeshInstance3D      # 爆缸警示灯盘（爆缸瞬间闪红，衰减熄灭）
var _blow_m: StandardMaterial3D     # 爆缸灯发光材质
var _flame_mats: Array = []         # 尾排喷火双层锥发光材质 [外焰, 内焰]
var _inspect_empty := false         # 本次检视走空仓特殊分支（ammo=0 触发时定格）
var _blown := false                 # 空仓检视爆缸事件已触发（增压拉满→爆缸一次）
var _engine_fx_keep: Array = []     # 引擎材质永久注册表（第 2 轮门禁修复）：
                                    # 每次挂载的全部引擎材质追加于此且不清空——
                                    # 重挂释放旧 holder 时材质资源绝不中生命期
                                    # 消亡，RS 侧 pending 更新（_tick_fx 逐帧写
                                    # emission_energy_multiplier）永远命中活 RID，
                                    # 退出 teardown 不再刷 Parameter "material"
                                    # is null（全量探针 84 条 → 0 实证见门禁记录）
var _engine_jolt := 0.0             # 开火联动颤动能量（try_fire 置 1.0，此处衰减）
var _engine_phase := 0.0            # 活塞往复相位（rad；直列四缸 1&4 同相 2&3 反相）
var _engine_rpm := 0.0              # 平滑转速 0..1（检视包络驱动，帧间缓变）
var _wing_node: Node3D              # 尾翼可动节点（gt_wing——检视尾翼段 rotation.x
                                    # 弹簧偏转；引用刷新唯一入口 _equip，照引擎组
                                    # 教训：enter 不清引用）
var _wing_hand: Node3D              # 拉翼手替身（复用 _build_hand 构造的第二实例，
                                    # 挂 vm 相机——独立路径不污染换弹手 _hand）
var _wing_ang := 0.0                # 翼面当前偏转角（度；拉拽下压/回弹弹簧状态）
var _wing_vel := 0.0                # 翼面角速度（度/s；松手回弹初速置
                                    # WING_RELEASE_VEL 欠阻尼晃停）
var _wing_pulls_done := 0           # 本检视已触发拉拽次数（0..2；拉1/拉2 起点边沿
                                    # +1，同步注入 _engine_jolt+声浪回应）
var _wing_prev_pull := false        # 上一帧翼是否处下压段（松手边沿检测——回弹
                                    # 初速只在压段→自由段跳变时置一次）
var _inspect_t := 0.0               # 检视剩余秒（>0 = 检视中；开火/换弹/切枪/ADS 打断）
var _inspect_prev := false          # I 键边沿检测（只按 is_action_pressed 读法）
var _belt_path := PackedVector3Array()  # 供弹弧折线点阵（贝塞尔细采样+HOLD_DELTA 烘焙）
var _belt_len := 0.0                # 供弹弧总长（滑动循环周期）
var _belt_pitch := 0.0              # 链距（每发推进步长=弧长/节数）
var _belt_off := 0.0                # 当前弧长偏移
var _belt_target := 0.0             # 目标弧长偏移（每发 +链距）
var _eject_pool: Array = []         # 抛壳池 {mi,vel,spin,t}（vm 世界空间）
var _eject_i := 0
var _eject_t := -1.0                # 栓机循环倒计时（>0 蓄抛）
var _hand: Node3D                   # 换弹手部替身（vm 相机子节点，与枪架同级同世界，仅换弹可见）
var _idle_hands: Node3D             # 常驻第一人称双手/前臂（正常持枪可见）
var _falling_vel := Vector3.ZERO
var _mag_scale := Vector3.ONE   # 掉落匣替身按枪种弹匣尺寸的缩放（渐隐时保持比例）
var _falling := false
var _mag_landed := false
var _mag_rest_t := 0.0
var _flash_t := 0.0
var _im_pool: Array = []   # 命中火花对象池 {mi, t}
var _im_i := 0
var _slot1_prev := false   # 切枪/换弹键边沿检测（只按 is_action_pressed）
var _melee_prev := false   # X 拔刀/收刀边沿检测（2026-11-01 近战槽）
var _stab_t := 0.0         # 突刺前冲动画进度（1→0）
var _slot2_prev := false
var _reload_prev := false
var _fire_prev := false    # 开火键边沿检测：半自动/栓动（表 auto=false）只认
                           # tap 边沿开火——按住不连发（假半自动根治）
var _press_shots := 0      # 本次扳机按压内已发数（cd_profile 射速档案的档位
                           # 索引；松开扳机/切枪/换弹归零——超点射「再按又是
                           # 新的一对」；不带档案的枪不消费此计数，零行为变化）
var _release_t := 1.0      # 扳机松开累计秒（满 PROFILE_RESET_T 才复位射速档案）
const PROFILE_RESET_T := 0.25
var _trig_delay := 0.0     # 扳机蓄力剩余秒（表 trigger_delay>0 的枪——M250 弹链
                           # 机枪 0.5s：按下先蓄力再出第一发，松开/切枪复位重蓄）
var _burst_left := 0       # 三连发剩余发数（表 burst>0 的枪——MK4：点一下边沿
                           # 起一个点射，打完为止；换弹/没弹/切枪中止，按住不重复）
var _burst_cd_ov := 0.0    # 配件覆写的轮内间隔秒（SR25 套件 burst_cd_to；0=无覆写）
var _kit_gap_ov := 0.0     # 配件覆写的轮间锁秒（SR25 套件 burst_gap_to；0=无覆写）
var _kit_cd_ov := 0.0      # 配件覆写的全自动节拍秒（只服务 SR25 套件 cd_to，update
                           # 每帧刷新；0=无覆写）。ASH-12 旋风导气的射速覆写不走这条
                           # 变量——在 _cd_after_shot 内按需判定（直调 try_fire 的
                           # 探针/测试不经 update，读它会拿到陈旧值）
var _an94_burst_mode := false  # AN-94 三连发模式（B 键切换，2026-10-31 用户定案；
                               # 枪自带无需配件——真实 AN-94 就有模式切换）
var _kit_burst_mode := false  # SR25 套件开火模式（false=全自动缺省 / true=三连发，
                              # B 键切换——2026-10-26 用户三次定案）
var _burst_gap := 0.0      # 轮间锁剩余秒（表 burst_gap：点射打完后的强制间隔——
                           # 三角洲 MK4 实测 ~100ms，锁内起不了新点射）


func setup(player, world, audio, tracers) -> void:
	self.player = player
	self.world = world
	self.audio = audio
	self.tracers = tracers
	_setup_fx()
	_ensure_falling_mag()
	_ensure_idle_hands()


## 进场：按 loadout 建两把枪模（常驻相机下，切枪只切可见性不重建）、装 primary。
## 弹匣仍免费给满；备弹不再免费送——改由弹药源（main 注入 reserve_provider →
## stash 极致备弹库存）提供，未注入回 0；局终 main 用 slot_snapshots() 回收
func enter(loadout: Dictionary) -> void:
	_save_cur()
	_slots = {}
	_cur_slot = ""
	cur_id = ""
	_g = {}
	ammo = 0
	reserve = 0
	reloading = 0.0
	fire_cd = 0.0
	_press_shots = 0   # 进场清零按压计数（cd_profile 射速档案档位）
	_trig_delay = 0.0  # 进场清零扳机蓄力（trigger_delay）
	_burst_left = 0    # 进场清零三连发计数（burst）
	_an94_burst_mode = false   # 进场回超点射缺省（B 切换不跨局）
	_burst_gap = 0.0   # 进场清零轮间锁（burst_gap）
	_ads = 0.0
	_aiming = false
	_reload_off = Vector3.ZERO
	_reload_rot = Vector3.ZERO
	_falling = false
	_mag_landed = false
	_belt_off = 0.0
	_belt_target = 0.0
	_eject_t = -1.0
	_inspect_t = 0.0     # 进场清检视/引擎动态（引用不清——见下）
	_inspect_prev = false
	_inspect_empty = false
	_blown = false
	_engine_jolt = 0.0
	_engine_rpm = 0.0
	_engine_phase = 0.0
	_wing_ang = 0.0      # 尾翼段动态一并清零（翼角/角速度/拉拽计数；引用同款不清）
	_wing_vel = 0.0
	_wing_pulls_done = 0
	# 注意：不清 _belt_slide——同枪复用 holder 时不重挂滑条，成员引用由
	# _equip 末尾从 _guns[slot]["belt"] 刷新（清空=复用路径引用永久丢失，
	# 2026-11-03 用户「没看见弹链滑动」的真根因）。_engine 同款教训：不清
	# 引用，_equip 唯一刷新点（2026-11-20 极光魅影引擎组照抄）——_wing_node/
	# _wing_hand 同规矩（引用不清、动态清零，翼角复位在 _equip 接管时做）
	_hide_hand()
	_hide_wing_hand()
	_bullets.clear()   # 换场/重置：飞行中弹丸清空（曳光 hide_all 同帧收）
	if tracers != null:
		tracers.hide_all()
	for s in _im_pool:
		s["t"] = 0.0
		s["mi"].visible = false
	if _falling_mag != null:
		_falling_mag.visible = false
	for slot in ["primary", "secondary"]:
		var gid: String = str(loadout.get(slot, ""))
		if gid == "":
			continue
		# 专属配件弹容并入进场装填（2026-12-21 ASH-12 旋风导气 60 发弹鼓）：此前
		# 这里内联只认两支（M14 扩容匣→30、SR25 套件→mag_to），与 _mag_cap() 是
		# 两份同逻辑——每加一个改弹容的配件都要同步改两处。统一走 _mag_cap(gid)：
		# 必须按 gid 传参——此时 cur_id 未设、_g 已清空，函数内不能读「当前枪」
		# （历史事故：2026-10-27 SR25「开局只装 25 发」= 套件 mag_to 没进这段）
		var cap0 := _mag_cap(gid)
		_slots[slot] = {"id": gid, "ammo": cap0,
				"reserve": _reserve_for_gun(gid)}
		# 同槽换了枪才重建枪模；同枪复用已有 holder（重复进场不堆积）。
		# 旧枪模释放前先隐身：queue_free 到帧末才生效，不隐身会同帧新旧两把
		# 枪模叠影一帧（切枪链上唯一的实存渲染缺陷，2026-10 黄壳排查中修掉）
		if _guns.has(slot) and (str(_guns[slot]["id"]) != gid \
				or bool(_guns[slot].get("sup", false)) != _sup_on(gid) \
				or bool(_guns[slot].get("eng", false)) != _engine_on(gid) \
				or _guns[slot].has("diamond") != _diamond_on(gid) \
				or _guns[slot].has("stock_skin") != _stock_skin_on(gid) \
				or str(_guns[slot].get("skin_key", "")) != _skin_key(gid) \
				or str(_guns[slot].get("mods_key", "")) != _mods_key(gid) \
				or str(_guns[slot].get("fit_key", "")) != _fit_key(gid)):
			# 引擎态并入重建条件（2026-11-20）：大厅装配/卸下极光魅影后再
			# 进场，同枪 id 也必须重挂枪模——皮肤引擎组是装配时刻的快照。
			# 钻石态并入（2026-11-20）：流光↔钻石变体互切同枪 id 也重挂
			# ——透明蒙皮+棱面件同为装配时刻快照。
			# 专属托态并入（2026-11-27）：装配/卸下疾光魅影同枪 id 也重挂
			# ——改模是装配时刻的快照（原托摘除+stock_mkgin 挂载同链）
			# 变体键并入（2026-11-28 刀2）：流光↔流光同枪换装配变体也重挂
			# ——整枪重涂与专属托材质都吃 skin_paint_of（快照），布尔态
			# （diamond/stock_skin）在流光互切时全都不变，比对材质指纹补
			# 触发（_skin_key；shot_skin_variant_a/b 同色旧案根治）
			# 专属配件键并入（2026-12-21 ASH-12 旋风导气）：专属配件视觉件是建枪
			# 时刻的快照（枪匠读环境变量）——同枪 id 买了/退了配件再进场也重挂。
			# 此前不在条件里：M14 护木扩容匣/MK4 全自动枪管/骨架托都要重启进程
			# 才在局内见件（先例缺陷，本次一并修正）
			# 通用配件键并入（2026-12-25）：瞄具/前握把/后握把/增高架也是建枪时刻的
			# 快照——大厅换镜再出击必须重挂（旧版同枪复用旧镜体），靶场临时装配件同链
			var old: Dictionary = _guns[slot]
			var old_holder: Node3D = old["holder"]
			old_holder.visible = false
			old_holder.queue_free()
			(old["flash"] as OmniLight3D).queue_free()
			(old["flash_env"] as OmniLight3D).queue_free()   # 主世界镜像灯随旧枪一并释放
			_guns.erase(slot)
		if not _guns.has(slot):
			_mount_slot(slot)
	# 近战刀槽（2026-11-01 用户定案）：默认战术匕首，恒有恒带（不读 loadout、
	# 不吃库存/弹种），X 拔刀；ammo/reserve 用 -1 哨兵（HUD 显示 ∞、开火门
	# 走近战专用分支不查弹）
	_slots["melee"] = {"id": "knife", "ammo": -1, "reserve": -1}
	if not _guns.has("melee"):
		_mount_slot("melee")
	_equip("primary")
	if _slots.is_empty():
		for k in _guns:
			var g0: Dictionary = _guns[k]
			(g0["holder"] as Node3D).visible = false


func update(dt: float) -> void:
	_tick_fx(dt)
	_tick_bullets(dt)
	if player == null or player.dead or player.cam == null:
		return
	_update_melee_reach()   # 刀刺程指示（环 + 准星点亮）；早退分支前更新
	# 本帧相机摆位先钉进 vm 相机（幂等，同帧重复同步零代价）：try_fire 的
	# 曳光起点 muzzle_world、掉匣落点全靠「holder.to_global=主世界坐标」
	# 这条不变量，而它成立的唯一前提是 vm 相机 transform == 主相机 transform
	if player.has_method("sync_vm"):
		player.sync_vm()
	# 追赶式冷却：不 clamp 到 0、允许负结转（try_fire 里 += cd 配对）——
	# 逐帧减法 + 帧门曾把实际射速压到 ceil(60·cd) 帧的离散档（60fps 下全册
	# 只剩九档射速、多枪撞档），结转后晚过门多等的帧量在下一发补回，长程
	# 射速收敛到表值 1/cd。闲置不攒盈余（松手/换弹/没弹 clamp，见开火门处）
	fire_cd -= dt
	var slot_before := _cur_slot
	# R 换弹 / Digit1·Digit2 切枪：边沿检测（只按 is_action_pressed，onfoot 同款读法）
	var r_now := Input.is_action_pressed("hd_reload")
	if r_now and not _reload_prev:
		start_reload()
	_reload_prev = r_now
	var s1_now := Input.is_action_pressed("hd_slot1")
	if s1_now and not _slot1_prev:
		_equip("primary")
	_slot1_prev = s1_now
	# X 拔刀/收刀（近战槽）：刀 ⇄ 主武器（无主则副）
	var xm_now := Input.is_action_pressed("hd_melee")
	if xm_now and not _melee_prev:
		if _cur_slot == "melee":
			_equip("primary" if _slots.has("primary") else "secondary")
		else:
			_equip("melee")
	_melee_prev = xm_now
	var s2_now := Input.is_action_pressed("hd_slot2")
	if s2_now and not _slot2_prev:
		_equip("secondary")
	_slot2_prev = s2_now
	# 开火门（置于此、先于切枪 return：切枪当帧不丢拍——_equip 已把
	# cur_id/_g/ammo 全部换就绪，开火只读这些；弹匣/摆位才留给下一帧）：
	# 全自动 = 按住连发；半自动/栓动（表 auto=false）只认 tap 边沿开火，
	# 按住不连发。没弹自动换弹。门带 FIRE_GATE 残差容差；闲置（不可触发/
	# 换弹/没弹）时冷却 clamp 归零——松手重置节拍，负盈余不攒出偷跑
	var fire_pressed := Input.is_action_pressed("hd_fire")
	if not fire_pressed:
		# 松开扳机满 PROFILE_RESET_T 才复位按压计数（cd_profile 档位回零——再按又是
		# 一组新的超点射）。旧版一松就复位：AN-94 每秒狂点 6 下 = 次次都是 1800rpm
		# 三连，持续火力 1080rpm 超过全场所有枪；不带档案的枪无感
		_release_t += dt
		if _release_t >= PROFILE_RESET_T:
			_press_shots = 0
		_trig_delay = 0.0  # 松开同时放弃蓄力：再按重新蓄满（M250 0.5s）
	else:
		_release_t = 0.0
	var fire_tap := fire_pressed and not _fire_prev
	_fire_prev = fire_pressed
	# SR25 全自动套件（SR25_MODS.fullauto，2026-10-26 用户定案）：覆写 auto/burst
	# ——装上后 auto=true 按住连发 + burst=2（扳机每起新边沿补一个两发点射）；
	# 未装 = 原厂半自动（auto=false 走 tap 门，burst=0 无点射）
	var sr25_kit := cur_id == "sr25" and _m14_mod("fullauto")
	var auto_now := bool(_g.get("auto", true)) or bool(_g.get("melee", false)) \
			or (sr25_kit and bool(Guns.SR25_MODS["fullauto"]["auto_to"]))
	var fire_ok := fire_pressed if auto_now else fire_tap
	# 三连发（表 burst，2026-10-25 MK4 用户定案）：点一下边沿起一个 N 发点射，
	# 打完为止（松手不打断——点射一旦扣出就完成）；按住不重复、点射中再点无效。
	# 轮间锁（burst_gap，三角洲实测 0.1s：单轮内 ~1200rpm 0.05s 间隔、打完后约
	# 100ms 才能点下一轮——面板 800rpm 即含间隔的平均值）：锁内起不了新点射。
	# 全自动解锁走配件（m14_mods_provider 注入 autobarrel——存储链与 M14 同源）
	var burst_n := int(_g.get("burst", 0))
	if cur_id == "an94" and _an94_burst_mode:
		burst_n = 3   # AN-94 三连发模式（B 切换）：走 MK4 式点射分支
	if sr25_kit and _kit_burst_mode:
		burst_n = int(Guns.SR25_MODS["fullauto"]["burst_to"])
		_burst_cd_ov = float(Guns.SR25_MODS["fullauto"]["burst_cd_to"])
		_kit_gap_ov = float(Guns.SR25_MODS["fullauto"]["burst_gap_to"])
	else:
		_burst_cd_ov = 0.0
		_kit_gap_ov = 0.0
	_kit_cd_ov = float(Guns.SR25_MODS["fullauto"]["cd_to"]) if sr25_kit else 0.0
	if _burst_gap > 0.0:
		_burst_gap = maxf(0.0, _burst_gap - dt)
	if burst_n > 0:
		var mod_auto := str(cur_id) == "mk4" and m14_mods_provider != null \
				and bool(m14_mods_provider.call("autobarrel"))
		if sr25_kit:
			# SR25 套件三连发模式（B 切换）：MK4 式——边沿起三发、打完为止、
			# 轮间锁内不起射；先压 fire_ok=false（auto 缺省真值会漏成按住
			# 连发——MK4 改造同款坑）；全自动模式下本分支不进（burst_n=0）
			fire_ok = false
			if fire_tap and _burst_left <= 0 and _burst_gap <= 0.0:
				_burst_left = burst_n
			if _burst_left > 0:
				fire_ok = true
		elif mod_auto:
			fire_ok = fire_pressed   # 全自动枪管：按住连发（burst 字段让位）
		else:
			fire_ok = false   # 三连发原厂：按住不连发（点射由内部计数驱动）
			if fire_tap and _burst_left <= 0 and _burst_gap <= 0.0:
				_burst_left = burst_n   # 锁清零帧才可起新点射（严格 >0 都锁）
			if _burst_left > 0:
				fire_ok = true
	# 扳机蓄力（表 trigger_delay，2026-10-24 M250 用户定案 0.5s）：按下边沿起蓄，
	# 蓄满前不出弹；全自动蓄力结束后连发节拍照旧（cd 路径零改动）。完成判据带
	# FIRE_GATE 残差容差——浮点逐帧递减的尾差不算额外一帧延迟（射速门同套路）
	var trig_d := float(_g.get("trigger_delay", 0.0))
	if fire_tap and trig_d > 0.0:
		_trig_delay = trig_d
	if _trig_delay > 0.0:
		_trig_delay = maxf(0.0, _trig_delay - dt)
		if _trig_delay > FIRE_GATE:
			fire_ok = false   # 蓄力中——当帧不出弹（蓄满帧即放行开火）
	if fire_ok and fire_cd <= FIRE_GATE and reloading <= 0.0:
		# 刀（melee，ammo=-1 哨兵）必须 bypass 外层弹药门：实机开火走这条
		# update 路径，旧版 ammo>0 不成立 → start_reload（刀内 no-op）→
		# 实机一刀都刺不出（2026-12-27 用户「假人没有掉血」实锤；回归直调
		# try_fire 绕过此门所以全绿）。try_fire 内部自带 melee 分流 +
		# 冷却/换弹门，这里放行即可
		if ammo > 0 or bool(_g.get("melee", false)):
			try_fire()
		else:
			start_reload()
	elif not fire_ok or reloading > 0.0 or ammo <= 0:
		fire_cd = maxf(fire_cd, 0.0)
	if _cur_slot != slot_before:
		return   # 本帧切了枪：弹匣/摆位留给下一帧，别去摆旧枪
	var g := _cur_gun()
	if g.is_empty() or cur_id == "":
		return
	# ADS：按住右键开镜；进度与倍率每帧写给玩家（FOV=75/zoom 在玩家侧算）
	# 开镜速度 ×配件 ads_mul（M14 战术护木 +25%——_mod_muls）
	_aiming = Input.is_action_pressed("hd_scope")
	_ads = move_toward(_ads, 1.0 if _aiming else 0.0,
			dt * ADS_SPEED * _mod_muls().y)
	player.ads = _ads
	player.zoom = current_zoom()
	# 检视（2026-11-20 MK4「极光魅影」I 键「引擎启动」演出——考证 item5：端游
	# 三角洲检视默认键位 I（可自定义），第 1 轮验收纠偏旧 J 键；新增动作不改
	# 既有键）：I 边沿起检视；门=引擎组在位（皮肤专属，他枪按 I 无效零改动）
	# + 非换弹/非 ADS/非开火中（含点射轮内/扳机蓄力不检）。ammo=0 空仓按下
	# 走特殊分支（机械增压拉满→爆缸→尾排喷火——考证空仓检视演出）。检视被
	# 开火/换弹/切枪（_equip 清）/ADS 打断即清计时收回
	var i_now := Input.is_action_pressed("hd_inspect")
	if i_now and not _inspect_prev and _engine != null and reloading <= 0.0 \
			and not _aiming and not fire_pressed and _burst_left <= 0 \
			and _trig_delay <= FIRE_GATE and _ads < 0.3:
		_inspect_empty = ammo <= 0   # 先定分支再取总时长（尾翼段只在普通有弹检视追加）
		_inspect_t = _inspect_total()
		_blown = false
		if audio != null and audio.has_method("play_engine"):
			# 引擎点火声浪（hd_audio ENGINE_TUNE ~1.5s）；空仓分支机械增压
			# 拉满档（播放音高 ×1.4——增压器啸叫）
			audio.play_engine(1.4 if _inspect_empty else 1.0)
	_inspect_prev = i_now
	if _inspect_t > 0.0 and (reloading > 0.0 or _aiming or fire_pressed):
		_inspect_t = 0.0
	# 换弹动画：枪体下倾 → 0.25~0.55 旧匣脱落坠地（手跟到脱离点甩开）
	# → 0.55~0.85 新匣滑入（0.55~0.75 手托匣上抬 / 0.75~0.85 手压拍合）→ 手离场
	var mag: MeshInstance3D = g["mag"]
	var show_mag: bool = g["show_mag"]
	var mag_pos: Vector3 = g.get("mag_pos", MAG_POS)   # 新枪弹匣位（缺省=旧五枪值）
	if reloading > 0.0:
		reloading -= dt
		# 进度按本次换弹总时长归一化（_reload_total = 表 reload + 配件加时；见其
		# 声明注）。兜底仍取表 reload：只有 start_reload 会置 reloading>0，正常
		# 不会走到兜底
		var total: float = _reload_total if _reload_total > 0.0 else float(_g.get("reload", 1.5))
		var prog: float = clampf(1.0 - reloading / maxf(total, 0.01), 0.0, 1.0)
		var dip := sin(prog * PI)
		_reload_off = Vector3(0.03 * dip, -0.09 * dip, 0.05 * dip)
		_reload_rot = Vector3(4.0 * dip, 0.0, 26.0 * dip)
		if prog >= 0.25 and prog < 0.55:
			mag.visible = false
			if not _falling:
				_falling = true
				_drop_mag()
		elif prog >= 0.55 and prog < 0.85:
			# 新匣从下方滑入（插到 0.85 正好归位）
			var k := clampf((prog - 0.55) / 0.30, 0.0, 1.0)
			mag.visible = show_mag
			mag.position = mag_pos + Vector3(0.0, -0.12 * (1.0 - k), 0.0)
		else:
			mag.visible = show_mag
			mag.position = mag_pos
			_falling = false
		if reloading <= 0.0:
			reloading = 0.0
			var mag_n: int = _mag_cap()
			var taken: int = mini(mag_n - ammo, reserve)
			ammo += taken
			reserve -= taken
			mag.visible = show_mag
			mag.position = mag_pos
			_hide_hand()
			reloaded.emit()
		else:
			_update_reload_hand(prog)
	else:
		_hide_hand()
		_reload_off = Vector3.ZERO
		_reload_rot = Vector3.ZERO
		mag.visible = show_mag
		mag.position = mag_pos
		_falling = false
	# 枪架摆位：肩射腰射位 ↔ 瞄准位（胸前提枪机制已按用户要求整体移除）。
	# 开镜 lerp 终点默认枪顶 AABB 对准星正下方（onfoot 同款）；3× 以上
	# 高倍镜开镜到位后隐藏枪模（镜筒贴脸挡屏，FOV 一缩还会放大数倍）。
	# 红点镜例外：改按 aim_y（挂枪时记的镜窗中心 local y）让窗中心过屏幕
	# 中心——HUD 红点画在屏幕正中，旧 AABB 顶公式把整扇窗吊在准星下方
	# 12mm，红点悬在玻璃窗外上方＝用户反馈「准星飞出镜子外」；窗中心在
	# 枪身局部 x=0，x 终点随之归零。其它镜/机瞄不记 aim_y，摆位零改动
	var holder: Node3D = g["holder"]
	holder.visible = not (_aiming and _ads > 0.9 and current_zoom() >= HIDE_ZOOM)
	var ads_pos := Vector3(-GUN_SCALE * float(g["cx"]),
			-0.012 - GUN_SCALE * float(g["top"]), GUN_ADS_Z)
	if g.has("aim_y"):
		ads_pos = Vector3(0.0, -GUN_SCALE * float(g["aim_y"]), GUN_ADS_Z)
	_stab_t = maxf(0.0, _stab_t - dt * 5.0)
	# 检视姿态（极光魅影引擎启动·加长演出 9.5s 三段——第 1 轮验收：对照考证
	# 8~13s 加长 + 补「顶面→侧面翻转依次展示+流光沿车体扫过」段；2026-11-27
	# 追加尾翼段后仍按引擎段时基——引擎段三段位姿逐帧不变，尾翼段 eng_ph 定
	# 格 1.0=枪回平持（手拉演出在平持姿态下进行））：起检 14% 缓入上举进顶面
	# 展示 → 40%~56% 翻转侧面展示 → 88% 起缓出收回——smoothstep 包络与换弹
	# 偏移同槽叠加共存（检视门禁换弹，同帧叠加只在打断残帧出现，无冲突）；
	# 空仓特殊分支整段定格顶面引擎舱（爆缸/喷火全程可读，且无尾翼段）
	var insp_off := Vector3.ZERO
	var insp_rot := Vector3.ZERO
	if _inspect_t > 0.0 and reloading <= 0.0:
		var pose := _inspect_pose(clampf(
				1.0 - (_inspect_t - _wing_extra()) / _inspect_dur(),
				0.0, 1.0))
		insp_off = pose[0]
		insp_rot = pose[1]
		# 尾翼段摆位（2026-11-27 probe 实拍判图：平持位枪尾翼在画面右下角
		# 外、拉翼演出不可读——追加「尾翼展示位姿」：后仰收中拉近，枪尾翼
		# 横贯画面下沿（考证清单12）；摆入 0.10~0.45s 与手入场同步，WING_HIDE_T
		# 起 0.45s 摆出回平持衔接收枪；空仓分支无尾翼段（_wing_extra=0 不进）
		var wtot_p := _wing_extra()
		if _inspect_t <= wtot_p:
			var wt_p := wtot_p - _inspect_t
			var wk := 0.0
			if wt_p < 0.45:
				var kk := clampf((wt_p - 0.10) / 0.35, 0.0, 1.0)
				wk = kk * kk * (3.0 - 2.0 * kk)
			elif wt_p < WING_HIDE_T:
				wk = 1.0
			else:
				var ko := clampf((wt_p - WING_HIDE_T)
						/ (WING_DUR - WING_HIDE_T), 0.0, 1.0)
				wk = 1.0 - ko * ko * (3.0 - 2.0 * ko)
			insp_off = INSPECT_WING_OFF * wk
			insp_rot = INSPECT_WING_ROT * wk
	# 弹鼓腰射位偏移（2026-12-21 ASH-12 60 发弹鼓，见 KIT_HIP_OFF）：只加在腰射
	# 位起点、随 _ads 淡出；缺键/零向量 = 原算式逐位不变
	var hip_off: Vector3 = g.get("hip_off", Vector3.ZERO)
	# 套件腰射转角（见 KIT_HIP_ROT 注）：同 hip_off，只加在腰射位起点、随 _ads 淡出；
	# 缺键/零向量 = 原算式逐位不变
	var hip_rot: Vector3 = g.get("hip_rot", Vector3.ZERO)
	holder.position = (GUN_HIP_POS + hip_off).lerp(ads_pos, _ads) + _reload_off \
			+ insp_off + Vector3(0.0, -0.012 * _stab_t, -0.075 * sin(_stab_t * PI))
	holder.rotation_degrees = (GUN_HIP_ROT + hip_rot).lerp(Vector3.ZERO, _ads) + _reload_rot \
			+ insp_rot
	_update_idle_hands(holder)
	# 枪口火光衰减
	if _flash_t > 0.0:
		_flash_t -= dt
		if _flash_t <= 0.0:
			var flash: OmniLight3D = g["flash"]
			var flash_mesh: MeshInstance3D = g["flash_mesh"]
			flash.visible = false
			flash_mesh.visible = false
			(g["flash_env"] as OmniLight3D).visible = false   # 主世界镜像闪光同灭


## 开一发：弹数/射线/曳光/伤害结算/后坐力/火光/枪声（按住自动连发）
## 射速档案取值（2026-10 AN-94 超点射机制，纯增量）：本次按压已打
## _press_shots 发，则下一发冷却 = cd_profile 第 mini(_press_shots-1, 末位)
## 位（越界取末值）；无档案 = 单 cd（原路径，其余 18 把枪行为逐字不变）。
## 按压计数在 update（松开扳机）/_equip（切枪）/start_reload（换弹）归零
func _cd_after_shot() -> float:
	var prof: Array = _g.get("cd_profile", [])
	if not prof.is_empty():
		return float(prof[mini(_press_shots - 1, prof.size() - 1)])
	if _burst_left > 0:
		if _burst_cd_ov > 0.0:
			return _burst_cd_ov   # 配件覆写轮内间隔（SR25 套件 1069rpm）
		return float(_g.get("burst_cd", 0.05))   # 点射轮内间隔（缺省 1200rpm；三角洲 MK4 实测）
	# ASH-12 旋风导气（2026-12-20 用户定案 1200 发每分）：射速覆写在这里按需判定，
	# 不接 _kit_cd_ov——那个变量每帧只在 update 刷新，直调 try_fire 的探针/测试
	# 不经 update 会读到陈旧值（例：SR25 套件局后直接换枪）。必须排在 _kit_cd_ov
	# 判定之前，否则陈旧的 SR25 节拍会抢先。ash12 无射速档案无点射，上面两支不进
	if cur_id == "ash12" and _m14_mod("cyclone"):
		return float(Guns.ASH12_MODS["cyclone"]["cd_to"])
	if _kit_cd_ov > 0.0:
		# SR25 套件全自动模式节拍覆写（cd_to=1069rpm）。该变量只服务 SR25 套件、
		# 只在 update 刷新——ASH-12 旋风导气不走它，见上
		return _kit_cd_ov
	return float(_g.get("cd", 0.13))


## 近战突刺（2026-11-01 战术匕首）：2.2m 短射线，命中士兵走 hit_enemy
## （main 按 6 级穿透、甲伤=伤害结算）、命中假人直扣（同参数）；刃风音 +
## 突刺前冲动画 + 小后坐；无弹药无曳光无火光
## 刀刺程指示（2026-12-27 用户「够不到太远，又没有范围」）：地面刺程环 +
## 准星点亮——环半径 = 刺程表值，随玩家走；准星朝向可刺目标（士兵/假人）
## 时 HUD 点亮。环在 setup 懒建（刀装上才可见）
var _reach_ring: MeshInstance3D

func _update_melee_reach() -> void:
	var on := cur_id == "knife"
	if _reach_ring == null and on:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		var rr: float = float(_g.get("range", 3.0))
		tm.inner_radius = rr - 0.025
		tm.outer_radius = rr + 0.025
		var rm := StandardMaterial3D.new()
		rm.albedo_color = Color(1.0, 0.7, 0.36, 0.4)
		rm.emission_enabled = true
		rm.emission = Color(1.0, 0.7, 0.36)
		rm.emission_energy_multiplier = 0.5
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tm.material = rm
		ring.mesh = tm
		ring.name = "melee_reach_ring"
		ring.visible = false
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		_reach_ring = ring
	if _reach_ring != null:
		_reach_ring.visible = on
		if on:
			_reach_ring.position = player.pos + Vector3(0, 0.05, 0)
	var in_reach := false
	if on:
		var h := raycast_all(player.cam.global_position,
				-player.cam.global_transform.basis.z, float(_g.get("range", 3.0)))
		in_reach = str(h.get("type", "")) in ["soldier", "soldier_head", "target"]
	melee_reach.emit(on, in_reach)


func _melee_swing() -> void:
	fire_cd = float(_g.get("cd", 0.45))
	_stab_t = 1.0
	var from: Vector3 = player.cam.global_position
	var dir: Vector3 = -player.cam.global_transform.basis.z
	var h := raycast_all(from, dir, float(_g.get("range", 2.2)))
	var kind := str(h.get("type", ""))
	var dmg := float(_g.get("dmg", 60.0))
	if kind == "soldier" or kind == "soldier_head":
		var head := kind == "soldier_head"
		hit_enemy.emit(kind, int(h["i"]), Vector3(h["point"]),
				dmg * (HEADSHOT_MUL if head else 1.0), head)
	elif kind == "target" and targets != null:
		targets.on_hit(int(h["i"]), dmg, dmg, 99)   # 刀无视护甲等级（与刺兵同口径）
	fired.emit()
	var rc2: Array = RECOIL.get("knife", [0.35, 0.06, 0.03])
	player.recoil_pitch += deg_to_rad(float(rc2[0])) * 0.6
	player.recoil_yaw += deg_to_rad(randf_range(-float(rc2[2]), float(rc2[2])))
	player.recoil_cool = 0.0
	if audio != null:
		audio.play_shot("knife")


## 战术匕首建模（2026-11-01 近战槽默认刀）：全长 ~0.33m——主刃+收窄刃尖+
## 血槽线+护手+三环防滑柄+配重柄首；grip_hold=柄顶锚（对齐契约）
static func _knife_build() -> Node3D:
	var root := Node3D.new()
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.72, 0.74, 0.78)
	steel.metallic = 0.9
	steel.roughness = 0.28
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.1, 0.11, 0.12)
	dark.roughness = 0.7
	dark.metallic = 0.3
	_kpart(root, steel, Vector3(0.016, 0.03, 0.15), Vector3(0.0, 0.0, -0.135))    # 主刃
	_kpart(root, steel, Vector3(0.012, 0.022, 0.05), Vector3(0.0, -0.004, -0.235))  # 刃尖
	_kpart(root, dark, Vector3(0.018, 0.008, 0.11), Vector3(0.0, 0.009, -0.13))   # 血槽
	_kpart(root, dark, Vector3(0.05, 0.014, 0.016), Vector3(0.0, 0.0, -0.05))     # 护手
	_kpart(root, dark, Vector3(0.024, 0.03, 0.1), Vector3(0.0, 0.0, 0.008))       # 柄芯
	for k in 3:   # 防滑环
		_kpart(root, steel, Vector3(0.026, 0.032, 0.006),
				Vector3(0.0, 0.0, -0.032 + 0.022 * float(k)))
	_kpart(root, steel, Vector3(0.026, 0.034, 0.02), Vector3(0.0, 0.0, 0.07))    # 柄首配重
	var grip := Node3D.new()
	grip.name = "grip_hold"
	grip.position = Vector3(0.0, 0.016, 0.01)
	root.add_child(grip)
	return root


static func _kpart(root: Node3D, mat: StandardMaterial3D, size: Vector3, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	root.add_child(mi)


## 弹链滑动条挂载（合体后追加——unibody 已成型，新子节点保持独立可动画）：
## 沿 BELT_FEED 贝塞尔弧等弧长铺满 links 节（弧参数=原静态链三点原值），
## 每发整组沿弧推进一个链距、走满整弧回绕——链节 identical+等距铺满 →
## 回绕不可见 = 连续供弹。坐标= builders 局部 + HOLD_DELTA 烘焙对齐
func _mount_belt_slide(gun: Node3D, gid: String) -> Node3D:
	_belt_slide = null
	_belt_off = 0.0
	_belt_target = 0.0
	_belt_path = PackedVector3Array()
	_belt_len = 0.0
	if not BELT_FEED.has(gid):
		return null
	var bf: Dictionary = BELT_FEED[gid]
	var brs := StandardMaterial3D.new()
	brs.albedo_color = Color(0.72, 0.58, 0.2)
	brs.metallic = 0.85
	brs.roughness = 0.35
	var a: Vector3 = bf["a"]
	var c: Vector3 = bf["c"]
	var b: Vector3 = bf["b"]
	var d := _hold_delta(gid)
	# 贝塞尔细采样（66 点）+ HOLD_DELTA 烘焙 → 折线点阵与累积弧长
	var raw := PackedVector3Array()
	for i in 66:
		var t := float(i) / 64.0
		raw.append(a.lerp(c, t).lerp(c.lerp(b, t), t) + d)
	var cum: Array = [0.0]
	for i in range(1, raw.size()):
		cum.append(float(cum[i - 1]) + raw[i - 1].distance_to(raw[i]))
	_belt_len = float(cum[cum.size() - 1])
	_belt_path = raw
	var links := int(bf["links"])
	var pitch := _belt_len / float(links)
	var size: Vector3 = bf["size"]
	var slide := Node3D.new()
	slide.name = "belt_slide"
	var depth: float = minf(pitch * 0.85, float(size.z) * 0.9)
	for j in links:
		var lc := (float(j) + 0.5) * pitch
		var p := _belt_point_at(lc)
		var p2 := _belt_point_at(minf(lc + 0.006, _belt_len))
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(float(size.x), float(size.y), depth)
		bm.material = brs
		mi.mesh = bm
		mi.position = p
		mi.rotation.y = atan2(p2.x - p.x, p2.z - p.z)
		slide.add_child(mi)
	gun.add_child(slide)
	_belt_slide = slide
	_belt_pitch = pitch
	return slide


## 弧长参数 → 折线插值点（len 钳 [0, 总长]）
func _belt_point_at(ln: float) -> Vector3:
	var ln_c := clampf(ln, 0.0, _belt_len)
	for i in range(1, _belt_path.size()):
		var seg_len: float = _belt_path[i - 1].distance_to(_belt_path[i])
		var acc: float = 0.0
		for k in i:
			acc += _belt_path[k].distance_to(_belt_path[k + 1])
		if ln_c <= acc + seg_len + 0.0001:
			var f := (ln_c - acc) / maxf(seg_len, 0.00001)
			return _belt_path[i - 1].lerp(_belt_path[i], clampf(f, 0.0, 1.0))
	return _belt_path[_belt_path.size() - 1]


## MK4「极光魅影」引擎组挂载（2026-11-20 用户定案——皮肤专属视觉件，照
## rear grip 挂载先例：_mount_slot 合体后追加独立节点，不入 unibody，活塞
## 头保持可动）。装配判定走 engine_provider（stash skin_fit/skin_var 归属
## mk4_speed 系含抽奖变体）；坐标=枪身局部 + HOLD_DELTA 烘焙（照
## _mount_belt_slide）。挂载时机在 _mount_slot AABB 量顶之后——皮肤不挪
## ADS 瞄准锚（皮肤不改玩法数值），也晚于整枪重涂/_mount_slot 公共层位
## 回环——独立材质不进重涂、vm_fill 层位（render layer 2）在此自补。
## 构成（考证 ref_07/ref_11 逐帧目视 + 第 1 轮验收清单逐条）：
##   银白金属曲轴箱（验收纠偏：旧深蓝 0.10/0.16/0.30 与考证「银白缸体」
##   冲突）+ 半透明银白缸筒×4 直列并排横列（筒内铜橙活塞头可见）+ 铜橙活
##   塞头×4（piston_0..3 可动，行程 ±6.5mm 三帧可辨）+ 缸头银环 + 外露六角
##   固定螺栓×6 + 尾端红色散热格栅 + 尾排管 + 蓝发光鳍×6 + 车身侧面流光
##   纹路条×3（发光随 rpm「能量传导」）+ 顶部橙色点火灯组×5（点火时点亮）
##   + 车贴拉花（RS7/GT2/V8/TF 字样 Label3D + 碳纤纹理块×4 + 赛道号码标
##   「07」白盘双侧）+ 白色车钥匙遥控卡道具（检视演出入画）+ 低矮斜掠一
##   体尾翼（2026-11-27 定案：流线薄翼 3 段渐变拼上扬弧线+后缘蓝流光条，
##   无立柱无端板——旧 GT 双柱大尾翼重做；翼后缘两侧喷气锥）+ 尾排喷火
##   锥（空仓特殊检视）+ 爆缸警示灯盘 + 流光扫过彗星段×6。
## 发光件材质表挂 engine_group meta "engine_fx"（rpm 驱动组）/ "sweep_mats"
## / "jet_m" / "blow_m" / "flame_mats"（演出事件驱动组），_equip 随引用一并
## 刷新
func _mount_engine(gun: Node3D, gid: String) -> Node3D:
	if not _engine_on(gid):
		return null
	var ep: Dictionary = ENGINE_PARTS[gid]
	var eng := Node3D.new()
	eng.name = "engine_group"
	eng.position = Vector3(ep["pos"]) + _hold_delta(gid)
	gun.add_child(eng)
	# —— 材质（皮肤系内自洽：银白金属缸体 + 铜橙活塞 + 蓝发光，独立材质
	#    不参与整枪重涂污染；缸筒半透明降档 0.55→0.32 让筒内铜橙活塞头三帧
	#    肉眼可辨——第 1 轮验收「活塞可辨化」；活塞铜橙对银白缸头/银白缸体
	#    双重对比）——
	var block_m := StandardMaterial3D.new()
	block_m.albedo_color = Color(0.68, 0.71, 0.76)
	block_m.metallic = 0.8
	block_m.roughness = 0.34
	var tube_m := StandardMaterial3D.new()
	tube_m.albedo_color = Color(0.80, 0.85, 0.92, 0.32)
	tube_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tube_m.metallic = 0.7
	tube_m.roughness = 0.22
	var bolt_m := StandardMaterial3D.new()
	bolt_m.albedo_color = Color(0.78, 0.80, 0.85)
	bolt_m.metallic = 0.9
	bolt_m.roughness = 0.3
	var piston_m := StandardMaterial3D.new()
	piston_m.albedo_color = Color(0.78, 0.45, 0.20)
	piston_m.metallic = 0.9
	piston_m.roughness = 0.32
	var fin_m := StandardMaterial3D.new()
	fin_m.albedo_color = Color(0.05, 0.10, 0.20)
	fin_m.emission_enabled = true
	fin_m.emission = Color(0.30, 0.62, 1.0)
	fin_m.emission_energy_multiplier = 1.4
	var strip_m := StandardMaterial3D.new()
	strip_m.albedo_color = Color(0.05, 0.10, 0.20)
	strip_m.emission_enabled = true
	strip_m.emission = Color(0.34, 0.64, 1.0)
	strip_m.emission_energy_multiplier = 1.4
	var red_m := StandardMaterial3D.new()
	red_m.albedo_color = Color(0.42, 0.07, 0.08)
	red_m.metallic = 0.4
	red_m.roughness = 0.5
	var ex_m := StandardMaterial3D.new()
	ex_m.albedo_color = Color(0.12, 0.13, 0.15)
	ex_m.metallic = 0.8
	ex_m.roughness = 0.45
	var dot_m := StandardMaterial3D.new()
	dot_m.albedo_color = Color(0.25, 0.15, 0.05)
	dot_m.emission_enabled = true
	dot_m.emission = Color(1.0, 0.55, 0.15)
	dot_m.emission_energy_multiplier = 0.0   # 熄灯态——点火（rpm 包络）才亮
	var carbon_m := StandardMaterial3D.new()
	carbon_m.albedo_color = Color(0.07, 0.075, 0.08)
	carbon_m.metallic = 0.25
	carbon_m.roughness = 0.32
	var card_m := StandardMaterial3D.new()
	card_m.albedo_color = Color(0.93, 0.93, 0.95)
	card_m.roughness = 0.4
	var btn_m := StandardMaterial3D.new()
	btn_m.albedo_color = Color(0.15, 0.15, 0.17)
	btn_m.roughness = 0.5
	var disc_m := StandardMaterial3D.new()
	disc_m.albedo_color = Color(0.92, 0.92, 0.92)
	disc_m.roughness = 0.45
	var sweep_ms: Array = []
	for se_e in [4.2, 1.8, 0.8]:   # 头亮尾淡三档（能量由 _tick_fx 扫过段驱动）
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color(0.06, 0.10, 0.16)
		sm.emission_enabled = true
		sm.emission = Color(0.75, 0.92, 1.0)
		sm.emission_energy_multiplier = 0.0
		sweep_ms.append(sm)
	var jet_m := StandardMaterial3D.new()
	jet_m.albedo_color = Color(0.06, 0.10, 0.16)
	jet_m.emission_enabled = true
	# 第 2 轮验收二修「粗大白色发光锥」：旧 emission(0.55,0.85,1.0)×高转
	# 能量 2.24 → 三通道全破辉光阈值 1.05 炸白粗锥盖过后缘蓝线——深饱和
	# 蓝只让蓝通道过阈（×2.24=红0.22/绿0.78/蓝2.24），锥体辉光读蓝色
	jet_m.emission = Color(0.10, 0.35, 1.0)
	jet_m.emission_energy_multiplier = 0.0
	# 喷气拖尾材质（第 2 轮验收：白蓝发光锥读作实心灯棒，非考证清单6/
	# TapTap「大量气体在枪身两侧喷涌而出」的弥漫气雾感——加半透明淡蓝
	# 外层拖尾锥扩体量；能量仍 _tick_fx 按同一 jet_e 联动；二修同上改深
	# 蓝+alpha 降档 0.30→0.22 压「白色立柱」感）
	var jet_trail_m := StandardMaterial3D.new()
	jet_trail_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	jet_trail_m.albedo_color = Color(0.25, 0.55, 1.0, 0.22)
	jet_trail_m.emission_enabled = true
	jet_trail_m.emission = Color(0.10, 0.35, 1.0)
	jet_trail_m.emission_energy_multiplier = 0.0
	var flame_om := StandardMaterial3D.new()
	flame_om.albedo_color = Color(0.30, 0.08, 0.02)
	flame_om.emission_enabled = true
	flame_om.emission = Color(1.0, 0.45, 0.12)
	flame_om.emission_energy_multiplier = 0.0
	var flame_cm := StandardMaterial3D.new()
	flame_cm.albedo_color = Color(0.35, 0.15, 0.04)
	flame_cm.emission_enabled = true
	flame_cm.emission = Color(1.0, 0.85, 0.50)
	flame_cm.emission_energy_multiplier = 0.0
	var blow_m := StandardMaterial3D.new()
	blow_m.albedo_color = Color(0.20, 0.05, 0.04)
	blow_m.emission_enabled = true
	blow_m.emission = Color(1.0, 0.30, 0.10)
	blow_m.emission_energy_multiplier = 0.0
	# —— 曲轴箱（银白金属，验收纠偏）+ 尾端红色散热格栅/排气侧（考证识别
	#    特征①；加宽 0.050→0.078 座四缸横列——缸径不变不失真）——
	var blk := _ebox(eng, block_m, Vector3(0.078, 0.010, 0.125),
			Vector3(0, 0.005, 0))
	blk.name = "crank_block"
	_ebox(eng, red_m, Vector3(0.072, 0.009, 0.016), Vector3(0, 0.008, 0.058))
	for gy in [0.0065, 0.0095, 0.0125]:
		_ebox(eng, ex_m, Vector3(0.072, 0.0016, 0.004), Vector3(0, gy, 0.058))
	# —— 左右双缸横置（2026-11-21 用户「活塞是在左右两边的」：直列四缸竖直
	#    往复改为左右两缸水平对置——缸筒轴沿 X 横躺（rotation z 90°）、左右
	#    各一，活塞沿 X 水平往复向外（相位反相=左右交替伸缩，V 型双缸考证
	#    回归）+ 缸头银环 + 筒内铜橙活塞头——
	var cyl_r: float = float(ep["cyl_r"])
	var dx: float = 0.024   # 左右缸心距（±24mm 对称布置）
	var pr_r: float = float(ep.get("piston_r", 0.0055))
	var pr_h: float = float(ep.get("piston_h", 0.009))
	var phases: Array = [0.0, PI]   # 左右反相（一侧伸则另一侧缩）
	for ci in 2:
		var cx: float = (float(ci) - 0.5) * 2.0 * dx   # -dx / +dx
		var tube := _ecyl(eng, tube_m, cyl_r, float(ep["cyl_h"]),
				Vector3(cx, 0.031, 0.008), Vector3(0, 0, 90))
		tube.name = "cyl_%d" % ci
		GUN_LIB.torus_ring(eng, bolt_m, cyl_r * 0.88, cyl_r * 1.20,
				Vector3(cx, 0.041, 0.008), Vector3(0, 0, 90))
		# 活塞头×2（命名契约：piston_0..1——测试/探针/动画按名取；px0 基准
		# x 与点火相位挂 meta，_tick_fx 只写 x 不动 y/z；缸筒横置后活塞
		# 旋转轴沿 X——rotation z 90° 与缸筒一致）
		var pn := _ecyl(eng, piston_m, pr_r, pr_h, Vector3(cx, 0.031, 0.008),
				Vector3(0, 0, 90))
		pn.name = "piston_%d" % ci
		pn.set_meta("px0", cx)
		pn.set_meta("phase", float(phases[ci]))
		pn.set_meta("side", -1.0 if ci == 0 else 1.0)   # 伸缩方向（左缸向左、右缸向右）
	# —— 外露六角固定螺栓×6（radial_segments=6 即六角头）：曲轴箱顶四角
	#    + 前端面两颗（考证「缸体外露六角固定螺栓」）——
	for bp in [Vector3(-0.026, 0.0115, -0.048), Vector3(0.026, 0.0115, -0.048),
			Vector3(-0.026, 0.0115, 0.048), Vector3(0.026, 0.0115, 0.048),
			Vector3(-0.020, 0.005, -0.0635), Vector3(0.020, 0.005, -0.0635)]:
		_ecyl(eng, bolt_m, 0.0022, 0.0032, bp,
				Vector3(90, 0, 0) if absf(bp.z) > 0.06 else Vector3.ZERO)
	# —— 尾排管（深金属管沿 z 出尾端）+ 蓝发光鳍×6（两侧各 3）——
	_ecyl(eng, ex_m, 0.0055, 0.036, Vector3(0, 0.016, 0.082), Vector3(90, 0, 0))
	for fz in [-0.030, 0.0, 0.030]:
		_ebox(eng, fin_m, Vector3(0.0018, 0.0055, 0.024),
				Vector3(-0.0406, 0.010, fz))
		_ebox(eng, fin_m, Vector3(0.0018, 0.0055, 0.024),
				Vector3(0.0406, 0.010, fz))
	# —— 流光纹路条×3（车身侧面勾边——考证「不是贴图，是带流动的能量传导
	#    光效」；发光能量随 rpm/颤动呼吸=_tick_fx）——
	_ebox(eng, strip_m, Vector3(0.0014, 0.005, 0.24),
			Vector3(-0.0287, -0.034, -0.072))
	_ebox(eng, strip_m, Vector3(0.0014, 0.005, 0.22),
			Vector3(0.0288, -0.024, -0.062))
	_ebox(eng, strip_m, Vector3(0.0012, 0.004, 0.095),
			Vector3(0.0262, -0.110, -0.0045))
	# —— 顶部橙色点火灯组×5（考证「一排橙色点状灯组·点火时点亮」）——
	for i in 5:
		_ecyl(eng, dot_m, 0.0016, 0.0022,
				Vector3(-0.027 + 0.0135 * float(i), 0.0115, -0.045))
	# —— 车贴拉花（第 1 轮验收：ref_11 逐帧目视 RS7/GT2/V8/TF 字样 + 碳纤
	#    纹理块 + 赛道号码标，现全枪零贴花——字样走 Label3D 两侧各自正向，
	#    位置避让流光条带与缸体；碳纤块=哑光黑纹面板，号码标=白盘黑字 07）——
	_elabel(eng, "RS7", Vector3(-0.0283, -0.054, -0.10), Vector3(0, -90, 0))
	_elabel(eng, "GT2", Vector3(0.0283, -0.054, -0.10), Vector3(0, 90, 0))
	_elabel(eng, "V8", Vector3(-0.0578, -0.05, -0.36), Vector3(0, -90, 0))
	_elabel(eng, "TF", Vector3(0.0578, -0.05, -0.36), Vector3(0, 90, 0))
	for sd_x in [-1.0, 1.0]:
		var disc := _ecyl(eng, disc_m, 0.011, 0.0012,
				Vector3(sd_x * 0.0282, -0.054, 0.02), Vector3(0, 0, 90))
		disc.name = "race_num_%s" % ("l" if sd_x < 0 else "r")
		_elabel(eng, "07", Vector3(sd_x * 0.0295, -0.054, 0.02),
				Vector3(0, 90 * sd_x, 0), 0.00028, Color(0.10, 0.10, 0.12))
	_ebox(eng, carbon_m, Vector3(0.0016, 0.016, 0.055),
			Vector3(-0.0282, -0.058, -0.185))
	_ebox(eng, carbon_m, Vector3(0.0016, 0.016, 0.055),
			Vector3(0.0282, -0.058, -0.185))
	_ebox(eng, carbon_m, Vector3(0.0016, 0.018, 0.06),
			Vector3(-0.0575, -0.05, -0.30))
	_ebox(eng, carbon_m, Vector3(0.0016, 0.018, 0.06),
			Vector3(0.0575, -0.05, -0.30))
	# —— 白色车钥匙遥控卡道具（考证「检视携白色车钥匙遥控卡」；信用卡真
	#    实比例 86×54×4mm，暗色按键×3+钥匙柄暗块；默认隐身，检视顶面段
	#    入画——visible 由 _tick_fx 按 INSP_CARD_WIN 驱动。悬位在舱顶右侧
	#    70mm 外——首拍贴机匣侧面被曲轴箱顶视遮挡，probe 实拍纠偏）——
	var card := Node3D.new()
	card.name = "key_card"
	card.position = Vector3(0.052, 0.014, 0.01)
	card.rotation_degrees = Vector3(0, 0, 90)
	card.visible = false
	eng.add_child(card)
	var card_bd := _ebox(card, card_m, Vector3(0.004, 0.054, 0.086),
			Vector3.ZERO)
	card_bd.name = "card_body"
	for bz in [-0.010, 0.0, 0.010]:
		_ebox(card, btn_m, Vector3(0.001, 0.007, 0.007),
				Vector3(0.0022, -0.036, bz))
	_ebox(card, btn_m, Vector3(0.001, 0.02, 0.03), Vector3(0.0022, -0.066, 0.028))
	# —— 低矮弧线一体尾翼（2026-11-27 第 2 轮验收重修：三段倒角盒拼弧被
	#    判「平直三角板」——改参数曲面真弧线翼：单张网格翼面，平面投影
	#    前后缘双曲率（前缘后掠 s²·10mm / 后缘前收 s²·12mm=弧形翼平面）
	#    + 弦向鸭尾上翘弧（camber 0.001→0.0052，u^1.62 后段加速）+ 圆头
	#    尖尾薄翼型（半厚 1.3mm、展向 sqrt 收尖），_grid_loft 共享顶点+
	#    有限差分法线=平滑弧面着色（直棱观感根治）；翼面最高点 y≤0.0052
	#    低矮不挡视野（旧翼片最高 0.006——整体不超旧高）；碳纤材质——
	#    GT 尾翼命名契约不变（gt_wing/测试 find_child 在位断言沿用）——
	#    2026-11-27 手拉尾翼段：wing 节点设旋转枢轴 z 0.148（翼面前缘/
	#    托体连接处），翼弦全部位于枢轴后方 z' 0~0.084——拉拽 rotation.x
	#    绕枢轴转时翼根前缘原地不动、翼面沉入整流罩顶=铰接鸭尾观感
	#    （旧根前伸 z' −0.018 绕枢轴转 10° 会把翼根抬离托体 3mm 露缝）
	var wing := Node3D.new()
	wing.name = "gt_wing"
	wing.position = Vector3(0, 0, 0.148)
	eng.add_child(wing)
	var wing_strip_m := StandardMaterial3D.new()
	wing_strip_m.albedo_color = Color(0.03, 0.08, 0.18)
	wing_strip_m.emission_enabled = true
	# 第 2 轮验收「白色巨型光锥」根因：1.4 基能×rpm 系数 1.9≈2.7，远超
	# 辉光阈值 1.05 炸白——压到 0.45 基能（检视满转 0.45×1.9≈0.86，蓝通
	# 道不破阈值保持蓝色）+ 深饱和蓝 emission
	wing_strip_m.emission = Color(0.16, 0.50, 1.0)
	wing_strip_m.emission_energy_multiplier = 0.45
	# —— 翼面：s 展向 [-0.985,0.985] / φ 翼型周向闭环（u_c=(1−cosφ)/2
	#    0=前缘 1=后缘，圆头尖尾闭合）——
	var wing_u := func(u: float, v: float) -> Vector3:
		var ph := TAU * u
		var ss := 1.97 * v - 0.985
		var uc := (1.0 - cos(ph)) * 0.5
		var zle := 0.010 * ss * ss
		var zte := 0.084 - 0.012 * ss * ss
		var yc := 0.0010 + 0.0042 * pow(uc, 1.62)
		var th := 0.0013 * pow(sin(PI * pow(uc, 0.70)), 0.62) \
				* sqrt(maxf(0.0, 1.0 - ss * ss))
		return Vector3(0.052 * ss, yc + sin(ph) * th,
				zle + uc * (zte - zle))
	var wing_mi := MeshInstance3D.new()
	wing_mi.name = "wing_surf"
	wing_mi.mesh = _grid_loft(wing_u, 24, 14, carbon_m)
	wing.add_child(wing_mi)
	# 后缘蓝光带（第 2 轮验收「细线级」）：同曲面弦向收窄到尾段 5.5%
	# （弦向 ~3.5-4.6mm 包边、沿弧线连续转折）+法向鼓 0.3mm 骑翼面无 z-fight
	var band_u := func(u: float, v: float) -> Vector3:
		var ph := TAU * u
		var ss := 1.97 * v - 0.985
		var uc := 0.945 + (1.0 - cos(ph)) * 0.5 * 0.055
		var zle := 0.010 * ss * ss
		var zte := 0.084 - 0.012 * ss * ss
		var yc := 0.0010 + 0.0042 * pow(uc, 1.62)
		var th := 0.0013 * pow(sin(PI * pow(uc, 0.70)), 0.62) \
				* sqrt(maxf(0.0, 1.0 - ss * ss)) + 0.0003
		return Vector3(0.052 * ss, yc + sin(ph) * th,
				zle + uc * (zte - zle))
	var band_mi := MeshInstance3D.new()
	band_mi.name = "wing_band"
	band_mi.mesh = _grid_loft(band_u, 10, 14, wing_strip_m)
	wing.add_child(band_mi)
	# —— 翼根碳纤整流罩（eng 静态子件，拉拽翼动罩不动）：驼峰自曲轴箱
	#    尾顶平滑下掠入翼根——第 2 轮验收「翼根与托体衔接无法实证」：
	#    前端 z 0.060 埋入曲轴箱（顶 y 0.010=箱顶平面无接缝）、尾端 z
	#    0.158 顶 y 0.0013 咬入翼根下表面（z' 0.010 处 ≈0.0009）0.4mm
	#    =实体互嵌无缝；底盘 y−0.006 沉入顶轨（eng y−0.002）之下无底缝。
	#    二修「薄板贴托体边缘式衔接/生硬直线边」：半宽加宽 24→58→50mm
	#    （峰值 58mm > 翼半展 52mm）——翼根弦线全长埋入罩体，外露的直线
	#    根边消除；可见交界只剩罩体自身鼓弧曲面=翼自托体「长」出来的
	#    过渡面（翼根专业名词=翼根整流填角）；尾端半宽 50mm 收进翼展内，
	#    开口尾环藏于翼面实体之下不露洞
	var fair_u := func(u: float, v: float) -> Vector3:
		var ps := TAU * v
		var tn := clampf(u, 0.0, 1.0)
		var hw := 0.024 + 0.034 * smoothstep(0.0, 0.5, tn) \
				- 0.008 * smoothstep(0.62, 1.0, tn)
		var spine := 0.0013 + 0.0087 * pow(1.0 - tn, 1.7)
		var xx := hw * sin(ps)
		var yy := -0.006 + (spine + 0.006) * pow(0.5 + 0.5 * cos(ps), 1.6)
		return Vector3(xx, yy, 0.060 + 0.098 * tn)
	var fair_mi := MeshInstance3D.new()
	fair_mi.name = "wing_root_fair"
	# 专用哑光深碳料（与翼身 carbon_m 同族更深一档）：carbon_m rough 0.32
	# 的宽镜面高光让驼峰弧面读成亮灰——与近黑翼身断成两截，破坏「一体
	# 长出」判读（首拍实证）；rough 0.55 柔化高光、albedo 压深
	var fair_m := StandardMaterial3D.new()
	# 缎面碳纤档：albedo 比翼身 carbon_m 亮半档（0.07→0.11）+ 清漆高光
	# ——哑光黑在背光机位读「黑洞」（首拍实证），缎面微光让弧面轮廓在
	# 暗部仍可辨，衔接判读不丢
	fair_m.albedo_color = Color(0.11, 0.113, 0.12)
	fair_m.metallic = 0.2
	fair_m.roughness = 0.55
	fair_m.clearcoat_enabled = true
	fair_m.clearcoat = 0.4
	fair_m.clearcoat_roughness = 0.35
	fair_mi.mesh = _grid_loft(fair_u, 12, 18, fair_m)
	eng.add_child(fair_mi)
	_elabel(wing, "TF", Vector3(-0.0522, 0.0022, 0.040), Vector3(0, -90, 0),
			0.00022)
	_elabel(wing, "TF", Vector3(0.0522, 0.0022, 0.040), Vector3(0, 90, 0),
			0.00022)
	# 尾翼两侧喷气锥（拉动尾翼喷气互动——检视高转常燃+开火颤动脉冲，能量
	# 驱动在 _tick_fx；锥体沿 +z 外八字，基口贴 0.04 展位后缘面（zte
	# (0.77)≈0.077）随弧线，wing_jet_l/r 命名契约不变（_tick_fx 按名驱动
	# 能量）；随翼面联动偏转。第 2 轮验收二修「粗白色发光锥/发光棒立柱」：
	# 半径对半压细（口 2.5mm→1.2mm、出口 7.5mm→3.0mm=后缘蓝线同级体量），
	# 配合深蓝 emission 白棒感消除）
	for js in [-1.0, 1.0]:
		var jet := _econe(wing, jet_m, 0.0012, 0.0030, 0.030,
				Vector3(js * 0.040, 0.0042, 0.084),
				Vector3(90, 12.0 * js, 0))
		jet.name = "wing_jet_%s" % ("l" if js < 0 else "r")
		jet.visible = false
		# 半透明加长拖尾锥（第 2 轮验收：核心锥 36mm 读作实心灯棒——
		# 拖尾自核心锥尾端接出，渐扩外八字 12° 同轴续摆，alpha 0.22 弥漫
		# 气雾体量感；命名进 wing_jet_* 契约=可见性随 _jet_nodes 同驱，
		# 能量 _tick_fx 按 jet_e·0.8 联动（低于核心一档，锥内亮核外雾分
		# 层）。二修同核心锥对半压细（r 2.5mm→5.0mm 渐扩、70mm 长），
		# 中心随 12° 外八字摆到新中点 z' 0.134（x +0.0106 摆出量））
		var trail := _econe(wing, jet_trail_m, 0.0025, 0.0050, 0.070,
				Vector3(js * 0.0506, 0.0042, 0.134),
				Vector3(90, 12.0 * js, 0))
		trail.name = "wing_jet_trail_%s" % ("l" if js < 0 else "r")
		trail.visible = false
	# —— 尾排喷火锥（空仓特殊检视「爆缸→尾排喷火」：外焰橙+内焰亮黄双层
	#    锥，默认隐身——visible/能量由 _tick_fx 空仓分支驱动）——
	var flame := Node3D.new()
	flame.name = "exhaust_flame"
	flame.position = Vector3(0, 0.016, 0.118)
	flame.visible = false
	eng.add_child(flame)
	_econe(flame, flame_om, 0.0035, 0.0075, 0.034, Vector3.ZERO,
			Vector3(90, 0, 0))
	_econe(flame, flame_cm, 0.0020, 0.0040, 0.024, Vector3(0, 0, -0.010),
			Vector3(90, 0, 0))
	# —— 爆缸警示灯盘（左 2 缸头顶：空仓检视爆缸瞬间闪红，随颤动衰减熄灭）
	#    + 流光扫过彗星段×6（两侧各头/中/尾三段，侧面展示段沿车体往复跑）——
	var lamp := _ecyl(eng, blow_m, 0.0035, 0.0015,
			Vector3(-0.5 * dx, 0.0465, 0.008))
	lamp.name = "blow_lamp"
	var sweep_i := 0
	for ss in [-1.0, 1.0]:
		for sj in 3:
			var seg := _ebox(eng, sweep_ms[sj], Vector3(0.0016 - 0.0002 * float(sj),
					0.006 - 0.001 * float(sj), 0.10 - 0.02 * float(sj)),
					Vector3(ss * (0.0288 - 0.0003 * float(sj)), -0.034, -0.26))
			seg.name = "sweep_%d" % sweep_i
			seg.visible = false
			sweep_i += 1
	eng.set_meta("engine_fx", [
		{"m": strip_m, "base": 1.4, "fire": false},
		{"m": fin_m, "base": 1.4, "fire": false},
		{"m": wing_strip_m, "base": 0.45, "fire": false},   # 第 2 轮验收：后缘
		#    光带大幅降能（旧 1.4——检视满转 2.7 破辉光阈值 1.05 炸白）
		{"m": dot_m, "base": 2.8, "fire": true},
	])
	eng.set_meta("sweep_mats", sweep_ms)
	eng.set_meta("jet_m", jet_m)
	eng.set_meta("jet_trail_m", jet_trail_m)
	eng.set_meta("blow_m", blow_m)
	eng.set_meta("flame_mats", [flame_om, flame_cm])
	# 材质生命周期钉死（第 2 轮门禁修复）：本次挂载的全部引擎材质进
	# _engine_fx_keep 永久注册表——重挂释放旧 holder 时材质资源绝不中
	# 生命期消亡，RS 侧 pending 更新（_tick_fx 逐帧写 emission）永远命中
	# 活 RID，teardown 不再刷 Parameter "material" is null
	for m_keep: StandardMaterial3D in [block_m, tube_m, bolt_m, piston_m,
			fin_m, strip_m, wing_strip_m, red_m, ex_m, dot_m, carbon_m,
			fair_m, card_m, btn_m, disc_m, jet_m, jet_trail_m, flame_om,
			flame_cm, blow_m]:
		if not _engine_fx_keep.has(m_keep):
			_engine_fx_keep.append(m_keep)
	for sm_k: StandardMaterial3D in sweep_ms:
		if not _engine_fx_keep.has(sm_k):
			_engine_fx_keep.append(sm_k)
	# vm_fill 层位自补（挂载点晚于 _mount_slot 公共层位回环——补光只照
	# render layer 2，引擎件不进层 2 会在贴掩体失光时整组发黑）
	for mi_v in eng.find_children("*", "MeshInstance3D", true, false):
		(mi_v as MeshInstance3D).layers |= 1 << 1
	# 翼根整流罩退层回 1（仅太阳/环境光）：罩顶弧面是全枪距 vm_fill
	# （holder 原点、cull 层 2）最近的大曲面——0.6 能量近距平方衰减把它
	# 打成白斑（首拍实证：层 2 白斑、退层后哑光碳正常）；碳黑件贴掩体
	# 失光时本就近环境黑，退层零可读损失
	fair_mi.layers = 1
	return eng


## 钻石棱柱晶条（R2 验收「改棱柱/低段数多面体让切割面反光层次出现」）：
## 正六棱柱晶条沿 Z 躺置（截面正六边形、平面法线逐面手写——倒角盒的平滑
## 棱带出不了切割面层次，棱柱 6 侧平面+2 端帽才读「多面晶体」）。环绕惯例
## 照 GUN_LIB._push_tri：Godot 正面=顺时针——截面环取 +Z 视角逆时针序，
## 侧面/端帽三角形按外侧视角顺时针手排。
static func _gem_cut(parent: Node3D, mat: Material, len_: float, r: float,
		pos: Vector3, rot_deg: Vector3, sides := 6) -> MeshInstance3D:
	var hl := len_ * 0.5
	var ring: Array = []
	for i in sides:
		var a := TAU * float(i) / float(sides)
		ring.append(Vector2(cos(a) * r, sin(a) * r))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in sides:
		var v0: Vector2 = ring[i]
		var v1: Vector2 = ring[(i + 1) % sides]
		var rad := Vector3((v0.x + v1.x) * 0.5, (v0.y + v1.y) * 0.5, 0.0)\
				.normalized()
		var A := Vector3(v0.x, v0.y, -hl)
		var B := Vector3(v1.x, v1.y, -hl)
		var C := Vector3(v1.x, v1.y, hl)
		var D := Vector3(v0.x, v0.y, hl)
		for tri in [[A, D, C], [A, C, B]]:   # 外侧视角顺时针（Godot 正面）
			for p in tri:
				st.set_normal(rad)
				st.add_vertex(p)
	var cT := Vector3(0, 0, hl)
	var cB := Vector3(0, 0, -hl)
	for i in sides:
		var w0: Vector2 = ring[i]
		var w1: Vector2 = ring[(i + 1) % sides]
		st.set_normal(Vector3(0, 0, 1))
		st.add_vertex(cT)
		st.add_vertex(Vector3(w1.x, w1.y, hl))
		st.add_vertex(Vector3(w0.x, w0.y, hl))
		st.set_normal(Vector3(0, 0, -1))
		st.add_vertex(cB)
		st.add_vertex(Vector3(w0.x, w0.y, -hl))
		st.add_vertex(Vector3(w1.x, w1.y, -hl))
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


## MK4「极光魅影」钻石极品变体挂载（2026-11-20 用户定案——抽奖低概率稀有档
## randf()<0.12，不能直接获得；照 engine 组挂载先例：_mount_slot 合体后追加
## 独立节点 diamond_group，不入 unibody）。装配判定走 diamond_provider（main
## 注入 stash 查询：当前装配变体 paint.diamond）；坐标=写实 mk4（BL_GUNS
## glb）枪身局部 + HOLD_DELTA 烘焙（照 _mount_belt_slide/_mount_engine，mk4
## Δ=ZERO）。挂载时机在 _mount_slot AABB 量顶之后——皮肤不挪 ADS 瞄准锚，
## 也晚于整枪重涂——独立晶体材质不进重涂。构成（砖皮考证：隐藏款棱镜攻势
## 白色晶体棱面造型 ref_01、「玻璃攻势」全透明 M7、透明壳内高饱和内核
## ref_02 弹匣亮绿弹排/导气结构）：
##   棱面装饰件×4（facet_0..3：R2 验收「改棱柱/低段数多面体」——chamfer_box
##   倒角盒棱带平滑出不了切割面层次，换 _gem_cut 正六棱柱平面法线晶条
##   ∅28mm×130mm，机匣两侧×2 + 护筒两侧×2 半嵌面读「镶嵌晶条」，z 轴交错
##   避开引擎组舱段 z -0.05..0.075，机匣左件 z -0.24 给典藏铭牌让位）+
##   透明晶体弹匣（diamond_mag：钻石壳罩写实弹匣观感位 z≈-0.18 + 匣内亮青
##   内核条×2=「彩色内核包在无色晶体里」透视层）+ 机匣内高饱和彩件×3
##   （R2 验收「内部高饱和件层次单薄」——ref_02 导气结构层次：inner_bolt
##   橙铜枪机块 y0.050 + inner_gas_l/r 品红导气管×2 y0.038，透壳显形）+
##   棱面准星座点缀（sight_facet_l/r：R2 验收「加大 sight_facet」——小六棱
##   晶条 ∅18mm×44mm 压照门基座两侧，内缘距 x=0 机瞄中线 9mm 不挡准星柱）
##   + 镀膜氛围灯×2（rim_light_pink/ice：紫粉+冰蓝真灯光打亮壳缘棱面；
##   R2 验收「补场景光」冰灯能量 0.9→1.15，range 0.32m 不外溢他枪/场景）
##   + 典藏铭牌（collector_plate_l/r：Label3D「★//编号·成色NN」两侧各一，
##   文案走 diamond_plate_provider←stash.diamond_plate_of，ref_02/ref_04
##   砖皮身份件；R2 验收「字号加大/描边对比加强」——px 0.00020→0.00026、
##   描边 22→30 全不透明；中文字形走 HDData.UI_FONT_NAMES 系统字体链）。
func _mount_diamond(gun: Node3D, gid: String) -> Node3D:
	if not _diamond_on(gid):
		return null
	var dia := Node3D.new()
	dia.name = "diamond_group"
	dia.position = _hold_delta(gid)
	gun.add_child(dia)
	# —— 材质（独立晶体材质不进整枪重涂污染；参数档与 _apply_skin_paint
	#    钻石分支同源：冰蓝半透明+低金属度+镜面+清漆+强 rim；R1 纠偏
	#    metal 0.9→0.08、alpha 提档 0.58；R2 纠偏「冰白底未占主导」晶体
	#    自发光能量 0.4→0.55；内核条高饱和亮青发光——透壳可读「弹匣内
	#    亮色弹排」考证层）——
	var crystal := StandardMaterial3D.new()
	crystal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	crystal.albedo_color = Color(0.78, 0.90, 1.0, HDStash.DIAMOND_ALPHA)
	crystal.metallic = 0.08
	crystal.roughness = 0.06
	crystal.clearcoat_enabled = true
	crystal.clearcoat = 1.0
	crystal.clearcoat_roughness = 0.06
	crystal.rim_enabled = true
	crystal.rim = 2.0
	crystal.rim_tint = 0.9
	crystal.emission_enabled = true
	crystal.emission = Color(0.55, 0.80, 1.0)
	crystal.emission_energy_multiplier = 0.55
	var core_m := StandardMaterial3D.new()
	core_m.albedo_color = Color(0.16, 0.38, 0.30)
	core_m.emission_enabled = true
	core_m.emission = Color(0.25, 0.95, 0.65)
	core_m.emission_energy_multiplier = 1.6
	# —— 机匣内高饱和彩件材质（R2 验收「仅弹匣青绿内核一处层次单薄」：
	#    ref_02 导气结构=多件高饱和色透过壳体显形；橙铜枪机+品红导气管）——
	var bolt_m := StandardMaterial3D.new()
	bolt_m.albedo_color = Color(0.85, 0.32, 0.10)
	bolt_m.emission_enabled = true
	bolt_m.emission = Color(1.0, 0.45, 0.12)
	bolt_m.emission_energy_multiplier = 1.25
	var gas_m := StandardMaterial3D.new()
	gas_m.albedo_color = Color(0.55, 0.12, 0.45)
	gas_m.emission_enabled = true
	gas_m.emission = Color(1.0, 0.25, 0.85)
	gas_m.emission_energy_multiplier = 1.0
	# —— 棱面装饰件×4（写实 mk4 glb unibody 断面实测半宽 0.0299（y0.03
	#    采样，R1 plate_probe 诊断）——六棱晶条半嵌面：机匣件 ±0.0312
	#    （∅28mm 嵌 ~13mm/凸 ~15mm）、护筒件 ±0.0305；z 取机匣前段/护筒段
	#    避开引擎组与镜座锚域，机匣左件 z -0.24 给典藏铭牌让位；roll/yaw
	#    小偏角让四件受光面向不同——切割面层次反光）——
	var facet_def := [
		[Vector3(-0.0312, 0.042, -0.24), Vector3(-6.0, 0.0, 18.0), 0.014],
		[Vector3(0.0312, 0.042, -0.23), Vector3(6.0, 0.0, -18.0), 0.014],
		[Vector3(-0.0305, 0.030, -0.62), Vector3(5.0, 0.0, -15.0), 0.012],
		[Vector3(0.0305, 0.030, -0.66), Vector3(-5.0, 0.0, 15.0), 0.012],
	]
	for fi in facet_def.size():
		var fd: Array = facet_def[fi]
		var fp := _gem_cut(dia, crystal, 0.13, fd[2], fd[0], fd[1])
		fp.name = "facet_%d" % fi
	# —— 透明晶体弹匣（写实弹匣观感位：z -0.23..-0.14、y 到 -0.24——
	#    壳罩其上「替换原弹匣观感」；壳内亮青内核条×2 沿匣长透视读弹排）——
	var dmag := Node3D.new()
	dmag.name = "diamond_mag"
	dmag.position = Vector3(0, -0.125, -0.183)
	dia.add_child(dmag)
	var shell := GUN_LIB.chamfer_box(dmag, crystal,
			Vector3(0.048, 0.20, 0.072), Vector3.ZERO, Vector3.ZERO, 0.004, 3)
	shell.name = "mag_crystal"
	GUN_LIB.chamfer_box(dmag, core_m, Vector3(0.018, 0.155, 0.026),
			Vector3(0, -0.005, -0.013), Vector3.ZERO, 0.0015, 2)
	GUN_LIB.chamfer_box(dmag, core_m, Vector3(0.018, 0.155, 0.026),
			Vector3(0, -0.005, 0.013), Vector3.ZERO, 0.0015, 2)
	# —— 机匣内高饱和彩件×3（R2 验收「内部高饱和件层次单薄」：ref_02
	#    透明壳内多件高饱和色（弹匣亮绿弹排/导气结构）——枪机块居机匣上段
	#    z -0.26 透顶面壳显形、导气管×2 45° 棱转沿护筒段 z -0.55 分列枪管
	#    两侧透侧壳显形；件体全在 unibody 断面半宽内=x 向内嵌不穿帮）——
	var ibolt := GUN_LIB.chamfer_box(dia, bolt_m, Vector3(0.016, 0.024, 0.078),
			Vector3(0, 0.050, -0.26), Vector3.ZERO, 0.0015, 2)
	ibolt.name = "inner_bolt"
	for sd_x in [-1.0, 1.0]:
		var rod := GUN_LIB.chamfer_box(dia, gas_m, Vector3(0.009, 0.009, 0.14),
				Vector3(sd_x * 0.009, 0.038, -0.55), Vector3(0, 0, 45),
				0.001, 2)
		rod.name = "inner_gas_l" if sd_x < 0 else "inner_gas_r"
	# —— 棱面准星座点缀（前照门基座高台 z -0.50..-0.47、顶 y 0.083——
	#    R2 验收「加大 sight_facet 或提亮让其入镜」：7×11×24mm→六棱晶条
	#    ∅18mm×44mm，内缘距 x=0 机瞄中线 9mm 不挡准星柱视场）——
	for sd_x in [-1.0, 1.0]:
		var sf := _gem_cut(dia, crystal, 0.044, 0.009,
				Vector3(sd_x * 0.018, 0.080, -0.485), Vector3.ZERO)
		sf.name = "sight_facet_l" if sd_x < 0 else "sight_facet_r"
	# —— 镀膜氛围灯×2（R1 验收「rim 镀膜缺失：紫粉/冰蓝边缘 rim 光零可
	#    辨」——rim_tint 0.9 只给 albedo 冰蓝侧，紫粉对齐 ref_04 极品档镀膜
	#    须真灯光：紫粉灯居机匣右前、冰蓝灯居照门座左后，低 range 贴身打亮
	#    棱面件与壳缘；shadow 关、0.32m 半径不外溢他枪/场景照明。
	#    R2 验收「冰白底未占主导·补场景光」——冰灯 0.9→1.15 再抬壳体底色）——
	var rim_pk := OmniLight3D.new()
	rim_pk.name = "rim_light_pink"
	rim_pk.light_color = Color(1.0, 0.45, 0.90)
	rim_pk.light_energy = 1.5
	rim_pk.omni_range = 0.32
	rim_pk.shadow_enabled = false
	rim_pk.position = Vector3(0.055, 0.075, -0.30)
	dia.add_child(rim_pk)
	var rim_ic := OmniLight3D.new()
	rim_ic.name = "rim_light_ice"
	rim_ic.light_color = Color(0.60, 0.85, 1.0)
	rim_ic.light_energy = 1.15
	rim_ic.omni_range = 0.32
	rim_ic.shadow_enabled = false
	rim_ic.position = Vector3(-0.055, 0.095, -0.575)
	dia.add_child(rim_ic)
	# —— 典藏铭牌×2（R1 验收「典藏标识缺失」：ref_02/ref_04 砖皮「★//唯一
	#    编号+成色值」身份件——Label3D 两侧各自正向。R1 三连纠偏：①x ±0.0262
	#    是旧程序枪半宽口径——glb unibody 实测断面半宽 0.0299，铭牌埋进壳体
	#    3.7mm 被透明蒙皮盖死 → 提到 ±0.0316 凸 1.7mm；②无描边白字贴冰光爆
	#    白晶体=不可辨 → 深钢青描边；③透明蒙皮同屏深度排序吃字 → opaque
	#    pre-pass 先于透明壳绘制。R2 验收「字号加大、描边对比加强」——
	#    px 0.00020→0.00026（字高 ~16.6mm）、描边 22→30 全不透明、文字提
	#    近纯白。z -0.405 落照门座与 facet_0（z -0.24）之间的机匣侧面空档；
	#    provider 未注入/非钻石装配返回空文案不挂，裸调零改动）——
	var plate_txt := ""
	if diamond_plate_provider.is_valid():
		plate_txt = str(diamond_plate_provider.call(gid))
	if not plate_txt.is_empty():
		var fnt := SystemFont.new()
		fnt.font_names = PackedStringArray(HDData.UI_FONT_NAMES)
		for sd_x in [-1.0, 1.0]:
			var lb := _elabel(dia, plate_txt,
					Vector3(sd_x * 0.0316, 0.030, -0.405),
					Vector3(0, 90.0 * sd_x, 0), 0.00026,
					Color(0.95, 0.99, 1.0))
			lb.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
			lb.name = "collector_plate_l" if sd_x < 0 else "collector_plate_r"
			lb.font = fnt
			lb.outline_size = 30
			lb.outline_modulate = Color(0.03, 0.07, 0.13, 1.0)
			lb.layers |= 1 << 1   # 铭牌随组进 vm 层（贴掩体失光段不丢牌）
	# vm_fill 层位自补（照 _mount_engine：补光只照 render layer 2，不进层
	# 会在贴掩体失光时整组发黑）
	for mi_d in dia.find_children("*", "MeshInstance3D", true, false):
		(mi_d as MeshInstance3D).layers |= 1 << 1
	return dia


## MK4「疾光魅影」专属枪托挂载（2026-11-27 用户定案——皮肤专属「整段换模」
## 件，照 skel_stock 程序化原托替换 + engine_provider 皮肤系归属先例：
## _mount_slot 合体/重涂后追加独立节点）。装配判定走 stock_skin_provider
## （stash skin_fit/skin_var 归属 mk4_speed 系——系列本体/抽奖流光变体/
## 钻石典藏变体 base 同判）；坐标=枪身局部 + HOLD_DELTA 烘焙（mk4 Δ=0）。
## 挂载时机在 _mount_slot AABB 量顶与整枪重涂之后——皮肤不挪 ADS 瞄准锚、
## 独立材质实例不参与整枪重涂污染（重涂遍历的是 merge 后 unibody，专属托
## 在重涂后追加，天然跳过 stock_mkgin 子树）。
## 原托让位（托型考证五处差异 vs 默认 AR 式圆管伸缩托，crop_ref01-08；
## R1 验收 6/11 未过返工——几何全线按顶点级实测重排，见各分段注）：
##   ① 楔形斜梁骨架托：上梁前高后低硬折线两段（两段统一 8° 缓降=参考楔
##      形 crop_ref03 实测档；旧 17.2°/11.5° 判「约参考两倍余」废），
##      前宽 30mm 后窄 26mm——刀锋薄片感，侧向厚度约为默认托聚合物壳
##      一半）+ 梁下大矩形镂空（下弦梁拉通，窗高 ~35mm 收浅档）
##   ② 镂空内银色金属避震/悬挂连杆总成：金属筒从机匣后端斜向伸到下弦
##      后端（超跑悬挂意象）+ 网纹调节环双环 + 深蓝点缀色环 + 上下挂耳
##      （浅窗改配 rotX 105.4°，全组在窗内）
##   ③ 托底板竖置深色碳纤角状肩垫：后倾 12°、顶角高出梁尾 9mm、板面
##      网格防滑纹（3 竖 2 横浅银灰条，grid_m 对比档）——替换默认椭圆
##      橡胶弧面贴腮；垫高 84mm 压包络（深/长比 ≈0.31，参考 ≈0.35）
##   ④ 衔接改银色件组：衔接套前缘嵌入机匣主壳真实尾端（顶点实测 z
##      0.045）20.5mm——消 R1「铰接块-机匣尾 15mm 透视缝」；顶面续机匣
##      尾顶线（上梁起点），银色垂直铰接块+双销钉凸出套侧为可见接头，
##      替换默认圆管插入
##   ⑤ 梁侧拉花三件：MK-4 DELTA 字样 + Limited 手写体斜贴花（roll ±8°）
##      + 竞速条码带×6 + 梁尾 chevron 色带两行（金色贴片——银白+金宣发
##      档识别件）+ 上梁顶棱贯穿镀铬高光折线（赛车车顶弧线意象）+
##      衔接件周边碳纤织纹带（三面映射程序织纹）+ 下弦流光条随托迁移
##      （2026-11-28 迁到楔梁下侧棱，见①R2）
## R2 托型精修（2026-11-28 用户定案「对照 ref_mkgstock 修到同角度并排
## 几乎无差」，crop_ref01-08 逐张量测）：
##   ①R2 楔梁一刀成型：R1 两段等高箱体（20/17mm）侧视读「平行薄板」，
##      参考图实为「前深后浅渐缩楔」——衔接端深 ~60mm（承接衔接套顶线
##      0.052）、托尾渐缩到 ~14mm 薄尖嵌肩垫顶角（crop_ref02 量测前深
##      ~200px/尾尖 ~35px ≈5.7:1，透视校正取 4.3:1），顶棱斜率 8.5° 与
##      R1 实测档同线（0.052→0.016/Δz 0.241），宽度前 30→后 26mm 渐缩
##      保留刀锋薄片感——_ewedge 侧缘梯形轮廓一次拉通消台阶
##   ②R2 下弦梁拆改三连杆桁架：参考图（zoom_ref03_lower 量测）无漆面
##      下弦带——镂空窗下缘即桁架下连杆，全银金属：上连杆+避震筒+下连
##      杆三杆近平行（前高后低）汇聚托尾 pad_bracket 叉耳簇（含托底支
##      脚），梁底两颗球头螺栓节点 + 避震筒前段弹簧 coil×6（粉皮图
##      zoom_ref02_buttpad 弹簧段实测）+ 筒尾立柱连梁——R1「筒+环光杆」
##      升级为参考图同款多连杆避震总成
##   ③R2 流光条随下弦拆迁：旧「下弦上缘」随下弦带消亡，迁到楔梁下侧
##      棱两侧（贴面 0.5mm 露边——与引擎组流光语言同色同能量不变）
## R3 验收返工（2026-11-29 五条，crop_ref02_stock/crop_ref03_linkage/
## crop_ref03_stock/shot_stock_mkgin_close 逐条对照）：
##   ①R3 上梁加厚加宽：宽 30/26→40/34mm（前/后全宽）、尾段梁深 14→30mm
##      （托高 92mm 的 ~1/3=官方厚比档；crop_ref02 实测官方上梁厚约占托高
##      1/3 且更宽）——顶棱 8.5° 实测线不动，底线尾部下探；镀铬顶棱条/
##      流光条/拉花贴花逐件随新梁面重排
##   ②R3 镂空段撑杆改斜置两段液压阻尼杆（旧「近水平弹簧导杆」判废——
##      crop_ref03_linkage 官方件：自机匣下后斜向托底的粗液压阻尼杆带端
##      头）：前耳环嵌楔梁前段底面、后耳环半嵌托尾叉耳，轴线 16° 斜置
##      （旧 7.9° 近水平废）；细前管+粗储油筒（肋环/点缀环/调节环）+细
##      活塞杆=两段式，弹簧 coil×6/下连杆拆除（官方为阻尼筒非 coilover）
##   ③R3 肩垫防滑纹+官方尾端造型（crop_ref03_stock）：横纹防滑肋×5 沿
##      12° 垫面坐装（旧斜贴条浮面 1.5~10mm 判「不可辨」废）；垫底阶梯
##      下延双级（40→26mm 收尖，官方托尾垫底伸出叉耳下方造型）
##   ④R3 衔接连续过渡消台阶（shot_stock_mkgin_close 可见的黑色碳块台阶
##      +顶面高度差）：衔接套改楔形——顶面自机匣尾顶线 0.0497 连续爬升
##      到梁起点 0.052（旧平顶 0.051 与梁 0.052 差 1mm 台阶废）；衔接
##      侧壁碳纤带整条拆除（首拍实证随坡薄带仍读「黑块」——R1 织纹带
##      两轮判废，衔接面交还连续涂面+银色铰接细节）
##   ⑤R3 托壳固定档配色银青白→粉白（对标官方疾光魅影粉白系——
##      crop_ref02_stock 亮部采样 RGB≈(250,236,246)；流光变体仍随机
##      跟色=皮肤自定色档不回退）
## R4 验收返工（2026-11-29 第二轮三条，crop_ref03_stock/shot_stock_mkgin_
## close 复检）：
##   ①R4 肩垫竖向防滑槽纹（「现为碳纤维斜纹」判废）：垫面材质弃碳纤
##      织纹档改 pad_m 近黑哑光胶（第 10 材质，钻石晶体清单同步），
##      R3 五条横肋改竖向槽纹×7（宽 4/距 8/通长 86mm，随 12° 垫面整体
##      旋转=全槽长贴面，crop_ref03_stock 垫顶缘排棱同语言）
##   ②R4 衔接消台阶二段（「银色卡榫块+机匣尾黑色块落差仍可见」）：
##      a. 衔接套拆两段——嵌入段平顶 0.0497（藏壁内）+外段自机匣真实
##      尾端 z 0.045 起坡，出壁零落差（R3 单楔出壁余 0.4mm 沿口废）；
##      b. 铰接块顶 0.058→0.0515 齐衔接坡线（旧高出坡线 6.5mm 读卡榫
##      块台阶废）
##   ③R4 液压杆后移缩短（「杆偏前且横贯镂空区，官方杆偏后从机匣下后
##      短斜向托底」）：轴线改 FE(0,-0.034,0.248)→RE(0,-0.070,0.346)
##      ——跨度 204→104mm（镂空区后 1/3）、斜角 15.4→20.1°；前耳环双
##      吊带（x ±7.5mm 错开上拉杆）挂梁底=「机匣下后」锚点；粗筒段居
##      后段，前段镂空只留上拉杆细杆（官方前段语言）
## R5 验收返工（2026-11-29 第三轮四条，shot_stock_flow vs shot_stock_
## mkgin / shot_stock_mkgin_close 复检）：
##   ①R5 两态可辨差（「流光托与专属托同为奶油黄、两态无差」——根因=
##      两张图证拍在同一枚流光变体上，非跟色失效；probe 段 mkgin/close
##      主图证改系列本体态、flow 图证保留流光态，两态色相可辨；流光
##      跟随断言原样保留）
##   ②R5 目标配色统一（「全套变黄偏离粉白系也丢极光浅蓝主题」）：本体
##      态整枪统一 base paint 银蓝=极光浅蓝主题（R1-R4 图证全为随机
##      变体滚色，本体态从未出过图）；流光变体随机色=既有抽奖特性
##      （「每次抽取随机流光配色」用户定案）不在本轮收窄；托固定兜底
##      档维持 R3 对标官方粉白档（provider 缺席态才渲染，图证不出）
##   ③R5 大面积竖向防滑槽（「肩垫上端仍碳纤维斜纹」）：槽纹通长
##      86→92mm（98mm 垫高只留 3mm 边距）；垫尾双级下延织纹档→pad_m
##      ——整垫组件再无斜纹面（carbon_m2 退出托件材质集）
##   ④R5 过渡件同色化（「黄托↔银卡榫↔金棕机匣色阶台阶」）：铰接块/
##      双销钉 joint_m 银档→paint_m 托主涂档，衔接缝两侧同色；托↔机
##      匣残存色差=同 paint 异材质路径（GLB 纹理乘色）属皮肤重涂域
## R6 验收返工（2026-11-29 第四轮三条）：
##   ①R6 竖向细密防滑槽（「槽纹方向为横向」）：槽纹 9 条(宽3/距6)→
##      **13 条(宽 2/距 4mm)** 细密档；横向误读源=垫尾双级横棱——改单
##      级斜尾一块板（同 12° 垫面延续，无横棱）
##   ②R6 衔接残余落差二件（「白色细竖条+机匣尾黑色横块小落差」）：
##      a. 白竖条=铰接块（旧 x ±0.021 比梁宽 1mm/侧）z 尾 0.140 与梁前
##      缘 0.139 之间在 x ±20..21 带留 1mm×2.5mm 看穿缝——铰接块改
##      x ±0.020 与梁侧齐平（同 paint_m 共面 z-fight 不可见）、z 尾延
##      0.1425 与衔接套尾齐平盖缝；b. 黑横块小落差=铰接块平顶在衔接
##      坡线上 ±0.3mm 残差——顶面随坡 rot -1.35° 零落差；c. 镀铬顶棱
##      两段收位（旧前段端面顶进铰接块后缘白条/尾段越梁尾 0.5mm 露
##      白）——115mm 长段内收 z 0.145..0.260 / 0.258..0.373
##   ③R6 托壳蓝色（「皮肤自定色，若对标官方需调粉白」）：本体态托跟
##      base paint 极光银蓝=R3 定案主题档，流光变体随机色=抽奖特性，
##      托固定兜底档维持 R3 对标官方粉白——皮肤主题色（粉白 or 浅蓝）
##      属 mk4 皮肤/抽奖域决策，本轮不动
## R7 验收返工（2026-11-29 第 1 轮验收 10.5/11、相似度 77%<95% 四条，
## crop_ref02_stock/crop_ref03_stock 对照；R6③「主题色域决策」被本轮
## 验收裁决覆盖）：
##   ①R7 装配态托主涂钉官方粉白档（95 门槛最大缺口）：旧 flow 分支
##      paint_m 全参吃装配 paint——本体态=base paint 银蓝(0.52,0.60,0.75)
##      与官方疾光魅影粉白系（crop_ref02_stock 亮部 RGB≈250,236,246）色
##      相级不符。装配态（本体/流光变体）paint_m albedo/质感/emission 全
##      钉 R3⑤ 粉白车漆档（0.87,0.80,0.86）不再跟变体；「随机流光配色」
##      抽奖语言收敛到流光条/点缀环 emission 跟变体 em（整枪重涂照旧跟
##      色不冲突——专属托是独立换模件按官方对标档恒定）
##   ②R7 镂空段开放度（「托壳下缘本体偏厚遮住骨架，官方桁架/缓冲筒全
##      外露」）：楔梁下缘削薄——底线前站 -0.008→+0.006（前段梁厚
##      60→46mm）直线过渡到尾站 -0.014（尾深 30mm≈托高 1/3 官方厚比档
##      不动）=镂空窗全线抬 6~14mm；流光条/前吊带/球头螺栓/上拉杆前端
##      锚随新底线重排（上拉杆 8.4→8.2°、长 191.6→203.9mm 嵌回梁体）
##   ③R7 肩垫轮廓（「官方垫板微弯弧+下端前勾，本厂是直板+单级斜尾块」）：
##      垫板拆三段链装微弯弧（顶角不动、12→15→19° 逐段加垄、段高
##      36/34/28mm=总高 98mm 档保留）；垫尾单级斜尾块改 32° 续弧前勾
##      小件（26×24mm 薄板，勾尖包络≈旧档、z 前移 ~13mm）；防滑槽×13
##      随弧三段贴装
##   ④R7 侧标补连字符：「MK4 DELTA」→「MK-4 DELTA」（官方 crop_ref02/
##      03 侧标同款）
## R8 验收返工（2026-11-29 第 2 轮验收 9.25/11、相似度 88%<95%，四条）：
##   ①R8 流光变体态跟色破链修复（「托壳主涂 albedo 恒钉粉白不跟流光变
##      体色，flow2.png 军绿变体托壳仍粉白」——R7 全态钉档把变体态也钉
##      死判废）：hd_stash.skin_paint_of 变体分支新增 "variant" 标记键
##      （本体 mk4_speed 表档无此键=false），hd_guns flow 分支拆两级——
##      flow_var（仅抽奖流光变体态）paint_m 恢复五参跟变体色；本体态维
##      持粉白钉档（第 1 轮验收定案保留）；流光条/点缀环 em 两态都跟
##   ②R8 钉档提亮（「粉白在靶馆暗环境读奶油粉褐，官方棚拍亮粉白 250,
##      236,246」）：albedo 0.87/0.80/0.86→0.97/0.905/0.955、metallic
##      0.45→0.2（漫反射主导）、roughness 0.30→0.38（减暗部吃光）
##   ③R8 桁架三线全外露（「官方上/下双连杆+避震筒三线全外露，本厂下弦
##      连杆仍被托壳本体遮挡」）：a. 镂空窗再下开——楔梁拆三段，前段底
##      线 +0.014→+0.010（窗段底线再抬 8mm）；b. 下弦连杆明装——新增
##      strut_lower 细杆自衔接套后腔底出壁、阻尼筒下方平行潜行入托尾叉
##      耳下缘（上拉杆同步改自衔接套后腔出壁=全窗可见）→ 三线桁架语言
##      对齐官方
##   ④R8 中段下凸块斜切（「凸块下缘改斜切收边」）：斜切段 z 0.262..0.295
##      底线 +0.010→-0.002=-20° 斜切面，凸块前下角利落收边；尾段顺坡
##      -0.002→-0.014 入垫顶角（尾深 30mm 档不动）
## R9 验收返工（2026-11-29 第 3 轮验收 10.9/11、相似度 89%<95%，两条）：
##   ①R9 侧带占比（「窗下开后托壳上带只剩约 1/3 托高，官方侧板约占
##      55-60% 且 MK-4 DELTA 大字横贯宽侧板」）：镂空窗上缘回落 5mm 加
##      宽侧带——前段底线 +0.014/+0.010→+0.009/+0.005（梁厚 R8 38mm→
##      43mm=R7 46mm 与 R8 折中档，窗仍大于 R7）；侧标字号 px 0.00016→
##      0.0002（字高 ~12.8mm=侧带 41%·大字档）随侧带居中 y 0.0245，条
##      码带 y 0.029→0.0355 上移让位（铬棱条下方、大字上方）
##   ②R9 连杆杆径加粗（「官方双连杆+避震筒杆径粗金属感重，本厂上拉杆/
##      下弦连杆细杆单薄」）：上拉杆 r3.5→**r5.5(+2mm)**（锚点下探
##      +0.003 防顶穿前段梁底）、下弦连杆 r3→**r5.0(+2mm)**（x0 单杆加
##      粗会吃阻尼储油筒下缘——改 x ±13mm 双杆对称对，3D 轴距最小
##      17.3mm 不互穿、侧视读单根粗连杆）；吊带外移 ±9.5mm、球头螺栓/
##      流光条随新底线重排
## R10 验收返工（2026-11-29 第 4 轮验收 10.9/11、相似度 91%<95%，两条）：
##   ①R10 侧带占比再回抬（「本厂约 45-50% vs 官方 55-60%——镂空窗上缘
##      再回抬 2~3mm」）：前段底线 +0.009/+0.005→**+0.006/+0.002**（再
##      回落 3mm，前段梁厚 46mm；侧带:窗 ≈38:65≈59% 落官方档）；斜切段
##      +0.002→-0.008（-17° 档保留）、尾段 -0.008→-0.014（尾深 30mm 档
##      不动）；流光条/吊带/球头螺栓/上拉杆随新底线重排
##   ②R10 储油筒加粗提厚重（「官方储油筒粗大居中非常显眼，本厂筒身细长
##      带蓝圈——筒径加粗约 2mm、缩短细杆段」）：储油筒 r10.5→**r12.5
##      (+2mm)**、长 46→56mm 前移居中（厚筒占比 54%→70%）；细前管 32→
##      **24mm**（细杆段缩短 10mm）；包络环随筒 +2（collar/ring_blue
##      12/14.2、调节环双环 10.5/12.5、杆导环后移 0.083）；上拉杆锚点再
##      下探 (0,0,0.142) 防顶穿回抬后梁底、下弦双杆外移 x ±14mm 避加粗
##      筒（3D 轴距最小 18.1mm>17.5）
## R11 验收返工（2026-11-29 第 5 轮验收 10.9/11、相似度 93%<95%，
## 「连续两轮分数不动：放弃细节修补，对照官方建模重审托型整体轮廓/托长
## 与材质跟随机理」——托长 R3 实测档 241mm 与官方对位不再动、材质跟随
## R8① variant 分流链已实证（流光态跟色/本体态钉档断言双 PASS）不动，
## 落点两件）：
##   ①R11 镂空窗回矩形（「本厂窗随底线斜切走势呈平行四边形，官方窗矩形
##      规整——窗缘改直线段组合」）：a. 窗顶盖 z 0.139..0.262 底线压平
##      +0.002 恒高（斜切走势废）；b. 窗尾立面 z 0.262..0.270 陡降
##      +0.002→-0.008（-51° 近竖直直线段，凸块斜切利落语言收成棱角陡坡
##      保留）；c. 凸块 z 0.270..0.380 底线 -0.008→-0.014 缓坡入垫顶角
##      ——窗=平顶+z 0.1425/0.262 直缘读矩形；流光条转正 rot 0°、吊带/
##      球头螺栓/上拉杆锚点 (0,-0.004,0.142) 随新底线重排
##   ②R11 调节环网纹刻度（「官方调节环带网纹刻度，本厂只有蓝圈双环平滑
##      筒身」）：前调节环外缘贴 18 齿放射刻度（齿 radial 2.5/切向
##      1.5/轴向 4mm，齿心 r 12.25 外露 1mm），rotX 110.1° 局部架随阻尼
##      轴=滚花调节圈刻度机械感
## R12 验收返工（2026-11-29 第 6 轮验收 10.95/11、相似度 94%<95%，
## skinLinked=true，两条微观档）：
##   ①R12 微观做旧层（「官方棚拍侧板边缘高光渐变与字面做旧，本厂纯几何
##      件无做旧」）：a. 程序化做旧贴图 128²（固定种子：底 0.98+260 颗
##      斑驳 0.88~0.95 半数拖尾+26 条 1px 细刻线 0.82~0.90）——paint_m/
##      joint_m triplanar 双材质消费（壳面做旧刻线/金属机加纹），uv1_
##      scale 30/55=刻线 0.3~0.8mm 档、均值 ~0.95 不回退 R8② 提亮；钻
##      石典藏变体不贴（晶体纯净语义）；b. 窗缘下棱 1.4mm 暗角条（dark_
##      m2=边缘阴影渐变）；c. Label3D 字面做旧——每侧双层（底层深做旧
##      色内嵌/下错/后错露暗晕+面层 α0.88 褪色感），契约名挂面层不变
##   ②R12 弹簧上移半环（「官方窗内可见细弹簧段，本体态被储油筒遮挡仅钻
##      石态可见——弹簧位上移半环」）：新增 6 圈细簧 r6/8 绕细前管
##      （圈距 2.8mm 沿轴 0.006..0.020），整组 ⊥ 面上移半环 +5mm=簧体
##      骑管上缘全外露（储油筒 0.022..0.078 不再遮簧，本体态即活簧可
##      辨）；chrome_m 弹簧钢档；与前耳环轴向净距 3.25mm、与上拉杆
##      2.4mm 不互穿
## R13 验收返工（2026-11-29 第 7 轮验收 10.95/11、相似度 94.5%<95%，
## skinLinked=true，两条微观档）：
##   ①R13 做旧贴图对比度提一档（「靶馆实时光下刻线/斑驳对比度偏弱——
##      斑驳 0.88~0.95→0.82~0.92、刻线 0.82~0.90→0.78~0.86」）：R12 判
##      废的贴图按验收值档**重回且只挂 paint_m**（大面积壳面做旧；金属
##      簇不挂=R12 triplanar 双材质拖慢检视尾翼段四条时敏门的降载回归，
##      探针复验门破即回退几何案）；几何刻线组/暗角条/筒身刻线环照旧
##   ②R13 弹簧加密修长（「官方簧段更密集修长」）：6 圈圈距 2.8→**8 圈
##      圈距 2.2mm**（沿轴 0.005..0.0204，尾圈不吃储油筒前缘、首圈不碰
##      前耳环），上移半环 +5mm 档保留
## R14 验收返工（2026-11-29 第 8 轮验收 10.7/11、相似度 93%<95%，
## skinLinked=true，两条主档+一条次级档）：
##   ①R14 做旧斑驳边缘加权（「斑驳仍固定种子 260 颗均匀撒点，官方
##      crop_ref03_stock 越近棱线/角部越密越暗」判废均匀档）：斑驳撒点
##      改**按到面缘距离加权**——拒绝采样接受率 0.10+0.90·w²（w=1-d/40
##      缘衰减带，缘带密度 ~10× 深处、角部双近缘双高权）+暗度随 w 从深
##      处 0.88~0.94 线性压到缘带 0.80~0.86；总数 260/种子 20261129/壳
##      面均值 ~0.90 档不变
##   ②R14 簧丝细化（「官方簧丝更细修长」）：shock_coil 外径 0.008→
##      **0.007**（torus 径厚 0.001=丝径 1mm，与注释簧丝 1mm 档对齐，
##      旧 0.008 实为 2mm 丝径判废；尾圈不吃筒缘 0.0214<0.022 随之成立）
##   ③R14 尾段薄尾收尖（次级残差「上梁尾段深度 30mm 仍略厚于官方薄
##      尾收尖，crop_ref02_stock 官方梁尾更薄尖」）：beam_tail 底线尾站
##      -0.014→**-0.010**（尾深 30→26mm；顶棱 0.052→0.016 实测线不动，
##      球头螺栓 z 0.300 站随新底线重排 -0.0085）
## R15 验收返工（2026-11-29 第 9 轮验收 10.8/11、相似度 94.6%<95%，
## skinLinked=true，三条次级微观档）：
##   ①R15 缘带斑驳再压暗一档（「缘带 0.80~0.86 偏温和，官方棱线磨损
##      近黑更锐」）：暗度插值缘带端 0.80~0.86→**0.72~0.80**（拖尾
##      0.74~0.82；深处 0.88~0.94/总数/种子/密度加权档全不动）
##   ②R15 簧圈距交错消 moiré（「8 圈密排簧 1440p 常视读棋盘 moiré——
##      圈距或环段数可微调」）：圈距等距 2.2mm→**交错 ±0.2mm**（序列
##      1.8~2.6mm 非周期打断等距采样干涉；均值 2.26mm=R13 密集档不变；
##      首圈前缘 4.3mm/尾圈后缘 21.1mm 双净距约束照旧；环段 36×18 不动
##      保近景圆润剪影）
##   ③R15 镀铬顶棱条收宽（「高光条仍比官方粗，官方细高光折线——条宽
##      再收 1mm 档」）：条宽 41→40mm / 35→34mm
## R16 验收返工（2026-11-29 第 10 轮验收 10.8/11、相似度 94.8%<95%，
## skinLinked=true，三条根治档）：
##   ①R16 簧改单螺旋管根治 moiré（「交错 ±0.2mm 只改变图案——根治：
##      8 环实体换单条螺旋管网格」）：shock_coil 改 _ehelix 连续螺旋
##      扫掠管（轴线=阻尼轴、簧心 r6.5/丝径 1mm、8 整圈螺距 2.1mm 轴
##      向 0.0043..0.0211、上移半环 +5mm 不变）——无「8 独立环+等距
##      缝」双重周期结构；顶点 ~2.1k 比旧 8×torus ≈5.6k 降 62%
##   ②R16 缘-心做旧再拉开（「实拍均值差仅 0.03——缘带端再压或 w² 改
##      w³ 收窄过渡带」两案并用）：缘带端 0.72~0.80→**0.65~0.72**
##      （拖尾 0.67~0.74）+密度权重 w²→**w³**（样本贴缘聚集）
##   ③R16 顶棱条前段完全内嵌（「前段仍比梁身宽 0.8mm 出侧亮边——官方
##      完全内嵌细折线」）：前段宽取覆盖段最窄站 36.99mm→**37mm**
##      （尾端站齐平、头端内嵌 1.4mm/侧，全段零出侧亮边；尾段 34mm
##      不变）
## R17 验收返工（2026-11-29 第 11 轮验收 10.8/11、相似度 94.9%<95%，
## skinLinked=true，三条可读性档）：
##   ①R17 簧丝微增 0.6mm 档（「单螺旋管已消棋盘，但 1mm 丝径+2.1mm
##      螺距常视欠采样读不出清晰圈线——丝径微增或补近景证图」）：丝径
##      1→**1.6mm**（无渲染环境出不了近景证图，取丝径档）+螺距
##      2.1→2.05mm 保尾缘 0.5mm 净距不吃储油筒；径向环带 5.7~7.3mm
##   ②R17 缘-心对比两案并用（「实拍均值差 −0.039/暗像素率比 1.79×，
##      官方棱线近黑擦痕更强——缘端再压或衰减带收窄」）：缘带端
##      0.65~0.72→**0.60~0.66**（拖尾 0.62~0.68）+衰减带 40px→**24px**
##      （≈6.25mm 暗带贴棱线）
##   ③R17 流光条可读性提档（「1440p 读不出跟色（1-2px 细条）——条宽
##      或 emission_energy_multiplier 提一档」）：条宽（x 厚）1.2→
##      **2.0mm** + 能量 0.45→**0.65**（两案并用；两态跟色链 probe 断
##      言原样不动）
##   托型整体轮廓/托长复审（验收「换思路」总提示）：托长 241mm=R11
##      定案「R3 实测档与官方对位不再动」；骨架镂空段 R11 矩形窗+R14
##      尾深 26mm 档即当前最新官方对照产物，无新官方量测前不盲改；材质
##      跟随机理=probe 断言双态实测通过（流光态跟变体色/本体态钉档），
##      非本轮缺口
## R18 验收返工（2026-11-29 第 12 轮验收 10.5/11、相似度 91%<95%，
## skinLinked=true，三条一级结构差）：
##   ①R18 窗下粉带剪除（「beam_drop/beam_tail 把粉壳延到窗下 y
##      -0.008/-0.014 连成粉框包裹镂空窗，官方窗下缘开放无漆面只有银色
##      杆件——剪除或收窄窗下粉带」）：窗尾立面 10mm 粉框改 **4mm 窄沿
##      口**（+0.022→+0.018），凸块/尾段底线 +0.018→+0.002 随顶线缓收
##      ——窗下无漆面连框只余杆件
##   ②R18 梁可见面收 30mm 档（「官方 ~24-28% vs 本厂 ~51%——上梁厚
##      38-43mm 收 ~30mm 档并随收窗下带」）：窗线（梁底线）+0.002→
##      **+0.022 恒高**（前段梁厚 50→30mm=32.6%，窗顶缘平直=矩形读数
##      沿 R11 不破）；流光条/暗角条/刻线×3/大字/条码带/球头螺栓/筒尾
##      立柱随新窗线逐件重排（大字 y 0.0330、条码带改前段短桩随顶线、
##      尾深 26→14mm 薄尖=R2 量测 4.3:1 档回归）
##   ③R18 肩垫垫厚收 1/3 档（「官方薄垫斜置带织纹——垫厚收 1/3 并保竖
##      槽纹」）：垫板厚 10→**7mm**（三段同收），13 条竖槽贴面沿段法线
##      同步内移 1.5mm（嵌 0.5/露 3.5 不变）
## R19 验收返工（2026-11-29 第 13 轮验收 10.7/11、相似度 94.5%<95%，
## skinLinked=true，三条可读性归简档）：
##   ①R19 铬带暗场读亮（「顶棱黑铬带暗顶环境读粗黑条——chrome_m 反射
##      环境致，提 chrome roughness/metallic 档或再减条厚」两案并用）：
##      chrome_m metallic 1.0→**0.75**/roughness 0.08→**0.22**（镜面反
##      射暗顶近黑→缎面铬漫反射取亮）+条厚 3→**2mm**；簧体同档受益
##   ②R19 簧段接受现档（「1440p 常视密点块=固有欠采样，补近景证图或
##      接受」）：接受现档（headless 出不了近景证图；丝径 1.6/螺距
##      2.05/缎面铬亮档已连轮调至采样友好）
##   ③R19 镂空区减一线归简（「上拉杆+双下弦杆+立柱比官方单阻尼筒略
##      繁——减一线」）：剪除筒尾立柱 strut_post（非官方三线语言附
##      件）→镂空区恢复官方三线（上连杆/避震筒/下连杆）读数
## R20 验收返工（2026-11-29 第 14 轮验收 10.8/11、相似度 94.8%<95%，
## skinLinked=true，两改一证）：
##   ①R20 簧段近景证图（「簧段常视密点块已接受现档但仍是与官方棚拍簧
##      丝清晰度最后一处可辨差——如需冲 95 补一档近景证图」）：probe
##      枪托段新增 shot_stock_spring_close.png（fov 40 近机位对准阻尼
##      簧段；窗口模式验收跑出图，headless 照旧跳存图只过断言）
##   ②R20 铬带发丝档（「部分角度仍有灰影重于官方发丝亮线——再降条厚
##      1.5mm 或取消侧亮边」）：条厚 2→**1.5mm**（凸出 1.0→0.75mm 侧
##      读灰影随厚度收窄）+倒角 0.0006→**0.0003** 保实厚 1.5mm（圆角
##      实厚公式 2×(hi+c) 约束）；缎面铬材质档 0.75/0.22 不动
##   ③R20 缘带再压近黑一档（「缘-心对比官方更锐（近黑擦痕）——缘带端
##      0.55~0.60 一档」）：缘带端 0.60~0.66→**0.55~0.60**（拖尾
##      0.57~0.62；深处/总数/种子/w³/24px 带全不动）
## R21 验收返工（2026-11-29 第 15 轮验收 10.8/11、相似度 94.9%<95%，
## skinLinked=true，一改两维持）：
##   ①R21 簧段近景证图重调机位（「shot_stock_spring_close 画框只含梁
##      顶/铬带，阻尼簧段在框外——重调近景机位对准避震簧段」）：摆枪
##      架估框改 **world 级对准**——取簧管网格 AABB 心全局坐标、相机
##      沿现视线回撤 0.19m look_at 簧心 fov 35（拍后还原相机全变换
##      +fov）；证图需窗口模式验收跑落盘
##   ②R21 铬带维持发丝档（「灰影残档已到发丝线但个别角度仍略重——维
##      持现档并以检视模式近景复验」）：条厚 1.5mm/缎面铬 0.75/0.22 不
##      动；复验口径=shot_stock_mkgin_close + shot_stock_spring_close
##      两张近景
##   ③R21 缘带维持 0.55~0.60（「已接近官方擦痕强度，不建议再压以免脏
##      面」）：定档不再动
## 刀2 材质跟随装配变体（2026-11-28）：skin_paint_provider 取装配 paint
## （与整枪重涂 _apply_skin_paint 同源）——a. 钻石典藏变体（paint.
## diamond=true）骨架托整体晶体化（全 9 材质套 _crystal_mat=主链 diamond
## 分支同参：ALPHA 透明+albedo α 钉 HDStash.DIAMOND_ALPHA+clearcoat
## 1.0+rim 2.0+rough 0.06+金属钳 ≤0.12）；b. 流光变体主涂面（楔梁/衔接
## 套）albedo/em/glow/metallic/rough 全跟变体、流光条与点缀环 emission
## 跟变体 em——整托配色与枪身一致；金属机械件/碳纤肩垫/镀铬棱线不跟随
## （参考图橙/粉两皮银桁架黑肩垫恒定）；c. 未装配/provider 未注入（探针
## 裸调）回银蓝超跑固定档零变化。备注定案：需求备注「alpha≈0.42/金属
## 0.9」是 R1 验收纠偏前旧档——主链已两轮实证纠偏（高金属杀漫反射=透
## 壳不成立、暗场深蓝近黑），托件跟主链同参不回退旧值
## R7 修订（2026-11-29 第 1 轮验收）：b 档「主涂面全跟变体」判废——装配态
## paint_m（楔梁/衔接套）恒钉官方粉白档（见下方 R7 注），刀2 跟随链只保
## 流光条/点缀环 emission 跟变体 em；a/c 档不变
## R8 再修订（2026-11-29 第 2 轮验收）：R7「全态钉档」把流光变体态也钉死
## 判废（「skinLinked 流光态破链」）——b 档按 paint["variant"] 分流恢复：
## 流光变体态 paint_m 五参跟变体色、本体态维持粉白钉档（见下方 R8 注）
func _mount_stock_skin(gun: Node3D, gid: String) -> Node3D:
	if not _stock_skin_on(gid):
		return null
	var st := Node3D.new()
	st.name = "stock_mkgin"
	st.position = Vector3(SKIN_STOCK[gid]["pos"]) + _hold_delta(gid)
	gun.add_child(st)
	# —— 材质（刀2 2026-11-28 跟随装配变体：skin_paint_provider 取装配
	#    paint（与整枪重涂 _apply_skin_paint 同源同参——钻石分支参数见
	#    段头注「备注定案」，不回退 0.42/金属0.9 旧档）；固定档兜底=银蓝
	#    超跑车漆+镀铬顶棱+银色金属机械件+缎面碳纤肩垫+深蓝流光，独立
	#    材质实例不进整枪重涂。首拍判图：高金属度档在靶馆暗环境读「石墨
	#    深灰」，metallic 降 0.45 让漫反射主导、albedo 提亮回「银蓝车漆」
	#    档）——
	var paint: Dictionary = {}
	if skin_paint_provider.is_valid():
		paint = skin_paint_provider.call(gid)
	var dia := bool(paint.get("diamond", false))
	var flow := not paint.is_empty() and not dia
	var paint_m := StandardMaterial3D.new()
	# 粉白车漆（R3⑤ 定档 → R7 本体态钉档 → R8 验收②提亮：第 2 轮验收
	#    「托壳粉白在靶馆暗环境读奶油粉褐，官方棚拍亮粉白 crop_ref02_stock
	#    RGB≈250,236,246——albedo 提亮或 metallic 0.45→0.2、roughness 微升
	#    减暗部吃光」：albedo 0.87/0.80/0.86→0.97/0.905/0.955 近官方采样
	#    档、metallic 0.45→0.2（漫反射主导=暗场亮读）、roughness 0.30→
	#    0.38（减高光暗部）。本体态/provider 缺席兜底统一此档；流光变体态
	#    走 paint["variant"] 分支跟变体色（R8①）；钻石典藏变体仍走
	#    _crystal_mat 整托晶体化不回退）
	paint_m.albedo_color = Color(0.97, 0.905, 0.955)
	paint_m.metallic = 0.2
	paint_m.roughness = 0.38
	paint_m.clearcoat_enabled = true
	paint_m.clearcoat = 0.5
	paint_m.clearcoat_roughness = 0.25
	# 镜面镀铬（R19 验收①「顶棱黑铬带在靶馆暗顶环境仍读粗黑条（官方为
	#    细亮折线）——chrome_m 反射环境致，可提 chrome roughness/metallic
	#    档」）：metallic 1.0→**0.75**、roughness 0.08→**0.22**——镜面档
	#    在暗顶下反射近黑环境读「黑条」，降金属/提粗糙=缎面铬向漫反射
	#    与环境光取亮（albedo 0.98 近白主导），暗场读细亮线；弹簧钢簧体
	#    同档受益（暗场簧线由暗点转亮点，R17② 密点块可读性顺带提一档）
	var chrome_m := StandardMaterial3D.new()
	chrome_m.albedo_color = Color(0.98, 0.99, 1.0)
	chrome_m.metallic = 0.75
	chrome_m.roughness = 0.22
	var joint_m := StandardMaterial3D.new()
	joint_m.albedo_color = Color(0.85, 0.88, 0.92)
	joint_m.metallic = 0.8
	joint_m.roughness = 0.25
	# 缎面碳纤（R1 验收「近机匣碳纤纹理带/托底板网格纹实拍不可辨」返工）：
	# 8×8 双灰斜纹程序织纹 + 三面映射（uv1_scale 90 → 织纹块 ~2.8mm）铺
	# 肩垫+衔接带，albedo 底色压 0.30 档与浅银灰防滑网格条 grid_m（0.45
	# 档+金属）拉开亮度/质感双差——实拍近景可辨
	var weave := Image.create_empty(8, 8, false, Image.FORMAT_RGB8)
	for wy in 8:
		for wx in 8:
			var wb := 1.0 if (wx + wy) % 4 < 2 else 0.42
			weave.set_pixel(wx, wy,
					Color(wb * 0.93, wb * 0.96, wb))
	var weave_tex := ImageTexture.create_from_image(weave)
	var carbon_m2 := StandardMaterial3D.new()
	carbon_m2.albedo_color = Color(0.30, 0.31, 0.34)
	carbon_m2.albedo_texture = weave_tex
	carbon_m2.uv1_triplanar = true
	carbon_m2.uv1_scale = Vector3.ONE * 90.0
	carbon_m2.metallic = 0.35
	carbon_m2.roughness = 0.42
	carbon_m2.clearcoat_enabled = true
	carbon_m2.clearcoat = 0.5
	carbon_m2.clearcoat_roughness = 0.28
	# 垫面哑光黑胶（R4 验收「肩垫现为碳纤维斜纹、缺官方竖向防滑槽纹」
	#    返工新增）：肩垫主面弃织纹档（斜纹盖过防滑槽读数）改近黑哑光
	#    橡胶——竖向防滑槽纹专用于垫面（垫底双级仍 carbon_m2 织纹档）
	var pad_m := StandardMaterial3D.new()
	pad_m.albedo_color = Color(0.07, 0.075, 0.085)
	pad_m.roughness = 0.78
	pad_m.metallic = 0.0
	var grid_m := StandardMaterial3D.new()
	grid_m.albedo_color = Color(0.45, 0.47, 0.50)
	grid_m.metallic = 0.55
	grid_m.roughness = 0.4
	# 微自发光（R6）：垫面在靶馆顶光下背光（官方棚拍有轮廓光补）——竖槽
	#    梳齿自发光 0.35 档保证任意光照下梳齿可读（仅肩垫槽纹消费）
	grid_m.emission_enabled = true
	grid_m.emission = Color(0.36, 0.38, 0.42)
	grid_m.emission_energy_multiplier = 0.35
	var dark_m2 := StandardMaterial3D.new()
	dark_m2.albedo_color = Color(0.05, 0.055, 0.065)
	dark_m2.roughness = 0.6
	var glow_m := StandardMaterial3D.new()
	glow_m.albedo_color = Color(0.06, 0.10, 0.16)
	glow_m.emission_enabled = true
	glow_m.emission = Color(0.34, 0.64, 1.0)
	# R17 验收③「流光条 1440p 读不出跟色——条宽或 emission_energy_
	#    multiplier 提一档」：能量 0.45→**0.65**（两案并用的提亮档；
	#    0.45 旧档=引擎组尾缘光带同档，托条侧读弱于引擎组故先行提档）
	glow_m.emission_energy_multiplier = 0.65
	var ring_blue_m := StandardMaterial3D.new()
	ring_blue_m.albedo_color = Color(0.05, 0.10, 0.20)
	ring_blue_m.emission_enabled = true
	ring_blue_m.emission = Color(0.30, 0.62, 1.0)
	ring_blue_m.emission_energy_multiplier = 0.5
	var gold_m := StandardMaterial3D.new()
	gold_m.albedo_color = Color(0.82, 0.62, 0.18)
	gold_m.metallic = 0.7
	gold_m.roughness = 0.35
	# 微观做旧层·贴图+几何混合案（R12 验收①几何刻线落地 → R13 验收①
	#    「做旧贴图读数对比度偏弱——斑驳 0.88~0.95→0.82~0.92、刻线
	#    0.82~0.90→0.78~0.86 提一档」）：贴图重回但**只挂 paint_m**（大面积
	#    壳面保留斑驳/刻线做旧；joint_m 金属簇不挂=R12 实测 triplanar 双材
	#    质拖慢检视尾翼段四条时敏门的降载回归——单材质待探针复验，门破
	#    即回退几何案）；程序化贴图 128² 固定种子：底 0.98 + 260 颗斑驳
	#    （R14① 边缘加权档见下）+ 26 条 1px 细刻线 **0.78~0.86**（长
	#    8~40px）——均值 ~0.90 档、R8② 提亮读数小幅回退换做旧对比度；钻
	#    石典藏变体不贴（晶体纯净语义）；几何刻线组/暗角条/筒身刻线环照
	#    旧保留（R12① 档）
	var wear := Image.create_empty(128, 128, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261129
	for wy in 128:
		for wx in 128:
			wear.set_pixel(wx, wy, Color(0.98, 0.98, 0.98))
	# 斑驳撒点·到面缘距离加权（R14 验收①「官方 crop_ref03_stock 越近棱
	#    线/角部越密越暗」返工）：d=样本到贴图四缘的最小 px 距（triplanar
	#    壳面上缘带读「面板棱线/角部磨痕」；R17 验收②「暗带更贴棱线」
	#    ——衰减带 40px≈10.4mm 收 **24px≈6.25mm**），w=1-d/24（缘 1.0→
	#    深处 0；角部 x/y 双近缘自然双高权）；
	#    a. 密度加权=拒绝采样接受率 0.10+0.90·w³（R16② w²→w³ 收窄过渡
	#    带，样本更贴缘聚集+深处留 10% 底噪不空窗）；b. 暗度加权=样本值
	#    随 w 从深处 0.88~0.94 线性压到缘带 **0.55~0.60**（越近缘越暗；
	#    R20 验收③「缘-心对比官方更锐（近黑擦痕）——缘带端再试
	#    0.55~0.60 一档」）。接受总数仍 260、固定种子 20261129 不变（拒
	#    绝采样只改「哪些点留下」，逐轮可复现）；深处提亮换缘带加暗=壳
	#    面均值档不动（R8② 提亮不回退）；半数 1px 拖尾档保留
	var got := 0
	while got < 260:
		var sx := rng.randi_range(0, 127)
		var sy := rng.randi_range(0, 127)
		var wdist := float(mini(mini(sx, 127 - sx), mini(sy, 127 - sy)))
		var wew := 1.0 - clampf(wdist / 24.0, 0.0, 1.0)
		if rng.randf() > 0.10 + 0.90 * wew * wew * wew:
			continue
		got += 1
		var sv := lerpf(rng.randf_range(0.88, 0.94),
				rng.randf_range(0.55, 0.60), wew)
		wear.set_pixel(sx, sy, Color(sv, sv, sv))
		if rng.randf() < 0.5:
			var sx2 := (sx + 1) % 128
			wear.set_pixel(sx2, sy, Color(sv + 0.02, sv + 0.02, sv + 0.02))
	for i in 26:
		var lx := rng.randf_range(0.0, 127.0)
		var ly := rng.randf_range(0.0, 127.0)
		var la := rng.randf_range(0.0, TAU)
		var ll := rng.randf_range(8.0, 40.0)
		var lv := rng.randf_range(0.78, 0.86)
		for s in int(ll):
			var px := int(posmod(lx + cos(la) * float(s), 128.0))
			var py := int(posmod(ly + sin(la) * float(s), 128.0))
			wear.set_pixel(px, py, Color(lv, lv, lv))
	var wear_tex := ImageTexture.create_from_image(wear)
	if not dia:
		paint_m.albedo_texture = wear_tex
		paint_m.uv1_triplanar = true
		paint_m.uv1_scale = Vector3.ONE * 30.0
	# 刀2 b. 流光变体跟随 → R7 改钉 → R8 验收①再改（2026-11-29 第 2 轮
	#    验收「skinLinked 流光态破链：托壳主涂恒钉粉白不跟流光变体色」判
	#    废 R7 的全态钉档）：分流依据 paint["variant"]（hd_stash.skin_paint_
	#    of 变体分支新增标记——skin_var 出的抽奖流光变体 true，系列本体
	#    mk4_speed 表内 paint 无此键=false）：a. 流光变体态 paint_m 恢复五
	#    参跟随（albedo/em/glow/metallic/rough 与整枪重涂 opaque 分支同源，
	#    flow2.png 军绿变体托壳随变体色）；b. 本体态维持 R7 粉白钉档不跟
	#    base paint 银蓝（第 1 轮验收定案保留）；c. 流光条/点缀环 emission
	#    两态都跟变体/本体 em（金属机械件/镀铬/碳纤/防滑纹照旧不跟随）
	var flow_var := flow and bool(paint.get("variant", false))
	if flow:
		glow_m.emission = paint["em"]
		ring_blue_m.emission = paint["em"]
	if flow_var:
		paint_m.albedo_color = paint["albedo"]
		paint_m.metallic = float(paint.get("metallic", 0.5))
		paint_m.roughness = float(paint.get("rough", 0.3))
		paint_m.emission_enabled = true
		paint_m.emission = paint["em"]
		paint_m.emission_energy_multiplier = float(paint.get("glow", 0.6))
	# 刀2 a. 钻石典藏变体：骨架托整体晶体化（全部 9 材质含金属件/镀铬/
	#    垫面胶——与整枪钻石蒙皮「全表面主动透明」同语义；_crystal_mat
	#    与 _apply_skin_paint diamond 分支逐参同值；R5 垫尾双级/铰接块
	#    同色化后 carbon_m2 无在用面退出清单，垫面 pad_m=R4 新增档）
	if dia:
		for cm in [paint_m, chrome_m, joint_m, grid_m, dark_m2,
				glow_m, ring_blue_m, gold_m, pad_m]:
			_crystal_mat(cm, paint)
	# ④R3+④R4 衔接套两段楔形（连续过渡消台阶——R3 出壁处余 0.4mm 沿口、
	#    R4 验收「银色卡榫块+机匣尾黑色块落差仍可见」根治两件：a. 衔接套
	#    拆两段——嵌入段 z 0.0245..0.045 平顶 0.0497（藏于机匣壁内供
	#    20.5mm 嵌入防 R1 透视缝）+ 外段 z 0.045..0.1425 自机匣真实尾端
	#    顶线 0.0497 以 1.4° 连续爬升到梁起点 0.052：出壁处与机匣顶线
	#    「零落差」，旧单楔出壁 0.4mm 沿口废；b. 铰接块顶降到衔接坡线
	#    0.0515（旧顶 0.058 高出坡线 6.5mm 读「卡榫块台阶」废）——顶线
	#    机匣→坡→铰接→梁全程连续）
	_ewedge(st, paint_m, [[0.0245, 0.0497], [0.045, 0.0497],
			[0.045, -0.046], [0.0245, -0.046]], 0.018, 0.018) \
			.name = "stock_adapter_plug"
	# 外段坡楔加宽 x ±0.018→±0.020 与梁侧齐平（R6 首拍亮像素掩模实证：
	# 套比梁窄 2mm 在衔接段留凹槽+棱边镜面高光=「白色细竖条」本体；同
	# paint_m 共面 z-fight 不可见，整段侧面 0.045..0.380 连续一体）
	var stock_adapter := _ewedge(st, paint_m, [[0.045, 0.0497],
			[0.1425, 0.052], [0.1425, -0.046], [0.045, -0.046]],
			0.020, 0.020)
	stock_adapter.name = "stock_adapter"
	# ①④+⑤R5+⑥R6 垂直铰接块（R6 终案=**全内藏**：x ±0.017 缩进衔接套
	#    ±0.018 之内——R6 首拍亮像素掩模实证：块外露边界（x ±20..21 旧
	#    看穿缝→改齐平后仍剩棱边镜面高光）就是「白色细竖条」本体，任何
	#    外露边界都出 1px 白棱线；块体全藏后衔接区只剩连续涂面+销钉端）
	#    z 0.110..0.1425 与衔接套尾齐平、顶面随衔接坡线 rot -1.35°（坡
	#    0.0497→0.052/97.5mm=1.35°）零落差；paint_m 同色化沿 R5。可见
	#    接头细节由双销钉承担（X 轴横穿，端头出衔接套侧壁 ±9mm）
	GUN_LIB.chamfer_box(st, paint_m, Vector3(0.034, 0.0815, 0.0325),
			Vector3(0, 0.0108, 0.12625), Vector3(-1.35, 0, 0), 0.002, 6) \
			.name = "hinge_joint"
	_ecyl(st, paint_m, 0.0035, 0.054, Vector3(0, 0.038, 0.125),
			Vector3(0, 0, 90)).name = "stock_pin_top"
	_ecyl(st, paint_m, 0.0035, 0.054, Vector3(0, -0.012, 0.125),
			Vector3(0, 0, 90)).name = "stock_pin_bot"
	# ①R2..①R10+①R11 楔形斜梁三段（R3 加宽档保留：宽前 40→后 34mm 渐
	#    缩；顶棱 8.5° 实测线 0.052→0.016 不动、尾尖嵌肩垫顶角——垫顶角
	#    高出梁尾 9mm 档保留；窗=平顶+z 0.1425/0.262 直缘读矩形沿 R11）。
	# R18 验收①②（第 5 轮一级差两件：「beam_drop/beam_tail 把粉壳延到
	#    窗下连成粉框包裹镂空窗，官方窗下缘开放无漆面只有银色杆件——剪
	#    除或收窄窗下粉带」+「梁可见面比例官方 ~24-28% vs 本厂 ~51%——
	#    上梁厚 38-43mm 收 ~30mm 档并随收窗下带」）：a. 窗线（梁底线）
	#    +0.002→**+0.022 恒高**（前段梁厚 50→**30mm**=托高 32.6% 档、
	#    镂空窗再开 20mm；窗顶缘平直=矩形读数不破）；b. 窗尾立面
	#    z 0.262..0.270 陡降 +0.022→**+0.018**（4mm 窄沿口=窗下粉带收窄
	#    档，旧 10mm 粉框包裹废）；c. 凸块/尾段 z 0.270..0.380 底线
	#    +0.018→**+0.002** 随顶线同率缓收（尾深 26→**14mm** 薄尖=R2
	#    crop_ref02 量测 4.3:1 收尖档回归，尾尖嵌肩垫顶角不变；pad 前立
	#    面 y -0.0107..0.0254 包住新尾底 +0.002 无透缝）——窗下无漆面连
	#    框，窗读开放；段间端点逐站连续（同 paint_m 共面接缝不可见）；
	#    流光条/条码带/大字/暗角条/刻线/球头螺栓/筒尾立柱随新窗线逐件重
	#    排（见各自 R18 注）
	var beam_wedge := _ewedge(st, paint_m, [[0.139, 0.052], [0.262, 0.03362],
			[0.262, 0.022], [0.139, 0.022]], 0.020, 0.01847)
	beam_wedge.name = "beam_wedge"
	_ewedge(st, paint_m, [[0.262, 0.03362], [0.270, 0.03292],
			[0.270, 0.018], [0.262, 0.022]], 0.01847, 0.01837) \
			.name = "beam_drop"
	_ewedge(st, paint_m, [[0.270, 0.03292], [0.380, 0.016],
			[0.380, 0.002], [0.270, 0.018]], 0.01837, 0.017) \
			.name = "beam_tail"
	# 侧板下缘暗角条（R12 验收①「边缘暗角」档；R18② 随窗线 +0.022 重
	# 排，条上缘贴线 0.0220）：窗缘下棱贴 1.4mm 暗条——侧视读「下缘阴
	# 影渐变」收官微观做旧
	_ebox(st, dark_m2, Vector3(0.037, 0.0014, 0.123),
			Vector3(0, 0.0213, 0.2005), Vector3.ZERO).name = "beam_edge_shade"
	# 侧板做旧刻线组（R12 验收①「程序化做旧刻线」几何案）：细前管侧板
	# 三条长短错落 0.6mm 细刻线（z 0.168/0.217/0.249，x 贴渐缩侧面
	# +0.5mm 浮贴）+ 衔接套侧一条——dark_m2 暗线读「磨损划痕」。R18②
	# 随窗线 +0.022 重排：三条压**窗线上沿 0.0228**（窗线 0.022 与流光
	# 条下缘 0.0234 之间 1.4mm 窄带内 0.3mm 间隙双让）；几何件零渲染
	# 开销（triplanar 贴图案实测拖慢检视尾翼段时敏门判废）
	for sc in [[0.168, 0.055, 0.0228, 0.02014], [0.217, 0.095, 0.0228, 0.01953],
			[0.249, 0.070, 0.0228, 0.01913], [0.095, 0.060, -0.010, 0.0185]]:
		for sd_x in [-1.0, 1.0]:
			_ebox(st, dark_m2, Vector3(0.0009, 0.0006, sc[1]),
					Vector3(sd_x * sc[3], sc[2], sc[0]), Vector3.ZERO)
	# 顶棱镀铬高光折线两段（沿楔梁顶线分段贴装——比新梁身微宽 0.5mm/侧，
	# 侧视读「贯穿亮边」；斜率 8.5° 与顶线同线；R3 随梁加宽 41/35mm。
	# R6 收位：旧前段 z 0.139 起步——端面顶进铰接块后缘读「白色细竖条」，
	# 尾段 0.3805 越梁尾 0.5mm 尾部露白——两段改 115mm 长、z 0.145..0.260
	# / 0.258..0.373（段内重叠 2mm 续亮边、距铰接块后缘 5mm/梁尾 7mm 收
	# 位，端面全藏梁体内）。R15 验收③「高光条仍比官方粗（官方细高光折
	# 线）——条宽再收 1mm 档」：条宽 41→40mm / 35→34mm。R16 验收③
	# 「前段仍比梁身宽 0.8mm 出侧亮边——官方完全内嵌细折线，前段再收至
	# 与梁身齐平」：前段宽取梁身**覆盖段最窄站** z 0.260 的 36.99mm 整
	# 档 **37mm**——尾端站齐平、头端 z 0.145 内嵌 1.4mm/侧，全段零出侧
	# 亮边（旧「贯穿亮边」侧读让位官方内嵌细折线档；厚 3mm/长 115mm/
	# 斜率 8.5°/收位不动；尾段 34mm 内嵌档不变）。R19 验收①「或再减条
	# 厚」并案：条厚 3→2mm。R20 验收②「部分角度仍有灰影重于官方发丝亮
	# 线——再降条厚 1.5mm 或取消侧亮边只留顶棱线」：条厚 2→**1.5mm**
	# （发丝亮线档；条心不动凸出再降 0.25mm，侧读灰影随厚度收窄）；倒
	# 角 0.0006→**0.0003** 同步收（chamfer_box 圆角实厚=2×(hi+c)，
	# 1.5mm 档需 c≤0.00035 方保实厚 1.5mm——0.0004 下限钳制下 hi=
	# 0.00045+c=0.00075 恰=半厚）
	GUN_LIB.chamfer_box(st, chrome_m, Vector3(0.037, 0.0015, 0.115),
			Vector3(0, 0.0425, 0.2025), Vector3(8.5, 0, 0), 0.0003, 4)
	GUN_LIB.chamfer_box(st, chrome_m, Vector3(0.034, 0.0015, 0.115),
			Vector3(0, 0.0256, 0.3155), Vector3(8.5, 0, 0), 0.0003, 4)
	# ③R2+②R7+③R8+①R9+①R10+①R11 流光条×2（迁楔梁下侧棱两侧——贴面
	#    外露 0.6mm，与引擎组流光语言同色同能量不变；R3 x 随梁加宽到新侧
	#    面+0.00065。R11 随窗顶压平后前段底线（+0.002 恒高）重排：条走前
	#    段窗线 z 0.170..0.255（长 85mm）、条心贴底线 2.8mm（y 0.0048）、
	#    随平底线转正 rot 0°，节点名给 probe/test 断言用）。R17 验收③
	#    「流光条 1440p 截图读不出跟色（1-2px 细条）——条宽或能量提一
	#    档」：条宽（x 厚）1.2→**2.0mm**（1440p 常视 1~2px→2~3px；能量
	#    0.65 档见 glow_m 定义处 R17 注）。R18② 随窗线 +0.022 重排：条
	#    心=窗线+2.8mm=**y 0.0248**（rot 0 平窗线档不变；与大字字底
	#    0.0266 间 0.4mm 让位，刻线压其下 0.0228）
	_ebox(st, glow_m, Vector3(0.002, 0.0028, 0.085),
			Vector3(-0.01974, 0.0248, 0.2125), Vector3.ZERO) \
			.name = "beam_glow_l"
	_ebox(st, glow_m, Vector3(0.002, 0.0028, 0.085),
			Vector3(0.01974, 0.0248, 0.2125), Vector3.ZERO) \
			.name = "beam_glow_r"
	# ②R3+②R4+②R10 斜置两段液压阻尼杆（crop_ref03_linkage 官方件；R4
	#    验收「杆偏后从机匣下后短斜向托底」档保留：轴线 FE(0,-0.034,
	#    0.248)→RE(0,-0.070,0.346)，20.1° 短陡斜置 rotX 110.1。R10 验收②
	#    「官方储油筒粗大居中非常显眼，本厂筒身细长——筒径加粗约 2mm、
	#    缩短细杆段提厚重感」：储油筒 r10.5→**r12.5(+2mm)**、长 46→56mm
	#    前移居中（沿轴 0.022..0.078），细前管 32→**24mm**（细杆段缩短
	#    10mm，厚筒占比 54%→70%）；包络环随筒加粗同步 +2（collar/ring_
	#    blue 12/14.2、调节环双环 10.5/12.5、杆导环 7/9 后移 0.083）；沿
	#    轴逐环与上拉杆净距 ≥4mm 不互穿）
	var shock_dir := Vector3(0, -0.3448, 0.9387)   # 20.1° 短陡斜置单位轴
	var shock_fe := Vector3(0, -0.034, 0.248)
	var shock_re := Vector3(0, -0.070, 0.346)
	GUN_LIB.torus_ring(st, joint_m, 0.005, 0.0085, shock_fe,
			Vector3(110.1, 0, 0)).name = "shock_eye_top"
	for strap_x in [-0.0095, 0.0095]:
		_ebox(st, joint_m, Vector3(0.004, 0.038, 0.005),
				Vector3(strap_x, -0.016, 0.248), Vector3.ZERO) \
				.name = "shock_strap"
	_ecyl(st, joint_m, 0.0045, 0.024, shock_fe + shock_dir * 0.011,
			Vector3(110.1, 0, 0)).name = "shock_tube_front"
	# 细弹簧段上移半环（R12 验收②新增；R13 验收②「官方簧段更密集修长」
	# ——6 圈圈距 2.8→**8 圈圈距 2.2mm** 加密修长档；R14 验收②「官方簧
	# 丝更细修长」——外径 0.008→**0.007**：torus 径厚 0.001=丝径 1mm，
	# 与注释簧丝 1mm 档对齐（旧 0.008 实为 2mm 丝径判废）；「尾圈+簧丝
	# 1mm=0.0214<0.022」净距档随之真正成立）：r6/7 绕细前管（r4.5，簧体
	# 下弧沉管内=穿套读数）、沿轴 0.005..0.0204（尾圈+簧丝 1mm=0.0214 <
	# 储油筒前缘 0.022 不吃筒体；首圈轴向 5mm-簧丝 1-耳环丝 1.75=2.25mm
	# 净距不碰前耳环），整组 ⊥ 面**上移半环 +5mm**=簧体骑管上缘全外露
	# （本体态即活簧可辨）；弹簧钢 chrome_m 档。R16 验收①「moiré 未根
	# 除：交错 ±0.2mm 只改变图案——根治：8 环实体换单条螺旋管网格」：
	# 弹簧改**单螺旋管**（连续螺旋线扫掠 1mm 簧丝——无「8 独立环+等距
	# 缝」双重周期结构，1440p 簧段放大无棋盘采样底；顶点 ~2.1k 比旧 8×
	# torus 36×18 ≈5.6k 降 62%，检视段时敏门负载不升）；包络与旧档同：
	# 轴线=阻尼轴、簧心半径 6.5mm（径向 6~7mm 不变）/丝径 1mm（R14②
	# 档）、**8 整圈**螺距 2.05mm 螺旋线心轴向 0.0043..0.0207（材料缘
	# ⊥切面自然 ±簧丝 → 3.5/21.5mm：尾缘 0.5mm 净距仍不吃储油筒前缘
	# 0.022、首缘仍不碰前耳环），上移半环 +5mm 不变。R17 验收①「单螺
	# 旋管已消棋盘，但 1mm 丝径+2.1mm 螺距常视欠采样读不出清晰圈线——
	# 丝径微增 0.6mm 档」：丝径 1→**1.6mm**（wire_r 0.0005→0.0008，1440p
	# 常视簧线 1~2px→3~4px 可辨；螺距 2.1→2.05 保尾缘净距；径向环带
	# 5.7~7.3mm，圈隙 0.45mm 密绕档=R13「更密集修长」加强）。R19 验收②
	# 「1440p 常视仍读密点块——固有欠采样，补近景证图或接受现档」：**接
	# 受现档**（无渲染环境出不了近景证图；丝径/螺距/材质已连轮调至采样
	# 友好档，常视读数不再动）
	var coil := _ehelix(st, chrome_m, shock_dir,
			shock_fe + Vector3(0, 0.005, 0), 8.0, 0.00205, 0.0065, 0.0008,
			0.0043, 20, 12)
	coil.name = "shock_coil"
	_ecyl(st, joint_m, 0.0125, 0.056, shock_fe + shock_dir * 0.050,
			Vector3(110.1, 0, 0)).name = "shock_body"
	# 储油筒身刻线（R12 验收①「储油筒程序化做旧刻线」几何案）：筒体中段
	# 0.6mm 暗细环（dark_m2 r12.5/13.1 贴筒面凸 0.3mm）——粗筒上的磨损
	# 刻线档
	GUN_LIB.torus_ring(st, dark_m2, 0.0125, 0.0131, shock_fe + shock_dir * 0.052,
			Vector3(110.1, 0, 0)).name = "body_wear_ring"
	GUN_LIB.torus_ring(st, joint_m, 0.012, 0.0142, shock_fe + shock_dir * 0.034,
			Vector3(110.1, 0, 0)).name = "shock_collar"
	GUN_LIB.torus_ring(st, ring_blue_m, 0.012, 0.0142, shock_fe + shock_dir * 0.046,
			Vector3(110.1, 0, 0)).name = "shock_ring_blue"
	GUN_LIB.torus_ring(st, joint_m, 0.0105, 0.0125, shock_fe + shock_dir * 0.058,
			Vector3(110.1, 0, 0)).name = "adjust_ring"
	# 调节环网纹刻度环带（R11 验收②「官方调节环带网纹刻度，本厂只有蓝圈
	# 双环平滑筒身」）：18 齿放射刻度贴前调节环外缘——齿体 radial 2.5mm/
	# 切向 1.5mm/轴向 4mm，齿心 r 12.25mm（外露 1mm 越环缘 12.5mm），
	# 挂 rotX 110.1° 局部架（=阻尼轴⊥面）随环读「滚花调节圈刻度」机械感
	var knurl := Node3D.new()
	knurl.name = "adjust_knurl"
	knurl.position = shock_fe + shock_dir * 0.058
	knurl.rotation_degrees = Vector3(110.1, 0, 0)
	st.add_child(knurl)
	for ki in 18:
		var ka := deg_to_rad(20.0 * float(ki))
		_ebox(knurl, joint_m, Vector3(0.0025, 0.0015, 0.004),
				Vector3(cos(ka) * 0.01225, sin(ka) * 0.01225, 0),
				Vector3(0, 0, 20.0 * float(ki)))
	GUN_LIB.torus_ring(st, joint_m, 0.0105, 0.0125, shock_fe + shock_dir * 0.068,
			Vector3(110.1, 0, 0))
	GUN_LIB.torus_ring(st, joint_m, 0.007, 0.009, shock_fe + shock_dir * 0.078,
			Vector3(110.1, 0, 0)).name = "shock_rod_collar"
	_ecyl(st, joint_m, 0.0045, 0.0294, shock_fe + shock_dir * 0.0897,
			Vector3(110.1, 0, 0)).name = "shock_rod"
	GUN_LIB.torus_ring(st, joint_m, 0.0055, 0.0095, shock_re,
			Vector3(110.1, 0, 0)).name = "shock_eye_bot"
	# 上拉杆细杆（官方语言：细拉杆横贯全窗——R8 重锚改自衔接套后腔 z 0.142
	# 出壁（机匣下后锚点语言不变、藏壁内不露头），全窗可见至托尾叉耳顶
	# (0,-0.026,0.344)。R9② 杆径加粗 r3.5→r5.5；R10② 锚点下探；R11①
	# 窗顶压平后锚点再下探 (0,0,0.142)→**(0,-0.004,0.142)** 防顶穿平窗
	# 底（底线恒 0.002，杆顶 0.0015 藏住）；R18② 窗线抬至 +0.022 后杆
	# 前段自梁底露窗=官方桁架开放语言（藏窗底旧语义废）；6.2° 与阻尼杆
	# 20.1° 向托尾汇聚读三角桁架；z 0.248 站与阻尼前耳环净距 4.4mm、
	# z 0.30 与加粗储油筒净距 8.5mm、沿途均不互穿）
	_ecyl(st, joint_m, 0.0055, 0.2032, Vector3(0, -0.015, 0.243),
			Vector3(96.2, 0, 0)).name = "strut_upper"
	# 下弦连杆明装（R8 验收③「官方上/下双连杆+避震筒三线全外露」新增第
	# 三线；R9② 加粗 r3→r5.0 改 x ±13mm 双杆对称对。R10② 储油筒加粗
	# r12.5 后双杆外移 **x ±14mm**：3D 轴距 sqrt(14²+Δy²) 最小 18.1mm >
	# 5+12.5=17.5，侧视读单根粗连杆；自衔接套后腔底 z 0.141 出壁（y
	# -0.0458 藏壁内）、尾端 (±0.014,-0.0708,0.334) 入托尾叉耳前下角半嵌
	# =三线（上拉杆/阻尼筒/下弦连杆）全外露读官方桁架语言）
	for rod_x in [-0.014, 0.014]:
		_ecyl(st, joint_m, 0.005, 0.1946, Vector3(rod_x, -0.0583, 0.2375),
				Vector3(97.4, 0, 0)).name = "strut_lower"
	# 托尾叉耳簇（阻尼杆+上拉杆汇聚的金属托架——zoom_ref03_lower 大块
	# 机加叉耳实测档放大到 26×46×36）+ 托底支脚（托臂下脚；筒尾立柱
	# R19③ 剪除归简，见下方剪除注）
	GUN_LIB.chamfer_box(st, joint_m, Vector3(0.026, 0.046, 0.036),
			Vector3(0, -0.048, 0.346), Vector3.ZERO, 0.002, 6).name \
			= "pad_bracket"
	GUN_LIB.chamfer_box(st, joint_m, Vector3(0.030, 0.020, 0.012),
			Vector3(0, -0.066, 0.357), Vector3.ZERO, 0.0015, 4).name \
			= "bracket_foot"
	# 筒尾立柱 strut_post 剪除（R19 验收③「镂空区杆件比官方单阻尼筒读
	# 数略繁（上拉杆+双下弦杆+立柱）——可减一线归简」：立柱为 R8 叉耳
	# 簇附带件非官方三线（上连杆/避震筒/下连杆）语言，剪除后镂空区恢复
	# 官方三线读数；下弦双杆 R9 定案侧视读单根粗连杆=已是一线不计）
	# 梁底球头螺栓节点×4（z 218/300 两站 × x ±8mm——球半嵌梁底；R11 y 随
	# 窗顶压平/凸块新底线重排：两站底线 0.002/-0.0096；R14③ 尾段收薄后
	# z 0.300 站随 beam_tail 新底线 -0.0085 半嵌；R18② 窗线 +0.022/尾段
	# 底线 +0.018→+0.002：两站随新底线 0.022/0.0136 半嵌）
	for bz in [[0.218, 0.022], [0.300, 0.0136]]:
		for bx in [-0.008, 0.008]:
			var bolt := MeshInstance3D.new()
			var bm := SphereMesh.new()
			bm.radius = 0.0032
			bm.height = 0.0064
			bm.material = joint_m
			bolt.mesh = bm
			bolt.position = Vector3(bx, bz[1], bz[0])
			bolt.name = "truss_bolt"
			st.add_child(bolt)
	# ③R3..③R6+③R7 竖置角状肩垫（后倾 12° 基角）+ 竖向细密防滑槽×13 +
	#    R7 微弯弧+尾端前勾（验收③「官方垫板微弯弧+下端前勾，本厂是直板
	#    +单级斜尾块」）：a. 垫板拆三段沿弧线链装——顶角 P0(0.0249,0.3822)
	#    不动（高出梁尾 9mm 包络档保留）、倾角 12→15→19° 逐段加垄、段高
	#    36/34/28mm（总高 98mm 不变，段端倒角收 0.001 防接缝读横棱）=
	#    侧视微弯弧、下端自然前收；b. 垫尾单级斜尾块改**前勾小件**（32°
	#    续弧一块板：自垫底端 P3(-0.0696,0.3568) 前下勾 24mm——勾尖
	#    (−0.090,0.344) 包络≈旧 -0.0935 档、z 较垫底前移 ~13mm 读「前
	#    勾」，勾身薄板从托尾叉耳/支脚下缘前方绕过不吞骨架细节）；c. 13
	#    条防滑槽（宽 2/距 4mm R6 细密档保留）随弧三段贴装——每段槽体随
	#    该段倾角（槽心沿段法线=面+1.5mm 嵌 0.5mm/露 3.5mm），槽长随段内
	#    跨收料、段缝对齐无横棱）。R18③「官方薄垫斜置带织纹，本厂厚板
	#    垫——垫厚收 1/3 档并保竖槽纹」：垫板厚 10→**7mm**（三段同收，
	#    垫高/弧线/倾角/宽 56mm 不变），13 条竖槽贴面随薄同步内移 1.5mm
	#    （槽心沿段法线向垫心回缩，嵌 0.5/露 3.5 关系不变）
	var pad_seg := [[12.0, 0.036, Vector3(0, 0.00729, 0.37846)],
			[15.0, 0.034, Vector3(0, -0.02673, 0.37031)],
			[19.0, 0.028, Vector3(0, -0.05639, 0.36136)]]
	var pad_first := true
	for ps in pad_seg:
		var pb := GUN_LIB.chamfer_box(st, pad_m,
				Vector3(0.056, ps[1], 0.007), ps[2],
				Vector3(ps[0], 0, 0), 0.001, 6)
		if pad_first:
			pb.name = "buttpad"   # 测试契约名挂顶段
			pad_first = false
	for gx_i in [-0.024, -0.020, -0.016, -0.012, -0.008, -0.004, 0.0,
			0.004, 0.008, 0.012, 0.016, 0.020, 0.024]:
		_ebox(st, grid_m, Vector3(0.002, 0.033, 0.004),
				Vector3(gx_i, 0.00511, 0.38315), Vector3(12, 0, 0))
		_ebox(st, grid_m, Vector3(0.002, 0.034, 0.004),
				Vector3(gx_i, -0.02802, 0.37514), Vector3(15, 0, 0))
		_ebox(st, grid_m, Vector3(0.002, 0.025, 0.004),
				Vector3(gx_i, -0.05693, 0.36651), Vector3(19, 0, 0))
	# 尾端前勾小件（32° 续弧薄板 26×24mm——勾尖 y -0.090 贴旧包络档，
	# 与叉耳簇交叠关系同旧斜尾档：勾身上段嵌托底支脚、薄板下潜避让后
	# 耳环不互穿）
	GUN_LIB.chamfer_box(st, pad_m, Vector3(0.026, 0.024, 0.0085),
			Vector3(0, -0.0798, 0.35044), Vector3(32, 0, 0), 0.0015, 4) \
			.name = "buttpad_hook"
	# ⑤ 拉花三件（Label3D 真实字形两侧各自正向，照引擎组 RS7/GT2 先例）：
	#    MK-4 DELTA 字样（前段梁侧；R7④补连字符=官方 crop_ref02/03 侧标
	#    同款；R9①大字档 px 0.0002 字高 ~12.8mm「大字横贯宽侧板」官方
	#    语言）+ Limited 手写体斜贴花（roll ±8°）+ 竞速条码带×6（居铬棱
	#    条下方）+ 梁尾 chevron 金色贴片两行。R3：梁加宽后字样/条码/贴
	#    片 x 逐件按新梁侧面重排（xh(z)=0.020-0.003*(z-0.139)/0.241 渐
	#    缩线 + 0.8~1.3mm 浮贴偏置）；衔接碳纤带整条拆除（首拍判「黑块」
	#    ——见下方拆除注）。R18② 随窗线 +0.022 重排：a. 大字居新侧带
	#    **y 0.0330**（窗线上 10.4mm 档：字面 0.0266..0.0394——下让流光
	#    条上缘 0.0262、字底 0.4mm 间隙）；b. 条码带×6 改**前段短桩**
	#    z 0.145..0.1625、y=顶线−8mm 逐条随 8.5° 线下潜（新窄侧带中段
	#    12.8mm 大字+7mm 条码叠不下，桩段侧带 29mm 独立容纳、居铬棱条
	#    下方档保留）；c. Limited（y 0.023 z 0.285）/梁尾 chevron 落在
	#    尾段薄带内核验不越带不动
	# 字面做旧（R12 验收①「Label3D 字色加做旧渐变」）：每侧双层——底层
	#    深做旧色 (0.05,0.07,0.11) 内嵌 0.7mm/下错 0.5mm/后错 0.6mm（字缘
	#    露暗晕=磨损边），面层原字色 α0.88（漆面褪色感）——双层错位读
	#    「字面磨损渐变」；测试契约名挂面层不变
	_elabel(st, "MK-4 DELTA", Vector3(-0.0198, 0.0325, 0.2056),
			Vector3(0, -90, 0), 0.0002, Color(0.05, 0.07, 0.11)).name \
			= "livery_mk4_delta_l_under"
	_elabel(st, "MK-4 DELTA", Vector3(-0.0205, 0.0330, 0.205),
			Vector3(0, -90, 0), 0.0002, Color(0.10, 0.14, 0.22, 0.88)).name \
			= "livery_mk4_delta_l"
	_elabel(st, "MK-4 DELTA", Vector3(0.0198, 0.0325, 0.2056),
			Vector3(0, 90, 0), 0.0002, Color(0.05, 0.07, 0.11)).name \
			= "livery_mk4_delta_r_under"
	_elabel(st, "MK-4 DELTA", Vector3(0.0205, 0.0330, 0.205),
			Vector3(0, 90, 0), 0.0002, Color(0.10, 0.14, 0.22, 0.88)).name \
			= "livery_mk4_delta_r"
	_elabel(st, "Limited", Vector3(-0.0195, 0.023, 0.285),
			Vector3(0, -90, 8), 0.00015, Color(0.92, 0.94, 0.98)).name \
			= "livery_limited_l"
	_elabel(st, "Limited", Vector3(0.0195, 0.023, 0.285),
			Vector3(0, 90, -8), 0.00015, Color(0.92, 0.94, 0.98)).name \
			= "livery_limited_r"
	for sd_x in [-1.0, 1.0]:
		for bi in 6:
			var bz := 0.145 + 0.0035 * float(bi)
			_ebox(st, dark_m2, Vector3(0.0012, 0.007, 0.0026),
					Vector3(sd_x * (0.020 - 0.003 * (bz - 0.139) / 0.241
							+ 0.0008),
							0.052 - 0.14943 * (bz - 0.139) - 0.008,
							bz), Vector3.ZERO)
		for cv_z in [0.342, 0.354]:
			var cy := 0.0145 if cv_z < 0.35 else 0.013
			var cv_x: float = 0.020 - 0.003 * ((float(cv_z) - 0.139) / 0.241) \
					+ 0.0008
			_ebox(st, gold_m, Vector3(0.0013, 0.012, 0.003),
					Vector3(sd_x * cv_x, cy, cv_z), Vector3(38, 0, 0))
			_ebox(st, gold_m, Vector3(0.0013, 0.012, 0.003),
					Vector3(sd_x * cv_x, cy - 0.0065, cv_z), Vector3(-38, 0, 0))
		# ④R3 衔接碳纤带整条拆除（R3 首拍实证：随坡薄带仍覆满衔接套侧壁
		# 读「黑色碳块台阶」——R1「碳纤织纹带」两轮判废（R1 不可辨/R3 台
		# 块），衔接面交还 paint_m 连续过渡+银色铰接块细节，碳纤语言只留
		# 肩垫（但tpad+垫底双级）承担）
	# 贴花随组进 vm 层（照 collector_plate 先例——贴掩体失光段不丢牌）+
	# vm_fill 层位自补（挂载点晚于 _mount_slot 公共层位回环）
	for lb_s in st.find_children("*", "Label3D", true, false):
		(lb_s as Label3D).layers |= 1 << 1
	for mi_s in st.find_children("*", "MeshInstance3D", true, false):
		(mi_s as MeshInstance3D).layers |= 1 << 1
	return st


## 写实枪模（mk4.glb 单网格）托段顶点级摘除（疾光魅影专属托改模——原托
## 与机匣同网格、无节点可隐，merge 后按 SKIN_STOCK.cut_z 判线重建 unibody
## 表面：任一顶点 z≥cut_z 的三角形判为托体组件（缓冲管/托体/托底板，GLB
## 实测托尾 0.379；机匣内壳壁延伸到 0.175 与缓冲管互嵌，长跨片一并摘走
## ——余段全落衔接套/前梁体内不可见）整片丢弃。
## 二段判据（R1 验收「托壳残片悬浮」返工）：过线摘除后 z<cut 侧仍留整簇
## 不与机匣主壳连通的托壳余段（顶点级实测：托壳鼻环 138 片 z 0.119..0.125
## 顶 y 0.0558、缓冲管鼻 74 片、中心线内部细长片 4 簇）——1mm 焊接网格
## 并查集分簇，簇全顶点 z>keep_z（SKIN_STOCK）= 不伸入机匣主壳 → 整簇
## 补摘；机匣主壳簇向枪口连通、min_z 远小于 keep_z 天然豁免。
## 顶点压缩重建（只滤 INDEX 时 AABB 按全量顶点缓冲算，托尾不收口）。
## 程序化枪身路径不走此函数（stock_default 已在合并前整组摘除）；
## HD_NO_MERGE 诊断档 unibody 不存在、原托保留（A/B 开关仅分装诊断用，
## 不做皮肤合流）
static func _cull_stock_region(root: Node3D, gid: String) -> void:
	var uni := root.find_child("unibody", true, false) as MeshInstance3D
	if uni == null or not (uni.mesh is ArrayMesh):
		return
	var src := uni.mesh as ArrayMesh
	var cut := float(SKIN_STOCK[gid].get("cut_z", 0.145))
	var am := ArrayMesh.new()
	var culled := 0
	for si in src.get_surface_count():
		var arr := src.surface_get_arrays(si)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx_v: Variant = arr[Mesh.ARRAY_INDEX]
		var idx := (idx_v as PackedInt32Array) if idx_v != null \
				else PackedInt32Array()
		var kept := PackedInt32Array()
		var drop := 0
		# 判据=任一顶点 z≥cut 整片摘除（GLB 机匣内壳壁延伸到 z 0.175 与缓
		# 冲管互嵌——「三顶点全过线」判据会把 0.04↔0.33 级长跨三角形留在
		# 镂空窗里读成毛刺；任一过线判据把内壳余段一并摘走，余段全落在
		# 铰接块/前梁体内不可见）
		if not idx.is_empty():
			for t in range(0, idx.size(), 3):
				var a := idx[t]
				var b := idx[t + 1]
				var c := idx[t + 2]
				if vs[a].z >= cut or vs[b].z >= cut or vs[c].z >= cut:
					drop += 1
				else:
					kept.append(a)
					kept.append(b)
					kept.append(c)
		else:
			for t in range(0, vs.size() - 2, 3):
				if vs[t].z >= cut or vs[t + 1].z >= cut \
						or vs[t + 2].z >= cut:
					drop += 1
				else:
					kept.append(t)
					kept.append(t + 1)
					kept.append(t + 2)
		if drop == 0:
			continue   # 本表面无托段三角形——原样搬运（含材质）
		culled += drop
		if kept.is_empty():
			continue   # 整表面皆托段——整面跳过（材质随表面消亡）
		# —— 二段判据：孤立簇补摘（判线 keep_z 见 SKIN_STOCK 键注）——
		var keep_z := float(SKIN_STOCK[gid].get("keep_z", -1.0))
		if keep_z >= 0.0:
			var uf := {}
			for e in kept:
				var k0 := _vkey(vs[e])
				if not uf.has(k0):
					uf[k0] = k0
			for t in range(0, kept.size(), 3):
				var ra: Vector3i = _ufind(uf, _vkey(vs[kept[t]]))
				var rb: Vector3i = _ufind(uf, _vkey(vs[kept[t + 1]]))
				var rc: Vector3i = _ufind(uf, _vkey(vs[kept[t + 2]]))
				uf[rb] = ra
				uf[rc] = ra
			var cmin := {}
			for e in kept:
				var r0: Vector3i = _ufind(uf, _vkey(vs[e]))
				cmin[r0] = minf(float(cmin.get(r0, 1e9)), vs[e].z)
			var kept2 := PackedInt32Array()
			var drop2 := 0
			for t in range(0, kept.size(), 3):
				var r1: Vector3i = _ufind(uf, _vkey(vs[kept[t]]))
				if float(cmin[r1]) > keep_z:
					drop2 += 1
				else:
					kept2.append(kept[t])
					kept2.append(kept[t + 1])
					kept2.append(kept[t + 2])
			if drop2 > 0:
				culled += drop2
				kept = kept2
			if kept.is_empty():
				continue   # 补摘后整面空——整面跳过（材质随表面消亡）
		# 顶点压缩重建（两拍实测教训：①只过滤 INDEX 时 add_surface_from_arrays
		# 仍按全量顶点缓冲算 AABB——托尾 0.379 的未引用顶点不参与绘制却撑着
		# 包围盒，验收断言/资源释放全部失真；②逐顶点通道必须按「唯一顶点数」
		# 压缩（kept 是索引条目数=3×三角形，按它压缩会让 array.size()≠顶点数
		# 直接 ERR_INVALID_PARAMETER）。升序 remap 旧顶点号→压缩号，逐顶点
		# 通道（NORMAL/TANGENT/TEX_UV/COLOR/UV2）同序压缩保格式
		var used := PackedByteArray()
		used.resize(vs.size())
		for e in kept:
			used[e] = 1
		var remap := PackedInt32Array()
		remap.resize(vs.size())
		remap.fill(-1)
		var nvs := PackedVector3Array()
		for k in vs.size():
			if used[k] == 1:
				remap[k] = nvs.size()
				nvs.append(vs[k])
		var nidx := PackedInt32Array()
		nidx.resize(kept.size())
		for e in kept.size():
			nidx[e] = remap[kept[e]]
		arr[Mesh.ARRAY_VERTEX] = nvs
		arr[Mesh.ARRAY_INDEX] = nidx
		for ch in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR,
				Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
			var cv: Variant = arr[ch]
			if cv == null:
				continue
			if cv is PackedVector3Array and (cv as PackedVector3Array).size() \
					== vs.size():
				var a3: PackedVector3Array = cv
				var n3 := PackedVector3Array()
				for k in a3.size():
					if remap[k] != -1:
						n3.append(a3[k])
				arr[ch] = n3
			elif cv is PackedFloat32Array \
					and (cv as PackedFloat32Array).size() == vs.size() * 4:
				var a1: PackedFloat32Array = cv   # TANGENT：每顶点 4 float
				var n1 := PackedFloat32Array()
				for k in vs.size():
					if remap[k] != -1:
						for q in 4:
							n1.append(a1[k * 4 + q])
				arr[ch] = n1
			elif cv is PackedColorArray and (cv as PackedColorArray).size() \
					== vs.size():
				var ac: PackedColorArray = cv
				var nc := PackedColorArray()
				for k in ac.size():
					if remap[k] != -1:
						nc.append(ac[k])
				arr[ch] = nc
			elif cv is PackedVector2Array and (cv as PackedVector2Array).size() \
					== vs.size():
				var a2: PackedVector2Array = cv
				var n2 := PackedVector2Array()
				for k in a2.size():
					if remap[k] != -1:
						n2.append(a2[k])
				arr[ch] = n2
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		if am.get_surface_count() > 0:
			am.surface_set_material(am.get_surface_count() - 1,
					src.surface_get_material(si))
	if culled > 0:
		uni.mesh = am


## 托段摘除·孤立簇判读的顶点焊接键（1mm 网格量化——GLB 顶点浮点抖动
## 容差；mk4 实测 1mm 档能把托壳鼻环/缓冲管鼻/机匣主壳干净分簇）
static func _vkey(v: Vector3) -> Vector3i:
	return Vector3i(int(round(v.x * 1000.0)), int(round(v.y * 1000.0)),
			int(round(v.z * 1000.0)))


## 并查集寻根（路径减半，原地压缩）
static func _ufind(uf: Dictionary, k: Vector3i) -> Vector3i:
	while uf[k] != k:
		uf[k] = uf[uf[k]]
		k = uf[k]
	return k


## 引擎段时长（ENGINE_PARTS 表 dur；mk4=9.5s 加长演出档，缺省 2.6s 仅兜底）
## ——2026-11-27 追加尾翼段后本函数语义收紧为「引擎启动段」秒数：pose/_tick_fx
## 包络全部按引擎段时基计算（引擎段行为零改动），检视触发点的总时长另取
## _inspect_total()；回归门 8~13s 断言消费本函数，数值不变照旧过门
func _inspect_dur() -> float:
	return float(ENGINE_PARTS.get(cur_id, {}).get("dur", 2.6))


## 尾翼段秒数（仅普通有弹检视追加 WING_DUR——空仓特殊分支整段定格顶面走
## 爆缸/喷火演出，引擎熄火后无手拉段，追加 0）
func _wing_extra() -> float:
	return 0.0 if _inspect_empty else WING_DUR


## 本次检视总时长=引擎段+尾翼段（_inspect_t 触发点初值唯一来源；_inspect_empty
## 须先赋值再调——分支判定决定是否追加尾翼段）
func _inspect_total() -> float:
	return _inspect_dur() + _wing_extra()


## 检视演出位姿（枪架局部叠加量 [off, rot]）：ph=演出进度 0..1。
## 普通检视三段式——上举顶面展示（引擎舱对镜+钥匙卡入画）→ 翻转侧面展示
## （拉花/流光条/尾翼轮廓，流光扫过段由 _tick_fx 驱动）→ 回落收枪；空仓特殊
## 检视整段定格顶面（爆缸/尾排喷火全程在镜）。保持段内加微小呼吸摆（判图
## 「活」，幅度 1° 级不干扰活塞帧采样）
func _inspect_pose(ph: float) -> Array:
	var raise_k := 1.0
	if ph < INSP_RAISE_PH:
		var rk := ph / INSP_RAISE_PH
		raise_k = rk * rk * (3.0 - 2.0 * rk)
	if ph > INSP_RET_PH:
		var fk := (ph - INSP_RET_PH) / (1.0 - INSP_RET_PH)
		raise_k *= 1.0 - fk * fk * (3.0 - 2.0 * fk)
	var flip_k := 0.0
	if not _inspect_empty and ph > INSP_FLIP_PH and ph < INSP_FLIP_END_PH:
		var ck := (ph - INSP_FLIP_PH) / (INSP_FLIP_END_PH - INSP_FLIP_PH)
		flip_k = ck * ck * (3.0 - 2.0 * ck)
	elif not _inspect_empty and ph >= INSP_FLIP_END_PH:
		flip_k = 1.0
	var t_wob := 1.0 - _inspect_t   # 演出已进行秒数（呼吸摆相位源）
	var wob := Vector3(0.8 * sin(t_wob * 1.7), 1.6 * sin(t_wob * 0.9),
			0.5 * sin(t_wob * 1.3))
	var off := INSPECT_OFF.lerp(INSPECT_SIDE_OFF, flip_k) * raise_k
	var rot := INSPECT_ROT.lerp(INSPECT_SIDE_ROT, flip_k) * raise_k + wob * raise_k
	return [off, rot]


## 引擎组小件工厂（枪身局部比例，box/cyl 各一——照 _kpart 先例的 static
## 直挂，不进 GUN_LIB：仅引擎组消费）
static func _ebox(root: Node3D, mat: StandardMaterial3D, size: Vector3,
		pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	mi.rotation_degrees = rot
	root.add_child(mi)
	return mi


static func _ecyl(root: Node3D, mat: StandardMaterial3D, radius: float,
		height: float, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 12
	cm.material = mat
	mi.mesh = cm
	mi.position = pos
	mi.rotation_degrees = rot
	root.add_child(mi)
	return mi


## 楔形棱柱（2026-11-28 刀1 托型精修基底件——专属托渐缩斜梁专用，仅
## stock_mkgin 消费）：prof=[(z,y)×4 侧缘梯形轮廓 顶前/顶后/底后/底前]，
## 前端半宽 xh_a→后端半宽 xh_b 线性渐缩（宽向也收=刀锋薄片）。8 顶点
## 六面硬棱棱柱——法线逐面按「cross(v1-v0,v2-v0)=-外法线」约定（照
## GUN_LIB._push_tri 顺时针正面档）显式平面化，不走过 _grid_loft 平滑
## 法线（顶/底棱线要保持锐利折线观感）。绕序逐面验算过：顶(0,1,2)/
## (0,2,3)、底(4,7,6)/(4,6,5)、前(0,5,1)/(0,4,5)、后(3,2,6)/(3,7,6)、
## 左(0,3,7)/(0,7,4)、右(1,6,2)/(1,5,6)
static func _ewedge(root: Node3D, mat: StandardMaterial3D, prof: Array,
		xh_a: float, xh_b: float) -> MeshInstance3D:
	var z0: float = prof[0][0]
	var z1: float = prof[1][0]
	var vs: Array[Vector3] = [
		Vector3(-xh_a, prof[0][1], z0), Vector3(xh_a, prof[0][1], z0),
		Vector3(xh_b, prof[1][1], z1), Vector3(-xh_b, prof[1][1], z1),
		Vector3(-xh_a, prof[3][1], z0), Vector3(xh_a, prof[3][1], z0),
		Vector3(xh_b, prof[2][1], z1), Vector3(-xh_b, prof[2][1], z1),
	]
	var faces := [[0, 1, 2], [0, 2, 3], [4, 7, 6], [4, 6, 5],
			[0, 5, 1], [0, 4, 5], [3, 2, 6], [3, 7, 6],
			[0, 3, 7], [0, 7, 4], [1, 6, 2], [1, 5, 6]]
	var stu := SurfaceTool.new()
	stu.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in faces:
		var n: Vector3 = -(vs[f[1]] - vs[f[0]]).cross(vs[f[2]] - vs[f[0]]) \
				.normalized()
		for k in 3:
			stu.set_normal(n)
			stu.add_vertex(vs[f[k]])
	var mesh := stu.commit()
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	root.add_child(mi)
	return mi


## 螺旋簧管网格（R16 验收①「8 环实体换单条螺旋管」根治棋盘 moiré）：
## 沿单位轴 axis_dir 自 origin 轴向 start_along 起绕 turns 整圈、螺距
## pitch、簧心半径 ring_r、簧丝半径 wire_r；steps_per_turn=每圈扫掠步
## 数、ring_seg=管截面分段。平行传输框（径向参考向量随 θ 旋转，免扭
## 转/免翻转），管面三角形外向绕向，两端平盖封口。
static func _ehelix(parent: Node3D, mat: StandardMaterial3D,
		axis_dir: Vector3, origin: Vector3, turns: float, pitch: float,
		ring_r: float, wire_r: float, start_along: float,
		steps_per_turn: int, ring_seg: int) -> MeshInstance3D:
	var u := Vector3(1, 0, 0)
	if absf(axis_dir.dot(u)) > 0.9:
		u = Vector3(0, 0, 1)
	var v := axis_dir.cross(u).normalized()
	u = v.cross(axis_dir).normalized()
	var steps := int(turns * float(steps_per_turn))
	var dth := TAU / float(steps_per_turn)
	var stu := SurfaceTool.new()
	stu.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in steps + 1:
		var th := dth * float(i)
		var radial := u * cos(th) + v * sin(th)
		var c := origin + axis_dir * (start_along + pitch * th / TAU) \
				+ radial * ring_r
		var tang := (axis_dir * (pitch / TAU)
				+ (-u * sin(th) + v * cos(th)) * ring_r).normalized()
		var b := tang.cross(radial).normalized()
		var n := b.cross(tang).normalized()
		for j in ring_seg + 1:
			var phi := TAU * float(j) / float(ring_seg)
			var off := (n * cos(phi) + b * sin(phi)) * wire_r
			stu.set_normal(off.normalized())
			stu.add_vertex(c + off)
	for i in steps:
		for j in ring_seg:
			var a0 := i * (ring_seg + 1) + j
			var b0 := a0 + ring_seg + 1
			stu.add_index(a0)
			stu.add_index(b0 + 1)
			stu.add_index(b0)
			stu.add_index(a0)
			stu.add_index(a0 + 1)
			stu.add_index(b0 + 1)
	# 两端平盖（1mm 细丝端头封口防透视缝诊断挑刺）
	var tube_vs := (steps + 1) * (ring_seg + 1)
	for cap_i in 2:
		var i0 := 0 if cap_i == 0 else steps
		var sgn := -1.0 if cap_i == 0 else 1.0
		var th := dth * float(i0)
		var radial := u * cos(th) + v * sin(th)
		var c := origin + axis_dir * (start_along + pitch * th / TAU) \
				+ radial * ring_r
		var tang := (axis_dir * (pitch / TAU)
				+ (-u * sin(th) + v * cos(th)) * ring_r).normalized()
		var b := tang.cross(radial).normalized()
		var n := b.cross(tang).normalized()
		var cn := (-tang * sgn).normalized()
		var cidx: int = tube_vs + cap_i * (ring_seg + 1)
		stu.set_normal(cn)
		stu.add_vertex(c)
		for j in ring_seg:
			var off := (n * cos(TAU * float(j) / float(ring_seg))
					+ b * sin(TAU * float(j) / float(ring_seg))) * wire_r
			stu.set_normal(cn)
			stu.add_vertex(c + off)
		for j in ring_seg:
			var j2 := (j + 1) % ring_seg
			if sgn > 0.0:
				stu.add_index(cidx)
				stu.add_index(cidx + 1 + j)
				stu.add_index(cidx + 1 + j2)
			else:
				stu.add_index(cidx)
				stu.add_index(cidx + 1 + j2)
				stu.add_index(cidx + 1 + j)
	var mesh := stu.commit()
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	parent.add_child(mi)
	return mi


## 钻石晶体材质参数（刀2 2026-11-28——专属托整体晶体化与 _apply_skin_paint
## diamond 分支逐参同值：ALPHA 透明 + albedo α 钉 HDStash.DIAMOND_ALPHA +
## 低金属钳 ≤0.12 + rough 0.06 + 清漆 1.0 + rim 2.0/0.9。需求备注的
## 「alpha≈0.42/金属 0.9」是 R1 验收纠偏前旧档——主链已实证两轮（高金属
## 杀漫反射=透壳不成立），托件随主链同参不回退）
static func _crystal_mat(mat: StandardMaterial3D, paint: Dictionary) -> void:
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var ab: Color = paint["albedo"]
	ab.a = HDStash.DIAMOND_ALPHA
	mat.albedo_color = ab
	mat.emission_enabled = true
	mat.emission = paint["em"]
	mat.emission_energy_multiplier = float(paint["glow"])
	mat.metallic = minf(float(paint.get("metallic", 0.08)), 0.12)
	mat.roughness = float(paint.get("rough", 0.06))
	mat.clearcoat_enabled = true
	mat.clearcoat = 1.0
	mat.clearcoat_roughness = 0.06
	mat.rim_enabled = true
	mat.rim = 2.0
	mat.rim_tint = 0.9


## 锥体小件（喷气/喷火——CylinderMesh 双半径收锥，r0=底（-y 端）/r1=顶
## （+y 端）；rot 同 _ecyl）
static func _econe(root: Node3D, mat: StandardMaterial3D, r0: float,
		r1: float, height: float, pos: Vector3,
		rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.bottom_radius = r0
	cm.top_radius = r1
	cm.height = height
	cm.radial_segments = 12
	cm.material = mat
	mi.mesh = cm
	mi.position = pos
	mi.rotation_degrees = rot
	root.add_child(mi)
	return mi


## 拉花字样贴花（Label3D 真实字形——RS7/GT2/V8/TF/07；px=pixel_size 米/像
## 素，font_size 64 配 0.00035 → 字高 ~22mm、0.00028 → 18mm、0.00022 → 14mm）
static func _elabel(root: Node3D, txt: String, pos: Vector3, rot: Vector3,
		px := 0.00035, col := Color(0.95, 0.95, 0.97)) -> Label3D:
	var lb := Label3D.new()
	lb.text = txt
	lb.font_size = 64
	lb.pixel_size = px
	lb.modulate = col
	lb.outline_size = 0
	lb.position = pos
	lb.rotation_degrees = rot
	root.add_child(lb)
	return lb


## 参数曲面网格（2026-11-27 第 2 轮验收翼型修复的基底件）：fn(u,v)->Vector3
## 采样 (nu+1)×(nv+1) 共享顶点网格 + 有限差分法线（共享顶点+平滑法线=
## 真弧面着色，根治倒角盒拼弧的「平直棱线」观感）。u/v 都走 fn 闭式求值——
## 法线用中心差分（步长 1/网格数）不依赖网格行列，翼面/后缘光带/翼根
## 整流罩三处共用。
static func _grid_loft(fn: Callable, nu: int, nv: int,
		mat: StandardMaterial3D) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var du := 1.0 / float(nu)
	var dv := 1.0 / float(nv)
	var eps := 0.0015
	for i in nu + 1:
		var fu := minf(float(i) * du, 1.0)
		for j in nv + 1:
			var fv := float(j) * dv
			var p: Vector3 = fn.call(fu, fv)
			var pu: Vector3 = fn.call(minf(fu + eps, 1.0), fv) \
					- fn.call(maxf(fu - eps, 0.0), fv)
			var pv: Vector3 = fn.call(fu, minf(fv + eps, 1.0)) \
					- fn.call(fu, maxf(fv - eps, 0.0))
			var n := pu.cross(pv)
			if n.length() > 1e-10:
				n = n.normalized()
			st.set_normal(n)
			st.add_vertex(p)
	for i in nu:
		for j in nv:
			var a := i * (nv + 1) + j
			st.add_index(a)
			st.add_index(a + nv + 1)
			st.add_index(a + 1)
			st.add_index(a + 1)
			st.add_index(a + nv + 1)
			st.add_index(a + nv + 2)
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)   # 材质必须落 surface（缺省=白模/不可
	# 判读——首拍实证翼面/光带漏材质渲染白线）
	return mesh


## 每发视效钩（try_fire 常规路径尾调用）：弹链棘轮目标 +1 链距（_tick_fx
## 匀速走、走满一距回跳）+ 狙击枪蓄抛壳（栓机循环延迟）
func _on_shot_fx() -> void:
	if _belt_slide != null:
		_belt_target += _belt_pitch
	var g: Dictionary = _cur_gun()
	if g != null and not g.is_empty() and EJECT_PORTS.has(cur_id) \
			and (g["holder"] as Node3D).visible:
		_eject_t = EJECT_DELAY


## 抛壳（vm 世界空间）：弹壳从抛壳口弹出（右+上+后 + 随机抖动），
## 自旋 + 伪重力下坠，EJECT_LIFE 后缩隐回收（对象池轮转）
func _spawn_casing() -> void:
	var g: Dictionary = _cur_gun()
	if g == null or g.is_empty():
		return
	var holder: Node3D = g["holder"]
	if _eject_pool.is_empty():
		var brs := StandardMaterial3D.new()
		brs.albedo_color = Color(0.78, 0.62, 0.24)
		brs.metallic = 0.9
		brs.roughness = 0.3
		for k in 6:
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.006
			cm.bottom_radius = 0.006
			cm.height = 0.03
			cm.material = brs
			mi.mesh = cm
			mi.visible = false
			(holder.get_viewport() as Node).add_child(mi)
			_eject_pool.append({"mi": mi, "vel": Vector3.ZERO,
					"spin": Vector3.ZERO, "t": 0.0})
	var slot: Dictionary = _eject_pool[_eject_i]
	_eject_i = (_eject_i + 1) % _eject_pool.size()
	var port: Vector3 = Vector3(EJECT_PORTS[cur_id]) + _hold_delta(cur_id)
	(slot["mi"] as MeshInstance3D).global_position = holder.to_global(port)
	var right: Vector3 = holder.global_transform.basis.x
	var up: Vector3 = holder.global_transform.basis.y
	var back: Vector3 = holder.global_transform.basis.z
	slot["vel"] = (right * (0.9 + randf() * 0.4)
			+ up * (0.7 + randf() * 0.3) + back * 0.35)
	slot["spin"] = Vector3(randf_range(-720, 720),
			randf_range(-360, 360), randf_range(-720, 720))
	slot["t"] = EJECT_LIFE
	(slot["mi"] as MeshInstance3D).scale = Vector3.ONE
	(slot["mi"] as MeshInstance3D).visible = true


func try_fire() -> void:
	if cur_id == "":
		return
	# 近战（2026-11-01 战术匕首）：短射线高额伤、无弹药/换弹/曳光/火光，
	# 无视护甲等级全程足额（main 结算/靶场 on_hit 同口径 pen99）；ammo=-1
	# 哨兵须在弹药门之前分流
	if bool(_g.get("melee", false)):
		if reloading > 0.0 or fire_cd > 0.0:
			return
		_melee_swing()
		return
	if reloading > 0.0 or fire_cd > 0.0 or ammo <= 0:
		return
	if player == null or player.dead or player.cam == null:
		return
	# 卡壳：耐久低于 JAM_DUR 每发 JAM_P 概率打不响（不耗弹，JAM_TIME 后才能再扣）
	if _dur() < HDData.JAM_DUR and randf() < HDData.JAM_P:
		fire_cd = HDData.JAM_TIME
		if audio != null and audio.has_method("play_click"):
			audio.play_click()
		jammed.emit()
		return
	# 结转式重置：+= 而非 =——进门前晚到的帧量（fire_cd 为负）在此补回，
	# 长程实际射速收敛到表值 1/cd（帧量化丢的拍逐发找平；闲置期已被
	# update 的 clamp 归零，不会把松手攒的负值结转成爆发）。
	# 间隔取值走射速档案 _cd_after_shot：cd_profile 枪按压内第 k 发之后
	# 取 prof[min(k-1, 末位)]（AN-94 [0.0333,0.1]：首对 1800rpm、之后
	# 600rpm）；无档案 = 单 cd 原路径逐字不变（其余 18 把枪零变化）。
	# 档案枪按压首发额外出掉「门前 -=dt 负结转」（update 先减后过门的
	# 固有提前量：它让全枪册每一按的首个间隔都少 1 帧）——超点射首对
	# 间隔是机制签名，必须对表 0.0333s=2 帧不漂；无档案枪不吃此吸收，
	# 首发提前量原样保留（既有手感零变化）
	ammo -= 1
	_press_shots += 1
	if _burst_left > 0:
		_burst_left -= 1   # 三连发计数（没弹换弹会中止：下方清零）
		if _burst_left <= 0:
			# 点射打完 → 轮间锁（burst_gap，三角洲实测 ~100ms；cd 是轮内间隔
			# 1200rpm=0.05s，两者不是一回事）；SR25 套件三连发模式走覆写值
			_burst_gap = _kit_gap_ov if _kit_gap_ov > 0.0 \
					else float(_g.get("burst_gap", 0.0))
		if ammo <= 0:
			_burst_left = 0
	if _press_shots == 1 and not (_g.get("cd_profile", []) as Array).is_empty():
		fire_cd = maxf(fire_cd, 0.0)
	fire_cd += _cd_after_shot()
	var g := _cur_gun()
	if not g.is_empty():
		# 枪口火光：发光片贴枪口 + 瞬时点光（onfoot 同款 0.05s）；点光同位：
		# 枪架与点光同为 vm 相机子节点，holder.transform 把枪口点转到相机局部
		# （胸前/肩射/开镜各姿态都与发光片同位）。vm 相机每帧同步主相机，
		# 同一相机局部坐标写到主相机下的 flash_env（主世界镜像灯）就是同一
		# 世界位置——枪侧被 vm 灯照、墙面被主世界灯照，观感与旧「单灯双照」一致
		var flash: OmniLight3D = g["flash"]
		var flash_mesh: MeshInstance3D = g["flash_mesh"]
		var moff: Vector3 = g["muzzle_off"]   # 每槽枪口点（持枪平移随动）
		_flash_t = 0.05
		# 火光能量/尺寸按枪分档：改枪台消音器（sup）几乎无火光；asval 自带
		# 一体消音器分支（写法照 _finish_gun 的 mp7/m14 先例，按枪 id 短路）
		# ——亚音速弹 + 粗管消声器实际抑制枪口焰：能量减半（3.0→1.5）、
		# 火光 mesh 缩小（1.0→0.5），介于普通枪与改枪台消音（0.5/0.35）
		# 之间；既有枪数值零改动
		var sup_on := bool(g.get("sup", false))
		var flash_e := 0.5 if sup_on else 3.0   # 消音器：几乎无火光
		var flash_s := 0.35 if sup_on else 1.0
		if cur_id == "asval" and not sup_on:
			flash_e = 1.5    # 自带一体消音器：枪口焰能量减半
			flash_s = 0.5    # 火光 mesh 缩小一档
		flash.light_energy = flash_e
		flash_mesh.scale = Vector3.ONE * flash_s
		flash.visible = true
		flash.position = (g["holder"] as Node3D).transform * moff
		flash_mesh.visible = true
		flash_mesh.position = moff
		var flash_env: OmniLight3D = g["flash_env"]
		flash_env.light_energy = flash.light_energy
		flash_env.visible = true
		flash_env.position = flash.position   # 同相机局部坐标=同世界位置（sync_vm 不变量）
	# 射向：相机 -Z 前向、右/上基向量抖动 spread（每颗弹丸独立判定）；
	# 弹丸出膛点=枪口（muzzle_world），伤害与落点全部延迟到弹丸抵达才结算
	var base_dir: Vector3 = -player.cam.global_transform.basis.z
	var wear_mul := _dur_mul()
	var spread: float = float(_g.get("spread", 0.0)) * lerpf(1.0, ADS_SPREAD, _ads) * wear_mul
	var max_r: float = float(_g.get("range", 250.0))
	var dmg: float = float(_g.get("dmg", 20.0))
	# 弹种（2026-11-01 双头弹：pellets 覆盖枪默认——双弹头走霰弹枪多射线链）
	var ammo: Dictionary = Guns.ammo_by_id("lv1")
	if ammo_provider.is_valid():
		var a0: Dictionary = ammo_provider.call(cur_id)
		if not a0.is_empty():
			ammo = a0
	var pellets: int = int(ammo.get("pellets", _g.get("pellets", 1)))
	var sup := _sup_on(cur_id)
	if sup:
		dmg *= HDData.SUP_DMG_MUL
	var right: Vector3 = player.cam.global_transform.basis.x
	var up: Vector3 = player.cam.global_transform.basis.y
	# 弹丸飞行（2026-12-05 枪口初速机制）：不再瞬发结算——每颗弹丸以
	# GUNS["mv"]（枪口初速 m/s，三角洲面板口径：AS Val 300 为回声赛季实锤，
	# 其余按真实弹道口径）逐帧推进（_tick_bullets），段射线查命中，命中按
	# 原链结算；飞行中目标可以走掉=远距离打移动目标要提前量；射程耗尽消失。
	# 曳光与弹丸同速同命（spawn_bullet 句柄，命中由 _bullet_hit 收尾补火花）。
	# 伤害/弹种/甲伤全部取开火时快照（飞行途中切枪/换弹不改已出手弹丸）。
	var mv: float = float(_g.get("mv", 800.0))
	var muzzle: Vector3 = muzzle_world()
	for p in pellets:
		var jitter := Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * spread * 2.0
		var pdir := (base_dir + right * jitter.x + up * jitter.y).normalized()
		var t_ad: float = 0.0 if int(ammo.get("pen", 2)) >= 90 \
				else float(_g.get("ad", 0.0))
		var b: Dictionary = {"pos": muzzle, "dir": pdir, "dir_last": pdir, "vel": mv,
				"velocity": pdir * mv,
				"left": max_r, "dmg": dmg,
				"dmg_mul": float(ammo.get("dmg_mul", 1.0)),
				"t_ad": t_ad, "pen": int(ammo.get("pen", 2)),
				"tr_h": {"i": -1, "tok": -1}}
		if tracers != null:
			b["tr_h"] = tracers.spawn_bullet(muzzle, pdir, mv, max_r)
		_bullets.append(b)
	fired.emit()
	_on_shot_fx()
	# 引擎联动（2026-11-20 极光魅影「点火感」——定案：开火时气缸小幅颤动）：
	# 颤动能量置 1.0（_tick_fx 指数衰减）+ 活塞相位前踢；只有引擎组在位生效
	# （近战分支已提前 return，其余枪 _engine==null 零改动）
	if _engine != null:
		_engine_jolt = 1.0
		_engine_phase += 0.35
	# 后坐力：视角上顶 + 水平随机漂移；开镜幅度 6 折（onfoot 公式照抄）；
	# 整体 ×配件 recoil_mul（M14 战术护木 -45%——_mod_muls）。
	# 超点射真实弹道特征（2026-10 AN-94 引入）：带射速档案（cd_profile）的枪
	# 按压内前 BURST_SOFT_SHOTS 发后坐再乘 BURST_SOFT_MUL——延迟后坐让对射
	# 几乎无感（内机匣在聚合物外壳内后坐吸收冲量）；其余枪/超点射之后不触发
	var rc: Array = RECOIL.get(cur_id, [0.4, 0.2, 0.25])
	var base: float = (0.6 if _aiming else 1.0) * wear_mul
	# SR25 全自动套件制退补偿（recoil_mul_to，两轴同乘——1069rpm 射速转换的
	# 配套；半自动原厂不受影响）
	if cur_id == "sr25" and _m14_mod("fullauto"):
		base *= float(Guns.SR25_MODS["fullauto"]["recoil_mul_to"])
	# ASH-12 旋风导气制退补偿（2026-12-20 用户定案，同法）：recoil_mul_to 0.425 两轴
	# 同乘——1200rpm 射速转换的配套，每秒后坐冲量与原厂持平（510/1200）；
	# 乘在 rc[0] 单发项与 rc[1] 累增项之前；伤害不变、原厂不受影响
	if cur_id == "ash12" and _m14_mod("cyclone"):
		base *= float(Guns.ASH12_MODS["cyclone"]["recoil_mul_to"])
	var hmul: float = base * _mod_muls().x   # 水平漂移乘数（通用握把 recoil_mul）
	var vmul: float = base * _vy_mul()       # 垂直上顶乘数（共振前握把 vy_mul 专属）
	if not (_g.get("cd_profile", []) as Array).is_empty() \
			and _press_shots <= BURST_SOFT_SHOTS:
		hmul *= BURST_SOFT_MUL
		vmul *= BURST_SOFT_MUL
	player.recoil_pitch += deg_to_rad(rc[0] + rc[1] * player.recoil_pitch * 57.3 * 0.5) * vmul
	player.recoil_yaw += deg_to_rad(randf_range(-rc[2], rc[2])) * hmul
	player.recoil_cool = 0.0
	if audio != null:
		if sup and audio.has_method("play_shot_sup"):
			audio.play_shot_sup(cur_id)
		else:
			audio.play_shot(cur_id)


## R 键手动换弹（弹匣未满、有备弹、不在换弹中才生效；极致备弹经济下
## reserve=0 即弹尽粮绝——拒绝换弹不进动画）
func start_reload() -> void:
	if cur_id == "" or reloading > 0.0:
		return
	if bool(_g.get("melee", false)):
		return   # 匕首无换弹
	if ammo >= _mag_cap() or reserve <= 0:
		return
	# 换弹加时：M14 30 发扩容匣长匣 +0.4s（stash 解锁态经 m14_mods_provider 读）；
	# ASH-12 旋风导气 60 发弹鼓 +0.8s（表字段 reload_add，2.3 + 0.8 = 3.1s）。
	# 总时长记进 _reload_total：update 的换弹进度按它归一化（否则加时段进度钳 0）
	var extra := 0.0
	if cur_id == "m14" and _m14_mod("extmag"):
		extra = 0.4
	elif cur_id == "ash12" and _m14_mod("cyclone"):
		extra = float(Guns.ASH12_MODS["cyclone"].get("reload_add", 0.0))
	_reload_total = float(_g.get("reload", 1.5)) + extra
	reloading = _reload_total
	_press_shots = 0   # 换弹归零按压计数（cd_profile 档位回零——AN-94 超点射）
	_burst_left = 0    # 换弹中止三连发点射（MK4：装填完要重新扣扳机）
	_burst_gap = 0.0   # 换弹清轮间锁
	_inspect_t = 0.0   # 换弹打断检视（R 与 J 同帧时先到先清）
	if audio != null:
		audio.play_reload()


## SR25 套件 B 键切换开火模式：返回新模式（"auto"/"burst"），未装套件返回 ""
## （ASH-12 旋风导气没有 B 键模式——装上即全自动，照常返回 ""）
func toggle_fire_mode() -> String:
	# AN-94 三连发模式（2026-10-31 用户定案）：枪自带 B 键切换，无需配件
	if cur_id == "an94":
		_an94_burst_mode = not _an94_burst_mode
		_burst_left = 0
		_burst_gap = 0.0
		return "burst" if _an94_burst_mode else "auto"
	if not (cur_id == "sr25" and _m14_mod("fullauto")):
		return ""
	_kit_burst_mode = not _kit_burst_mode
	_burst_left = 0   # 切模式中止进行中的点射
	_burst_gap = 0.0
	return "burst" if _kit_burst_mode else "auto"


## 当前枪弹匣容量：GUNS 表 mag 基准 + 专属配件弹容覆写（2026-12-21 起弹容逻辑只
## 写在这一处：进场装填 enter / 换弹补弹 update / 换弹门与没弹自动换弹同源）。
## gid 可选：传了按该枪算——enter 进场装填时 cur_id 未设、_g 已清空，必须传；
## 不传按当前枪（既有调用点行为不变）。M14 装 extmag 扩 30（2026-10 用户定案
## 「装特有的三十发弹匣」——解锁态由 main 注入 m14_mods_provider，探针裸调时
## 未注入 = 原弹容，行为不变）；SR25 套件 45 发专用长匣（2026-10-26 用户定案）；
## ASH-12 旋风导气 60 发弹鼓（2026-12-20 用户定案，mag_to）
func _mag_cap(gid := "") -> int:
	var id_now := gid if gid != "" else cur_id
	var gd: Dictionary = _g if gid == "" else Guns.gun_by_id(gid)
	var cap := int(gd.get("mag", 12))
	if id_now == "m14" and _m14_mod("extmag"):
		cap = 30
	# SR25 全自动套件：弹匣自动换 45 发专用长匣（2026-10-26 用户定案）
	if id_now == "sr25" and _m14_mod("fullauto"):
		cap = int(Guns.SR25_MODS["fullauto"]["mag_to"])
	# ASH-12 旋风导气：弹匣自动换 60 发弹鼓（2026-12-20 用户定案）。
	# _m14_mod 只调 provider、不看 cur_id，带 gid 调用安全
	if id_now == "ash12" and _m14_mod("cyclone"):
		cap = int(Guns.ASH12_MODS["cyclone"]["mag_to"])
	return cap


## M14 配件解锁查询（main 注入 stash 查询闭包；未注入 = false 原版行为）
var m14_mods_provider: Callable = Callable()
var grip_muls_provider: Callable = Callable()
var riser_provider: Callable = Callable()   # 镜体增高架查询（2026-10-28：per-gun bool）
var grip_vy_provider: Callable = Callable()   # 垂直后坐乘数（共振前握把 vy_mul）
var rear_grip_provider: Callable = Callable()   # 后握把装配查询（2026-10-29 幻影后握把：per-gun id/"none"）
## 通用配件装配键（func(gun_id)->String，main 注入；未注入 = 空串零影响）：瞄具镜体/
## 前握把/后握把/增高架都是建枪时刻的快照（_finish_gun / _mount_slot 只在建枪时读
## provider），enter 的同枪复用条件此前只比枪 id/消音/皮肤/专属件——大厅换瞄具再
## 出击，枪上还是旧镜体而开镜 HUD 已按新镜算（2026-12-25 探针实锤：机瞄 38 面
## 23860 顶点，换红点重进仍是 38/23860，强制重建才 41/26946）。键入重建条件后
## 这些配件一变即重挂；靶场临时装配件（main._range_fit）走同一条链
var fit_key_provider: Callable = Callable()
## 第四阶段：耐久（func(gun_id)->0..100，含本局磨损）/ 消音器（func(gun_id)->bool）；
## 未注入 = 全新无消音（探针/测试裸调行为不变）
var dur_provider: Callable = Callable()
var sup_provider: Callable = Callable()
## 弹种信息（func(gun_id)->ammo dict，main 注入 stash 链；未注入=标准弹）：
## 靶场假人（2026-11-01 甲制）要弹种的 dmg_mul/pen，与士兵结算同源
var ammo_provider: Callable = Callable()
## 枪械皮肤重涂表（func(gun_id)->paint 数组，main 注入 stash 链；未注入=
## 原色）：2026-11-08 皮肤系统——_build_gun_visual 合体后按原色匹配重涂
var skin_paint_provider: Callable = Callable()
## 引擎组装配查询（func(gun_id)->bool，main 注入 stash 链：当前装配皮肤归属
## mk4_speed 系——系列本体或抽奖变体 base；未注入 = false 不挂，探针/测试
## 裸调行为不变）：2026-11-20 MK4「极光魅影」引擎组挂载链
var engine_provider: Callable = Callable()
## 钻石极品变体装配查询（func(gun_id)->bool，main 注入 stash 链：当前装配
## 变体 paint.diamond 才 true；未注入 = false 不挂，探针/测试裸调行为不变）：
## 2026-11-20 抽奖低概率稀有档——_mount_diamond 棱面件挂载链
var diamond_provider: Callable = Callable()
## 钻石典藏铭牌文案（func(gun_id)->String，main 注入 stash.diamond_plate_of：
## 「★//编号 · 成色NN」；未注入/空文案 = 不挂铭牌，裸调零改动）——R1 验收
## 「典藏标识缺失」补：ref_02/ref_04 砖皮身份件
var diamond_plate_provider: Callable = Callable()
## 专属枪托装配查询（func(gun_id)->bool，main 注入 stash 链：当前装配皮肤
## 归属 mk4_speed 系（系列本体/抽奖流光变体/钻石典藏变体，base 同判——
## engine_provider 同款 lambda）；未注入 = false 不挂不摘，探针/测试裸调
## 行为不变）：2026-11-27 MK4「疾光魅影」专属托改模链（SKIN_STOCK/
## _mount_stock_skin/_stock_skin_on）
var stock_skin_provider: Callable = Callable()
const SUP_LEN := 0.17      # 消音器长（枪架局部 m）：枪口点前移这么多
const SUP_R := 0.021


func _dur() -> float:
	if dur_provider.is_valid():
		return float(dur_provider.call(cur_id))
	return 100.0


## 磨损倍率：耐久 ≥ DUR_WORN 为 1；往下线性涨到耐久 0 时 1 + DUR_WORN_MUL
func _dur_mul() -> float:
	var d := _dur()
	if d >= HDData.DUR_WORN:
		return 1.0
	return 1.0 + HDData.DUR_WORN_MUL * (HDData.DUR_WORN - d) / HDData.DUR_WORN


func _sup_on(gid: String) -> bool:
	return sup_provider.is_valid() and bool(sup_provider.call(gid))


## 通用配件装配键：未注入（探针/测试裸调）= 空串——空==空零重建，裸调行为不变
func _fit_key(gid: String) -> String:
	if fit_key_provider.is_valid():
		return str(fit_key_provider.call(gid))
	return ""


## 引擎组装配判定（ENGINE_PARTS 有表且 provider 判 true 才挂——皮肤专属
## 视觉件，未装配极光魅影/未注入 provider 一律 false 零改动）
func _engine_on(gid: String) -> bool:
	return ENGINE_PARTS.has(gid) and engine_provider.is_valid() \
			and bool(engine_provider.call(gid))


## 钻石极品变体装配判定（provider 判 true 才挂 diamond_group——低概率稀有
## 档专属棱面件，未装配/未注入一律 false 零改动）
func _diamond_on(gid: String) -> bool:
	return diamond_provider.is_valid() and bool(diamond_provider.call(gid))


## 专属枪托装配判定（SKIN_STOCK 有表且 provider 判 true 才改模——皮肤专属
## 换模件，未装配疾光魅影/未注入 provider 一律 false 零改动：原托照常在位）
func _stock_skin_on(gid: String) -> bool:
	return SKIN_STOCK.has(gid) and stock_skin_provider.is_valid() \
			and bool(stock_skin_provider.call(gid))


## 装配变体材质指纹（2026-11-28 刀2 换装重建链）：整枪重涂与专属托材质
## 都是装配时刻的快照，而 diamond/stock_skin 两个布尔重建条件在「流光变体
## ↔流光变体」互切（同枪 id、两态都不变）时不触发——同枪换色旧图证实测
## 挂旧色（shot_skin_variant_a/b 两张同色的根因）。enter 重建条件补比对本
## 键：键=skin_paint_of 全量字段拼串；未装配/provider 未注入（探针裸调）
## 回空串——空==空零重建，裸调行为不变
func _skin_key(gid: String) -> String:
	if not skin_paint_provider.is_valid():
		return ""
	var p: Dictionary = skin_paint_provider.call(gid)
	if p.is_empty():
		return ""
	return "%s|%s|%s|%.3f|%.3f|%.3f|%.2f|%s" % [
		str(p.get("albedo", Color())), str(p.get("em", Color())),
		str(p.get("deep", Color())), float(p.get("glow", 0.0)),
		float(p.get("metallic", 0.0)), float(p.get("rough", 0.0)),
		float(p.get("alpha", 1.0)), str(bool(p.get("diamond", false)))]


## 该枪专属配件装配键（2026-12-21 ASH-12 旋风导气）：Guns.mods_of_gun 该枪专属表
## 里已购（m14_mods_provider 判 true）的 id，升序、英文逗号拼接、无尾逗号；无专属
## 表/未装/provider 未注入（探针裸调）= 空串——空==空零重建，裸调行为不变。
## enter 重建条件按本键比对：专属配件视觉件是建枪时刻的快照（枪匠读环境变量），
## 同枪 id 买/退配件后重进场必须重挂，否则局内要重启进程才见件。
## 格式与 HDStash.mods_key_of 一致（大厅缓存键同款）
func _mods_key(gid: String) -> String:
	var ids: Array = []
	for mid in Guns.mods_of_gun(gid).keys():
		if _m14_mod(str(mid)):
			ids.append(str(mid))
	ids.sort()
	return ",".join(ids)


## 消音器圆筒（沿 -Z；k = 尺寸倍率：枪架局部 1.0 / 枪身局部 1/GUN_SCALE）
func _make_sup_can(k: float) -> MeshInstance3D:
	var can := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = SUP_R * k
	cyl.bottom_radius = SUP_R * k
	cyl.height = SUP_LEN * k
	cyl.radial_segments = 14
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.07, 0.07, 0.075)
	cm.roughness = 0.55
	cm.metallic = 0.6
	cyl.material = cm
	can.mesh = cyl
	can.rotation_degrees = Vector3(90, 0, 0)
	return can


## 枪口点（枪身局部）：全部网格顶点里最靠前（-Z）的 2.5 cm 截面取 x/y 均值——
## 写实枪模各枪长短不一，按几何量出来；按枪 id 缓存（换镜不影响枪管）
var _muzzle_cache := {}

func _muzzle_point(gun: Node3D) -> Vector3:
	var key := str(gun.get_meta("gun_id", gun.name))
	if _muzzle_cache.has(key):
		return _muzzle_cache[key]
	var pts := PackedVector3Array()
	var inv := gun.global_transform.affine_inverse() if gun.is_inside_tree() else Transform3D.IDENTITY
	for mi_v in gun.find_children("*", "MeshInstance3D", true, false):
		var mi := mi_v as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf: Transform3D
		if gun.is_inside_tree():
			xf = inv * mi.global_transform
		else:
			xf = Transform3D.IDENTITY
			var n: Node = mi
			while n != null and n != gun:
				if n is Node3D:
					xf = (n as Node3D).transform * xf
				n = n.get_parent()
		for si in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for v in vs:
				pts.append(xf * v)
	var out := MUZZLE_OFF / GUN_SCALE
	if not pts.is_empty():
		var mz := INF
		for v in pts:
			mz = minf(mz, v.z)
		var sx := 0.0
		var sy := 0.0
		var n2 := 0
		for v in pts:
			if v.z < mz + 0.025:
				sx += v.x
				sy += v.y
				n2 += 1
		out = Vector3(sx / n2, sy / n2, mz)
	_muzzle_cache[key] = out
	return out


## 大厅缩略图：单独一枚瞄具（同局内镜体：写实 optic_<kind>.glb + 程序化玻璃/
## 红点件），kind = Guns.SCOPES 的 kind（holo/reddot/optic/sniper/thermal）
func build_scope_preview(kind: String) -> Node3D:
	var root := Node3D.new()
	_scope_visual(root, kind, 0.0, 0.0, -0.08)
	return root


## 大厅改枪台 3D 预览：同局内枪模（含所装瞄具）+ 消音器（枪身局部尺寸）
func build_preview(gid: String) -> Node3D:
	var gun := _build_gun_visual(gid)
	gun.set_meta("gun_id", gid)
	if _sup_on(gid):
		var can := _make_sup_can(1.0 / GUN_SCALE)
		can.position = _muzzle_point(gun) + Vector3(0, 0, (-SUP_LEN * 0.5 + 0.012) / GUN_SCALE)
		gun.add_child(can)
	return gun

func _m14_mod(mid: String) -> bool:
	if m14_mods_provider.is_valid():
		return bool(m14_mods_provider.call(mid))
	return false


## 当前枪的配件乘数 (recoil_mul, ads_mul)：M14 装 foregrip 护木 = 垂直前握把
## 档（后坐 -45% / 开镜速 +25%，GRIPS 表 vertical）；其它枪/未装 = 1.0
func _mod_muls() -> Vector2:
	var v := Vector2.ONE
	if cur_id == "m14" and _m14_mod("foregrip"):
		v = Vector2(0.55, 1.25)
	# 通用前握把（GRIPS 表，stash grip_muls 经 main 注入——2026-10-27 接活，
	# 此前 provider 悬空纯数据）：后坐/开镜乘数叠乘（未装 = ONE 零变化）
	if grip_muls_provider != null and grip_muls_provider.is_valid():
		var gm: Vector2 = grip_muls_provider.call(cur_id)
		v = Vector2(v.x * gm.x, v.y * gm.y)
	# 幻影后握把（2026-10-29）：REAR_GRIPS ads_mul——操控速度 +15% 档
	# （stash rear_grip_ads_mul 同链口径，未装/未注入 = 1.0 零变化）
	if rear_grip_provider != null and rear_grip_provider.is_valid():
		var rg := Guns.rear_grip_by_id(str(rear_grip_provider.call(cur_id)))
		if not rg.is_empty() and str(rg.get("id", "none")) != "none":
			v = Vector2(v.x, v.y * maxf(0.5, float(rg.get("ads_mul", 1.0))))
	# 骨架狙击枪托（2026-10-29）：sniper 专属——ads ×1.10 / recoil ×0.90
	# （SKEL_STOCK 表字段驱动，m14_mods 同链解锁态）
	if cur_id == "sniper" and _m14_mod("skel_stock"):
		var sk: Dictionary = Guns.SKEL_STOCK["skel_stock"]
		v = Vector2(v.x * maxf(0.0, float(sk.get("recoil_mul", 1.0))),
				v.y * maxf(0.5, float(sk.get("ads_mul", 1.0))))
	return v


## 垂直后坐专用乘数（共振前握把 vy_mul 只压 pitch 上顶，水平漂移走
## _mod_muls().x）——M14 战术护木对两轴都生效照旧叠乘
func _vy_mul() -> float:
	var m := 0.55 if (cur_id == "m14" and _m14_mod("foregrip")) else 1.0
	if grip_vy_provider != null and grip_vy_provider.is_valid():
		m *= float(grip_vy_provider.call(cur_id))
	# 骨架狙击枪托（2026-10-29）：后坐 -10% 对 pitch 上顶同生效
	if cur_id == "sniper" and _m14_mod("skel_stock"):
		m *= maxf(0.0, float(Guns.SKEL_STOCK["skel_stock"].get("recoil_mul", 1.0)))
	return m


## 备弹弹药源：main 注入的 reserve_provider（stash 极致备弹库存）；
## 未注入（探针/测试裸调 enter）回 0——备弹不再免费给
func _reserve_for_gun(gid: String) -> int:
	if reserve_provider != null and reserve_provider.is_valid():
		return maxi(0, int(reserve_provider.call(gid)))
	return 0


## 各槽余弹快照 {slot: {"id","ammo","reserve"}}（先回写当前槽——换弹中/结束都
## 取最新值）——main 局终（撤离/死亡/放弃）按此把剩余备弹回收进 stash
func slot_snapshots() -> Dictionary:
	_save_cur()
	var out := {}
	for slot in _slots.keys():
		var s: Dictionary = _slots[slot]
		out[slot] = {"id": str(s["id"]), "ammo": int(s["ammo"]),
				"reserve": int(s["reserve"])}
	return out


## 切到另一槽位（Digit1/Digit2 直选走 _equip）
func switch_slot() -> void:
	if _cur_slot == "primary":
		_equip("secondary")
	else:
		_equip("primary")


## 汇聚命中取最近：墙 / 士兵（可选，未注入则跳过）/ 靶子（同），
## 返回统一契约 {"type","i","d","point"}；type=="" = 全落空（point=远端点）。
## world.wall_hit 鸭子类型：HDWorld 返回命中距离（float，无墙 = max_d），
## 兼容直接返回命中字典的实现
func bullets_alive() -> int:
	return _bullets.size()


## 弹丸逐帧推进（2026-12-05 枪口初速机制）：每颗弹丸以独立速度向量前进，
## 每帧施加重力下坠，段射线查命中（raycast_all：墙/士兵/靶全是线段判定，
## 弹速再快也不隧道）；命中即按原链结算并死掉，飞行中目标可以走掉，远距离
## 打移动目标需要提前量；射程耗尽自然消失。
## 帧序：update 头部调用（main 的菜单/暂停门在 update 之上，弹丸随游戏冻结）
func _tick_bullets(dt: float) -> void:
	if _bullets.is_empty():
		return
	var alive: Array = []
	for b_v in _bullets:
		var b: Dictionary = b_v
		# 弹道使用独立速度向量，逐帧受重力影响。射线覆盖完整弧段，避免高速
		# 弹丸穿过薄掩体，同时保留远距离提前量。
		var velocity: Vector3 = Vector3(b.get("velocity",
				Vector3(b["dir"]) * float(b["vel"])))
		# 保留测试/调试工具直接改 dir 的兼容性。正式玩法中 dir 不变，
		# 外部校准弹道时则从新方向重新生成初速向量。
		if not b.has("dir_last") or Vector3(b["dir_last"]) != Vector3(b["dir"]):
			velocity = Vector3(b["dir"]) * float(b["vel"])
			b["dir_last"] = Vector3(b["dir"])
		var displacement := velocity * dt + Vector3.DOWN * 4.905 * dt * dt
		var step := displacement.length()
		step = minf(step, float(b["left"]))
		var segment := displacement.normalized() * step \
				if step > 0.00001 else Vector3.ZERO
		var ray_dir := segment.normalized() if segment.length() > 0.00001 else Vector3(b["dir"])
		var h := raycast_all(Vector3(b["pos"]), ray_dir, step)
		if str(h.get("type", "")) != "":
			_bullet_hit(b, h)
			continue   # 弹丸死亡（曳光在 _bullet_hit 里收尾补火花）
		b["pos"] = Vector3(b["pos"]) + segment
		b["velocity"] = velocity + Vector3.DOWN * 9.81 * dt
		b["left"] = float(b["left"]) - step
		if float(b["left"]) > 0.0:
			alive.append(b)
		# 射程耗尽：曳光由 tracer_pool.tick 飞满自灭（无火花），弹丸直接消失
	_bullets = alive


## 弹丸命中结算（原 try_fire 瞬发链原样搬移，dmg/弹种/甲伤全部取开火时
## 快照——飞行途中切枪/换弹不改变已出手弹丸的杀伤）
func _bullet_hit(b: Dictionary, h: Dictionary) -> void:
	var kind := str(h.get("type", ""))
	var end: Vector3 = Vector3(h["point"])
	if tracers != null:
		tracers.stop_bullet(b["tr_h"], end, true)   # 命中补火花（墙/人同旧口径）
	if kind == "soldier_head" or kind == "soldier":
		# 伤害在此结算：爆头 ×2
		var head := kind == "soldier_head"
		var hd: float = float(b["dmg"]) * (HEADSHOT_MUL if head else 1.0)
		hit_enemy.emit(kind, int(h["i"]), end, hd, head)
	elif kind == "target" and targets != null:
		# 血量+护甲制（2026-11-01）：弹种倍率/穿透与士兵结算同源；
		# 双头弹 pen≥90 = 无视护甲直伤（ad 0 不磨损假人甲）
		targets.on_hit(int(h["i"]), float(b["dmg"]) * float(b["dmg_mul"]),
				float(b["t_ad"]), int(b["pen"]))


func raycast_all(from: Vector3, dir: Vector3, max_d: float) -> Dictionary:
	var best := {"type": "", "i": -1, "d": max_d, "point": from + dir * max_d}
	var cands: Array = []
	if world != null:
		var wres: Variant = world.wall_hit(from, dir, max_d)
		if wres is float or wres is int:
			var wd := float(wres)
			if wd < max_d:
				cands.append({"type": "wall", "i": -1, "d": wd,
						"point": from + dir * wd})
		elif wres is Dictionary:
			cands.append(wres)
	if soldiers != null:
		cands.append(soldiers.raycast(from, dir, max_d))
	if targets != null:
		cands.append(targets.raycast(from, dir, max_d))
	for c in cands:
		if not (c is Dictionary):
			continue
		var h: Dictionary = c
		var kind := str(h.get("type", ""))
		if kind == "":
			continue
		var d_hit: float = float(h.get("d", max_d))
		if d_hit < float(best["d"]):
			best = {"type": kind, "i": int(h.get("i", -1)), "d": d_hit,
					"point": Vector3(h.get("point", from + dir * d_hit))}
	return best


## 当前开镜倍率：没按右键 = 1.0（FOV 不变）；机瞄恒 1.0（问题①：突击步枪
## 等非狙击枪不自带倍率）；倍率只来自改枪台装配的瞄具或狙击原厂镜
func current_zoom() -> float:
	if not _aiming or cur_id == "":
		return 1.0
	var sc: Dictionary = _scope_info_for(cur_id)
	return maxf(float(sc.get("zoom", 1.0)), 1.0)


## 枪口世界坐标：当前枪架局部的枪口点，与枪口火光同位。
## holder 在 vm 世界，但 vm 相机每帧同步主相机（HDPlayer.sync_vm 不变量），
## to_global 的数值 == 主世界坐标——曳光起点（主世界 TracerPool.spawn 消费）
## 因此零改动；数学与旧「holder 挂主相机」逐位一致
func muzzle_world() -> Vector3:
	var g := _cur_gun()
	if not g.is_empty():
		var holder: Node3D = g["holder"]
		return holder.to_global(g["muzzle_off"])
	if player != null and player.cam != null:
		return player.cam.global_transform * Vector3(0.26, -0.16, -1.1)
	return Vector3.ZERO


## ---------------- 内部：槽位与枪模 ----------------


## 当前槽位的枪架信息包（无枪 = 空字典）
func _cur_gun() -> Dictionary:
	if _guns.has(_cur_slot):
		return _guns[_cur_slot]
	return {}


## 切槽/进场前把当前余弹回写槽位（否则切回来满弹作弊）
func _save_cur() -> void:
	if _cur_slot != "" and _slots.has(_cur_slot):
		_slots[_cur_slot]["ammo"] = ammo
		_slots[_cur_slot]["reserve"] = reserve


func _equip(slot: String) -> void:
	if not _slots.has(slot) or _cur_slot == slot:
		return
	_save_cur()
	_cur_slot = slot
	var s: Dictionary = _slots[slot]
	cur_id = str(s["id"])
	_g = Guns.gun_by_id(cur_id)
	ammo = int(s["ammo"])
	reserve = int(s["reserve"])
	reloading = 0.0
	# 切枪不继承上一把枪的剩余冷却（此前 _equip 只清 reloading 不清
	# fire_cd：狙击开一枪立刻切枪，新枪按住要等旧枪 ~1.2s 冷却走完才首发）
	fire_cd = 0.0
	_press_shots = 0   # 切枪归零按压计数（换枪再按又是新的一对超点射）
	_trig_delay = 0.0  # 切枪放弃蓄力：新枪按下重新蓄（不继承旧枪进度）
	_burst_left = 0    # 切枪中止点射（新枪按自己的节奏来）
	_burst_gap = 0.0   # 切枪清轮间锁
	_kit_burst_mode = false   # 切枪回全自动缺省（别的枪没有模式态）
	_an94_burst_mode = false   # 切枪回超点射缺省
	_falling = false
	_mag_landed = false
	_hide_hand()
	if _falling_mag != null:
		_falling_mag.visible = false
	# 弹链滑动引用随槽刷新（2026-11-03：enter 复位不清、复用不重挂，
	# 唯一刷新点在这里——cur 槽有滑条就接上，没有置 null）
	_belt_slide = null
	if _guns.has(slot) and _guns[slot].has("belt"):
		_belt_slide = _guns[slot]["belt"]
	# 引擎组引用随槽刷新（2026-11-20 极光魅影，照 _belt_slide 同款教训：
	# enter 复位不清、复用不重挂，唯一刷新点在这里）；检视/转速/颤动一并
	# 清零——切枪打断检视、新枪引擎从静止起步
	_engine = null
	_pistons = []
	_engine_fx = []
	_insp_card = null
	_exh_flame = null
	_sweep_nodes = []
	_sweep_mats = []
	_jet_nodes = []
	_jet_m = null
	_jet_trail_m = null
	_blow_lamp = null
	_blow_m = null
	_flame_mats = []
	_inspect_empty = false
	_blown = false
	_inspect_t = 0.0
	_inspect_prev = false
	_engine_jolt = 0.0
	_engine_rpm = 0.0
	# 尾翼段（2026-11-27 手拉尾翼互动）动态清零+引用随槽刷新（同款教训）；
	# 新接管翼节点归零旋转（上一局残角在 holder 复用链上不清自灭）
	_wing_node = null
	_wing_ang = 0.0
	_wing_vel = 0.0
	_wing_pulls_done = 0
	_hide_wing_hand()
	if _guns.has(slot) and _guns[slot].has("engine"):
		_engine = _guns[slot]["engine"]
		_pistons = _guns[slot]["pistons"]
		_engine_fx = _engine.get_meta("engine_fx")
		_insp_card = _guns[slot].get("card")
		_exh_flame = _guns[slot].get("flame")
		_sweep_nodes = _guns[slot].get("sweep", [])
		_jet_nodes = _guns[slot].get("jets", [])
		_sweep_mats = _engine.get_meta("sweep_mats")
		_jet_m = _engine.get_meta("jet_m")
		_jet_trail_m = _engine.get_meta("jet_trail_m", null)
		_blow_lamp = _guns[slot].get("blow_lamp")
		_blow_m = _engine.get_meta("blow_m")
		_flame_mats = _engine.get_meta("flame_mats")
		_wing_node = _guns[slot].get("wing")
		if _wing_node != null:
			_wing_node.rotation_degrees.x = 0.0
	# 专属枪托引用随槽刷新（2026-11-27 疾光魅影，照 belt/engine 同款教训：
	# enter 复位不清引用、复用不重挂，唯一刷新点在 _equip）
	_stock_skin = null
	if _guns.has(slot) and _guns[slot].has("stock_skin"):
		_stock_skin = _guns[slot]["stock_skin"]
	# 只显示当前槽位枪模
	for k in _guns:
		var gi: Dictionary = _guns[k]
		var holder: Node3D = gi["holder"]
		var flash: OmniLight3D = gi["flash"]
		var flash_mesh: MeshInstance3D = gi["flash_mesh"]
		holder.visible = k == slot
		flash.visible = false
		flash_mesh.visible = false
		(gi["flash_env"] as OmniLight3D).visible = false


## 挂一把枪（vm 相机子节点）：holder 锚点 + AABB 量枪顶 + 弹匣块 + 枪口火光
## （枪模整体在 own_world_3d 独立视口渲染——「为什么」见本文件头注与
## HDPlayer._build_vm；本函数的三处挂载点 holder/flash/换弹手全在 vm 世界，
## 射线/掉匣/火花等世界结算件一个不迁，见 _drop_mag/_spawn_impact）
func _mount_slot(slot: String) -> void:
	if player == null or player.cam == null or player.vm_cam == null:
		return
	var gid: String = str(_slots[slot]["id"])
	# 持枪对齐随动（枪架局部 = 枪身 Δ × GUN_SCALE）：弹匣锚/枪口火光/曳光
	# 三处消费同一 hold_off，与 _build_gun_visual 的枪身平移保持同源
	var hold_off: Vector3 = _hold_delta(gid) * GUN_SCALE
	# swap_stock=专属托改模（2026-11-27 疾光魅影）：主链读 provider 决定原托
	# 让位（大厅预览链 build_preview 不传——预览不带皮肤换模件，与引擎组/
	# 钻石件不入预览的先例一致）
	# 可拆弹鼓（2026-12-21）：ASH-12 旋风导气套件的局内枪架——枪身不烤弹鼓，
	# 弹鼓整体挂到下面的动画匣节点下随换弹动画走（见 _attach_drum_assy）
	var drum_detached := gid == "ash12" and _m14_mod("cyclone")
	var gun := _build_gun_visual(gid, _stock_skin_on(gid), drum_detached)
	gun.set_meta("gun_id", gid)
	var sup := _sup_on(gid)
	var holder := Node3D.new()
	# 锚点抬到视锥内（onfoot：原点在相机上时枪会落到画面底边之外）
	holder.position = GUN_HIP_POS
	holder.rotation_degrees = GUN_HIP_ROT + _hip_rot(gid)  # 套件腰射转角（缺省零向量）
	# 挂 vm 相机（独立世界）：主相机与 vm 相机每帧 transform 一致（sync_vm），
	# 同一局部摆位渲染出的屏幕落点与旧「挂主相机」逐像素等价，而 vm 世界
	# 没有任何掩体几何——枪管「穿墙」从根上不存在
	player.vm_cam.add_child(holder)
	gun.scale = Vector3.ONE * GUN_SCALE
	holder.add_child(gun)
	var belt_slide := _mount_belt_slide(gun, gid)
	# 量枪模包围盒：开镜时把枪顶（机瞄/瞄具）正好放到准星正下方
	var bb := _local_aabb(gun)
	var top := 0.085
	var cx := 0.0
	if bb.size != Vector3.ZERO:
		top = bb.end.y
		cx = bb.get_center().x
	# 枪上弹匣（换弹动画：脱落/滑入用）：全枪册按枪匠 mag_of 契约覆盖
	# 位/尺寸/显隐（P90 顶匣隐动画匣、UZI/Vector 匣入握把、旧五枪静置
	# 真匣建模件+动画匣隐）——缺省键用 MAG_POS/通用盒/true 兜底
	var mag_size := Vector3(0.055, 0.17, 0.09)
	var mag_pos := MAG_POS
	var show_mag := true   # 全程序化拼枪：弹匣块一律显示（拔匣/插匣动画各枪可见）
	var ov: Dictionary = _mag_override(gid)
	if ov.has("size"):
		mag_size = ov["size"]
	if ov.has("pos"):
		mag_pos = ov["pos"]
	if ov.has("show"):
		show_mag = bool(ov["show"])
	var mag_base := mag_pos   # 未加持枪平移的表值（可拆弹鼓算挂载变换要用）
	mag_pos += hold_off   # 持枪平移随动：静置真匣/换弹手锚与平移后的弹匣井对齐
	var mag_box := BoxMesh.new()
	mag_box.size = mag_size
	# 动画匣材质收敛（2026-10 判图「发光白面」三轮终审）：动画匣是纯功能
	# 件（换弹动画方块），show=true 时（uzi/vector）顶面承全部顶向光
	# （vm_sun+vm_fill 近距+ambient 叠加），lit 材质 alb 压到 0.05 仍有
	# 近距光斑——改 UNSHADED 恒定暗灰：不参与光照=永不受光翻白。
	# 注意高光属性名是 metallic_specular（曾误写 specular 导致 _mount_slot
	# 每次抛错中断、火光/vm_fill/枪架包全没建——教训保留在此）
	var mag_mat := StandardMaterial3D.new()
	mag_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mag_mat.albedo_color = Color(0.08, 0.085, 0.095)
	mag_mat.no_depth_test = true
	mag_mat.render_priority = 10
	mag_box.material = mag_mat
	var mag := MeshInstance3D.new()
	mag.mesh = mag_box
	mag.position = mag_pos
	holder.add_child(mag)
	mag.visible = show_mag
	if drum_detached:
		_attach_drum_assy(mag, mag_base)
		show_mag = true   # 通用方块已退场，visible 开关从此管弹鼓装配件
		mag.visible = true
	# 枪口火光：小发光片 + 瞬时点光
	var fm := SphereMesh.new()
	fm.radius = 0.045
	fm.height = 0.09
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(1.0, 0.8, 0.3)
	fmat.emission_enabled = true
	fmat.emission = Color(1.0, 0.7, 0.2)
	fmat.emission_energy_multiplier = 6.0
	fm.material = fmat
	var flash_mesh := MeshInstance3D.new()
	flash_mesh.mesh = fm
	flash_mesh.visible = false
	flash_mesh.position = MUZZLE_OFF + hold_off   # 枪口随枪平移（枪架局部）
	holder.add_child(flash_mesh)
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.75, 0.35)
	flash.light_energy = 3.0
	flash.omni_range = 6.0
	flash.visible = false
	# 闪光灯随枪迁入 vm 世界：只照枪（vm 世界零几何，灯打不出别的）。
	# 主世界墙面本被开火闪光照亮的观感由下面的镜像灯承接——玩法契约零回退
	player.vm_cam.add_child(flash)
	# 主世界镜像闪光（flash_env）：同相机局部坐标=同世界位置（sync_vm 把两
	# 相机钉成同一 transform），开火帧同步点亮、0.05s 同灭。与 vm_fill 亮斑
	# 案不冲突：那是常亮补光随枪扫动（每帧都亮），这盏只在开火 0.05s 闪现、
	# 语义就是「开火照亮身边」，照墙正是它的本职
	var flash_env := OmniLight3D.new()
	flash_env.name = "flash_env"
	flash_env.light_color = flash.light_color
	flash_env.light_energy = flash.light_energy
	flash_env.omni_range = flash.omni_range
	flash_env.visible = false
	player.cam.add_child(flash_env)
	# viewmodel 补光（2026-10「贴掩体枪身分裂」复发主修，公共链一次修全部枪）：
	# 老的深度吞枪（4f79b10 修的「贴墙枪被深度测试吞掉」）并没有复发——
	# no_depth_test+render_priority10 防线完好，a/b 隐枪差分实测枪模几何全程
	# 完整画出；真因是贴掩体挡掉直射阳光后（707c2f1 光照架构 sun 1.7 vs
	# ambient 0.58、ACES 0.92，直射/环境光比偏大），枪身只剩弱环境光，暗色
	# 段亮度塌到 0-5，读作「前亮后黑两截、被吞」。给枪架挂一盏 viewmodel
	# 专用 OmniLight3D（FPS 标准做法）：挂 holder 原点随枪摆、range 0.9m 只
	# 罩枪模、不开阴影（近距硬阴影会斑驳糊墙）——贴掩体失直射光时保全枪册
	# 可读。四路枪册+旧五枪全走 _mount_slot 此链，不必逐枪打补丁。
	# 第三轮（3562cd3 补光引出新症的根治）：补光只照枪不照墙——3562cd3 解决
	# 了「暗部亮度塌陷」，但 range 0.9m 同时罩住 0.4~0.7m 外的掩体面：贴掩体
	# 时墙上打出大亮斑，ADS 进出/贴墙横移时亮斑随枪扫动、明暗直线分界扫过
	# 视野，读作「枪分成两截」（四枪同档同图案、E8 隐灯即消失的一票定罪；
	# 深度/透明/排序/几何经逐表面审计+全动态矩阵实证全部无病，不动）。
	# 修法 = 补光域隔离：light_cull_mask 收到 render layer 2，挂枪后把 holder
	# 子树全部 MeshInstance3D 并入层 2（见下）。与老防线的关系：4f79b10 材质
	# 防线零改动照常生效（层位与材质的深度测试/优先级互不相干），主相机
	# cull_mask 全开层 2 照常渲染、太阳/环境光 cull 全开枪身照常受光——
	# 三层防线从此各司其职：材质防吞枪、补光保可读、层位防亮斑扫墙。
	var vm_fill := OmniLight3D.new()
	vm_fill.name = "vm_fill"
	vm_fill.light_energy = 0.6
	vm_fill.omni_range = 0.9
	vm_fill.shadow_enabled = false
	vm_fill.light_cull_mask = 1 << 1   # 只作用 render layer 2：掩体面不再被打出亮斑
	holder.add_child(vm_fill)
	# 第四轮（本次架构根治）：枪模整体迁入 own_world_3d 独立视口后，前三层
	# 补丁的病因全部失去载体——vm 世界没有掩体，无「挡直射光塌暗」也无
	# 「补光扫亮墙面」。vm_fill 随 holder 迁入 vm 世界继续照枪；cull_mask
	# 层 2 与枪模入层 2 原样保留（29f/29f+ 回归锁在，且防未来往 vm 世界误
	# 挂世界件时补光漏照）——防线不拆，只是不再被考验
	# 补光域隔离的另一半：枪域全体入层 2（光源 cull mask 按 render layer 匹配，
	# 与节点父子无关）——枪身/镜体/动画匣/枪口火光片一个不漏，vm_fill 照得到
	# 才有意义；_mount_slot 是四路枪册公共链，primary/secondary 天然全覆盖
	for mi_v in holder.find_children("*", "MeshInstance3D", true, false):
		(mi_v as MeshInstance3D).layers |= 1 << 1
	# 消音器：枪口点外接一节哑光黑圆筒（枪架局部沿 -Z），火光/曳光起点前移到筒口
	var muzzle := MUZZLE_OFF + hold_off
	if sup:
		# 消音器挂在枪模真实枪口（最前端截面中心，各枪长短不一；通用 MUZZLE_OFF
		# 只是火光近似点）；筒口成为新的火光/曳光起点
		var mp: Vector3 = _muzzle_point(gun) * GUN_SCALE
		var can := _make_sup_can(1.0)
		can.position = mp + Vector3(0, 0, -SUP_LEN * 0.5 + 0.012)
		can.layers |= 1 << 1
		holder.add_child(can)
		muzzle = mp + Vector3(0, 0, -SUP_LEN)
		flash_mesh.position = muzzle
	# 引擎组（2026-11-20 极光魅影皮肤专属）：合体+AABB 量顶之后追加独立
	# 节点——不进 unibody（活塞可动）、不挪 top/cx（皮肤不改 ADS 瞄准锚）
	var engine := _mount_engine(gun, gid)
	# 钻石极品变体棱面件（2026-11-20 抽奖低概率稀有档）：同层位追加，
	# 独立晶体材质、不挪 top/cx
	var diamond := _mount_diamond(gun, gid)
	var g_pack := {"id": gid, "holder": holder, "mag": mag, "show_mag": show_mag,
			"mag_pos": mag_pos, "mag_size": mag_size, "sup": sup,
			"drum_detached": drum_detached,
			"muzzle_off": muzzle,
			"flash": flash, "flash_env": flash_env, "flash_mesh": flash_mesh,
			"top": top, "cx": cx}
	if engine != null:
		# 按槽记账（照 "belt"：_equip 唯一刷新点，同枪复用不重挂不丢引用）
		g_pack["engine"] = engine
		var pist_list: Array = []
		for pi_c in 2:
			pist_list.append(engine.find_child("piston_%d" % pi_c, true, false))
		g_pack["pistons"] = pist_list
		g_pack["card"] = engine.find_child("key_card", true, false)
		g_pack["flame"] = engine.find_child("exhaust_flame", true, false)
		g_pack["sweep"] = engine.find_children("sweep_*", "MeshInstance3D",
				true, false)
		g_pack["jets"] = engine.find_children("wing_jet_*", "MeshInstance3D",
				true, false)
		g_pack["blow_lamp"] = engine.find_child("blow_lamp", true, false)
		g_pack["wing"] = engine.find_child("gt_wing", true, false)   # 尾翼可动节点
		g_pack["eng"] = true
	if diamond != null:
		# 按槽记账（钻石棱面件为静态组，无逐帧引用——挂载态快照键只服务
		# enter 重建条件与验收断言）
		g_pack["diamond"] = diamond
	# 专属枪托改模（2026-11-27 疾光魅影）：同层位追加 stock_mkgin 建模件
	# ——原托已在 _build_gun_visual(swap_stock=true) 内让位（程序化摘
	# stock_default 组 / GLB 截线摘托段），不挪 top/cx（皮肤不改 ADS 锚）
	var stock_skin := _mount_stock_skin(gun, gid)
	if stock_skin != null:
		# 按槽记账（专属托为静态组，无逐帧引用——键只服务 enter 重建条件
		# 与验收断言；has() 判定照 "diamond" 同款）
		g_pack["stock_skin"] = stock_skin
	# 变体材质指纹（2026-11-28 刀2 换装重建链）：装配时刻快照入库，enter
	# 重建条件按 _skin_key 比对——流光↔流光同枪换色也触发重建
	g_pack["skin_key"] = _skin_key(gid)
	# 专属配件装配键（2026-12-21）：装配时刻快照入库，enter 重建条件按
	# _mods_key 比对（专属配件视觉件是建枪时刻的快照）
	g_pack["mods_key"] = _mods_key(gid)
	# 通用配件装配键（2026-12-25）：瞄具/前握把/后握把/增高架的装配时刻快照入库，
	# enter 重建条件按 _fit_key 比对（见 fit_key_provider 注）
	g_pack["fit_key"] = _fit_key(gid)
	# 腰射位偏移（2026-12-21 ASH-12 60 发弹鼓，见 KIT_HIP_OFF）：与枪模同一时刻
	# 按同一环境变量取，表外的枪恒零向量
	g_pack["hip_off"] = _hip_off(gid)
	# 套件腰射转角（见 KIT_HIP_ROT 注）：与 hip_off 同时刻同口径取
	g_pack["hip_rot"] = _hip_rot(gid)
	# 红点镜瞄准线：镜体工厂（_scope_visual reddot 分支）把窗中心 local y 写
	# 进枪模 meta，这里记进枪架信息包 aim_y——update() 的 ADS 终点据此改按
	# 「窗中心过屏幕中心」摆位，HUD 正中的红点分划才落进玻璃窗内。其它瞄具
	# kind 不写 meta、不记此键，沿用枪顶 AABB 公式零改动
	if gun.has_meta("rd_aim_y"):
		# +Δy：meta 是平移前的枪身局部 y（_scope_visual 在平移前写），
		# 补上 HOLD_DELTA 的 y 分量才是平移后窗中心的真实 local y
		g_pack["aim_y"] = float(gun.get_meta("rd_aim_y")) + _hold_delta(gid).y
	if belt_slide != null:
		g_pack["belt"] = belt_slide   # 按槽持有：_equip 刷新成员引用（复用不丢）
	_guns[slot] = g_pack


## 全枪册弹匣参数（枪匠契约 mag_of）：返回 {"pos","size","show"} 子集；
## 未知 id 返回空字典——_mount_slot 用 MAG_POS/通用盒/true 兜底。
## 弹匣节点约定：动画弹匣永远是 holder 子节点；「真弹匣形状」由 size/show
## 控制动画匣、由枪身建模件表达静置外形（P90 顶匣/汤姆逊盒匣/手枪匣入握把/
## 霰弹管供弹无盒匣）
func _mag_override(gid: String) -> Dictionary:
	if gid == "knife":
		return {"show": false}   # 匕首无弹匣
	var d: Dictionary = {}
	if _smg_has(gid):
		d = _smg_mag_of(gid)
	elif _ar_has(gid):
		d = _ar_mag_of(gid)
	elif _lmg_has(gid):
		d = _lmg_mag_of(gid)
	elif _old5_has(gid):
		d = _old5_mag_of(gid)
	# 写实枪模弹匣真实位置与程序化版不同时，换弹手锚/掉匣起点跟模型走
	# （mag_hand = 枪身局部握匣点，表内口径 ×GUN_SCALE）
	if _bl_ready(gid) and BL_GUNS[gid].has("mag_hand"):
		d = d.duplicate()
		d["pos"] = Vector3(BL_GUNS[gid]["mag_hand"]) * GUN_SCALE
	return d


## 程序化枪模分发：四路枪册分别到枪身工厂（只造枪身根 Node3D）——冲锋枪册
## _smg_build / 步枪册 _ar_build / 机枪册 _lmg_build / 旧五枪 _old5_build
## （HDGunLib 高模重建，见文件尾「旧五枪高模重建」段；原内联 BoxMesh 直角
## 拼装已整体迁出）。
## 弹匣动画节点/枪口火光仍由 _mount_slot 统一挂、镜体由 _finish_gun 统一挂
## （瞄具挂点常量原样保留，换弹手部锚点与换弹三段时间轴零改动）
## swap_stock=专属托改模开关（2026-11-27 疾光魅影：仅 _mount_slot 主链传
## _stock_skin_on(gid)——大厅预览/缩略图链 build_preview 缺省 false，原托
## 照常在位，与引擎组/钻石件不入预览的先例一致）
func _build_gun_visual(gun_id: String, swap_stock := false, drum_detached := false) -> Node3D:
	var root: Node3D
	if gun_id == "knife":
		root = _finish_gun(_knife_build(), gun_id, Vector3(0.06, 0.02, -0.18))
	elif _smg_has(gun_id):
		root = _finish_gun(_smg_build(gun_id), gun_id,
				_smg_scope_anchor(gun_id))
	elif _ar_has(gun_id):
		# drum_detached 只对 ash12+cyclone 生效（_mount_slot 传入；见 _ar_build_ex）
		root = _finish_gun(_ar_build_ex(gun_id, drum_detached), gun_id,
				_ar_scope_anchor(gun_id))
	elif _lmg_has(gun_id):
		root = _finish_gun(_lmg_build(gun_id), gun_id,
				_lmg_scope_anchor(gun_id))
	elif _old5_has(gun_id):
		root = _finish_gun(_old5_build(gun_id), gun_id,
				_old5_scope_anchor(gun_id))
	else:
		# 兜底（大战场 lmg 等未列枪）：空枪身 + 默认机瞄位（原行为等值）
		root = _finish_gun(Node3D.new(), gun_id, Vector3(0.085, -0.1, -0.5))
	# 幻影后握把（2026-10-29）：步枪/冲锋枪册挂握把锚（grip_hold）后下方的
	# 骨架式后握把件——provider 未注入（探针/测试裸调）或未装 = 不挂零变化。
	# 挂在 HOLD_DELTA 平移前：mount 为 root 直接子节点，Δ 随直接子节点平移同源
	if rear_grip_provider != null and rear_grip_provider.is_valid():
		var rg_id := str(rear_grip_provider.call(gun_id))
		if rg_id != "" and rg_id != "none" and rear_grip_ok(gun_id):
			_attach_rear_phantom(root)
	# 骨架狙击枪托（2026-10-29）：sniper 专属骨架托——程序化回退枪身已在
	# 枪匠内替换原托（自带同名 skel_stock 节点），这里只补写实枪模（PH 扫描
	# 件原托不可拆）路径的骨架框叠挂
	if gun_id == "sniper" and _m14_mod("skel_stock") \
			and root.find_child("skel_stock", true, false) == null:
		_attach_skel_stock(root)
	# 专属托改模·原托摘除（2026-11-27 疾光魅影，skel_stock 原位替换先例）：
	# 程序化枪身的 stock_default 命名组在此整组摘除（必须在合并前——merge
	# 收集无视 visible，隐藏挡不住托件进 unibody，摘件才是「隐藏」的落地
	# 形态；换枪重建路径 _mount_slot 重挂时枪模全新构建=stock_default 天然
	# 恢复）。写实枪模（GLB 单网格）无此节点，托段由 merge 后的
	# _cull_stock_region 顶点级摘除
	if swap_stock and SKIN_STOCK.has(gun_id):
		var sd := root.find_child("stock_default", true, false)
		if sd != null:
			root.remove_child(sd)
			sd.free()
	# 持枪对齐：枪身+镜体整体平移 Δ（见 HOLD_DELTA 表头注释）——握把顶锚
	# 统一落 MK4 基准；镜体随枪同移（scope_anchor 语义不变），AABB 与 ADS
	# 摆位自动含 Δ，枪架局部三锚在 _mount_slot/try_fire 按 Δ×GUN_SCALE 随动
	var d := _hold_delta(gun_id)
	if d != Vector3.ZERO:
		for c in root.get_children():
			(c as Node3D).position += d
	# 一体成型（2026-10 用户定案「重新建模」）：全部零件合并为单 unibody
	# 网格——分件树序绘制的运动接缝被读作「建模分裂」，合并后物理上无件可裂；
	# Δ 平移在合并前完成（烘焙进网格变换），命名锚点由合并器保留。
	# HD_NO_MERGE 环境变量非空 = 跳过合并（A/B 隔离开关：同一探针分别带/
	# 不带该变量各跑一遍，同帧位对比合并前后观感——白环/白球/弹匣浅灰
	# 三疑点排查用；缺省照常合并）
	if OS.get_environment("HD_NO_MERGE") == "":
		GUN_LIB.merge_unibody(root)
	# 皮肤重涂在 merge 之后：段材质已克隆落盘，按原色匹配改克隆实例
	_apply_skin_paint(root, gun_id)
	# 专属托改模·托段顶点级摘除（GLB unibody——在重涂之后做，重涂遍历的
	# 材质对象不受顶点过滤影响；专属托建模件由 _mount_slot 在本函数返回后
	# 追加，独立材质天然不被重涂污染）
	if swap_stock and SKIN_STOCK.has(gun_id):
		_cull_stock_region(root, gun_id)
	return root


## 皮肤重涂（2026-11-08 皮肤系统首枪 MK4「疾光魅影」）：本工程枪械观感
## 由 emission 驱动（albedo 白 + emission 深色 + vm 弱光 = 暗色）——整枪
## 统一重涂 albedo/emission/glow/metallic/rough（透明镜玻璃跳过，防涂死
## 瞄具视场）；provider 未注入或无皮肤 = 原色零改动。
## 钻石极品变体分支（2026-11-20）：paint.diamond=true → 整枪主动晶体化——
## transparency ALPHA + albedo 半透明冰蓝（alpha 档 HDStash.DIAMOND_ALPHA=
## 0.58，R1 验收提档）+ 低金属度（≤0.12 漫反射主导，透壳可读）+ 镜面
## rough 0.06 + 清漆层 + rim 边缘发光（能量 2.0）+ 冰蓝微光。
## 「透明镜玻璃跳过」守卫只挡非主动透明：diamond 是主动透明蒙皮（透装不挡
## 视场），镜玻璃一并晶体化——
## 棱镜攻势隐藏款「玻璃攻势」全透明 M7 锚点（透明度高于普通极品档）
func _apply_skin_paint(root: Node3D, gid: String) -> void:
	if not skin_paint_provider.is_valid():
		return
	var paint: Dictionary = skin_paint_provider.call(gid)
	if paint.is_empty():
		return
	var diamond := bool(paint.get("diamond", false))
	var mis: Array = root.find_children("*", "MeshInstance3D", true, false)
	for mi in mis:
		var m3d: MeshInstance3D = mi
		for si in m3d.mesh.get_surface_count():
			# 材质双通道：unibody ArrayMesh 挂 surface 材质；HD_NO_MERGE 下
			# PrimitiveMesh 材质走 .material 属性（surface_get_material 对
			# PrimitiveMesh 恒 null）
			var mat: StandardMaterial3D = m3d.mesh.surface_get_material(si) \
					as StandardMaterial3D
			if mat == null and m3d.mesh is PrimitiveMesh:
				mat = (m3d.mesh as PrimitiveMesh).material as StandardMaterial3D
			if mat == null:
				continue
			if diamond:
				# 主动透明：全表面钻石晶体蒙皮（含镜玻璃——见函数头注）；
				# albedo 直取 paint 解析色，alpha 档统一钉 HDStash.DIAMOND_ALPHA
				# （R1 验收提档 0.42→0.58——壳体读「半透冰壳」体积感，旧档存值
				# 0.42 一并升档，材质侧不吃表值漂移）
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				var ab: Color = paint["albedo"]
				ab.a = HDStash.DIAMOND_ALPHA
				mat.albedo_color = ab
				mat.emission = paint["em"]
				mat.emission_energy_multiplier = float(paint["glow"])
				# R1 验收纠偏：旧档 metallic 0.9 渲染深蓝近黑——高金属度杀
				# 漫反射（diffuse×(1-metallic)≈0），暗环境镜面反射主导=透壳
				# 不成立根因。钳 ≤0.12（新档存 0.08；旧档 0.9 也一并降档）
				mat.metallic = minf(float(paint.get("metallic", 0.08)), 0.12)
				mat.roughness = float(paint.get("rough", 0.06))
				mat.clearcoat_enabled = true          # 清漆层=晶体镜面折光
				mat.clearcoat = 1.0
				mat.clearcoat_roughness = 0.06
				mat.rim_enabled = true                # 边缘发光=棱面折光感
				mat.rim = 2.0                         # R1 验收：rim 能量加大
				# rim_tint 0.9→rim 近全吃 albedo 冰蓝；紫粉侧由 diamond_group
				# 紫粉镀膜灯（_mount_diamond rim_light_*）打亮边缘补足
				mat.rim_tint = 0.9
			elif mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue   # 透明件（镜玻璃/透镜）不涂——挡视场
			else:
				mat.albedo_color = paint["albedo"]
				mat.emission = paint["em"]
				mat.emission_energy_multiplier = float(paint["glow"])
				mat.metallic = float(paint.get("metallic", 0.0))
				mat.roughness = float(paint.get("rough", 0.5))


## 枪顶瞄具模型统一收尾：装上的瞄具优先（iron=机瞄片）；狙击自带密位镜，
## 仅装热成像时在镜后加挂热成像单元（onfoot 分支照搬）。
## anchor = (my, mz, fz) 机瞄/镜座挂点（枪身局部）：旧五枪沿用原分支常量、
## 新枪来自枪匠文件 scope_anchor；狙击分支不用 anchor（自带镜例外）
func _finish_gun(root: Node3D, gun_id: String, anchor: Vector3) -> Node3D:
	if root.has_meta("scope_anchor"):   # 写实枪模按自身导轨/安装面重给镜座锚
		anchor = root.get_meta("scope_anchor")
	var sc: Dictionary = _scope_info_for(gun_id)
	var s_kind: String = str(sc.get("kind", "iron"))
	if gun_id == "sniper":
		if s_kind == "thermal":
			_scope_visual(root, "thermal", 0.12, 0.05, -0.3)
	elif s_kind == "iron" and (root.has_meta("real_sights") or PH_GUNS.has(gun_id)
			and root.find_child(str(PH_GUNS[gun_id]["keep"][0]), true, false) != null):
		# 实拍枪自带真实机瞄（准星/照门是模型的一部分），不再叠旧版机瞄片——
		# 叠上去会在枪顶悬一块黑方块；模型缺失回退程序化枪时照常挂
		pass
	elif (gun_id == "mp7" or gun_id == "m14" or gun_id == "asval"
			or gun_id == "k416" or gun_id == "an94" or gun_id == "sr25"
			or gun_id == "k437" or gun_id == "qcq171"
			or gun_id == "tenglong" or gun_id == "knife"
			or gun_id == "ash12"
			or gun_id == "qjb201"
			or gun_id == "mcxlt"
			or gun_id == "m3"
			or gun_id == "ar57"
			or gun_id == "mk47"
			or gun_id == "kc17"
			or gun_id == "shotgun"
			or gun_id == "fs12"
			or gun_id == "awm"
			or gun_id == "rifle") \
			and s_kind == "iron":
		# awm 同例（2026-12-06 AWM 新增）：枪口小准星 + 导轨尾端小型照门
		# 为考证建模件（_old5_awm，features 特征7——原厂枪口小准星/照门）
		# fs12 同例（2026-12-06 FS-12 新增）：导轨前端绿色光纤片状准星 +
		# 尾端觇孔照门护翼为考证建模件（_old5_fs12 ⑦，features 特征7），
		# 叠 iron 兜底片会悬浮导轨与真实瞄具叠影；改装镜（reddot/holo/
		# optic/thermal）走下方 else 通用挂载（镜座锚 = 导轨楔齿顶）
		# shotgun 同例（2026-12-05 三角洲 M870 重做）：机匣前端蛙跳照门
		# （直立觇孔环）+ 珠状枪口准星（顶部肋条前端）为考证建模件
		# （_old5_shotgun ③，features.md 特征6），叠 iron 兜底片会悬浮
		# 导轨与真实瞄具叠影；改装镜（reddot/holo/optic/thermal）走下方
		# else 通用挂载（镜座锚 = 机匣顶导轨楔齿顶，见 _old5_scope_anchor）
		# mp7 未装镜不叠 iron 兜底机瞄片：前后机瞄已由枪匠考证建模件承担
		# （竖向护翼圆顶准星 + 亮环觇孔照门，见 _smg_mp7 ④）——首轮判图
		# iron 后照门横条（0.05×0.022 暗块悬浮轨上、无自发光渲染成黑板）
		# 正压在觇孔上读成「无特征纯黑大盒」，故 iron 时跳过；装镜走下方
		# else 照常挂镜体，其余枪分支零改动
		# m14 同例（2026-10 并册）：「大麦粒」柱状准星 + 导轨式照门座带
		# 规正轮/觇孔板为考证建模件（_ar_m14 ⑦⑧），叠 iron 兜底片会悬浮
		# 在枪顶与真实照门叠影
		# asval 同例（2026-10 商店枪）：消音管前抱箍柱形准星（两侧半圆
		# 护翼）+ 机匣前缘凸起座 U 型缺口照门为考证建模件（_ar_asval ③④，
		# 超长瞄准基线），叠 iron 兜底片会与真实照门叠影
		# k416 同例（2026-10 商店枪）：导气座折叠准星 + 轨上折叠觇孔照门为
		# 考证建模件（_ar_k416 ③），叠 iron 兜底片会与真实照门叠影
		# an94 同例（2026-10 商店枪）：制退器后准星座柱形准星（双护耳）+
		# 回转式星形觇孔表尺（五角盘 5 觇孔）为考证建模件（_ar_an94 ③④，
		# 本枪最强识别件），叠 iron 兜底片会悬浮壳顶与星形表尺叠影
		# sr25 同例（2026-10 商店枪）：护木前端折叠立式准星 + 机匣尾轨上
		# 折叠觇孔照门为考证建模件（_ar_sr25 ④，ref_04 特写），叠 iron
		# 兜底片会与真实照门叠影（原厂不带瞄准镜——2026-10-26 用户定案，
		# 改装镜走通用 else 路径）
		# k437 同例（2026-10-29 商店枪）：护木前端翻折准星 + 机匣尾轨上
		# 翻折觇孔照门为出厂自带考证建模件（_ar_k437 ④，ref_04/07/10），
		# 叠 iron 兜底片会与真实照门叠影——改装镜（reddot/holo/optic/
		# thermal）照常落下方 else 通用挂载，不设 pass 吞镜分支
		# qcq171 同例（2026-10-30 商店枪·冲锋枪册）：护木前端片状准星 +
		# 机匣尾轨上翻转觇孔照门为白板考证建模件（_ar_qcq171 ⑧，用户图
		# ref_00 白板状态；ref_01 游戏改装常态为全息镜——走通用挂载），
		# 叠 iron 兜底片会与真实照门叠影；改装镜照常落 else 通用挂载，
		# 不设 pass 吞镜分支
		# tenglong 同例（2026-10-31 商店枪·腾龙 QBZ-191）：前后翻折式机械
		# 瞄具为放倒态考证建模件（_ar_tenglong ⑨，ref_01「平时放倒让位
		# 光学镜」——放倒薄片贴轨，区别于 k437 展开态），叠 iron 兜底片会
		# 悬浮轨顶与放倒瞄具叠影；改装镜照常落 else 通用挂载，不设 pass
		# 吞镜分支
		# ash12 同例（2026-11-01 商店枪·ASH-12 无托重弹步枪）：护木前端轨上
		# 展开准星 + 提把式照门桥内觇孔环为考证建模件（_ar_ash12 ⑤②，
		# ref_06 提把桥），叠 iron 兜底片会悬浮轨顶与桥内觇孔叠影；改装镜
		# 照常落 else 通用挂载，不设 pass 吞镜分支
		# qjb201 同例（2026-11-02 商店枪·QJB-201 班用机枪·机枪册）：全长裸
		# 顶轨上的放倒态机械瞄具前后各一为考证建模件（_lmg_qjb201 ⑬，
		# tenglong 放倒先例），叠 iron 兜底片会悬浮轨顶与放倒瞄具叠影；
		# 改装镜照常落 else 通用挂载，不设 pass 吞镜分支
		# m3 同例（2026-11-06 商店枪·M3 通用机枪·机枪册）：护筒前段柱形
		# 准星（直立）+ 机匣前部觇孔表尺（放倒态贴轨）为考证建模件
		# （_lmg_m3 ⑧，ref_01/10 直读），叠 iron 兜底片会悬浮轨顶与真实
		# 瞄具叠影；改装镜照常落 else 通用挂载，不设 pass 吞镜分支
		# ar57 同例（2026-11-27 商店枪·AR57 突击步枪·步枪册）：轨前端直立
		# 准星 + 弹匣盒后方折叠平贴照门为考证建模件（_ar_ar57 ⑥，ref_02/
		# ref_05），叠 iron 兜底片会悬浮顶匣轨顶与真实瞄具叠影；改装镜
		# 照常落 else 通用挂载，不设 pass 吞镜分支
		# mk47 同例（2026-12-06 商店枪·MK47 突击步枪·步枪册）：导轨前后各
		# 一小型机械照门/准星立起为考证建模件（_ar_mk47 ★③，features img_01
		# 裸枪前后立轨瞄具），叠 iron 兜底片会悬浮轨顶与真实瞄具叠影；改装
		# 镜照常落 else 通用挂载，不设 pass 吞镜分支
		# rifle 同例（2026-12-07 M7 重做·旧五枪册）：护木段轨前准星（双护耳
		# 准星柱）+ 机匣尾轨觇孔环照门为考证建模件（_old5_rifle ④，features
		# 特征4「前后各立小型机械照门/准星」，img_02/03 裸枪立轨瞄具），叠
		# iron 兜底片会悬浮轨顶与真实瞄具叠影；改装镜（reddot/holo/optic/
		# thermal）照常落 else 通用挂载（镜座锚 = 全长顶轨楔齿顶，见
		# _old5_scope_anchor）
		pass
	# sr25（2026-10-26 用户定案原厂不带镜——自带 2.5-8 倍镜已从 _ar_sr25 拆除）：
	# iron 走上方建模机瞄分支（不叠兜底片）；改装镜（reddot/holo/optic/thermal）
	# 落到下方 else 通用挂载——2026-10-27 修复：旧版此处有 sr25 pass 分支把
	# 改装镜整段吞掉，开镜只剩 HUD 分划点、无框镜体全无（全枪开镜审计实锤）
	else:
		var riser_on := s_kind == "reddot" or s_kind == "holo"
		if riser_on and riser_provider != null and riser_provider.is_valid():
			riser_on = bool(riser_provider.call(gun_id))
		# detail 仅 qjb201 传 true（R1 验收 2026-11-02：ADS 图判「红点镜
		# 粗糙黑方块+粗黑柱连体」，细化 riser 分层与镜框——其余枪默认
		# false 走原几何零改动）
		_scope_visual(root, s_kind, anchor.x, anchor.y, anchor.z, riser_on,
				gun_id == "qjb201")
	return root


## 枪顶瞄具模型：按已装备瞄具风格装镜（iron=机瞄准星片）。
## HUD 分划由别的模块画，这里只管 3D 镜体（onfoot._scope_visual 简化移植）
## detail = 挂载细化档（R1 验收 2026-11-02：仅 qjb201 传 true——riser 分层
## 支架 + 玻璃窗上下框条读「带框镜体」，其余枪 false 走原几何零改动）
func _scope_visual(parent: Node3D, kind: String, top_y: float, mid_z: float,
		front_z: float, riser := false, detail := false) -> void:
	var mk := func(c: Color, glow := 0.0) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.no_depth_test = true
		m.render_priority = 10
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = c
			m.emission_energy_multiplier = glow
		return m
	var dk: StandardMaterial3D = mk.call(Color(0.13, 0.14, 0.16))
	var st: StandardMaterial3D = mk.call(Color(0.36, 0.39, 0.44))
	var gm: StandardMaterial3D = mk.call(Color(0.15, 0.55, 0.75), 1.4)
	# 无框红点镜专用玻璃：烟青半透（alpha 0.24 / 单面 / 近镜面反射）+ 自发光红点。
	# 2026-12-25 用户报告「无框瞄具不透明」修复：旧版淡青 0.7/0.95 + 双面——枪模
	# 迁入 own_world_3d 后玻璃被 vm 补光打到近白，双面各叠一次 = 窗上约 36% 白雾，
	# 开镜读成一块灰白不透明板（实拍正视雾度 +0.12，对「玻璃全透」参考图逐像素差；
	# 真实装配与靶场临时件两条路一样）。改暗青单面：正视只余约 -0.09 的烟青着色
	# （靶道/假人清晰可见），腰射侧看仍是青玻璃片（实测 V0 +0.123 / 单面旧色
	# +0.056 / 暗青 α0.30 -0.110 / 暗青 α0.40 -0.164）
	var gl: StandardMaterial3D = mk.call(Color(0.16, 0.30, 0.33, 0.24))
	gl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gl.cull_mode = BaseMaterial3D.CULL_BACK   # 单面：双面会把同一像素叠两次雾度
	gl.roughness = 0.06
	gl.metallic = 0.0
	var rd: StandardMaterial3D = mk.call(Color(1.0, 0.16, 0.1), 5.0)
	var box := func(sz: Vector3, pos: Vector3, m: StandardMaterial3D) -> void:
		var bm := BoxMesh.new()
		bm.size = sz
		bm.material = m
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.position = pos
		parent.add_child(mi)
	var cyl := func(r: float, h: float, pos: Vector3,
			m: StandardMaterial3D) -> void:
		var cm := CylinderMesh.new()
		cm.top_radius = r
		cm.bottom_radius = r
		cm.height = h
		cm.radial_segments = 10
		cm.material = m
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.rotation_degrees = Vector3(90, 0, 0)
		mi.position = pos
		parent.add_child(mi)
	# 镜体增高架（2026-10-28 用户定案）：骑枪顶轨的底座+双立柱+顶短轨，
	# 红点/全息装在其顶面（抬高 RISER_H）——镜体/玻璃/rd_aim_y 全部从
	# top_y 派生，抬高挂点即全链自动跟随（ADS 对位零额外改动）
	if riser and (kind == "reddot" or kind == "holo"):
		var rh := RISER_H
		var rz := mid_z - 0.045
		box.call(Vector3(0.05, 0.008, 0.10), Vector3(0, top_y + 0.004, rz), dk)
		box.call(Vector3(0.012, rh, 0.028), Vector3(-0.016, top_y + 0.008 + rh * 0.5, rz), dk)
		box.call(Vector3(0.012, rh, 0.028), Vector3(0.016, top_y + 0.008 + rh * 0.5, rz), dk)
		box.call(Vector3(0.052, 0.008, 0.084), Vector3(0, top_y + 0.010 + rh, rz), dk)
		if detail:
			# qjb201 R1 验收细化（2026-11-02 判「粗黑柱连体」）：底座前后
			# 凸唇读骑轨卡口 + 双柱间横撑 + 顶短轨上斜肩过渡块——「粗柱」
			# 读成分层支架；高度全在既有 riser 包络内（top_y/RISER_H/aim_y
			# 链零变化 = ADS 对位零变化）
			box.call(Vector3(0.056, 0.005, 0.014), Vector3(0, top_y + 0.002,
					rz - 0.049), dk)
			box.call(Vector3(0.056, 0.005, 0.014), Vector3(0, top_y + 0.002,
					rz + 0.049), dk)
			box.call(Vector3(0.036, 0.006, 0.024), Vector3(0,
					top_y + 0.008 + rh * 0.5, rz), dk)
			box.call(Vector3(0.044, 0.006, 0.066), Vector3(0,
					top_y + 0.013 + rh, rz), dk)
		top_y += rh
	# 写实化第五轮：Blender 建模瞄具（tools/blender/guns/optic_*.py，原点 = 镜座
	# 安装面中心，尺寸按枪模同档放大）。红点镜只换镜体，玻璃片/内投影红点/
	# aim_y 仍走下方代码；模型缺失回退原方块版
	var om := _optic_model(kind)
	if om != null:
		om.position = Vector3(0, top_y, mid_z)
		parent.add_child(om)
		if kind != "reddot":
			return
	match kind:
		"holo":
			# 全息镜：方框视窗 + 底座
			box.call(Vector3(0.07, 0.014, 0.014), Vector3(0, top_y + 0.07,
					mid_z - 0.04), dk)
			box.call(Vector3(0.012, 0.06, 0.012), Vector3(-0.034,
					top_y + 0.04, mid_z - 0.04), dk)
			box.call(Vector3(0.012, 0.06, 0.012), Vector3(0.034, top_y + 0.04,
					mid_z - 0.04), dk)
			box.call(Vector3(0.05, 0.018, 0.05), Vector3(0, top_y + 0.02,
					mid_z - 0.04), dk)
		"reddot":
			# 红点镜：大窗无框反射式（FastFire 形态放大窗）——玻璃窗 60×45mm
			# （用户反馈整镜改大：旧 30×24mm 小窗容差太小，瞄准线稍偏红点就
			# 飞出窗外），底托/窄边/投射器/风偏塔按比例跟进。窗顶仍是全镜
			# 最高件（_local_aabb 量顶与 aim_y 换算都依赖这一不变量）；窗中心
			# local y 写进枪模 meta 供 _mount_slot 记 aim_y——ADS 时窗中心过
			# 屏幕中心，HUD 中心红点正落在玻璃窗内（旧裸圆筒+悬浮红点已删）
			# 窗几何（相对镜座挂点 top_y）：底托上沿 24mm 起窗，窗沿 y 24~69mm
			var win_cy := top_y + 0.024 + RD_WIN_H * 0.5   # 窗中心=瞄准线锚点
			var win_z := mid_z - 0.058   # 玻璃面 z（窗变大后略前移，少遮后景）
			if om == null:
				# 导轨适配座：矮盒两层叠出倒角（上层四向缩进），y 0~14mm，随窗加宽
				box.call(Vector3(0.052, 0.007, 0.075), Vector3(0, top_y + 0.0035,
						mid_z - 0.03), dk)
				box.call(Vector3(0.044, 0.007, 0.064), Vector3(0, top_y + 0.0105,
						mid_z - 0.03), dk)
				# 镜体底托：下匣（玻璃下沿插入），y 14~24mm
				box.call(Vector3(0.04, 0.01, 0.064), Vector3(0, top_y + 0.019,
						mid_z - 0.03), dk)
				# 内红点投射器：玻璃后方暗色盒（底托上露头）+ 右侧风偏调节塔
				box.call(Vector3(0.016, 0.012, 0.02), Vector3(0, top_y + 0.026,
						mid_z - 0.032), dk)
				box.call(Vector3(0.008, 0.008, 0.014), Vector3(0.026, top_y + 0.02,
						mid_z - 0.028), dk)
				# 两侧窄边：2.5mm 竖条夹持玻璃左右沿（「无框」仅存的框），比窗顶
				# 矮 2mm——窗顶保持全镜最高（AABB 顶=窗顶的换算前提）
				box.call(Vector3(0.0025, RD_WIN_H - 0.002, 0.008), Vector3(-0.0313,
						win_cy - 0.001, win_z), dk)
				box.call(Vector3(0.0025, RD_WIN_H - 0.002, 0.008), Vector3(0.0313,
						win_cy - 0.001, win_z), dk)
			if detail:
				# qjb201 R1 验收镜框细化（2026-11-02 判「粗糙黑方块+粗黑柱
				# 连体」，在 om==null 门外——写实 glb 镜壳在位时同样生效）：
				# ① 比镜壳大一圈的导轨座板（宽 78/长 96 > glb 壳 69/74，
				# 四缘全露）读「镜体-导轨连接结构」——glb 壳原样坐在轨上
				# 无过渡即「黑方块连体」的主因；② 玻璃窗上/下边框条读
				# 「带框镜体」——上框顶恰压窗顶线不越（AABB 顶=窗顶不变
				# 量保持），下框与玻璃下沿搭接
				box.call(Vector3(0.078, 0.008, 0.096), Vector3(0, top_y + 0.004,
						mid_z - 0.010), dk)
				box.call(Vector3(0.052, 0.007, 0.010), Vector3(0,
						win_cy + RD_WIN_H * 0.5 - 0.0035, win_z), dk)
				box.call(Vector3(0.052, 0.010, 0.012), Vector3(0,
						top_y + 0.0205, win_z), dk)
			# 玻璃窗：单片平玻璃 60×45×2mm，烟青半透单面（见 gl 材质注）——窗顶即 sight top
			# （全镜无任何件高于玻璃）
			box.call(Vector3(RD_WIN_W, RD_WIN_H, 0.002), Vector3(0, win_cy,
					win_z), gl)
			# 内投影红点：5mm 自发光红球嵌在玻璃面中心（窗中心=瞄准线，
			# ADS 后与 HUD 分划点/屏幕准星三点一线），随窗稍放大
			var dot := SphereMesh.new()
			dot.radius = 0.0025
			dot.height = 0.005
			dot.radial_segments = 8
			dot.rings = 4
			dot.material = rd
			var dot_mi := MeshInstance3D.new()
			dot_mi.mesh = dot
			dot_mi.position = Vector3(0, win_cy, win_z)
			parent.add_child(dot_mi)
			# 窗中心 local y 写 meta：_mount_slot 据此记 aim_y（只 reddot 写）
			parent.set_meta("rd_aim_y", win_cy)
		"optic":
			# 3.5× 光学镜：镜身 + 大物镜 + 双固定座
			cyl.call(0.03, 0.15, Vector3(0, top_y + 0.06, mid_z - 0.12), dk)
			cyl.call(0.038, 0.03, Vector3(0, top_y + 0.06, mid_z - 0.21), st)
			box.call(Vector3(0.02, 0.045, 0.03), Vector3(0, top_y + 0.025,
					mid_z - 0.1), dk)
			box.call(Vector3(0.02, 0.045, 0.03), Vector3(0, top_y + 0.025,
					mid_z - 0.17), dk)
		"sniper":
			# 5× 密位镜：长镜身 + 大物镜 + 目镜 + 双固定座
			cyl.call(0.037, 0.2, Vector3(0, top_y + 0.065, mid_z - 0.12), dk)
			cyl.call(0.048, 0.035, Vector3(0, top_y + 0.065, mid_z - 0.23), st)
			cyl.call(0.028, 0.06, Vector3(0, top_y + 0.065, mid_z), st)
			box.call(Vector3(0.02, 0.05, 0.03), Vector3(0, top_y + 0.025,
					mid_z - 0.08), dk)
			box.call(Vector3(0.02, 0.05, 0.03), Vector3(0, top_y + 0.025,
					mid_z - 0.18), dk)
		"thermal":
			# 热成像镜：方形镜体 + 前端传感窗（发光）+ 侧向按键组
			box.call(Vector3(0.075, 0.095, 0.2), Vector3(0, top_y + 0.07,
					mid_z - 0.08), dk)
			box.call(Vector3(0.058, 0.05, 0.018), Vector3(0, top_y + 0.07,
					mid_z - 0.19), gm)
			box.call(Vector3(0.03, 0.05, 0.04), Vector3(0.048, top_y + 0.05,
					mid_z), dk)
		_:
			# 机瞄：前准星片 + 后照门
			box.call(Vector3(0.012, 0.05, 0.012), Vector3(0, top_y + 0.025,
					front_z), dk)
			box.call(Vector3(0.05, 0.022, 0.022), Vector3(0, top_y + 0.03,
					mid_z + 0.08), dk)


## 当前枪的瞄具信息：main 的 scope_provider 优先；未装镜回退枪自带
## builtin_scope（狙击原厂镜）；都没有 = 显式机瞄 iron/1.0——
## 非狙击枪绝不自带倍率（问题①：FOV 与分划只在装了镜时才允许缩放）
func _scope_info_for(gun_id: String) -> Dictionary:
	var sc := {}
	if scope_provider != null and scope_provider.is_valid():
		sc = scope_provider.call(gun_id)
	if sc.is_empty():
		var gi: Dictionary = Guns.gun_by_id(gun_id)
		if gi.has("builtin_scope"):
			sc = gi["builtin_scope"]
	if sc.is_empty():
		sc = {"kind": "iron", "zoom": 1.0}   # 机瞄兜底：无镜无倍率
	return sc


## 子网格在 gun 本地空间的合并包围盒（不依赖是否已入场景树）
func _local_aabb(gun: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi in gun.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var t := Transform3D()
		var p: Node = m
		while p != gun and p != null:
			if p is Node3D:
				t = (p as Node3D).transform * t
			p = p.get_parent()
		var a: AABB = t * m.get_aabb()
		out = a if first else out.merge(a)
		first = false
	return out


## ---------------- 内部：弹匣掉落 / 火花 / 特效节拍 ----------------


## 曳光弹配置（main 建池传入）+ 命中火花对象池（onfoot 同款）
func _setup_fx() -> void:
	if tracers == null:
		return
	tracers.setup(24, Color(1.0, 0.8, 0.4), 4.0, 0.02)
	tracers.on_arrive = _spawn_impact   # 火花等曳光飞到才出
	if tracers.get_parent() == null:
		add_child(tracers)
	var imat := StandardMaterial3D.new()
	imat.albedo_color = Color(1.0, 0.75, 0.3)
	imat.emission_enabled = true
	imat.emission = Color(1.0, 0.6, 0.2)
	imat.emission_energy_multiplier = 3.0
	var imesh := SphereMesh.new()
	imesh.radius = 0.05
	imesh.height = 0.1
	imesh.material = imat
	for i in 6:
		var mi := MeshInstance3D.new()
		mi.mesh = imesh
		mi.visible = false
		add_child(mi)
		_im_pool.append({"mi": mi, "t": 0.0})


func _spawn_impact(p: Vector3) -> void:
	var slot: Dictionary = _im_pool[_im_i]
	_im_i = (_im_i + 1) % _im_pool.size()
	slot["mi"].global_position = p
	slot["mi"].visible = true
	slot["t"] = 0.24


## 旧弹匣脱匣：从枪身弹匣井（手部拔匣的脱离点）转入主世界空间下坠，
## 初速 = 枪前向 0.8 + 向下 0.4。
## 世界空间件去留审计：掉落匣要落地贴地（world.ground_height）并留在战场
## 4s——留主世界（本节点子节点）；起跳点用 holder.to_global 取「主世界坐标」
## （sync_vm 不变量：vm 世界的 to_global 数值=主世界坐标），与动画匣无缝衔接
func _drop_mag() -> void:
	_ensure_falling_mag()
	var g := _cur_gun()
	var mag_pos: Vector3 = MAG_POS
	var mag_size: Vector3 = Vector3(0.055, 0.17, 0.09)
	if not g.is_empty():
		mag_pos = g.get("mag_pos", MAG_POS)
		mag_size = g.get("mag_size", mag_size)
		# 弹匣井下方一点脱手：与世界空间掉落替身衔接手部拔匣动画
		_falling_mag.global_position = (g["holder"] as Node3D).to_global(
				mag_pos + Vector3(0.0, -0.06, 0.0))
	else:
		_falling_mag.global_position = player.cam.to_global(Vector3(0.02, -0.16, -0.3))
	# 相机 -Z = 枪口方向（basis.z 朝身后，取负才是前抛）
	_falling_vel = -player.cam.global_transform.basis.z * 0.8 + Vector3(0, -0.4, 0)
	if not g.is_empty() and bool(g.get("drum_detached", false)):
		# 可拆弹鼓（2026-12-21）：替身换鼓形——鼓轴沿枪身横向（随相机偏航，翻滚读成
		# 「圆盘滚落」），按真实尺寸不缩放；同一颗替身 4s 内可能被下一把枪复用，
		# 所以两个分支都显式写回网格
		_falling_mag.mesh = _drum_fall_mesh()
		_falling_mag.rotation_degrees = Vector3(0.0, player.cam.global_rotation_degrees.y, 90.0)
		_mag_scale = Vector3.ONE
	else:
		_falling_mag.mesh = _falling_box
		# 掉落匣替身按该枪真实弹匣尺寸近似缩放（基准盒 0.055×0.17×0.09）
		_mag_scale = Vector3(mag_size.x / 0.055, mag_size.y / 0.17, mag_size.z / 0.09)
	_falling_mag.scale = _mag_scale
	_falling_mag.visible = true
	_mag_landed = false


## 可拆弹鼓的掉落替身网格：鼓体外形（轮缘外径 0.169 × 厚 0.138，_ar_mag_of 的 size
## 同值）的短圆柱，中灰钢色读「亮轮缘圆盘」；基准盒是主世界米制原值，这里同口径
## 不随枪架缩放
func _drum_fall_mesh() -> CylinderMesh:
	if _drum_fall == null:
		_drum_fall = CylinderMesh.new()
		_drum_fall.top_radius = 0.0845
		_drum_fall.bottom_radius = 0.0845
		_drum_fall.height = 0.138
		_drum_fall.radial_segments = 28
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.46, 0.49, 0.53)
		mat.metallic = 0.35
		mat.roughness = 0.5
		_drum_fall.material = mat
	return _drum_fall


## 可拆弹鼓装配件挂到动画匣节点下（_mount_slot 的 drum_detached 分支，2026-12-21）：
## 装配件由 AR_LIB.ash12_drum_detached 按容器 mag_ash12 局部坐标建（只有鼓体），
## 先照整枪同款 merge_unibody 合成单网格（材质克隆关深度测试——vm 世界契约一致），
## 再算挂载变换——容器局部点 c 的枪架局部 = (c + ASH12_MAG_POS + Δ)×GUN_SCALE
## （枪身根缩放 GUN_SCALE、子件出厂平移 Δ），动画匣节点静置在「表值 pos +
## Δ×GUN_SCALE」，两者相减 Δ 抵消：装配件位置 = ASH12_MAG_POS×GUN_SCALE − 表值
## pos，缩放 GUN_SCALE。回归锁「装配件相对枪身根的包围盒 == 静态工厂烤进枪身的
## 弹鼓」。之后 update() 里的 mag.visible / mag.position 照旧驱动：0.25~0.55 隐去
## （世界空间掉鼓形替身）、0.55~0.85 自下滑入归位、换弹手沿 mag.to_global 链跟随
func _attach_drum_assy(mag: MeshInstance3D, mag_base: Vector3) -> void:
	var assy: Node3D = AR_LIB.ash12_drum_detached(_ar_mats())
	GUN_LIB.merge_unibody(assy)
	assy.transform = Transform3D(Basis.from_scale(Vector3.ONE * GUN_SCALE),
			AR_LIB.ASH12_MAG_POS * GUN_SCALE - mag_base)
	mag.add_child(assy)
	mag.mesh = null   # 通用动画匣方块退场（节点留作换弹手锚 + 动画驱动件）


## 掉落弹匣替身：queue_free 后惰性重建（每次换弹一颗，不常驻浪费）
func _ensure_falling_mag() -> void:
	if _falling_mag != null:
		return
	var box := BoxMesh.new()
	box.size = Vector3(0.055, 0.17, 0.09)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.18, 0.22)
	box.material = mat
	_falling_box = box
	_falling_mag = MeshInstance3D.new()
	_falling_mag.mesh = box
	_falling_mag.visible = false
	# 层 2 位保留（29f+ 回归口径一致）：补光已随枪迁入 vm 世界、照不到主世
	# 界的它，落地后由主世界日光/ambient/枪口闪光镜像灯（flash_env）照明
	_falling_mag.layers |= 1 << 1
	add_child(_falling_mag)


## 换弹手部替身：暗色战术手套低模（护腕 + 掌 + 四指各两节 + 拇指两节，
## BoxMesh 拼装），挂 vm 相机下与枪架同级同世界；材质关深度测试同枪模；
## 懒重建（同掉落弹匣思路），仅换弹期间可见
func _ensure_hand() -> void:
	if _hand != null or player == null or player.vm_cam == null:
		return
	_hand = _build_hand()
	player.vm_cam.add_child(_hand)


func _ensure_idle_hands() -> void:
	if _idle_hands != null or player == null or player.vm_cam == null:
		return
	_idle_hands = Node3D.new()
	_idle_hands.name = "idle_hands"
	player.vm_cam.add_child(_idle_hands)
	var left := _build_hand()
	left.name = "support_hand"
	left.scale = Vector3.ONE * IDLE_HAND_SCALE
	left.visible = true
	_idle_hands.add_child(left)
	var right := _build_hand()
	right.name = "trigger_hand"
	right.scale = Vector3.ONE * IDLE_HAND_SCALE
	right.visible = true
	_idle_hands.add_child(right)
	# 前臂用低面数圆柱补出袖口和腕部，材质沿用同一套哑光战术布料。
	var sleeve_mat := StandardMaterial3D.new()
	sleeve_mat.albedo_color = Color(0.12, 0.14, 0.15)
	sleeve_mat.roughness = 0.9
	sleeve_mat.no_depth_test = true
	sleeve_mat.render_priority = 8
	var sleeve_rib_mat := StandardMaterial3D.new()
	sleeve_rib_mat.albedo_color = Color(0.055, 0.065, 0.07)
	sleeve_rib_mat.roughness = 0.96
	sleeve_rib_mat.no_depth_test = true
	sleeve_rib_mat.render_priority = 9
	for spec in [["left_sleeve", IDLE_SLEEVE_HIP_L], ["right_sleeve", IDLE_SLEEVE_HIP_R]]:
		var bm := CapsuleMesh.new()
		bm.radius = 0.052
		bm.height = 0.38
		bm.radial_segments = 8
		bm.rings = 3
		bm.material = sleeve_mat
		var mi := MeshInstance3D.new()
		mi.name = str(spec[0])
		mi.mesh = bm
		mi.position = spec[1]
		mi.rotation_degrees = Vector3(0, 0,
				-18 if str(spec[0]).begins_with("left") else 18)
		mi.layers |= 1 << 1
		_idle_hands.add_child(mi)
		var rib := MeshInstance3D.new()
		rib.name = "%s_cuff" % str(spec[0])
		var rib_mesh := CylinderMesh.new()
		rib_mesh.top_radius = 0.060
		rib_mesh.bottom_radius = 0.060
		rib_mesh.height = 0.045
		rib_mesh.radial_segments = 10
		rib_mesh.material = sleeve_rib_mat
		rib.mesh = rib_mesh
		rib.position = Vector3(spec[1]) + Vector3(0.0, -0.17, 0.0)
		rib.rotation_degrees = mi.rotation_degrees
		rib.layers |= 1 << 1
		_idle_hands.add_child(rib)


func _update_idle_hands(holder: Node3D) -> void:
	_ensure_idle_hands()
	if _idle_hands == null:
		return
	var show: bool = cur_id != "knife" and holder.visible and reloading <= 0.0 \
			and _inspect_t <= 0.0 and player != null and not player.dead
	_idle_hands.visible = show
	if not show:
		return
	var k := clampf(_ads, 0.0, 1.0)
	var left := _idle_hands.get_node_or_null("support_hand") as Node3D
	var right := _idle_hands.get_node_or_null("trigger_hand") as Node3D
	var sleeve_l := _idle_hands.get_node_or_null("left_sleeve") as Node3D
	var sleeve_r := _idle_hands.get_node_or_null("right_sleeve") as Node3D
	var cuff_l := _idle_hands.get_node_or_null("left_sleeve_cuff") as Node3D
	var cuff_r := _idle_hands.get_node_or_null("right_sleeve_cuff") as Node3D
	if left != null:
		left.position = IDLE_HAND_HIP_L.lerp(IDLE_HAND_ADS_L, k)
	if right != null:
		right.position = IDLE_HAND_HIP_R.lerp(IDLE_HAND_ADS_R, k)
	if sleeve_l != null:
		sleeve_l.position = IDLE_SLEEVE_HIP_L.lerp(IDLE_SLEEVE_ADS_L, k)
	if sleeve_r != null:
		sleeve_r.position = IDLE_SLEEVE_HIP_R.lerp(IDLE_SLEEVE_ADS_R, k)
	if cuff_l != null:
		cuff_l.position = sleeve_l.position + Vector3(0.0, -0.17, 0.0)
	if cuff_r != null:
		cuff_r.position = sleeve_r.position + Vector3(0.0, -0.17, 0.0)


## 手套构造（不入树、默认隐身）：圆角分段战术手套。掌背、腕口、四指两节、
## 拇指、指关节护板和掌心防滑片分别成形，避免旧版 BoxMesh 拼装的玩具手感。
func _build_hand() -> Node3D:
	var hand := Node3D.new()
	var glove := StandardMaterial3D.new()
	glove.albedo_color = Color(0.075, 0.085, 0.095)
	glove.roughness = 0.72
	glove.metallic = 0.02
	glove.no_depth_test = true
	glove.render_priority = 10
	glove.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cuff := StandardMaterial3D.new()
	cuff.albedo_color = Color(0.035, 0.045, 0.052)
	cuff.roughness = 0.92
	cuff.no_depth_test = true
	cuff.render_priority = 10
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color(0.025, 0.03, 0.034)
	rubber.roughness = 0.98
	rubber.no_depth_test = true
	rubber.render_priority = 11
	var add_capsule := func(nm: String, radius: float, height: float,
			pos: Vector3, rot_deg: Vector3, mat: Material) -> MeshInstance3D:
		var cm := CapsuleMesh.new()
		cm.radius = radius
		cm.height = height
		cm.radial_segments = 10
		cm.rings = 4
		cm.material = mat
		var mi := MeshInstance3D.new()
		mi.name = nm
		mi.mesh = cm
		mi.position = pos
		mi.rotation_degrees = rot_deg
		mi.layers |= 1 << 1
		hand.add_child(mi)
		return mi
	# 手部局部坐标：手腕在 +Z，四指朝 -Z，拇指从 +X 侧包住握把。
	# 这套形状同时服务常驻持枪、换弹和拉机柄动画。
	add_capsule.call("wrist", 0.031, 0.095, Vector3(0, 0.0, 0.088),
			Vector3.ZERO, cuff)
	add_capsule.call("cuff_rib", 0.038, 0.018, Vector3(0, 0.0, 0.132),
			Vector3.ZERO, rubber)
	add_capsule.call("palm", 0.042, 0.086, Vector3(0, -0.002, 0.025),
			Vector3(90, 0, 0), glove)
	add_capsule.call("palm_guard", 0.028, 0.054, Vector3(0, -0.030, 0.005),
			Vector3(90, 0, 0), rubber)
	# 四指：近节略粗，末节收细并向掌心弯曲，形成真实的指骨节奏。
	var fingers: Array = [[0.027, 0.043, 0.03], [0.009, 0.045, 0.032],
			[-0.009, 0.042, 0.03], [-0.027, 0.034, 0.026]]
	var fi := 0
	for f in fingers:
		var fx: float = float(f[0])
		var l1: float = float(f[1])
		var l2: float = float(f[2])
		var bend := 8.0 + float(fi) * 2.5
		add_capsule.call("finger_%d_prox" % fi, 0.0105, l1,
				Vector3(fx, 0.002, -0.040 - l1 * 0.5), Vector3(bend, 0, 0), glove)
		add_capsule.call("finger_%d_dist" % fi, 0.0085, l2,
				Vector3(fx, 0.010, -0.042 - l1 - l2 * 0.5),
				Vector3(30.0 + bend, 0, 0), glove)
		# 每根手指根部留一条深色关节缝，近距离看不会糊成一整块。
		add_capsule.call("finger_%d_knuckle" % fi, 0.0115, 0.009,
				Vector3(fx, 0.014, -0.037), Vector3(90, 0, 0), rubber)
		fi += 1
	# 拇指两节从掌侧斜向前包扣握把，末端带一块防滑护片。
	add_capsule.call("thumb_base", 0.012, 0.043, Vector3(0.040, 0.006, -0.018),
			Vector3(0, 28, 12), glove)
	add_capsule.call("thumb_tip", 0.010, 0.031, Vector3(0.026, 0.014, -0.060),
			Vector3(0, 52, 20), glove)
	add_capsule.call("thumb_guard", 0.013, 0.022, Vector3(0.047, -0.004, -0.021),
			Vector3(0, 30, 12), rubber)
	hand.visible = false
	return hand


func _hide_hand() -> void:
	if _hand != null:
		_hand.visible = false



## 换弹手部动画：按换弹进度 prog 分五段插值（照 _reload_off/_reload_rot 的
## 关键帧模式，不引入新状态机）。锚点取枪上弹匣节点（to_global 转世界坐标，
## 位移偏移为枪架局部），枪体换弹下探/倾斜时手自动跟随；
## ≥3× 开镜到位藏枪时手同步隐藏（不悬空）
func _update_reload_hand(prog: float) -> void:
	_ensure_hand()
	if _hand == null:
		return
	var g := _cur_gun()
	if g.is_empty():
		_hide_hand()
		return
	var holder: Node3D = g["holder"]
	if not holder.visible:
		_hide_hand()
		return
	var mag: MeshInstance3D = g["mag"]
	var hand_off: Vector3
	var hand_rot: Vector3
	if prog < HAND_GRIP_T:
		# 入画：从画面右下伸向弹匣（0.15 前保持隐藏，只在画面外摆位）
		var k := clampf((prog - HAND_IN_T) / (HAND_GRIP_T - HAND_IN_T), 0.0, 1.0)
		hand_off = HAND_ENTRY_OFF.lerp(HAND_GRIP_OFF, k)
		hand_rot = Vector3(8.0, -10.0, 6.0).lerp(Vector3(2.0, 0.0, 2.0), k)
	elif prog < HAND_OUT_T:
		# 握匣下拉拔出：跟旧匣一起向下抽（旧匣 0.25 起转世界空间坠地），
		# 末段手腕外翻甩开
		var k := clampf((prog - HAND_GRIP_T) / (HAND_OUT_T - HAND_GRIP_T), 0.0, 1.0)
		hand_off = HAND_GRIP_OFF.lerp(HAND_PULL_OFF, k)
		hand_rot = Vector3(2.0, 0.0, 2.0).lerp(Vector3(-14.0, 0.0, -12.0), k)
	elif prog < HAND_NEW_T:
		# 弃旧取新：从画面下方把新匣托举上抬到弹匣井正下（与新匣滑入同步）
		var k := clampf((prog - HAND_OUT_T) / (HAND_NEW_T - HAND_OUT_T), 0.0, 1.0)
		hand_off = HAND_PULL_OFF.lerp(HAND_HOLD_OFF, k)
		hand_rot = Vector3(-14.0, 0.0, -12.0).lerp(Vector3(4.0, 0.0, 2.0), k)
	elif prog < HAND_SEAT_T:
		# 对准弹匣井插入拍合：掌心贴匣底跟压到位
		var k := clampf((prog - HAND_NEW_T) / (HAND_SEAT_T - HAND_NEW_T), 0.0, 1.0)
		hand_off = HAND_HOLD_OFF.lerp(HAND_GRIP_OFF + Vector3(0.0, -0.015, 0.01), k)
		hand_rot = Vector3(4.0, 0.0, 2.0)
	else:
		# 离场回位：向下收回画面外（0.97 提前隐手，先于换弹结束）
		var k := clampf((prog - HAND_SEAT_T) / (HAND_HIDE_T - HAND_SEAT_T), 0.0, 1.0)
		hand_off = (HAND_GRIP_OFF + Vector3(0.0, -0.015, 0.01)).lerp(HAND_ENTRY_OFF, k)
		hand_rot = Vector3(4.0, 0.0, 2.0).lerp(Vector3(8.0, -10.0, 6.0), k)
	_hand.visible = prog >= HAND_IN_T and prog < HAND_HIDE_T
	_hand.global_position = mag.to_global(hand_off)
	_hand.rotation_degrees = hand_rot


## —— 手拉尾翼互动段（2026-11-27 检视两段式后段）——
## 拉翼手替身：复用 _build_hand 构造的第二实例（同一双深灰战术手套——考证
## 清单11「检视与换弹共用同一双手」；同一局同模型），挂 vm 相机独立路径驱
## 动，不进换弹手锚（_hand）状态机——懒建同 _ensure_hand 先例
func _ensure_wing_hand() -> void:
	if _wing_hand != null or player == null or player.vm_cam == null:
		return
	_wing_hand = _build_hand()
	_wing_hand.scale = Vector3.ONE * WHAND_SCALE   # 近距缩放（WHAND_SCALE 注）
	player.vm_cam.add_child(_wing_hand)


func _hide_wing_hand() -> void:
	if _wing_hand != null:
		_wing_hand.visible = false


## 尾翼段逐帧驱动（_tick_fx 检视引擎块内调，仅普通检视引擎段演完后）：
## wing_t=尾翼段已进行秒。编排（考证见 WING_* 常量区头注；拉拽节奏为推断
## 档——帖内两段检视 GIF 均不含拉翼帧）：
##   手入场（0~IN_T，从握把右上方越枪身伸向枪尾尾翼）→ 拉1 下压（快拉
##   0.18s，手/翼 kinematic 跟随到 WING_PULL_DEG）→ 弹簧欠阻尼回弹晃停
##   （慢回，ζ≈0.34 过冲 ~3.4° 再晃 2~3 次衰减——晃动次数物理推断档）
##   → 拉2 同构 → 手离场（翼上沿→枪身上方→握把下收回，GIF1 f63-f66 回
##   位路径）→ 隐手；拉拽下压全程注入 _engine_jolt（边沿起表、下压段持续
##   续注防衰减——活塞高频抖+尾翼喷气锥爆亮+灯组增亮=「每一次拉动引擎在
##   回应」的视觉载体，喷气可见窗=整个快拉+松手尾窗）+ 高音档声浪一声
##   （play_engine 走轮换池不掐检视点火音；音高 1.3 推断档）
func _tick_wing_pull(dt: float, wing_t: float) -> void:
	var pulls := 0
	if wing_t >= WING_P2_T:
		pulls = 2
	elif wing_t >= WING_IN_T:
		pulls = 1
	if pulls > _wing_pulls_done:
		_wing_pulls_done = pulls
		_engine_jolt = maxf(_engine_jolt, WING_JOLT)
		if audio != null and audio.has_method("play_engine"):
			audio.play_engine(1.3)
	# 翼面目标角：下压段 kinematic 直达（probe 取帧门稳定），松手边沿给回
	# 弹初速转弹簧自由衰减
	var pull_k := -1.0
	if _wing_pulls_done >= 2 and wing_t < WING_P2_END_T:
		pull_k = clampf((wing_t - WING_P2_T) / (WING_P2_END_T - WING_P2_T),
				0.0, 1.0)
	elif _wing_pulls_done >= 1 and wing_t < WING_P1_END_T:
		pull_k = clampf((wing_t - WING_IN_T) / (WING_P1_END_T - WING_IN_T),
				0.0, 1.0)
	var in_pull := pull_k >= 0.0
	if in_pull:
		var sk: float = pull_k * pull_k * (3.0 - 2.0 * pull_k)
		_wing_ang = WING_PULL_DEG * sk
		_wing_vel = 0.0
		# 喷气可见窗口拉长（第 1 轮验收：拉拽峰值帧枪身两侧喷气不可读——
		# 边沿注入 0.9 按 ENGINE_JOLT_DECAY 6.5/s 在 ~0.14s 内衰减归零，
		# probe 采帧时只剩 rpm 底噪 2.4 档读不出「喷涌」；改下压全程持续
		# 注入：喷气锥爆亮（jet_e 顶到 5.0）贯穿整个快拉 0.18s+松手后
		# ~0.14s 尾窗，回弹谷帧 jolt 已归零——两帧亮/熄对照可辨）
		_engine_jolt = maxf(_engine_jolt, WING_JOLT)
	else:
		if _wing_prev_pull:
			_wing_vel = WING_RELEASE_VEL   # 松手瞬间快回初速
		_wing_vel += (0.0 - _wing_ang) * WING_STIFF * dt \
				- _wing_vel * WING_DAMP * dt
		_wing_ang += _wing_vel * dt
		_wing_ang = clampf(_wing_ang, -WING_PULL_DEG * 0.6,
				WING_PULL_DEG * 1.2)   # 弹簧限幅防过冲穿模
	_wing_prev_pull = in_pull
	if _wing_node != null and is_instance_valid(_wing_node):
		_wing_node.rotation_degrees.x = _wing_ang
	# 手位姿五段插值（wing 节点局部锚 to_global——跟随枪体摆位/翼枢轴变换；
	# 键帧模式照 _update_reload_hand 先例，不引入新状态机）
	var hand_off: Vector3
	var hand_rot: Vector3
	if wing_t < WING_IN_T:
		var k := clampf(wing_t / WING_IN_T, 0.0, 1.0)
		hand_off = WHAND_ENTRY_OFF.lerp(WHAND_GRIP_OFF, k)
		hand_rot = WHAND_ENTRY_ROT.lerp(WHAND_GRIP_ROT, k)
	elif wing_t < WING_P1_END_T:
		var k := clampf((wing_t - WING_IN_T) / (WING_P1_END_T - WING_IN_T),
				0.0, 1.0)
		hand_off = WHAND_GRIP_OFF.lerp(WHAND_PULL_OFF, k)
		hand_rot = WHAND_GRIP_ROT.lerp(WHAND_PULL_ROT, k)
	elif wing_t < WING_P2_T:
		var k := clampf((wing_t - WING_P1_END_T) / (WING_P2_T - WING_P1_END_T),
				0.0, 1.0)
		hand_off = WHAND_PULL_OFF.lerp(WHAND_GRIP_OFF, k)
		hand_rot = WHAND_PULL_ROT.lerp(WHAND_GRIP_ROT, k)
	elif wing_t < WING_P2_END_T:
		var k := clampf((wing_t - WING_P2_T) / (WING_P2_END_T - WING_P2_T),
				0.0, 1.0)
		hand_off = WHAND_GRIP_OFF.lerp(WHAND_PULL_OFF, k)
		hand_rot = WHAND_GRIP_ROT.lerp(WHAND_PULL_ROT, k)
	elif wing_t < WING_OUT_T:
		var k := clampf((wing_t - WING_P2_END_T) / (WING_OUT_T - WING_P2_END_T),
				0.0, 1.0)
		hand_off = WHAND_PULL_OFF.lerp(WHAND_GRIP_OFF, k)
		hand_rot = WHAND_PULL_ROT.lerp(WHAND_GRIP_ROT, k)
	elif wing_t < WING_HIDE_T:
		# 离场两跳：前 60% 翼上沿→枪身上方（OVER），后 40% 越身→握把下收
		# 回（EXIT 画面外）——「松翼沿枪身上方收回」考证路径
		var k := clampf((wing_t - WING_OUT_T) / (WING_HIDE_T - WING_OUT_T),
				0.0, 1.0)
		if k < 0.6:
			var k1: float = k / 0.6
			k1 = k1 * k1 * (3.0 - 2.0 * k1)
			hand_off = WHAND_GRIP_OFF.lerp(WHAND_OVER_OFF, k1)
			hand_rot = WHAND_GRIP_ROT.lerp(WHAND_OVER_ROT, k1)
		else:
			var k2: float = (k - 0.6) / 0.4
			hand_off = WHAND_OVER_OFF.lerp(WHAND_EXIT_OFF, k2)
			hand_rot = WHAND_OVER_ROT.lerp(WHAND_EXIT_ROT, k2)
	else:
		_hide_wing_hand()
		return
	_ensure_wing_hand()
	if _wing_hand == null:
		return
	_wing_hand.visible = true
	_wing_hand.global_position = _wing_node.to_global(hand_off) \
			if _wing_node != null and is_instance_valid(_wing_node) \
			else _wing_hand.global_position
	_wing_hand.rotation_degrees = hand_rot


func _tick_fx(dt: float) -> void:
	if tracers != null:
		tracers.tick(dt)
	for s in _im_pool:
		if float(s["t"]) > 0.0:
			s["t"] = float(s["t"]) - dt
			if float(s["t"]) <= 0.0:
				s["mi"].visible = false
	# 弹链供弹（2026-11-03 弹链滑动 / 2026-11-08 弧形铺满重做）：每发
	# 目标 +1 链距，off 匀速沿弧推进；走满整弧时铺满等距链节位置恒等 →
	# 双双回绕不可见 = 连续供弹
	if _belt_slide != null and _belt_target > _belt_off + 0.0005 \
			and _belt_len > 0.0:
		_belt_off = move_toward(_belt_off, _belt_target,
				BELT_FEED_SPEED * dt)
		if _belt_off >= _belt_len - 0.0005 and _belt_target >= _belt_len - 0.0005:
			_belt_off -= _belt_len
			_belt_target -= _belt_len
		var cnt := _belt_slide.get_child_count()
		var span := _belt_len / maxf(float(cnt), 1.0)
		for j in cnt:
			var mi_b: MeshInstance3D = _belt_slide.get_child(j)
			mi_b.position = _belt_point_at(fposmod(
					_belt_off + (float(j) + 0.5) * span, _belt_len))
	# 抛壳（狙击）：栓机循环倒计时走完 → 出壳；壳体伪重力+自旋+缩隐回收
	if _eject_t > 0.0:
		_eject_t -= dt
		if _eject_t <= 0.0:
			_eject_t = -1.0
			_spawn_casing()
	for e in _eject_pool:
		if float(e["t"]) > 0.0:
			e["t"] = float(e["t"]) - dt
			var mi_e: MeshInstance3D = e["mi"]
			if float(e["t"]) <= 0.0:
				mi_e.visible = false
				continue
			var vel: Vector3 = e["vel"]
			vel.y -= 5.5 * dt
			e["vel"] = vel
			mi_e.global_position += vel * dt
			mi_e.rotation_degrees += (e["spin"] as Vector3) * dt
			if float(e["t"]) < 0.3:
				mi_e.scale = Vector3.ONE * maxf(float(e["t"]) / 0.3, 0.01)
	# 掉落弹匣：重力下坠 + 前抛 + 旋转，落地贴地停住，4s 后缩隐并回收
	if _falling_mag != null and _falling_mag.visible:
		if not _mag_landed:
			_falling_vel.y -= 9.8 * dt
			_falling_mag.position += _falling_vel * dt
			_falling_mag.rotation_degrees.z += 140.0 * dt
			if world != null:
				var gy: float = float(world.ground_height(
						_falling_mag.global_position.x,
						_falling_mag.global_position.z))
				if _falling_mag.global_position.y <= gy + 0.05:
					_falling_mag.global_position.y = gy + 0.05
					_mag_landed = true
					_mag_rest_t = MAG_REST_T
		else:
			_mag_rest_t -= dt
			if _mag_rest_t < 0.5:
				# 渐隐：末 0.5s 缩小到消失（材质不动，免引透明管线；
				# 乘 _mag_scale 保持该枪弹匣长宽比，不闪变通用盒）
				var k := clampf(_mag_rest_t / 0.5, 0.0, 1.0)
				_falling_mag.scale = _mag_scale * maxf(k, 0.01)
			if _mag_rest_t <= 0.0:
				_falling_mag.queue_free()
				_falling_mag = null
				_mag_landed = false
				_falling = false
	# 手部兜底：非换弹帧（死亡/切枪/进场重置）强制隐藏，防手套悬空残留
	if _hand != null and _hand.visible:
		if reloading <= 0.0 or player == null or player.dead:
			_hand.visible = false
	# 引擎组动画（2026-11-20 极光魅影皮肤专属；第 1 轮验收加长演出重做）：
	# 普通检视 rpm 包络（怠速 0.15 → 0.6s 升满 → 末 0.5s 回落）驱动直列四缸
	# 活塞 sin 往复（1&4 同相 / 2&3 反相——1-3-4-2 点火序曲轴配对）与流光/
	# 点火灯组；空仓特殊检视分支（ammo=0 触发）：增压拉满（0→BLOW_PH 拉满
	# 档）→ 爆缸（jolt 尖峰+警示灯闪+熄火+爆缸音）→ 尾排喷火（FLAME_END_PH
	# 收熄）。开火颤动（_engine_jolt）叠加出点火感+尾翼喷气脉冲。引用链照
	# _belt_slide：_equip 唯一刷新点，本块只消费。is_queued_for_deletion 守卫
	# （第 2 轮门禁修复）：重挂当帧旧引擎已排队待删，材质写入留给删除后的
	# 新引擎，不给将亡材质留 pending RS 更新
	if _engine != null and is_instance_valid(_engine) \
			and not _engine.is_queued_for_deletion():
		var idur := _inspect_dur()
		var wtot := _wing_extra()   # 尾翼段秒数（空仓分支 0——时基即退化旧公式）
		var insp := _inspect_t > 0.0
		# 引擎段进度（2026-11-27 追加尾翼段后仍按引擎段时基：_inspect_t 扣掉
		# 尾翼段秒数——引擎段 rpm 包络/活塞/点火灯/喷气/爆缸/喷火逐帧零改动，
		# 尾翼段 _inspect_t<wtot 时 eng_t≤0 → ph 定格 1.0=引擎段结束态）
		var ph := clampf(1.0 - (_inspect_t - wtot) / maxf(idur, 0.01), 0.0, 1.0)
		var env := 0.0
		if insp and _inspect_empty:
			if ph < BLOW_PH:   # 机械增压拉满（比普通档起步更狠）
				env = 0.35 + 1.0 * (ph / BLOW_PH)
			else:
				if not _blown:   # 爆缸事件（一次）：尖峰颤动+爆缸音
					_blown = true
					_engine_jolt = 2.4
					if audio != null and audio.has_method("play_blow"):
						audio.play_blow()
				env = maxf(0.0, 0.5 - (ph - BLOW_PH) * 2.4) * 0.3   # 熄火档
		elif insp:
			var rise := clampf((idur - _inspect_t + wtot) / 0.6, 0.0, 1.0)
			env = (0.15 + 0.85 * rise) * clampf(_inspect_t / 0.5, 0.0, 1.0)
		_engine_rpm += (env - _engine_rpm) * minf(1.0, dt * 8.0)
		_engine_jolt = maxf(0.0, _engine_jolt - dt * ENGINE_JOLT_DECAY)
		_engine_phase += dt * TAU * ENGINE_RPM_HZ \
				* clampf(_engine_rpm + _engine_jolt * 0.30, 0.0, 1.35)
		# 活塞×2：左右水平往复（全行程 ±stroke/2 三帧可辨），点火相位读
		# meta（px0/phase/side 挂 meta，只写 x 不动 y/z），颤动叠加高频小抖
		var amp: float = float(ENGINE_PARTS.get(cur_id, {}).get("stroke",
				0.013)) * 0.5
		for pi_c in _pistons.size():
			var pn: MeshInstance3D = _pistons[pi_c]
			if pn == null or not is_instance_valid(pn):
				continue
			var side: float = float(pn.get_meta("side", 1.0))
			pn.position.x = float(pn.get_meta("px0")) + side * amp \
					* sin(_engine_phase + float(pn.get_meta("phase"))) \
					+ side * (0.0013 + 0.0004 * float(pi_c % 2)) * _engine_jolt \
					* sin(_engine_phase * 3.7 + float(pi_c))
		for fx_v in _engine_fx:
			var fxm: StandardMaterial3D = fx_v["m"]
			if bool(fx_v["fire"]):
				fxm.emission_energy_multiplier = float(fx_v["base"]) \
						* clampf(2.6 * _engine_rpm + 3.0 * _engine_jolt, 0.0, 3.0)
			else:
				fxm.emission_energy_multiplier = float(fx_v["base"]) \
						* (1.0 + 0.9 * _engine_rpm + 1.6 * _engine_jolt)
		# —— 演出件驱动（钥匙卡/流光扫过/尾翼喷气/爆缸灯/尾排喷火）——
		if _insp_card != null and is_instance_valid(_insp_card):
			var c_win := Vector2(0.06, 0.30) if _inspect_empty \
					else INSP_CARD_WIN
			_insp_card.visible = insp and ph >= c_win.x and ph <= c_win.y
		var sweep_on := insp and not _inspect_empty \
				and ph >= INSP_SWEEP_WIN.x and ph <= INSP_SWEEP_WIN.y
		if not _sweep_nodes.is_empty():
			# 彗星段沿车体（机匣段 z -0.26..0.075）往复跑，头亮尾淡
			var u := fposmod((ph - INSP_SWEEP_WIN.x) * 2.4, 1.0)
			var zc := lerpf(-0.26, 0.075, u)
			for sj in _sweep_nodes.size():
				var sn: MeshInstance3D = _sweep_nodes[sj]
				if sn == null or not is_instance_valid(sn):
					continue
				sn.visible = sweep_on
				sn.position.z = zc - 0.045 * float(sj % 3)
			var sweep_e := [5.5, 2.6, 1.2]
			for sm_j in mini(_sweep_mats.size(), 3):
				(_sweep_mats[sm_j] as StandardMaterial3D) \
						.emission_energy_multiplier = \
						float(sweep_e[sm_j]) if sweep_on else 0.0
		var jet_e := clampf(2.4 * _engine_rpm + 5.0 * _engine_jolt, 0.0, 5.0)
		if _jet_m != null and is_instance_valid(_jet_m):
			_jet_m.emission_energy_multiplier = jet_e
		# 拖尾雾锥能量同源低一档（第 2 轮验收：核心亮+外雾淡的弥漫分层）
		if _jet_trail_m != null and is_instance_valid(_jet_trail_m):
			_jet_trail_m.emission_energy_multiplier = jet_e * 0.8
		for jn_c in _jet_nodes.size():
			var jn: MeshInstance3D = _jet_nodes[jn_c]
			if jn == null or not is_instance_valid(jn):
				continue
			jn.visible = jet_e > 0.05
		if _blow_m != null and is_instance_valid(_blow_m):
			_blow_m.emission_energy_multiplier = \
					clampf(_engine_jolt * 2.6 - 1.2, 0.0, 6.0) if _blown else 0.0
		if _exh_flame != null and is_instance_valid(_exh_flame):
			var flame_on := insp and _inspect_empty and _blown \
					and ph <= FLAME_END_PH
			_exh_flame.visible = flame_on
			if flame_on:
				var ft := float(Time.get_ticks_msec()) * 0.001
				var flick := 0.8 + 0.2 * sin(ft * 31.0) + 0.1 * sin(ft * 67.0)
				for fm_j in _flame_mats.size():
					(_flame_mats[fm_j] as StandardMaterial3D) \
							.emission_energy_multiplier = \
							(5.5 - 2.2 * float(fm_j)) * flick
				_exh_flame.scale = Vector3(1.0, 1.0, 0.85 + 0.3 * flick)
		# —— 尾翼段驱动（2026-11-27 手拉两下尾翼互动段）：普通检视引擎段演完
		#    （_inspect_t 扣到 ≤ 尾翼段秒数）后入场——空仓分支无此段（_wing_extra
		#    归 0，wing_t 永负不进）；_wing_node 悬空（他枪/未装配）同守卫
		if insp and not _inspect_empty and _wing_node != null \
				and is_instance_valid(_wing_node):
			var wing_t := wtot - _inspect_t
			if wing_t >= 0.0:
				_tick_wing_pull(dt, minf(wing_t, wtot))
	# 尾翼段收尾兜底（照上方 _hand 兜底块同款）：检视断/结束 → 翼角回位+
	# 拉拽态清零+手隐；换弹打断帧（reloading>0）手一并收（翼角随 _inspect_t=0
	# 回位）——打断链（开火/换弹/切枪/ADS）只清 _inspect_t，状态复位全在此
	if _wing_node != null and is_instance_valid(_wing_node):
		if _inspect_t <= 0.0:
			_wing_node.rotation_degrees.x = 0.0
			_wing_ang = 0.0
			_wing_vel = 0.0
			_wing_prev_pull = false
			_wing_pulls_done = 0
	if _wing_hand != null and _wing_hand.visible:
		if _inspect_t <= 0.0 or reloading > 0.0 or player == null \
				or player.dead:
			_wing_hand.visible = false
	_inspect_t = maxf(0.0, _inspect_t - dt)

## ================= 枪匠·七枪程序化模型（原独立文件并入） =================
## 原并行交付为 hd_gun_smg.gd / hd_gun_ar.gd 两份独立脚本，但回归门槛的执行
## 快照只携带 git 跟踪文件——未跟踪新文件在门槛侧不存在，class_name 全局名
## （要等编辑器重扫类缓存）与 preload 路径引用都会编译失败（两次 420s 挂起的
## 根因）。并入本文件（git 已跟踪）后：零新文件、零全局名依赖、零类缓存依赖。
## 导出契约不变：has/build/mag_of/scope_anchor 四函数语义与签名逐字保留，
## 仅加 _smg_/_ar_ 前缀防与旧五枪装配链重名。几何/材质数值未动一字。
## 高模工具库（倒角盒/螺纹枪管/圆护木/环件/握把/弧匣）：路径 preload 引用，
## 不走裸全局名（新文件 + class_name 全局名曾两次挂门槛——见本段头注释）；
## 材质走传参注入，_smg_mats 工厂仍是唯一材质出处。
## 步枪册三枪（m4a1/akm/scarh）高模几何体在 hd_gun_ar.gd（AR_LIB 路径
## preload，_ar_build 签名逐字不变只转发）——同 hd_gunlib 先例：新文件必须
## 随收尾提交入库，否则门槛快照 preload 会失(FILE)
const GUN_LIB := preload("res://scripts/hd_gunlib.gd")
const AR_LIB := preload("res://scripts/hd_gun_ar.gd")
const LMG_LIB := preload("res://scripts/hd_gun_lmg.gd")   # 机枪册几何体（同 AR_LIB 先例：新文件必须随收尾提交入库）

## 持枪对齐（2026-10 用户反馈「每把枪拿起来都不对齐，只有 MK4 对」）：各枪匠
## 建模时握把顶锚（GUN_LIB.grip 的 pos，枪身局部）落点五花八门——z 从 -0.044
## （MP5）到 +0.130（汤姆逊）散布 17cm，而枪架锚 GUN_HIP_POS 全枪册共用，
## 握把离锚点越远枪在手里的前后/高低错位越大。修法：_build_gun_visual 出厂时
## 把枪身全部子节点平移 Δ，让每把枪的握把顶锚统一落到 MK4 基准
## (0, -0.022, -0.0018)（用户认可的唯一样板，故 mk4 条目为零向量）。
## Δ = 基准 − 各枪握把顶锚（枪身局部；各枪匠工厂原坐标零改动）。
## 枪架局部消费的三处锚随动（×GUN_SCALE 换算）：_mount_slot 弹匣锚 /
## 枪口火光与曳光（MUZZLE_OFF → 每槽 muzzle_off）/ 红点镜 aim_y（枪身局部
## 直接加 Δy）。AABB（_local_aabb 量子节点）自动含 Δ，ADS 摆位自洽。
const HOLD_DELTA := {
	"mk4": Vector3.ZERO,
	"mp5": Vector3(0, -0.0028, 0.0421),
	"p90": Vector3(0, 0.0274, -0.0464),
	"uzi": Vector3(0, 0.0023, -0.0692),
	"vector": Vector3(0, -0.0021, -0.0035),
	"m4a1": Vector3(0, 0.0087, -0.0718),
	"akm": Vector3(0, -0.0055, -0.1008),
	"scarh": Vector3(0, 0.0081, -0.0623),
	"m250": Vector3(0, 0.0280, -0.0718),
	# mp7 精算：Δ = MK4 基准 (0,-0.022,-0.0018) − _smg_mp7 握把顶锚
	# grip(pos=(0,-0.042,0.028)) = (0, -0.022+0.042, -0.0018-0.028)
	"mp7": Vector3(0, 0.020, -0.0298),
	# m14 精算：Δ = MK4 基准 (0,-0.022,-0.0018) − _ar_m14 握把顶锚
	# grip(pos=(0,-0.028,0.155)) = (0, -0.022+0.028, -0.0018-0.155)
	"m14": Vector3(0, 0.006, -0.1568),
	# asval 精算：Δ = MK4 基准 (0,-0.022,-0.0018) − _ar_asval 握把顶锚
	# grip(pos=(0,-0.028,0.075)) = (0, -0.022+0.028, -0.0018-0.075)
	"asval": Vector3(0, 0.006, -0.0768),
	# k416 精算：Δ = MK4 基准 (0,-0.022,-0.0018) − _ar_k416 握把顶锚
	# grip(pos=(0,-0.030,0.075)) = (0, -0.022+0.030, -0.0018-0.075)
	"k416": Vector3(0, 0.008, -0.0768),
	# an94 精算：Δ = MK4 基准 (0,-0.022,-0.0018) − _ar_an94 握把顶锚
	# grip(pos=(0,-0.030,0.075)) = (0, -0.022+0.030, -0.0018-0.075)
	"an94": Vector3(0, 0.008, -0.0768),
	# sr25 精算：Δ = MK4 基准 (0,-0.022,-0.0018) − _ar_sr25 握把顶锚
	# grip(pos=(0,-0.030,0.075)) = (0, -0.022+0.030, -0.0018-0.075)
	# （AR 式握把与 k416/an94 同锚）
	"sr25": Vector3(0, 0.008, -0.0768),
	# k437 精算：Δ = MK4 基准 (0,-0.022,-0.0018) − _ar_k437 握把顶锚
	# grip(pos=(0,-0.030,0.075)) = (0, -0.022+0.030, -0.0018-0.075)
	# （AR 式握把与 k416/an94/sr25 同锚）
	"k437": Vector3(0, 0.008, -0.0768),
	# qcq171 精算：Δ = MK4 基准 (0,-0.022,-0.0018) − _ar_qcq171 握把顶锚
	# grip(pos=(0,-0.030,0.075)) = (0, -0.022+0.030, -0.0018-0.075)
	# （AR 式握把与 k416/k437 同锚；册属冲锋枪 SMG_IDS、几何体在 hd_gun_ar.gd）
	"qcq171": Vector3(0, 0.008, -0.0768),
	# tenglong 精算：Δ = MK4 基准 (0,-0.022,-0.0018) − _ar_tenglong 握把顶锚
	# grip(pos=(0,-0.030,0.075)) = (0, -0.022+0.030, -0.0018-0.075)
	# （AR 式握把与 k416/k437/sr25/qcq171 同锚）
	"tenglong": Vector3(0, 0.008, -0.0768),
	# ash12 精算：Δ = MK4 基准 (0,-0.022,-0.0018) − _ar_ash12 握把顶锚
	# grip(pos=(0,-0.030,0.075)) = (0, -0.022+0.030, -0.0018-0.075)
	# （无托中部握把与 k416/k437/tenglong 同锚——握把在枪身坐标系中的
	# 合同位不随无托布局漂移，29c 持握锚 ±1.5mm 断言同链）
	"ash12": Vector3(0, 0.008, -0.0768),
	# qjb201 精算：Δ = MK4 基准 (0,-0.022,-0.0018) − hd_gun_lmg _lmg_qjb201
	# 握把顶锚 grip(pos=(0,-0.05,0.07)) = (0, -0.022+0.05, -0.0018-0.07)
	# （机枪册后置握把与 m250 同锚同式，29c 持握锚 ±1.5mm 断言同链）
	"qjb201": Vector3(0, 0.028, -0.0718),
	# mcxlt 精算：Δ = MK4 基准 (0,-0.022,-0.0018) − hd_gun_ar _ar_mcxlt 握把
	# 顶锚 grip(pos=(0,-0.030,0.075)) = (0, -0.022+0.030, -0.0018-0.075)
	# （AR 式握把与 k416/k437/tenglong/ash12 同锚，29c 持握锚 ±1.5mm 断言
	# 同链）
	"mcxlt": Vector3(0, 0.008, -0.0768),
	# m3 精算：Δ = MK4 基准 (0,-0.022,-0.0018) − hd_gun_lmg _lmg_m3 握把顶锚
	# grip(pos=(0,-0.05,0.07)) = (0, -0.022+0.05, -0.0018-0.07)
	# （机枪册后置握把与 m250/qjb201 同锚同式，29c 持握锚 ±1.5mm 断言同链）
	"m3": Vector3(0, 0.028, -0.0718),
	# ar57 精算：Δ = MK4 基准 (0,-0.022,-0.0018) − hd_gun_ar _ar_ar57 握把
	# 顶锚 grip(pos=(0,-0.030,0.075)) = (0, -0.022+0.030, -0.0018-0.075)
	# （AR 式握把与 k416/k437/tenglong/ash12/mcxlt 同锚，29c 持握锚 ±1.5mm
	# 断言同链）
	"ar57": Vector3(0, 0.008, -0.0768),
	# mk47 精算：Δ = MK4 基准 (0,-0.022,-0.0018) − hd_gun_ar _ar_mk47 握把
	# 顶锚 grip(pos=(0,-0.030,0.075)) = (0, -0.022+0.030, -0.0018-0.075)
	# （AR 式握把与 k416/k437/tenglong/ash12/mcxlt/ar57 同锚，29c 持握锚
	# ±1.5mm 断言同链）
	"mk47": Vector3(0, 0.008, -0.0768),
	# kc17 精算：Δ = MK4 基准 (0,-0.022,-0.0018) − hd_gun_ar _ar_kc17 握把
	# 顶锚 grip(pos=(0,-0.0338,0.0458)) = (0, -0.022+0.0338, -0.0018-0.0458)
	# （握把顶锚按 img_01 握把上沿量取，与 AR 档 0.075 不同锚；29c 持握锚
	# ±1.5mm 断言同链）
	"kc17": Vector3(0, 0.0118, -0.0476),
	"knife": Vector3(0, -0.038, -0.0118),   # 匕首：grip_hold 锚(0,0.016,0.01)→MK4 基准(0,-0.022,-0.0018)
	"pistol": Vector3(0, -0.0263, -0.0348),
	"smg": Vector3(0, 0.0190, -0.1321),
	# rifle 精算（2026-12-07 M7 重做）：Δ = MK4 基准 (0,-0.022,-0.0018) −
	# _old5_rifle 手枪握把顶锚 grip(pos=(0,-0.052,0.078)) = (0, 0.030,
	# -0.0798)（AR 式直握把嵌下机匣底，29c 持握锚 ±1.5mm 断言同链）
	"rifle": Vector3(0, 0.030, -0.0798),
	# shotgun 精算（2026-12-05 M870 重做）：Δ = MK4 基准 (0,-0.022,-0.0018)
	# − _old5_shotgun 手枪握把顶锚 grip(pos=(0,0.006,0.085)) = (0, -0.028,
	# -0.0018-0.085)
	"shotgun": Vector3(0, -0.028, -0.0868),
	# fs12 精算（2026-12-06 新增）：Δ = MK4 基准 (0,-0.022,-0.0018) −
	# _old5_fs12 一体握把顶锚 grip_hold=(0,0.0305,0.088) = (0, -0.0525,
	# -0.0898)
	"fs12": Vector3(0, -0.0525, -0.0898),
	# awm 精算（2026-12-06 9 轮托段加长同步）：Δ = MK4 基准 (0,-0.022,
	# -0.0018) − _old5_awm thumbhole 握把锚 grip_hold=(0,-0.006,0.197)
	# = (0, -0.016, -0.1988)
	"awm": Vector3(0, -0.016, -0.1988),
	"sniper": Vector3(0, -0.0346, -0.0837),
}


## 持枪平移量（未知枪/兜底 = 零向量，行为同旧）
static func _hold_delta(gid: String) -> Vector3:
	if HOLD_DELTA.has(gid):
		return HOLD_DELTA[gid]
	return Vector3.ZERO

const SMG_IDS := ["mp5", "p90", "uzi", "vector", "mk4", "mp7", "qcq171"]


## 是否冲锋枪册枪型（_build_gun_visual 分发用）
static func _smg_has(id: String) -> bool:
	return SMG_IDS.has(id)


## 统一入口：只造「枪身根」（Node3D + 若干 MeshInstance3D 子节点）。
## 未知 id 返回空 Node3D（防御不崩）
static func _smg_build(id: String) -> Node3D:
	var bl := _bl_gun(id)
	if bl != null:
		return bl
	match id:
		"mp5":
			return _smg_mp5()
		"p90":
			return _smg_p90()
		"uzi":
			return _smg_uzi()
		"vector":
			return _smg_vector()
		"mk4":
			return _smg_mk4()
		"mp7":
			return _smg_mp7()
		# qcq171（2026-10-30 商店冲锋枪）：常规有托布局照步枪册几何语言建模
		# ——几何体在 hd_gun_ar.gd _ar_qcq171（AR_LIB.build 同链分发，材质走
		# _ar_mats 传参注入；册属冲锋枪由 SMG_IDS 索引到此）
		"qcq171":
			return AR_LIB.build(id, _ar_mats())
	return Node3D.new()


## 弹匣动画节点覆盖（hd_guns 枪架局部坐标 = 枪身局部 × GUN_SCALE≈0.62 换算）：
## pos=拔匣/插匣/掉匣锚点（换弹手沿 mag.to_global 链自动跟随）、
## size=动画盒尺寸、show=动画盒是否显示；缺省键由 hd_guns 用
## MAG_POS/通用盒/true 兜底。静置弹匣外形（弯月匣/顶匣）由枪身建模件表达。
static func _smg_mag_of(id: String) -> Dictionary:
	match id:
		"mp5":
			## 弯月匣是枪身建模件（mag_curved 三段斜接弧），动画匣隐、
			## 手锚弹匣井正下（直盒无法表达 9mm 下弯弧线，照 P90 顶匣先例）
			return {"pos": Vector3(0.02, -0.13, -0.13),
					"size": Vector3(0.048, 0.17, 0.075), "show": false}
		"p90":
			## 顶匣是枪身建模件（mag_top），动画匣隐、换弹手锚自动到顶部
			return {"pos": Vector3(0.02, 0.06, -0.06),
					"size": Vector3(0.05, 0.05, 0.30), "show": false}
		"uzi":
			## 匣插手枪握把内：x 对中握把中轴（0.02 偏移会让匣挂出握把侧），
			## y 下移到匣顶恰贴机匣底起垂（防 no_depth_test 动画盒上段
			## 叠画进机匣面——握把与匣同色 maggrey 弱化嵌入接缝）
			return {"pos": Vector3(0.0, -0.115, 0.05),
					"size": Vector3(0.045, 0.20, 0.07), "show": not _bl_ready(id)}
		"vector":
			## 匣入大后倾斜握把：同上对中+贴机匣底（竖直动画匣 vs 斜握把
			## 的小错位为低模已知取舍）
			return {"pos": Vector3(0.0, -0.105, 0.01),
					"size": Vector3(0.05, 0.18, 0.07), "show": not _bl_ready(id)}
		"mk4":
			## 4.6×30 直弹匣（微弧）：真匣是枪身建模件（mag_straight 独立命名
			## 节点 + HDGunLib.curved_mag 三段 7° 微弧），动画匣隐（同 MP5/P90
			## 「匣形由枪身件表达」先例）；pos/size 保留 = 换弹手锚与掉匣
			## 替身缩放沿用原值（契约机制不变，只切 show）
			## 2026-10 对位修正：匣顶中心 z -0.075→-0.115 前移 40mm 对中弹匣井
			## （井心 z=-0.115，原匣顶后缘越井后缘 36.5mm、扳机埋匣），与
			## mag_straight 建模件同步
			return {"pos": Vector3(0.0, -0.135, -0.115),
					"size": Vector3(0.042, 0.2, 0.068), "show": false}
		"mp7":
			## 4.6×30 半透明短直匣（微前倾）：真匣是枪身建模件（mag_pdw 独立
			## 命名节点 + curved_mag 直匣 + 浅灰刻度条/圆点观察窗，匣体从握把
			## 底板下方出露、6° 前倾），动画匣隐（同 MK4「匣形由枪身件表达」
			## 先例）；pos=换弹手锚（握把下段沿匣抓握点，枪身局部
			## (0,-0.23,0.052)×0.62）、size=掉匣替身缩放基准（=匣外形参数）
			return {"pos": Vector3(0.0, -0.143, 0.032),
					"size": Vector3(0.034, 0.195, 0.054), "show": false}
		"qcq171":
			## 9×19mm 30 发黑直匣（不透明、微前倾 6°）：真匣是枪身建模件
			## （mag_qcq171 独立命名节点 + curved_mag 两段 3° 近直微弧 + 横肋
			## ×2，几何体在 hd_gun_ar.gd _ar_qcq171），动画匣隐（同 k437
			## 「匣形由枪身件表达」先例）；pos=换弹手锚（枪身局部匣中段
			## (0,-0.137,-0.124)——匣顶 -0.055 下行半匣长 0.0825、z 含 6° 前
			## 倾与 3° 弧向前偏，+Δ(0,0.008,-0.0768) 后 ×0.62 ≈ (0,-0.080,
			## -0.124)）、size=匣外形（掉匣替身缩放基准，同 k437 口径用枪身
			## 局部原值）
			return {"pos": Vector3(0.0, -0.080, -0.124),
					"size": Vector3(0.046, 0.165, 0.075), "show": false}
	return {}


## 机瞄/镜座挂点 (my, mz, fz)（枪身局部，喂 hd_guns._scope_visual；
## my 对齐各枪最高件下沿附近——开镜 AABB 量顶不悬空）
static func _smg_scope_anchor(id: String) -> Vector3:
	match id:
		"mp5":
			## 机匣顶 0.059 / 照门鼓顶 0.095，视线贴机匣顶面
			return Vector3(0.06, -0.04, -0.40)
		"p90":
			## 顶匣顶 0.099 / 原厂镜骑匣尾上方
			return Vector3(0.10, 0.02, -0.12)
		"uzi":
			## 机匣顶 0.068 / 准星护圈耳顶 0.108
			return Vector3(0.07, -0.02, -0.18)
		"vector":
			## 顶轨齿顶 0.089 / 尾部质量块顶 0.118
			return Vector3(0.09, -0.04, -0.14)
		"mk4":
			## 全长顶轨齿顶 0.077 / 后折叠照门片顶 0.10
			return Vector3(0.075, -0.10, -0.42)
		"mp7":
			## 分段顶轨齿顶 0.056 / 机匣中后段（拉机柄槽后）/ 轨前准星座
			return Vector3(0.054, -0.05, -0.268)
		"qcq171":
			## 全长顶轨齿顶 0.0786（机匣尾直通护木前端连成一线）/ 机匣中段
			## z -0.05 / 前准星 z -0.335（护木前端片状准星）——翻转觇孔照门 +
			## 片状准星均为建模件（hd_gun_ar.gd _ar_qcq171 ⑧），iron 不叠兜底
			## 机瞄片，见 _finish_gun；改装镜走通用 else 挂载（红点/全息 +
			## 增高架生态自动可装）
			return Vector3(0.079, -0.05, -0.335)
	return Vector3(0.085, -0.1, -0.5)


## 黑克勒-科赫 MP5A2（9×19mm，约800rpm）——考证特征逐条（HDGunLib 高模重建：
## 顶点 798 → ≈9.6k，≥8× 红线见 HDGunLib.POLY_MIN["mp5"]；按 90/柱 真基线
## 996 复核 = 7968 亦过）：
## ① 纤细黑色机匣：全枪册最窄（宽 0.048）的管状长方机匣，贯通全枪
##    （倒角盒 s12——直角棱线消除、棱线高光顺滑）
## ② 弯月形 30 发弹匣：mag_curved 独立命名节点 + curved_mag 三段 14° 累进
##    （竖直段→14°→28°，弧向前，9mm 标志曲线、弧度小于 AKM；s8 倒角段面
##    ——弯月匣是本枪主角件）
## ③ A2 固定聚合物枪托：黑色实心托、侧影后段下斜三角 + 贴腮垫 + 托底
##    吊环槽（与汤姆逊木托颜色+质感双区分）
## ④ 圆筒形 clamshell 护木：tube 圆管开筒（seg48、内衬探出露壁厚）+
##    双肋环 torus + 前端准星护圈座环 torus——本作唯一圆护木冲锋枪
##    （汤姆逊横方木 / Vector 方轨）
## ⑤ 鼓式转轮照门：底座 + 横置圆柱小鼓（高分段封闭柱）+ 左侧调节钮 +
##    环形准星座（双柱+顶梁+准星柱，落座环上）
## ⑥ 短圆柱枪口帽（三瓣式固定帽）：开筒帽（内衬亮钢膛）+ 前挡环/后螺纹
##    肩双 torus——帽肩读作三瓣螺纹座、枪管微出
## ⑦ 机匣左侧 45° 斜置小拉机柄（凸块+柄杆）+ 拉机柄槽暗条 + 右侧抛壳窗
##    亮钢板
static func _smg_mp5() -> Node3D:
	var root := Node3D.new()
	var mats := _smg_mats()
	var blued: StandardMaterial3D = mats["blued"]
	var steel: StandardMaterial3D = mats["steel"]
	var polymer: StandardMaterial3D = mats["polymer"]
	# ① 机匣主管（宽 0.048 全册最窄）+ 机匣尾封（接托）——倒角盒
	GUN_LIB.chamfer_box(root, blued, Vector3(0.048, 0.078, 0.34),
			Vector3(0, 0.02, -0.04), Vector3.ZERO, 0.003, 12)
	GUN_LIB.chamfer_box(root, blued, Vector3(0.046, 0.07, 0.05),
			Vector3(0, 0.015, 0.15), Vector3.ZERO, 0.002, 6)
	# ④ 圆筒 clamshell 护木（seg48 开筒 + 内衬露壁厚；外径 0.074 同旧模
	#    r0.037）+ 双肋环（torus 凸环，环顶 0.0405 同旧模 r0.039+凸量）
	GUN_LIB.tube(root, polymer, 0.17, 0.074, Vector3(0, 0.02, -0.295),
			Vector3(90, 0, 0), 0.004, 0, null, 3, 48)
	GUN_LIB.torus_ring(root, polymer, 0.0345, 0.0405, Vector3(0, 0.02, -0.25),
			Vector3(90, 0, 0))
	GUN_LIB.torus_ring(root, polymer, 0.0345, 0.0405, Vector3(0, 0.02, -0.335),
			Vector3(90, 0, 0))
	# ⑤ 护木前端准星护圈座环（torus——「环形准星座」的环，双柱落环上）
	GUN_LIB.torus_ring(root, polymer, 0.034, 0.041, Vector3(0, 0.02, -0.363),
			Vector3(90, 0, 0))
	# ⑥ 枪管微出（高分段封闭柱，口径 0.022 同旧模 r0.011）+ 三瓣式固定帽
	#    （外径 0.032 开筒内衬亮钢膛 + 前挡环/后螺纹肩双 torus）
	GUN_LIB.barrel(root, steel, 0.05, 0.022, Vector3(0, 0.02, -0.415),
			Vector3(90, 0, 0), 0, 24)
	GUN_LIB.tube(root, blued, 0.04, 0.032, Vector3(0, 0.02, -0.405),
			Vector3(90, 0, 0), 0.003, 0, steel, 3, 32)
	GUN_LIB.torus_ring(root, steel, 0.013, 0.018, Vector3(0, 0.02, -0.422),
			Vector3(90, 0, 0))
	GUN_LIB.torus_ring(root, steel, 0.0135, 0.0185, Vector3(0, 0.02, -0.389),
			Vector3(90, 0, 0))
	# ③ A2 固定聚合物托：上段平接机匣 → 下斜段（后端下垂的三角侧影）→
	#    托底板 + 贴腮垫 + 托底吊环槽
	GUN_LIB.chamfer_box(root, polymer, Vector3(0.044, 0.062, 0.09),
			Vector3(0, 0.028, 0.175), Vector3.ZERO, 0.0025, 6)
	GUN_LIB.chamfer_box(root, polymer, Vector3(0.042, 0.105, 0.12),
			Vector3(0, -0.012, 0.24), Vector3(12, 0, 0), 0.003, 8)
	GUN_LIB.chamfer_box(root, polymer, Vector3(0.046, 0.11, 0.014),
			Vector3(0, -0.052, 0.295), Vector3.ZERO, 0.0015, 4)
	GUN_LIB.chamfer_box(root, polymer, Vector3(0.04, 0.01, 0.075),
			Vector3(0, 0.062, 0.185), Vector3.ZERO, 0.001, 3)
	GUN_LIB.chamfer_box(root, blued, Vector3(0.03, 0.004, 0.012),
			Vector3(0, -0.109, 0.24), Vector3.ZERO, 0.0008, 2)
	# 后握把（护圈正后方、后倾 18°——真实 MP5 握把角）：grip() 顶锚=旋转
	# 支点，旧 _add_grip 中心锚迁移用矢量式（含 z）：pos = 旧盒心
	# (0,-0.062,-0.03) + Rx(-18°)·(0,0.045,0) = (0, -0.0192, -0.0439)
	GUN_LIB.grip(root, polymer, 0.09, Vector3(0, -0.0192, -0.0439), 18.0,
			0.036, 0.052, steel)
	GUN_LIB.chamfer_box(root, blued, Vector3(0.01, 0.008, 0.07),
			Vector3(0, -0.118, -0.055), Vector3.ZERO, 0.001, 4)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.008, 0.026, 0.008),
			Vector3(0, -0.098, -0.045), Vector3.ZERO, 0.001, 4)
	# ② 弹匣井（机匣底前缘）+ 弯月匣（独立命名节点 mag_curved：curved_mag
	# 三段 14° 累进、s8 倒角段面，弧线向前弯——竖直段→14°→28°）
	GUN_LIB.chamfer_box(root, blued, Vector3(0.04, 0.04, 0.11),
			Vector3(0, -0.04, -0.155), Vector3.ZERO, 0.002, 6)
	var mag_c := Node3D.new()
	mag_c.name = "mag_curved"
	mag_c.position = Vector3(0, -0.0625, -0.155)   # 段1中心落旧位 (0,-0.105,-0.155)
	root.add_child(mag_c)
	GUN_LIB.curved_mag(mag_c, blued, Vector3(0.05, 0.255, 0.108), 14.0, 3, 8)
	# ⑤ 鼓式转轮照门：底座 + 横置圆柱小鼓（高分段封闭柱）+ 左侧调节钮
	GUN_LIB.chamfer_box(root, blued, Vector3(0.026, 0.018, 0.045),
			Vector3(0, 0.068, 0.075), Vector3.ZERO, 0.0012, 4)
	GUN_LIB.barrel(root, blued, 0.024, 0.034, Vector3(0, 0.078, 0.075),
			Vector3(0, 0, 90), 0, 24)
	GUN_LIB.barrel(root, steel, 0.014, 0.012, Vector3(-0.019, 0.078, 0.075),
			Vector3(0, 0, 90), 0, 16)
	# ⑤ 环形准星座（落护木前端座环上：双柱 + 顶梁 + 准星柱）
	GUN_LIB.chamfer_box(root, blued, Vector3(0.007, 0.036, 0.01),
			Vector3(0.015, 0.062, -0.36), Vector3.ZERO, 0.001, 4)
	GUN_LIB.chamfer_box(root, blued, Vector3(0.007, 0.036, 0.01),
			Vector3(-0.015, 0.062, -0.36), Vector3.ZERO, 0.001, 4)
	GUN_LIB.chamfer_box(root, blued, Vector3(0.037, 0.007, 0.01),
			Vector3(0, 0.0825, -0.36), Vector3.ZERO, 0.001, 4)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.005, 0.02, 0.005),
			Vector3(0, 0.0715, -0.36), Vector3.ZERO, 0.0008, 4)
	# ⑤ 右侧抛壳窗亮钢板（MP5 抛壳口）
	GUN_LIB.chamfer_box(root, steel, Vector3(0.004, 0.024, 0.07),
			Vector3(0.0255, 0.028, -0.02), Vector3.ZERO, 0.0008, 3)
	# ⑦ 机匣左侧 45° 斜置拉机柄（凸块 + 柄杆，x 负 = 左侧）+ 拉机柄槽暗条
	GUN_LIB.chamfer_box(root, steel, Vector3(0.016, 0.014, 0.02),
			Vector3(-0.03, 0.048, -0.03), Vector3(0, 0, 45), 0.001, 4)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.012, 0.009, 0.035),
			Vector3(-0.036, 0.042, -0.075), Vector3(0, 0, 45), 0.001, 4)
	GUN_LIB.chamfer_box(root, blued, Vector3(0.004, 0.008, 0.09),
			Vector3(-0.0245, 0.045, -0.055), Vector3.ZERO, 0.0008, 2)
	return root


## FN P90（5.7×28mm PDW）——考证特征逐条（HDGunLib 高模重建：顶点 555 →
## ≈6.9k，≥8× 红线见 HDGunLib.POLY_MIN["p90"]；按 90/柱 真基线 654 复核
## = 5232 亦过）：
## ① 无托布局：全长最短（枪身 0.48），机匣与弹匣后置、无枪托、尾部圆滑收
##    （外壳四段全倒角盒 s8——流线圆角壳体）
## ② 顶置 50 发长弹匣：mag_top 独立命名节点（主匣 s8 + 顶冠条 + 前斜头 +
##    尾收头 + 两侧纵槽——浅灰烟色、与壳等宽，独一份的顶匣侧影）
## ③ 原厂一体白光镜：弧形方镜体 + 发光观瞄窗 + torus 镜框环 + 弧形顶盖
##    ——仅外观件，开镜倍率仍只认装配瞄具（工程纪律）
## ④ 双握把孔：枪管下中段的开孔前握把（高分段竖柱 + 前脸指槽×3 + 孔环）+
##    后手枪握把 + 孔环
## ⑤ 流线聚合物外壳：三段收张圆角大盒身 + 壳体侧缝线×2 + 尾部胶垫、
##    无外露弹匣井/无外露拉机柄
## ⑥ 枪口短筒形消焰器（开筒内衬亮钢膛 + 前挡环/后螺纹肩双 torus），枪管
##    几乎全长包在壳内（低轴线）
## ⑦ 浅灰白主色 + 黑色握把孔的强对比配色（全枪册唯一浅色枪）
static func _smg_p90() -> Node3D:
	var root := Node3D.new()
	var mats := _smg_mats()
	var light: StandardMaterial3D = mats["light"]
	var dark: StandardMaterial3D = mats["dark"]
	var smoke: StandardMaterial3D = mats["smoke"]
	var steel: StandardMaterial3D = mats["steel"]
	var glass: StandardMaterial3D = mats["glass"]
	# ⑤ 外壳三段：前收段 → 主体段 → 尾段；尾块斜转圆滑收（无托尾部）——倒角盒
	GUN_LIB.chamfer_box(root, light, Vector3(0.062, 0.085, 0.11),
			Vector3(0, 0.0, -0.185), Vector3.ZERO, 0.003, 8)
	GUN_LIB.chamfer_box(root, light, Vector3(0.07, 0.115, 0.17),
			Vector3(0, 0.012, -0.045), Vector3.ZERO, 0.0035, 8)
	GUN_LIB.chamfer_box(root, light, Vector3(0.066, 0.1, 0.14),
			Vector3(0, 0.018, 0.11), Vector3.ZERO, 0.003, 8)
	GUN_LIB.chamfer_box(root, light, Vector3(0.055, 0.08, 0.06),
			Vector3(0, 0.012, 0.195), Vector3(10, 0, 0), 0.003, 8)
	# ⑤ 壳体左右侧缝线（上下壳合缝）+ 尾部橡胶垫
	GUN_LIB.chamfer_box(root, dark, Vector3(0.002, 0.012, 0.36),
			Vector3(0.0362, 0.014, -0.05), Vector3.ZERO, 0.0008, 2)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.002, 0.012, 0.36),
			Vector3(-0.0362, 0.014, -0.05), Vector3.ZERO, 0.0008, 2)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.054, 0.086, 0.012),
			Vector3(0, 0.014, 0.232), Vector3(10, 0, 0), 0.0015, 4)
	# ② 顶置 50 发长弹匣（独立命名节点 mag_top：主匣 + 顶冠条 + 前斜头 +
	#    尾收头 + 两侧纵槽；与壳体的深色接缝线挂壳体侧）
	var mag_t := Node3D.new()
	mag_t.name = "mag_top"
	root.add_child(mag_t)
	GUN_LIB.chamfer_box(mag_t, smoke, Vector3(0.068, 0.042, 0.40),
			Vector3(0, 0.078, -0.06), Vector3.ZERO, 0.003, 8)
	GUN_LIB.chamfer_box(mag_t, smoke, Vector3(0.05, 0.008, 0.38),
			Vector3(0, 0.095, -0.06), Vector3.ZERO, 0.0015, 4)
	GUN_LIB.chamfer_box(mag_t, smoke, Vector3(0.06, 0.036, 0.03),
			Vector3(0, 0.078, -0.255), Vector3.ZERO, 0.002, 6)
	GUN_LIB.chamfer_box(mag_t, smoke, Vector3(0.062, 0.038, 0.04),
			Vector3(0, 0.078, 0.135), Vector3.ZERO, 0.002, 6)
	GUN_LIB.chamfer_box(mag_t, dark, Vector3(0.004, 0.026, 0.36),
			Vector3(0.035, 0.078, -0.06), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(mag_t, dark, Vector3(0.004, 0.026, 0.36),
			Vector3(-0.035, 0.078, -0.06), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.07, 0.006, 0.40),
			Vector3(0, 0.058, -0.06), Vector3.ZERO, 0.001, 3)
	# ③ 原厂一体白光镜：方镜体 + 发光观瞄窗 + torus 镜框环 + 弧形顶盖
	GUN_LIB.chamfer_box(root, dark, Vector3(0.052, 0.034, 0.11),
			Vector3(0, 0.116, 0.10), Vector3.ZERO, 0.0025, 6)
	GUN_LIB.chamfer_box(root, glass, Vector3(0.04, 0.026, 0.012),
			Vector3(0, 0.117, 0.043), Vector3.ZERO, 0.001, 3)
	GUN_LIB.torus_ring(root, dark, 0.014, 0.019, Vector3(0, 0.117, 0.043),
			Vector3(90, 0, 0))
	GUN_LIB.chamfer_box(root, dark, Vector3(0.046, 0.012, 0.12),
			Vector3(0, 0.138, 0.10), Vector3(-6, 0, 0), 0.0015, 4)
	# ④ 前握把孔：开孔竖圆柱（高分段封闭柱，径 0.042 同旧模 r0.021）+
	#    前脸指槽×3 + 孔环（黑色）
	GUN_LIB.barrel(root, dark, 0.075, 0.042, Vector3(0, -0.05, -0.155),
			Vector3.ZERO, 0, 24)
	for i in 3:
		GUN_LIB.chamfer_box(root, dark, Vector3(0.012, 0.004, 0.005),
				Vector3(0, -0.03 - 0.014 * float(i), -0.1745), Vector3.ZERO,
				0.0008, 2)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.056, 0.016, 0.062),
			Vector3(0, -0.052, -0.155), Vector3.ZERO, 0.002, 6)
	# ④ 后手枪握把 + 孔环（后倾 15°——真实 P90 近垂直略后掠）：grip() 顶锚
	#    迁移：pos = 旧盒心 (0,-0.088,0.055) + Rx(-15°)·(0,0.04,0)
	#    = (0, -0.0494, 0.0446)
	GUN_LIB.grip(root, dark, 0.08, Vector3(0, -0.0494, 0.0446), 15.0,
			0.05, 0.05, steel)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.058, 0.018, 0.06),
			Vector3(0, -0.055, 0.055), Vector3.ZERO, 0.002, 6)
	# 扳机 + 护圈（双握把孔之间）
	GUN_LIB.chamfer_box(root, steel, Vector3(0.008, 0.024, 0.008),
			Vector3(0, -0.075, -0.03), Vector3.ZERO, 0.001, 4)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.01, 0.008, 0.05),
			Vector3(0, -0.095, -0.025), Vector3.ZERO, 0.001, 4)
	# ⑥ 枪管（低轴线、几乎全长包壳内；口径 0.02 同旧模 r0.01）+ 枪口短筒
	#    消焰器（外径 0.028 开筒内衬亮钢膛 + 后螺纹肩/前挡环双 torus）
	GUN_LIB.barrel(root, steel, 0.06, 0.02, Vector3(0, -0.02, -0.21),
			Vector3(90, 0, 0), 0, 24)
	GUN_LIB.torus_ring(root, steel, 0.008, 0.012, Vector3(0, -0.02, -0.222),
			Vector3(90, 0, 0))
	GUN_LIB.tube(root, dark, 0.05, 0.028, Vector3(0, -0.02, -0.245),
			Vector3(90, 0, 0), 0.003, 0, steel, 3, 32)
	GUN_LIB.torus_ring(root, steel, 0.012, 0.017, Vector3(0, -0.02, -0.268),
			Vector3(90, 0, 0))
	return root


## IMI 乌兹（9×19mm）——考证特征逐条（HDGunLib 高模重建：顶点 507 → ≈6.8k，
## ≥8× 红线见 HDGunLib.POLY_MIN["uzi"]；按 90/柱 真基线 606 复核 = 4848 亦过）：
## ① 方盒机匣：矩形上下等宽单盒、全枪册最「方」的轮廓（无阶梯无护木；
##    倒角盒 s12——「方中带圆」，棱线圆滑但轮廓仍是方正单盒）+ 顶部枪机
##    运槽亮钢条 + 侧缝线×2
## ② 弹匣插在手枪握把内：长直匣从握把底垂直下垂（动画匣对中握把中轴
##    show=true，握把与匣同色表达「匣在握把内」——静置匣不另建模件）
## ③ 金属折叠托：铰链块 + 双铰链销 torus + 两根高分段细钢杆 + 端部小板托
##    + 端板胶垫（展开于机匣后）
## ④ 极短紧凑：机匣前端直接出短枪管（前管螺帽 torus + 枪口螺纹环×2 外露）、
##    无护木、无木件、全黑
## ⑤ 机匣上方后段的圆柱拉机柄钮（顶部圆钮凸起，开筒帽顶封）
## ⑥ 握把前缘弧形握把保险凸块（斜置弧块）
## ⑦ 前准星柱带护圈双耳 + 机匣尾片状照门（座+片）+ 弹匣卡笋钮
static func _smg_uzi() -> Node3D:
	var root := Node3D.new()
	var mats := _smg_mats()
	var dark: StandardMaterial3D = mats["dark"]
	var maggrey: StandardMaterial3D = mats["maggrey"]
	var steel: StandardMaterial3D = mats["steel"]
	# ① 方盒机匣（上下等宽，「方中带圆」倒角 s12）+ 顶部枪机运槽亮钢条
	#    + 左右壳缝线
	GUN_LIB.chamfer_box(root, dark, Vector3(0.058, 0.096, 0.26),
			Vector3(0, 0.02, -0.02), Vector3.ZERO, 0.003, 12)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.02, 0.006, 0.20),
			Vector3(0, 0.0705, -0.03), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.002, 0.05, 0.24),
			Vector3(0.0292, 0.02, -0.02), Vector3.ZERO, 0.0008, 2)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.002, 0.05, 0.24),
			Vector3(-0.0292, 0.02, -0.02), Vector3.ZERO, 0.0008, 2)
	# ④ 前管螺帽（torus 环顶 0.02 同旧模 r0.02，裹口径 0.024 枪管）+
	#    短枪管（螺纹环×2——枪口螺纹外露）
	GUN_LIB.torus_ring(root, steel, 0.011, 0.02, Vector3(0, 0.025, -0.155),
			Vector3(90, 0, 0))
	GUN_LIB.barrel(root, dark, 0.08, 0.024, Vector3(0, 0.025, -0.20),
			Vector3(90, 0, 0), 2, 32)
	# ⑤ 机匣顶后段圆柱拉机柄钮（2026-10 二轮判图「错位拉机柄杆」：
	#    旧 rot=ZERO 管体直立悬空读作错位钢杆——躺平沿枪管向、dark 同
	#    机匣顶；开筒帽顶封、内衬探下藏进机匣）
	GUN_LIB.tube(root, dark, 0.022, 0.03, Vector3(0, 0.079, 0.04),
			Vector3(90, 0, 0), 0.004, 0, null, 3, 32)
	# ⑦ 前准星座 + 护圈双耳 + 准星柱（机匣前上）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.026, 0.02, 0.018),
			Vector3(0, 0.078, -0.135), Vector3.ZERO, 0.001, 4)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.007, 0.03, 0.009),
			Vector3(0.014, 0.093, -0.135), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.007, 0.03, 0.009),
			Vector3(-0.014, 0.093, -0.135), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.005, 0.022, 0.005),
			Vector3(0, 0.095, -0.135), Vector3.ZERO, 0.0008, 3)
	# ⑦ 机匣尾片状照门（座 + 照门片）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.03, 0.012, 0.014),
			Vector3(0, 0.074, 0.095), Vector3.ZERO, 0.001, 4)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.006, 0.014, 0.006),
			Vector3(0, 0.086, 0.095), Vector3.ZERO, 0.0008, 3)
	# ② 握把（后倾 15°、中轴对齐动画匣 z=0.081、与匣同色 maggrey——匣嵌
	#    握把段无色差）：grip() 顶锚迁移：pos = 旧盒心 (0,-0.075,0.081) +
	#    Rx(-15°)·(0,0.0525,0) = (0, -0.0243, 0.0674)
	GUN_LIB.grip(root, maggrey, 0.105, Vector3(0, -0.0243, 0.0674), 15.0,
			0.044, 0.052, steel, 4)
	# ⑥ 握把前缘弧形握把保险凸块（斜置弧块）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.038, 0.045, 0.022),
			Vector3(0, -0.052, 0.03), Vector3(18, 0, 0), 0.0015, 4)
	# 扳机 + 护圈（握把前方、弹匣前缘；护圈前弯补条圈出护圈前缘）+ 弹匣卡笋钮
	GUN_LIB.chamfer_box(root, steel, Vector3(0.008, 0.024, 0.008),
			Vector3(0, -0.065, -0.012), Vector3.ZERO, 0.001, 4)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.01, 0.008, 0.06),
			Vector3(0, -0.092, -0.005), Vector3.ZERO, 0.001, 4)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.01, 0.006, 0.02),
			Vector3(0, -0.086, -0.037), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.012, 0.01, 0.016),
			Vector3(0, -0.028, 0.048), Vector3.ZERO, 0.0008, 2)
	# ③ 金属折叠托：铰链块 + 双铰链销 torus + 两根高分段细钢杆 + 端部小板托
	#    + 端板胶垫（展开于机匣后）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.05, 0.045, 0.02),
			Vector3(0, 0.03, 0.12), Vector3.ZERO, 0.0015, 4)
	GUN_LIB.torus_ring(root, steel, 0.0035, 0.0085, Vector3(0.026, 0.03, 0.12),
			Vector3(0, 0, 90))
	GUN_LIB.torus_ring(root, steel, 0.0035, 0.0085, Vector3(-0.026, 0.03, 0.12),
			Vector3(0, 0, 90))
	GUN_LIB.barrel(root, dark, 0.185, 0.007, Vector3(0.023, 0.028, 0.215),
			Vector3(90, 0, 0), 0, 24)
	GUN_LIB.barrel(root, dark, 0.185, 0.007, Vector3(-0.023, 0.028, 0.215),
			Vector3(90, 0, 0), 0, 24)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.054, 0.072, 0.012),
			Vector3(0, 0.018, 0.31), Vector3.ZERO, 0.002, 6)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.048, 0.06, 0.008),
			Vector3(0, 0.018, 0.318), Vector3.ZERO, 0.0015, 4)
	return root


## KRISS Vector 冲锋枪（.45 ACP，约1200rpm）——考证特征逐条（HDGunLib 高模
## 重建：顶点 690 → ≈8.1k，≥8× 红线见 HDGunLib.POLY_MIN["vector"]；按 90/柱
## 真基线 756 复核 = 6048 亦过）：
## ① 折线形机匣侧影：前低后高两段折线（低护木段 → 斜面过渡块 → 高机匣段，
##    Super V 系统外观签名、枪册独一份——四段全倒角盒 s8/s6，折线棱圆滑）
## ② 大后倾角手枪握把居中：弹匣斜插入握把（动画匣对中握把、握把与匣同色；
##    grip() 指棱钢条提层次）
## ③ 全长顶部皮卡汀尼轨：连续楔齿从机匣尾铺到护木（倒角基条 + 倒角齿×8）
## ④ 机匣尾部上凸块（后坐质量块外形）高出顶轨 + 前斜肩
## ⑤ 侧折黑色方盒聚合物托 + 折叠铰链凸块 + 托底板 + 贴腮垫
## ⑥ 低枪管线：枪管贴护木下缘（螺纹环×3 外露）+ 短消焰器（开筒内衬亮钢
##    膛 + 纵槽×2 + 前挡环 torus）
## ⑦ 纯黑聚合物配色（与 P90 浅色、MP5 深黑蓝各拉开一档）
static func _smg_vector() -> Node3D:
	var root := Node3D.new()
	var mats := _smg_mats()
	var polymer: StandardMaterial3D = mats["polymer"]
	var dark: StandardMaterial3D = mats["dark"]
	var maggrey: StandardMaterial3D = mats["maggrey"]
	var steel: StandardMaterial3D = mats["steel"]
	# ① 折线三段：低护木段 → 斜面过渡块（前低后高，Super V 折线签名）→
	#    中段 → 高机匣段——倒角盒
	GUN_LIB.chamfer_box(root, polymer, Vector3(0.056, 0.058, 0.16),
			Vector3(0, 0.002, -0.20), Vector3.ZERO, 0.003, 8)
	GUN_LIB.chamfer_box(root, polymer, Vector3(0.056, 0.05, 0.05),
			Vector3(0, 0.005, -0.115), Vector3(-18, 0, 0), 0.0025, 6)
	GUN_LIB.chamfer_box(root, polymer, Vector3(0.06, 0.072, 0.13),
			Vector3(0, 0.014, -0.045), Vector3.ZERO, 0.003, 8)
	GUN_LIB.chamfer_box(root, polymer, Vector3(0.062, 0.082, 0.15),
			Vector3(0, 0.024, 0.10), Vector3.ZERO, 0.003, 8)
	# ③ 全长顶轨基条 + 连续楔齿×8（从护木前端铺到机匣尾）——倒角齿
	GUN_LIB.chamfer_box(root, dark, Vector3(0.03, 0.015, 0.44),
			Vector3(0, 0.0745, -0.09), Vector3.ZERO, 0.0015, 6)
	for i in 8:
		GUN_LIB.chamfer_box(root, dark, Vector3(0.032, 0.006, 0.02),
				Vector3(0, 0.0855, -0.29 + float(i) * 0.057), Vector3.ZERO,
				0.001, 4)
	# ④ 尾部上凸质量块（顶 0.118 高出轨顶 0.082）+ 前斜肩
	GUN_LIB.chamfer_box(root, polymer, Vector3(0.05, 0.05, 0.1),
			Vector3(0, 0.093, 0.095), Vector3.ZERO, 0.003, 8)
	GUN_LIB.chamfer_box(root, polymer, Vector3(0.048, 0.04, 0.05),
			Vector3(0, 0.085, 0.03), Vector3(-20, 0, 0), 0.002, 6)
	# ⑤ 侧折方盒聚合物托 + 折叠铰链凸块 + 托底板 + 贴腮垫
	GUN_LIB.chamfer_box(root, polymer, Vector3(0.048, 0.068, 0.125),
			Vector3(0, 0.018, 0.235), Vector3.ZERO, 0.003, 8)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.054, 0.028, 0.03),
			Vector3(0, 0.03, 0.175), Vector3.ZERO, 0.002, 6)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.05, 0.075, 0.012),
			Vector3(0, 0.012, 0.30), Vector3.ZERO, 0.002, 6)
	GUN_LIB.chamfer_box(root, polymer, Vector3(0.04, 0.02, 0.10),
			Vector3(0, 0.055, 0.24), Vector3.ZERO, 0.0015, 4)
	# ② 大后倾握把（后倾 25° 居中对中动画匣、与匣同色——真实 Vector 陡握把
	#    角）：grip() 顶锚迁移：pos = 旧盒心 (0,-0.072,0.026) +
	#    Rx(-25°)·(0,0.0575,0) = (0, -0.0199, 0.0017)
	GUN_LIB.grip(root, maggrey, 0.115, Vector3(0, -0.0199, 0.0017), 25.0,
			0.048, 0.058, steel)
	# 扳机 + 护圈
	GUN_LIB.chamfer_box(root, steel, Vector3(0.008, 0.024, 0.008),
			Vector3(0, -0.06, -0.055), Vector3.ZERO, 0.001, 4)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.01, 0.008, 0.055),
			Vector3(0, -0.085, -0.05), Vector3.ZERO, 0.001, 4)
	# ⑥ 低枪管线：枪管贴护木下缘（口径 0.022 同旧模 r0.011、螺纹环×3 外露）
	#    + 短消焰器（外径 0.03 同旧模 r0.015、开筒内衬亮钢膛 + 两侧纵槽 +
	#    前挡环 torus——枪口轴线贴握持线）
	GUN_LIB.barrel(root, dark, 0.09, 0.022, Vector3(0, -0.002, -0.335),
			Vector3(90, 0, 0), 3, 24)
	GUN_LIB.tube(root, dark, 0.045, 0.03, Vector3(0, -0.002, -0.40),
			Vector3(90, 0, 0), 0.0035, 0, steel, 3, 32)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.005, 0.004, 0.03),
			Vector3(-0.0145, -0.002, -0.40), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.005, 0.004, 0.03),
			Vector3(0.0145, -0.002, -0.40), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.torus_ring(root, steel, 0.013, 0.019, Vector3(0, -0.002, -0.42),
			Vector3(90, 0, 0))
	# 轨首准星（座+柱）+ 质量块前照门（座+片）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.018, 0.022, 0.016),
			Vector3(0, 0.096, -0.30), Vector3.ZERO, 0.001, 4)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.005, 0.018, 0.005),
			Vector3(0, 0.104, -0.30), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.028, 0.014, 0.018),
			Vector3(0, 0.096, 0.0), Vector3.ZERO, 0.001, 4)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.006, 0.012, 0.006),
			Vector3(0, 0.108, 0.0), Vector3.ZERO, 0.0008, 3)
	return root


## MK4 冲锋枪（4.6×30mm AR 式 PDW，按用户参考图逐特征建模，HDGunLib 高模
## 重建——顶点 1380 → ≈14.4k，≥8× 红线见 HDGunLib.POLY_MIN["mk4"]）：
## ① 全黑配色：黑聚合物机匣/护木/托 + 黑钢轨件/缓冲管 + 亮钢小件提层次
##    （机匣/托体全部倒角盒——直角棱线消除、棱线高光顺滑）
## ② 全长顶部导轨：单根轨基从机匣尾直通护木头 + 连续楔齿×9（倒角齿）
## ③ M-LOK 开槽护木：圆管开筒 tube（尾封前开、内衬探出露壁厚）+ 左右各 4 条
##    + 底面 3 条负形暗槽（全册唯一「开槽」语言）
## ④ 前后折叠准星/照门：轨上小基座 + 立柱（前护耳双柱 + 准星柱 / 后照门片）
## ⑤ 机匣抛壳窗（右侧亮钢板）+ 尾部 T 形拉机柄（AR 家族惯例）
## ⑥ 缓冲管 + 可调支臂托：开筒缓冲管（前锁环/后调节环双 torus）+ 铰链块 +
##    下斜调节支臂（细件）+ 托体/贴腮板 + 橡胶托底板 + 侧调节圆钮（torus 侧钮）
## ⑦ 手枪式握把（指棱细条高模握把，后倾 20°）+ 40 发直弹匣微弧
##    （mag_straight 独立命名节点 + curved_mag 三段，mag_of show=false）
## ⑧ 枪管（36 段高分段 + 枪口螺纹环×3）+ 短消焰器（开筒 + 两侧纵槽 + 前挡环）
static func _smg_mk4() -> Node3D:
	var root := Node3D.new()
	var mats := _smg_mats()
	var polymer: StandardMaterial3D = mats["polymer"]
	var dark: StandardMaterial3D = mats["dark"]
	var steel: StandardMaterial3D = mats["steel"]
	var maggrey: StandardMaterial3D = mats["maggrey"]
	# ① AR 式分体机匣：上机匣平顶（=② 轨座）+ 下机匣（弹匣井/握把座）——倒角盒
	GUN_LIB.chamfer_box(root, polymer, Vector3(0.055, 0.06, 0.30),
			Vector3(0, 0.028, -0.09), Vector3.ZERO, 0.0035, 12)
	GUN_LIB.chamfer_box(root, polymer, Vector3(0.05, 0.05, 0.20),
			Vector3(0, -0.02, -0.04), Vector3.ZERO, 0.003, 12)
	# ② 全长顶轨：轨基（z -0.52..0.14 一根直通）+ 连续楔齿×9（倒角齿）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.028, 0.012, 0.66),
			Vector3(0, 0.064, -0.19), Vector3.ZERO, 0.0015, 12)
	for i in 9:
		GUN_LIB.chamfer_box(root, dark, Vector3(0.031, 0.006, 0.016),
				Vector3(0, 0.074, -0.50 + 0.075 * float(i)), Vector3.ZERO,
				0.0012, 5)
	# ③ M-LOK 开槽护木：圆管开筒（壁厚断面露 4mm）+ 左右各 4 条 + 底面 3 条暗槽
	#    尾端嵌入上机匣 4cm（z 至 -0.20，机匣前缘 -0.24）——原平口对接在 -0.24
	#    露缝（用户反馈「前后段不重叠」）；接缝加过渡环盖截面突变
	GUN_LIB.tube(root, polymer, 0.36, 0.056, Vector3(0, 0.022, -0.38),
			Vector3(90, 0, 0), 0.004, 4, dark, 4, 48)
	GUN_LIB.torus_ring(root, polymer, 0.006, 0.062,
			Vector3(0, 0.024, -0.238), Vector3(90, 0, 0))
	# ⑤ 全自动枪管配件件（2026-10-25 MK4_MODS.autobarrel，环境变量与 M14 配件
	#    同源）：重型长枪管（原枪管位加粗前伸）+ 鸟笼消焰器——命名节点供断言
	if OS.get_environment("HD_M14_MODS").contains("autobarrel"):
		var ab := Node3D.new()
		ab.name = "mk4_autobarrel"
		root.add_child(ab)
		GUN_LIB.barrel(ab, dark, 0.012, 0.24, Vector3(0, 0.022, -0.60),
				Vector3(90, 0, 0), 0, 10)
		GUN_LIB.tube(ab, dark, 0.07, 0.026, Vector3(0, 0.022, -0.745),
				Vector3(90, 0, 0), 0.003, 3, steel, 3, 10)
		for si in 4:   # 鸟笼排气槽（亮钢短柱读「孔」）
			GUN_LIB.barrel(ab, steel, 0.0135, 0.005,
					Vector3(0.0, 0.022 + 0.006 * (1 if si % 2 == 0 else -1), -0.72 - 0.012 * float(si % 2)),
					Vector3(90, 0, 0), 0, 4)
	# ④ 前折叠准星（轨前：基座 + 护耳双柱 + 准星柱）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.02, 0.012, 0.026),
			Vector3(0, 0.074, -0.50), Vector3.ZERO, 0.001, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.006, 0.022, 0.008),
			Vector3(-0.009, 0.088, -0.50), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.006, 0.022, 0.008),
			Vector3(0.009, 0.088, -0.50), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.004, 0.018, 0.005),
			Vector3(0, 0.086, -0.50), Vector3.ZERO, 0.0008, 3)
	# ④ 后折叠照门（轨尾：基座 + 照门片）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.024, 0.012, 0.028),
			Vector3(0, 0.074, 0.11), Vector3.ZERO, 0.001, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.004, 0.02, 0.008),
			Vector3(0, 0.09, 0.11), Vector3.ZERO, 0.0008, 3)
	# ⑤ 抛壳窗（右侧亮钢板）+ 尾部 T 形拉机柄（双翼）
	GUN_LIB.chamfer_box(root, steel, Vector3(0.004, 0.026, 0.075),
			Vector3(0.0285, 0.03, -0.06), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.034, 0.009, 0.02),
			Vector3(0, 0.062, 0.13), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.012, 0.006, 0.012),
			Vector3(0.017, 0.062, 0.13), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.012, 0.006, 0.012),
			Vector3(-0.017, 0.062, 0.13), Vector3.ZERO, 0.0008, 3)
	# ⑥ 缓冲管（开筒 + 前锁环/后调节环双 torus）+ 铰链块 + 可调支臂（下斜细件）
	#    + 托体/贴腮板 + 橡胶托底板 + 侧调节圆钮（torus 侧钮，环面 ⊥ X）
	#    ——托体件并入命名组 stock_default（child 命名契约照 mag_*/grip_hold，
	#    find_child 可寻址）：2026-11-27「疾光魅影」专属托改模的摘除锚——
	#    装配专属托时 _build_gun_visual 在合并前整组摘除（merge 收集无视
	#    visible，隐藏=件不进 unibody），未装配零改动
	# 缓冲管尾端开放（cap_tail=false，2026-10 三轮判图「MK4 银环」终审：
	# 尾盖圆盘正对沿轴视角且 dark 材质仍渲 0.4+——开放后只剩内衬尾盖
	# 暗面（凸出 2mm）+管口环，端面异物消失）
	var stock_def := Node3D.new()
	stock_def.name = "stock_default"
	root.add_child(stock_def)
	GUN_LIB.tube(stock_def, dark, 0.17, 0.036, Vector3(0, 0.014, 0.155),
			Vector3(90, 0, 0), 0.005, 0, null, 3, 32, 0.05, false)
	# 后调节环 dark（2026-10 二轮判图「MK4 银环」：steel 弧带在顶灯直射
	# 下读作亮银环异物——换 dark 与缓冲管/前锁环同色隐入）
	GUN_LIB.torus_ring(stock_def, dark, 0.017, 0.021, Vector3(0, 0.014, 0.215),
			Vector3(90, 0, 0))
	GUN_LIB.torus_ring(stock_def, steel, 0.017, 0.021, Vector3(0, 0.014, 0.215),
			Vector3(90, 0, 0))
	GUN_LIB.chamfer_box(stock_def, polymer, Vector3(0.046, 0.032, 0.03),
			Vector3(0, 0.016, 0.245), Vector3.ZERO, 0.002, 4)
	GUN_LIB.chamfer_box(stock_def, dark, Vector3(0.03, 0.012, 0.13),
			Vector3(0, -0.045, 0.30), Vector3(-16, 0, 0), 0.0012, 4)
	GUN_LIB.chamfer_box(stock_def, polymer, Vector3(0.044, 0.07, 0.13),
			Vector3(0, 0.005, 0.31), Vector3.ZERO, 0.003, 12)
	GUN_LIB.chamfer_box(stock_def, polymer, Vector3(0.04, 0.02, 0.11),
			Vector3(0, 0.05, 0.31), Vector3.ZERO, 0.002, 6)
	GUN_LIB.chamfer_box(stock_def, dark, Vector3(0.05, 0.095, 0.016),
			Vector3(0, -0.005, 0.38), Vector3.ZERO, 0.002, 6)
	GUN_LIB.torus_ring(stock_def, steel, 0.005, 0.0115, Vector3(0.026, -0.005, 0.27),
			Vector3(0, 0, 90))
	# ⑦ 弹匣井（挂合同直匣）+ 后握把（指棱高模握把、后倾 20°）+
	#    护圈/扳机/快慢机/空挂杆
	GUN_LIB.chamfer_box(root, polymer, Vector3(0.05, 0.07, 0.075),
			Vector3(0, -0.062, -0.115), Vector3.ZERO, 0.0025, 6)
	# ⑦ 后握把（指棱高模握把、后倾 20°）——grip() 顶锚=旋转支点，旧
	#    _add_grip 中心锚=旋转支点，迁移用矢量式（含 z！）：pos = 旧盒心 +
	#    Rx(−20°)·(0, 0.049, 0) = (0, -0.068+0.046, 0.015-0.0168)
	#    ≈ (0, -0.022, -0.0018)——8 角点与旧模偏差 ≤0.06mm（已矩阵精算）；
	#    只改 y 不改 z 会沿杆后移 16.8mm
	GUN_LIB.grip(root, polymer, 0.098, Vector3(0, -0.022, -0.0018), 20.0,
			0.038, 0.054, steel)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.01, 0.006, 0.07),
			Vector3(0, -0.088, -0.06), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.008, 0.022, 0.008),
			Vector3(0, -0.075, -0.065), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.006, 0.012, 0.026),
			Vector3(0.027, -0.008, 0.0), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.01, 0.008, 0.03),
			Vector3(0.028, -0.03, -0.085), Vector3.ZERO, 0.0008, 3)
	# ⑦ 直弹匣微弧（独立命名节点 mag_straight：原点=匣顶中心，动画匣锚
	#    (0,-0.135,-0.115) 的匣顶 -0.035——7° 三段微弧，弧向前；
	#    2026-10 前移 40mm 对中弹匣井（井心 z=-0.115），与动画匣锚同步）
	var mag := Node3D.new()
	mag.name = "mag_straight"
	mag.position = Vector3(0, -0.035, -0.115)
	root.add_child(mag)
	GUN_LIB.curved_mag(mag, maggrey, Vector3(0.042, 0.2, 0.068), 16.0, 4, 3)
	# ⑧ 枪管（36 段高分段 + 螺纹环×3 紧贴消焰器后）+ 短消焰器
	#    （开筒内衬亮钢膛 + 两侧纵槽提示 + 前挡环）
	GUN_LIB.barrel(root, dark, 0.10, 0.024, Vector3(0, 0.028, -0.60),
			Vector3(90, 0, 0), 3, 36)
	GUN_LIB.tube(root, dark, 0.05, 0.032, Vector3(0, 0.028, -0.665),
			Vector3(90, 0, 0), 0.003, 0, steel, 3, 32)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.005, 0.004, 0.03),
			Vector3(-0.0145, 0.028, -0.665), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.005, 0.004, 0.03),
			Vector3(0.0145, 0.028, -0.665), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.torus_ring(root, steel, 0.014, 0.019, Vector3(0, 0.028, -0.688),
			Vector3(90, 0, 0))
	return root


## H&K MP7 PDW（4.6×30mm，约950rpm）——考证特征逐条（HDGunLib 高模件拼装，
## 按 MP7A1 参考图逐特征对照；紧凑方正、体量小于 MK4：枪身 z -0.371~+0.258
## ≈0.63，MK4 的 57%——真枪收托仅约 41.5cm；顶点红线见 HDGunLib.POLY_MIN
## ["mp7"]，构成式清点见 POLY_BASE 注。2026-10 二轮判图返工：导轨前段补齐
## 楔齿（并修正首轮前齿 z 反向飞出轨基的「薄翅」bug）、照门座缩 1/3 开觇孔、
## 抛壳窗改暗腔+亮缘、金属去蓝/聚合物提亮、前准星竖向护翼圆顶柱、弹匣单列
## 观察孔+30 刻度线+托弹板、拉机柄扁平耳片、减重孔椭圆化、托板薄板大镂空、
## 前握把收腰竖纹）：
## ① 整体布局：紧凑方正直列式 PDW、形似放大手枪——弹匣插中空握把而非机匣
##    （握把=弹匣井、匣从握把底板下出露并 6° 前倾），重心在握把正上方
## ② 机匣两层结构：上半金属机匣壳（左右两排椭圆减重孔=负形暗件，孔四角
##    圆角=孔高一半）+ 下半聚合物外壳，交接线平直贯穿全枪（左右缝线暗条）
## ③ 顶部导轨：分段式 Picatinny——前 4 后 3 楔齿两段、中段下凹露拉机柄
##    滑动槽（暗槽板），双耳拉机柄扁平矩形耳片平贴槽尾（非往复、射击不随动）
## ④ 机瞄：轨前后各一座低矮折叠机械瞄具——前柱状准星（竖向护翼+圆顶柱）
##    / 后小照门座亮环觇孔（torus 圆孔），放倒后与导轨齐平（建模展开态）
## ⑤ 枪托：细长单杆伸缩滑轨（主导杆+下导杆双柱）从机匣尾拉出，末端薄板
##    肩托（厚 7mm）+ 大镂空孔（孔面积≈板面一半）+ 铰链销双 torus（可上翻）
## ⑥ 抛壳窗：机匣右侧前部方形开口（暗腔+亮缘倒角一圈）+ 左侧光面（无开窗件）
## ⑦ 扳机护圈与控制件：护圈前伸与握把围成大环形，弹匣卡笋横穿护圈前下角
##    （HK 标志性布局），快慢机居握把上方两侧带红白射击指示点
## ⑧ 枪口：短枪管外露于护木前（轴线 y=0.018 贴握持线）+ 枪口螺纹环 +
##    小圆柱消焰器/枪口罩（开筒内衬亮钢膛 + 前挡环）
## ⑨ 前握把：护木下方垂直前握把（展开态、上下两段收腰）+ 竖向刻纹
## ⑩ 握把刻纹与模印：握把侧面三道竖向刻纹条 + 根部浅灰 MP7A1 模印条
## ⑪ 半透明弹匣：窄长矩形截面短匣（烟灰半透明 38%）+ 单列圆点观察孔 +
##    『30』刻度线 + 匣内托弹板轮廓（匣形=枪身独立命名节点 mag_pdw）
## ⑫ 侧面附件与刻字：机匣左右下侧短 Picatinny 导轨（各 3 齿）+ Cal.4.6
##    mm×30 / HK MP7A1 模印浅灰条 + 红白安全指示小旗标
## ⑬ 使用痕迹：仅顶轨棱边一条银灰磨损条 + 枪口前挡环/准星柱磨损色，不整面做旧
static func _smg_mp7() -> Node3D:
	var root := Node3D.new()
	var mats := _smg_mats()
	var mp7body: StandardMaterial3D = mats["mp7body"]
	var mp7metal: StandardMaterial3D = mats["mp7metal"]
	var mp7rail: StandardMaterial3D = mats["mp7rail"]
	var mp7mag: StandardMaterial3D = mats["mp7mag"]
	var mp7mark: StandardMaterial3D = mats["mp7mark"]
	var mp7red: StandardMaterial3D = mats["mp7red"]
	var mp7dark: StandardMaterial3D = mats["mp7dark"]
	var mp7wear: StandardMaterial3D = mats["mp7wear"]
	# ①② 机匣两层：金属上半壳（减重孔载体）+ 前斜面鼻（放大手枪的前脸）
	#    + 聚合物下半壳——倒角盒，交接线=左右缝线暗条平直贯穿
	GUN_LIB.chamfer_box(root, mp7metal, Vector3(0.052, 0.046, 0.34),
			Vector3(0, 0.02, -0.09), Vector3.ZERO, 0.003, 12)
	GUN_LIB.chamfer_box(root, mp7metal, Vector3(0.048, 0.034, 0.06),
			Vector3(0, 0.006, -0.283), Vector3(-18, 0, 0), 0.0025, 10)
	GUN_LIB.chamfer_box(root, mp7body, Vector3(0.056, 0.054, 0.30),
			Vector3(0, -0.028, -0.055), Vector3.ZERO, 0.003, 12)
	GUN_LIB.chamfer_box(root, mp7dark, Vector3(0.002, 0.004, 0.29),
			Vector3(0.0284, -0.001, -0.05), Vector3.ZERO, 0.0006, 6)
	GUN_LIB.chamfer_box(root, mp7dark, Vector3(0.002, 0.004, 0.29),
			Vector3(-0.0284, -0.001, -0.05), Vector3.ZERO, 0.0006, 6)
	# ② 减重/散热孔：上壳后半左右两排 ×4 列椭圆孔（负形暗件；倒角取孔高
	#    一半 5mm——四角圆成圆角长孔，非直角矩形）
	for i in 4:
		GUN_LIB.chamfer_box(root, mp7dark, Vector3(0.002, 0.01, 0.016),
				Vector3(0.0258, 0.03, -0.042 + 0.038 * float(i)), Vector3.ZERO,
				0.005, 6)
		GUN_LIB.chamfer_box(root, mp7dark, Vector3(0.002, 0.01, 0.016),
				Vector3(0.0258, 0.013, -0.042 + 0.038 * float(i)), Vector3.ZERO,
				0.005, 6)
		GUN_LIB.chamfer_box(root, mp7dark, Vector3(0.002, 0.01, 0.016),
				Vector3(-0.0258, 0.03, -0.042 + 0.038 * float(i)), Vector3.ZERO,
				0.005, 6)
		GUN_LIB.chamfer_box(root, mp7dark, Vector3(0.002, 0.01, 0.016),
				Vector3(-0.0258, 0.013, -0.042 + 0.038 * float(i)), Vector3.ZERO,
				0.005, 6)
	# ③ 分段顶轨：轨基一根直通（z -0.28..0.08）+ 前段楔齿×14 / 后段×3
	#    （四轮判图：前段「准星基座往后到拉机柄槽之前」仍读出约 40% 光板
	#    ——齿列从 -0.262 满铺贯通到槽板前沿 -0.122，肋距 10mm；齿高按
	#    导轨宽 26mm 的 1/5 ≈ 5mm）+ 中段下凹槽板
	GUN_LIB.chamfer_box(root, mp7metal, Vector3(0.026, 0.008, 0.36),
			Vector3(0, 0.048, -0.1), Vector3.ZERO, 0.0015, 12)
	for i in 14:
		GUN_LIB.chamfer_box(root, mp7rail, Vector3(0.021, 0.005, 0.006),
				Vector3(0, 0.0545, -0.262 + 0.01 * float(i)), Vector3.ZERO,
				0.0005, 6)
	for i in 3:
		GUN_LIB.chamfer_box(root, mp7rail, Vector3(0.021, 0.002, 0.006),
				Vector3(0, 0.053, -0.006 + 0.015 * float(i)), Vector3.ZERO,
				0.0005, 6)
	GUN_LIB.chamfer_box(root, mp7dark, Vector3(0.02, 0.003, 0.09),
			Vector3(0, 0.0522, -0.07), Vector3.ZERO, 0.0006, 6)
	# ③ 非往复拉机柄双耳（MP5 式耳柄）：扁平矩形耳片 12×6mm、贴导轨中段
	#    下凹槽两侧、不随枪托杆（三轮判图：首轮误把铰链销圆环读成拉机柄，
	#    销已改细圆柱；耳片加大居槽两侧）
	GUN_LIB.chamfer_box(root, mp7metal, Vector3(0.005, 0.006, 0.012),
			Vector3(0.013, 0.0535, -0.07), Vector3.ZERO, 0.0005, 6)
	GUN_LIB.chamfer_box(root, mp7metal, Vector3(0.005, 0.006, 0.012),
			Vector3(-0.013, 0.0535, -0.07), Vector3.ZERO, 0.0005, 6)
	# ④ 前折叠准星（轨前端：基座 + 两侧竖向护翼 + 圆顶柱状准星——竖圆柱
	#    + 顶圆环收头；柱改深灰金属与全枪统一，磨损色只留顶环）
	GUN_LIB.chamfer_box(root, mp7metal, Vector3(0.016, 0.006, 0.022),
			Vector3(0, 0.057, -0.268), Vector3.ZERO, 0.0008, 6)
	GUN_LIB.chamfer_box(root, mp7metal, Vector3(0.0035, 0.022, 0.007),
			Vector3(0.0055, 0.068, -0.268), Vector3.ZERO, 0.0006, 6)
	GUN_LIB.chamfer_box(root, mp7metal, Vector3(0.0035, 0.022, 0.007),
			Vector3(-0.0055, 0.068, -0.268), Vector3.ZERO, 0.0006, 6)
	GUN_LIB.barrel(root, mp7metal, 0.016, 0.004, Vector3(0, 0.068, -0.268),
			Vector3(0, 0, 0), 0, 12)
	GUN_LIB.torus_ring(root, mp7wear, 0.002, 0.0035, Vector3(0, 0.0755, -0.268),
			Vector3.ZERO, 12, 8)
	# ④ 后折叠觇孔照门（导轨后位、枪托杆接口前方——五轮判图：基座收窄
	#    1/3、两柱间觇孔开大贴 ref_6 低矮折叠轮廓：底座 10×4×25mm、双立
	#    柱、觇孔环内径 5mm 降位贴近基座）
	GUN_LIB.chamfer_box(root, mp7metal, Vector3(0.01, 0.004, 0.025),
			Vector3(0, 0.056, 0.068), Vector3.ZERO, 0.0006, 6)
	GUN_LIB.chamfer_box(root, mp7metal, Vector3(0.003, 0.014, 0.008),
			Vector3(0.006, 0.065, 0.068), Vector3.ZERO, 0.0005, 6)
	GUN_LIB.chamfer_box(root, mp7metal, Vector3(0.003, 0.014, 0.008),
			Vector3(-0.006, 0.065, 0.068), Vector3.ZERO, 0.0005, 6)
	GUN_LIB.torus_ring(root, mp7rail, 0.0025, 0.0055, Vector3(0, 0.072, 0.068),
			Vector3(90, 0, 0), 12, 8)
	# ⑤ 枪托：低剖面铰链块 + 细长单杆滑轨（主导杆 + 下导杆双柱）+ 伸缩调节钮
	GUN_LIB.chamfer_box(root, mp7body, Vector3(0.028, 0.016, 0.016),
			Vector3(0, 0.016, 0.098), Vector3.ZERO, 0.0012, 8)
	GUN_LIB.barrel(root, mp7metal, 0.15, 0.011, Vector3(0, 0.024, 0.178),
			Vector3(90, 0, 0), 0, 24)
	GUN_LIB.barrel(root, mp7metal, 0.11, 0.007, Vector3(0, 0.01, 0.165),
			Vector3(90, 0, 0), 0, 16)
	GUN_LIB.chamfer_box(root, mp7body, Vector3(0.02, 0.01, 0.03),
			Vector3(0, 0.024, 0.206), Vector3.ZERO, 0.001, 6)
	# ⑤ 薄板肩托（厚 7mm）+ 大镂空孔×3（孔面积≈板面一半）+ 托板顶垫
	#    + 折叠销双细圆柱（X 轴向小销——首轮 torus 圆环被读成拉机柄圆片）
	GUN_LIB.chamfer_box(root, mp7body, Vector3(0.048, 0.082, 0.007),
			Vector3(0, 0.006, 0.252), Vector3.ZERO, 0.001, 12)
	GUN_LIB.chamfer_box(root, mp7dark, Vector3(0.024, 0.014, 0.011),
			Vector3(0, 0.022, 0.252), Vector3.ZERO, 0.0008, 6)
	GUN_LIB.chamfer_box(root, mp7dark, Vector3(0.024, 0.028, 0.011),
			Vector3(-0.009, -0.014, 0.252), Vector3.ZERO, 0.0008, 6)
	GUN_LIB.chamfer_box(root, mp7dark, Vector3(0.024, 0.028, 0.011),
			Vector3(0.009, -0.014, 0.252), Vector3.ZERO, 0.0008, 6)
	GUN_LIB.chamfer_box(root, mp7body, Vector3(0.052, 0.01, 0.014),
			Vector3(0, 0.05, 0.252), Vector3.ZERO, 0.001, 6)
	GUN_LIB.barrel(root, mp7metal, 0.012, 0.004, Vector3(0.017, 0.024, 0.094),
			Vector3(0, 0, 90), 0, 8)
	GUN_LIB.barrel(root, mp7metal, 0.012, 0.004, Vector3(-0.017, 0.024, 0.094),
			Vector3(0, 0, 90), 0, 8)
	# ⑥ 抛壳窗（机匣右侧面前部：椭圆孔排往前、弹匣井正前方 z≈-0.10——
	#    五轮判图指认位；2026-10 判图修复「右侧无抛壳窗」：原 20×30mm
	#    齐平贴面腰射视角读不出——加大到 24×34mm 且外凸 5mm 出机匣面
	#    （外腔盒=明暗对比载体），窗沿亮缘收窄；左侧光面=无开窗件）
	GUN_LIB.chamfer_box(root, mp7dark, Vector3(0.006, 0.034, 0.024),
			Vector3(0.0272, 0.018, -0.095), Vector3.ZERO, 0.0008, 6)
	GUN_LIB.chamfer_box(root, mp7rail, Vector3(0.002, 0.0015, 0.028),
			Vector3(0.0286, 0.0383, -0.095), Vector3.ZERO, 0.0004, 6)
	GUN_LIB.chamfer_box(root, mp7rail, Vector3(0.002, 0.0015, 0.028),
			Vector3(0.0286, 0.0023, -0.095), Vector3.ZERO, 0.0004, 6)
	GUN_LIB.chamfer_box(root, mp7rail, Vector3(0.002, 0.0035, 0.0015),
			Vector3(0.0286, 0.0203, -0.0808), Vector3.ZERO, 0.0004, 6)
	GUN_LIB.chamfer_box(root, mp7rail, Vector3(0.002, 0.0035, 0.0015),
			Vector3(0.0286, 0.0203, -0.1092), Vector3.ZERO, 0.0004, 6)
	# ⑦ 扳机护圈（前伸大环形）+ 弹匣卡笋横穿前下角（HK 标志性布局；卡笋
	#    外露横条按真枪为聚合物件——三轮判图高光发白已改碳黑）+ 扳机
	GUN_LIB.chamfer_box(root, mp7body, Vector3(0.008, 0.006, 0.086),
			Vector3(0, -0.112, -0.004), Vector3.ZERO, 0.0008, 6)
	GUN_LIB.chamfer_box(root, mp7body, Vector3(0.008, 0.054, 0.006),
			Vector3(0, -0.082, -0.045), Vector3.ZERO, 0.0008, 6)
	GUN_LIB.chamfer_box(root, mp7body, Vector3(0.022, 0.006, 0.01),
			Vector3(0, -0.106, -0.04), Vector3.ZERO, 0.0008, 6)
	GUN_LIB.chamfer_box(root, mp7body, Vector3(0.01, 0.009, 0.008),
			Vector3(0.016, -0.106, -0.04), Vector3.ZERO, 0.0008, 6)
	GUN_LIB.chamfer_box(root, mp7body, Vector3(0.01, 0.009, 0.008),
			Vector3(-0.016, -0.106, -0.04), Vector3.ZERO, 0.0008, 6)
	GUN_LIB.chamfer_box(root, mp7body, Vector3(0.007, 0.022, 0.007),
			Vector3(0, -0.092, 0.004), Vector3.ZERO, 0.0008, 6)
	# ⑦ 快慢机/保险旋钮（机匣两侧、握把上方）+ 红白射击指示点（白点加大
	#    与红点并列——首轮白点过小不可辨）
	GUN_LIB.chamfer_box(root, mp7body, Vector3(0.005, 0.014, 0.01),
			Vector3(0.0288, -0.012, 0.03), Vector3.ZERO, 0.0008, 6)
	GUN_LIB.chamfer_box(root, mp7body, Vector3(0.005, 0.014, 0.01),
			Vector3(-0.0288, -0.012, 0.03), Vector3.ZERO, 0.0008, 6)
	GUN_LIB.chamfer_box(root, mp7red, Vector3(0.006, 0.0045, 0.0035),
			Vector3(0.0297, -0.007, 0.03), Vector3.ZERO, 0.0006, 6)
	GUN_LIB.chamfer_box(root, mp7red, Vector3(0.006, 0.0045, 0.0035),
			Vector3(-0.0297, -0.007, 0.03), Vector3.ZERO, 0.0006, 6)
	GUN_LIB.chamfer_box(root, mp7mark, Vector3(0.006, 0.0045, 0.0035),
			Vector3(0.0297, -0.016, 0.03), Vector3.ZERO, 0.0006, 6)
	GUN_LIB.chamfer_box(root, mp7mark, Vector3(0.006, 0.0045, 0.0035),
			Vector3(-0.0297, -0.016, 0.03), Vector3.ZERO, 0.0006, 6)
	# ⑧ 枪管（36 段高分段 + 枪口螺纹环外露）+ 小圆柱消焰器/枪口罩——
	#    口径 1.3 倍管径（26mm）、长 25mm；筒色并入深灰金属区间（五轮
	#    判图：压回 #2E3134–#3A3D40），与枪管区分靠径差+端部纵槽×3
	GUN_LIB.barrel(root, mp7metal, 0.075, 0.02, Vector3(0, 0.018, -0.313),
			Vector3(90, 0, 0), 1, 36)
	GUN_LIB.tube(root, mp7metal, 0.025, 0.026, Vector3(0, 0.018, -0.352),
			Vector3(90, 0, 0), 0.003, 0, null, 3, 32)
	for s in [Vector3(0.0122, 0.018, 0.0), Vector3(0.0, 0.0302, 0.0),
			Vector3(-0.0122, 0.018, 0.0)]:
		GUN_LIB.chamfer_box(root, mp7dark, Vector3(0.002, 0.003, 0.018),
				Vector3(s.x, s.y, -0.352), Vector3.ZERO, 0.0005, 6)
	GUN_LIB.torus_ring(root, mp7wear, 0.0105, 0.014, Vector3(0, 0.018, -0.363),
			Vector3(90, 0, 0), 16, 10)
	# ⑨ 前下壳底面（2026-10 用户定案「不用前握把」：旧垂直前握把整段
	#    拆除——两段收腰柱/连接凸缘/底帽/防滑刻纹全删，前下壳底面只留
	#    一条 MP7A2 式下挂导轨细基条（单件光条不刻齿，干净不乱））
	GUN_LIB.chamfer_box(root, mp7body, Vector3(0.024, 0.005, 0.13),
			Vector3(0, -0.0575, -0.17), Vector3.ZERO, 0.001, 6)
	# ⑩ 中空直握把（内腔即弹匣井；grip 顶锚=(0,-0.042,0.028)，HOLD_DELTA
	#    据此精算——见表注）+ 侧面竖向刻纹×3 对 + 根部 MP7A1 模印条
	var grp: Node3D = GUN_LIB.grip(root, mp7body, 0.095,
			Vector3(0, -0.042, 0.028), 12.0, 0.04, 0.056, mp7metal, 3)
	for i in 3:
		GUN_LIB.chamfer_box(grp, mp7dark, Vector3(0.002, 0.032, 0.005),
				Vector3(0.0205, -0.03, -0.017 + 0.013 * float(i)),
				Vector3.ZERO, 0.0006, 6)
		GUN_LIB.chamfer_box(grp, mp7dark, Vector3(0.002, 0.032, 0.005),
				Vector3(-0.0205, -0.03, -0.017 + 0.013 * float(i)),
				Vector3.ZERO, 0.0006, 6)
	GUN_LIB.chamfer_box(grp, mp7mark, Vector3(0.0025, 0.01, 0.02),
			Vector3(0.0231, -0.0965, 0), Vector3.ZERO, 0.0006, 6)
	# ⑪ 不透明短直匣（独立命名节点 mag_pdw：原点=匣顶中心，匣体从握把底板
	#    下方出露、6° 前倾；curved_mag 直匣——2026-10 用户定案弹匣不透明
	#    黑聚合物，观察孔/『30』刻度白条随透匣一并拆除，匣面只留干净壳体）
	var mag := Node3D.new()
	mag.name = "mag_pdw"
	mag.position = Vector3(0, -0.132, 0.042)
	mag.rotation_degrees = Vector3(6, 0, 0)
	root.add_child(mag)
	GUN_LIB.curved_mag(mag, mp7mag, Vector3(0.034, 0.195, 0.054), 0.0, 1, 6)
	# 底板封住匣壳最底端（碳黑不透明盖板盖住 curved_mag 自带透明底板的
	# 凸缘——五轮判图：黑底板悬匣中+下方拖 8-10% 半透明裙边穿帮；
	# 2026-10 判图修复「底板凸角」：不透明板缩到与匣壳同 footprint
	# （0.036×0.058）并加高到 16mm 完全吞掉透明凸缘，凸角不再露边）
	GUN_LIB.chamfer_box(mag, mp7body, Vector3(0.036, 0.016, 0.058),
			Vector3(0, -0.206, 0.0), Vector3.ZERO, 0.001, 6)
	# （观察孔/『30』刻度白条已随透匣定案一并拆除——不透明黑匣上白件
	# 只会读作贴纸，真不透明匣面无孔）
	# ⑫ 侧面刻字（Cal.4.6mm×30 / HK MP7A1 浅灰模印——五轮判图「可见范围
	#    均无」：细条凸出 1.3mm 读不出，加厚到 2mm 凸 1.5mm、加高加长成
	#    浮雕字带）+ 红白安全指示小旗标（右下壳后段、快慢机后方）
	GUN_LIB.chamfer_box(root, mp7mark, Vector3(0.002, 0.006, 0.05),
			Vector3(0.0289, -0.014, 0.05), Vector3.ZERO, 0.0005, 6)
	GUN_LIB.chamfer_box(root, mp7mark, Vector3(0.002, 0.004, 0.03),
			Vector3(0.0289, -0.023, 0.05), Vector3.ZERO, 0.0005, 6)
	GUN_LIB.chamfer_box(root, mp7mark, Vector3(0.002, 0.006, 0.05),
			Vector3(-0.0289, -0.014, 0.05), Vector3.ZERO, 0.0005, 6)
	GUN_LIB.chamfer_box(root, mp7mark, Vector3(0.002, 0.004, 0.03),
			Vector3(-0.0289, -0.023, 0.05), Vector3.ZERO, 0.0005, 6)
	GUN_LIB.chamfer_box(root, mp7red, Vector3(0.001, 0.006, 0.008),
			Vector3(0.0288, -0.03, 0.062), Vector3.ZERO, 0.0005, 6)
	GUN_LIB.chamfer_box(root, mp7mark, Vector3(0.001, 0.006, 0.008),
			Vector3(0.0288, -0.03, 0.071), Vector3.ZERO, 0.0005, 6)
	# ⑫ 侧导轨（机匣左右下侧短 Picatinny：三轮判图指认「红白指示下方」——
	#    移到机匣后段下缘 z -0.055..0.015、轨长 70mm + 楔齿×6，挂战术灯/
	#    激光；首轮轨在前部护木段被读作缺失）
	GUN_LIB.chamfer_box(root, mp7metal, Vector3(0.006, 0.007, 0.07),
			Vector3(0.0292, -0.036, -0.02), Vector3.ZERO, 0.0008, 6)
	GUN_LIB.chamfer_box(root, mp7metal, Vector3(0.006, 0.007, 0.07),
			Vector3(-0.0292, -0.036, -0.02), Vector3.ZERO, 0.0008, 6)
	for i in 6:
		GUN_LIB.chamfer_box(root, mp7rail, Vector3(0.007, 0.003, 0.008),
				Vector3(0.0299, -0.036, -0.0475 + 0.011 * float(i)), Vector3.ZERO,
				0.0005, 6)
		GUN_LIB.chamfer_box(root, mp7rail, Vector3(0.007, 0.003, 0.008),
				Vector3(-0.0299, -0.036, -0.0475 + 0.011 * float(i)), Vector3.ZERO,
				0.0005, 6)
	# ⑬ 使用痕迹：仅导轨棱边一条银灰磨损条（枪口端面挡环已用磨损色）
	GUN_LIB.chamfer_box(root, mp7wear, Vector3(0.002, 0.0015, 0.05),
			Vector3(0.0138, 0.0548, -0.19), Vector3.ZERO, 0.0005, 6)
	return root


## ---------------- 内部：材质工厂与拼装闭包 ----------------


## 材质工厂：dark/steel 照 hd_guns.gd:475-509 参数原样抄（关深度测试防
## 贴墙吞枪 + render_priority 10 + 微自发光保暗处可读）；另扩冲锋枪册
## 专用色（深黑蓝 MP5 / 哑光聚合物 Vector / 匣灰对齐动画盒 / P90 浅灰白
## 与烟灰顶匣 / 发光观瞄窗）；2026-10 再扩 MP7 专用八色（出厂全黑战术
## 涂装：碳黑聚合物/深灰金属/轨齿提亮/烟灰半透明弹匣/刻度浅灰白/红白
## 指示暗红/刻槽负形深黑/棱边磨损银灰）
static func _smg_mats() -> Dictionary:
	# glow 缺省 0.42（2026-10 判图收敛：0.55 微自发光 + 顶灯/vm_sun 直射
	# 在 ACES 下把深色面整片翻白——「白盘/发光白面/串色」判图案；0.42 仍
	# 高于 MP7 锁线 0.3，暗处可读三件套不回退）
	var mk := func(c: Color, e: Color, rough := 0.55, glow := 0.42) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		m.metallic_specular = 0.1   # 镜面压档（端面/倒角棱白亮最后来源）
		m.no_depth_test = true
		m.render_priority = 10
		m.emission_enabled = true
		m.emission = e
		m.emission_energy_multiplier = glow
		return m
	# MP7 弹匣专用（2026-10 用户定案「弹夹不要透明」）：不透明近黑聚合物
	# （旧烟灰半透明 35% 版废弃——用户不要透匣，观察孔/刻度白条一并拆除）
	# glow 0.35 同三件套第三件（曾随 90cc58b 归 0，贴掩体亮度塌 0-5）
	var mp7mag: StandardMaterial3D = mk.call(Color(0.085, 0.088, 0.096),
			Color(0.095, 0.098, 0.105), 0.85, 0.35)
	return {
		"dark": mk.call(Color(0.10, 0.11, 0.125), Color(0.125, 0.14, 0.155)),
		"blued": mk.call(Color(0.08, 0.088, 0.12), Color(0.095, 0.11, 0.15)),
		# steel 收敛（2026-10 判图「银环/串色」）：alb 0.35→0.26、emission
		# 同步压档——亮钢仍比 blued/dark 亮一档提层次，顶灯直射不再翻白
		"steel": mk.call(Color(0.115, 0.125, 0.14), Color(0.12, 0.13, 0.145)),
		"polymer": mk.call(Color(0.10, 0.105, 0.115), Color(0.12, 0.125, 0.135), 0.85),
		"maggrey": mk.call(Color(0.07, 0.078, 0.10), Color(0.08, 0.088, 0.115)),
		# light/smoke 收敛（同判图案：浅灰大面翻白）
		"light": mk.call(Color(0.30, 0.30, 0.28), Color(0.24, 0.24, 0.22)),
		"smoke": mk.call(Color(0.26, 0.27, 0.255), Color(0.21, 0.215, 0.20)),
		"glass": mk.call(Color(0.15, 0.55, 0.75), Color(0.15, 0.55, 0.75), 0.3, 1.4),
		# ---- MP7 专用色（2026-10 三轮判图修正：金属件自发光 0.55+高光在
		#      打光下读成 #A8B0BE 亮银蓝——albedo 压深到 #2E3134、自发光降
		#      0.3、roughness 提 0.6；磨损银灰 #5B5D5F 仅留轨棱与枪口端）----
		#      mp7body 碳黑 #17171A / mp7metal 深灰金属 #2E3134 /
		#      mp7rail 轨齿亮灰 #494A4C / mp7mag 半透明匣 #3E4045×35% /
		#      mp7mark 刻度 #B8B8B8 / mp7red 暗红 #B32020 /
		#      mp7dark 刻槽 #101010 / mp7wear 磨损 #5B5D5F）----
		#      （2026-10「金属蓝白串色」判图修复曾把全系 glow 显式归 0
		#      （6d193b5 引入归 0、90cc58b 把匣 0.15 也归 0）——归 0 后贴
		#      掩体挡直射阳光，碳黑枪身只剩弱环境光、亮度塌 0-5 读作「被
		#      吞」，丢掉 4f79b10 三件套第三件「微自发光保暗处可读」。现
		#      恢复 0.35~0.45：emission 色沿用各材质原色（非旧缺省发光色）
		#      且量级低于旧串色版 0.55——只保暗处可读，不复发「蓝白发光件」）
		"mp7body": mk.call(Color(0.07, 0.07, 0.08), Color(0.08, 0.08, 0.09), 0.85, 0.4),
		"mp7metal": mk.call(Color(0.13, 0.14, 0.15), Color(0.145, 0.155, 0.165), 0.65, 0.35),
		"mp7rail": mk.call(Color(0.15, 0.153, 0.158), Color(0.165, 0.168, 0.172), 0.6, 0.4),
		"mp7mag": mp7mag,
		"mp7mark": mk.call(Color(0.45, 0.45, 0.45), Color(0.38, 0.38, 0.38), 0.6, 0.35),
		"mp7red": mk.call(Color(0.702, 0.125, 0.125), Color(0.6, 0.11, 0.11), 0.6, 0.35),
		"mp7dark": mk.call(Color(0.063, 0.063, 0.063), Color(0.07, 0.07, 0.07), 0.8, 0.4),
		"mp7wear": mk.call(Color(0.19, 0.194, 0.198), Color(0.21, 0.214, 0.218), 0.5, 0.35),
	}


## 拼装闭包对（照 hd_guns.gd:510-534 模式，闭包捕获 root）：
## box=盒件（尺寸/位置/欧拉角/材质）、cyl=圆件（rz=顶半径/底半径/高）
static func _smg_rig(root: Node3D) -> Dictionary:
	var add_box := func(size: Vector3, pos: Vector3, rot_deg: Vector3,
			mat: Material) -> MeshInstance3D:
		var bm := BoxMesh.new()
		bm.size = size
		bm.material = mat
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.position = pos
		mi.rotation_degrees = rot_deg
		root.add_child(mi)
		return mi
	var add_cyl := func(rz: Vector3, pos: Vector3, rot_deg: Vector3,
			mat: Material) -> MeshInstance3D:
		var cm := CylinderMesh.new()
		cm.top_radius = rz.x
		cm.bottom_radius = rz.y
		cm.height = rz.z
		cm.radial_segments = 10
		cm.material = mat
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.position = pos
		mi.rotation_degrees = rot_deg
		root.add_child(mi)
		return mi
	return {"box": add_box, "cyl": add_cyl}


## 挂到指定父节点的盒件（枪身静置弹匣件用：独立命名节点下再拼 mesh，
## 便于探针/后续定位——弹匣形状件不与枪身散装 mesh 混淆）
static func _smg_box_at(parent: Node3D, size: Vector3, pos: Vector3,
		rot_deg: Vector3, mat: Material) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


## 手枪式后握把统一工厂（旧五枪/冲锋枪册/步枪册三段共用，倾角方向只在此
## 定义一处）：机匣后下方、扳机护圈正后那只握把——枪口朝 -Z 时下端朝
## +Z（玩家侧）后倾 tilt_deg（真实步枪手枪握把基准 15-25°）。内部落成
## rot.x = -tilt_deg：绕 +X 正转会把下端甩向 -Z（枪口侧）前倾，正是旧版
## 十二枪集体「向前倾」的方向根因。逐把只传 pos/材质/倾角/截面（缺省截面
## = 标准握把长宽比 0.038×0.098×0.054）
static func _add_grip(parent: Node3D, pos: Vector3, mat: Material,
		tilt_deg: float = 20.0, size: Vector3 = Vector3(0.038, 0.098, 0.054)) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.position = pos
	mi.rotation_degrees = Vector3(-tilt_deg, 0, 0)
	parent.add_child(mi)
	return mi

const AR_IDS := ["m4a1", "akm", "scarh", "m14", "asval", "k416", "an94", "sr25",
		"k437", "tenglong", "ash12", "mcxlt", "ar57", "mk47", "kc17"]
# m14（2026-10 商店枪 M14 射手步枪）：官方考证 DMR 并入步枪册——几何体在
# hd_gun_ar.gd _ar_m14（HDGunLib 高模件，枪体量比 SCAR-H 更长）
# asval（2026-10 商店枪 AS Val 特种突击步枪）：官方考证 9×39mm 亚音速一体
# 消音枪并入步枪册——几何体在 hd_gun_ar.gd _ar_asval（HDGunLib 高模件，
# 一体消音管约占全枪一半长）
# k416（2026-10 商店枪 K416 突击步枪）：官方考证 HK416 风格 5.56 突击步枪
# 并入步枪册——几何体在 hd_gun_ar.gd _ar_k416（HDGunLib 高模件，全长顶轨 +
# 两节肋条散热套筒护木 + 鸟笼消焰器）
# an94（2026-10 商店枪 AN-94 突击步枪）：S12 微光赛季新枪并入步枪册——几何
# 体在 hd_gun_ar.gd _ar_an94（HDGunLib 高模件，大型双室制退器 + 回转星形
# 觇孔表尺 + 右倾 AK-74 弧匣 + 侧折骨架托；超点射机制见 guns.cd_profile）
# sr25（2026-10 商店枪 SR25 射手步枪）：群星赛季新枪并入步枪册——几何体在
# hd_gun_ar.gd _ar_sr25（HDGunLib 高模件，KAC 浮置肋条护木 + 大直径战术
# 消音器 + 伸缩精准枪托；半自动 tap 门见 guns.gd auto=false）
# k437（2026-10-29 商店枪 K437 突击步枪）：烽火地带 S4 现役 .300 BLK 突击
# 步枪并入步枪册——几何体在 hd_gun_ar.gd _ar_k437（HDGunLib 高模件，斜槽
# 浮置护木 + 三角镂空骨架折叠托 + 前后翻折机械瞄具 + 出厂裸冠；与 K416
# 的区分 = 斜槽护木/骨架折叠托/.300 大弧弹匣）
# tenglong（2026-10-31 商店枪腾龙突击步枪）：国产 QBZ-191「191式」考证
# 并入步枪册——几何体在 hd_gun_ar.gd _ar_tenglong（HDGunLib 高模件，常规
# 有托双销机匣 + 银灰/黑双色调 + 全长平顶轨 + 多边形护木长条散热孔 +
# 4 档可调托 + 放倒翻折瞄具 + PMAG 风透明窗黄底板弧匣；与 QCQ171 的
# 区分 = 银灰机匣双色调/多边形护木/实心可调托（QCQ171 全黑+双杆银托））
# ash12（2026-11-01 商店枪 ASH-12 突击步枪）：12.7×55mm 无托重弹突击步枪
# 并入步枪册——几何体在 hd_gun_ar.gd _ar_ash12（HDGunLib 高模件，无托
# 布局弹匣井后置 + 粗壮一体机匣 + 提把式照门桥 + 两段式机匣盖压痕 +
# 多边形护木四面轨垂直前握把 + 大型双室制退器侧端面开孔 + 20 发后置
# 大弧匣；现实原型 ASh-12.7/ShAK-12，俄 FSB 特战 CQB 用枪——任务预设
# 「常规布局」不成立，三方一致图证据无托落件）
# mcxlt（2026-11-05 商店枪 MCX-LT 突击步枪）：三角洲 MCX-LT（现实原型 SIG
# MCX Spear LT 第三代「Light」轻量化 .300 BLK 9 寸 SBR）并入步枪册——
# 几何体在 hd_gun_ar.gd _ar_mcxlt（HDGunLib 高模件，全长一体顶轨 + 细长
# 八边形 M-LOK/圆孔护木 + 侧折伸缩双功能三角镂空托 + 默认大消音器「短管
# 长消音管」剪影；纯全自动不带 cd_profile/burst/trigger_delay——三角洲
# 无特殊机制；消音器为外观考证件，消音机制只认改枪台 sup_provider）
# ar57（2026-11-27 商店枪 AR57 突击步枪）：三角洲 S9「回响 Echo」赛季新
# 4 级 AR（国服名 AR57突击步枪；现实原型 AR-57 上机匣转换套件——P90 50
# 发弹匣自机匣顶部插入、空壳经原弹匣井向下前方抛出）并入步枪册——几何体
# 在 hd_gun_ar.gd _ar_ar57（HDGunLib 高模件，P90 式顶部横插 50 发长匣
# mag_ar57 独立命名节点〔全枪册唯一顶插匣 AR〕+ AR-15 下机匣空置弹匣井
# 抛壳通道 + 右壁封闭盖板 + 顶置后移拉机柄 + 四面包皮导轨护木 + 侧折
# 三角镂空托；射速 950rpm 为用户定案〔面板 900 注明于 guns.gd 条目〕，
# 纯全自动不带 cd_profile/burst/trigger_delay）
# mk47（2026-12-06 商店枪 MK47 突击步枪）：三角洲 S6 赛季新增在册 AR
# （CMMG Mutant 系混血枪——AK 机匣下段+AR 上机匣/护木/枪托/握把，
# 7.62×39mm）并入步枪册——几何体在 hd_gun_ar.gd _ar_mk47（HDGunLib 高
# 模件，★混血轮廓三段拼接〔AR 方形上机匣+铝护木通长轨 / AK 弹匣井前倾
# 12°+四段 15° 大弧弯匣 mag_mk47 独立命名节点 / AR 伸缩托+握把〕+ AK 式
# 大拨杆快慢机 + 前后小型机械瞄具立轨 + M-LOK 双排减重槽护木 + 斜切消焰
# 器；纯全自动不带 cd_profile/burst/trigger_delay）
# kc17（2026-12-24 商店枪 KC17 突击步枪）：三角洲 S5「破壁」赛季在册 AR
# （原型 AM-17 紧凑型突击步枪，5.45×39mm）并入步枪册——几何体在
# hd_gun_ar.gd _ar_kc17（HDGunLib 高模件，★紧凑 AK 系短管轮廓〔大平面方形
# 机匣 + 真镂空双排长槽聚合物护木 + 贯通皮卡汀尼导轨 37 齿 + 折叠护耳
# 准星/梯形照门座 + 鸟笼消焰器短枪管 + AK 式前弯 30 发匣 mag_kc17 独立命名
# 节点 + 套管式方箱枪托 + 带拇指托握把〕+ AK 式大拨杆快慢机 D 形座；纯全
# 自动不带 cd_profile/burst/trigger_delay；换弹手锚/井心/匣节点三处同源，
# 见 _ar_mag_of["kc17"] 与 HOLD_DELTA 注）


## id 是否属于步枪册（_build_gun_visual 的分发判据）
static func _ar_has(id: String) -> bool:
	return AR_IDS.has(id)


## 统一入口：按 id 拼一把枪身根；未知 id 返回空 Node3D（防御不崩）。
## 高模重建后几何体在 hd_gun_ar.gd（AR_LIB.build，HDGunLib 工具件拼装）——
## 本签名逐字不动（_build_gun_visual / test_huodai 顶点红线断言都走此处），
## 材质仍由 _ar_mats 传参注入（新文件零材质创建）
static func _ar_build(id: String) -> Node3D:
	return _ar_build_ex(id, false)


## _ar_build 的带参版（2026-12-21）：drum_detached = ASH-12 旋风导气套件的局内枪架
## 走「可拆弹鼓」——枪身不建鼓（原厂弹匣井是枪身件，照常在），弹鼓整体由 _mount_slot 另建挂换弹动画节点
## （见 _attach_drum_assy）。其余枪/路径恒 false，_ar_build 的签名与行为逐字不变
static func _ar_build_ex(id: String, drum_detached := false) -> Node3D:
	var bl := _bl_gun(id)
	if bl != null:
		return bl
	var mats := _ar_mats()
	# M14 专属配件解锁态随材质包传给枪匠（视觉件挂装；静态工厂无法读实例
	# provider——用 OS 环境变量 HD_M14_MODS 由 main/探针写入，缺省=原版）
	if id == "m14":
		var mods_env := OS.get_environment("HD_M14_MODS")
		mats["_m14_mods"] = {
			"foregrip": mods_env.contains("foregrip"),
			"extmag": mods_env.contains("extmag"),
		}
	elif id == "ash12":
		# ASH-12 旋风导气（2026-12-20 用户定案）：同一通道——解锁态 = 环境变量含
		# cyclone（与现有五个配件 id 互不为子串，contains 判定安全）。枪匠 _ar_ash12
		# 只读 _ash12_mods（本枪专名键；2026-12-21 造型定稿后收成一个，不再给
		# _m14_mods 同形键）
		var on_cy := OS.get_environment("HD_M14_MODS").contains("cyclone")
		mats["_ash12_mods"] = {"cyclone": on_cy}
		if on_cy and drum_detached:
			mats["_ash12_drum_detached"] = true
	return AR_LIB.build(id, mats)


## 弹匣动画节点覆盖（hd_guns 枪架局部坐标 = 枪身局部 × GUN_SCALE≈0.62 换算）：
## 返回 {"pos": Vector3, "size": Vector3, "show": bool}，缺省键由 hd_guns 用
## MAG_POS / 通用盒 0.055×0.17×0.09 / true 兜底。枪身上的弹匣井已按各 id 的
## 合同弹匣落点（÷0.62 反推）建模，动画匣顶恰好插进井口。
static func _ar_mag_of(id: String) -> Dictionary:
	match id:
		"akm":
			# 特征② 大弧度弯月 30 发匣（「山羊角」）：真匣是枪身建模件
			# （hd_gun_ar.gd mag_banana 独立命名节点 + HDGunLib.curved_mag
			# 四段 12° 弧，弧向前），动画匣隐（同 MP5/P90/MK4「匣形由枪身
			# 件表达」先例）；pos/size 保留 = 换弹手锚与掉匣替身缩放沿用
			# 原值（契约机制不变，只切 show）
			return {"pos": Vector3(0.02, -0.13, -0.15),
					"size": Vector3(0.05, 0.19, 0.08), "show": false}
		"scarh":
			# 特征⑤ 宽直体 20 发 7.62 匣：真匣是枪身建模件（mag_wide 独立
			# 命名节点 + curved_mag 三段 4° 微弧），动画匣隐；pos/size 保留
			return {"pos": Vector3(0.02, -0.13, -0.16),
					"size": Vector3(0.058, 0.20, 0.095), "show": false}
		"m4a1":
			# 特征⑦ 微弯梯形 STANAG 30 发直匣（弧度远小于 AKM）：真匣是
			# 枪身建模件（mag_stanag 独立命名节点 + curved_mag 三段 5°
			# 微弧），动画匣隐；pos/size = 原缺省兜底值 MAG_POS/通用盒
			# 逐字保留（原走 _ → {} 缺省分支，现显式化后仅 show 翻转）
			return {"pos": Vector3(0.02, -0.14, -0.16),
					"size": Vector3(0.055, 0.17, 0.09), "show": false}
		"m14":
			# 特征⑩ 黑色磷化 20 发钢直匣微前倾：真匣是枪身建模件（mag_dmr
			# 独立命名节点 + curved_mag 三段 5° 微弧），动画匣隐（照 scarh
			# 「匣形由枪身件表达」先例）；pos=换弹手锚（枪身局部匣中
			# (0,-0.095,-0.085)+Δ(0,0.006,-0.1568) 后 ×0.62 ≈ (0,-0.055,-0.150)）、
			# size=匣外形（掉匣替身缩放基准，同 scarh 口径用枪身局部原值）
			return {"pos": Vector3(0.0, -0.055, -0.150),
					"size": Vector3(0.042, 0.15, 0.072), "show": false}
		"asval":
			# 特征⑧ 40 发聚合物长弧匣（用户定案 40 发，匣体等比拉长）：真匣
			# 是枪身建模件（mag_val 独立命名节点 + curved_mag 四段 6° 微弧 +
			# 加密横肋），动画匣隐（照 scarh「匣形由枪身件表达」先例）；
			# pos=换弹手锚（枪身局部匣中段 (0,-0.19,-0.098)+Δ(0,0.006,-0.0768)
			# 后 ×0.62 ≈ (0,-0.114,-0.118)）、size=匣外形（掉匣替身缩放基准，
			# 同 m14 口径用枪身局部原值）
			return {"pos": Vector3(0.0, -0.114, -0.118),
					"size": Vector3(0.048, 0.245, 0.082), "show": false}
		"k416":
			# 特征⑧ STANAG 微弯聚合物 30 发匣（横向筋条刻度）：真匣是枪身
			# 建模件（mag_k416 独立命名节点 + curved_mag 三段 5° 微弧 + 横肋
			# ×3），动画匣隐（照 m4a1「匣形由枪身件表达」先例）；pos=换弹手锚
			# （枪身局部匣中 (0,-0.1455,-0.163)+Δ(0,0.008,-0.0768) 后 ×0.62
			# ≈ (0,-0.085,-0.149)）、size=匣外形（掉匣替身缩放基准，同 m14
			# 口径用枪身局部原值）
			return {"pos": Vector3(0.0, -0.085, -0.149),
					"size": Vector3(0.05, 0.175, 0.09), "show": false}
		"an94":
			# 特征⑥ AK-74 式 30 发弧匣明显向右倾斜 ~10°（机匣左侧布置复进簧
			# 让位——第二识别特征，文字资料为准）：真匣是枪身建模件
			# （mag_an94 独立命名节点整体绕 Z 转 10° + curved_mag 四段 13° 弧
			# 弧向前 + 横肋×3），动画匣隐（照 m4a1「匣形由枪身件表达」先例）；
			# pos=换弹手锚（枪身局部匣中段 (0.016,-0.146,-0.124)——x 分量 =
			# 右倾 sin10°×匣半长 0.09、z 含弧向前偏、+Δ(0,0.008,-0.0768) 后
			# ×0.62 ≈ (0.010,-0.086,-0.124)）、size=匣外形（掉匣替身缩放基准，
			# 同 m14 口径用枪身局部原值）
			return {"pos": Vector3(0.010, -0.086, -0.124),
					"size": Vector3(0.048, 0.18, 0.076), "show": false}
		"sr25":
			# 特征⑦ 20 发 7.62 直-微弧弹匣（平直略带弧度、侧面加强筋×3）：
			# 真匣是枪身建模件（mag_sr25 独立命名节点 + curved_mag 三段 4°
			# 微弧 + 横筋×3），动画匣隐（照 k416「匣形由枪身件表达」先例）；
			# pos=换弹手锚（枪身局部匣中段 (0,-0.1255,-0.149)+Δ(0,0.008,
			# -0.0768) 后 ×0.62 ≈ (0,-0.073,-0.138)）、size=匣外形（掉匣替身
			# 缩放基准，同 m14/k416 口径用枪身局部原值）
			return {"pos": Vector3(0.0, -0.073, -0.138),
					"size": Vector3(0.048, 0.155, 0.078), "show": false}
		"k437":
			# 特征⑥ 30 发 .300 BLK 大弧烟灰匣（弧度大于 STANAG、小于 AK，
			# 匣侧 DAF 白印 + 横肋×3）：真匣是枪身建模件（mag_k437 独立命名
			# 节点 + curved_mag 四段 8° 弧 + 横肋×3），动画匣隐（照 k416
			# 「匣形由枪身件表达」先例）；pos=换弹手锚（枪身局部匣中段
			# (0,-0.153,-0.162)——匣顶 -0.058 下行 2 段弧步、z 含 8° 弧向前
			# 偏，+Δ(0,0.008,-0.0768) 后 ×0.62 ≈ (0,-0.090,-0.148)）、
			# size=匣外形（掉匣替身缩放基准，同 k416 口径用枪身局部原值）
			return {"pos": Vector3(0.0, -0.090, -0.148),
					"size": Vector3(0.05, 0.19, 0.085), "show": false}
		"tenglong":
			# 特征⑦ 30 发 5.8×42mm PMAG 风弧匣（透明余弹观察窗 + 黄色底板 +
			# 横肋×2）：真匣是枪身建模件（mag_tenglong 独立命名节点 +
			# curved_mag 三段 6° 微弧 + 窗条 + 沙黄底板），动画匣隐（照 k437
			# 「匣形由枪身件表达」先例）；pos=换弹手锚（枪身局部匣中段
			# (0,-0.1455,-0.148)——匣顶 -0.058 下行半匣长 0.0875、z 含 6°
			# 弧向前偏，+Δ(0,0.008,-0.0768) 后 ×0.62 ≈ (0,-0.085,-0.139)）、
			# size=匣外形（掉匣替身缩放基准，同 k437 口径用枪身局部原值）
			return {"pos": Vector3(0.0, -0.085, -0.139),
					"size": Vector3(0.05, 0.175, 0.086), "show": false}
		"ash12":
			# 特征⑥ 20 发 12.7×55mm 大容量弧形（略弯）弹匣（后置无托井、
			# 两面横肋×2）：真匣是枪身建模件（mag_ash12 独立命名节点 +
			# curved_mag 三段 7° 微弧 + 横肋×2），动画匣隐（照 k437「匣形由
			# 枪身件表达」先例）；pos=换弹手锚（枪身局部匣中段
			# (0,-0.1355,0.194)——无托井 z +0.20 的匣顶 -0.058 下行半匣长
			# 0.0775、z 含 7° 弧向前偏，+Δ(0,0.008,-0.0768) 后 ×0.62 ≈
			# (0,-0.079,0.073)）、size=匣外形（掉匣替身缩放基准，同 k437
			# 口径用枪身局部原值）
			# 旋风导气 60 发弹鼓（2026-12-21 造型件；静态工厂读不到实例 provider，
			# 照 _ar_build 读 HD_M14_MODS 环境变量分流——环境变量为空走下面的原厂
			# 返回值，一字不动）：换弹手锚落到弹鼓上。运行时口径（2026-12-21 独立复审
			# 修正，回归「弹鼓换弹手锚」同式）：_mount_slot 把动画匣节点挂在「表值 pos +
			# Δ×GUN_SCALE」（_mount_slot 的 mag_pos += hold_off），握匣点 = 该节点 +
			# HAND_GRIP_OFF（_update_reload_hand），换回建枪坐标 = (pos + Δ×0.62 +
			# HAND_GRIP_OFF) ÷ 0.62 − Δ。取握匣点 = 鼓心 (0,-0.176,0.20)（2026-12-21/22
			# 用户定案：弹匣颈不加长、增高架去掉——弹鼓直接顶到原厂弹匣井底，鼓与枪身
			# 之间无任何套件自加的连接件）反推锚 = (0,-0.0542,0.094)。size=鼓外包（厚
			# 0.138 含摇柄 × 轮缘外径 0.169 × 0.169，枪身局部原值 = ash12_drum 节点包围盒
			# 实测 -0.0606..0.0775 / ±0.0845）——鼓形掉落替身同尺寸（_drum_fall_mesh）
			if OS.get_environment("HD_M14_MODS").contains("cyclone"):
				return {"pos": Vector3(0.0, -0.0542, 0.094),
					"size": Vector3(0.138, 0.169, 0.169), "show": false}
			return {"pos": Vector3(0.0, -0.079, 0.073),
				"size": Vector3(0.054, 0.155, 0.102), "show": false}
		"mcxlt":
			# 特征⑦ 30 发 .300 BLK 弧形黑聚合物匣（近似 STANAG 但弧度略大、
			# 两面横肋×3）：真匣是枪身建模件（mag_mcxlt 独立命名节点 +
			# curved_mag 四段 8.5° 弧——R2 验收「读作比 STANAG 略直」从 7°
			# 提到 8.5°，落验收指定 8-9° 档），动画匣隐（照 k437「匣形由
			# 枪身件表达」先例）；pos=换弹手锚（枪身局部匣中段 (0,-0.148,
			# -0.166)——匣顶 -0.058 下行 2 段弧步、z 含弧向前偏（8.5° 与
			# 7° 差 ≈2mm 在手锚容差内，原值沿用），+Δ(0,0.008,-0.0768) 后
			# ×0.62 ≈ (0,-0.087,-0.151)）、size=匣外形（掉匣替身缩放基准，
			# 同 k437 口径用枪身局部原值）
			return {"pos": Vector3(0.0, -0.087, -0.129),   # 2026-11-05 井匣后移 35mm 手锚随动（-0.151+0.035×0.62）
					"size": Vector3(0.050, 0.180, 0.088), "show": false}
		"ar57":
			# 特征① P90 式 50 发顶部横插长匣（全枪册唯一顶插匣 AR）：真匣是
			# 枪身建模件（mag_ar57 独立命名节点 + 扁平长匣盒 + 两面黄铜条 +
			# CAL 5.7×28MM 白刻印——匣形由枪身件表达），动画匣隐（照 p90
			# mag_top 顶匣先例——换弹沿上插路径：手锚自动到机匣顶部）；pos=
			# 换弹手锚（枪身局部匣中段 (0,0.098,-0.06)——匣在机匣上方，
			# 匣顶 0.117 下行半匣高 0.019，+Δ(0,0.008,-0.0768) 后 ×0.62 ≈
			# (0,0.066,-0.085)）、size=匣外形（掉匣替身缩放基准，顶匣横长
			# 盒同 p90 口径）
			return {"pos": Vector3(0.0, 0.066, -0.085),
					"size": Vector3(0.056, 0.038, 0.30), "show": false}
		"mk47":
			# ★② 7.62×39 大弧度长弯弹匣（匣节点前倾 12° + 五段 7° 弧总
			# 包络 47° 尖端角——R23 长匣 0.200 保持；R25 验收「匣身偏宽
			# 厚」终裁：匣长 0.200→0.190 回收 5%+格 7→5（每段 5°→7° 半
			# 径 0.327→0.311 保持大弧），匣底 y -0.197 远低于握把底缘
			# 7.9cm、前扫 z -0.152 贴 img_01 大弧长弯匣；R30/R32 两度校
			# 准终值 0.225 加长 18% 大弧长弯）：真匣是枪身建
			# 模件（mag_mk47 独立命名节点 + curved_mag 五段 7° 弧弧向前
			# + 浅嵌线横筋 7 条（R28 减半加密 0.002）+ 纵棱×2×7，正面素
			# 面无贴字），动画匣隐（照
			# akm「匣形由枪身件表达」先例）；pos=换弹手锚（枪身局部匣 4
			# 段弧步点旋转 12° 后 (0,-0.190,-0.138)——含前倾，+Δ(0,0.008,
			# -0.0768) 后 ×0.62 ≈ (0,-0.115,-0.133)）、size=匣外形（掉匣
			# 替身缩放基准，含弧前偏外包盒）
			return {"pos": Vector3(0.0, -0.099, -0.111),
					"size": Vector3(0.059, 0.210, 0.080), "show": false}
		"kc17":
			# ★ AK 式前弯 30 发弹匣（mag_kc17 独立命名节点 @(0,-0.0194,-0.1126)
			# Rx8.64，10 段折角 2.5° 累进到 22.5° 弧向前）：真匣是枪身建模件，
			# 动画匣隐（照 akm/mk47「匣形由枪身件表达」先例）；pos=换弹手锚，
			# 与握持点同源：建枪坐标握持点 G = 节点 + Rx(8.64)·(0,-0.10906,
			# -0.00985) = (0,-0.12574,-0.13872)（匣身中段、匣轴面上，匣轴随
			# img 行扫后移 1.6mm 同步），_mount_slot 把动画匣节点挂在
			# 「表值 pos + Δ×GUN_SCALE」、握匣点 = 节点 + HAND_GRIP_OFF，枪身
			# 根缩放 0.62 + 子节点出厂平移 Δ → pos = G×0.62 − HAND_GRIP_OFF
			# = (0,-0.02296,-0.11601)；size=匣外形（掉匣替身缩放基准：建枪
			# 坐标包围盒 x ±0.017 / y -0.2257~-0.0079 / z -0.2179~-0.0681）
			return {"pos": Vector3(0.0, -0.023, -0.116),
					"size": Vector3(0.034, 0.218, 0.150), "show": false}
	return {}


## 机瞄/镜座挂点 (my, mz, fz)（枪身局部，喂 hd_guns._scope_visual）：
## my 按各枪最高件给值（M4A1 提把顶 / AKM 准星翼 / SCAR 顶轨齿尖），
## 数值为计划 interfaces 定的初值，截图验收时可整体微调
static func _ar_scope_anchor(id: String) -> Vector3:
	match id:
		"m4a1":
			return Vector3(0.085, -0.06, -0.38)
		"akm":
			return Vector3(0.07, -0.04, -0.40)
		"scarh":
			return Vector3(0.09, -0.08, -0.45)
		"m14":
			# 机匣顶 0.076 / 照门觇孔板顶 0.110——镜座挂机匣中段（真实
			# 准星/照门为建模件，iron 不叠兜底机瞄片，见 _finish_gun）
			return Vector3(0.08, -0.05, -0.40)
		"asval":
			# (my, mz, fz) = 镜座安装面高 0.08（防尘盖顶 0.078）/ 镜体中心
			# z -0.04（机匣中后段）/ 前准星 z -0.52——前柱准星与 U 型缺口
			# 照门均为建模件（考证超长瞄准基线），iron 不叠兜底机瞄片，
			# 见 _finish_gun
			return Vector3(0.08, -0.04, -0.52)
		"k416":
			# (my, mz, fz) = 镜座安装面高 0.083（全长顶轨楔齿尖）/ 镜体中心
			# z -0.06（机匣中段）/ 前准星 z -0.49（导气座折叠准星）——折叠
			# 准星 + 折叠照门均为建模件（ref_01 机匣顶部红点镜挂点），iron
			# 不叠兜底机瞄片，见 _finish_gun
			return Vector3(0.083, -0.06, -0.49)
		"an94":
			# (my, mz, fz) = 镜座安装面高 0.068（聚合物外壳顶面上沿——原型无
			# 皮卡汀尼顶轨，瞄具走左置侧导轨，本作挂点统一放壳顶平台，星形
			# 表尺在更后位 0.045 让位）/ 镜体中心 z -0.06（机匣中段）/ 前准星
			# z -0.558（制退器后准星座柱）——柱形准星 + 星形转盘觇孔均为考证
			# 建模件，iron 不叠兜底机瞄片，见 _finish_gun
			return Vector3(0.068, -0.06, -0.558)
		"sr25":
			# (my, mz, fz) = 镜座安装面高 0.083（全长顶轨楔齿尖，k416 同值）/
			# 镜体中心 z -0.06（机匣中段）/ 前准星 z -0.48（护木前端折叠立式
			# 准星）——折叠准星 + 尾部轨上折叠觇孔照门均为建模件（ref_04 特
			# 写），iron 不叠兜底机瞄片，见 _finish_gun
			return Vector3(0.083, -0.06, -0.48)
		"k437":
			# (my, mz, fz) = 镜座安装面高 0.083（全长顶轨楔齿尖，k416/sr25
			# 同值）/ 镜体中心 z -0.06（机匣中段）/ 前准星 z -0.44（护木前端
			# 翻折准星）——前后翻折式机械瞄具均为建模件（ref_04/07/10 出厂
			# 自带），iron 不叠兜底机瞄片，见 _finish_gun；改装镜走通用 else
			# 挂载（红点/全息 + 增高架生态自动可装）
			return Vector3(0.083, -0.06, -0.44)
		"tenglong":
			# (my, mz, fz) = 镜座安装面高 0.083（全长银灰顶轨楔齿尖，k416/
			# k437/sr25 同值）/ 镜体中心 z -0.06（机匣中段）/ 前准星 z -0.435
			# （护木前端放倒翻折准星）——前后翻折式机械瞄具均为放倒态建模
			# 件（ref_01「平时放倒让位光学镜」），iron 不叠兜底机瞄片，见
			# _finish_gun；改装镜走通用 else 挂载（红点/全息 + 增高架生态
			# 自动可装；列装 QMK-152 3× 棱镜镜按工程纪律不自带倍率）
			return Vector3(0.083, -0.06, -0.435)
		"ash12":
			# (my, mz, fz) = 镜座安装面高 0.099（全长顶轨楔齿尖——粗壮机匣
			# + 两段盖叠高后的高轨面，比 k416 0.083 高一档）/ 镜体中心
			# z -0.08（机匣中段，让位后段提把式照门桥）/ 前准星 z -0.36
			# （护木前端轨上展开准星）——前准星 + 桥内觇孔环均为考证建模件
			# （ref_06 提把桥），iron 不叠兜底机瞄片，见 _finish_gun；改装镜
			# 走通用 else 挂载（红点/全息 + 增高架生态自动可装——严禁 sr25
			# 式 pass 分支吞镜）
			return Vector3(0.099, -0.08, -0.36)
		"mcxlt":
			# (my, mz, fz) = 镜座安装面高 0.083（全长一体顶轨楔齿尖，k416/
			# k437/sr25/tenglong 同值——「贯穿枪身上缘的连续直线」轨齿顶
			# 齐平）/ 镜体中心 z -0.06（机匣中段——游戏 ref_03「顶部导轨
			# 中前段常装紧凑红点/全息」）/ 前准星 z -0.29（护木前端轨上放倒
			# 翻折准星）——前后放倒翻折机械瞄具均为建模件（tenglong 放倒
			# 先例），iron 不叠兜底机瞄片，见 _finish_gun；改装镜走通用
			# else 挂载（红点/全息 + 增高架生态自动可装——严禁 sr25 式
			# pass 分支吞镜）
			return Vector3(0.083, -0.06, -0.29)
		"ar57":
			# (my, mz, fz) = 镜座安装面高 0.127（顶轨楔齿尖——P90 式顶插匣
			# 把轨面抬高一档，0.083 步枪档之上加顶匣 0.038 高+嵌入量；ref_03
			# 光学镜即骑匣顶轨）/ 镜体中心 z -0.06（机匣中段、顶匣正上方——
			# ref_03 Optic 槽位同位）/ 前准星 z -0.41（轨前端直立准星）——
			# 前直立准星 + 弹匣盒后方折叠平贴照门均为考证建模件（ref_02/
			# ref_05），iron 不叠兜底机瞄片，见 _finish_gun；改装镜走通用
			# else 挂载（红点/全息 + 增高架生态自动可装——严禁 sr25 式
			# pass 分支吞镜）
			return Vector3(0.127, -0.06, -0.41)
		"mk47":
			# (my, mz, fz) = 镜座安装面高 0.112（全长顶轨密排楔齿尖——
			# k416/k437/
			# sr25/mcxlt 同档 0.083 档上微抬，AR 平顶贯通轨上缘一条直线）/
			# 镜体中心 z -0.06（机匣中段——AR 镜桥通用挂位）/ 前准星 z
			# -0.605（导轨前端立起小型准星；R5 ★1 护木顶到消焰器根随动
			# -0.465→-0.605）——前后小型机械瞄具均为考证建模件（features
			# ③ img_01
			# 前后各一立轨），iron 不叠兜底机瞄片，见 _finish_gun；改装镜走
			# 通用 else 挂载（红点/全息 + 增高架生态自动可装——严禁 sr25 式
			# pass 分支吞镜）
			return Vector3(0.112, -0.06, -0.605)
		"kc17":
			# (my, mz, fz) = 镜座安装面高 0.0727（贯通顶轨楔齿尖 0.07275——轨顶
			# 高出枪膛轴 0.060，比 k416 0.083 低一档的紧凑轨）/ 镜体中心 z -0.09
			# （机匣中前段轨位：前让位拉机柄 z -0.19、后让位照门座 z 0.014；
			# img_02/03 红点/全息即挂此段）/ 前准星 z -0.354（护木前段轨上立起
			# 的护耳准星柱）——前准星 + 后梯形照门座均为考证建模件（img_01），
			# iron 不叠兜底机瞄片，见 _finish_gun；改装镜走通用 else 挂载
			# （红点/全息 + 增高架生态自动可装——严禁 sr25 式 pass 分支吞镜）
			return Vector3(0.0727, -0.09, -0.354)
	return Vector3(0.085, -0.1, -0.42)   # 兜底 = M7 机瞄位


## ---------------- 内部：步枪册材质工厂（三枪高模几何在 hd_gun_ar.gd） ----------------


## 材质工厂：dark/wood/steel/fde/walnut 五种参数照抄 hd_guns.gd 的
## _build_gun_visual 材质段（一律 no_depth_test + render_priority 10 +
## 微自发光保暗处可读）；另加本文件新枪专用三种：polymer 纯黑聚合物（M4A1
## 全黑件）/ blued 深灰蓝钢（AKM 冲压机匣）/ bakelite 橙棕电木（AKM 握把）；
## 再加 M14 射手步枪专用五色（m14walnut/m14fg/m14steel/m14black/m14dark，
## 官方考证配色分区，见函数内 m14 段注释）
static func _ar_mats() -> Dictionary:
	# 2026-10 判图收敛：glow 0.55→0.42（顶灯/vm_sun 直射下深色面整片翻白
	# ——「白盘/发光白面/串色」案，同 _smg_mats 头注）；steel/fde/walnut
	# 压档——亮钢不再银白、FDE/胡桃木保色深一档，层次关系不变
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.10, 0.11, 0.125)
	dark.metallic_specular = 0.1
	dark.no_depth_test = true
	dark.render_priority = 10
	dark.emission_enabled = true
	dark.emission = Color(0.125, 0.14, 0.155)
	dark.emission_energy_multiplier = 0.32
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.10, 0.072, 0.048)
	wood.metallic_specular = 0.1
	wood.no_depth_test = true
	wood.render_priority = 10
	wood.emission_enabled = true
	wood.emission = Color(0.09, 0.06, 0.035)
	wood.emission_energy_multiplier = 0.32
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.115, 0.125, 0.14)
	steel.metallic_specular = 0.1
	steel.no_depth_test = true
	steel.render_priority = 10
	steel.emission_enabled = true
	steel.emission = Color(0.12, 0.13, 0.145)
	steel.emission_energy_multiplier = 0.32
	var fde := StandardMaterial3D.new()   # 沙 tan FDE（SCAR-H 机匣/托体；M7 2026-12-07 重做改全黑后不再对照）
	fde.albedo_color = Color(0.30, 0.25, 0.175)
	fde.metallic_specular = 0.1
	fde.no_depth_test = true
	fde.render_priority = 10
	fde.emission_enabled = true
	fde.emission = Color(0.23, 0.195, 0.13)
	fde.emission_energy_multiplier = 0.32
	var walnut := StandardMaterial3D.new()   # 胡桃木（AKM 木质三件套）
	walnut.albedo_color = Color(0.10, 0.072, 0.048)
	walnut.roughness = 0.85
	walnut.metallic_specular = 0.1
	walnut.no_depth_test = true
	walnut.render_priority = 10
	walnut.emission_enabled = true
	walnut.emission = Color(0.09, 0.062, 0.043)
	walnut.emission_energy_multiplier = 0.32
	var polymer := StandardMaterial3D.new()   # 纯黑聚合物（M4A1 全黑主体）
	polymer.albedo_color = Color(0.07, 0.075, 0.085)
	polymer.roughness = 0.85
	polymer.metallic_specular = 0.1
	polymer.no_depth_test = true
	polymer.render_priority = 10
	polymer.emission_enabled = true
	polymer.emission = Color(0.1, 0.105, 0.115)
	polymer.emission_energy_multiplier = 0.32
	var blued := StandardMaterial3D.new()   # 深灰蓝钢（AKM 冲压机匣/枪管）
	blued.albedo_color = Color(0.15, 0.16, 0.185)
	blued.metallic_specular = 0.1
	blued.no_depth_test = true
	blued.render_priority = 10
	blued.emission_enabled = true
	blued.emission = Color(0.185, 0.195, 0.22)
	blued.emission_energy_multiplier = 0.32
	var bakelite := StandardMaterial3D.new()   # 橙棕电木（AKM 下置握把）
	bakelite.albedo_color = Color(0.37, 0.20, 0.095)
	bakelite.roughness = 0.8
	bakelite.metallic_specular = 0.1
	bakelite.no_depth_test = true
	bakelite.render_priority = 10
	bakelite.emission_enabled = true
	bakelite.emission = Color(0.28, 0.155, 0.078)
	bakelite.emission_energy_multiplier = 0.32
	# ---- M14 射手步枪专用五色（2026-10 商店枪，官方考证配色分区；mk 闭包
	#      照 _smg_mats/_lmg_mats 先例，glow 0.32 同本工厂家族口径）----
	#      m14walnut 胡桃木托 #6B4A32（emission=木纹暗部 #4E3524）/
	#      m14fg 玻纤棕护木 #7A5C43 / m14steel 磷化深灰钢 #3A3D40 /
	#      m14black 近黑细节件 #1F2124（消焰器/弹匣/照门）/ m14dark 哑光黑
	#      小件 #26282B（背带环/快慢机/扳机，roughness 0.9 哑光）
	#      roughness 口径对齐本工厂老八色（全部不设=1.0 全粗糙）：m14steel
	#      首轮判图自查曾设 0.5 半光泽——机匣后端面/护圈底梁正对镜头+vm_fill
	#      的面宽镜面高光整面爆白（读作「白色异物」），提回 0.95 消 specular；
	#      emission 同步收回家族比例 ≈1.1× albedo（首版 #5C6065=1.59× 抬底亮，
	#      「棱线高光」意图降为微提，端面不再发白）
	var mk14 := func(c: Color, e: Color, rough := 0.95) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		m.metallic_specular = 0.1
		m.no_depth_test = true
		m.render_priority = 10
		m.emission_enabled = true
		m.emission = e
		m.emission_energy_multiplier = 0.32
		return m
	# 注：Callable.call() 回 Variant——这里必须显式注类型（:= 推断自 Variant
	# 会被「warning treated as error」拦下，见 _smg_mats 的 mp7mag 先例）
	var m14walnut: StandardMaterial3D = mk14.call(Color(0.42, 0.29, 0.196),
			Color(0.306, 0.208, 0.141), 0.8)
	var m14fg: StandardMaterial3D = mk14.call(Color(0.478, 0.361, 0.263),
			Color(0.34, 0.26, 0.19), 0.75)
	var m14steel: StandardMaterial3D = mk14.call(Color(0.227, 0.239, 0.251),
			Color(0.25, 0.262, 0.276), 0.95)
	var m14black: StandardMaterial3D = mk14.call(Color(0.122, 0.129, 0.141),
			Color(0.15, 0.16, 0.175), 0.6)
	var m14dark: StandardMaterial3D = mk14.call(Color(0.149, 0.157, 0.169),
			Color(0.17, 0.18, 0.195), 0.9)
	# ---- 腾龙突击步枪专用银灰机匣色（2026-10-31 商店枪·R1 验收修复：判读
	#      三次均「远达不到明显银灰」——腾龙原引 m14steel 磷化深灰 #3A3D40
	#      在 vm 光照（vm_sun 0.55 + ambient 0.58）下读作深灰/黑剪影，与黑
	#      配件 polymer #121315 双色调不可辨。腾龙考证③「游戏渲染银灰机匣
	#      + 黑色护木/枪托」要求机匣第一眼可辨，立专用色 tlsteel 铝合金银灰
	#      #8B9299：albedo 0.545 级——介于 vwear 冷灰磨损 0.431 与 kmark 白
	#      刻印 0.616 之间，对 polymer 黑件反差 ≈7.8×；emission 家族比例
	#      ≈1.1× albedo；roughness 0.9 消端面镜面爆白（m14steel 首轮 0.5
	#      半光泽端面爆白教训）。只腾龙 _ar_tenglong 引用，m14steel 本身
	#      与 M14 等其他枪零改动）----
	var tlsteel: StandardMaterial3D = mk14.call(Color(0.545, 0.573, 0.608),
			Color(0.60, 0.63, 0.665), 0.9)
	# ---- AS Val 特种突击步枪专用五色（2026-10 商店枪，官方考证配色；mk14
	#      闭包同参复用——glow 0.32 家族口径，暗处可读三件套不缺）----
	#      vsteel 黑色磷化钢 #1B1D1F（机匣/消音器/枪托骨架，rough 0.95 消
	#      端面镜面爆白——同 m14steel 教训）/ vpolym 哑光碳黑聚合物 #26282A
	#      （握把/弹匣/胶垫，rough 0.85 哑光）/ vplum 老化梅棕 #4A342B
	#      （护木锥罩，考证「黑或老化梅棕」取梅棕招牌色）/ vwear 冷灰磨损
	#      #6E7378（棱边露金属/滑动游标）/ vcover 防尘盖磨损高光 #3A3D40
	#      （旧枪面盖板）
	var vsteel: StandardMaterial3D = mk14.call(Color(0.106, 0.114, 0.122),
			Color(0.118, 0.126, 0.134), 0.95)
	var vpolym: StandardMaterial3D = mk14.call(Color(0.149, 0.157, 0.165),
			Color(0.165, 0.174, 0.183), 0.85)
	var vplum: StandardMaterial3D = mk14.call(Color(0.290, 0.204, 0.169),
			Color(0.32, 0.224, 0.186), 0.8)
	var vwear: StandardMaterial3D = mk14.call(Color(0.431, 0.451, 0.471),
			Color(0.474, 0.496, 0.518), 0.6)
	var vcover: StandardMaterial3D = mk14.call(Color(0.227, 0.239, 0.251),
			Color(0.25, 0.262, 0.276), 0.95)
	# ---- K416 突击步枪专用白刻字色（2026-10 商店枪，官方考证特征⑥：机匣
	#      侧面白色刻字厂标 AMET + 编号刻印；mk14 闭包同参复用）——近白灰
	#      #9DA2A8，黑枪身上读「白色激光刻印」、不刺眼
	var kmark: StandardMaterial3D = mk14.call(Color(0.616, 0.635, 0.659),
			Color(0.678, 0.698, 0.722), 0.6)
	# ---- ASH-12「强化高速旋风导气」套件专用三色（2026-12-21 造型件；mk14 闭包同参
	#      复用——glow 0.32 家族口径，no_depth_test/priority 10 满足 29f 表面审计）。
	#      为什么另立键：ASH-12 全枪哑光黑（dark/polymer 0.07~0.10 级），靶场灯光
	#      偏暗，黑件加黑件读不出「装了很贵的配件」——套件件必须与枪身拉开明度
	#      层次。只在 hd_gun_ar.gd _ar_ash12 的 cyclone 解锁分支引用，原厂分支零
	#      引用（原厂指纹门禁 probe_stock_fp 不受影响）：
	#      cycsteel 旋风件钛白亮钢（albedo 0.46——首版 0.60 在 probe_gallery 近摄里
	#               法兰/导管顶面烤到近纯白、面间明暗拉不开，读成「白塑料块」；
	#               压到 0.46 仍比黑枪身亮 5~6 倍、比鼓体 drumsteel 亮近一倍：
	#               导气调节器/导管是细件，整枪视图里靠明度跳出来，近摄又要留出
	#               受光面/侧面的明暗差。emission 家族比例 ≈1.13×；roughness 0.9
	#               消端面镜面爆白——m14steel 首轮 0.5 半光泽端面爆白教训同款）
	#      cycblue  套件强调蓝（三角洲 HVK 旋风系视觉语言「银白壳体 + 克制亮蓝
	#               点缀」的转译；只落两道细环——导气调节器蓝环 + 弹鼓轮毂蓝环，
	#               同色呼应读成一套）
	#      drumsteel 深灰钢（albedo 0.255——比黑枪身高一档半、比 cycsteel 暗近一半：
	#               弹鼓鼓体是大面积件，用深灰压住不抢导气件，亮色只留轮毂/
	#               摇柄/轮缘等细节；导气件的收口箍/接口块/集气座也用它——首版
	#               这些块全用亮钢，和导管连成一圈白框（看图「Π 形白框」），分材质
	#               后亮件只剩调节器与导管，层次才读得出「件」与「座」）
	var cycsteel: StandardMaterial3D = mk14.call(Color(0.46, 0.474, 0.496),
			Color(0.52, 0.536, 0.56), 0.9)
	var cycblue: StandardMaterial3D = mk14.call(Color(0.09, 0.38, 0.80),
			Color(0.10, 0.42, 0.88), 0.7)
	var drumsteel: StandardMaterial3D = mk14.call(Color(0.255, 0.265, 0.282),
			Color(0.285, 0.296, 0.314), 0.9)
	#      drumface 中灰钢鼓面（albedo 0.345——2026-12-21 独立终审「鼓面底色提亮一档」：
	#               侧视图里 drumsteel 鼓面亮度与背景墙一样，远看像平圆盘；比鼓体
	#               亮一档、比 cycsteel 暗近一档，只落两片鼓面，鼓腰仍用 drumsteel）
	var drumface: StandardMaterial3D = mk14.call(Color(0.345, 0.355, 0.372),
			Color(0.385, 0.396, 0.414), 0.88)
	return {"dark": dark, "steel": steel, "wood": wood, "fde": fde,
			"walnut": walnut, "polymer": polymer, "blued": blued,
			"bakelite": bakelite, "m14walnut": m14walnut, "m14fg": m14fg,
			"m14steel": m14steel, "m14black": m14black, "m14dark": m14dark,
			"tlsteel": tlsteel,
			"vsteel": vsteel, "vpolym": vpolym, "vplum": vplum,
			"vwear": vwear, "vcover": vcover, "kmark": kmark,
			"cycsteel": cycsteel, "cycblue": cycblue, "drumsteel": drumsteel, "drumface": drumface}


## ================= 枪匠·机枪册（m250 SIG XM250 / qjb201 国产 QJB-201 /
## m3 三角洲 S12「微光」赛季 M3 通用机枪·原型 MG3） =================
## 6.8×51mm / 5.8×42mm / 7.62×51mm 三把弹链机枪：几何体在 hd_gun_lmg.gd
## （LMG_LIB 路径 preload，不走裸全局名——同 hd_gunlib/hd_gun_ar 先例：新
## 文件必须随收尾提交入库，否则门槛快照 preload 会失(FILE)）；材质走
## _lmg_mats 工厂传参注入（新文件零材质创建）。弹链袋/弹箱/镜座挂点契约与
## 步枪册同口径：_lmg_mag_of 动画匣隐（m250 mag_pouch 软链袋 / qjb201
## mag_qjb201 硬弹箱 / m3 mag_m3 迷彩软弹箱独立命名节点表达静置外形）、
## _lmg_scope_anchor 顶轨挂点。
## BATTLE_GUNS 的 lmg（大战场兵种配发枪）不在本册、原链路零改动。

const LMG_IDS := ["m250", "qjb201", "m3"]


## id 是否属于机枪册（_build_gun_visual 分发用）
static func _lmg_has(id: String) -> bool:
	return LMG_IDS.has(id)


## 统一入口：按 id 拼一把枪身根；未知 id 返回空 Node3D（防御不崩）。
## 高模重建后几何体在 hd_gun_lmg.gd（LMG_LIB.build，HDGunLib 工具件拼装）——
## 签名同 _ar_build 口径（_build_gun_visual / test_huodai 顶点红线断言都走
## 此处），材质仍由 _lmg_mats 传参注入（新文件零材质创建）
static func _lmg_build(id: String) -> Node3D:
	var bl := _bl_gun(id)
	if bl != null:
		return bl
	return LMG_LIB.build(id, _lmg_mats())


## 弹匣动画节点覆盖（hd_guns 枪架局部坐标 = 枪身局部 × GUN_SCALE≈0.62 换算）：
## 75 发软式弹链袋是枪身建模件（hd_gun_lmg.gd mag_pouch 独立命名节点 +
## 倒角盒堆叠软袋质感），动画匣隐（同 MK4/AR 三枪「匣形由枪身件表达」先例，
## 方形软袋也无直盒可替）；pos=袋中段（换弹手抓握锚，袋顶枪身局部
## y -0.053 ×0.62 ≈ -0.033 对齐锚顶）、size=袋外形 ×0.62（掉匣替身缩放基准）
static func _lmg_mag_of(id: String) -> Dictionary:
	match id:
		"m250":
			return {"pos": Vector3(0.0, -0.125, -0.053),
					"size": Vector3(0.049, 0.095, 0.066), "show": false}
		"qjb201":
			# 75 发硬弹箱（mag_qjb201 独立命名节点：箱顶中心枪身局部
			# (0,-0.023,-0.11)——R5 2026-11-03 下探 14mm 让提手净空；
			# R1 弹箱加大 0.094×0.135×0.190 后同步——size=新箱外形 ×0.63
			# 掉匣替身缩放基准、pos 箱中下段换弹手锚按深度比例下移
			# （随 R5 下探 -0.062→-0.076），m250 契约同式）
			return {"pos": Vector3(0.0, -0.076, -0.062),
					"size": Vector3(0.059, 0.085, 0.120), "show": false}
		"m3":
			# 60 发迷彩软式平衡弹箱（mag_m3 独立命名节点：箱顶中心枪身局部
			# (-0.014,-0.016,-0.075)——箱顶嵌入机匣底挂框内 2mm（MCX-LT
			# 对齐教训：井/匣/手锚三处同源，箱轨始终相连不悬空）；
			# size=袋外形 0.088×0.155×0.120 ×0.62 掉匣替身缩放基准、
			# pos 袋中下段换弹手锚按深度比例下移，m250/qjb201 契约同式）
			return {"pos": Vector3(-0.009, -0.100, -0.047),
					"size": Vector3(0.055, 0.096, 0.074), "show": false}
	return {}


## 机瞄/镜座挂点 (my, mz, fz)（枪身局部，喂 hd_guns._scope_visual）：
## my 对齐各枪最高件下沿附近——开镜 AABB 量顶不悬空（mk4 口径）
static func _lmg_scope_anchor(id: String) -> Vector3:
	match id:
		"m250":
			## 顶轨齿顶 0.083 / 机匣中后段（供弹盖后）/ 护木前段——裸顶轨
			## （考证清单⑬：XM157 整体省略，镜座挂点照 mk4 写法）
			return Vector3(0.08, -0.12, -0.5)
		"qjb201":
			## 顶轨齿顶 0.0745 / 机匣中后段（供弹盖后）/ 护套前段——裸顶轨
			## （考证清单⑬：QMK-204 3x 镜整体省略，镜座挂点照 m250 写法）
			return Vector3(0.072, -0.12, -0.5)
		"m3":
			## 顶轨齿顶 0.080 / 机匣中后段（放倒表尺后 z 0.01——给机匣前部
			## 放倒觇孔表尺 z -0.103 让位，改装镜不与瞄具件穿插）/ 护筒前段
			## ——裸顶轨（考证清单⑧⑬：镜座挂点照 m250/qjb201 写法）
			return Vector3(0.077, 0.01, -0.5)
	return Vector3(0.085, -0.1, -0.5)


## 机枪册材质工厂：M250 专用 FDE 沙黄配色分区（照 _smg_mats 的 mk 闭包抄——
## no_depth_test 防贴墙吞枪 + render_priority 10 + 微自发光保暗处可读）：
## fde 沙黄主体 #B09A68（机匣/护木/枪托/握把）/ supp 消音器沙棕 #8F7452 /
## dark 近黑件 #232323（枪管/导气箍/两脚架/供弹盖/抛壳盖/锁环/拉机柄）/
## steel 亮钢 #C9C9C9（内六角螺丝/缓冲筒等亮色点缀）/ canvas 弹链袋卡其
## #C2A878 / webbing 织带插扣深棕 #4A3F30 / brass 黄铜弹链 #B08D3E（唯一暖金）
static func _lmg_mats() -> Dictionary:
	var mk := func(c: Color, e: Color, rough := 0.55, glow := 0.42) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		m.metallic_specular = 0.1
		m.no_depth_test = true
		m.render_priority = 10
		m.emission_enabled = true
		m.emission = e
		m.emission_energy_multiplier = glow
		return m
	# 2026-10 判图收敛：「发光白面」主源 = fde 0.69/steel 0.788/canvas 0.761
	# 大面在顶灯+vm_sun 直射下整片翻白——全部压档，glow 0.55→0.42；黄铜
	# 点缀 0.69→0.58 保金色不刺眼
	# qjb201 专属四键（2026-11-02 并册·哑光全黑配色，m250 键零改动）：
	# qjrec 金属机匣黑 / qjpoly 聚合物哑光黑 / qjsteel 亮钢小件 + qjmark
	# 白刻印。R1~R4 验收修复 2026-11-02：R3 曾把 qjrec 拉到 0.185 亮金属
	# 黑——第 4 轮相似度反降（75→68，偏离哑光全黑考证）；R4 回调收敛：
	# qjrec 0.150 中灰金属黑（比 R2 0.158 略暗回哑光、比 R1 0.115 亮一档
	# 读「金属」）、qjpoly 0.038 深哑黑（rough 1.0，反差 3.9 倍——「金属/
	# 聚合物」分区靠聚合物侧加深而非金属侧提亮，对照 m250 fde 0.20 vs
	# dark 0.105 先例）、qjsteel 0.185 亮钢（rough 0.4）；qjmark 白度
	# 0.72→0.78（R4 判「不可见不可读」再加对比）
	# R5 验收修复 2026-11-03（判「托/握把聚合物与金属机匣/护套明暗反差
	# 仍小」「白刻印可读性中等」）：聚合物侧再压深 + 发光再砍（qjpoly
	# 0.038→0.030、emission 0.052→0.036、glow 0.42→0.30——有效亮度
	# 0.060→0.041）+ qjrec 粗糙 0.45→0.40（金属面高光更聚，不抬 albedo
	# 守哑光考证；有效反差 3.7→5.3 倍）；qjmark 白度 0.78→0.86、发光
	# 0.7→0.85（白/底对比再拉高）；R7 验收修复 2026-11-03（判 mark 特写
	# 「过曝发光矩形、看不到分段结构」）：发光 0.85→0.35 + emission 色阶
	# 压暗 0.90→0.62——白度改由 albedo 0.86 读「白漆刻印」，近距特写下
	# 不再糊成一整块白光
	var qjb := {
		"qjrec": mk.call(Color(0.150, 0.155, 0.166), Color(0.165, 0.17, 0.18),
				0.40, 0.42),
		"qjpoly": mk.call(Color(0.030, 0.030, 0.033), Color(0.036, 0.036, 0.039),
				1.0, 0.30),
		"qjsteel": mk.call(Color(0.185, 0.185, 0.200), Color(0.15, 0.15, 0.165),
				0.4, 0.42),
		"qjmark": mk.call(Color(0.86, 0.885, 0.925),
				Color(0.62, 0.64, 0.68), 0.55, 0.35),
	}
	# m3 专属六键（2026-11-06 并册·深灰枪铁 + 黑色聚合物 + 迷彩弹箱，m250/
	# qjb201 键零改动）：⑨ 金属微反光读法靠 rough 拉开——m3rec 0.118 中深
	# 灰金属 rough 0.42（微反光，比 qjrec 0.150 深一档读「深灰枪铁」，
	# ref_01/10 直读非哑光全黑）、m3poly 0.032 深哑黑聚合物 rough 1.0
	# （反差 3.7 倍，qjb201「聚合物侧加深」同法）、m3steel 0.185 亮钢
	# rough 0.4（骨架脚架银灰支腿与深色枪身对比明显，ref_05 直读）、
	# m3dk 0.032 近黑负形（散热槽真开孔读法对比 m3rec 3.7 倍，qjb201
	# R4 同法）、m3camo 0.11/0.13/0.072 迷彩橄榄布面 rough 0.9（60 发
	# 平衡弹箱软袋，ref_12 UI 直读）、m3web 0.14/0.125/0.095 织带深棕
	# （MOLLE 条/插扣）——brass/dark 复用 m250 既有键零新键
	var m3 := {
		"m3rec": mk.call(Color(0.118, 0.122, 0.132), Color(0.13, 0.135, 0.148),
				0.42, 0.42),
		"m3poly": mk.call(Color(0.032, 0.032, 0.035), Color(0.038, 0.038, 0.041),
				1.0, 0.30),
		"m3steel": mk.call(Color(0.185, 0.185, 0.200), Color(0.15, 0.15, 0.165),
				0.4, 0.42),
		"m3dk": mk.call(Color(0.032, 0.032, 0.035), Color(0.036, 0.036, 0.039),
				0.6, 0.30),
		"m3camo": mk.call(Color(0.105, 0.125, 0.072), Color(0.115, 0.135, 0.08),
				0.9, 0.30),
		"m3web": mk.call(Color(0.14, 0.125, 0.095), Color(0.13, 0.115, 0.085),
				0.9, 0.30),
	}
	var mats := {
		"fde": mk.call(Color(0.20, 0.175, 0.12), Color(0.125, 0.11, 0.075), 0.7, 0.42),
		"supp": mk.call(Color(0.19, 0.155, 0.11), Color(0.115, 0.09, 0.065), 0.6, 0.42),
		"dark": mk.call(Color(0.105, 0.105, 0.107), Color(0.13, 0.13, 0.132), 0.55, 0.42),
		"steel": mk.call(Color(0.10, 0.10, 0.105), Color(0.08, 0.08, 0.085), 0.5, 0.42),
		"canvas": mk.call(Color(0.23, 0.20, 0.15), Color(0.135, 0.12, 0.085), 0.9, 0.42),
		"webbing": mk.call(Color(0.17, 0.15, 0.115), Color(0.13, 0.115, 0.09), 0.9, 0.42),
		"brass": mk.call(Color(0.23, 0.185, 0.085), Color(0.185, 0.15, 0.068), 0.3, 0.3),
	}
	for k in qjb:
		mats[k] = qjb[k]
	for k in m3:
		mats[k] = m3[k]
	return mats


## ================= 枪匠·旧五枪高模重建（HDGunLib） =================
## pistol/smg/rifle/shotgun/sniper：原 _build_gun_visual 内联 BoxMesh 直角
## 拼装整体升级为工具库高模件（倒角盒/高分段枪管/开筒护木/环件/指棱握把）。
## 契约零改动：本段只造枪身根——镜体仍由 _finish_gun 统一挂（挂点常量见
## _old5_scope_anchor，逐字保留原分支值）、动画弹匣/掉匣替身/火光仍由
## _mount_slot 统一挂、换弹手部锚点与换弹三段时间轴原样保留。
## 顶点红线：HDGunLib.POLY_MIN 五把（= 8× POLY_BASE，基线为 git HEAD 旧模
## 机械清点，构成式见 POLY_BASE 注）。材质走 _old5_mats 工厂传参注入
## （GUN_LIB 见上方枪匠段头，路径 preload、不走裸全局名）。
## 弹匣契约（2026-10 二轮观感修复）：_old5_mag_of 五把全覆盖、动画匣一律
## show=false——静置真匣由枪身建模件表达：smg=mag_thompson（curved_mag 4°
## 弧+钢底板）/ rifle=mag_m7（R2 直匣化：一段式直匣+平直横筋）/ sniper=mag_internal（匣体+钢底板）/
## pistol=匣入握把（握把底钢垫板两层台阶）/ shotgun=管供弹无盒匣（类型正确）；
## pos=换弹手锚（静置匣握持点）、size=掉匣替身缩放基准（枪架局部 = 枪身 ×0.62）。

const OLD5_IDS := ["pistol", "smg", "rifle", "shotgun", "sniper", "fs12", "awm"]


## id 是否属于旧五枪（_build_gun_visual 分发用）
static func _old5_has(id: String) -> bool:
	return OLD5_IDS.has(id)


## 实拍枪模（Poly Haven CC0）：keep = 要保留的网格（文件里还有另一款握把的
## 整枪、散放弹匣、子弹，一律剔除）；模型原生枪口朝 +X、枪托朝 -X
## （2026-12-06：sniper 的 bolt_action 扫描件条目已摘除——程序化三角洲
##  M700 整枪接管，assets 里的 bolt_action_rifle_7_62 不再被代码引用）
const PH_GUNS := {
	"pistol": {"path": "res://assets/pbr/models/service_pistol/service_pistol_2k.gltf",
		"keep": ["service_pistol_pistol_a", "service_pistol_slide_a",
				"service_pistol_hammer_a", "service_pistol_trigger_a"],
		# 握把顶（虎口位）：扳机后方、套筒底下（模型原生坐标，离线量网格得出）
		"grip": Vector3(-0.012, 0.036, 0.0)},
}


## Blender 写实枪（美术写实化第五轮，tools/blender/make_gun.py + guns/<id>.py）：
## 真实尺寸建模、Cycles 烘焙 AO/棱边磨损/倒角法线后，导出时已等比缩放平移到
## 本枪程序化枪身局部（握把点对 grip、全长对原长）——这里只补命名锚点：
## grip = 程序化 grip_hold 位置（HOLD_DELTA 照旧推到 MK4 基准）、
## mag = 程序化静置弹匣节点名与位置（合并器保留空锚点，测试按名找）。
## 模型缺失（另一台电脑没 git lfs pull）返回 null → 走原程序化枪身
const BL_GUN_DIR := "res://assets/pbr/models/guns/"
const BL_GUNS := {
	# anchor = 镜座锚 (安装面高 y, 镜体中心 z, 准星 z)：AK 无顶导轨，按导气管
	# 导轨式前置红点（UltiMAK 式）落在上护木顶面
	"akm": {"grip": Vector3(0.0, -0.0165, 0.099),
		"mag": ["mag_banana", Vector3(0.0, -0.035, -0.17)],
		"anchor": Vector3(0.088, -0.36, -0.62)},
	# P90 TR：无机瞄，镜座锚 = 顶导轨；弹匣平躺枪顶导轨罩下
	"p90": {"grip": Vector3(0.0, -0.0494, 0.0446),
		"mag": ["mag_top", Vector3(0.0, 0.026, 0.06)], "mag_hand": Vector3(0.0, 0.04, 0.06),
		"anchor": Vector3(0.0586, -0.073, -0.1785)},
	"vector": {"grip": Vector3(0.0, -0.0199, 0.0017),
		"mag": ["mag_vector", Vector3(0.0, -0.077, -0.096)], "mag_hand": Vector3(0.0, -0.11, -0.096),
		"anchor": Vector3(0.0896, -0.135, -0.299)},
	# 汤姆逊 M1928A1：无导轨，镜座锚 = 机匣顶；真弹匣在扳机护圈正前（比程序化版靠后 16cm）
	"smg": {"grip": Vector3(0.0, -0.041, 0.1303),
		"mag": ["mag_thompson", Vector3(0.0, -0.109, 0.006)], "mag_hand": Vector3(0.0, -0.13, 0.006),
		"anchor": Vector3(0.0365, 0.03, -0.337)},
	# MP5A2：镜座锚 = 机匣顶（爪式座位）；30 发弯匣比程序化版靠前 7cm
	"mp5": {"grip": Vector3(0.0, -0.0192, -0.0439),
		"mag": ["mag_curved", Vector3(0.0, -0.108, -0.261)], "mag_hand": Vector3(0.0, -0.13, -0.27),
		"anchor": Vector3(0.066, -0.13, -0.447)},
	# MP7A1：弹匣插在握把里，握把居中——整枪比程序化版靠后 13cm
	"mp7": {"grip": Vector3(0.0, -0.042, 0.028),
		"mag": ["mag_pdw", Vector3(0.0, -0.183, 0.014)], "mag_hand": Vector3(0.0, -0.19, 0.014),
		"anchor": Vector3(0.028, -0.015, -0.153)},
	# UZI：无导轨，镜座锚 = 顶盖（照门与拉机钮之间）；32 发弹匣插在握把里
	"uzi": {"grip": Vector3(0.0, -0.0243, 0.0674),
		"mag": ["mag_uzi", Vector3(0.0, -0.156, 0.049)], "mag_hand": Vector3(0.0, -0.165, 0.049),
		"anchor": Vector3(0.034, 0.038, -0.133)},
	# M14：无导轨，镜座锚 = 机匣顶（照门之前）；20 发匣在扳机护圈正前（程序化表
	# 原值多叠了一次 Δ，换弹手锚改按模型真实位置）
	# mods = 专属配件可换部件 {配件名: [装上时挂的部件, 未装时挂的部件]}（同目录
	# <部件>.glb，与本体同坐标同倍率导出，原点叠放即对位）：扩容匣换 30 发长匣、
	# 战术护木加挂下导轨 + 垂直前握把
	"m14": {"grip": Vector3(0.0, -0.028, 0.155),
		"mag": ["mag_dmr", Vector3(0.0, -0.12, -0.024)], "mag_hand": Vector3(0.0, -0.13, -0.024),
		"anchor": Vector3(0.006, -0.06, -0.646),
		"mods": {"extmag": ["m14_mag30", "m14_mag20"], "foregrip": ["m14_foregrip", ""]}},
	# （M7 = XM7 / SIG MCX-SPEAR GLB 条目已摘除 2026-12-07：rifle 改走
	#  _old5_rifle 程序化三角洲整枪——全长 M-LOK 顶导轨/宽体多孔护木/侧折
	#  伸缩骨架托/20 发短直匣/粗管消音常见态按 img_01 主参考重建；assets
	#  里的 rifle.glb 不再被任何代码路径引用。mag_m7 命名锚由程序化
	#  建模件同名承担，grip_hold 换弹手/HOLD_DELTA 链零改动）
	# （雷明顿 870 GLB 条目已摘除 2026-12-05：shotgun 改走 _old5_shotgun
	#  程序化三角洲 M870 整枪——管式供弹无弹匣、CENTAC 机匣+顶轨+M-LOK
	#  泵托+伸缩托按 img_01 主参考重建；assets 里的 shotgun.glb 不再被
	#  任何代码路径引用）
	# 下列四把全长顶导轨：镜座锚取上机匣前段（真枪装红点/倍镜的常规位），
	# 不取导轨正中（那会把镜挂到护木前端）
	"m4a1": {"grip": Vector3(0.0, -0.0307, 0.07),
		"mag": ["mag_stanag", Vector3(0.0, -0.12, -0.14)], "mag_hand": Vector3(0.0, -0.14, -0.14),
		"anchor": Vector3(0.0574, -0.1, -0.5538)},
	# MK4 = SIG MPX 式 9mm 冲锋枪（虚构型号，短消音器 + 折叠骨架托）
	"mk4": {"grip": Vector3(0.0, -0.022, -0.0018),
		"mag": ["mag_straight", Vector3(0.0, -0.12, -0.183)], "mag_hand": Vector3(0.0, -0.14, -0.183),
		"anchor": Vector3(0.0692, -0.14, -0.4842)},
	"scarh": {"grip": Vector3(0.0, -0.0301, 0.0605),
		"mag": ["mag_wide", Vector3(0.0, -0.12, -0.15)], "mag_hand": Vector3(0.0, -0.14, -0.15),
		"anchor": Vector3(0.0731, -0.09, -0.5375)},
	# XM250：弹链袋挂机匣左下（与程序化 mag_pouch 位差 ≤1cm，锚点沿用）
	"m250": {"grip": Vector3(0.0, -0.05, 0.07),
		"mag": ["mag_pouch", Vector3(0.0, -0.053, -0.085)],
		"anchor": Vector3(0.0579, -0.1, -0.5097)},
}
## 枪模在 vm 独立视口里只有一盏相机平行光 + 补光：烘焙贴图按真实反照率做，
## 再加一档贴图自发光保暗处可读（程序化枪材质工厂同理，0.32~0.42）
const BL_GUN_GLOW := 0.3


static func _bl_gun(id: String) -> Node3D:
	# HD_NO_BL 非空 = 强制程序化枪身（A/B 对照开关，同 HD_NO_MERGE 用法）
	if not BL_GUNS.has(id) or OS.get_environment("HD_NO_BL") != "":
		return null
	var path := BL_GUN_DIR + id + ".glb"
	var ps: PackedScene = load(path) if ResourceLoader.exists(path) else null
	if ps == null:
		push_warning("[烽火地带] 写实枪模缺失：%s（另一台电脑请 git lfs pull，暂用程序化枪模）" % path)
		return null
	var spec: Dictionary = BL_GUNS[id]
	var root := Node3D.new()
	# 模型挂在 pivot 下：HOLD_DELTA 只平移 root 的直接子节点（须为 Node3D）
	var pivot := Node3D.new()
	pivot.name = "model"
	root.add_child(pivot)
	var model: Node3D = ps.instantiate()
	pivot.add_child(model)
	_bl_dress(model)
	# 专属配件部件：解锁态读 HD_M14_MODS（静态工厂读不到实例 provider，与程序化
	# M14 同一通道，main._sync_m14_mods_env 进局前写入）
	if spec.has("mods"):
		var on := OS.get_environment("HD_M14_MODS")
		for mid in spec["mods"]:
			var pick: String = spec["mods"][mid][0 if on.contains(str(mid)) else 1]
			if pick == "":
				continue
			var pp := BL_GUN_DIR + pick + ".glb"
			var part_ps: PackedScene = load(pp) if ResourceLoader.exists(pp) else null
			if part_ps == null:
				push_warning("[烽火地带] 写实枪配件缺失：%s" % pp)
				continue
			var part: Node3D = part_ps.instantiate()
			pivot.add_child(part)
			_bl_dress(part)
	var anchor := Node3D.new()
	anchor.name = "grip_hold"
	anchor.position = spec["grip"]
	root.add_child(anchor)
	if spec.has("mag"):
		var mg := Node3D.new()
		mg.name = str(spec["mag"][0])
		mg.position = spec["mag"][1]
		root.add_child(mg)
	# 模型自带真实机瞄（准星/照门/护耳），_finish_gun 不再叠旧版机瞄片
	root.set_meta("real_sights", true)
	if spec.has("anchor"):
		root.set_meta("scope_anchor", spec["anchor"])
	return root


## 写实枪模/瞄具材质：逐面覆盖（合并器取覆盖材质）——各向异性过滤、
## render_priority 10（29f 防线）、贴图乘法自发光保 vm 世界暗处可读
static func _bl_dress(model: Node) -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		m3.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for si in m3.mesh.get_surface_count():
			var sm = m3.mesh.surface_get_material(si)
			if sm is StandardMaterial3D:
				var d: StandardMaterial3D = (sm as StandardMaterial3D).duplicate()
				d.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				d.render_priority = 10
				d.emission_enabled = true
				d.emission = Color(1, 1, 1)
				d.emission_texture = d.albedo_texture
				# 乘法：发光 = 贴图 × 能量（缺省 ADD 是「白色 + 贴图」，整把枪泛白）
				d.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
				d.emission_energy_multiplier = BL_GUN_GLOW
				m3.set_surface_override_material(si, d)


## 写实枪模可用（登记在册且文件已导入）——动画匣显隐等静态表据此切换：
## 模型自带弹匣时动画盒隐藏，缺模型回退程序化枪时照旧显示
static func _bl_ready(id: String) -> bool:
	return BL_GUNS.has(id) and OS.get_environment("HD_NO_BL") == "" \
			and ResourceLoader.exists(BL_GUN_DIR + id + ".glb")


## 写实瞄具模型（holo/reddot/optic/sniper/thermal → optic_<kind>.glb），材质同写实枪
static func _optic_model(kind: String) -> Node3D:
	var path := BL_GUN_DIR + "optic_" + kind + ".glb"
	if not ResourceLoader.exists(path):
		return null
	var ps: PackedScene = load(path)
	if ps == null:
		return null
	var wrap := Node3D.new()
	wrap.name = "optic"
	var model: Node3D = ps.instantiate()
	wrap.add_child(model)
	_bl_dress(model)
	return wrap


## 造实拍枪身根：先造一遍原程序化枪身量出长度与持握锚（grip_hold），实拍
## 模型等比缩到同样长度，再平移到「实拍握把顶 = 原持握锚」——之后
## _build_gun_visual 的 HOLD_DELTA 照常把持握锚推到 MK4 基准，腰射位、
## 换弹手锚、开镜对位全部沿用原数据链。
## 实拍模型保留深度测试：枪模已在独立视口（own_world_3d）里，不会被墙吞；
## 旧枪的关深度测试写法套在真实模型上会让机匣内部件透到表面
static func _ph_gun(id: String) -> Node3D:
	var spec: Dictionary = PH_GUNS[id]
	var path: String = spec["path"]
	var ps: PackedScene = load(path) if ResourceLoader.exists(path) else null
	if ps == null:
		push_warning("[烽火地带] 实拍枪模缺失：%s（另一台电脑请 git lfs pull，暂用程序化枪模）" % path)
		return null
	var model: Node3D = ps.instantiate()
	var keep: Array = spec["keep"]
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		if not keep.has(str(mi.name)):
			mi.get_parent().remove_child(mi)
			mi.free()
	var old: Node3D = _old5_build_legacy(id)
	var target := _aabb_in(old, old)
	var old_grip := target.get_center()
	var gh: Node = old.find_child("grip_hold", true, false)
	if gh is Node3D:
		old_grip = _pos_in(gh as Node3D, old)
	old.free()
	var root := Node3D.new()
	var pivot := Node3D.new()
	pivot.rotation.y = PI * 0.5   # +X 枪口 → -Z（枪身局部前方）
	root.add_child(pivot)
	pivot.add_child(model)
	var bb := _aabb_in(root, root)
	var k := target.size.z / maxf(bb.size.z, 0.001)
	pivot.scale = Vector3.ONE * k
	var grip_now: Vector3 = pivot.transform * Vector3(spec["grip"])
	pivot.position += old_grip - grip_now
	# 持握锚：与程序化枪同名同语义（测试 29c、换弹手都按它对齐）
	var anchor := Node3D.new()
	anchor.name = "grip_hold"
	anchor.position = old_grip
	root.add_child(anchor)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		m3.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for si in m3.mesh.get_surface_count():
			var sm = m3.mesh.surface_get_material(si)
			if sm is StandardMaterial3D:
				var d: StandardMaterial3D = (sm as StandardMaterial3D).duplicate()
				d.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				m3.set_surface_override_material(si, d)
	return root


## 原程序化旧五枪（实拍模型的尺寸基准，也是模型缺失时的回退）
static func _old5_build_legacy(id: String) -> Node3D:
	match id:
		"pistol":
			return _old5_pistol()
		"sniper":
			return _old5_sniper()
	return Node3D.new()


## 节点原点在 space 节点空间的位置（沿父链累乘局部变换，不依赖入树）
static func _pos_in(n: Node3D, space: Node3D) -> Vector3:
	var t := Transform3D()
	var q: Node = n
	while q != space and q != null:
		if q is Node3D:
			t = (q as Node3D).transform * t
		q = q.get_parent()
	return t.origin


## 子网格在 space 节点空间的合并包围盒（静态版，不依赖入树）
static func _aabb_in(root: Node3D, space: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		if m.mesh == null:
			continue
		var t := Transform3D()
		var q: Node = m
		while q != space and q != null:
			if q is Node3D:
				t = (q as Node3D).transform * t
			q = q.get_parent()
		var a: AABB = t * m.get_aabb()
		out = a if first else out.merge(a)
		first = false
	return out


## 统一入口：按 id 造旧五枪枪身根；未知 id 返回空 Node3D（防御不崩）
static func _old5_build(id: String) -> Node3D:
	# 美术写实化：手枪/狙击换 Poly Haven 实拍扫描模型（CC0）；模型缺失
	# （另一台电脑没 git lfs pull）返回 null → 走下方原程序化枪身
	if PH_GUNS.has(id):
		var real := _ph_gun(id)
		if real != null:
			return real
	var bl := _bl_gun(id)
	if bl != null:
		return bl
	match id:
		"pistol":
			return _old5_pistol()
		"smg":
			return _old5_smg()
		"rifle":
			return _old5_rifle()
		"shotgun":
			return _old5_shotgun()
		"fs12":
			return _old5_fs12()
		"awm":
			return _old5_awm()
		"sniper":
			return _old5_sniper()
	return Node3D.new()


## 机瞄/镜座挂点 (my, mz, fz)（枪身局部，喂 hd_guns._scope_visual）——
## 五个向量 = 原内联分支 return 值逐字保留（瞄具挂点契约）
static func _old5_scope_anchor(id: String) -> Vector3:
	match id:
		"pistol":
			return Vector3(0.10, -0.04, -0.2)
		"smg":
			return Vector3(0.06, -0.04, -0.4)
		"rifle":
			# 三角洲 M7 重做（2026-12-07）：全长顶导轨楔齿顶 0.091（_old5_rifle
			# ④ 轨齿列 y 0.085..0.091）——镜座骑机匣段导轨中后位 mid_z 0.03
			# （riser 底座 rz=mid_z-0.045=-0.015 全程落在轨面 z -0.515..0.115
			# 内；前后立轨机械瞄具 z -0.44/-0.07 与镜座错位不叠影）
			return Vector3(0.091, 0.03, -0.42)
		"shotgun":
			# 三角洲 M870：机匣顶导轨楔齿顶 0.1005（_old5_shotgun ② 轨顶）——
			# 改装镜骑轨后位 mid_z 0.075（贴近眼位；optic/sniper 前镜座
			# mid_z-0.17=-0.095 与 thermal 前缘 mid_z-0.18=-0.105 全程落在
			# 轨面 z -0.16..0.10 内、不悬空不压蛙跳照门 z -0.141..-0.109）
			return Vector3(0.1005, 0.075, -0.40)
		"sniper":
			return Vector3(0.085, -0.1, -0.5)
		"fs12":
			# FS-12 顶部导轨楔齿顶 0.102（2 轮导轨截短后轨面 z -0.19..0.07）
			# ——改装镜骑轨居中位 mid_z -0.03（镜座全程落在轨面内）
			return Vector3(0.102, -0.03, -0.42)
		"awm":
			# AWM 机匣顶短导轨楔齿顶 0.0915（7 轮差距一票否决随动：轨基
			# 下移嵌机匣后楔齿顶 0.089+0.0025）——自带 8× 密位镜占镜桥，
			# 热成像/改装镜挂点沿狙击惯例（mid_z -0.185 镜桥中段）
			return Vector3(0.0915, -0.185, -0.40)
	return Vector3(0.085, -0.1, -0.5)


## 弹匣动画节点覆盖（枪匠契约 mag_of，枪架局部坐标 = 枪身局部 × GUN_SCALE
## ≈0.62 换算）：五把动画匣一律隐（静置真匣由枪身建模件表达——汤姆逊盒匣/
## M7 直匣/狙击内匣是独立命名节点、手枪匣入握把只露钢底板、霰弹管供弹无盒匣，
## 通用大动画盒不再出现在任何一支旧枪上）；pos=换弹手拔匣/插匣锚（静置匣
## 握持点）、size=掉匣替身缩放基准（=静置匣外形 × 0.62）
static func _old5_mag_of(id: String) -> Dictionary:
	match id:
		"pistol":
			# 匣插握把内（握把底 gun-local (0,-0.100,0.067) × 0.62）：
			# 座内不可见、握把底钢垫板即「匣底板」细节，动画匣隐
			return {"pos": Vector3(0.0, -0.062, 0.042),
					"size": Vector3(0.028, 0.068, 0.038), "show": false}
		"smg":
			# .45 盒式弹匣（枪身建模件 mag_thompson，curved_mag 4° 微弧）：
			# 匣身 gun-local 0.040×0.13×0.068，手锚=匣中下段握持点
			return {"pos": Vector3(0.0, -0.081, -0.096),
					"size": Vector3(0.025, 0.081, 0.042), "show": false}
		"rifle":
			# 20 发短粗直匣（枪身建模件 mag_m7，R2 验收直匣化——一段式
			# 直匣 0.054×0.117×0.080 含底板，垂直 90° 无前倾，三角洲
			# M7 6.8×51 短直匣非 STANAG 细长弧匣）：手锚=匣中下段握持
			# 点，z 与井/匣同轴 -0.095（2026-12-13 对齐弹匣井——旧值
			# -0.059 是 R2 前旧匣位的残留，换弹手曾抓到匣后空气）
			return {"pos": Vector3(0.0, -0.155, -0.095),
					"size": Vector3(0.033, 0.073, 0.050), "show": false}
		"shotgun":
			# 管供弹无盒匣（类型正确性，M870 泵动：6 发管式弹仓正下并行
			# 枪管、无弹匣井）：动画匣隐、无静置匣件；
			# 手锚=受弹口（机身底前 z -0.06），掉匣替身缩为携弹盒尺度
			return {"pos": Vector3(0.0, -0.003, -0.037),
					"size": Vector3(0.026, 0.025, 0.056), "show": false}
		"sniper":
			# 内置供弹匣（枪身建模件 mag_internal：匣体+钢底板微凸）：
			# 手锚=匣底握持点
			return {"pos": Vector3(0.0, -0.025, -0.012),
					"size": Vector3(0.032, 0.035, 0.059), "show": false}
		"fs12":
			# 管式弹仓 6 发（裸枪态，无外露弹匣——img_01 裸枪形态；
			# 改装盒匣不在本形态语义内）：动画匣隐、无静置匣件；
			# 手锚=装填口（下机匣底前 z -0.12 × 0.62）
			return {"pos": Vector3(0.0, 0.0105, -0.0744),
					"size": Vector3(0.03, 0.03, 0.06), "show": false}
		"awm":
			# 5 发盒式弹匣（外露可见——img_01/03 弹匣清晰；真实匣体由
			# mag_awm 命名节点建模，动画匣隐）：手锚=匣体中部 × 0.62
			return {"pos": Vector3(0.0, -0.02232, 0.01736),
					"size": Vector3(0.022, 0.034, 0.042), "show": false}
	return {}


## 旧五枪材质工厂：五色参数照抄原 _build_gun_visual 材质段（关深度测试
## 防贴墙吞枪 + render_priority 10 + 微自发光保暗处可读）；rough=-1 =
## 不设 roughness（保持引擎默认，与原材质段逐字同参）
static func _old5_mats() -> Dictionary:
	# 2026-10 判图收敛：glow 0.55→0.42、steel/fde 压档（翻白/串色案，
	# 同 _ar_mats 头注；汤姆逊亮钢弹匣/枪机白块即 steel 直射翻白）
	var mk := func(c: Color, e: Color, rough := -1.0) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		if rough >= 0.0:
			m.roughness = rough
		m.metallic_specular = 0.1
		m.no_depth_test = true
		m.render_priority = 10
		m.emission_enabled = true
		m.emission = e
		m.emission_energy_multiplier = 0.32
		return m
	var mats := {
		"dark": mk.call(Color(0.10, 0.11, 0.125), Color(0.125, 0.14, 0.155)),
		# wood/walnut 二轮收敛（判图「SMG 橙木托串色/霰弹枪发光白面」：
		# 0.45/0.38 橙棕直射翻白且色偏橙——压到深胡桃棕档）
		"wood": mk.call(Color(0.10, 0.072, 0.048), Color(0.075, 0.055, 0.037)),
		"steel": mk.call(Color(0.115, 0.125, 0.14), Color(0.12, 0.13, 0.145)),
		"fde": mk.call(Color(0.30, 0.25, 0.175), Color(0.25, 0.21, 0.145)),
		"walnut": mk.call(Color(0.10, 0.072, 0.048), Color(0.075, 0.055, 0.037), 0.85),
	}
	# 霰弹枪亮银阳极钢机匣（img_01/08 亮银金属色 + 铭牌周金属反光——3 轮
	# 差距7：平涂塑料感返工，金属度 0.65/粗糙 0.3 抛亮；中性灰不偏色，
	# 微自发光 0.32 保暗处可读）
	var alu: StandardMaterial3D = mk.call(Color(0.48, 0.49, 0.51),
			Color(0.36, 0.37, 0.39))
	alu.metallic = 0.65
	alu.roughness = 0.3
	mats["alu"] = alu
	# 霰弹枪黑聚合物泵护木（5 轮差距特征4「纹理语言不对版」返工：护木体
	# 提亮一档，M-LOK 暗色长条孔内嵌其上读「孔列」而非「横向凹槽棱」）
	var poly: StandardMaterial3D = mk.call(Color(0.19, 0.195, 0.205),
			Color(0.15, 0.155, 0.165))
	mats["poly"] = poly
	# M700 棕红胡桃木托（6 轮差距配色/木色统一返工：全木件单一 cherry——
	# 前托/托体同色不再两截断裂；提亮至 img_01 中间棕红 0.26/0.16/0.095，
	# 去自造木纹条恢复光面木质，rough 0.75 木光泽）
	var cherry: StandardMaterial3D = mk.call(Color(0.26, 0.16, 0.095),
			Color(0.20, 0.125, 0.075), 0.75)
	mats["cherry"] = cherry
	# AWM 淡卡其沙色 AI 底盘（9 轮差距配色返工：R-G 降到 ≈5 对齐参考
	# (162,159,122) 低饱和卡其 + rough 0.9 压机匣/托体交界镜面高光过曝）
	var khaki: StandardMaterial3D = mk.call(Color(0.46, 0.44, 0.35),
			Color(0.30, 0.285, 0.22), 0.9)
	mats["khaki"] = khaki
	return mats


## 侦察手枪（.45 半自动）——旧模特征全保留 + 高模细化：大滑套（尾部两侧
## 防滑竖纹×3 对）/枪管口冒/抛壳窗（右亮钢）/前后机械瞄具/后倾击锤/
## 滑套-握把框架过渡段/指棱握把（后倾 18°，匣入握把：底缘钢垫板两层台阶）
static func _old5_pistol() -> Node3D:
	var root := Node3D.new()
	var mats := _old5_mats()
	var steel: StandardMaterial3D = mats["steel"]
	var dark: StandardMaterial3D = mats["dark"]
	# 滑套（s10 倒角：直角棱线消除、棱线高光顺滑）
	GUN_LIB.chamfer_box(root, steel, Vector3(0.055, 0.075, 0.30),
			Vector3(0, 0.045, -0.06), Vector3.ZERO, 0.003, 10)
	# 滑套尾部防滑竖纹×3 对（两侧嵌钢细条）
	for i in 3:
		GUN_LIB.chamfer_box(root, steel, Vector3(0.004, 0.05, 0.008),
				Vector3(-0.0295, 0.045, 0.02 + 0.028 * float(i)), Vector3.ZERO,
				0.0006, 2)
		GUN_LIB.chamfer_box(root, steel, Vector3(0.004, 0.05, 0.008),
				Vector3(0.0295, 0.045, 0.02 + 0.028 * float(i)), Vector3.ZERO,
				0.0006, 2)
	# 枪管口冒 + 抛壳窗（右侧亮钢片）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.03, 0.03, 0.05),
			Vector3(0, 0.055, -0.21), Vector3.ZERO, 0.0015, 4)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.004, 0.022, 0.06),
			Vector3(0.0285, 0.05, -0.05), Vector3.ZERO, 0.0008, 3)
	# 前准星 + 后照门（滑套顶面前后）
	GUN_LIB.chamfer_box(root, steel, Vector3(0.006, 0.012, 0.02),
			Vector3(0, 0.088, -0.19), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.018, 0.012, 0.02),
			Vector3(0, 0.089, 0.06), Vector3.ZERO, 0.0008, 3)
	# 框架过渡段（滑套下缘-握把顶的枪身嵌块）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.046, 0.028, 0.14),
			Vector3(0, -0.005, 0.02), Vector3.ZERO, 0.002, 4)
	# 击锤（后倾 14°）
	GUN_LIB.chamfer_box(root, steel, Vector3(0.024, 0.026, 0.035),
			Vector3(0, 0.092, 0.075), Vector3(-14, 0, 0), 0.001, 3)
	# 后握把（指棱高模握把、后倾 18°、钢指棱提层次）——grip() 顶锚=旋转
	# 支点，旧 _add_grip 中心锚=旋转支点，迁移用矢量式（含 z！）：
	# pos = 旧盒心 + Rx(−18°)·(0, 0.055, 0) = (0, -0.048+0.0523, 0.05-0.0170)
	# = (0, 0.0043, 0.033)——8 角点与旧模偏差 ≤0.01mm（矩阵精算）
	var grp: Node3D = GUN_LIB.grip(root, dark, 0.11, Vector3(0, 0.0043, 0.033),
			18.0, 0.05, 0.07, steel)
	# 匣底板细节（.45 匣入握把：钢底板微凸于握把底，两层台阶读作可卸匣——
	# 随握把 -18° 同倾，挂在 grip 根节点下）
	GUN_LIB.chamfer_box(grp, steel, Vector3(0.062, 0.014, 0.088),
			Vector3(0, -0.117, 0), Vector3.ZERO, 0.001, 3)
	return root


## 汤姆逊 M1A1（.45 ACP）——考证特征全保留 + 高模细化：蓝钢机匣（倒角带
## 加宽 0.010 直棱消除 + 顶面运槽盖板/右抛壳窗/左尾缝线/前箍钢带破面）/
## 横向木护木/前竖握把/木质固定枪托（下斜托体+钢托底板）+ .45 盒式弹匣
## （mag_thompson 独立命名节点，4° 弧+钢底板）/右侧拉机柄带球钮/平直枪口/
## 固定觇孔照门/护耳前准星（木件全 walnut 色不变）
static func _old5_smg() -> Node3D:
	var root := Node3D.new()
	var mats := _old5_mats()
	var dark: StandardMaterial3D = mats["dark"]
	var steel: StandardMaterial3D = mats["steel"]
	var walnut: StandardMaterial3D = mats["walnut"]
	# 蓝钢机匣（s12 主倒角盒，倒角 10mm=机匣高 11.8%——3× 放大是清晰过渡
	# 倒角面，不是单条高光亮线；顶缘亮线=倒角面上的顺滑高光）+ 下机匣/弹匣井
	GUN_LIB.chamfer_box(root, dark, Vector3(0.06, 0.085, 0.36),
			Vector3(0, 0.025, -0.01), Vector3.ZERO, 0.010, 12)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.05, 0.05, 0.16),
			Vector3(0, -0.055, 0.03), Vector3.ZERO, 0.006, 6)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.052, 0.05, 0.09),
			Vector3(0, -0.04, -0.155), Vector3.ZERO, 0.006, 6)
	# 机匣破面细节（打破大平面直棱）：顶面枪机运槽钢盖板（亮钢嵌面，凸 5mm）+
	# 右侧抛壳窗亮钢 + 左尾侧竖缝线 + 前箍钢带（机匣-木护木过渡）
	GUN_LIB.chamfer_box(root, steel, Vector3(0.028, 0.008, 0.19),
			Vector3(0, 0.0705, -0.02), Vector3.ZERO, 0.0012, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.004, 0.022, 0.055),
			Vector3(0.0305, 0.028, -0.06), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.003, 0.06, 0.005),
			Vector3(-0.031, 0.025, 0.1), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.062, 0.09, 0.012),
			Vector3(0, 0.02, -0.185), Vector3.ZERO, 0.0015, 3)
	# .45 盒式弹匣（独立命名节点 mag_thompson：原点=匣顶中心、curved_mag
	# 向下生长——4° 三段微弧 + 钢底板，亮钢与蓝钢机匣分层；匣顶 7mm 藏进
	# 弹匣井防接缝）
	var mag := Node3D.new()
	mag.name = "mag_thompson"
	mag.position = Vector3(0, -0.058, -0.155)
	root.add_child(mag)
	# 弹匣 dark（2026-10 二轮判图「SMG 银白弹匣」：steel 直射渲染 0.6+
	# 读作银白——近黑钢与蓝钢机匣分层保留）
	# 弹匣 dark（四刀压暗后 dark 渲 ~0.3 暗部级别；_old5_mats 无 blued 键）
	GUN_LIB.curved_mag(mag, dark, Vector3(0.04, 0.13, 0.068), 4.0, 3, 3)
	# 枪管（36 段高分段 + 枪口端螺纹环×2 作枪管箍）+ 平直枪口帽
	GUN_LIB.barrel(root, steel, 0.26, 0.034, Vector3(0, 0.03, -0.31),
			Vector3(90, 0, 0), 2, 36)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.024, 0.024, 0.03),
			Vector3(0, 0.03, -0.45), Vector3.ZERO, 0.0012, 4)
	# 前准星（基座 + 护耳双柱 + 准星柱，骑枪管上）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.026, 0.014, 0.02),
			Vector3(0, 0.054, -0.42), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.005, 0.02, 0.005),
			Vector3(-0.01, 0.069, -0.42), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.005, 0.02, 0.005),
			Vector3(0.01, 0.069, -0.42), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.004, 0.018, 0.005),
			Vector3(0, 0.066, -0.42), Vector3.ZERO, 0.0006, 2)
	# 固定觇孔照门（基座 + 照门片，机匣尾上）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.028, 0.022, 0.02),
			Vector3(0, 0.078, 0.06), Vector3.ZERO, 0.001, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.004, 0.016, 0.006),
			Vector3(0, 0.088, 0.06), Vector3.ZERO, 0.0006, 2)
	# 右侧拉机柄（柄杆 + 球钮）+ 左侧弹匣卡笋
	GUN_LIB.chamfer_box(root, steel, Vector3(0.014, 0.016, 0.05),
			Vector3(0.038, 0.03, 0.05), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.02, 0.02, 0.02),
			Vector3(0.038, 0.03, 0.078), Vector3.ZERO, 0.001, 2)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.012, 0.012, 0.025),
			Vector3(-0.036, -0.005, 0.07), Vector3.ZERO, 0.0008, 3)
	# 横向木护木（walnut s10）+ 前竖握把（walnut s8 + 底垫）
	GUN_LIB.chamfer_box(root, walnut, Vector3(0.058, 0.062, 0.24),
			Vector3(0, -0.005, -0.27), Vector3.ZERO, 0.003, 10)
	GUN_LIB.chamfer_box(root, walnut, Vector3(0.034, 0.095, 0.048),
			Vector3(0, -0.09, -0.31), Vector3.ZERO, 0.002, 8)
	GUN_LIB.chamfer_box(root, walnut, Vector3(0.04, 0.012, 0.054),
			Vector3(0, -0.14, -0.31), Vector3.ZERO, 0.001, 3)
	# 扳机护圈 + 扳机
	GUN_LIB.chamfer_box(root, dark, Vector3(0.012, 0.01, 0.065),
			Vector3(0, -0.083, 0.03), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.008, 0.028, 0.008),
			Vector3(0, -0.07, 0.045), Vector3.ZERO, 0.0008, 3)
	# 后握把（指棱高模握把、后倾 20°）——grip() 顶锚=旋转支点，旧
	# _add_grip 中心锚=旋转支点，迁移用矢量式（含 z！）：pos = 旧盒心
	# + Rx(−20°)·(0, 0.0575, 0) = (0, -0.095+0.054, 0.15-0.0197)
	# = (0, -0.0410, 0.1303)——8 角点与旧模偏差 ≤0.05mm（矩阵精算）
	GUN_LIB.grip(root, walnut, 0.115, Vector3(0, -0.0410, 0.1303), 20.0,
			0.046, 0.11)
	# 木质固定枪托（下斜 5°）+ 钢托底板——2026-10 判图「枪托衔接断缝」：
	# 托体 z 0.30→0.27 前移（托头 0.165 嵌入机匣尾 0.17 内 5mm，walnut 与
	# 机匣握把同色区互嵌读作一体托颈），托底板随行 0.405→0.375
	GUN_LIB.chamfer_box(root, walnut, Vector3(0.052, 0.095, 0.21),
			Vector3(0, -0.095, 0.27), Vector3(-5, 0, 0), 0.003, 10)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.056, 0.1, 0.014),
			Vector3(0, -0.115, 0.375), Vector3.ZERO, 0.0015, 6)
	return root


## M7 战斗步枪（三角洲在册战斗步枪，2026-12-07 GLB 摘除·程序化整枪重做——
## XM7 / SIG MCX SPEAR 系，6.8×51mm 全威力口径；img_01 主参考消音常见态 +
## img_02/03 裸枪态/img_04 护木特写/img_06/07 骨架托镂空，features.md 15 条
## 特征逐条落件，HDGunLib 高模重建）：
## ①【★特征1】XM7/SPEAR 系长身轮廓：全长 ≈1.17 模型尺（消音常见态）——
##    宽体大护木包粗枪管 + 贯通上导轨 + 骨架折叠托，侧视重心偏后、前段修长
## ②【★特征2】宽体 M-LOK 多孔护木：宽 0.058×高 0.075 大倒角八边棱面（明显高于
##    AR 标准护木），侧壁上下两排斜置条形 M-LOK 槽×4×2 + 前段斜切椭圆散热
##    孔×5×2 + 底面 M-LOK×3，顶部轨基与机匣上盖连成一条平直导轨线
## ③【★特征3】短粗直弹匣：20 发 6.8×51 短直匣（R2 直匣化 + R3 筋条
##    贴面化：一段式 0.054×0.105×0.080 宽厚匣身+贴面平直横筋×3（凸
##    0.75mm/面）+底板、垂直 90° 无前倾〔2026-12-13 用户定案〕、匣口前
##    缘斜切护指台阶）——mag_m7 独立命名节点，30 发细长 STANAG 一眼区分
## ④ 平直贯通上导轨：轨基自护木前 z -0.515 直通机匣尾 z 0.115 + 楔齿×10，
##    前后各立小型机械照门/准星（双护耳准星柱 + 觇孔环照门，_finish_gun
##    iron 分支跳过兜底机瞄片——mk47 立轨瞄具同先例）
## ⑤ 骨架式可折叠伸缩枪托：铰链座+铰链销+大颗铰接钮（机匣后端）+ 右释放
##    拨片 + 暗外套管/亮钢内杆双段伸缩（外露 42mm 读「伸缩」）+ 托上杆
##    （R3 加长 0.13）/下斜撑/第二斜杆/中横杆围出多格镂空（R3 img_07
##    双斜杆桁架语）+ 贴腮板 + 托底立板带贴腮凸台 + 杆底走线暗槽 +
##    网格孔 + 抵肩垫
## ⑥ 粗枪管 + 大体积枪口件：Ø0.034 粗管裸露段仅 50mm（R2 加粗缩短），
##    Ø0.056×185mm 圆柱消音筒（高≈护木 75%）尾锁环/接缝环带×2/前挡环/
##    内衬亮钢膛——外观考证件（音效/火光走普通枪路径，消音机制只认改枪
##    台 sup_provider，mcxlt 同例）
## ⑦ 大号方形上下分体机匣：左壁钢框抛壳窗+暗腔+防尘盖铰链线/盖面斜板
##    （R2 放大可辨）+ 右后端 SPEAR 式拉机柄（R2 加粗：杆+圆柱头，非 AR
##    T 形）+ 右壁侧翻瞄具位贴板 + 尾缘 QD 吊环 + 左壁白铭文区
##    （mark_label「M7」+「6.8×51mm」，features 特征13）
## ⑧ M-LOK 直装前握把（R2 放大：护木下侧中段 0.072 高下垂爪+钢指棱×3，
##    features 特征9 img_03）+ 闭环扳机护圈 + AR 式直握把带指槽
##    （grip 指棱，features 特征12）
## 全枪哑光黑金属+黑聚合物双材质（img_02/03 原厂配色，features 特征13——
## FDE 旧涂装随重做退役）；暗色枪身微自发光 0.32（_old5_mats 工厂）。
## 持握锚：grip 顶锚 (0,-0.052,0.078) → HOLD_DELTA 精算 Δ=(0,0.030,-0.0798)
## （MK4 基准 (0,-0.022,-0.0018)，29c 持握锚 ±1.5mm 断言同链）。
static func _old5_rifle() -> Node3D:
	var root := Node3D.new()
	var mats := _old5_mats()
	var dark: StandardMaterial3D = mats["dark"]
	var steel: StandardMaterial3D = mats["steel"]
	var poly: StandardMaterial3D = mats["poly"]
	var alu: StandardMaterial3D = mats["alu"]   # 抛壳窗亮银内腔衬板（R4）
	# ⑦ 大号方形上下分体机匣（上机匣 y -0.002..0.073 z -0.165..0.125 +
	#    下机匣嵌上机匣底 + 弹匣井垂在下机匣前下——井顶 0.002 嵌下机匣
	#    底防接缝）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.062, 0.075, 0.29),
			Vector3(0, 0.0355, -0.02), Vector3.ZERO, 0.003, 16)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.056, 0.058, 0.20),
			Vector3(0, -0.026, 0.03), Vector3.ZERO, 0.0025, 12)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.054, 0.075, 0.085),
			Vector3(0, -0.0625, -0.095), Vector3.ZERO, 0.002, 8)
	# ④ 平直贯通上导轨（第一识别线）：轨基自护木前直通机匣尾一条平线（底
	#    0.0725 嵌机匣顶 0.073 半 mm 防共面）+ 连续楔齿×10（钢；齿底 0.084
	#    嵌轨基顶 0.0845 半 mm，齿顶 0.091 = 镜座锚）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.028, 0.012, 0.63),
			Vector3(0, 0.0785, -0.20), Vector3.ZERO, 0.0015, 12)
	for i in 10:
		GUN_LIB.chamfer_box(root, steel, Vector3(0.031, 0.006, 0.016),
				Vector3(0, 0.0875, 0.10 - 0.058 * float(i)), Vector3.ZERO,
				0.001, 5)
	# ② 宽体 M-LOK 多孔护木（★第二识别件）：0.058 宽×0.075 高大倒角八边
	#    棱面（chamfer 8mm 读宽体截面，s28 高分段）——R2 验收加长到 0.395
	#    （口 -0.545，裸管段压到 55mm，img_01 消音态裸露段短）——尾段 15mm
	#    嵌进机匣前防接缝 + 前端硬边收口带随口前移
	GUN_LIB.chamfer_box(root, poly, Vector3(0.058, 0.075, 0.395),
			Vector3(0, 0.042, -0.3475), Vector3.ZERO, 0.008, 28)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.062, 0.079, 0.012),
			Vector3(0, 0.042, -0.539), Vector3.ZERO, 0.001, 8)
	# ② 侧壁上下两排条形 M-LOK 槽（R2 验收返工：原单排长槽+4 小方孔读
	#    「1 槽 4 孔」——img_04 侧壁实为上下两排斜置长槽）+ 前段斜切椭圆
	#    散热孔×5×2（img_01/04 斜切语：32° 斜置椭圆长孔读「斜切孔列」，
	#    z -0.36..-0.52 与上排槽净空 ≥6mm）+ 底面 M-LOK 槽×3（z
	#    -0.34..-0.1475，尾槽让开前握把嵌位）
	for sx in [-1.0, 1.0]:
		var fx := float(sx)
		for i in 4:
			GUN_LIB.chamfer_box(root, dark, Vector3(0.004, 0.016, 0.078),
					Vector3(0.0295 * fx, 0.058, -0.20 - 0.08 * float(i)),
					Vector3(0, 0, 18), 0.0008, 3)
		for i in 5:
			GUN_LIB.chamfer_box(root, dark, Vector3(0.004, 0.034, 0.014),
					Vector3(0.0295 * fx, 0.028, -0.36 - 0.037 * float(i)),
					Vector3(0, 0, 32), 0.0008, 3)
	for i in 3:
		GUN_LIB.chamfer_box(root, dark, Vector3(0.026, 0.004, 0.085),
				Vector3(0, 0.0055, -0.19 - 0.075 * float(i)), Vector3.ZERO,
				0.0008, 3)
	# ⑧ M-LOK 直装前握把（R2 验收放大成型：护木下侧中段 -0.36、0.030 宽
	#    ×0.072 高下垂爪 + 亮钢指棱×3 贴前脸 2.5mm 凸出——原 0.058 高小块
	#    影棚图读「小凸块」不可辨）
	GUN_LIB.chamfer_box(root, poly, Vector3(0.030, 0.072, 0.042),
			Vector3(0, -0.023, -0.36), Vector3(-25, 0, 0), 0.0015, 8)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.026, 0.005, 0.006),
			Vector3(0, -0.0399, -0.3774), Vector3(-25, 0, 0), 0.0006, 2)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.026, 0.005, 0.006),
			Vector3(0, -0.0508, -0.3723), Vector3(-25, 0, 0), 0.0006, 2)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.026, 0.005, 0.006),
			Vector3(0, -0.0617, -0.3673), Vector3(-25, 0, 0), 0.0006, 2)
	# ⑥ 粗枪管（R2 验收返工：Ø0.028→0.034 加粗 + 裸露段 110→55mm——
	#    护木口 -0.545 至消音筒尾 -0.60，img_01 消音态裸露段短、前段粗壮）
	#    + 大体积圆柱消音筒（加长 155→185mm 前移，Ø0.056≈护木高 75%，
	#    img_01 主参考态；尾锁环 + 接缝环带×2 + 前挡环 + 内衬亮钢膛，
	#    外观考证件音效不改）
	GUN_LIB.barrel(root, dark, 0.12, 0.034, Vector3(0, 0.040, -0.575),
			Vector3(90, 0, 0), 0, 36)
	GUN_LIB.tube(root, dark, 0.185, 0.056, Vector3(0, 0.040, -0.6875),
			Vector3(90, 0, 0), 0.004, 0, steel, 3, 40)
	GUN_LIB.torus_ring(root, dark, 0.017, 0.032, Vector3(0, 0.040, -0.612),
			Vector3(90, 0, 0))
	GUN_LIB.torus_ring(root, dark, 0.0265, 0.0285, Vector3(0, 0.040, -0.645),
			Vector3(90, 0, 0), 24, 12)
	GUN_LIB.torus_ring(root, dark, 0.0265, 0.0285, Vector3(0, 0.040, -0.670),
			Vector3(90, 0, 0), 24, 12)
	GUN_LIB.torus_ring(root, dark, 0.015, 0.027, Vector3(0, 0.040, -0.775),
			Vector3(90, 0, 0))
	GUN_LIB.tube(root, dark, 0.010, 0.034, Vector3(0, 0.040, -0.780),
			Vector3(90, 0, 0), 0.003, 0, steel, 3, 24)
	# ⑦ 左壁抛壳窗 + 防尘盖（R5 凸台式补建模：R3/R4 图证盖面贴壁斜板在
	#    左壁读不出「盖」形态——盖板加厚 0.007 凸壁 6mm + 尾端上翘 14°
	#    读「防尘盖半开」+ 前缘停止横档（AR 抛壳窗防尘盖语）；暗框 +
	#    alu 亮银内腔衬板保持（img_01 开口亮金属内腔，背光可读）；钢铰
	#    链线保持）+ 白铭文区（features 特征7/13；mark_label 单面贴花不
	#    进顶点账）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.004, 0.038, 0.105),
			Vector3(-0.0335, 0.038, -0.05), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, alu, Vector3(0.005, 0.030, 0.088),
			Vector3(-0.0325, 0.038, -0.05), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.004, 0.005, 0.105),
			Vector3(-0.0345, 0.0595, -0.05), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.007, 0.026, 0.098),
			Vector3(-0.0350, 0.047, -0.048), Vector3(14, 0, 0), 0.0008, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.005, 0.006, 0.092),
			Vector3(-0.0355, 0.034, -0.048), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.mark_label(root, "M7", Vector3(-0.0325, 0.066, -0.125),
			Vector3(0, -90, 0), 0.00026, Color(0.85, 0.86, 0.88))
	GUN_LIB.mark_label(root, "6.8×51mm", Vector3(-0.0325, 0.054, -0.125),
			Vector3(0, -90, 0), 0.0002, Color(0.70, 0.71, 0.73))
	# ⑦ 左壁水平分模刻线×2（R3 验收「侧壁近乎全黑无细节刻线」返工：上下
	#    分缝钢细条嵌壁 1mm 凸 1mm，与抛壳窗/铭文同层读「机匣细节」）
	GUN_LIB.chamfer_box(root, steel, Vector3(0.004, 0.003, 0.24),
			Vector3(-0.0325, 0.020, 0.0), Vector3.ZERO, 0.0005, 2)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.004, 0.003, 0.24),
			Vector3(-0.0325, 0.006, 0.0), Vector3.ZERO, 0.0005, 2)
	# ⑦ 右后端 SPEAR 式拉机柄（R2 验收放大：杆加粗 0.020×0.016×0.062 +
	#    圆柱头 ⌀26 亮钢——非 AR T 形）+ 右壁侧翻瞄具位贴板
	GUN_LIB.chamfer_box(root, steel, Vector3(0.020, 0.016, 0.062),
			Vector3(0.036, 0.052, 0.082), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.barrel(root, steel, 0.014, 0.026, Vector3(0.043, 0.052, 0.116),
			Vector3(0, 0, 90), 0, 20)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.004, 0.014, 0.034),
			Vector3(0.0315, 0.024, 0.02), Vector3.ZERO, 0.0006, 2)
	# ⑦ 尾缘 QD 吊环孔（机匣尾左下竖环——环顶 4mm 嵌下机匣底缘外露可辨）
	GUN_LIB.torus_ring(root, steel, 0.004, 0.010, Vector3(-0.026, -0.061, 0.118),
			Vector3(0, 0, 90), 28, 18)
	# ⑧ 闭环扳机护圈（底梁嵌下机匣底 + 前后柱）+ 扳机
	GUN_LIB.chamfer_box(root, dark, Vector3(0.012, 0.007, 0.075),
			Vector3(0, -0.0565, 0.015), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.012, 0.026, 0.008),
			Vector3(0, -0.042, -0.022), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.012, 0.026, 0.008),
			Vector3(0, -0.042, 0.052), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.008, 0.024, 0.008),
			Vector3(0, -0.038, 0.012), Vector3(10, 0, 0), 0.0006, 2)
	# ⑧ AR 式直握把带指槽（features 特征12；grip() 顶锚=旋转支点兼
	#    grip_hold 命名锚——(0,-0.052,0.078) 嵌下机匣底（y -0.055 承锚），
	#    HOLD_DELTA 同步精算 Δ=(0,0.030,-0.0798)）
	GUN_LIB.grip(root, poly, 0.100, Vector3(0, -0.052, 0.078), 20.0,
			0.038, 0.052, steel)
	# ⑤ 侧折叠+可伸缩双功能骨架托（features 特征5）：铰链座（嵌机匣尾）+
	#    铰链销 + 大颗折叠铰接钮（左 ⌀32 亮钢）+ 右释放拨片 + 伸缩短管/
	#    亮钢内杆双段（外露 42mm 读「伸缩」，托杆中空可穿线缆）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.044, 0.055, 0.05),
			Vector3(0, 0.030, 0.148), Vector3.ZERO, 0.002, 12)
	GUN_LIB.barrel(root, steel, 0.056, 0.010, Vector3(0, 0.032, 0.150),
			Vector3(0, 0, 90), 0, 16)
	GUN_LIB.barrel(root, steel, 0.020, 0.032, Vector3(-0.031, 0.032, 0.150),
			Vector3(0, 0, 90), 0, 24)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.010, 0.018, 0.024),
			Vector3(0.026, 0.024, 0.150), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.tube(root, dark, 0.07, 0.030, Vector3(0, 0.030, 0.206),
			Vector3(90, 0, 0), 0.004, 0, null, 3, 32)
	GUN_LIB.tube(root, steel, 0.062, 0.018, Vector3(0, 0.027, 0.2535),
			Vector3(90, 0, 0), 0.003, 0, null, 2, 24)
	# ⑤ 骨架托体（R3 验收返工：托上杆加长 0.115→0.13、补第二斜杆——
	#    img_07 桁架语为上杆+双平行斜杆多格镂空；浅斜 11° 上端嵌托上杆
	#    中段、下端插托底立板，与 30° 下斜撑/中横杆围出多格，杆件均与
	#    铰链座/托底立板实体嵌接不悬浮）
	GUN_LIB.chamfer_box(root, poly, Vector3(0.024, 0.028, 0.13),
			Vector3(0, 0.036, 0.31), Vector3(3, 0, 0), 0.0015, 8)
	GUN_LIB.chamfer_box(root, poly, Vector3(0.040, 0.012, 0.10),
			Vector3(0, 0.0545, 0.305), Vector3(3, 0, 0), 0.001, 6)
	GUN_LIB.chamfer_box(root, poly, Vector3(0.018, 0.018, 0.21),
			Vector3(0, -0.008, 0.284), Vector3(30, 0, 0), 0.0015, 8)
	GUN_LIB.chamfer_box(root, poly, Vector3(0.016, 0.016, 0.124),
			Vector3(0, 0.032, 0.317), Vector3(-11, 0, 0), 0.0012, 6)
	GUN_LIB.chamfer_box(root, poly, Vector3(0.016, 0.014, 0.19),
			Vector3(0, 0.006, 0.288), Vector3(10, 0, 0), 0.0012, 6)
	# ⑤ 托上杆底部中空走线暗槽（features 特征5「托杆中空可穿线缆」的读法：
	#    杆底嵌暗色长槽板，槽顶嵌杆体 1mm 不悬浮）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.010, 0.004, 0.115),
			Vector3(0, 0.0215, 0.31), Vector3(3, 0, 0), 0.0006, 2)
	# ⑤ 高托底立板（上接上杆尾、下收斜撑端）+ 顶部贴腮凸台（R2 验收补：
	#    立板顶后斜贴面，img_03/06 托底板带贴腮面）+ 两侧网格镂空孔×2×2
	#    + 抵肩垫 + 托底前钩 + 伸缩锁扣钮
	GUN_LIB.chamfer_box(root, poly, Vector3(0.036, 0.125, 0.016),
			Vector3(0, 0.0, 0.372), Vector3.ZERO, 0.002, 12)
	GUN_LIB.chamfer_box(root, poly, Vector3(0.038, 0.010, 0.016),
			Vector3(0, 0.062, 0.372), Vector3(-14, 0, 0), 0.0008, 4)
	for sx in [-1.0, 1.0]:
		var gx := float(sx)
		for i in 2:
			GUN_LIB.chamfer_box(root, dark, Vector3(0.002, 0.020, 0.024),
					Vector3(0.0185 * gx, 0.028 - 0.034 * float(i), 0.372),
					Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.044, 0.118, 0.010),
			Vector3(0, 0.0, 0.3835), Vector3.ZERO, 0.0012, 10)
	GUN_LIB.chamfer_box(root, poly, Vector3(0.030, 0.020, 0.028),
			Vector3(0, -0.050, 0.352), Vector3.ZERO, 0.001, 4)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.018, 0.010, 0.026),
			Vector3(0.022, 0.012, 0.208), Vector3.ZERO, 0.0008, 3)
	# ④ 前后立轨机械瞄具（features 特征4「前后各立小型机械照门/准星」）：
	#    前准星（基座+准星柱+双护耳，骑护木段轨）+ 后照门（基座+立柱+
	#    觇孔环，骑机匣尾段轨——_finish_gun iron 分支跳过兜底机瞄片）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.020, 0.010, 0.026),
			Vector3(0, 0.090, -0.44), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.004, 0.014, 0.004),
			Vector3(0, 0.102, -0.44), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.004, 0.018, 0.008),
			Vector3(-0.008, 0.101, -0.44), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.004, 0.018, 0.008),
			Vector3(0.008, 0.101, -0.44), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.022, 0.012, 0.028),
			Vector3(0, 0.091, 0.07), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.008, 0.014, 0.006),
			Vector3(0, 0.104, 0.073), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.torus_ring(root, steel, 0.0035, 0.0065, Vector3(0, 0.113, 0.073),
			Vector3(90, 0, 0), 24, 12)
	# ③ 短粗直弹匣 ★（20 发 6.8×51：R2 验收返工——curved_mag 分段叠接
	#    读「叠币波浪边+弧形长匣」，改一段式直匣 0.054×0.105×0.080（缩短
	#    1/3、加宽匣身）、横向加强筋×3 改同色 poly 全宽平直凸条（靠几何
	#    凸起读影，mcxlt 匣肋同法——dark 对比色强反差是叠币观感根因）、
	#    匣口前缘斜切护指台阶保留）——mag_m7 独立命名节点（换弹手沿锚
	#    跟随契约），匣顶 2mm 藏进弹匣井防接缝。
	#    垂直 90°（2026-12-13 用户定案：三角洲 M7 弹匣垂直无前倾；R2 的
	#    2° 微前倾退役）——井/匣 z 同轴 -0.095 对齐弹匣井
	var mag := Node3D.new()
	mag.name = "mag_m7"
	mag.position = Vector3(0, -0.098, -0.095)
	mag.rotation_degrees = Vector3.ZERO   # 垂直 90°（用户定案，2° 前倾退役）
	root.add_child(mag)
	GUN_LIB.chamfer_box(mag, poly, Vector3(0.054, 0.105, 0.080),
			Vector3(0, -0.0525, 0), Vector3.ZERO, 0.002, 10)
	# 横向加强筋×3（R3 验收返工：0.058 全宽凸 2mm/面读「叠盘外凸缘」——
	# img_02/03 为贴面平直筋条：宽 0.0555 每面仅凸 0.75mm 读浅埂）
	for i in 3:
		GUN_LIB.chamfer_box(mag, poly, Vector3(0.0555, 0.005, 0.084),
				Vector3(0, -0.024 - 0.032 * float(i), 0), Vector3.ZERO,
				0.0006, 2)
	GUN_LIB.chamfer_box(mag, poly, Vector3(0.058, 0.012, 0.088),
			Vector3(0, -0.108, 0), Vector3.ZERO, 0.0015, 3)
	GUN_LIB.chamfer_box(mag, dark, Vector3(0.050, 0.008, 0.016),
			Vector3(0, -0.012, -0.042), Vector3(30, 0, 0), 0.0006, 2)
	# 背带环×2（护木底 z -0.312 净空带——底 M-LOK 槽 s3 与前握把之间
	# 28mm 裸底，环顶 1.5mm 嵌护木底 + 托底立板左侧实嵌，环面 ⊥ X 竖环
	# 不悬浮）
	GUN_LIB.torus_ring(root, steel, 0.004, 0.011, Vector3(0, -0.005, -0.312),
			Vector3(0, 0, 90), 28, 18)
	GUN_LIB.torus_ring(root, steel, 0.004, 0.011,
			Vector3(-0.020, -0.030, 0.372), Vector3(0, 0, 90), 28, 18)
	return root


## 泵动霰弹（12 号）——三角洲 M870 整枪重做（雷明顿 870 系，img_01 主参考
## 国际服改枪台形态；2026-12-05 雷明顿 870 GLB 摘除、程序化路径接管；
## 同日精修 2/3/4 轮按验收差距清单迭代）：
## ① 亮银阳极钢机匣（img_01 两色对比：银钢机匣 vs 黑聚合物托组；金属度
##    0.65 抛亮 + 铭牌周金属反光；4 轮：顶面倒圆帽、删斜切鼻白鳍块、扳机
##    座板后段 -10° 收腰）+ 左壁凹陷刻字 CENTAC 铭牌（暗色凹板 + 亮刻字
##    mark_label）+ 右抛壳窗暗板
## ② 机匣顶部整段皮卡汀尼导轨（轨基 + 楔齿×8）
## ③ 机匣前端蛙跳照门（直立觇孔环）+ 导轨后端蛙跳照门块 + 珠状枪口准星
##    （顶部肋条骑枪管背，4 轮：珠放大 + 双护耳环圈）
## ④ 细长 12 号枪管（18.5 吋段，前伸占全长 ~52%，尾段藏机匣投影）+ 正下
##    并行管式弹仓（6 发，管口带台阶帽 + 内凹钢膛，双管夹×2 + 双 action
##    杆——泵动上膛/管式供弹识别特征，无任何盒式弹匣/弹匣井）
## ⑤ 枪口斜切短消焰器（前开口筒 + 内衬亮钢膛 + 斜切端面盘）
## ⑥ 黑聚合物 M-LOK 泵动护木（4 轮：平侧壁方筒 1.32× 弹仓管——img_01
##    Magpul 式；侧 2×3 + 底 3 硬边 M-LOK 槽板 + 前后硬边端带）
## ⑦ 闭环扳机护圈（底梁 + 下弓 + 前后柱，870 一体式护圈语）+
##    手枪握把（聚合物指棱）+ 伸缩托三段式（4 轮：托座+单缓冲管梁+
##    贴腮板+底托垫——img_01 单梁骨架伸缩托）
## 管供弹无盒匣（mag_of 动画匣隐、无静置匣件——盒匣挂管供弹武器是类型错误）；
## 暗色枪身微自发光 0.32（_old5_mats 工厂）。
static func _old5_shotgun() -> Node3D:
	var root := Node3D.new()
	var mats := _old5_mats()
	var steel: StandardMaterial3D = mats["steel"]
	var dark: StandardMaterial3D = mats["dark"]
	var alu: StandardMaterial3D = mats["alu"]
	var poly: StandardMaterial3D = mats["poly"]
	# ① 亮银阳极机匣（z -0.16..0.12：低扁修长钢机匣——5 轮差距3：主箱高
	# 0.037+顶圆帽 0.011，总高 0.048 比 4 轮 0.057 压 15.8%（y 0.0345..0.0825，
	# 铭牌/导轨齿尺寸不动）；4 轮差距1：删斜切鼻白鳍块（管/枪管尾段藏进
	# 机匣投影，下轮廓低矮连续）；下接扳机座板两段——前段托护圈柱、后段
	# -10° 收腰并窄于前段（0.040 vs 0.048），向握把座一体收腰）
	GUN_LIB.chamfer_box(root, alu, Vector3(0.056, 0.037, 0.28),
			Vector3(0, 0.053, -0.02), Vector3.ZERO, 0.003, 10)
	GUN_LIB.chamfer_box(root, alu, Vector3(0.056, 0.011, 0.28),
			Vector3(0, 0.077, -0.02), Vector3.ZERO, 0.005, 10)
	# 扳机座板·前段（托护圈前后柱，y 0.002..0.035 嵌机匣底）
	GUN_LIB.chamfer_box(root, alu, Vector3(0.048, 0.033, 0.10),
			Vector3(0, 0.0185, 0.03), Vector3.ZERO, 0.002, 6)
	# 扳机座板·后段收腰（-10° 后倾下收、宽 0.040<0.048，尾接托座嵌握把锚）
	GUN_LIB.chamfer_box(root, alu, Vector3(0.040, 0.031, 0.05),
			Vector3(0, 0.020, 0.105), Vector3(-10, 0, 0), 0.002, 6)
	# 左壁 CENTAC 凹陷刻字铭牌（暗色凹板嵌机匣壁 + 亮刻字，rot_y -90 左壁外）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.004, 0.024, 0.075),
			Vector3(-0.0285, 0.052, -0.05), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.mark_label(root, "CENTAC", Vector3(-0.0315, 0.054, -0.05),
			Vector3(0, -90, 0), 0.00022, Color(0.85, 0.86, 0.88))
	GUN_LIB.mark_label(root, "M870 12GA", Vector3(-0.0315, 0.044, -0.05),
			Vector3(0, -90, 0), 0.00016, Color(0.70, 0.71, 0.73))
	# 右抛壳窗（暗板开窗读法，870 右侧抛壳；无拉机柄——上膛/抛壳全靠泵动）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.004, 0.02, 0.06),
			Vector3(0.0285, 0.05, -0.05), Vector3.ZERO, 0.0008, 3)
	# ② 机匣顶皮卡汀尼导轨：轨基（骑机匣顶 0.0825）+ 楔齿×8（钢）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.03, 0.012, 0.26),
			Vector3(0, 0.0885, -0.03), Vector3.ZERO, 0.0015, 6)
	for i in 8:
		GUN_LIB.chamfer_box(root, steel, Vector3(0.032, 0.006, 0.014),
				Vector3(0, 0.0975, 0.07 - 0.0264 * float(i)), Vector3.ZERO,
				0.001, 5)
	# ③ 机匣前端蛙跳照门（直立觇孔环：底座+立柱+环，孔轴沿枪管）+ 枪口珠准星
	GUN_LIB.chamfer_box(root, dark, Vector3(0.024, 0.012, 0.032),
			Vector3(0, 0.1065, -0.125), Vector3.ZERO, 0.001, 4)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.016, 0.024, 0.008),
			Vector3(0, 0.1245, -0.125), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.torus_ring(root, dark, 0.0055, 0.0095, Vector3(0, 0.130, -0.125),
			Vector3(90, 0, 0))
	# 导轨后端小型蛙跳照门块（img_06——基座+立柱+钢缺口条，z 0.062 骑楔齿段）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.024, 0.010, 0.028),
			Vector3(0, 0.1055, 0.062), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.016, 0.014, 0.008),
			Vector3(0, 0.1175, 0.062), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.010, 0.004, 0.004),
			Vector3(0, 0.1195, 0.0675), Vector3.ZERO, 0.0006, 2)
	# 枪口珠状准星（5 轮差距4 返工：方柱块→小球头珠准星——细柱+亮钢球头，
	# img_05/06 珠状语）+ 双护耳环圈（基嵌裸管顶 2mm、耳高过珠心）
	GUN_LIB.chamfer_box(root, steel, Vector3(0.004, 0.010, 0.004),
			Vector3(0, 0.083, -0.615), Vector3.ZERO, 0.0006, 2)
	var bead := SphereMesh.new()
	bead.radius = 0.005
	bead.height = 0.01
	bead.radial_segments = 12
	bead.rings = 6
	bead.material = steel
	var bead_mi := MeshInstance3D.new()
	bead_mi.mesh = bead
	bead_mi.position = Vector3(0, 0.090, -0.615)
	root.add_child(bead_mi)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.004, 0.022, 0.016),
			Vector3(-0.010, 0.087, -0.615), Vector3.ZERO, 0.0008, 2)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.004, 0.022, 0.016),
			Vector3(0.010, 0.087, -0.615), Vector3.ZERO, 0.0008, 2)
	# ④ 细长 12 号枪管（z -0.10..-0.655，18.5 吋战术管段前伸——管段占全长
	# ~52%（img_01 比例）；尾段 50mm 藏进机匣投影（4 轮差距1：斜切鼻删除后
	# 下轮廓连续）；发黑钢 dark——2026-10 二轮判图「霰弹枪发光白面」口径
	# 保留）+ 顶部肋条（骑枪管背）
	GUN_LIB.barrel(root, dark, 0.555, 0.036, Vector3(0, 0.06, -0.3775),
			Vector3(90, 0, 0), 0, 36)
	# 顶部肋条（5 轮差距★1-导轨返工：截短至泵护木上方即止 z -0.45..-0.22，
	# 枪管前段恢复圆管裸露——珠准星改骑裸管）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.016, 0.005, 0.23),
			Vector3(0, 0.0805, -0.335), Vector3.ZERO, 0.0008, 3)
	# 管式弹仓（正下并行，z -0.10..-0.63 与枪管等长前伸、尾段同藏机匣投影
	# ——双管并列识别特征；OD 0.028 明显细于枪管 0.036，img_01/05 粗细对比）
	GUN_LIB.tube(root, dark, 0.53, 0.028, Vector3(0, 0.016, -0.365),
			Vector3(90, 0, 0), 0.003, 0, null, 3, 32)
	# 弹仓管口帽（台阶端面 + 内凹钢膛：帽筒外径 0.032 > 管身 0.028 台阶，
	# 帽内钢衬探出读凹口）
	GUN_LIB.tube(root, dark, 0.014, 0.032, Vector3(0, 0.016, -0.633),
			Vector3(90, 0, 0), 0.004, 0, steel, 3, 24)
	# 双管夹×2（薄箍硬边：环管 2.25mm、外凸 2.5mm——img_01/05 薄钢箍语，
	# 立柱顶枪管底）
	GUN_LIB.torus_ring(root, steel, 0.014, 0.019, Vector3(0, 0.016, -0.21),
			Vector3(90, 0, 0))
	GUN_LIB.torus_ring(root, steel, 0.014, 0.019, Vector3(0, 0.016, -0.60),
			Vector3(90, 0, 0))
	GUN_LIB.chamfer_box(root, steel, Vector3(0.012, 0.018, 0.012),
			Vector3(0, 0.038, -0.21), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.012, 0.018, 0.012),
			Vector3(0, 0.038, -0.60), Vector3.ZERO, 0.0008, 3)
	# 双 action 杆（870 标准底把：泵托后两根细钢杆并行弹仓两侧、尾段沿管
	# 藏进机匣鼻下——5 轮机匣压薄后底沿 0.0325，杆延至 -0.10 保持连续）
	GUN_LIB.chamfer_box(root, steel, Vector3(0.006, 0.008, 0.19),
			Vector3(-0.016, 0.016, -0.195), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.006, 0.008, 0.19),
			Vector3(0.016, 0.016, -0.195), Vector3.ZERO, 0.0006, 3)
	# ⑤ 枪口斜切短消焰器（前开口筒 + 内衬亮钢膛 + 斜切端面盘——img_01
	# 枪口斜切短消焰器的侧视斜线轮廓）
	GUN_LIB.tube(root, dark, 0.053, 0.044, Vector3(0, 0.06, -0.6815),
			Vector3(90, 0, 0), 0.003, 0, steel, 3, 32)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.044, 0.044, 0.005),
			Vector3(0, 0.06, -0.7075), Vector3(14, 0, 0), 0.0008, 3)
	# ⑥ 黑聚合物 M-LOK 泵动护木（5 轮差距特征4 返工：护木体换亮一档黑聚
	# 合物 poly，M-LOK 槽板改暗色长条孔内嵌——孔列对比语言；宽 0.037 =
	# 弹仓管 1.32 倍平侧壁方筒，z -0.445..-0.285；两侧各 3 + 底 3 长条孔；
	# 前后硬边端带包方筒）
	GUN_LIB.chamfer_box(root, poly, Vector3(0.037, 0.034, 0.16),
			Vector3(0, 0.014, -0.365), Vector3.ZERO, 0.0025, 8)
	for mz_i in 3:
		var mz := -0.415 + 0.05 * float(mz_i)
		GUN_LIB.chamfer_box(root, dark, Vector3(0.005, 0.014, 0.044),
				Vector3(-0.0168, 0.014, mz), Vector3.ZERO, 0.0008, 3)
		GUN_LIB.chamfer_box(root, dark, Vector3(0.005, 0.014, 0.044),
				Vector3(0.0168, 0.014, mz), Vector3.ZERO, 0.0008, 3)
		GUN_LIB.chamfer_box(root, dark, Vector3(0.014, 0.004, 0.044),
				Vector3(0, -0.0025, mz), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.040, 0.037, 0.010),
			Vector3(0, 0.014, -0.441), Vector3.ZERO, 0.0012, 4)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.040, 0.037, 0.010),
			Vector3(0, 0.014, -0.289), Vector3.ZERO, 0.0012, 4)
	# 闭环扳机护圈（底梁 + 下弓段 + 前后柱——870 一体式闭环护圈语）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.012, 0.006, 0.07),
			Vector3(0, -0.012, 0.032), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.012, 0.006, 0.048),
			Vector3(0, -0.0175, 0.030), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.012, 0.026, 0.008),
			Vector3(0, 0.001, 0.064), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.012, 0.026, 0.008),
			Vector3(0, 0.001, 0.0), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.008, 0.024, 0.007),
			Vector3(0, -0.002, 0.03), Vector3.ZERO, 0.0008, 3)
	# ⑦ 手枪握把（聚合物指棱、后倾 18°）——grip() 顶锚=旋转支点；
	# 顶锚 (0, 0.006, 0.085) = 扳机座板底后段（座板 y 0.001..0.031 承锚），
	# HOLD_DELTA 表同步精算 Δ = MK4 基准 − 本锚 = (0, -0.028, -0.0868)
	GUN_LIB.grip(root, dark, 0.105, Vector3(0, 0.006, 0.085), 18.0,
			0.036, 0.05, steel)
	# 伸缩托（5 轮差距★1-枪托返工：img_01 战术托轮廓——贴腮板 7° 前高后
	# 低斜楔骑梁尾、托底板 -12° 向后下斜切、尾端 -18° 下弯 toe 钩；托座+
	# 单缓冲管梁不变）
	GUN_LIB.chamfer_box(root, steel, Vector3(0.044, 0.056, 0.035),
			Vector3(0, 0.04, 0.115), Vector3.ZERO, 0.002, 6)
	GUN_LIB.tube(root, dark, 0.145, 0.026, Vector3(0, 0.038, 0.1975),
			Vector3(90, 0, 0), 0.004, 0, null, 3, 32)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.034, 0.020, 0.115),
			Vector3(0, 0.0555, 0.2925), Vector3(7, 0, 0), 0.002, 6)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.046, 0.085, 0.014),
			Vector3(0, 0.017, 0.3515), Vector3(-12, 0, 0), 0.0018, 6)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.040, 0.024, 0.010),
			Vector3(0, -0.026, 0.3505), Vector3(-18, 0, 0), 0.001, 4)
	return root


## FS-12 霰弹枪（三角洲在册 FS-12，国服 2026-01-29「蝶变时刻」赛季——
## 2026-12-06 全新并册；img_01 主参考，查证无需回退 SPAS-12）：
## ① AR 化方形机匣（y 0.017..0.087）+ 下机匣一体宽护圈（前缘斜切）+
##    一体手枪握把（grip_hold 命名锚 (0,0.0305,0.088)）
## ② 顶部全长皮卡汀尼导轨（轨基+楔齿×10，尾端照门护翼+觇孔、前端绿色
##    光纤片状准星——features 特征3/7）
## ③ 细长 12 号枪管（Ø0.034×0.45）+ 裸冠口环 + 枪口折叠前握把
## ④ 枪管下平行管状弹仓（6 发，管口帽环+双管夹座——面板弹量 6）
## ⑤ 宽幅多边形斜切棱面泵动护木（侧斜面×2+底斜面+前后端带——特征4）
## ⑥ 机匣左侧余弹托板+弹环×3 + 右侧 XG-55 刻字（mark_label）+
##    后端大拉机柄（特征3）
## ⑦ 可折叠 AR 骨架托：铰链座+铰链销+上梁+下斜撑（三角镂空）+托尾面+
##    腮部斜面+托底垫（特征2）
## 泵动护木/管仓裸枪态（mag_of 动画匣隐、无静置匣件——盒匣是改装形态
## 语义）；全枪哑光黑（features 特征9）。
static func _old5_fs12() -> Node3D:
	var root := Node3D.new()
	var mats := _old5_mats()
	var dark: StandardMaterial3D = mats["dark"]
	var steel: StandardMaterial3D = mats["steel"]
	# ② AR 化方形机匣（5 轮差距★3：缩短约 1/4（0.26→0.20）并加高
	# （0.045→0.060）恢复紧凑方匣比例——y 0.027..0.087）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.056, 0.060, 0.20),
			Vector3(0, 0.057, -0.03), Vector3.ZERO, 0.003, 12)
	# ② 顶部全长皮卡汀尼导轨（5 轮差距★3：从准星后方前延覆盖枪管上沿
	# 至近枪口——轨基骑机匣顶+枪管托架×2，z -0.62..0.07；楔齿×20）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.030, 0.010, 0.69),
			Vector3(0, 0.092, -0.275), Vector3.ZERO, 0.0015, 8)
	for i in 20:
		GUN_LIB.chamfer_box(root, steel, Vector3(0.032, 0.005, 0.012),
				Vector3(0, 0.0995, -0.605 + 0.033 * float(i)), Vector3.ZERO,
				0.001, 6)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.024, 0.015, 0.06),
			Vector3(0, 0.0795, -0.55), Vector3.ZERO, 0.001, 4)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.024, 0.015, 0.06),
			Vector3(0, 0.0795, -0.28), Vector3.ZERO, 0.001, 4)
	# 尾端照门护翼 + 觇孔片（导轨尾端 z 0.058——features 特征3/7）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.006, 0.026, 0.010),
			Vector3(-0.014, 0.108, 0.058), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.006, 0.026, 0.010),
			Vector3(0.014, 0.108, 0.058), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.010, 0.010, 0.006),
			Vector3(0, 0.104, 0.058), Vector3.ZERO, 0.0006, 2)
	# 进弹口盖（6 轮差距★3：前斜楔块删除、改小尺寸进弹口盖嵌机匣底——
	# img_03 机匣前下小盖板）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.032, 0.008, 0.05),
			Vector3(0, 0.0395, -0.105), Vector3.ZERO, 0.0008, 3)
	# 枪口小准星柱 + 绿色光纤片（2 轮差距枪口准星：移到枪口最前端短柱上
	# ——img_01/03 枪口直读；光纤片自发光绿）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.006, 0.018, 0.006),
			Vector3(0, 0.081, -0.635), Vector3.ZERO, 0.0006, 2)
	var fiber := StandardMaterial3D.new()
	fiber.albedo_color = Color(0.1, 0.9, 0.25)
	fiber.emission_enabled = true
	fiber.emission = Color(0.1, 0.9, 0.25)
	fiber.emission_energy_multiplier = 1.2
	fiber.no_depth_test = true
	fiber.render_priority = 10
	var fiber_mi := MeshInstance3D.new()
	var fiber_mesh := BoxMesh.new()
	fiber_mesh.size = Vector3(0.004, 0.005, 0.006)
	fiber_mesh.material = fiber
	fiber_mi.mesh = fiber_mesh
	fiber_mi.position = Vector3(0, 0.0915, -0.635)
	root.add_child(fiber_mi)
	# ③ 细长 12 号枪管 + 喉缩环/膛孔（5 轮一票否决修复：喉缩环从悬空
	# z -0.715 移回套住枪管口 -0.635..-0.655（枪管面 -0.64），座环贴
	# tube 基部——img_03 裸枪平口+喉缩）
	GUN_LIB.barrel(root, dark, 0.45, 0.034, Vector3(0, 0.055, -0.415),
			Vector3(90, 0, 0), 0, 36)
	GUN_LIB.tube(root, dark, 0.02, 0.026, Vector3(0, 0.055, -0.645),
			Vector3(90, 0, 0), 0.004, 0, steel, 3, 16)
	GUN_LIB.torus_ring(root, steel, 0.0135, 0.0175, Vector3(0, 0.055, -0.649),
			Vector3(90, 0, 0), 48, 24)
	# ④ 枪管下平行管状弹仓（6 发；3 轮差距机匣前管轴：管尾插入机匣
	# z -0.175、素方前帽替代圆环端帽——img_03 素净管轴；原菱形夹板删除）
	GUN_LIB.tube(root, dark, 0.37, 0.030, Vector3(0, 0.012, -0.36),
			Vector3(90, 0, 0), 0.003, 0, null, 3, 24)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.033, 0.012, 0.020),
			Vector3(0, 0.012, -0.553), Vector3.ZERO, 0.001, 4)
	# 供弹口（机匣底 dark 开口面板——5 轮差距供弹口/弹匣井特写核对位）
	# （原浮动供弹口面板已由上方进弹口盖取代——消悬浮）
	GUN_LIB.torus_ring(root, steel, 0.0165, 0.022, Vector3(0, 0.012, -0.40),
			Vector3(90, 0, 0), 48, 24)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.012, 0.016, 0.012),
			Vector3(0, 0.034, -0.40), Vector3.ZERO, 0.0008, 3)
	# ⑤ 宽幅多边形斜切棱面泵动护木（6 轮差距★1 位置/包覆返工：加长加宽
	# 移到枪管中段（z -0.385..-0.215）包住枪管+管状弹仓——泵体上沿
	# 0.059 吞枪管下缘半管、下沿 -0.019 包管仓；枪口前留 0.215 裸管；
	# 侧斜面×2 + 底斜面 + 前后端带 + 腰线钢棱×4/侧）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.066, 0.078, 0.17),
			Vector3(0, 0.020, -0.30), Vector3.ZERO, 0.0025, 10)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.010, 0.044, 0.15),
			Vector3(-0.029, 0.020, -0.30), Vector3(0, 0, 12), 0.001, 5)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.010, 0.044, 0.15),
			Vector3(0.029, 0.020, -0.30), Vector3(0, 0, -12), 0.001, 5)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.034, 0.006, 0.15),
			Vector3(0, -0.0165, -0.30), Vector3.ZERO, 0.001, 5)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.072, 0.066, 0.014),
			Vector3(0, 0.020, -0.377), Vector3.ZERO, 0.0012, 6)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.072, 0.066, 0.014),
			Vector3(0, 0.020, -0.223), Vector3.ZERO, 0.0012, 6)
	# 腰线斜切钢棱×4/侧（亮钢细棱防滑）
	GUN_LIB.chamfer_box(root, steel, Vector3(0.003, 0.028, 0.010),
			Vector3(-0.0335, 0.020, -0.355), Vector3(0, 0, 14), 0.0005, 2)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.003, 0.028, 0.010),
			Vector3(0.0335, 0.020, -0.355), Vector3(0, 0, -14), 0.0005, 2)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.003, 0.028, 0.010),
			Vector3(-0.0335, 0.020, -0.325), Vector3(0, 0, 14), 0.0005, 2)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.003, 0.028, 0.010),
			Vector3(0.0335, 0.020, -0.325), Vector3(0, 0, -14), 0.0005, 2)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.003, 0.028, 0.010),
			Vector3(-0.0335, 0.020, -0.295), Vector3(0, 0, 14), 0.0005, 2)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.003, 0.028, 0.010),
			Vector3(0.0335, 0.020, -0.295), Vector3(0, 0, -14), 0.0005, 2)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.003, 0.028, 0.010),
			Vector3(-0.0335, 0.020, -0.265), Vector3(0, 0, 14), 0.0005, 2)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.003, 0.028, 0.010),
			Vector3(0.0335, 0.020, -0.265), Vector3(0, 0, -14), 0.0005, 2)
	# ③ 枪口折叠前握把（2 轮差距枪口下板件：连接座竖桥同时抱枪管底与
	# 管仓底——y -0.006..0.046 双嵌，消除与管仓帽脱接观感；握把收拢态
	# 向前下——img_01 枪口握把）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.030, 0.052, 0.04),
			Vector3(0, 0.020, -0.585), Vector3.ZERO, 0.001, 4)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.024, 0.030, 0.095),
			Vector3(0, -0.014, -0.615), Vector3(18, 0, 0), 0.002, 6)
	# ① 下机匣一体座 + 宽扳机护圈（前缘斜切——features 特征8；2 轮差距
	# 扳机护圈/握把：护圈桥并握把前壁一体同哑光黑）+ 竞赛扳机
	GUN_LIB.chamfer_box(root, dark, Vector3(0.052, 0.044, 0.12),
			Vector3(0, 0.0205, 0.045), Vector3.ZERO, 0.002, 6)
	# ⑥ 宽板护圈（5 轮差距扳机护圈返工：底板+斜切前壁+后壁与握把前壁
	# 连成一体，中段留扳机窗；前缘斜切 32°）+ 竞赛扳机（亮钢）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.014, 0.008, 0.09),
			Vector3(0, -0.027, 0.080), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.014, 0.062, 0.010),
			Vector3(0, 0.001, 0.1215), Vector3(0, 0, 32), 0.0008, 3)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.014, 0.058, 0.010),
			Vector3(0, 0.002, 0.0385), Vector3(0, 0, -10), 0.0008, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.008, 0.026, 0.007),
			Vector3(0, 0.004, 0.082), Vector3.ZERO, 0.0008, 3)
	# ① 一体手枪握把（grip_hold 命名锚 (0,0.0305,0.088) -20° 倾角——
	# HOLD_DELTA 表同步精算 Δ = MK4 基准 − 本锚 = (0, -0.0525, -0.0898)）
	var grip := Node3D.new()
	grip.name = "grip_hold"
	grip.position = Vector3(0, 0.0305, 0.088)
	grip.rotation_degrees = Vector3(-20, 0, 0)
	root.add_child(grip)
	GUN_LIB.chamfer_box(grip, dark, Vector3(0.042, 0.070, 0.058),
			Vector3(0, -0.035, 0), Vector3.ZERO, 0.002, 8)
	GUN_LIB.chamfer_box(grip, dark, Vector3(0.044, 0.018, 0.062),
			Vector3(0, -0.0795, 0.014), Vector3(55, 0, 0), 0.002, 8)
	# ⑥ 机匣左侧余弹托板（3 轮差距★3：竖槽外扩为带弹壳凸台的托板——
	# 板厚 0.008 外扩 7mm + 弹壳凸台×4 立体突出）+ 右侧 XG-55 刻字
	GUN_LIB.chamfer_box(root, dark, Vector3(0.008, 0.044, 0.17),
			Vector3(-0.031, 0.052, -0.0525), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.010, 0.020, 0.014),
			Vector3(-0.038, 0.052, -0.105), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.010, 0.020, 0.014),
			Vector3(-0.038, 0.052, -0.070), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.010, 0.020, 0.014),
			Vector3(-0.038, 0.052, -0.035), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.010, 0.020, 0.014),
			Vector3(-0.038, 0.052, 0.000), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.mark_label(root, "XG-55", Vector3(0.0295, 0.052, -0.17),
			Vector3(0, 90, 0), 0.00028, Color(0.85, 0.86, 0.88))
	# 大拉机柄（6 轮差距★3：加大直径拉机柄头突出机匣轮廓——柄杆+球头）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.012, 0.012, 0.030),
			Vector3(0.032, 0.060, 0.040), Vector3.ZERO, 0.0008, 3)
	var charge_head := SphereMesh.new()
	charge_head.radius = 0.011
	charge_head.height = 0.022
	charge_head.radial_segments = 12
	charge_head.rings = 6
	charge_head.material = steel
	var charge_mi := MeshInstance3D.new()
	charge_mi.mesh = charge_head
	charge_mi.position = Vector3(0.046, 0.060, 0.028)
	root.add_child(charge_mi)
	# ⑦ 可折叠 AR 骨架托（6 轮差距★2：托尾面拆上下两片——中段留穿三角
	# 镂空窗（上梁-下斜撑之间透空）；托-机匣接缝外露铰链支耳×2 + 铰链
	# 轴销（img_03 折叠 pivot 语）；腮部斜面楔块保留）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.036, 0.040, 0.024),
			Vector3(0, 0.050, 0.083), Vector3.ZERO, 0.002, 6)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.008, 0.034, 0.014),
			Vector3(-0.030, 0.058, 0.075), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.008, 0.034, 0.014),
			Vector3(0.030, 0.058, 0.075), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.barrel(root, steel, 0.055, 0.010, Vector3(0, 0.058, 0.075),
			Vector3(90, 0, 0), 0, 12)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.034, 0.030, 0.20),
			Vector3(0, 0.0585, 0.185), Vector3.ZERO, 0.002, 6)
	# 上梁下斜 comb 楔块（5 轮差距★2：铰链块向梁前缘下斜——腮线签名）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.030, 0.014, 0.10),
			Vector3(0, 0.0775, 0.150), Vector3(-16, 0, 0), 0.002, 6)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.026, 0.016, 0.18),
			Vector3(0, 0.008, 0.225), Vector3(-14, 0, 0), 0.002, 6)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.034, 0.034, 0.016),
			Vector3(0, 0.0585, 0.288), Vector3.ZERO, 0.002, 6)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.034, 0.022, 0.016),
			Vector3(0, -0.002, 0.280), Vector3.ZERO, 0.002, 6)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.030, 0.014, 0.09),
			Vector3(0, 0.075, 0.245), Vector3(-12, 0, 0), 0.002, 6)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.038, 0.082, 0.012),
			Vector3(0, 0.028, 0.299), Vector3.ZERO, 0.0012, 6)
	return root


## AWM 狙击步枪（三角洲在册 Accuracy International AWM 系，.338 Lapua
## Magnum——2026-12-06 全新并册·狙击类第二把与 M700 并列；img_01 主参考）：
## ① AI 式超长栓狙两段体量：粗重长枪管（Ø0.038×0.63 占全长近半，带纵向
##    减重刻线 fluting）+ 短柱状枪口（原厂无制退器）
## ② AI 底盘枪托两段式（fde 沙色）：上段底盘+贴腮面+下段托底（前后两段
##    间为大圆孔镂空——拇指孔 thumbhole 一体握把连中空骨架下托）+ 黑橡胶
##    托底垫（纵向棱纹）+ 细长后脚撑
## ③ 圆形钢机匣（Ø0.048）+ 右侧大球头拉机柄向后下弯折 + 机匣右侧
##    「SDYOGMII 20330」激光刻字（mark_label）
## ④ 机匣顶全长皮卡汀尼短导轨装镜（轨基+楔齿×12，覆机匣并前延上枪管尾）
## ⑤ 自带 8× 大倍率密位镜（镜体=枪身件，scope kind=sniper 语义）：双镜环
##    骑轨 + 主镜筒 + 大物镜 + 太阳遮光筒 + 目镜杯 + 双调钮（顶/侧）+
##    大滚花镜环锁紧螺×2（img_01/02 官方标注）
## ⑥ 穹顶套件护木：黑色聚合物长条镂空槽×3/侧 + 圆孔散热×2/侧（img_01）
## ⑦ 5 发盒式弹匣（mag_awm 命名节点：匣体+微前倾底板——img_03/05 弹匣
##    清晰，外露可见形态）
## ⑧ AWM 两脚架收拢贴护木侧（脚架横杆+双支腿向后收拢+支脚——img_02
##    折叠形态直读）
static func _old5_awm() -> Node3D:
	var root := Node3D.new()
	var mats := _old5_mats()
	var dark: StandardMaterial3D = mats["dark"]
	var khaki: StandardMaterial3D = mats["khaki"]
	var steel: StandardMaterial3D = mats["steel"]
	# ③ 圆形钢机匣（开筒，尾盖封、前口由枪管尾填充）
	GUN_LIB.tube(root, dark, 0.22, 0.048, Vector3(0, 0.055, -0.020),
			Vector3(90, 0, 0), 0.005, 0, null, 3, 24)
	# ④ 机匣顶皮卡汀尼短导轨（7 轮差距一票否决修复：轨基 y 0.094→0.082
	# 底面 0.077 嵌机匣筒顶 0.079——消 10mm 悬浮气隙；楔齿随动 0.089）+
	# 前延段桥接垫块（轨前段底下是枪管顶 0.074——垫块嵌枪管 5.5mm 上托
	# 轨底 2.5mm 双嵌，z 后端伸入机匣区，消前段气隙）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.030, 0.010, 0.34),
			Vector3(0, 0.082, -0.10), Vector3.ZERO, 0.0015, 8)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.026, 0.014, 0.16),
			Vector3(0, 0.077, -0.20), Vector3.ZERO, 0.001, 4)
	for i in 12:
		GUN_LIB.chamfer_box(root, steel, Vector3(0.032, 0.005, 0.012),
				Vector3(0, 0.089, -0.253 + 0.0325 * float(i)), Vector3.ZERO,
				0.001, 6)
	# ① 粗重长枪管（9 轮差距：管径 0.038→0.048 加粗至护木高 0.075 的
	# ~40%Ø，img_03 重管体量；Ø0.048×0.63 z -0.10..-0.73）+ 纵向减重
	# 刻线 fluting×5 随管面重排（两侧各 2 y ±0.0169 + 顶 1，x ±0.017
	# 贴新管面半嵌，0.005×0.006×0.18）
	GUN_LIB.barrel(root, dark, 0.63, 0.048, Vector3(0, 0.055, -0.415),
			Vector3(90, 0, 0), 0, 36)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.005, 0.006, 0.18),
			Vector3(-0.017, 0.0719, -0.625), Vector3.ZERO, 0.0005, 2)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.005, 0.006, 0.18),
			Vector3(-0.017, 0.0381, -0.625), Vector3.ZERO, 0.0005, 2)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.005, 0.006, 0.18),
			Vector3(0.017, 0.0719, -0.625), Vector3.ZERO, 0.0005, 2)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.005, 0.006, 0.18),
			Vector3(0.017, 0.0381, -0.625), Vector3.ZERO, 0.0005, 2)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.006, 0.005, 0.18),
			Vector3(0, 0.0795, -0.625), Vector3.ZERO, 0.0005, 2)
	# ⑦ 泰坦消音器（9 轮差距：筒 0.34→0.24 精确 6 倍管径且托段占比回抬；
	# 筒 Ø0.056→0.064 套加粗管 0.048；平端面圆片闭口（差距 5「端面削
	# 平」）、前盖阶梯环保留、泄气孔排×3 随筒径外移）
	GUN_LIB.tube(root, dark, 0.24, 0.064, Vector3(0, 0.055, -0.845),
			Vector3(90, 0, 0), 0.006, 0, null, 3, 28)
	GUN_LIB.barrel(root, dark, 0.008, 0.064, Vector3(0, 0.055, -0.957),
			Vector3(90, 0, 0), 0, 28)
	GUN_LIB.tube(root, dark, 0.012, 0.066, Vector3(0, 0.055, -0.955),
			Vector3(90, 0, 0), 0.004, 0, null, 3, 16)
	GUN_LIB.barrel(root, steel, 0.010, 0.006, Vector3(-0.0325, 0.055, -0.80),
			Vector3(0, 0, 90), 0, 10)
	GUN_LIB.barrel(root, steel, 0.010, 0.006, Vector3(-0.0325, 0.055, -0.86),
			Vector3(0, 0, 90), 0, 10)
	GUN_LIB.barrel(root, steel, 0.010, 0.006, Vector3(0.0325, 0.055, -0.83),
			Vector3(0, 0, 90), 0, 10)
	# ② AI 底盘枪托两段式（9 轮差距★1 托段加长：前托 0.27→0.32 后包
	# 一段机匣（z -0.135..0.185）+ 拇指孔带/后段骨架整体后移——托段
	# 占比向 45% 回抬；前宽后窄收分、后段窄体 0.044 骨架下托；全段
	# khaki 淡卡其）
	GUN_LIB.chamfer_box(root, khaki, Vector3(0.054, 0.072, 0.32),
			Vector3(0, 0.006, 0.025), Vector3(-1, 0, 0), 0.0025, 14)
	# 拇指孔带上下板前后段（9 轮随带后移 +0.047：缺口区 z 0.214..0.262
	# 环整圆全露）
	GUN_LIB.chamfer_box(root, khaki, Vector3(0.054, 0.020, 0.034),
			Vector3(0, 0.030, 0.197), Vector3(-1, 0, 0), 0.002, 10)
	GUN_LIB.chamfer_box(root, khaki, Vector3(0.054, 0.020, 0.034),
			Vector3(0, 0.030, 0.279), Vector3(-1, 0, 0), 0.002, 10)
	GUN_LIB.chamfer_box(root, khaki, Vector3(0.054, 0.022, 0.034),
			Vector3(0, -0.019, 0.197), Vector3(-1, 0, 0), 0.002, 10)
	GUN_LIB.chamfer_box(root, khaki, Vector3(0.054, 0.022, 0.034),
			Vector3(0, -0.019, 0.279), Vector3(-1, 0, 0), 0.002, 10)
	# 大圆拇指孔包边环（9 轮差距★2：孔径 0.056→0.063=握把宽 0.042×1.5
	# 倍达标；环心 y 0.002、随带移 z 0.238；上下板缺口区整圆净空）
	GUN_LIB.torus_ring(root, khaki, 0.0315, 0.0375, Vector3(0, 0.002, 0.238),
			Vector3(0, 0, 90), 48, 24)
	# 握把颈块（9 轮随带移+下让位 y -0.034：嵌环下弧丝带+嵌握把顶段，
	# 孔内全圆净空不遮挡）
	GUN_LIB.chamfer_box(root, khaki, Vector3(0.046, 0.012, 0.048),
			Vector3(0, -0.034, 0.237), Vector3.ZERO, 0.002, 8)
	# 后段窄体骨架下托（9 轮随带后移 +0.073；透空窗 20mm 收敛保持）
	GUN_LIB.chamfer_box(root, khaki, Vector3(0.044, 0.028, 0.17),
			Vector3(0, 0.042, 0.375), Vector3(-2, 0, 0), 0.002, 10)
	GUN_LIB.chamfer_box(root, khaki, Vector3(0.044, 0.024, 0.16),
			Vector3(0, -0.008, 0.371), Vector3(14, 0, 0), 0.002, 10)
	GUN_LIB.chamfer_box(root, khaki, Vector3(0.044, 0.060, 0.014),
			Vector3(0, 0.020, 0.455), Vector3.ZERO, 0.002, 10)
	# 托体底缘收窄条（嵌下斜撑底、宽 0.036<撑 0.044 收分）
	GUN_LIB.chamfer_box(root, khaki, Vector3(0.036, 0.012, 0.17),
			Vector3(0, -0.028, 0.371), Vector3(14, 0, 0), 0.002, 8)
	# 前段托底缘收窄条（嵌前托底 2mm 外露 10mm、宽 0.044<板 0.054）
	GUN_LIB.chamfer_box(root, khaki, Vector3(0.044, 0.012, 0.32),
			Vector3(0, -0.034, 0.025), Vector3(-1, 0, 0), 0.002, 8)
	# 贴腮面（上梁顶上的高位贴腮——img_01/02 Monte Carlo 贴腮）
	GUN_LIB.chamfer_box(root, khaki, Vector3(0.040, 0.014, 0.10),
			Vector3(0, 0.058, 0.343), Vector3(-2, 0, 0), 0.002, 6)
	# 托底黑橡胶缓冲垫（纵向棱纹×3，嵌尾立板 7mm）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.050, 0.092, 0.016),
			Vector3(0, 0.018, 0.463), Vector3(-2, 0, 0), 0.0012, 10)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.004, 0.078, 0.003),
			Vector3(-0.009, 0.018, 0.4735), Vector3.ZERO, 0.0005, 2)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.004, 0.078, 0.003),
			Vector3(0, 0.018, 0.4735), Vector3.ZERO, 0.0005, 2)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.004, 0.078, 0.003),
			Vector3(0.009, 0.018, 0.4735), Vector3.ZERO, 0.0005, 2)
	# 短粗钩形后脚撑（Ø10 短杆上端嵌托底垫底区、下端亮钢球头座）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.010, 0.055, 0.010),
			Vector3(0, -0.050, 0.463), Vector3(-14, 0, 0), 0.0008, 3)
	var prop_ball := SphereMesh.new()
	prop_ball.radius = 0.008
	prop_ball.height = 0.016
	prop_ball.radial_segments = 10
	prop_ball.rings = 5
	prop_ball.material = steel
	var prop_mi := MeshInstance3D.new()
	prop_mi.mesh = prop_ball
	prop_mi.position = Vector3(0, -0.080, 0.473)
	root.add_child(prop_mi)
	# ⑤ 5 发盒式弹匣（mag_awm 命名节点：匣体+微前倾底板——外露可见）
	var mag := Node3D.new()
	mag.name = "mag_awm"
	root.add_child(mag)
	# 9 轮差距：匣体加高 0.055→0.072（+30% 外露醒目，顶仍嵌前托底
	# 22mm）+ 前缘双 steel 亮边（免融进托体阴影）
	GUN_LIB.chamfer_box(mag, dark, Vector3(0.036, 0.072, 0.066),
			Vector3(0, -0.044, 0.030), Vector3(-7, 0, 0), 0.002, 6)
	GUN_LIB.chamfer_box(mag, dark, Vector3(0.040, 0.010, 0.070),
			Vector3(0, -0.0825, 0.028), Vector3(-7, 0, 0), 0.001, 4)
	GUN_LIB.chamfer_box(mag, steel, Vector3(0.002, 0.072, 0.003),
			Vector3(-0.017, -0.044, -0.002), Vector3(-7, 0, 0), 0.0004, 2)
	GUN_LIB.chamfer_box(mag, steel, Vector3(0.002, 0.072, 0.003),
			Vector3(0.017, -0.044, -0.002), Vector3(-7, 0, 0), 0.0004, 2)
	# ⑥ 穹顶套件护木（黑色聚合物；7 轮差距散热孔重做：上排跑道长孔
	# ×3/侧（0.11×0.026 圆角长孔嵌侧壁）+ 下排大圆孔阵列×3/侧
	# Ø22——开孔密度/孔径对齐 img_01/02 穹顶护木）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.058, 0.075, 0.38),
			Vector3(0, 0.031, -0.35), Vector3.ZERO, 0.0025, 12)
	for zi in [0.0, -0.1, -0.2]:
		var zz: float = -0.35 + float(zi)
		GUN_LIB.chamfer_box(root, dark, Vector3(0.007, 0.026, 0.11),
				Vector3(-0.0295, 0.042, zz), Vector3.ZERO, 0.002, 4)
		GUN_LIB.chamfer_box(root, dark, Vector3(0.007, 0.026, 0.11),
				Vector3(0.0295, 0.042, zz), Vector3.ZERO, 0.002, 4)
		# 9 轮差距★3：黑护木上 dark 孔黑上黑不可辨→槽中央 steel 竖高光
		# 缝（读通槽反光）+ 下排圆孔换 steel 亮孔
		GUN_LIB.chamfer_box(root, steel, Vector3(0.0065, 0.006, 0.09),
				Vector3(-0.0295, 0.042, zz), Vector3.ZERO, 0.0006, 2)
		GUN_LIB.chamfer_box(root, steel, Vector3(0.0065, 0.006, 0.09),
				Vector3(0.0295, 0.042, zz), Vector3.ZERO, 0.0006, 2)
		GUN_LIB.barrel(root, steel, 0.008, 0.022, Vector3(-0.0295, 0.012, zz),
				Vector3(0, 0, 90), 0, 12)
		GUN_LIB.barrel(root, steel, 0.008, 0.022, Vector3(0.0295, 0.012, zz),
				Vector3(0, 0, 90), 0, 12)
	# 护木顶缘收分条（8 轮差距★3 两段体量差强化：嵌护木顶 4mm 外露
	# 8mm、宽 0.046<护木 0.058——前段顶线收分）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.046, 0.012, 0.38),
			Vector3(0, 0.0705, -0.35), Vector3.ZERO, 0.002, 8)
	# ⑧ AWM 两脚架收拢（8 轮差距：7 轮双臂 rot -10 前端垂过枪管下缘→
	# 向前折叠水平贴护木下沿——双臂 y -0.016 外露 4.5~14.5mm 不垂出、
	# 前向圆脚贴底不越轮廓、臂间横撑，img_01 收拢形态）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.062, 0.012, 0.05),
			Vector3(0, -0.007, -0.24), Vector3.ZERO, 0.001, 4)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.010, 0.010, 0.28),
			Vector3(-0.011, -0.016, -0.28), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.010, 0.010, 0.28),
			Vector3(0.011, -0.016, -0.28), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.022, 0.008, 0.008),
			Vector3(0, -0.016, -0.34), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.barrel(root, dark, 0.010, 0.009, Vector3(-0.011, -0.016, -0.425),
			Vector3(0, 0, 90), 0, 10)
	GUN_LIB.barrel(root, dark, 0.010, 0.009, Vector3(0.011, -0.016, -0.425),
			Vector3(0, 0, 90), 0, 10)
	# ③ 大球头拉机柄（右侧向后下弯折——img_02 枪机特写；球头亮钢）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.018, 0.016, 0.022),
			Vector3(0.028, 0.046, 0.048), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.012, 0.012, 0.038),
			Vector3(0.034, 0.042, 0.058), Vector3(28, 0, 0), 0.0008, 3)
	var bolt_ball := SphereMesh.new()
	bolt_ball.radius = 0.011
	bolt_ball.height = 0.022
	bolt_ball.radial_segments = 12
	bolt_ball.rings = 6
	bolt_ball.material = steel
	var bolt_mi := MeshInstance3D.new()
	bolt_mi.mesh = bolt_ball
	bolt_mi.position = Vector3(0.040, 0.026, 0.082)
	root.add_child(bolt_mi)
	# 机匣右侧激光刻字（img_02「SDYOGMII 20330」可读）
	GUN_LIB.mark_label(root, "SDYOGMII 20330", Vector3(0.0295, 0.055, -0.05),
			Vector3(0, 90, 0), 0.00022, Color(0.85, 0.86, 0.88))
	# 抛壳口（8 轮差距：dark 口块贴 dark 机匣侧视全黑不可辨→四缘亮钢
	# 框读出开槽——左右竖条×2 + 上下横条×2 半嵌口块面 x 0.0305）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.008, 0.030, 0.070),
			Vector3(0.0265, 0.055, 0.005), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.002, 0.038, 0.005),
			Vector3(0.0305, 0.055, -0.0275), Vector3.ZERO, 0.0004, 2)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.002, 0.038, 0.005),
			Vector3(0.0305, 0.055, 0.0375), Vector3.ZERO, 0.0004, 2)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.002, 0.005, 0.074),
			Vector3(0.0305, 0.0375, 0.005), Vector3.ZERO, 0.0004, 2)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.002, 0.005, 0.074),
			Vector3(0.0305, 0.0725, 0.005), Vector3.ZERO, 0.0004, 2)
	# ① thumbhole 一体握把（9 轮随带移：grip_hold 命名锚 (0,-0.006,0.197)
	# -20° 倾角——HOLD_DELTA 表同步精算 Δ = MK4 基准 − 本锚 =
	# (0, -0.016, -0.1988)；全段 khaki）
	var grip := Node3D.new()
	grip.name = "grip_hold"
	grip.position = Vector3(0, -0.006, 0.197)
	grip.rotation_degrees = Vector3(-20, 0, 0)
	root.add_child(grip)
	GUN_LIB.chamfer_box(grip, khaki, Vector3(0.042, 0.055, 0.056),
			Vector3(0, -0.0275, 0), Vector3.ZERO, 0.002, 8)
	GUN_LIB.chamfer_box(grip, khaki, Vector3(0.044, 0.016, 0.060),
			Vector3(0, -0.062, 0.016), Vector3(55, 0, 0), 0.002, 8)
	# ⑤ 自带 8× 大倍率密位镜（镜体=枪身件，_finish_gun 的 sniper 分支不
	# 重复装镜，scope kind=sniper 语义；img_01/02 官方 8 倍镜）。7 轮差距
	# 一票否决随动：镜心 y 0.124→0.109——镜环底 0.085 嵌新轨顶 0.087，
	# 消镜体悬浮气隙。细节（7 轮差距6）：太阳遮光筒 0.045×Ø0.052 前伸、
	# 顶/侧双大调钮、双镜环侧向大滚花锁紧螺×2
	GUN_LIB.torus_ring(root, dark, 0.016, 0.024, Vector3(0, 0.109, -0.215),
			Vector3(90, 0, 0), 60, 30)
	GUN_LIB.torus_ring(root, dark, 0.016, 0.024, Vector3(0, 0.109, -0.115),
			Vector3(90, 0, 0), 60, 30)
	GUN_LIB.tube(root, dark, 0.17, 0.032, Vector3(0, 0.109, -0.155),
			Vector3(90, 0, 0), 0.003, 0, null, 3, 24)
	GUN_LIB.tube(root, dark, 0.05, 0.046, Vector3(0, 0.109, -0.2875),
			Vector3(90, 0, 0), 0.004, 0, null, 3, 24)
	GUN_LIB.tube(root, dark, 0.055, 0.054, Vector3(0, 0.109, -0.335),
			Vector3(90, 0, 0), 0.004, 0, dark, 3, 24)
	GUN_LIB.tube(root, dark, 0.06, 0.038, Vector3(0, 0.109, -0.030),
			Vector3(90, 0, 0), 0.003, 0, null, 3, 24)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.020, 0.018, 0.030),
			Vector3(0, 0.133, -0.155), Vector3.ZERO, 0.001, 6)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.030, 0.018, 0.020),
			Vector3(0.028, 0.109, -0.155), Vector3.ZERO, 0.001, 6)
	GUN_LIB.torus_ring(root, steel, 0.017, 0.023, Vector3(0, 0.109, -0.2425),
			Vector3(90, 0, 0), 60, 30)
	GUN_LIB.torus_ring(root, steel, 0.017, 0.023, Vector3(0, 0.109, -0.0675),
			Vector3(90, 0, 0), 60, 30)
	# 大滚花镜环锁紧螺×2（9 轮差距：Ø8 光柱无滚花感→方块螺块 0.016×
	# 0.012×0.012 亮钢嵌环带外缘 1mm 外露 11mm——img_02 滚花螺块可读）
	GUN_LIB.chamfer_box(root, steel, Vector3(0.016, 0.012, 0.012),
			Vector3(-0.028, 0.109, -0.2425), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.chamfer_box(root, steel, Vector3(0.016, 0.012, 0.012),
			Vector3(-0.028, 0.109, -0.0675), Vector3.ZERO, 0.0006, 3)
	return root


## 栓动狙击（三角洲 M700，雷明顿 700 系——2026-12-06 bolt_action PH 扫描
## 件摘除、程序化路径接管；img_01 原厂木托版主参考）：
## ① 圆柱钢机匣（开筒 0.048，尾盖封）+ 圆柱枪机（右拉机柄下折+球头 knob）
## ② 短 Picatinny 镜桥（轨基+楔齿×5，止于机匣段——img_01 短轨桥）
## ③ 细长浮置枪管（Ø0.030×0.60 约占全枪 2/3，蓝黑钢）+ 裸冠口环 +
##    枪口小准星（护耳底座+细柱——img_01 枪口小准星）
## ④ 木前托包枪管下缘（浮置间隙 7.5mm）+ 前托端帽
## ⑤ 铰式地板弹仓（mag_internal 命名节点：前/后地板板+中缝凹槽读铰式
##    分缝+铰链凸+尾卡笋——img_01 地板分缝；无外露弹匣）
## ⑥ 弯钩扳机护圈（底梁+下弓+前后全高腹板，双端嵌机匣底零悬空）+
##    竞赛扳机（亮钢）+ 托颈过渡桥（木托-机匣刚接消背景空隙）
## ⑦ 后托腕木握把（grip 锚原位——HOLD_DELTA 零漂移）+ Monte Carlo 木托
##    （下段托体+高位直线贴腮+贴腮-托底过渡斜面+黑橡胶托底垫，全段棕红
##    cherry 木纹）
## ⑧ 自带 6× 密位镜（镜体=枪身件，_finish_gun 的 sniper 分支不重复装镜，
##    scope kind=sniper 语义与镜座锚保留；5 轮缩比：主筒 Ø0.030≈机匣高
##    0.6×、镜身 0.16≈机匣长 0.8×、双镜环贴机匣顶楔齿——细长上缘线）
## 骨架狙击枪托（专属配件 HD_M14_MODS 含 skel_stock 时）原托替换分支保留：
## 木托四件不建、skel_stock 框体原位落成（独立命名节点供审计）。
static func _old5_sniper() -> Node3D:
	var root := Node3D.new()
	var mats := _old5_mats()
	var dark: StandardMaterial3D = mats["dark"]
	var steel: StandardMaterial3D = mats["steel"]
	var cherry: StandardMaterial3D = mats["cherry"]
	# ① 圆柱钢机匣（开筒，尾盖封、前口由枪管尾填充；轴心 y 0.055 与枪管
	# 同线——img_01 机匣枪管等径过渡）
	GUN_LIB.tube(root, dark, 0.20, 0.048, Vector3(0, 0.055, -0.16),
			Vector3(90, 0, 0), 0.005, 0, null, 3, 24)
	# 枪机拉机柄（5 轮差距拉机柄返工：机匣后段右侧下折——根座嵌机匣右壁
	# + 柄杆 30° 下斜向 后 + 球头 knob（img_05/07 闭锁态柄贴托侧向后）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.014, 0.014, 0.018),
			Vector3(0.026, 0.048, -0.070), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.009, 0.009, 0.06),
			Vector3(0.030, 0.038, -0.098), Vector3(30, 0, 0), 0.0008, 3)
	var knob := SphereMesh.new()
	knob.radius = 0.0085
	knob.height = 0.017
	knob.radial_segments = 12
	knob.rings = 6
	knob.material = steel
	var knob_mi := MeshInstance3D.new()
	knob_mi.mesh = knob
	knob_mi.position = Vector3(0.030, 0.026, -0.131)
	root.add_child(knob_mi)
	# ② 短 Picatinny 镜桥（轨基骑机匣顶 0.079 + 楔齿×5，止于机匣段）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.026, 0.008, 0.15),
			Vector3(0, 0.0835, -0.155), Vector3.ZERO, 0.0015, 6)
	for i in 5:
		GUN_LIB.chamfer_box(root, steel, Vector3(0.028, 0.005, 0.012),
				Vector3(0, 0.090, -0.215 + 0.030 * float(i)), Vector3.ZERO,
				0.001, 5)
	# ③ 细长浮置枪管（Ø0.030×0.66，z -0.06..-0.72——5 轮差距★1：加长
	# 至 0.66+，蓝黑钢；尾段藏机匣）+ 裸冠口环
	GUN_LIB.barrel(root, dark, 0.66, 0.030, Vector3(0, 0.055, -0.39),
			Vector3(90, 0, 0), 0, 36)
	GUN_LIB.torus_ring(root, steel, 0.0135, 0.0165, Vector3(0, 0.055, -0.713),
			Vector3(90, 0, 0))
	# 枪口小准星（护耳底座 + 细柱——img_01 枪口小准星）
	GUN_LIB.chamfer_box(root, dark, Vector3(0.014, 0.005, 0.024),
			Vector3(0, 0.0725, -0.705), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.004, 0.016, 0.004),
			Vector3(0, 0.081, -0.705), Vector3.ZERO, 0.0006, 2)
	# ④ 木前托包枪管下缘（浮置间隙 8mm——img_01 浮置枪管；4 轮差距★1：
	# 压薄深度 0.050→0.044）+ 前托端帽（全段棕红 cherry，光面无自造槽）
	GUN_LIB.chamfer_box(root, cherry, Vector3(0.044, 0.046, 0.34),
			Vector3(0, 0.009, -0.30), Vector3.ZERO, 0.0028, 8)
	GUN_LIB.chamfer_box(root, cherry, Vector3(0.040, 0.042, 0.026),
			Vector3(0, 0.007, -0.457), Vector3.ZERO, 0.002, 6)
	# ⑤ 托底木料（6 轮差距★3：机匣-护圈间空洞补齐——木段 z -0.14..0.14
	# 上嵌机匣底 1.5mm、前接前托尾 10mm、后接托颈桥/握把钩）+ 铰式地板
	# 弹仓（独立命名节点 mag_internal：前/后地板板贴木底、中缝凹槽内凹
	# 4mm 读「铰式分缝细槽」+ 亮钢铰块/尾卡笋——img_01 地板分缝）
	GUN_LIB.chamfer_box(root, cherry, Vector3(0.044, 0.030, 0.28),
			Vector3(0, 0.0165, 0.0), Vector3.ZERO, 0.0025, 8)
	var mag := Node3D.new()
	mag.name = "mag_internal"
	root.add_child(mag)
	GUN_LIB.chamfer_box(mag, dark, Vector3(0.044, 0.010, 0.034),
			Vector3(0, 0.004, -0.075), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(mag, dark, Vector3(0.042, 0.006, 0.058),
			Vector3(0, 0.0035, -0.0935), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.chamfer_box(mag, dark, Vector3(0.044, 0.010, 0.030),
			Vector3(0, 0.004, -0.14), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(mag, steel, Vector3(0.024, 0.010, 0.014),
			Vector3(0, 0.006, -0.054), Vector3.ZERO, 0.0006, 2)
	GUN_LIB.chamfer_box(mag, steel, Vector3(0.016, 0.008, 0.013),
			Vector3(0, 0.005, -0.150), Vector3.ZERO, 0.0006, 2)
	# ⑥ 经典弯钩椭圆扳机护圈（6 轮差距特征11 + 5 轮差距「压扁 3:1 嵌木」：
	# 椭圆环 rot(0,0,90) 环面立 YZ、local Z ×2.8 沿枪轴拉长（环 z
	# -0.081..0.065 全段嵌进托底木料/托颈木段内）；两连接块上嵌机匣底
	# 0.5mm、下接环弧——双端零悬空）+ 竞赛扳机（亮钢）
	GUN_LIB.chamfer_box(root, steel, Vector3(0.008, 0.030, 0.007),
			Vector3(0, 0.010, -0.002), Vector3.ZERO, 0.0008, 3)
	var guard := GUN_LIB.torus_ring(root, dark, 0.023, 0.029,
			Vector3(0, 0.001, -0.008), Vector3(0, 0, 90))
	guard.scale = Vector3(1.0, 1.0, 2.8)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.012, 0.018, 0.012),
			Vector3(0, 0.0225, -0.037), Vector3.ZERO, 0.0008, 3)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.012, 0.018, 0.012),
			Vector3(0, 0.0225, 0.021), Vector3.ZERO, 0.0008, 3)
	# 托颈过渡桥（木托-机匣刚接：上嵌机匣底、下插握把钩顶）
	GUN_LIB.chamfer_box(root, cherry, Vector3(0.040, 0.030, 0.10),
			Vector3(0, 0.0185, 0.082), Vector3(-10, 0, 0), 0.002, 6)
	# ⑦ 后托腕弯钩握把（6 轮差距★2：直角方块→三段弯钩曲线——grip_hold
	# 命名锚原位 (0,0.0126,0.0819) 带 -18° 倾角，HOLD_DELTA 零漂移；
	# 上段直立+中段 40° 回勾+底帽 55°，尾钩向托体前壁收）
	var wrist := Node3D.new()
	wrist.name = "grip_hold"
	wrist.position = Vector3(0, 0.0126, 0.0819)
	wrist.rotation_degrees = Vector3(-18, 0, 0)
	root.add_child(wrist)
	GUN_LIB.chamfer_box(wrist, cherry, Vector3(0.036, 0.055, 0.052),
			Vector3(0, -0.0275, 0), Vector3.ZERO, 0.002, 6)
	GUN_LIB.chamfer_box(wrist, cherry, Vector3(0.036, 0.050, 0.050),
			Vector3(0, -0.072, 0.012), Vector3(40, 0, 0), 0.002, 6)
	GUN_LIB.chamfer_box(wrist, cherry, Vector3(0.038, 0.020, 0.056),
			Vector3(0, -0.104, 0.024), Vector3(55, 0, 0), 0.002, 6)
	# Monte Carlo 木托（6 轮差距★1/★2「连续放样重建」：全高核心板 0.040×
	# 0.085×0.26 竖贯托体（y -0.068..0.017）——任何段间不再可能透出背景；
	# MC 贴腮隆起与托底垫深嵌核心板 7/15mm，握把钩尾插核心板前区 46mm；
	# 下缘近直线缓落（前托底 -0.014 → 托底 -0.062）；全段 cherry 光面）
	# ——骨架狙击枪托（专属配件，HD_M14_MODS 含 skel_stock 时）原托替换：
	# 木托三件不建，骨架托框体原位落成（独立命名节点 skel_stock 供审计；
	# z 0.135..0.365）
	if OS.get_environment("HD_M14_MODS").contains("skel_stock"):
		root.add_child(_skel_stock_node(0.135, 0.365, 0.030, -0.058))
	else:
		GUN_LIB.chamfer_box(root, cherry, Vector3(0.040, 0.085, 0.26),
				Vector3(0, -0.0255, 0.248), Vector3(-2, 0, 0), 0.003, 10)
		GUN_LIB.chamfer_box(root, cherry, Vector3(0.040, 0.032, 0.12),
				Vector3(0, 0.0295, 0.262), Vector3(-4, 0, 0), 0.002, 6)
		GUN_LIB.chamfer_box(root, dark, Vector3(0.048, 0.085, 0.016),
				Vector3(0, -0.0315, 0.370), Vector3(-3, 0, 0), 0.0012, 6)
	# 托颈-贴腮腕楔（上缘线连续段：接托颈桥尾 0.035 → 贴腮前缘 0.022）
	GUN_LIB.chamfer_box(root, cherry, Vector3(0.044, 0.030, 0.05),
			Vector3(0, 0.012, 0.154), Vector3(-12, 0, 0), 0.002, 6)
	# ⑧ 自带 6× 密位镜（镜体=枪身件，_finish_gun 的 sniper 分支不重复装
	# 镜，scope kind=sniper 语义与镜座锚保留；5 轮差距4：镜身缩比——主筒
	# Ø0.030 ≈ 机匣高 0.6 倍、镜身全长 0.16 ≈ 机匣长 0.8 倍、镜座贴机匣
	# 顶（双镜环内缘嵌楔齿 1.5mm），细长猎枪式上缘线恢复）：
	GUN_LIB.torus_ring(root, dark, 0.0145, 0.022, Vector3(0, 0.108, -0.225),
			Vector3(90, 0, 0))
	GUN_LIB.torus_ring(root, dark, 0.0145, 0.022, Vector3(0, 0.108, -0.085),
			Vector3(90, 0, 0))
	GUN_LIB.tube(root, dark, 0.16, 0.030, Vector3(0, 0.108, -0.165),
			Vector3(90, 0, 0), 0.002, 0, null, 3, 24)
	GUN_LIB.tube(root, dark, 0.045, 0.044, Vector3(0, 0.108, -0.2675),
			Vector3(90, 0, 0), 0.003, 0, null, 3, 24)
	GUN_LIB.torus_ring(root, steel, 0.0205, 0.0245, Vector3(0, 0.108, -0.288),
			Vector3(90, 0, 0))
	GUN_LIB.tube(root, dark, 0.055, 0.034, Vector3(0, 0.108, -0.0575),
			Vector3(90, 0, 0), 0.002, 0, null, 3, 24)
	GUN_LIB.torus_ring(root, dark, 0.0155, 0.0195, Vector3(0, 0.108, -0.032),
			Vector3(90, 0, 0))
	GUN_LIB.chamfer_box(root, dark, Vector3(0.014, 0.012, 0.022),
			Vector3(0, 0.121, -0.165), Vector3.ZERO, 0.001, 3)
	GUN_LIB.chamfer_box(root, dark, Vector3(0.022, 0.012, 0.016),
			Vector3(0.025, 0.108, -0.165), Vector3.ZERO, 0.001, 3)
	return root


## ---------------- 配件建模件（2026-10-29 幻影后握把 + 骨架狙击枪托） ----------------


## 幻影后握把可装枪型（全步枪/冲锋枪，三角洲定位 SG552/K416 等高机动改法）：
## 步枪册 + 冲锋枪册 + 旧五枪的 M7 步枪/汤姆逊冲锋枪——手枪/霰弹/狙击/机枪
## 无 AR 式握把座不卖。挂件判据（_build_gun_visual）与交易行③区行可见性同源
static func rear_grip_ok(id: String) -> bool:
	return _ar_has(id) or _smg_has(id) or id == "rifle" or id == "smg"


## 配件建模件材质工厂（本段专用，不进各枪册材质包）：纯黑哑光聚合物
## （幻影系配色/骨架托框体）+ 装饰钢（斜向配重杆/销孔圈——金属光泽件）。
## 参数口径同 _old5_mats：关深度测试 + render_priority 10 + 微自发光
static func _acc_mats() -> Dictionary:
	var mk := func(c: Color, e: Color, rough := 0.85, met := 0.0) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		m.metallic = met
		m.metallic_specular = 0.1
		m.no_depth_test = true
		m.render_priority = 10
		m.emission_enabled = true
		m.emission = e
		m.emission_energy_multiplier = 0.32
		return m
	return {
		"polymer": mk.call(Color(0.055, 0.058, 0.062), Color(0.05, 0.052, 0.056)),
		"dark": mk.call(Color(0.10, 0.11, 0.125), Color(0.125, 0.14, 0.155)),
		"steel": mk.call(Color(0.42, 0.44, 0.48), Color(0.14, 0.15, 0.16), 0.35, 0.75),
	}


## 幻影后握把建模件（ref_phantom_grip ref_01-04 考证，命名节点 rear_phantom
## 供审计）：AR 手枪握把式后握把骨架件，握把锚（grip_hold）后下方延伸——
## 上端「鸟嘴」虎口垫（上翘尖端前勾，识别度最高轮廓）/ 中部 K 形镂空
## （两块对顶梯形开窗 + 斜向连梁）/ 下腔金属光泽配重杆 / 前缘横向防滑纹 /
## 平直底盖 + 前缘下端指位凸台 / 顶部方块连接段带圆销孔（可快拆读法）。
## 挂点统一偏移：可拆握把枪（程序化枪身，grip_hold 子树即原握把全部
## 盒件）隐藏原握把、幻影件贴握把顶锚原位而下——官方图幻影是唯一握把
## （R3 验收④）；写实枪模（BL unibody 整枪网格，原握把不可拆）保持
## mount 后移/下移让位到原握把轮廓之外（R2 验收①），倾角随各枪
## grip_hold 实际旋转（写实枪模锚无旋转时回 AR 基准 18°）
## R3 验收① K 形镂空可读（2026-10-29）：竖轨减薄 0.006→0.004 并外移
## ±0.012（窗宽 0.016→0.020）、斜梁减薄 0.010→0.007，另沿窗缘（竖轨
## 内缘/顶横带下缘/底盖上缘）加钢亮边——件体近黑自发光互相无对比，
## 4x 放大整块黑板，亮边勾出双窗负形
static func _attach_rear_phantom(root: Node3D) -> void:
	var gh: Node = root.find_child("grip_hold", true, false)
	if gh == null or not (gh is Node3D):
		return
	var g3 := gh as Node3D
	var stock_off: Vector3 = Vector3(0.0, -0.024, 0.024)   # 写实让位
	if g3.find_children("*", "MeshInstance3D", true, false).is_empty():
		g3.visible = false   # 可拆枪：隐藏原握把（grip_hold 子树=握把盒）
		stock_off = Vector3(0.0, -0.005, 0.002)
	var tilt: float = g3.rotation_degrees.x
	if absf(tilt) < 0.5:
		tilt = -18.0   # 写实枪模 grip_hold 锚无旋转：AR 握把基准后倾
	var mats := _acc_mats()
	var poly: StandardMaterial3D = mats["polymer"]
	var dark: StandardMaterial3D = mats["dark"]
	var steel: StandardMaterial3D = mats["steel"]
	var mount := Node3D.new()
	mount.name = "rear_phantom"
	mount.position = g3.position + stock_off
	mount.rotation_degrees = Vector3(tilt, 0, 0)
	root.add_child(mount)
	# 顶部方块连接段（斜切平面）+ 圆销孔（钢销横穿——可快拆）
	GUN_LIB.chamfer_box(mount, poly, Vector3(0.032, 0.018, 0.026),
			Vector3(0, 0.0, 0.012), Vector3(0, 0, 0), 0.0015, 4)
	var pin := CylinderMesh.new()
	pin.top_radius = 0.0042
	pin.bottom_radius = 0.0042
	pin.height = 0.034
	pin.radial_segments = 10
	pin.rings = 1
	pin.material = steel
	var pin_mi := MeshInstance3D.new()
	pin_mi.mesh = pin
	pin_mi.rotation_degrees = Vector3(0, 0, 90)
	pin_mi.position = Vector3(0, 0.0, 0.012)
	mount.add_child(pin_mi)
	# 鸟嘴虎口垫：主板上翘（顶向后掠）+ 尖端前勾小件
	GUN_LIB.chamfer_box(mount, poly, Vector3(0.026, 0.030, 0.010),
			Vector3(0, 0.008, 0.026), Vector3(40, 0, 0), 0.001, 3)
	GUN_LIB.chamfer_box(mount, dark, Vector3(0.018, 0.016, 0.008),
			Vector3(0, 0.025, 0.028), Vector3(-55, 0, 0), 0.0008, 3)
	# K 形镂空骨架：顶横带 + 前缘竖条（K 竖笔）+ 斜向连梁 + 后缘竖条
	# ——单层 z-y 平面框（R3 定罪：x 双轨侧视投影互叠错位把窗填成整块
	# 黑板，改单层后双窗负形在侧视投影直接可读；钢亮边沿各条内缘勾窗框线）
	GUN_LIB.chamfer_box(mount, poly, Vector3(0.028, 0.008, 0.026),
			Vector3(0, -0.010, 0.016), Vector3.ZERO, 0.001, 3)
	GUN_LIB.chamfer_box(mount, steel, Vector3(0.020, 0.0022, 0.020),
			Vector3(0, -0.0145, 0.016), Vector3.ZERO, 0.0005, 2)
	GUN_LIB.chamfer_box(mount, poly, Vector3(0.005, 0.052, 0.008),
			Vector3(0, -0.040, 0.009), Vector3.ZERO, 0.0006, 3)
	GUN_LIB.chamfer_box(mount, steel, Vector3(0.0055, 0.048, 0.0035),
			Vector3(0, -0.040, 0.0135), Vector3.ZERO, 0.0004, 2)
	GUN_LIB.chamfer_box(mount, poly, Vector3(0.005, 0.048, 0.007),
			Vector3(0, -0.039, 0.019), Vector3(32, 0, 0), 0.0006, 3)
	GUN_LIB.chamfer_box(mount, steel, Vector3(0.0055, 0.044, 0.0028),
			Vector3(0, -0.039, 0.0215), Vector3(32, 0, 0), 0.0004, 2)
	GUN_LIB.chamfer_box(mount, poly, Vector3(0.005, 0.052, 0.008),
			Vector3(0, -0.040, 0.028), Vector3.ZERO, 0.0006, 3)
	# 下侧镂空腔金属光泽斜向配重杆（ref_01 渲染图识别件）
	var rod := CylinderMesh.new()
	rod.top_radius = 0.0032
	rod.bottom_radius = 0.0032
	rod.height = 0.042
	rod.radial_segments = 8
	rod.rings = 1
	rod.material = steel
	var rod_mi := MeshInstance3D.new()
	rod_mi.mesh = rod
	rod_mi.rotation_degrees = Vector3(55, 0, 0)
	rod_mi.position = Vector3(0, -0.052, 0.014)
	mount.add_child(rod_mi)
	# 前缘虎口面细密横向防滑纹 ×5
	for i in 5:
		GUN_LIB.chamfer_box(mount, dark, Vector3(0.024, 0.0022, 0.004),
				Vector3(0, -0.026 - 0.006 * float(i), 0.0295), Vector3.ZERO,
				0.0005, 2)
	# 平直底盖 + 前缘下端小指位凸台（底盖上缘钢亮边勾下窗下缘）
	GUN_LIB.chamfer_box(mount, poly, Vector3(0.030, 0.010, 0.024),
			Vector3(0, -0.068, 0.014), Vector3.ZERO, 0.001, 3)
	GUN_LIB.chamfer_box(mount, steel, Vector3(0.024, 0.0022, 0.018),
			Vector3(0, -0.0625, 0.014), Vector3.ZERO, 0.0005, 2)
	GUN_LIB.chamfer_box(mount, poly, Vector3(0.012, 0.009, 0.016),
			Vector3(0, -0.061, -0.001), Vector3.ZERO, 0.0008, 2)


## 骨架狙击枪托建模件（ref_skel_stock ref_01-04 考证，命名节点 skel_stock
## 供审计）：一体式骨架镂空托、侧视前低后高「7」字框体——前端管状抱箍
## （上角三条平行斜向减重槽）/ 顶板圆形通孔（销/背带位）/ 平直厚实顶檐
## 即贴腮面 / 框体两处大镂空（上窗近矩形、下窗直通托底梯形，竖梁分隔）/
## 后段实心托底板带两条纵向凸棱、底端外撇撑趾。固定长度整体托（考证渲染
## 未见调节机构）。参数锚定：z0 抱箍前沿 / z1 托底板 / y_top 贴腮面 /
## y_bot 下缘梁——程序化回退路径传枪匠定值，写实枪模路径按托腕锚+全枪
## AABB 实测推导（_attach_skel_stock）
static func _skel_stock_node(z0: float, z1: float, y_top: float,
		y_bot: float) -> Node3D:
	var n := Node3D.new()
	n.name = "skel_stock"
	var mats := _acc_mats()
	var poly: StandardMaterial3D = mats["polymer"]
	var dark: StandardMaterial3D = mats["dark"]
	var steel: StandardMaterial3D = mats["steel"]
	var span := maxf(0.10, z1 - z0)
	var mid := (z0 + z1) * 0.5
	var h := maxf(0.05, y_top - y_bot)
	var yc := (y_top + y_bot) * 0.5
	# 前端管状抱箍（托腕位）+ 上角三条平行斜向减重开槽——R2 验收内嵌
	# （2026-10-29）：槽块原心 y_top−0.014 悬在管投影之外呈悬浮鳍，改
	# y=yc+0.010 让块体 [yc, yc+0.020] 全落管体投影（管心 yc−0.006、外
	# 半径 0.029 → 投影 [yc−0.035, yc+0.023]）；材质关深度测试会透管
	# 显形，内嵌后即「抱箍上角斜向减重槽」读法
	GUN_LIB.tube(n, poly, 0.040, 0.058,
			Vector3(0, yc - 0.006, z0 + 0.020), Vector3(90, 0, 0), 0.004,
			0, null, 3, 24)
	for i in 3:
		GUN_LIB.chamfer_box(n, dark, Vector3(0.006, 0.020, 0.007),
				Vector3(0, yc + 0.010, z0 + 0.008 + 0.011 * float(i)),
				Vector3(38, 0, 0), 0.0006, 2)
	# 平直厚实顶檐（贴腮面）+ 顶板圆形通孔（钢圈销/背带位）
	GUN_LIB.chamfer_box(n, poly, Vector3(0.042, 0.014, span * 0.86),
			Vector3(0, y_top, mid + 0.012), Vector3.ZERO, 0.002, 6)
	GUN_LIB.torus_ring(n, steel, 0.005, 0.009,
			Vector3(0, y_top + 0.008, z0 + 0.052), Vector3.ZERO, 12, 6)
	# 前立柱（「7」字起笔，前低后高）
	GUN_LIB.chamfer_box(n, poly, Vector3(0.038, h * 0.9, 0.012),
			Vector3(0, yc + 0.004, z0 + 0.048), Vector3.ZERO, 0.0012, 4)
	# 框体中部竖梁（两窗分隔）+ 梁上销孔（钢销横穿）
	GUN_LIB.chamfer_box(n, poly, Vector3(0.038, h * 0.9, 0.013),
			Vector3(0, yc + 0.002, mid + 0.010), Vector3.ZERO, 0.0012, 4)
	var hole := CylinderMesh.new()
	hole.top_radius = 0.0045
	hole.bottom_radius = 0.0045
	hole.height = 0.042
	hole.radial_segments = 8
	hole.rings = 1
	hole.material = dark
	var hole_mi := MeshInstance3D.new()
	hole_mi.mesh = hole
	hole_mi.rotation_degrees = Vector3(0, 0, 90)
	hole_mi.position = Vector3(0, yc + 0.002, mid + 0.010)
	n.add_child(hole_mi)
	# 下缘梁（下窗直通托底的梯形大窗下沿，微下斜）
	GUN_LIB.chamfer_box(n, poly, Vector3(0.038, 0.012, span * 0.78),
			Vector3(0, y_bot, mid + 0.008), Vector3(-2, 0, 0), 0.0012, 5)
	# 后段实心托底板（向后微弧）+ 两条纵向凸棱加强筋
	GUN_LIB.chamfer_box(n, poly, Vector3(0.044, h + 0.030, 0.014),
			Vector3(0, yc - 0.008, z1), Vector3(-4, 0, 0), 0.0015, 6)
	for sx in [-1.0, 1.0]:
		GUN_LIB.chamfer_box(n, poly, Vector3(0.005, h * 0.8, 0.006),
				Vector3(sx * 0.012, yc - 0.008, z1 + 0.010),
				Vector3(-4, 0, 0), 0.0006, 2)
	# 底端外撇撑趾
	GUN_LIB.chamfer_box(n, poly, Vector3(0.048, 0.016, 0.030),
			Vector3(0, y_bot - 0.012, z1 - 0.012), Vector3(-16, 0, 0),
			0.001, 4)
	return n


## 写实枪模（PH 扫描件）路径的骨架托叠挂：扫描网格原托不可拆，骨架框
## 包在托段外——锚定托腕锚（grip_hold）+ 全枪 AABB 托底端实测推导
## （程序化回退路径已在枪匠内原位替换，不经过此处）
## R2 验收按实测托形收紧（2026-10-29）：sniper 原托逐带实测（diag_acc，
## 2cm 带 y_min/y_max）——托尾端 z=bb.end.z、托下缘自 −0.075 渐降到
## −0.163——z1 后移让托底板盖过尾端；y_bot 压到原托最低点外，框条全
## 轮廓外露、窗负形可读
## R3 验收贴合度（2026-10-29）：下缘梁上缘(=y_bot+0.006)与木托最低点
## −0.1633 只余 0.7mm、趾尖没入梁上缘 2mm——y_bot 再降 4mm（g3.y−0.152，
## 脱开 4.7mm）；顶檐悬在脊线上 18~24mm、框体比原托高三成——y_top 收到
## g3.y+0.018（顶檐底距脊线 1~5mm 不嵌）；托底板悬出尾面后 10mm——z1 收
## 回 end−0.002（板后缘超 5mm、板体贴尾面），框体高 h=0.170 仅比原托
## 0.153 高 11%
static func _attach_skel_stock(root: Node3D) -> void:
	var gh: Node = root.find_child("grip_hold", true, false)
	var bb := _aabb_in(root, root)
	if gh == null or not (gh is Node3D) or bb.size.z <= 0.0:
		return
	var g3 := gh as Node3D
	root.add_child(_skel_stock_node(g3.position.z + 0.055, bb.end.z - 0.002,
			g3.position.y + 0.018, g3.position.y - 0.152))

