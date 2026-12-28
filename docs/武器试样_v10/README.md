# 第二批武器与动作样例 · v10

依据 v05.18 的建模清单，基线为 demo/05-18 的 55c5566。只含四份候选模型，等待总览确认。请保留 v9 的 O84、O15、U84 数据，按兵种编号合并本版新增的四条挂点记录。

[四兵种半速同屏](attack.mp4) · [出手与受击挂点](anchors.png) · [四组 14 人方阵](formation.png) · [12 张单兵定帧](frames/) · [挂点数据](anchors.json) · [文件指纹及变更通道](inventory.json)

|同机位改前与改后|蓄力|出手|收势|攻击全长|重点|
|---|---|---|---|---|---|
|[E11 林地弓手](E11.png)|[0.5667](frames/E11-01-windup.png)|[0.6665](frames/E11-02-release.png)|[0.9150](frames/E11-03-recovery.png)|1.55 秒|木弓有深浅两面，梢头随弦回弹，箭离弦后不会再随弦回收。|
|[H11 剑盾民兵](H11.png)|[0.3900](frames/H11-01-windup.png)|[0.6000](frames/H11-02-release.png)|[0.8900](frames/H11-03-recovery.png)|1.40 秒|保留日轮，盾沿与木胎分色。左臂提盾，右臂向外侧落剑。|
|[U25 霜冕大巫妖](U25.png)|[0.5600](frames/U25-01-windup.png)|[0.8600](frames/U25-02-release.png)|[1.2500](frames/U25-03-recovery.png)|2.00 秒|蓄力和倒地时杖头绕开霜冠，晶心和冰边分区。|
|[H84 雷霆火炮](H84.png)|[0.7800](frames/H84-01-windup.png)|[0.8600](frames/H84-02-release.png)|[1.1500](frames/H84-03-recovery.png)|2.00 秒|无人炮，炮膛压暗，炮口单独切亮面，木架和轮轴稳定。[最大后坐与复位](recoil.png)|

以上均为 Godot 4.4.1 独立场景的 56° 正交俯视。视频将各自的出手时刻对齐。前后对照上排为原 GLB，下排为 v10。单兵图增加地面和投影。方阵每组朝右，最左侧两人居中。未添加冰雾、火光、弹道、烟尘或受击演出，受击图仅标定位。

## 挂点如何使用

沿用 v9 的 bone、offset、at_release。offset 是未缩放的骨骼局部点。direction 是同一空间的单位向量。参考值 at_release、direction_at_release 使用 GLB 模型坐标，尚未加外部缩放、阵营转向或火炮偏航。实际演出请在当前姿态取样，避免把参考值当常量或二次乘缩放。

```gdscript
var joint = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(spec.bone))
var a = spec.offset
var position = joint * Vector3(a[0], a[1], a[2])
if spec.has("direction"):
    var d = spec.direction
    var direction = (joint.basis * Vector3(d[0], d[1], d[2])).normalized()
```

- **E11** 的 full_draw 是第 34 帧满弓箭尾，release 是离弦搭箭点，均在 Nock。arrow_rest 在 Bow 上。搭箭时从箭尾朝 arrow_rest 画，离弦时以 release.direction 为初始方向。finger 是右手接触参考。预览中程序绘制半径 0.013 的箭杆至离弦，GLB 已移除随 Nock 回收的旧箭。接入时程序要负责出手前的箭和飞行中的箭。
- **H11** 的 release 为 Sword 刃尖，blade_base 为刃根。shield 在 Shield 日轮面中心，direction 指向盾外。胸口用 chest。其他人形同样使用 Spine 上的 chest。
- **U25** 的 release 为 IceScepter 晶心，direction 朝向杖头，tip 为主晶尖。只在 U25_IceCrystal 上按原 UV 读取 [CoreMask](U25/U25_CoreMask.png)，用最近邻和线性数据采样。三通道相等，取红通道即可。晶心权重为 0.78～1，冰边为 0～0.12，按 0.5 分区即可分别施光。遮罩另附，GLB 内嵌 Color 和 MR，未新增材质槽或烘焙发光。
- **H84** 的 release 对应 Barrel 内沿中心，direction 沿膛线向外。chest 位于 Carriage。保留游戏节点外加的 19° 偏航。开火后炮管沿膛线回退约 0.291 个模型单位，第 59 帧后回位，第 87 帧归零。轮轴在 Attack 期间固定。

## 交付与复核

本地 模型交付/武器试样_v10.zip 含每个编号的可编辑 Blender 工程。Git 按项目约定保留 GLB、贴图、遮罩、预览、说明及制作脚本。使用 Blender 5.3.1 从项目根目录执行 blender -b --factory-startup --python-exit-code 1 -P tools/weapon_second_wave.py，输入为本地保留的全兵种_v4 原件。复现对照图可在仓库根目录用 Godot 4.4.1 指向 docs/武器试样_v10/preview，参数为 --resolution 1440x900 --rendering-method gl_compatibility -s draw.gd。保留 game/models 中的 v05.18 原版作为对照。

四份 GLB 各一个材质，128×128 最近邻色图和金属粗糙度图。已核对节点、蒙皮逆矩阵、原始缩放、动画名称、所有采样时间、命中时间、顶点色与权重。Move 全部沿用，Death 仅修正 U25 的 IceScepter 旋转。Attack 改动通道见 inventory.json。E11 改了弓梢和弦的权重，沿用原骨骼。

Blender 重开文件核对内嵌贴图。按整帧检查 E11 第 0～40 帧箭杆与左右手、弓身和脸的间距，检查 H11 三段动作的剑盾及头盔接触、U25 三段动作的杖头与头冠接触，指定位置未发现穿插。Godot 在各自出手时刻读取骨骼，四个 release 与参考位置偏差均小于 0.005 个模型单位。单帧间插值和游戏内多人遮挡仍需接入后确认。未修改运行资源、数值、发布配置，未运行游戏、数值或性能测试。
