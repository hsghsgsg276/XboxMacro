/*
 * tusb_config.h —— TinyUSB 配置
 *
 * rhport0（板子 USB-C，原生控制器）＝ device：对电脑伪装成「原装 Xbox 360 有线手柄」
 * rhport1（板子 USB-A，GPIO12/13 走 PIO-USB）＝ host：读插在上面的真手柄
 */
#ifndef _TUSB_CONFIG_H_
#define _TUSB_CONFIG_H_

#ifdef __cplusplus
extern "C" {
#endif

#ifndef CFG_TUSB_MCU
#define CFG_TUSB_MCU OPT_MCU_RP2040
#endif

#ifndef CFG_TUSB_OS
#define CFG_TUSB_OS OPT_OS_NONE
#endif

#ifndef CFG_TUSB_DEBUG
#define CFG_TUSB_DEBUG 0
#endif

/* ---------- 双角色 ---------- */
#define CFG_TUD_ENABLED           1
#define CFG_TUH_ENABLED           1
#define CFG_TUSB_RHPORT0_MODE     (OPT_MODE_DEVICE | OPT_MODE_FULL_SPEED)
#define CFG_TUSB_RHPORT1_MODE     (OPT_MODE_HOST   | OPT_MODE_FULL_SPEED)
#define CFG_TUD_MAX_SPEED         OPT_MODE_FULL_SPEED
#define CFG_TUH_MAX_SPEED         OPT_MODE_FULL_SPEED
#define CFG_TUD_ENDPOINT0_SIZE    64

/* ---------- device 侧：只用自定义 XInput 驱动 ---------- */
#define CFG_TUD_CDC               0
#define CFG_TUD_MSC               0
#define CFG_TUD_HID               0
#define CFG_TUD_MIDI              0
#define CFG_TUD_AUDIO             0
#define CFG_TUD_VIDEO             0
#define CFG_TUD_VENDOR            0
#define CFG_TUD_DFU               0
#define CFG_TUD_DFU_RUNTIME       0

/* ---------- host 侧：PIO-USB + Xbox 手柄类驱动（两只手柄切换，单只生效） ---------- */
#define CFG_TUH_RPI_PIO_USB       1
#define CFG_TUH_DEVICE_MAX        2
#define CFG_TUH_HUB               0
#define CFG_TUH_HID               0
#define CFG_TUH_CDC               0
#define CFG_TUH_MSC               0
#define CFG_TUH_VENDOR            0
#define CFG_TUH_XINPUT            2
#define CFG_TUH_ENDPOINT_MAX      32
#define CFG_TUH_XINPUT_EPIN_BUFSIZE  64
#define CFG_TUH_XINPUT_EPOUT_BUFSIZE 64

#ifdef __cplusplus
}
#endif

#endif
