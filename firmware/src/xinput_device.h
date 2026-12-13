/*
 * xinput_device.h —— 把 RP2350 伪装成「有线 Xbox 360 手柄」
 *
 * 对电脑而言这就是一个原装 Xbox 手柄（VID 045E / PID 028E，厂商自定义类 0xFF/0x5D/0x01），
 * Windows 自带 xusb22 驱动直接接管，游戏通过 XInput 读取，没有任何软件层。
 *
 * 20 字节输入报告格式（与真手柄完全一致）：
 *   [0] 0x00  [1] 0x14  [2] 按键低字节  [3] 按键高字节
 *   [4] LT(0-255)  [5] RT(0-255)
 *   [6..7] 左摇杆X  [8..9] 左摇杆Y  [10..11] 右摇杆X  [12..13] 右摇杆Y
 *   [14..19] 保留 0
 */
#ifndef _XINPUT_DEVICE_H_
#define _XINPUT_DEVICE_H_

#include <stdint.h>
#include <stdbool.h>

/* 按键位定义（与 XInput 官方一致） */
#define XI_DPAD_UP     0x0001
#define XI_DPAD_DOWN   0x0002
#define XI_DPAD_LEFT   0x0004
#define XI_DPAD_RIGHT  0x0008
#define XI_START       0x0010
#define XI_BACK        0x0020
#define XI_LTHUMB      0x0040
#define XI_RTHUMB      0x0080
#define XI_LB          0x0100
#define XI_RB          0x0200
#define XI_A           0x1000
#define XI_B           0x2000
#define XI_X           0x4000
#define XI_Y           0x8000

typedef struct {
    uint16_t buttons;
    uint8_t  lt;
    uint8_t  rt;
    int16_t  lx, ly, rx, ry;
} xinput_state_t;

void xinput_init(void);
void xinput_send(const xinput_state_t *st);
bool xinput_ready(void);

/* 电脑发来的震动（0-255），由 main.c 覆盖实现，转发给真手柄 */
void xinput_rumble_cb(uint8_t left, uint8_t right);

/* 由主循环驱动（内部按 4ms 节流） */
void xinput_task(const xinput_state_t *st);

#endif
