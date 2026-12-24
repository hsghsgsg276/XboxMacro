# Xbox 宏盒子（Xbox Macro Box）

一块 **RP2350 USB-A 迷你开发板** 做成的硬件级手柄宏盒子：真实 Xbox 手柄插在板子上，板子插电脑。
按一下指定按键，板子就在你真实按键之外"叠加"按出若干技能键，各自按自己的冷却循环释放。
电脑侧只看到一只 **标准 Xbox 360 有线手柄**（VID `045E` / PID `028E`，Windows 自带 xusb22 驱动），不装任何软件、不注入进程、不模拟键盘。

```
  真手柄  ┌──────────────────────────┐   USB-C    ┌─────────┐
 ┌──────┐ │  RP2350 宏盒子            │            │  电脑    │
 │ XBOX │─┤ USB-A(PIO-USB host)      ├────────────┤ 游戏识别 │
 │ 国产  │ │  · 读真手柄原始报告        │  枚举成     │ 为原装   │
 └──────┘ │  · 叠上宏按键              │  Xbox360   │ 360 手柄 │
          │  · 归一化后转发            │  有线手柄   └─────────┘
          └──────────────────────────┘
```

## 特性

- **硬件级**：宏在板子上生成，电脑端零软件、零驱动、零脚本
- **兼容标准驱动**：设备描述符按 Xbox 360 有线手柄配置（VID `045E` / PID `028E`），由系统 xusb22 原生驱动接管，序列号由芯片唯一 ID 生成
- **双核架构**：core1 跑 PIO-USB 主机读手柄，core0 跑 USB 设备 + 宏引擎，互不阻塞
- **技能数量任意**：界面里想加几个加几个（1~20 个），每个技能独立冷却 + 独立抖动
- **数码键 + 模拟扳机**：A/B/X/Y/LB/RB/LS/RS/十字键/START/BACK，以及 LT/RT（满量程 255）
- **两种触发方式**：`toggle`（按一下开，再按一下停）/ `hold`（按住才放）
- **兼容两类手柄**：正版 Xbox 有线手柄（GIP 协议）、国产 2.4G dongle（标准 XInput）
- **单只生效 + 热切换**：代码保留多手柄槽位（最近插上的生效、拔掉回退），但当前 USB-A 单口一次只接一只；`CFG_TUH_HUB=0` 未启用集线器支持，不能同时接两只
- **界面里一键编译并烧录**：自动等你按住 BOOT 插线，检测到磁盘就拷贝固件并重启

## 硬件

| 项目 | 说明 |
| --- | --- |
| 开发板 | SeenGreat / 通用 **RP2350 USB MINI**（Type-C + USB-A 双口，¥30 左右） |
| 手柄口 | 板子的 **USB-A 母口**，走 PIO-USB：D+ = GPIO12，D- = GPIO13，5V 取 VSYS |
| 电脑口 | 板子的 **Type-C**，RP2350A 原生 USB |
| 指示灯 | 板载 WS2812 在 GPIO16 |
| BOOT | 板载 BOOT 键，按住再插 USB 进入 BOOTSEL（出现 `RP2350` 磁盘） |

线材要求：Type-C 线必须能传数据（只充电的线不行）。手柄插 USB-A 时板子由电脑供电，不需要额外电源。

## 下载即用（无需安装工具链）

从 GitHub 下载/克隆本仓库后，解压到任意路径（中文路径也可以）：

1. 双击 **`flash.bat`**，按住板子 **BOOT** 键把 USB-C 插到电脑，脚本会自动找到 `RP2350` 盘并写入仓库自带的预编译固件（`prebuilt\xbox_macro.uf2`），板子重启即可使用；
2. 双击 **`checkpad.bat`** 可以实时查看按键与扳机数值；
3. 只有想改技能表/触发键并重新编译时，才需要运行一次 `scripts\setup-toolchain.ps1`（约 1.4 GB），然后双击 `XboxMacro.bat` 或 `build.bat`。

