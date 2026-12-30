# 小球大战 · MineCraft Fight

用方块搭建竞技场，为最多五支队伍配置角色，观察自动对战。支持地图编辑、初始附魔、镜头控制与对战录像。

## 开始游戏

从 [Releases](https://github.com/MRevenger/MineCraft-Fight/releases) 下载 Windows x64 版 `MineCraft-Fight.exe`，双击运行。选择「进入对战」，选地图并添加角色。每场最多 40 个角色，具体数量取决于地图可用空间。

- 每局和重新开始时生成新的随机种子，决定出生位置、初始方向和随机附魔。开局画面静止半秒再开始战斗，录像保留这段入场时间。
- 空格暂停和继续，左右方向键减速和加速，Esc 打开暂停菜单。快捷键和音量可在设置中修改。
- 对战时滚轮缩放，左键拖动镜头，Home 恢复全景。编辑地图时右键平移，左键放置或选择，Ctrl+Z 撤销。
- 结算时可保存 MP4、MOV 或 MKV。录像需要支持 H.264 和 AAC 的 FFmpeg，可将 ffmpeg.exe 放在游戏旁或加入 PATH。默认目录为游戏旁的 videos。游戏本身可以独立运行。

开发版首次读取原存档，后续独立保存到 `user://fight-dev.json`。

## 角色与伤害测试

| 角色 | 默认生命 | 机制 |
| --- | ---: | --- |
| 钻石斧 | 1000 | 150 码内每 2 秒攻击，间隔达到 3 秒后暴击，基础伤害 200。 |
| 铁剑 | 1000 | 每 2 秒横扫前方 45°，范围 200 码，每攻击 3 次获得随机附魔。 |
| 弓 | 1000 | 箭矢穿过友军。命中缩短 5% 的射击间隔和拉弓时间，最快每秒 20 箭。 |
| 三叉戟 | 1000 | 静止蓄力，受伤提前冲刺。穿透敌人，撞墙或满 2 秒停止。 |
| 盔甲架 | 3000 | 体形为普通角色的 3 倍，默认无碰撞伤害。技能 CD 默认 45 秒，可在预设中修改，到时秒杀其余所有角色，包括友军。 |
| 矿车 | 500 | 矿车初速 50，穿过敌人时按撞击前速度的一半造成伤害，沿行驶方向给目标叠加撞击前车速的 25%，不触发撞墙伤害，随后按预设的「移速增加」百分比加速（默认 10%，填 0 可关闭），速度上限 9999。同一目标脱离后再次接触才会结算。可附魔耐久、经验修补和大运 I。三种附魔均可抽取时，大运概率为 1%，命中后目标眩晕 2 秒，结束后以叠加击退后的速度继续移动。 |

## 从源码构建

使用 Godot 4.6.2 打开 project.godot。安装匹配的 Windows 导出模板后，在项目根目录运行以下命令。

```sh
mkdir -p build
godot --headless --import
godot --headless --export-release "Windows Desktop" build/MineCraft-Fight.exe
```

推送以 v 开头的版本标签会触发 GitHub Actions 构建并发布 Windows 可执行文件及 SHA-256 校验值。

## 素材来源与致谢

特别感谢 [InventivetalentDev/minecraft-assets](https://github.com/InventivetalentDev/minecraft-assets) 整理 Minecraft 游戏资源。本项目使用了该仓库 26.4.1 版本中的方块与物品纹理、界面、粒子、音效和中文名称，部分方块纹理经整理后组成编辑器图集。

感谢 [Owen1212055/mc-assets](https://github.com/Owen1212055/mc-assets) 提供物品与方块渲染图。项目使用 [Godot Engine](https://godotengine.org/license/) 开发。

这是独立制作的非官方项目，与 Mojang Studios 和 Microsoft 无隶属关系。Minecraft 及相关素材的权利归各自权利人所有。
