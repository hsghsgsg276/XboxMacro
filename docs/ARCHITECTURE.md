# 架构与接手开发说明

本文面向后续维护者与 AI 辅助开发：只读本文 + 源码即可定位修改点。

## 1. 系统边界

```
真手柄 --(USB-A / PIO-USB host, core1)--> RP2350 --(USB-C / 原生 USB device, core0)--> 电脑
                                             ^
                                       宏引擎（core0）
```

- **core1**：`main.c:core1_main` 初始化 `tuh_init(1)` 与 PIO-USB（D+ GPIO12、D- GPIO13），循环调用 `tuh_task()`。
  只解析手柄报告，不触碰 USB device 状态。
- **core0**：`main.c:main` 运行 `tud_task()`、宏引擎，并按 1ms 周期把最终状态交给 `xinput_send()`。

## 2. 数据流与关键文件

| 文件 | 职责 | 关键接口 |
| --- | --- | --- |
| `firmware/src/main.c` | 双核调度、多手柄槽位管理、输出节流 | `tuh_xinput_mount_cb`、`tuh_xinput_report_received_cb`、`read_pad` |
| `firmware/src/macro.c` | 触发判定、toggle/hold、技能冷却与抖动、MUTE 掩码 | `macro_init`、`macro_process`、`macro_stop` |
| `firmware/src/macro_config.h` | **生成物**，由 `config/skills.txt` 生成 | `MACRO_TRIGGER_*`、`MACRO_SKILLS[]`、`MACRO_MUTE_MASK` |
| `firmware/src/xinput_device.c` | TinyUSB 自定义类驱动，20 字节 XInput 报告与震动转发 | `xinput_send`、`xinput_rumble_cb` |
| `firmware/src/usb_descriptors.c` | VID `045E` / PID `028E`、17 字节 Xbox Gamepad 描述符 | `tud_descriptor_*_cb` |
| `firmware/src/tusb_config.h` | 双角色配置：rhport0=device，rhport1=host | 编译期常量 |
| `scripts/gen_config.ps1` | `skills.txt` → `macro_config.h` | `-Config` / `-OutFile` |
| `scripts/bin2uf2.ps1` | `.bin` → RP2350 UF2（family `E48BFF59`） | `-In` / `-Out` |
| `scripts/common.ps1` | BOOTSEL 盘探测与写盘重试 | `Get-Rp2350Drive`、`Copy-FirmwareToDrive` |
| `scripts/gui.ps1` | PowerShell WinForms 设置界面 | 读写 `config/skills.txt`，调用 `build.bat` |

### 手柄槽位约定

`pads[]` 用 TinyUSB `dev_addr` 作下标（0..7，`CFG_TUH_DEVICE_MAX=2`）。
core1 先写各字段、最后置 `ok=true`；core0 通过 `read_pad()` 镜像字段并二次确认 `ok`，避免跨核撕裂。
`active_slot` 指向最近插上的手柄，拔出后 `pick_active()` 回退到其余在线槽位；全部离线时 `macro_stop()` 强制关宏。

### 输出报告格式（20 字节，不可随意更改）

```
[0]=0x00 [1]=0x14 [2..3]=wButtons(LE) [4]=LT [5]=RT
[6..13]=LX/LY/RX/RY(int16 LE) [14..19]=0
```

按键位定义见 `firmware/src/xinput_device.h`。`MUTE` 掩码仅在 `macro_process()` 输出阶段清除，
不影响宏引擎读取触发键与技能键。

## 3. 构建流程

`build.bat` 顺序：

1. `scripts/check_path.ps1`：路径预检（中文/空格路径仅提示，不再拦截）
2. 检查 `tools\gcc\bin\arm-none-eabi-gcc.exe`
3. `scripts/prepare-ascii-env.ps1`：纯英文路径直接返回原路径；中文/空格路径在
   `%LOCALAPPDATA%\XboxMacro（用户名含中文时为 %PUBLIC%\XboxMacro）` 建立项目目录联接（`proj-<hash>`）与 GCC 桥接（`gcc-bridge\<hash>`），
   输出 `PROJ_ROOT=` / `GCC_ROOT=`
4. `scripts/gen_config.ps1`：生成 `macro_config.h`
5. `scripts/check_cache.ps1`：缓存目录与当前 `PROJ_ROOT` 不一致（或路径含非 ASCII）、或检测到修改时间在未来的文件（系统时钟被回拨）时，按**真实路径**清理 `firmware\build` 并校验 `CMakeCache.txt` / `build.ninja` 已删除；清理失败返回非零退出码，`build.bat` 会停止并提示占用程序
6. CMake + Ninja 编译（`-S %PROJ_ROOT%\firmware -B %PROJ_ROOT%\firmware\build`，
   `PICO_BOARD=pico2`、`PICO_PLATFORM=rp2350`、`PICO_TOOLCHAIN_PATH=%GCC_ROOT%`）
7. `scripts/bin2uf2.ps1`：生成 `xbox_macro.uf2`

## 4. 修改约定

- **加技能 / 改触发键**：改 `config/skills.txt` 或界面，不要手改 `macro_config.h`；`MUTE` 行由界面原样保留。
- **改宏逻辑**：只改 `macro.c` / `macro.h`，保持 `macro_process()` 签名与 32 位毫秒时基。
- **改 USB 报告**：同时核对 `usb_descriptors.c` 的端点大小与 `xinput_device.c` 的 `XI_REPORT_LEN`，并重新验证 Windows xusb22 枚举。
- **PowerShell 脚本**：必须保留 UTF-8 BOM（PowerShell 5.1 读取无 BOM 的中文脚本会乱码）与 CRLF。
- **目录联接**：删除联接用 `[System.IO.Directory]::Delete($Link, $false)` 或 `rmdir`（只删联接本身）；不要对经联接访问的路径做递归删除或只用 `Remove-Item -Recurse`，会失败或误伤目标目录。构建缓存清理由 `check_cache.ps1` 解析真实路径后执行。
- **路径相关**：CMake/Ninja 只通过 `PROJ_ROOT`（纯英文目录联接）访问项目；`GCC_ROOT` 指向纯英文 GCC 桥接。
  不要把中文绝对路径直接传给 `cmake`/`arm-none-eabi-gcc`/`objdump`/`objcopy`，否则 GNU binutils 会打不开文件。
- **批处理**：必须保持 CRLF 与系统代码页兼容（中文提示用 `chcp 936` 或直接调用 PowerShell）。
- **不要提交**：`tools/`、`firmware/build/`、`config/flash_count.txt`、`firmware/src/macro_config.h`。
