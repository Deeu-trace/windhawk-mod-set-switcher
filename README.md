# Windhawk Mod Set Switcher

在使用 Windhawk 时，有时我们需要在不同的 mod 组合之间快速切换，本项目就是为解决这个问题而做的。

在两套 Windhawk 配置之间快速切换。切换过程中，全屏遮罩会暂时覆盖桌面，以隐藏 explorer 重启时的闪烁，界面上仅呈现一次黑屏淡入淡出。

![demo](docs/demo.gif)

> 如果这个项目对你有帮助，请给我点一个小小的star⭐~

<ins>**快捷使用**：把本仓库地址发给智能体，它会自动完成配置。</ins>

## 背景

Windhawk 的 mod 通过注入目标进程生效。对于注入 `explorer.exe` 的 mod，改注册表里的 `Disabled` 开关不会作用到已经在运行的 explorer 上，必须让它重启，引擎才会在新进程里注入不同的 DLL。

而 explorer 一重启，任务栏、桌面图标、壁纸层就全没了，屏幕上会黑一到几秒。手动换过 mod 的人应该对这次闪烁有印象。

这个工具做的就是盖住这段空窗期：

1. 用一个属于 PowerShell 进程的全屏窗口盖住屏幕。它不是 explorer 的子窗口，所以 explorer 结束时它还活着。
2. 写 mod 开关 → 结束 explorer → 等 Windows 自动把它重启起来。
3. 等三个信号同时就绪：mod 的 DLL 已注入 explorer、桌面图标层已绘制、第三方壁纸层已恢复。
4. 撤掉遮罩。

一次切换约 5 秒，期间屏幕是黑的。

## 已验证环境

| 项 | 版本 |
|---|---|
| Windows | 11 25H2（build 26200） |
| Windhawk | 1.7.3 |
| 显示缩放 | 125% |
| PowerShell | 5.1 |

其他 Windows 11 版本应该也能用，但没有实测。Windows 10 不支持——脚本依赖 Windows 11 的任务栏结构。

## 依赖

