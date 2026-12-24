# 更新记录

## 1.4.1

- **修复时钟回拨后“无法创建固件 / 界面误报编译成功”**：
  - `scripts/check_cache.ps1` 清理构建缓存改为直接操作**真实路径**（中文路径编译用的 `proj-<hash>` 目录联接会先解析到项目真实目录），用 .NET 删除 + `cmd rd` 兜底，并校验 `CMakeCache.txt` / `build.ninja` 确实已清掉。此前经目录联接递归删除会报“目录不是空的”或静默失败，留下旧缓存与旧 `build.ninja`，在“系统时钟被回拨、源文件时间在未来”的场景下 ninja 会反复重跑 CMake（`still dirty after 100 tries`），表现为编译卡死或失败
  - 缓存清理确实失败时返回非零退出码并提示占用程序，`build.bat` 立即停止，不再带着旧缓存继续编译
  - `scripts/gui.ps1` 不再用“UF2 修改时间 >= 开始编译时间”判定编译成功（时钟回拨时旧 UF2 的时间戳在“未来”，会被误判成刚生成并继续烧录旧固件），改为记录编译前的 UF2 时间戳、确认其被这次编译真正重写；启动编译进程后先缓存 `Handle`，稳定拿到退出码
  - `scripts/prepare-ascii-env.ps1` 重建目录联接与 GCC 桥接时只删除联接本身（`Directory.Delete(link, false)`），绝不递归进目标目录；`find-bootsel.ps1`、`prepare-ascii-env.ps1` 统一为 CRLF

## 1.4.0

- **固件稳定性**：
  - 主循环按 1ms 节流上报（与真 360 有线手柄周期一致），不再每个 CPU 空转周期都调用 `xinput_send`
  - 跨核手柄状态增加二次确认读取，避免 core1 更新途中被 core0 读到半更新值
  - 手柄拔插时清零 `hold_until` / `gap_until`，重插后不会残留旧节流的空窗；未挂载的槽位不再接收报告回调
  - IN 端点传输失败时不清掉待发缓存，避免偶发失败丢包；`xinput_init` 同时清空待发缓冲
  - 删除从未被调用的 `xinput_task` 空函数与失效注释
  - 项目源码启用 `-Wall -Wextra` 编译告警（第三方库保持原配置）
  - 设备序列号改为由 RP2350 芯片唯一 ID 生成（7 位十六进制），不再所有板子共用固定 `0800C93`
  - IN 端点 `bInterval` 改为 4ms，与正版 Xbox 360 有线手柄的心跳一致
- **构建与工具链**：
  - 修复 `scripts/setup-toolchain.ps1` 中已失效的 Pico-PIO-USB 仓库地址（改为 `sekigon-gonnoc/Pico-PIO-USB` v0.7.3 标签），并校验下载文件 ZIP 魔数，避免把 404 页面当成压缩包
  - `scripts/check_cache.ps1` 只允许清理项目内的 `firmware\build`，路径比较忽略大小写与末尾斜杠；移除无意义的 `placeholder` 空分支
  - `scripts/gen_config.ps1` 增加数值范围、技能数量和语法完整性校验，配置项写错时明确报错而不是静默忽略
  - 清理无用代码：删除未被调用的 `xinput_ready()`、`macro_active()`，去掉未使用的头文件引用与编译定义，并把 `XI_EP_OUT` 默认值改为与端点描述符一致的 `0x02`
  - `.gitignore` 排除 `*.part` 等运行产物
  - **支持中文/空格项目路径**：新增 `scripts/prepare-ascii-env.ps1`，中文/空格路径会自动在
    `%LOCALAPPDATA%\XboxMacro（用户名含中文时为 %PUBLIC%\XboxMacro）` 建立纯英文项目目录联接（不复制项目文件）与 GCC 纯英文前缀（仅复制约 105 MB 可执行文件），
    `build.bat` 全程使用 `PROJ_ROOT` / `GCC_ROOT` 调 CMake、Ninja、GCC；纯英文路径则直接沿用原路径、不产生额外开销。
    `check_path.ps1` 不再拦截中文路径，只保留提示；`gui.ps1` 也移除了“必须移到英文路径”的限制。
    实测在含中文的本地路径下执行 `build.bat` 可完整编译并生成 `firmware\build\xbox_macro.uf2`。
