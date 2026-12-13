# Xbox 宏盒子（RP2350 USB-A）

一个**硬件级**的 Xbox 手柄宏盒子：真手柄插在板子的 USB-A 口，板子的 USB-C 插电脑。
电脑只看到一个"原装 Xbox 360 有线手柄"，没有任何软件、驱动、注入进程 —— 宏是板子用"或"运算合并进同一份手柄报告的。

```
真手柄/2.4G接收器 ──> 板子 USB-A 口（GPIO12=D+ / GPIO13=D-，PIO-USB host 读取）
                          │
                          ├─ 原样转发真手柄报告
                          └─ 宏：把技能按键"或"进同一份报告
                          │
                    板子 USB-C 口 ──> 电脑，枚举为 Xbox 360 手柄（VID 045E / PID 028E）
```

## 目录

| 路径 | 说明 |
| --- | --- |
| `1_build.bat` | 一键编译（自动调 cmake + ninja + 转 UF2） |
| `2_check_pad.ps1` | 实时看 XInput 读数，验证电脑是否真的收到手柄数据 |
| `3_flash.bat` | 自动找 BOOTSEL 盘并把 UF2 烧进去 |
| `firmware\src\` | 固件源码 |
| `firmware\build\` | 编译产物（`xbox_macro.uf2` 就是要烧的文件） |
| `tools\` | 全部绿色免安装：cmake / ninja / arm-gcc / pico-sdk / tinyusb / pio_usb / bin2uf2.py |
| `config\` | 技能按键与冷却时间配置（改完重新编译烧录即可） |
| `docs\` | 说明与参考资料 |

**注意：整个目录必须保持纯英文路径**，cmake 遇到中文路径会直接崩。

## 烧录（每次改完固件都要做）

1. 拔掉板子；
2. **按住板上的 BOOT 键**不放，插 USB；
3. 松开 BOOT，电脑会多出一个卷标 `RP2350` 的 U 盘；
4. 双击 `3_flash.bat`（或手动把 `firmware\build\xbox_macro.uf2` 拖进那个 U 盘）。

板子会自动重启，设备管理器出现 "Xbox 360 Controller for Windows"。
跑 `2_check_pad.ps1` 应该能看到按键和摇杆实时变化。

## 当前进度

- [x] 便携工具链（cmake 3.31.5 / ninja 1.12.1 / arm-gcc 13.3.1 / pico-sdk 2.1.1 / tinyusb）全部落地在 `tools\`
- [x] 固件能编译、能烧录，Windows 认成原装 Xbox 360 手柄（`USB\VID_045E&PID_028E`，驱动 `xusb22`）
- [x] 补上 0x21 "Gamepad Descriptor"（17 字节）+ 端点 0x81/0x02，XInput 实测能取到数据
- [x] 阶段二：PIO-USB host（GPIO12/13）+ tusb_xinput 读真手柄（支持 360 有线 / 360 无线接收器 / Xbox One·Series 有线 / 初代 Xbox）
- [x] 阶段三：宏引擎（十字左触发 → 5 技能各自冷却、循环释放、随机抖动、震动转发）
- [ ] 真机联调：手柄插 USB-A 口读数是否稳定、GIP 手柄是否需要额外握手

## 阶段三的设计（配置项见 `config\skills.txt`）

- 触发：按一下十字键左**开始**循环，再按一下**停止**（不会和"按住"打架）。
- 每个技能独立计时：冷却到了就按该技能，5 个技能互不等待。
- 每个技能可单独设置：按键、冷却毫秒、按下时长毫秒、随机抖动毫秒（防机械式定时被识别）。
- 技能之间留最小间隔，避免同一帧内两个键位冲突被游戏吞掉。
