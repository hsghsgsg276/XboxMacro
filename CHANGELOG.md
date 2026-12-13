# 更新记录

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
