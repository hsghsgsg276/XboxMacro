# 更新记录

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
