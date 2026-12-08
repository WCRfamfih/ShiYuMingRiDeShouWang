# 时与明日的守望

《时与明日的守望》是一款以温州永昌堡为背景的时间解谜游戏。现代的林知微与过去的沈砚沿着同一条城防路线寻找线索。改变过去的机关、查阅物件的历史，或回溯自己走过的位置，能帮助玩家跨越断桥和水道。主线包含 8 段剧情和 36 个解谜关卡。

## 下载与运行

- Windows x64 试玩版见 [GitHub Releases](https://github.com/WCRfamfih/ShiYuMingRiDeShouWang/releases/latest)。解压到同一目录，双击「时间守望.exe」。运行时需要同目录下的 `时间守望.pck` 和 `rigby_godot.dll`。
- 从源码运行时，使用 [Godot 4.7.2 Standard](https://github.com/godotengine/godot/releases/tag/4.7.2-stable) 在 Windows x64 上导入根目录的 `project.godot`，等待资源导入后按 F5。主入口为 [主菜单场景](scenes/main_menu.tscn)。
- 从源码导出 Windows 独立版时，安装同版本的 Godot 导出模板，使用项目自带的 `Windows Desktop` 导出预设。此版使用随包提供的 Rigby2D Windows x64 原生库播放角色骨骼动画。

### Dora SSR 评审版

**Windows x64 互评推荐 Dora SSR 1.10.2-23 的 D3D12（DX12）版。** 在 RTX 4060 Laptop 上用同一份评审包复测，两种后端均可进入主菜单、推进序章对话，并在第 4 关移动、切换时代和打开暂停菜单。D3D12 的光影与水面更接近 Windows 独立版。OpenGL 可作兼容选项，画面对比度、阴影和水面反射会有可见差异。

1. 从 [Dora SSR 官方发布页](https://github.com/IppClub/Dora-SSR/releases/tag/v1.10.2) 下载 Windows x64 ZIP。文件名带 `-opengl` 的是 OpenGL 兼容包，其余为 D3D12 版。启动后确认版本为 `1.10.2.23`（公告写作 `1.10.2-23`）。
2. 在 [Dora 评审版发布页](https://github.com/WCRfamfih/ShiYuMingRiDeShouWang/releases/tag/v1.0-dora) 下载 `project.zip` 并完整解压，保留 `init.lua` 和 `game.pck` 在同一层。用上一步下载的 Dora 打开该项目，或从[原子派作品页](https://atompie.osgame.org/assets/1260)点击「Dora 打开」。
3. 评审发布页也提供自带 D3D12 宿主的 `windows-x64.zip`，完整解压后可直接双击 `Dora.exe`。按公告指定版本互评时，请用前两步单独下载的 `1.10.2-23` 宿主。

键鼠和 Xbox 手柄操作见下表。[GodotNode 官方说明](https://dora-ssr.net/zh-Hans/docs/tutorial/Using%20Nodes/using-godot-node/)


从本仓库重新打包需要 Python 3.9 及以上、Godot 4.7.2 Standard 和同版本 Windows 导出模板。在仓库根目录执行以下命令，按本机安装位置替换编辑器路径。

```powershell
python tools/dora/build.py --godot "D:/Godot/Godot_v4.7.2-stable_win64_console.exe" "../时间守望-Dora.zip"
```

构建脚本在临时目录导入游戏资源。Dora 版读取从原骨骼动画烘焙的角色帧与材质遮罩，剧情、对话、机关和关卡沿用同一份工程数据。

## 操作

| 动作 | 键盘和鼠标 | Xbox 手柄 |
| --- | --- | --- |
| 移动 | WASD 或方向键 | 左摇杆 |
| 互动、推进对话、确认 | E | A |
| 回溯自身位置 | R | X |
| 切换时代（部分关卡） | Tab | Y |
| 调整物件时间 | 左右移动键 | 左摇杆左右或十字键左右 |
| 微调视野 | 鼠标 | 右摇杆 |
| 暂停 | Esc | 菜单键 |
| 取消 | Esc | B |

画面右下角会显示当前可用的按键。可在「设置 → 操控」中改键。游戏进入关卡时自动保存进度，读档从该关起点继续。

## 工程结构

- [主线剧情入口](scenes/fort/story_campaign.tscn)和[剧情关](scenes/fort/story_levels)串联主要演出。
- [36 关解谜场景](scenes/fort/campaign/levels)存放机关、起点和出口，[关卡背景](scenes/fort/campaign/backgrounds)存放配套场景资产。
- [剧本工作区](tools/dialogue-editor/README.md)用于维护剧情和关卡内文案。游戏运行直接读取仓库里的内容，可离线游玩。
- [测试脚本](tests)覆盖关卡、时间线和剧情衔接，可通过 Godot 的 `--headless --script` 运行。

## 制作人员

| 分工 | 制作人员 |
| --- | --- |
| 策划、程序、场景美术、骨骼动画、音效 | WCRfamfih |
| 人物立绘 | 散修 |
| 人物美术 | 散修、露米 |
| 骨骼绑定、剧情 CG | 露米 |
| 文案 | 柠溪、四月 |
| 音乐 | 脏孩子 |

鸣谢 Loofi。

## AI 使用

- 使用 OpenAI Codex 辅助编写和调整 Godot 脚本、关卡配置、演出衔接文案与开发工具，结合人工策划、编剧提供的内容及试玩反馈修改。
- 使用 OpenAI 图像生成工具制作主菜单的水墨天空、远景城镇和山脉，以及开发过程中用到的部分占位图。主菜单背景由团队选材、分层并放入三维场景。正式结局 CG、书页和信件采用团队提供的手绘稿，人物立绘与角色骨骼由制作人员提供。
- 赛前已有的通用依赖包括 Godot 和 Rigby2D。游戏以永昌堡历史文化为创作参考，剧情和关卡设计见仓库内的制作内容。

## 授权与素材来源

- 项目原创代码采用 [GNU AGPL v3.0](LICENSE)。团队有权授权的原创非代码内容采用 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)，请按表中分工注明作者及涉及的修改。第三方组件和素材沿用各自的许可。
- [Godot 4.7.2](https://github.com/godotengine/godot/tree/4.7.2-stable) 使用 MIT 许可，发行包保留引擎授权和第三方版权信息。
- [Rigby2D](https://github.com/jaisurya-dev-art/rigby2d) 用于角色骨骼播放。插件目录保留 [MIT 许可](addons/rigby2d/LICENSE-MIT)、[Apache-2.0 许可](addons/rigby2d/LICENSE-APACHE)以及[第三方声明](addons/rigby2d/THIRD_PARTY_NOTICES.md)。
- 古民居场景采用了 Nikolay Fedorov 的 [Old vilage house_LOD_0](https://sketchfab.com/3d-models/old-vilage-house-lod-0-065cb734d68446ec90e3b43da86a5530) 的素材，按 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) 使用，项目内对素材做了 Godot 场景和材质适配。[原始素材署名](assets/fort/stage/surfaces/old_vilage_house_LICENSE.txt)
- 乌鸦音效素材来源为 Le tiroir du fond 的 [Carrion Crow #3](https://bigsoundbank.com/carrion-crow-3-s3463.html)，来源文件为 [CC0](https://creativecommons.org/publicdomain/zero/1.0/)。游戏使用处理后交付的 OGG 文件。
- 中文菜单使用系统字体配置，工程及发行包未附带系统字体文件。
