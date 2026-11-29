# 给 AI 的执行手册

> 这份文件是写给 AI 助手看的。人类读者请回 [README.md](README.md)。

---

## 你的任务

把用户机器上的这个仓库配置到「能用、且长得对」的状态，并且验证过。

**不要一上来就改文件。** 下面每一步都有先后顺序，跳过任何一步都会导致最后效果不对。

---

## 流程总览

```
1. 检查环境（只读）
2. 确认 Windhawk 装了没有 → 没有就引导用户装
3. 问用户：用作者的现成组合，还是自己定？
   ├── 4A 现成组合：装 4 个 mod → 导入作者参数 → 配置 → 验证
   └── 4B 自定义组合：问清想要什么 → 映射成 mod → 装缺少的 → 写配置 → 验证
5. 建快捷方式
6. 跑自检 + 让用户真切一次
7. 汇报
```

---

## 1. 检查环境（只读）

```powershell
# Windows 11 才支持。注意：不要信 ProductName，从 Win10 升级的机器这一项仍写着 "Windows 10"
(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').CurrentBuild   # 必须 >= 22000

# 必须是 PowerShell 5.1
$PSVersionTable.PSVersion.ToString()

# 仓库在哪
Get-Location
```

如果仓库里有 `tools\check.ps1`，直接跑它最省事——它会一次性给出全部状态，报告写到 `check-report.txt` 并自动用记事本打开：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\check.ps1
```

看报告里的 `[X]` 行（硬失败）和结论行。

**特别注意**：如果出现 `[X] 现场编译被拒绝`，说明杀毒软件拦了内存编译（AMSI），工具**完全无法工作**。唯一合法的解法是请用户把仓库目录加入杀软白名单。**不要关闭杀软、不要尝试绕过 AMSI。**

---

## 2. 确认 Windhawk

```powershell
Get-Service -Name Windhawk -ErrorAction SilentlyContinue | Select-Object Name, Status
```

| 结果 | 怎么做 |
|---|---|
| 有，`Running` | 继续下一步 |
| 有，但停了 | `Start-Service Windhawk`，再查一次 |
| 没有 | 见下面 |

**Windhawk 没装时，你装不了它**——安装程序需要交互，你不能替用户点。给用户这段话：

> 先去 <https://windhawk.net/> 下载安装 Windhawk（一路下一步就行）。
> 装完打开它，先别管里面有什么 mod，装好告诉我，我继续下一步。

等用户确认后，**用命令核实**，别信口头：

```powershell
Get-Service -Name Windhawk -ErrorAction SilentlyContinue | Select-Object Status
Get-ChildItem 'HKLM:\SOFTWARE\Windhawk\Engine\Mods' -ErrorAction SilentlyContinue |
    Select-Object -ExpandProperty PSChildName
```

---

## 3. 问用户走哪条路

**必须问，不要自己替用户决定。** 用这段：

> 现在有两种用法，你选一个：
>
> **① 用作者搭好的现成组合** —— 任务栏是悬浮圆角的玻璃样式，另一个组合是 Windows 原生样子。
>    我会让你去 Windhawk 商店装 4 个 mod，装完我把参数一次性配好。
>
> **② 你自己定两个组合** —— 比如「A：圆角+自动隐藏」「B：原生但有 Dock 动画」。
>    我帮你把想要的效果翻译成需要的 mod，缺的你装，剩下的我来配。
>
> 你要哪个？

用户选 ① → 跳到 **4A**；选 ② → 跳到 **4B**。

---

## 4A. 用作者的现成组合

### 4A.1 ⚠️ 先理解一件事

作者这套外观**不只是"装了哪几个 mod"**，还包括这四个 mod 里的**具体参数**（圆角半径、任务栏高度、玻璃主题、图标尺寸……）。

直接装完 mod，你看到的是**默认外观**，和作者的成品差很远。

所以这一步有两个动作，缺一不可：

1. 让用户装 4 个 mod
2. **导入作者保存在 `presets\mod-settings.json` 里的参数**

跳过第 2 步，用户会觉得"怎么和视频里不一样"。

### 4A.2 让用户装这 4 个 mod

把这张表给用户（他在 Windhawk 的 **Explore** 页搜索框里输右边的名字即可）：

| 搜索这个名字 | 作用 |
|---|---|
| `Windows 11 Taskbar Styler` | 任务栏外观：圆角、悬浮、间距、玻璃主题 |
| `Taskbar auto-hide when maximized` | 窗口最大化时自动隐藏任务栏 |
| `Taskbar icon size` | 任务栏高度 / 图标大小 |
| `Taskbar dock animation` | 图标悬停时的 Dock 放大动画 |

给用户的话：

> 打开 Windhawk，点顶部 **Explore**，在搜索框里依次搜这四个名字，每个都点进去按 **Install**。
> 装完不用管开关，也别改它们的设置——参数我这边会一次性写好。
> 四个都装好告诉我。

### 4A.3 核对真的装上了

```powershell
Get-ChildItem 'HKLM:\SOFTWARE\Windhawk\Engine\Mods' |
    Select-Object -ExpandProperty PSChildName
