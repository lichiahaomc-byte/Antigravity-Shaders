<div align="center">

# Antigravity Shaders（反重力光影）

**电影级写实 PBR Minecraft 光影包（Iris 优先 & 完整兼容 OptiFine）**

[![English](https://img.shields.io/badge/README-English-2563EB?style=for-the-badge)](./README.md)
[![简体中文](https://img.shields.io/badge/README-简体中文-10B981?style=for-the-badge)](./README_zh-CN.md)
[![Release](https://img.shields.io/github/v/release/lichiahaomc-byte/Antigravity-Shaders?style=for-the-badge&color=F59E0B)](https://github.com/lichiahaomc-byte/Antigravity-Shaders/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-8B5CF6?style=for-the-badge)](./LICENSE)

*本项目由 **Antigravity**（Google DeepMind 智能体 AI 助手）全程参与设计、编写、实机调试与画质打磨。*

</div>

---

## 简介

**Antigravity Shaders** 是一款基于 `GLSL 330 compatibility` 全浮点延迟渲染管线构建的电影级写实 PBR 光影包，**优先面向 Iris** 并完整兼容 **OptiFine**，同时内置 **Distant Horizons** 远景 LOD 融合支持。

## 核心特性

### 物理光照与全局光照
- **PCSS 物理软阴影**：非线性近景高精度畸变阴影贴图 + 可变半影 PCSS（高/极致预设）与 Vogel Disk PCF（低/中预设）。
- **彩色玻璃阴影透射**：彩色玻璃与半透明方块可投射真实彩色透射光斑。
- **时域降噪 SSGI 与 GTAO**：结合时域重投影与边保留空域滤波的屏幕空间全局光照（SSGI）与真实环境光遮蔽（GTAO）。
- **方向性方块光与手持火把动态阴影（SSCS）**：光照贴图梯度反推光照方向、火把顶端精准局部自发光（木棍保持真实质感），并支持手持火把投射实时屏幕空间接触阴影。

### 物理大气、真实天文与体积云雾
- **多散射物理大气**：瑞利 + 米氏 + 臭氧物理散射，搭配自然日冕光晕与体积丁达尔光束。
- **3D Worley 菜花体积云**：高消光立体积云，支持鼓包级 3D 自阴影、自然起伏云底，并叠加高空薄纱卷云层。
- **真实天体力学月相与运动轨迹**：月亮严格根据 `moonPhase` 与连续 `worldTime` 相对太阳真实运行（含 5.14° 白道倾角），具备 3D 球面太阳实时照亮月相、月海与陨石坑浮雕、地球照，弦月可在白天蓝天自然显现。
- **自转天球与 3D 极光**：黑体色温繁星与无缝 3D 银河带随倾斜天球北极连续东升西落，搭配 16 层 3D 垂直光幕极光。

### 写实水体与 LabPBR 1.3 材质
- **各向异性层状风浪**：5 层沿主风向拉长的自然湖面/河面涌浪、实时蓝天与白云倒影、SSR 屏幕空间反射以及锐利跳跃的碎银波光。
- **水下物理光学**：带阴影遮挡的双层 Voronoi 焦散光网、Beer-Lambert 水深光学吸收、细腻折射，以及水下仰望时的真实**斯涅尔窗 + 全内反射（TIR）**。
- **LabPBR 1.3 + 原版智能 Auto-PBR**：完整支持 LabPBR 1.3（粗糙度、金属 F0、孔隙率、次表面散射 SSS、自发光、POM 视差遮蔽贴图），并为原版材质提供智能 PBR 补全、程序化像素微凹凸与雨天积水涟漪反射。

### 全维度、远景扩展与后期处理
- **三维度全定制**：主世界写实大气、下界（`world-1`）火山灰烬热雾、末地（`world1`）宇宙星云与黑洞吸积盘天体。
- **Distant Horizons 远景兼容**：Iris 下无缝支持 `dh_terrain`、`dh_water` 与远景雾融合。
- **电影级后期链**：**AgX**（标准 / 电影高对比 / 暖金）与 **ACES Filmic** 色调映射、物理自动曝光、4 级 Karis 降噪 Bloom、精确去抖动 Catmull-Rom YCoCg **TAA**、CAS 锐化、可选景深 DoF 与太阳镜头光晕。
- **中英双语设置菜单**：6 大分类共 58 项精细参数与四档预设（低 / 中 / 高 / 极致），完整支持简体中文与英文。

## 安装与使用

1. 前往 [Releases](https://github.com/lichiahaomc-byte/Antigravity-Shaders/releases) 页面下载最新的 `Antigravity-Shaders-v*.zip`。
2. 无需解压，直接将 `.zip` 文件放入 `.minecraft/shaderpacks/` 目录。
3. 使用 **Iris**（推荐）或 **OptiFine** 启动游戏，在 **视频设置 → 光影** 中选择并启用 **Antigravity** 即可。

## 制作说明与开源协议

本光影包由 **Antigravity**（Google DeepMind 智能体 AI 助手）在玩家的实机画面反馈指导下，从零架构、编写、调试并持续迭代完成。全部 GLSL 着色器、管线配置与本地化文件均为原创，遵循 [MIT License](./LICENSE) 开源协议。
