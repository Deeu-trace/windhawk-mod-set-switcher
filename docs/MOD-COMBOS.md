# 组合目录

这个工具本身不限定你用哪几个 Windhawk mod。它只做一件事：**在两套开关状态之间来回切**。

所以「组合」= 一组 mod 的开关 + 是否隐藏桌面图标。

---

## 已经验证过的四个 mod

这四个是本仓库默认组合用到的，ID 确定，可以直接抄：

| mod ID | Windhawk 里的名字 | 作用 |
|---|---|---|
| `windows-11-taskbar-styler` | Windows 11 Taskbar Styler | 任务栏外观：圆角、悬浮、间距、颜色 |
| `taskbar-auto-hide-when-maximized` | Taskbar auto-hide when maximized | 窗口最大化时自动隐藏任务栏 |
| `taskbar-icon-size` | Taskbar icon size | 任务栏高度 / 图标大小 |
| `taskbar-dock-animation` | Taskbar dock animation | 图标悬停时的 Dock 放大动画 |

> 只装其中几个也能用，脚本不会碰没写在 `config.json` 里的 mod。

---

## 几个现成的组合

下面这些名字你可以直接对着 AI 说。

> ⚠️ **「悬浮圆角」这套不只是装 mod。**
> 作者在那几个 mod 里还调了参数——圆角半径 43、任务栏抬高 44px、高度 126、玻璃主题 LiquidGlass2、系统托盘折叠。
> 光装 mod 你会得到**默认外观**，和演示视频里不一样。
>
> 这些参数存在 `presets\mod-settings.json`，用 `tools\import-mod-settings.vbs` 一次性导入。
> 走 AI 流程的话它会自动帮你做这一步。

### 「悬浮圆角」

任务栏变成悬浮在屏幕底部的一条圆角玻璃，窗口最大化时自动让位。

```
windows-11-taskbar-styler        开
taskbar-auto-hide-when-maximized 开
taskbar-icon-size                开
taskbar-dock-animation           开
桌面图标                          隐藏
```

### 「原生」

回到 Windows 默认的任务栏，所有改动全部关掉，只留 Dock 动画。

```
windows-11-taskbar-styler        关
taskbar-auto-hide-when-maximized 关
taskbar-icon-size                关
taskbar-dock-animation           开
桌面图标                          显示
```

### 「悬浮圆角 · 保留图标」

跟「悬浮圆角」一样，但桌面图标不隐藏。适合桌面放文件的人。

```
windows-11-taskbar-styler        开
taskbar-auto-hide-when-maximized 开
taskbar-icon-size                开
taskbar-dock-animation           开
桌面图标                          显示
```

### 「极简」

只要悬浮外观和 Dock 动画，不要自动隐藏（有些人的窗口不常最大化，自动隐藏反而碍事）。

```
windows-11-taskbar-styler        开
taskbar-auto-hide-when-maximized 关
taskbar-icon-size                关
taskbar-dock-animation           开
桌面图标                          隐藏
```

### 「只有 Dock 动画」

其他全部原生，只保留图标放大的手感。

```
windows-11-taskbar-styler        关
taskbar-auto-hide-when-maximized 关
taskbar-icon-size                关
taskbar-dock-animation           开
桌面图标                          显示
```

---

## 用自己的 mod 搭组合

这个工具能管的 mod 不限于上面四个——**只要 Windhawk 里装了，并且它是注入到 `explorer.exe` 的那一类，都能管**。

### 一条必须先知道的限制

脚本判断「准备好了没有」，靠的是去 `explorer.exe` 的进程里找这个 mod 的 DLL。所以：

- ✅ 改任务栏、桌面、开始菜单外观的 mod —— 都注入 explorer，能用
- ❌ 只对某个特定程序生效的 mod（比如只改 Chrome、只改某个游戏）—— 不会注入 explorer，**不能用**

放错了不会搞坏系统，但**每次切换都会多等十几秒才超时**。判断方法：切一次，看 `switch-log.txt`，如果出现

```
ready TIMEOUT after 8000ms, last: xxx=out/want-in
```

那个 `xxx` 就是放错了的，从 `config.json` 里去掉即可。

### 第一步：查出本机所有 mod 的 ID

在 PowerShell 里跑：

```powershell
Get-ChildItem 'HKLM:\SOFTWARE\Windhawk\Engine\Mods' |
    Select-Object -ExpandProperty PSChildName
```

列出来的每一行就是一个 mod ID，可以直接写进 `config.json`。

### 第二步：想清楚两套组合各要开哪些

一个 mod 在每个组合里只有两种状态：开、关。想不出来的话就问自己：

> 「切成这套的时候，这个 mod 应该起作用吗？」

### 第三步：交给 AI

把下面这段复制给 AI，把方括号里的内容换成你自己的：

```
仓库地址：<你的仓库 URL>

请按 AI-SETUP.md 帮我装好这个工具，然后：

我的组合 A 叫「<名字>」，要开启这些 mod：
  <Windhawk 里看到的 mod 名字，一行一个>

我的组合 B 叫「<名字>」，要开启这些 mod：
  <一行一个>

两套都没提到的 mod，一律关掉。
桌面图标：A <隐藏/显示>，B <隐藏/显示>。
```

AI 会自己去查本机实际的 mod ID，然后把 `config.json` 写好，并跑自检让你核对。

---

## 关于「组合名字」

名字只是给你和 AI 沟通用的，工具本身不认名字——它认的是 `config.json` 里每个 mod 的 `onA` / `onB`。

所以你完全可以不按上面的名字来，叫「白天」「晚上」「工作」「游戏」都行，只要说清楚每个组合要开哪些 mod。

---

## 一个建议

**别一次加太多 mod。** 每多一个 mod，切换时要等它就绪的东西就多一个，时间会变长。四个 mod 大约 5 秒；如果你加到十个，可能就要 7~8 秒。

如果某个 mod 改完之后需要重启 explorer 才生效（绝大多数都是），它就会计入等待时间；如果它不需要重启就能生效，那它其实没必要放进这个工具里。