- **文档**：补齐配置文件 `MUTE` 说明、第三方依赖清单与许可；修正 README 中“本机已初始化好仓库”等对公开仓库不友好的措辞
  - **下载即用**：仓库新增 `prebuilt\xbox_macro.uf2`（约 115 KB），`flash.bat` 在本地没有编译结果时自动烧录预编译固件，下载仓库后无需工具链即可使用
  - **精简目录**：删除 `打包便携版.bat`、`scripts\make-package.ps1`、`Git命令行.bat`、便携 Git（`tools\git`）、下载缓存（`tools\_dl`）、诊断固件相关文件（`firmware_diag\`、`prebuilt\xbox_diag.uf2`、`scripts\capture.ps1`）、`.github\` CI、构建产物与抓包日志；本目录只保留源码、脚本、文档和预编译固件
  - 删除不参与编译的 `docs\ref_*` 参考资料；README 补充“下载即用”说明，并如实说明 USB 描述符/行为层面仍存在的可检测差异与风险

## 1.3.6

- **新增「独占键」MUTE**：`config\skills.txt` 写 `MUTE = RB,RS`，这些键仍然可以被宏引擎读到（当触发键或技能键），
  但**不再出现在发给电脑的手柄报告里**，等于多出几个"只有宏盒子认识"的键，游戏里不会误触发
  （XInput 只有 16 个按钮位，这是在不破坏"原装 360 手柄"伪装的前提下唯一能扩键的办法）
- 界面的「保存配置」会原样保留 `MUTE` 行，不会被覆盖掉
- 固件体积 58232 → 58272 字节（+40，多了一个掩码判断）
## 1.3.5

- **认出扩展键（M1/M2 这类背键）**：右上角状态增加原始按键位 `BTN 0x0000`，
  按任意键时日志会打一行「检测到按键 RB（0x0200）」，直接告诉你这颗背键在电脑侧映射成了哪个标准键；
  映射到 A/B/X/Y/LB/RB/LS/RS/LT/RT/十字/START/BACK 中任意一个，就能直接用在触发键或技能表里
## 1.3.4

- **中文路径直接拦死**：新增 `scripts\check_path.ps1`，`build.bat` 和界面在编译前先检查项目路径，
  含中文/全角字符立刻提示「把整个文件夹移到纯英文路径（如 D:\XboxMacro）」，不再让 cmake 崩或写出乱码缓存
- **乱码缓存自动识别**：`check_cache.ps1` 加强——缓存目录和当前目录不一致、或缓存里出现非 ASCII 字符
  （说明它是在中文目录下生成的），一律删掉整个 `firmware\build` 重新配置；此前只在目录名不同时才清理，
  从中文目录搬回来会一直报 `CMakeCache.txt directory ... is different`
- **编译超时兜底**：界面里编译超过 10 分钟仍未退出，自动 `taskkill` 整棵进程树并提示再点一次，
  不再出现「一直卡在编译中」
## 1.3.3

- **换目录/换电脑自动重建构建缓存**：新增 `scripts\check_cache.ps1`，`build.bat` 在配置前先比对 `CMakeCache.txt` 里记录的构建目录与当前实际目录，不一致就清掉 `CMakeCache.txt` / `CMakeFiles` / `build.ninja` 重新配置。此前把整个文件夹（含 `firmware\build`）拷到别的电脑会链接失败，报错信息是找不到 `crt0.o` / `crti.o`。
- **新增「打包便携版」**：`scripts\make-package.ps1` + 根目录 `打包便携版.bat`。一条命令产出 zip，会自动跳过 `tools\git`、`.git`、`build`、`docs\diag`、`flash_count.txt` 和本机 CMakeCache，保留完整离线工具链（cmake / ninja / gcc / pico-sdk），对方解压到纯英文路径即可编译烧录
- **修日志里刷屏的红色报错**：盘符扫描原来对不存在的盘（如软驱位 `B:`）调用 `Join-Path` / `Test-Path`，
  PS 5.1 会抛 `DriveNotFoundException` / `ParameterArgumentValidationErrorNullNotAllowed`，每 600ms 刷一屏。
  现在改成先用 `[System.IO.Directory]::Exists` 静默判断，盘符不存在直接跳过，全程零错误输出
- 扫描顺序改为 `D:`~`Z:` 再补 `A:`/`B:`，常见 U 盘盘符优先，扫到就返回
## 1.3.2

- **界面细节**：「触发设置」标题与下面「触发键 / 触发方式」行拉开间距，不再压到控件边框
- **烧录提示不再卡住**：验证手柄改成「截止时间」判断，板子早就重启好、手柄已上线时会立刻显示
  「烧录完成，固件已生效」，不会再一直挂着「板子重启中…」
- **写入次数统计**：每次烧录在 `config/flash_count.txt` 累加，日志显示「这块板子已写入 N 次」，
  方便判断 Flash 磨损（RP2350 板载 QSPI NOR 擦写寿命约 10 万次）
- **源码去重**：`scripts/gui.ps1` 此前被误插入一段重复副本（导致同一个脚本里有两套界面定义），
  已重写为单份 711 行干净脚本，逻辑与原版一致

## 1.3.1

- **修「写入失败」误报**：拷贝过程中 BOOTSEL 盘消失（板子已经收下固件并在重启）不再判为失败，
  日志改为「写入时 X: 盘已消失（板子正在重启），固件已经进去了」
- **烧录后自动验证**：板子重启后自动等电脑重新枚举手柄（最多 10 秒），
  成功会打「电脑已重新认出手柄，固件生效」，失败会给出三条排查动作，不再默默显示「未连接」
- **状态灯防闪**：连续 1.2 秒取不到手柄才显示「手柄未连接」，烧录重启的短暂空档不再闪红
- 清除界面里的调试输出（每次点击写临时文件）

## 1.3.0

- **去掉 Python 依赖**：`gen_config` / `bin2uf2` 改用 PowerShell 重写（`scripts/gen_config.ps1`、`scripts/bin2uf2.ps1`），
  生成的 `macro_config.h` 与 UF2 与 Python 版逐字节一致；换电脑只要有 PowerShell 5.1 就能编译
- **盘符不写死**：新增 `scripts/common.ps1`，从 `D:` 扫到 `Z:` 找根目录 `INFO_UF2.TXT`，
  再用文件内容（`Model: Raspberry Pi RP2350`）和卷标 `RP2350` 双重确认；多板同时插时优先卷标匹配的那块。
  界面、`flash.bat`、`find-bootsel.ps1` 共用这一份逻辑
- **写盘更稳**：BOOTSEL 盘刚挂载时目录未就绪，写入改成最多 6 次重试（此前会报"找不到路径的一部分"）
- **日志面板放大**：从 44 逻辑像素加到 222，一屏能看十几行；窗口高度 720 → 880，新增「清空日志」按钮
- **编译结果判定加固**：`WaitForExit` 取退出码失败时，改用「UF2 是否刚生成」兜底，
  不再出现"编译成功却提示编译失败（返回码 ）"
- **界面文案/排版修正**：「编译与烧录」标题不再压住按钮，`打开项目目录` 不再被裁字
- **目录整理**：删掉重复的 `docs/README.md` 与 Python 版旧脚本，抓包日志归档到 `docs/diag/`

## 1.2.0

- **界面重做**：深色扁平风格，顶部手柄状态灯与实时按键/扳机数值，编译日志面板
- **技能数量可自定义**：界面里 `+ 添加技能` / `✕` 删除，1~20 个；配置文件行数不再固定
- **一键编译并烧录**：编译成功后自动轮询 BOOTSEL 盘（最多 60 秒），检测到即写入并等待板子重启
- **项目化整理**：根目录只留入口脚本，脚本集中到 `scripts/`，补 `README`/`LICENSE`/`CHANGELOG`/`.gitignore`/`VERSION`
- 新增 `scripts/setup-toolchain.ps1`，克隆者一条命令拉齐绿色工具链
- 移除旧的 `1_build`/`2_check_pad`/`3_flash`/`4_settings`/`5_diag_flash`/`6_restore_macro` 六个入口，功能合并为 `build.bat`/`flash.bat`/`checkpad.bat`/`XboxMacro.bat`

## 1.1.0

- 支持 LT/RT 模拟扳机作为技能键（满量程 255）
- 修复扳机技能不释放的问题（此前宏只叠加数码键位）
- 双核结构定型：core1 PIO-USB host，core0 USB 设备 + 宏引擎
- 手柄热切换：多只手柄时只有最近插上的生效，拔掉自动回退；无手柄时强制关宏

## 1.0.0

- 首个可用版本：RP2350 枚举为原装 Xbox 360 有线手柄（VID 045E / PID 028E）
- PIO-USB 主机读正版 Xbox 手柄（GIP）与国产 2.4G dongle（XInput）
- 触发键 toggle/hold，多技能独立冷却 + 抖动
