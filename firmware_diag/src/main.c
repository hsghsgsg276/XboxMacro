/*
 * 诊断固件 v4
 *  - CDC 串口输出；TinyUSB 调试日志只保留主机(USBH)部分，屏蔽自身 CDC 刷屏
 *  - 打印任何插入设备的 VID/PID；HID 设备额外打印报告字节
 *  - 打印 Xbox 手柄（GIP / 360）挂载信息与按键报告
 *  - 保留 GPIO12/13 电气探针
 */
#include <stdio.h>
#include <stdarg.h>
#include <string.h>
#include "pico/stdlib.h"
#include "pico/multicore.h"
#include "hardware/clocks.h"
#include "hardware/gpio.h"
#include "hardware/sync.h"
#include "pio_usb.h"
#include "pio_usb_ll.h"
#include "tusb.h"
#include "xinput_host.h"

#define RB_SIZE 16384
static char rb[RB_SIZE];
static volatile uint32_t rb_head, rb_tail;
static spin_lock_t *log_lock;

static bool noisy(const char *s)
{
    static const char *skip[] = { "USBD ", "Queue EP", "CDC xfer", "String[", "Setup Received",
                                  "on EP ", "Line Coding", "Line State", "control complete",
                                  "control request", "|", NULL };
    for (int i = 0; skip[i]; i++) if (strstr(s, skip[i])) return true;
    return false;
}

int diag_log_printf(const char *fmt, ...)
{
    char tmp[176];
    va_list ap;
    va_start(ap, fmt);
    int n = vsnprintf(tmp, sizeof tmp, fmt, ap);
    va_end(ap);
    if (n <= 0) return 0;
    if (n > (int)sizeof tmp - 1) n = sizeof tmp - 1;
    if (noisy(tmp)) return n;

    uint32_t status = spin_lock_blocking(log_lock);
    for (int i = 0; i < n; i++) {
        uint32_t next = (rb_head + 1) % RB_SIZE;
        if (next == rb_tail) break;
        rb[rb_head] = tmp[i];
        rb_head = next;
    }
    spin_unlock(log_lock, status);
    return n;
}

static void drain_to_cdc(void)
{
    if (!tud_cdc_connected()) { rb_tail = rb_head; return; }
    char buf[128];
    int k = 0;
    while (rb_tail != rb_head && k < (int)sizeof buf) {
        buf[k++] = rb[rb_tail];
        rb_tail = (rb_tail + 1) % RB_SIZE;
    }
    if (k) { tud_cdc_write(buf, (uint32_t)k); tud_cdc_write_flush(); }
}

static void core1_main(void)
{
    sleep_ms(10);
    pio_usb_configuration_t cfg = PIO_USB_DEFAULT_CONFIG;
    cfg.pin_dp = 12;
    tuh_configure(1, TUH_CFGID_RPI_PIO_USB_CONFIGURATION, &cfg);
    bool ok = tuh_init(1);
    diag_log_printf("\r\n[HOST] tuh_init(1) = %d\r\n", ok ? 1 : 0);

    while (true) {
        tuh_task();
        tight_loop_contents();
    }
}

int main(void)
{
    log_lock = spin_lock_init(spin_lock_claim_unused(true));

    set_sys_clock_khz(120000, true);
    sleep_ms(100);

    multicore_launch_core1(core1_main);
    tud_init(0);

    uint32_t last_sum = 0;
    while (true) {
        tud_task();
        drain_to_cdc();

        uint32_t now = to_ms_since_boot(get_absolute_time());
        if (now - last_sum >= 3000) {
            last_sum = now;
            diag_log_printf("[SUM] frame=%lu line=%d\r\n",
                            (unsigned long)pio_usb_host_get_frame_number(),
                            (int)pio_usb_bus_get_line_state(PIO_USB_ROOT_PORT(0)));
        }
    }
}

/* ---------------- 注册 Xbox 厂商类驱动到主机栈（关键：没有它不会 mount） ---------------- */
usbh_class_driver_t const *usbh_app_driver_get_cb(uint8_t *driver_count)
{
    *driver_count = 1;
    return &usbh_xinput_driver;
}

/* ---------------- USBH 层：任何设备插上都会走到这里 ---------------- */
void tuh_mount_cb(uint8_t daddr)
{
    uint16_t vid = 0, pid = 0;
    tuh_vid_pid_get(daddr, &vid, &pid);
    diag_log_printf("[ATTACH] daddr=%u VID=%04X PID=%04X\r\n", daddr, vid, pid);
}

void tuh_umount_cb(uint8_t daddr)
{
    diag_log_printf("[DETACH] daddr=%u\r\n", daddr);
}

/* ---------------- HID 类设备（鼠标/键盘/HID 手柄） ---------------- */
void tuh_hid_mount_cb(uint8_t dev_addr, uint8_t instance, uint8_t const *desc_report, uint16_t desc_len)
{
    uint16_t vid = 0, pid = 0;
    tuh_vid_pid_get(dev_addr, &vid, &pid);
    diag_log_printf("[HID] dev=%u inst=%u VID=%04X PID=%04X reportdesc=%u bytes\r\n",
                    dev_addr, instance, vid, pid, desc_len);
    tuh_hid_receive_report(dev_addr, instance);
}

void tuh_hid_report_received_cb(uint8_t dev_addr, uint8_t instance, uint8_t const *report, uint16_t len)
{
    static uint32_t n = 0;
    n++;
    if (n <= 12 || (n % 60) == 0) {
        char hex[3 * 12 + 1];
        int k = 0;
        for (int i = 0; i < len && i < 12; i++) {
            k += snprintf(hex + k, sizeof hex - k, "%02X ", report[i]);
        }
        diag_log_printf("[HIDREP #%lu len=%u] %s\r\n", (unsigned long)n, len, hex);
    }
    tuh_hid_receive_report(dev_addr, instance);
}

/* ---------------- Xbox 手柄（GIP / 360） ---------------- */
void tuh_xinput_mount_cb(uint8_t dev_addr, uint8_t instance, const xinputh_interface_t *xi)
{
    uint16_t vid = 0, pid = 0;
    tuh_vid_pid_get(dev_addr, &vid, &pid);
    diag_log_printf("[XINPUT] dev=%u inst=%u type=%d VID=%04X PID=%04X epin=0x%02X epout=0x%02X\r\n",
                    dev_addr, instance, (int)xi->type, vid, pid, xi->ep_in, xi->ep_out);
    tuh_xinput_receive_report(dev_addr, instance);
}

void tuh_xinput_umount_cb(uint8_t dev_addr, uint8_t instance)
{
    diag_log_printf("[XINPUT-OFF] dev=%u inst=%u\r\n", dev_addr, instance);
}

void tuh_xinput_report_received_cb(uint8_t dev_addr, uint8_t instance,
                                   xinputh_interface_t const *xi, uint16_t len)
{
    static uint32_t n = 0;
    n++;
    if (n <= 5 || (n % 40) == 0) {
        diag_log_printf("[XPAD-CB #%lu] new=%u btn=%04X LT=%3d RT=%3d LX=%6d LY=%6d\r\n",
                        (unsigned long)n, (unsigned)xi->new_pad_data, xi->pad.wButtons,
                        xi->pad.bLeftTrigger, xi->pad.bRightTrigger,
                        xi->pad.sThumbLX, xi->pad.sThumbLY);
    }
    tuh_xinput_receive_report(dev_addr, instance);
}