Windows 11、[Windhawk](https://windhawk.net/) 1.7 或更高、管理员权限（要写 `HKEY_LOCAL_MACHINE`）。

### 默认组合用到的四个 Windhawk mod

脚本按 mod ID 直接操作注册表，不限于任务栏 mod。仓库预置的组合用了下面四个；换成你自己的组合时，装你需要的 mod 并改 `config.json` 即可。打开 Windhawk → 顶部 `Explore` → 搜索下面的名字 → `Install`：

| 在商店里搜 | mod ID | 作用 |
|---|---|---|
| `Windows 11 Taskbar Styler` | `windows-11-taskbar-styler` | 任务栏外观：圆角、悬浮、间距、玻璃主题 |
| `Taskbar auto-hide when maximized` | `taskbar-auto-hide-when-maximized` | 窗口最大化时自动隐藏任务栏 |
| `Taskbar icon size` | `taskbar-icon-size` | 任务栏高度、图标大小 |
| `Taskbar dock animation` | `taskbar-dock-animation` | 图标悬停放大 |

只装其中几个也能跑，删掉 `config.json` 里对应的那一行就行。

Wallpaper Engine 可选。装了的话脚本会多等一会儿，确保壁纸层回来了再撤遮罩；没装就跳过。

## 安装

1. 把仓库放到任意位置。别放 `C:\Program Files` 这种需要管理员才能写的地方，脚本要往自己目录写日志和状态文件。

2. 装好上面那四个 mod。

3. 导入配套的 mod 参数。

   仓库里的默认外观不只是"装了哪几个 mod"，还包括这些 mod 里的具体参数：圆角半径 43、任务栏抬高 44px、高度 126、玻璃主题 LiquidGlass2、系统托盘折叠……一共 43 项。不导入的话你拿到的是 mod 的默认外观，和作者的成品差很远。

   双击 `tools\import-mod-settings.vbs`，它会自动提权，把这些参数写进注册表，然后弹一份报告。

   参数要等 explorer 重启才生效。做完第 5 步会重启一次，那时就带上了。

4. 双击 `tools\check.vbs` 自检。这个脚本只读，不修改任何东西。报告里会列出系统版本、管理员状态、四个 mod 装没装、Windhawk 服务状态、配置能不能解析，末尾给结论。

5. 双击 `tools\create-shortcut.vbs`。桌面上会出现 `TaskbarMode` 快捷方式，热键 <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>M</kbd>。

> 移动仓库位置之后要重跑第 5 步——快捷方式里记的是绝对路径。

## 使用

双击快捷方式，或者按 <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>M</kbd>。

它会从注册表读当前的真实状态，再切到另一套。所以你在 Windhawk 界面里手动改过 mod 也不会切错方向。屏幕会黑大约 5 秒。

**每次切换都会弹一次 UAC**，因为要写 `HKLM`。不想每次都点的话，可以把 `toggle-mode.vbs` 注册成一个以最高权限运行的计划任务，让快捷方式去触发那个任务。

**切换会结束 `explorer.exe`**，你打开的文件夹窗口会一起关闭。脚本在切换前会记下路径，切换完成后重新打开（`restoreExplorerWindows`，默认开启）。能还原到什么程度、哪些还原不了，见下面「文件夹窗口的还原」。

## 配置

可调项都在 `config.json`，改完下次切换就生效，不用动代码。这个文件可以只写你想改的几项，缺的用内置默认值，整个删掉也能跑。

### 管哪些 mod

```json
"mods": [
  { "id": "windows-11-taskbar-styler",        "onA": true,  "onB": false },
  { "id": "taskbar-auto-hide-when-maximized", "onA": true,  "onB": false },
  { "id": "taskbar-icon-size",                "onA": true,  "onB": false },
  { "id": "taskbar-dock-animation",           "onA": true,  "onB": true  }
]
```

`onA` / `onB` 分别是两套模式下的开关。加一行就是多管一个 mod，删一行就不再管它（保持你当前的设置）。不在这个数组里的 mod，脚本不会碰。

### 其他字段

| 字段 | 默认 | 含义 |
|---|---|---|
| `transition` | `"fade"` | 用哪个转场，对应 `transitions\<名字>.ps1` |
| `hideIconsInA` | `true` | A 模式隐藏桌面图标，B 模式自动反过来 |
| `enableAutoHideToggle` | `true` | 是否让项目同时切换任务栏自动隐藏状态 |
| `enableDesktopIconToggle` | `true` | 是否让项目同时切换桌面图标显示状态 |
| `restoreExplorerWindows` | `true` | 切换后重新打开原来开着的文件夹窗口 |
| `verboseLog` | `false` | 往日志里写诊断细节，排查问题时才需要开 |
| `autoHideByteA` / `autoHideByteB` | `3` / `2` | 任务栏自动隐藏的原始字节，3 开 2 关 |
| `overlayColor` | `[0,0,0]` | 遮罩颜色，RGB |
| `fadeInSteps` × `fadeInDelayMs` | 20 × 25 | 淡入时长（毫秒） |
| `holdMs` | 250 | 撤遮罩前的缓冲 |
| `fadeOutSteps` × `fadeOutDelayMs` | 12 × 25 | 淡出时长 |
| `wallpaperSettleMs` | 700 | 壁纸层回来后额外等多久再撤遮罩 |
| `readyTimeoutMs` | 8000 | 就绪检测的最长等待 |
| `readyStableMs` | 300 | 没有壁纸层时的稳定判定窗口 |

## 出问题怎么查

先跑 `tools\check.vbs`。它会把该看的都列出来，结论那行会告诉你是"可以切换"还是"有几个问题要先解决"。

再看 `switch-log.txt`，每一步都有时间戳。默认只记关键节点，想看细节把 `verboseLog` 改成 `true` 再切一次。

| 现象 | 日志里会有 | 原因 |
|---|---|---|
| 切了没反应 | 没有新日志 | 提权失败，或者并发锁没释放（删掉 `switching.lock`） |
| 黑屏很久才恢复，模式没变 | `mods NOT applied, fallback to service restart` | 退回了停服务的慢路径，功能正常，只是慢 |
| 任务栏是空的、图标没出来 | `TIMEOUT` | 就绪检测超时（8 秒），通常是某个 mod 没注入 |
| 切换后开始按钮显示成被选中 | `post-switch focus:`（需开 verboseLog） | 任务栏抢到前台焦点。脚本会把焦点交还桌面 |

想手动切一次验证，在管理员 PowerShell 里：

```powershell
powershell -ExecutionPolicy Bypass -File .\apply-mode.ps1 -Mode A
```

## 卸载

删掉桌面快捷方式，删掉这个文件夹。想恢复任务栏原样的话，在 Windhawk 里把四个 mod 的开关和设置调回去。

脚本不装服务、不装驱动、不加自启动项，删文件夹就是删干净了。

## 风险

- 会强制结束 `explorer.exe`，你打开的文件夹窗口会跟着关闭（能还原到什么程度见下）。
- 会写 `HKEY_LOCAL_MACHINE`，需要管理员权限。
- 会修改任务栏的自动隐藏设置（`StuckRects3\Settings` 的第 9 个字节）。
- 依赖 Windows 内部结构（`Progman`、`SHELLDLL_DefView`、任务栏类名），Windows 大版本更新后可能需要跟着改。

### 文件夹窗口的还原

这是这个工具最大的不足，说清楚免得你预期落空。

`explorer.exe` 一结束，它名下的文件夹窗口全部销毁。这是 Windows 的机制，没有接口能单独保住某个窗口。所以只能事后重建：切换前用 Shell COM 枚举一遍窗口路径，切换完按路径一个个重新打开。

窗口是在遮罩还盖着的时候打开的，所以你不会看到它们一个个弹出来，揭开时已经在了。

**能还原的：**

- 文件夹本身——路径没变就重新打开
- 打开的窗口数量（同一个路径开了多个窗口会去重成一个）

**还原不了的：**

- 窗口大小、在屏幕上的位置
- 滚动到哪、排序方式、视图模式（大图标 / 列表 / 详细信息）
- 最小化状态——会以正常大小的窗口打开
- Win11 文件资源管理器的多标签，不保证逐个还原

之所以还原不了，是因为 Windows 没有公开接口读取和恢复这些状态。第三方工具有能做到的，靠的是自己持久化窗口信息，那是另一套东西。

**以下几种情况会完全不还原：**

| 情况 | 表现 |
|---|---|
| 系统上 Shell COM 不可用（极少数精简系统，或被安全软件限制） | 日志出现 `WARN: 读不到窗口列表（Shell COM 不可用）`，一个都不重开 |
| 切换过程中路径失效（U 盘拔了、网络盘断了、目录被删了） | 那个窗口跳过，其余照常 |
| 用户手动把 `restoreExplorerWindows` 设成 `false` | 窗口直接关掉，不重开 |

如果你更希望"干脆别管我的窗口"，把 `config.json` 里 `restoreExplorerWindows` 改成 `false` 就行。那样行为就是最原始的：切完窗口没了，自己重开。

## 二次开发

转场已经拆成插件了。主流程只负责"盖住 → 干活 → 等就绪 → 揭开"，不关心遮罩长什么样。

新建 `transitions\你的名字.ps1`，定义三个函数：

| 函数 | 被调用的时机 | 要求 |
|---|---|---|
| `Cover-Begin $ctx` | 动注册表之前 | 返回时屏幕必须已被完全盖住 |
| `Cover-Pump $ctx` | 等待期间每 15ms 一次 | 泵消息 + 维持置顶，要很快返回 |
| `Cover-End $ctx` | 收尾，无论成功失败 | 撤遮罩、释放资源、把光标还回去 |

`$ctx` 是传进来的 hashtable：`Base`（项目根）、`Config`（配置表）、`Overlay`（你创建的窗体）、`State`（你自己的状态）。然后在 `config.json` 里把 `transition` 改成文件名（不带 `.ps1`）。

几个已知的坑：

- 遮罩窗体必须属于 PowerShell 进程，不能是 explorer 的子窗口，否则 explorer 重启时它会跟着消失。
- 不要指望"透明遮罩"。`fade.ps1` 用的是不透明纯色窗口。WinForms 走逐像素透明只有约 8fps（实测一帧 129ms）。想做玻璃效果，可行路线是"先截一张桌面图当背景 + 不透明全屏窗口"，把效果画在窗口内部，这样性能不受限。
- 视频转场不能做成固定长度。切换耗时随机器浮动（4–11 秒），写死会出现"还没播完就切完了"。要做成"入场 → 可停留的中间段 → 出场"，程序就绪后跳到出场段。
- 内嵌 C#（`Add-Type -TypeDefinition`）可能被 Defender 的 AMSI 拦掉，报 `ScriptContainedMaliciousContent`。主流程对这种情况有兜底，会弹框说明并取消切换。

## 用 AI 助手安装

仓库里附带一份 [AI-SETUP.md](AI-SETUP.md)，是写给 AI 助手看的执行手册。把仓库地址发给它，让它按那份文件做，它会检查环境、核对 mod、写配置、建快捷方式、跑自检。

`docs\MOD-COMBOS.md` 里有几个现成的组合可以参考，也可以自己定。哪些 AI 能做、哪些必须你手动点（比如装 mod 只能自己在 Windhawk 里点安装），那份文件里都写清楚了。

## 文件说明

```
apply-mode.ps1          主流程：改 mod、重启 explorer、就绪检测、桌面图标
toggle-mode.vbs         入口：判断方向 + 提权启动
config.json             所有可调项
logo.ico                快捷方式图标

presets/
  mod-settings.json     默认外观的 mod 参数（43 项）
transitions/
  fade.ps1              默认转场：纯色遮罩淡入淡出
tools/
  check.vbs / .ps1      环境自检（只读）
  create-shortcut.vbs   创建桌面快捷方式
  import-mod-settings.vbs / .ps1   导入 presets 里的参数
docs/
  MOD-COMBOS.md         组合目录
  SCRIPT.md             介绍视频里用的提示词

switch-log.txt          运行日志（自动生成，超过 256KB 滚一份 .1.txt）
mode.state              上一次的模式（注册表读不到时兜底）
switching.lock          并发锁，记录 PID
```

## License

MIT