仓库只包含源码、脚本、文档和约 115 KB 的预编译固件（`prebuilt\xbox_macro.uf2`），不包含 `tools\` 工具链和 `firmware\build\` 构建产物。

> 预编译固件使用 `config\skills.txt` 里的默认技能。修改技能后点“编译并烧录”会生成并烧入新的 `firmware\build\xbox_macro.uf2`；`flash.bat` 会优先烧本地编译结果，没有编译结果时回退到 `prebuilt\`。

## 环境要求（换电脑照这个看）

| 项目 | 要求 | 说明 |
| --- | --- | --- |
| 系统 | Windows 10 / 11（64 位） | 只用系统自带的 PowerShell 5.1 |
| Python | **不需要** | 配置生成、UF2 打包已经全部用 PowerShell 重写 |
| 路径 | 任意路径（支持中文/空格） | 中文/空格路径会自动在 `%LOCALAPPDATA%\XboxMacro（用户名含中文时为 %PUBLIC%\XboxMacro）` 建纯英文目录联接 + GCC 桥接，不需要手动移目录 |
| 磁盘 | 约 1.5 GB + 约 105 MB | `tools\` 工具链占大头；中文路径首次编译会复制约 105 MB GCC 可执行文件到桥接目录 |

**换电脑 / 换目录怎么用**：整个 `XboxMacro` 文件夹拷过去就行（含 `tools\`），脚本里所有路径都是从自身位置推的，
没有任何写死的盘符、用户名或绝对路径。只有三种情况需要额外处理：

1. 拷贝时**漏了 `tools\`** → 跑一次 `scripts\setup-toolchain.ps1` 重新拉工具链；
2. 从 Git 克隆的仓库（`tools\` 被 `.gitignore` 排除）→ 同样跑一次 `setup-toolchain.ps1`；
3. 目标机是 ARM 版 Windows / 32 位系统 → 工具链是 x64 的，跑不了。

## 快速开始

### 1. 装工具链（只需要一次，约 1.4 GB，全是绿色解压版）

```powershell
powershell -ExecutionPolicy Bypass -File scripts\setup-toolchain.ps1
```

国内网络自动走 `ghfast.top` 镜像。工具全部落在 `tools\`，不写注册表、不改 PATH。

### 2. 编译

双击 **`build.bat`**，或者命令行：

```bat
build.bat
```

产物：`firmware\build\xbox_macro.uf2`

### 3. 烧录

- 图形化：双击 **`XboxMacro.bat`** → 「编译并烧录」→ 按住板子 BOOT 插 USB → 脚本自己找到盘、拷贝、重启
- 命令行：`flash.bat`（同样会自动等 BOOT 盘，最多 60 秒）

### 4. 接手柄

板子 Type-C 插电脑，手柄插板子 USB-A。Windows 设备管理器会出现
`XBOX 360 手柄`（`USB\VID_045E&PID_028E`，驱动 xusb22），XInput 槽 0 可用。
双击 **`checkpad.bat`** 可以实时看按键与扳机数值。

## 设置界面

双击 **`XboxMacro.bat`**：

![设置界面](docs/screenshot.png)

- 顶部状态灯：手柄在线 / 未连接，实时显示按下哪些键、LT/RT 数值
- 触发设置：触发键、`toggle`/`hold`、单次按下时长、技能间隔
- 技能表：**`+ 添加技能`** 随便加，`✕` 删掉，每行 = 名称 / 按键 / 冷却 / 抖动
- 底部：`保存配置`、`编译固件`、`编译并烧录`、`打开项目目录`，下方是编译日志

`保存配置` 只写 `config\skills.txt`；要让改动生效必须编译并烧录（宏表是编译期生成的常量数组，运行期零开销）。

## 配置文件

`config\skills.txt`（界面会读写这个文件，也可以手改）：

```
TRIGGER = DPAD_LEFT
MODE    = toggle
GAP_MS  = 40
HOLD_MS = 60

