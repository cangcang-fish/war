# 军团征战 · Demo 01

首个 Windows x64 离线试玩包对应的源码。选王后进入四方随机战役，24 城、36 条道路、8 处附属地块。按 K 找国王，点相邻的橙色目标出兵。主菜单另有军团图鉴和演武场。见 [试玩说明](试玩说明.txt)。

本次试玩使用 beta2 数值，距离正式定版仍有一轮独立验证。国王暂时用方块，四族 108 个普通兵种已经接入交付模型，O82、O83、O84 用 v5，其余用 v4。特效和中立生物均由代码实现。地图版本为 1，本分支的战役不开放龙巢。

## 开发运行

需要 Godot 4.4.1。导入 `game/project.godot` 后按 F5。为维护原案对照，开发工作区默认读取 `game/data/active.json` 的 original。要在编辑器重现试玩数值，可在独立副本将其改为 `{"profile":"beta2"}`。本地演武和测试不会加载用户试玩存档。

Windows 导出需要 Python 3.11+ 和同版导出模板，在根目录执行以下命令。可以通过 `--godot` 指定 Godot 控制台程序，通过 `--templates` 指定模板压缩包。

```powershell
python tools/build_win.py --demo --profile beta2 --publish --name 军团征战_Demo01
```

导出脚本仅打入运行资源、原始数值和选中方案，检查 GLB 哈希，编译后无窗口加载执行文件，检验 108 个模型、两张地图和攻城，再生成附带许可证和校验文件的本地包。产物在 `发行/`，不随 Git 上传。首次交付 ZIP 的 SHA-256 为 `769b1f5e71f88dfe5a1aca8278b9136df4d54febc54b3239a39cb8ccfc75f813`。重打包时文件时间戳和引擎导入缓存可能变化。

## 回归

```powershell
.\数值测试.ps1 -Mode check -Profile beta2
.\数值测试.ps1 -Mode assets
.\数值测试.ps1 -Mode maps -Samples 5000 -Profile beta2
```

已在清洁导入的工程中通过规则和资源检查。成包副本另测了四王开局、攻城、读档、战报和图鉴。在无窗口模式验证了模型和交互状态，未测渲染帧率与人工操作手感。窗口播放性能请与纯模拟分开评估。

试玩版存档位于 `%APPDATA%/Godot/app_userdata/军团征战 Demo/`。开发工程默认目录为 `军团征战/`。保留原始配置、存档备份和独立分支，复现后再修复。

后续开发先读 [agent.md](agent.md)，不要从此冻结分支继续提交新功能。