```

对照这四个 ID，缺哪个就告诉用户还差哪个：

```
windows-11-taskbar-styler
taskbar-auto-hide-when-maximized
taskbar-icon-size
taskbar-dock-animation
```

### 4A.4 导入作者的参数

让用户双击：

```
tools\import-mod-settings.vbs
```

它会自己提权（会弹一次 UAC），把 `presets\mod-settings.json` 里的 43 项参数写进四个 mod 的设置，然后在记事本里给出报告。

你也可以直接跑（需要有管理员权限）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\import-mod-settings.ps1
```

报告里每一项应该是 `[OK]`。如果某一行是 `[skip] ...还没装`，说明那个 mod 没装上，回 4A.2。

> 这些参数要等 explorer 重启才生效。先别急着重启——第 6 节会让用户切一次模式，那一步内部就会重启 explorer，顺便把外观带上来。

### 4A.5 配置

`config.json` 里的 `mods` **保持原样不要改**：

| mod ID | A 模式 | B 模式 |
|---|---|---|
| `windows-11-taskbar-styler` | 开 | 关 |
| `taskbar-auto-hide-when-maximized` | 开 | 关 |
| `taskbar-icon-size` | 开 | 关 |
| `taskbar-dock-animation` | 开 | 开 |

其它字段也都保持默认。跳到 **第 5 节**。

---

## 4B. 用户自己定组合

### 4B.1 先问清楚他想要什么

不要直接问"你要哪几个 mod"——大多数用户不知道 mod 叫什么。**问效果**：

> 说说你的两个组合分别想要什么效果？比如：
> - A：任务栏悬浮起来、变圆角、窗口最大化时自动隐藏
> - B：回到 Windows 原生样子
>
> 有具体想法就说具体，没有就描述你想要的感觉。

### 4B.2 把"效果"翻译成 mod

先看这台机器上已经装了什么：

```powershell
Get-ChildItem 'HKLM:\SOFTWARE\Windhawk\Engine\Mods' |
    Select-Object -ExpandProperty PSChildName
```

再对照效果挑 mod。几个常见效果的对应关系：

| 用户说的效果 | 大概需要 |
|---|---|
| 任务栏圆角 / 悬浮 / 透明 / 玻璃 | `windows-11-taskbar-styler` |
| 窗口最大化时自动隐藏任务栏 | `taskbar-auto-hide-when-maximized` |
| 任务栏更矮/更高、图标更大/更小 | `taskbar-icon-size` |
| 图标悬停放大（Dock 效果） | `taskbar-dock-animation` |

用户想要的效果如果没有现成 mod，去 <https://windhawk.net/mods> 搜关键词，确认 ID 后再用。

**不确定对应哪个 mod 时，把候选列给用户确认，不要猜。**

### 4B.3 缺的 mod 让用户装

和 4A.2 一样：给出名字，让用户在 Windhawk 的 Explore 页搜、装。装完用 4A.3 的命令核对。

### 4B.4 写配置

只改 `config.json` 的 `mods` 数组：

```json
"mods": [
  { "id": "windows-11-taskbar-styler",        "onA": true,  "onB": false },
  { "id": "taskbar-auto-hide-when-maximized", "onA": true,  "onB": false },
  { "id": "taskbar-icon-size",                "onA": true,  "onB": false },
  { "id": "taskbar-dock-animation",           "onA": true,  "onB": true  }
]
```

规则：

- `onA` / `onB` 是布尔值，`true` = 该模式下启用
- **只能填机器上真的装了的 ID**
- 不在数组里的 mod 不会被脚本碰，保持用户当前状态
- 用户没说某个 mod 在某模式下要不要开 → **问，不要替他决定**

### 4B.5 一条必须先讲的限制

脚本判断「准备好了没有」，是靠去 `explorer.exe` 进程里找这个 mod 的 DLL。所以：

- ✅ 改任务栏 / 桌面 / 开始菜单外观的 mod —— 注入 explorer，能用
- ❌ 只对某个特定程序生效的 mod（只改 Chrome、只改某个游戏）—— 不注入 explorer，**不能用**

放错了不会搞坏系统，但**每次切换都会多等十几秒才超时**。判断方法：切一次，看 `switch-log.txt` 里有没有

```
ready TIMEOUT after 8000ms, last: xxx=out/want-in
```

那个 `xxx` 就是放错的，从 `config.json` 里去掉。

### 4B.6 mod 自己的参数

如果用户对某个 mod 的外观有具体要求（圆角多大、任务栏多高），有两条路：

- **让用户自己在 Windhawk 里调** —— 最省事，调完不用管，脚本不会碰这些参数（脚本只改 `Disabled`，不动 `Settings`）
- 或者参考 `presets\mod-settings.json` 的格式，写一份自己的设置文件再导入

