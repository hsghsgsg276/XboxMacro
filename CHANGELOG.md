# 更新记录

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
