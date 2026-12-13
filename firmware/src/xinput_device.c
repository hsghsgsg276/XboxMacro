/*
 * xinput_device.c —— TinyUSB 自定义类驱动：把 RP2350 变成原装 Xbox 360 有线手柄
 */
#include <string.h>
#include "tusb.h"
#include "device/usbd_pvt.h"
#include "xinput_device.h"

#define XI_EP_IN        0x81
#define XI_EP_OUT       0x01
#define XI_REPORT_LEN   20

static uint8_t  tx_buf[XI_REPORT_LEN];
static uint8_t  pend_buf[XI_REPORT_LEN];
static uint8_t  rx_buf[32];
static volatile bool pend_valid = false;
static volatile bool in_opened  = false;

/* 默认空的震动回调，由 main.c 覆盖成"转发给真手柄" */
__attribute__((weak)) void xinput_rumble_cb(uint8_t left, uint8_t right)
{
    (void)left; (void)right;
}

/* ---------- XInput 20 字节报告 ---------- */
static void build_report(const xinput_state_t *st, uint8_t *out)
{
    memset(out, 0, XI_REPORT_LEN);
    out[0] = 0x00;
    out[1] = 0x14;
    out[2] = (uint8_t)(st->buttons & 0xFF);
    out[3] = (uint8_t)(st->buttons >> 8);
    out[4] = st->lt;
    out[5] = st->rt;
    out[6] = (uint8_t)(st->lx & 0xFF);  out[7]  = (uint8_t)((uint16_t)st->lx >> 8);
    out[8] = (uint8_t)(st->ly & 0xFF);  out[9]  = (uint8_t)((uint16_t)st->ly >> 8);
    out[10]= (uint8_t)(st->rx & 0xFF);  out[11] = (uint8_t)((uint16_t)st->rx >> 8);
    out[12]= (uint8_t)(st->ry & 0xFF);  out[13] = (uint8_t)((uint16_t)st->ry >> 8);
}

void xinput_send(const xinput_state_t *st)
{
    uint8_t tmp[XI_REPORT_LEN];
    build_report(st, tmp);
    if (memcmp(tmp, pend_buf, XI_REPORT_LEN) != 0) {
        memcpy(pend_buf, tmp, XI_REPORT_LEN);
        pend_valid = true;
    }
}

bool xinput_ready(void) { return in_opened; }

void xinput_init(void)
{
    memset(tx_buf, 0, sizeof(tx_buf));
    tx_buf[1] = 0x14;
    pend_valid = false;
}

void xinput_task(const xinput_state_t *st)
{
    (void)st;
}

/* ---------- TinyUSB 类驱动 ---------- */
static void    xi_init(void)   {}
static bool    xi_deinit(void) { return true; }
static void    xi_reset(uint8_t rhport) { (void)rhport; in_opened = false; }

static uint8_t ep_in_addr  = XI_EP_IN;
static uint8_t ep_out_addr = XI_EP_OUT;

static uint16_t xi_open(uint8_t rhport, tusb_desc_interface_t const *itf, uint16_t max_len)
{
    (void)max_len;
    TU_VERIFY(itf->bInterfaceClass == 0xFF && itf->bInterfaceSubClass == 0x5D, 0);

    uint8_t const *p = (uint8_t const *)itf;
    uint8_t ep_count = 0;

    while (ep_count < itf->bNumEndpoints) {
        p = tu_desc_next(p);
        /* 0x21 类描述符等非端点描述符直接跳过 */
        if (tu_desc_type(p) != TUSB_DESC_ENDPOINT) continue;

        tusb_desc_endpoint_t const *ep = (tusb_desc_endpoint_t const *)p;
        TU_ASSERT(usbd_edpt_open(rhport, ep), 0);

        if (tu_edpt_dir(ep->bEndpointAddress) == TUSB_DIR_IN) {
            ep_in_addr = ep->bEndpointAddress;
            in_opened  = true;
            usbd_edpt_xfer(rhport, ep_in_addr, tx_buf, XI_REPORT_LEN);
        } else {
            ep_out_addr = ep->bEndpointAddress;
            usbd_edpt_xfer(rhport, ep_out_addr, rx_buf, sizeof(rx_buf));
        }
        ep_count++;
    }

    return (uint16_t)((uint8_t const *)p - (uint8_t const *)itf) + tu_desc_len(p);
}

static bool xi_control_xfer_cb(uint8_t rhport, uint8_t stage, tusb_control_request_t const *request)
{
    (void)rhport; (void)stage; (void)request;
    return false;   /* 一律 STALL，真手柄也基本只走数据端点 */
}

static bool xi_xfer_cb(uint8_t rhport, uint8_t ep_addr, xfer_result_t result, uint32_t xferred_bytes)
{
    if (ep_addr == ep_in_addr) {
        if (pend_valid) {
            memcpy(tx_buf, pend_buf, XI_REPORT_LEN);
            pend_valid = false;
        }
        usbd_edpt_xfer(rhport, ep_in_addr, tx_buf, XI_REPORT_LEN);
    } else {
        /* 电脑发来的 8 字节震动报告：00 08 00 左马达 右马达 ... */
        if (result == XFER_RESULT_SUCCESS && xferred_bytes >= 5 &&
            rx_buf[0] == 0x00 && rx_buf[1] == 0x08) {
            xinput_rumble_cb(rx_buf[3], rx_buf[4]);
        }
        usbd_edpt_xfer(rhport, ep_out_addr, rx_buf, sizeof(rx_buf));
    }
    return true;
}

static void xi_sof(uint8_t rhport, uint32_t frame_count) { (void)rhport; (void)frame_count; }

static const usbd_class_driver_t xi_driver = {
    .name             = "XINPUT",
    .init             = xi_init,
    .deinit           = xi_deinit,
    .reset            = xi_reset,
    .open             = xi_open,
    .control_xfer_cb  = xi_control_xfer_cb,
    .xfer_cb          = xi_xfer_cb,
    .sof              = xi_sof,
};

usbd_class_driver_t const *usbd_app_driver_get_cb(uint8_t *driver_count)
{
    *driver_count = 1;
    return &xi_driver;
}
