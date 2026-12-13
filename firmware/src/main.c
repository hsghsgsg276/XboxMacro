/*
 * main.c —— 双角色主循环（多手柄版）
 *   core1：rhport1（USB-A 口 / PIO-USB）host，读真手柄
 *   core0：rhport0（USB-C 口 / 原生 USB）device，对电脑伪装成原装 Xbox 360 手柄
 *
 * 支持两只手柄热切换，同一时间只有"最近插上的那只"驱动输出，功能完全一致：
 *   · 正版 Xbox 手柄（GIP: FF/47/D0）
 *   · 国产手柄 2.4G/2.5G dongle（XInput 360 兼容: FF/5D/00 或 FF/5D/01）
 * 电脑侧始终只有一只原装 Xbox 360 手柄，设备描述符与单手柄版完全一致。
 */
#include <string.h>
#include <stdlib.h>
#include "pico/stdlib.h"
#include "pico/multicore.h"
#include "hardware/clocks.h"
#include "tusb.h"
#include "pio_usb.h"
#include "xinput_host.h"
#include "xinput_device.h"
#include "macro.h"

#define PAD_SLOTS 8   /* 用 dev_addr 做下标，够用（CFG_TUH_DEVICE_MAX=4） */

static xinput_state_t out_state;

/* 每只在线手柄的实时状态（core1 写、core0 读） */
typedef struct {
    volatile bool     ok;
    volatile uint8_t  instance;
    volatile uint16_t buttons;
    volatile uint8_t  lt;
    volatile uint8_t  rt;
    volatile int16_t  lx, ly, rx, ry;
} pad_view_t;

static pad_view_t pads[PAD_SLOTS];

/* 当前生效的手柄：最近插上的那只。同一时间只有它能驱动输出，
 * 另一只随时可以插上顶替（热切换），电脑侧始终只有一只手柄。 */
static volatile int8_t active_slot = -1;

static void pick_active(void)
{
    int8_t fallback = -1;
    for (int i = 0; i < PAD_SLOTS; i++) {
        if (pads[i].ok) { fallback = (int8_t)i; break; }
    }
    active_slot = fallback;
}

/* ---------------- 注册 Xbox 厂商类驱动（关键：没有它不会 mount） ---------------- */
usbh_class_driver_t const *usbh_app_driver_get_cb(uint8_t *driver_count)
{
    *driver_count = 1;
    return &usbh_xinput_driver;
}

/* ---------------- host 侧回调 ---------------- */

void tuh_xinput_mount_cb(uint8_t dev_addr, uint8_t instance, const xinputh_interface_t *xi)
{
    (void)xi;
    if (dev_addr >= PAD_SLOTS) return;
    pads[dev_addr].instance = instance;
    pads[dev_addr].buttons  = 0;
    pads[dev_addr].lt = 0; pads[dev_addr].rt = 0;
    pads[dev_addr].lx = 0; pads[dev_addr].ly = 0; pads[dev_addr].rx = 0; pads[dev_addr].ry = 0;
    pads[dev_addr].ok = true;
    active_slot = (int8_t)dev_addr;      /* 新插上的这只立刻接管 */
    tuh_xinput_receive_report(dev_addr, instance);
}

void tuh_xinput_umount_cb(uint8_t dev_addr, uint8_t instance)
{
    (void)instance;
    if (dev_addr >= PAD_SLOTS) return;
    pads[dev_addr].ok = false;
    pads[dev_addr].buttons = 0;
    pads[dev_addr].lt = 0; pads[dev_addr].rt = 0;
    pads[dev_addr].lx = 0; pads[dev_addr].ly = 0; pads[dev_addr].rx = 0; pads[dev_addr].ry = 0;
    if (active_slot == (int8_t)dev_addr) pick_active();
}

void tuh_xinput_report_received_cb(uint8_t dev_addr, uint8_t instance,
                                   xinputh_interface_t const *xi, uint16_t len)
{
    if (dev_addr < PAD_SLOTS && len > 0 && xi->new_pad_data) {
        pads[dev_addr].buttons = xi->pad.wButtons;
        pads[dev_addr].lt      = xi->pad.bLeftTrigger;
        pads[dev_addr].rt      = xi->pad.bRightTrigger;
        pads[dev_addr].lx      = xi->pad.sThumbLX;
        pads[dev_addr].ly      = xi->pad.sThumbLY;
        pads[dev_addr].rx      = xi->pad.sThumbRX;
        pads[dev_addr].ry      = xi->pad.sThumbRY;
    }
    tuh_xinput_receive_report(dev_addr, instance);
}

/* 电脑发来的震动 → 广播给所有在线手柄 */
void xinput_rumble_cb(uint8_t left, uint8_t right)
{
    for (int i = 0; i < PAD_SLOTS; i++) {
        if (pads[i].ok) {
            tuh_xinput_set_rumble((uint8_t)i, pads[i].instance, left, right, false);
        }
    }
}

/* ---------------- core1：PIO-USB 主机 ---------------- */

static void core1_main(void)
{
    sleep_ms(10);
    pio_usb_configuration_t pio_cfg = PIO_USB_DEFAULT_CONFIG;
    pio_cfg.pin_dp = 12;               /* GPIO12 = D+，GPIO13 = D-（DPDM 模式） */
    tuh_configure(1, TUH_CFGID_RPI_PIO_USB_CONFIGURATION, &pio_cfg);
    tuh_init(1);

    while (true) {
        tuh_task();
        tight_loop_contents();
    }
}

/* ---------------- core0：对电脑伪装 + 宏引擎 ---------------- */

int main(void)
{
    set_sys_clock_khz(120000, true);   /* PIO-USB 需要整数分频的时钟 */
    sleep_ms(100);

    macro_init();
    xinput_init();

    multicore_launch_core1(core1_main);

    tud_init(0);

    while (true) {
        tud_task();

        /* 只取当前生效的那只手柄（最近插上的一只） */
        int8_t  a = active_slot;
        uint16_t btns = 0;
        uint8_t  lt = 0, rt = 0;
        int16_t  bx = 0, by = 0, brx = 0, bry = 0;

        if (a >= 0 && pads[a].ok) {
            btns = pads[a].buttons;
            lt   = pads[a].lt;
            rt   = pads[a].rt;
            bx   = pads[a].lx; by = pads[a].ly;
            brx  = pads[a].rx; bry = pads[a].ry;
        }

        uint32_t now = to_ms_since_boot(get_absolute_time());

        macro_out_t mo;
        if (a < 0) {
            macro_stop();                 /* 没有手柄在线：强制关宏，别空放技能 */
            mo.buttons = 0; mo.lt = 0; mo.rt = 0;
        } else {
            macro_process(btns, lt, rt, now, &mo);
        }

        out_state.buttons = mo.buttons;
        out_state.lt      = mo.lt;
        out_state.rt      = mo.rt;
        out_state.lx      = bx;
        out_state.ly      = by;
        out_state.rx      = brx;
        out_state.ry      = bry;

        xinput_send(&out_state);
    }
}