**不要去改 `presets\mod-settings.json` 本身**——那是作者的成品参数，改了就毁了 4A 那条路。

---

## 5. 建快捷方式

```powershell
cscript //nologo .\tools\create-shortcut.vbs
```

它会：桌面上生成 `TaskbarMode.lnk`、绑热键 <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>M</kbd>、指向本仓库的 `toggle-mode.vbs`、图标用 `logo.ico`。

用户如果把仓库挪了位置，这一步必须重跑。

---

## 6. 验证（必须做，不能跳）

### 6.1 配置写对了吗

再跑一次自检：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\check.ps1
```

看 `check-report.txt` 的 `[要管理的 mod]` 段，每行形如：

```
[OK]   windows-11-taskbar-styler                  A=开 B=关  当前=禁用
```

**逐行核对 `A=` 和 `B=` 是否符合用户的要求。** 这一步完全不碰系统，写错了也安全，一定要在这里核对完。

同时确认：

- `[OK] config.json 解析成功`
- `[OK] 可以现场编译 C#（AMSI 未拦截）`
- 没有 `[X]` 行

### 6.2 真实切换

**必须由用户操作，而且动手前要让他知情。** 先问：

> 接下来会强制重启 explorer.exe。你现在开着的文件夹窗口会被关掉，切换完成后会自动重新打开（滚动位置之类的还原不了）。可以现在切吗？

同意后，让用户双击桌面 `TaskbarMode` 快捷方式，或按 <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>M</kbd>。

预期：屏幕变黑约 5 秒 → 恢复 → 任务栏变成另一套样子（4A 路径下应该是悬浮圆角玻璃效果），之前开着的文件夹窗口重新出现。

再切一次应该回到原来的样子。

### 6.3 看日志

```powershell
Get-Content .\switch-log.txt -Tail 40
```

`verboseLog` 默认是 `false`，日志只有关键节点。想看细节（记下几个窗口、焦点落在谁身上），先把它改成 `true` 再切一次。

重点：

- `ready: mods OK, desktop drawn, ...` —— 就绪检测通过（默认就有）
- `TIMEOUT` —— 有问题
- `mods NOT applied, fallback to service restart` —— 走了慢路径，功能仍正常，只是慢

开 `verboseLog` 后还会有 `saved N open folder(s)` / `restored N folder window(s)` / `post-switch focus: ...`。

如果出现 `WARN: 读不到窗口列表（Shell COM 不可用）`（这行不受 verboseLog 控制），说明枚举窗口失败，窗口不会被恢复——**如实告诉用户，不要假装恢复了**。

排障完把 `verboseLog` 改回 `false`。

---

## 7. 汇报

按这个结构说，不要贴一堆日志：

1. 两个组合分别是什么（用用户能懂的话，不要只报 ID）
2. 用的是哪个转场（默认是把屏幕盖黑再揭开）
3. 怎么触发（快捷方式 / <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>M</kbd>）
4. 出问题看哪里（先 `tools\check.vbs`，再看 `switch-log.txt`）
5. 一句风险提醒：它靠重启 explorer 生效

---

## 禁止事项

- ❌ **不要修改 `apply-mode.ps1`。** 要改行为改 `config.json`；要改视觉在 `transitions\` 下新建文件。
- ❌ **不要动 mod 的 `Settings` 子键**（除了 4A.4 那次导入）。用户可能自己调过，覆盖了就是破坏他的配置。
- ❌ **不要修改 `presets\mod-settings.json`。** 那是作者的成品参数。
- ❌ **不要关闭杀毒软件、不要绕过 AMSI、不要改 UAC 设置。** 被拦就如实说，让用户加白名单。
- ❌ **不要自动重启电脑。**
- ❌ **不要在用户不知情的情况下触发切换。** 它会关掉并重新打开用户的文件夹窗口。
- ❌ **不要相信"应该装好了"。** 用注册表实际查。
- ⚠️ 改完 `config.json` 一定跑 6.1 核对，不要凭印象。

---

## 附：文件职责速查

| 文件 | 谁在用 | 能不能改 |
|---|---|---|
| `config.json` | 主流程 | ✅ 你的主要工作就是改这个 |
| `presets\mod-settings.json` | 导入工具 | ❌ 作者的成品参数 |
| `apply-mode.ps1` | 主流程 | ❌ |
| `toggle-mode.vbs` | 入口（判断方向 + 提权） | ❌ |
| `transitions\fade.ps1` | 默认转场 | ⚠️ 只在用户要换转场时参考 |
| `tools\check.ps1` | 自检 | 只读，随便跑 |
| `tools\import-mod-settings.ps1` | 导入 mod 参数 | 只跑，不要改 |
| `tools\create-shortcut.vbs` | 建快捷方式 | 只跑，不要改 |
| `switch-log.txt` | 运行日志 | 只读 |
| `switching.lock` | 并发锁 | 异常残留时可以直接删 |