SKILL 技能1 Y  8000  120
SKILL 技能2 B  12000 150
SKILL 技能3 X  6000  80
```

- `TRIGGER`：触发键，可选 `A B X Y LB RB LT RT DPAD_UP DPAD_DOWN DPAD_LEFT DPAD_RIGHT LS RS START BACK`
- `MODE`：`toggle` 或 `hold`
- `GAP_MS`：两个技能之间的最小间隔
- `HOLD_MS`：每个技能按下保持多久（蓄力类技能调大，200~400ms）
- `SKILL 名称 按键 冷却毫秒 抖动±毫秒`：**行数不限**，每行一个技能，冷却从"这个技能真正按下那一刻"开始算
- `LS`/`RS` 是摇杆按下（L3/R3），不是扳机；扳机写 `LT`/`RT`

宏按键与真实按键是"或"关系：你按着 A 的时候宏也按 A，电脑只会看到 A 按着，不会打架。

## 目录结构

```
XboxMacro/
├─ XboxMacro.bat          启动设置界面（入口）
├─ build.bat              一键编译
├─ flash.bat              烧录（自动等 BOOTSEL）
├─ checkpad.bat           手柄按键实时检测
├─ VERSION / CHANGELOG.md / LICENSE / README.md / .gitignore / .gitattributes
├─ config/
│  ├─ skills.txt          技能配置（界面读写）
│  └─ flash_count.txt     本机烧录次数（git 忽略）
├─ prebuilt/              预编译固件（下载后 flash.bat 直接烧录，无需工具链）
│  └─ xbox_macro.uf2
├─ firmware/              正式固件
│  ├─ CMakeLists.txt
│  └─ src/
│     ├─ main.c           双核调度 + 多手柄管理 + 转发
│     ├─ macro.c/.h       宏引擎（冷却、抖动、扳机）
│     ├─ macro_config.h   由 skills.txt 自动生成，勿手改
│     ├─ usb_descriptors.c  Xbox 360 有线手柄描述符
│     └─ tusb_config.h    TinyUSB 配置
├─ scripts/
│  ├─ gui.ps1             设置界面
│  ├─ gen_config.ps1      skills.txt → macro_config.h
│  ├─ bin2uf2.ps1         bin → uf2（不需要 picotool）
│  ├─ common.ps1          公共函数（盘符探测、写盘重试）
│  ├─ find-bootsel.ps1    找 BOOTSEL 盘，flash.bat 用
│  ├─ setup-toolchain.ps1 下载绿色工具链
│  ├─ checkpad.ps1        手柄检测
│  ├─ check_cache.ps1     跨目录/中文路径构建缓存自愈
│  └─ prepare-ascii-env.ps1 中文/空格路径 → 纯英文目录联接 + GCC 桥接
├─ docs/                  架构说明、界面截图、使用说明
└─ tools/                 绿色工具链（git 忽略，约 1.4 GB，由 setup-toolchain.ps1 安装）
```

## 克隆与贡献

`tools\` 里有 1.4 GB 的工具链，已经在 `.gitignore` 里排除，仓库只有源码、脚本、文档和 `prebuilt\` 预编译固件。

本目录默认不带 `.git` 元数据。首次上传到 GitHub 时用电脑上已安装的 Git 执行：

```bat
git init
git add -A
git commit -m "Xbox 宏盒子 1.4.0"
git remote add origin https://github.com/<你的用户名>/<仓库名>.git
git push -u origin main
```

`.gitignore` 会自动排除 `tools\`、构建产物、抓包日志和本机运行文件。

克隆后只需一次：

```powershell
powershell -ExecutionPolicy Bypass -File scripts\setup-toolchain.ps1
```

然后把整个 `XboxMacro` 文件夹放到任意本地路径（中文/空格路径也可以），双击 `build.bat` 即可编译。
README 与 `config\skills.txt` 是主要的配置入口；`firmware\src\macro_config.h` 为生成物，请勿手工修改。

提交前建议确认：

```bat
build.bat
```

关于接口、数据格式与接手开发说明，见 [CONTRIBUTING.md](CONTRIBUTING.md) 与 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)。

## 常见问题

**电脑/游戏会识别出这是自制板子吗？**
大多数游戏通过 Windows XInput（xusb22）读取手柄，看到的按键、扳机、摇杆与 360 有线手柄一致，
没有软件注入、虚拟驱动或模拟键盘，所以普通游戏通常不会把它当成异常设备。但**不能保证任何游戏或反作弊都识别不出**：

- 抓取完整 USB 描述符仍可看到差异：本机只有 1 个接口 / 49 字节配置描述符（正版 360 有线手柄含音频等接口，约 4 个接口 / 153 字节）。我们已用芯片唯一 ID 生成序列号、IN 端点按 4ms 心跳上报以尽量贴近正版，但这些差异仍可能被专门的检测工具读到；
- 宏按键是板子按定时序列生成的，游戏端只能看到"手柄输入"，但固定循环、机械节奏等行为特征仍可能在行为分析中被发现；
- 使用硬件宏可能违反部分游戏的用户协议或反作弊规则。请只用于单机、无障碍辅助或个人研究，不要在竞技/联机游戏中作弊，使用风险自负。

**板子的盘符不是 E: 怎么办？**
不用管。所有脚本都不写死盘符：从 `D:` 到 `Z:` 逐个检查根目录的 `INFO_UF2.TXT`，
再用文件内容里的 `Model: Raspberry Pi RP2350` / 卷标 `RP2350` 确认是这块板子（避免认错成别的 U 盘）。
同时插了多块板子时优先选卷标为 `RP2350` 的那块。这块逻辑统一在 `scripts/common.ps1`，
界面、`flash.bat`、`find-bootsel.ps1` 都用同一份，不会各写一套。

**为什么这个文件夹拷到别的电脑也能用？**
脚本全部用 `%~dp0` / `$PSScriptRoot` 定位自己所在的目录，工具链在 `tools\` 里且自带 `cmake/ninja/gcc`，
不需要装 Python、不需要改环境变量、不写注册表。唯一的外部依赖是 Windows 自带的 PowerShell 5.1。

**手柄插上没反应？**
先 `checkpad.bat` 看有没有 XInput 设备；有设备没按键 → 检查是不是插在板子的 USB-A 口、手柄是否被板子供电（灯亮）；
换了国产 dongle 请等 3 秒再按键。板子本身枚举异常时，确认 USB-C 是数据线且板子已进入 BOOTSEL，重新执行 `flash.bat` 烧录 `prebuilt\xbox_macro.uf2`。

**整个文件夹搬到别的电脑 / 换个盘，编译就报找不到 crt0.o？**
`firmware\build\CMakeCache.txt` 里存的是绝对路径（本机 `C:/Users/...`）。`build.bat` 现在会先跑
`scripts\check_cache.ps1` 比对缓存记录的目录和当前目录，不一致就自动清掉 CMakeCache / CMakeFiles /
build.ninja 重新配置，不需要手工删 build 目录。脚本本身（bat / ps1）全部用 `%~dp0` / `$PSScriptRoot`，没有任何写死路径。

**背键（M1/M2）能不能当触发键 / 技能键？**
XInput 协议里手柄只有 16 个按钮位，**没有第 17、18 个位置**——Xbox 精英手柄的 P1~P4 也不是新键，
而是手柄固件把它们映射成已有键（默认 A/B/X/Y，可在 Xbox 配件 App 里改）。所以背键要能用，
前提是它在手柄侧已经上报成某个标准键。先看界面右上角 `BTN 0x0000` 与日志里的「检测到按键 X（0xXXXX）」，
按一下背键就知道它映射成了谁。

知道之后有两种用法：
1. **直接当普通键用**：触发键下拉、或技能表「按键」列选它即可，电脑侧游戏也会收到这个键。
2. **独占成"宏专用键"**（推荐，游戏里不会误触发）：在 `config\skills.txt` 里加一行
   `MUTE = RB,RS`，这些键只给宏引擎当触发/技能用，**不会从手柄输出里发给电脑**，
   相当于凭空多出两个只有宏盒子认识的键。多个键用逗号分隔，可写任意多个。

**改了技能不生效？**
只点了「保存配置」。宏表是编译期常量，需要「编译并烧录」。

**编译报 `cannot find -lgcc` / `-lc`，或 `0xE06D7363`？**
旧版本在中文路径下会出现这个问题；1.4.0 起 `build.bat` 会自动在 `%LOCALAPPDATA%\XboxMacro（用户名含中文时为 %PUBLIC%\XboxMacro）` 建立纯英文目录联接与 GCC 桥接，无需把项目移到英文路径。
如果仍然报错：先删除 `%LOCALAPPDATA%\XboxMacro（用户名含中文时为 %PUBLIC%\XboxMacro）` 下的缓存重试；确认 `tools\` 工具链是完整解压的（可重跑 `scripts\setup-toolchain.ps1`）。

**一直往里写固件，会不会把板子写坏？**
几乎不会。RP2350 板载的是 QSPI NOR Flash（4 KB 一个擦除块，标称每块约 10 万次擦写）。
固件约 58 KB，一次烧录会擦写约 15 个块，所以整块板子大约能承受 10 万次烧录。
按每天调 20 次算 ≈ 13 年；平时只在改技能表时才写，实际根本用不到这个量级。
界面每次烧录会在 `config\flash_count.txt` 累加，日志里显示「这块板子已写入 N 次」，方便你心里有数。

**能接 Xbox 官方 2.4G 无线适配器吗？**
不行。微软的无线 GIP 是私有加密协议，适配器需要专有驱动握手；可行替代是 8BitDo Wireless USB Adapter 2
之类把 Xbox 蓝牙手柄转成 XInput 有线输出再插板子，或用国产 2.4G dongle（已验证可直接用）。

## 免责声明

仅供个人单机游戏、无障碍辅助与学习嵌入式 USB 使用。请遵守所玩游戏的用户协议与平台规则，
不要用于竞技游戏作弊。使用风险自负。

## 第三方依赖与许可

工具链与库由 `scripts\setup-toolchain.ps1` 下载到 `tools\`（不随仓库分发）：

| 组件 | 版本 | 许可 | 用途 |
| --- | --- | --- | --- |
| Raspberry Pi Pico SDK | 2.1.1 | BSD-3-Clause | RP2350 底层 SDK |
| TinyUSB | `86ad6e5` | MIT | USB device/host 协议栈 |
| Pico-PIO-USB | 0.7.3 | MIT | USB-A 口 PIO-USB 主机 |
| tusb_xinput | `master` | MIT | Xbox 手柄主机侧类驱动 |
| Ninja / CMake / Arm GCC | 1.12.1 / 3.31.5 / 13.3.1 | 各自上游许可 | 交叉编译工具链 |

## 许可

本项目代码采用 MIT，见 [LICENSE](LICENSE)。
