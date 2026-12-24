# 贡献指南

## 环境

- Windows 10/11 x64，PowerShell 5.1（无需 Python）
- 仓库不含 `tools/`，首次需运行 `powershell -ExecutionPolicy Bypass -File scripts\setup-toolchain.ps1`
- 项目可放在任意本地路径（中文/空格路径会自动通过 `scripts\prepare-ascii-env.ps1` 建立纯英文目录联接与 GCC 桥接，缓存位于 `%LOCALAPPDATA%\XboxMacro（用户名含中文时为 %PUBLIC%\XboxMacro）`）

## 本地验证

```bat
build.bat
```

应生成 `firmware\build\xbox_macro.uf2` 且无编译错误。

**修改固件后必须同步预编译固件**（仓库根目录 `prebuilt\`），否则下载者双击 `flash.bat` 烧到的仍是旧版本：

```powershell
Copy-Item firmware\build\xbox_macro.uf2 prebuilt\xbox_macro.uf2 -Force
```

提交前请自检：

1. 不提交任何本机绝对路径、用户名、序列号或凭证
2. `config\skills.txt` 保留可读注释；`firmware\src\macro_config.h` 为生成物，不提交
3. PowerShell 脚本保持 UTF-8 BOM 与 CRLF，批处理保持 CRLF
4. `CHANGELOG.md` 与 `VERSION` 同步更新
5. 新增/修改配置项时同步更新 `README.md`、`docs\使用说明.txt`、`scripts\gui.ps1`、`scripts\gen_config.ps1`
6. 固件有改动时同步更新 `prebuilt\xbox_macro.uf2`

## 提交与审查

- 提交信息用中文简述改动目的，例如 `修复手柄热切换时的残留节流`
- 不要在提交中混入构建产物或工具链下载缓存
- 固件报告格式（20 字节 XInput）、USB VID/PID、配置文件语法属于对外兼容面，修改前需说明理由与迁移方式

## 安全边界

本项目仅做 USB HID/XInput 协议转发与按键叠加，不联网、不注入进程、不读写用户凭据。
请勿提交真实设备抓包中含个人标识的内容。
