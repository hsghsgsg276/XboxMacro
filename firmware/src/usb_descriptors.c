/*
 * usb_descriptors.c —— 按原装 Xbox 360 有线手柄的描述符配置
 * 关键点：接口里必须带 17 字节的 0x21 类描述符（"Gamepad Descriptor"），
 *         Windows 的 xusb22 靠它认出输入/输出端点，缺了就只加载驱动但拿不到数据。
 */
#include <string.h>
#include <stdbool.h>
#include "tusb.h"
#include "pico/unique_id.h"

#define CONFIG_TOTAL_LEN 49

tusb_desc_device_t const desc_device = {
    .bLength            = sizeof(tusb_desc_device_t),
    .bDescriptorType    = TUSB_DESC_DEVICE,
    .bcdUSB             = 0x0200,
    .bDeviceClass       = 0xFF,
    .bDeviceSubClass    = 0xFF,
    .bDeviceProtocol    = 0xFF,
    .bMaxPacketSize0    = CFG_TUD_ENDPOINT0_SIZE,
    .idVendor           = 0x045E,
    .idProduct          = 0x028E,
    .bcdDevice          = 0x0114,
    .iManufacturer      = 0x01,
    .iProduct           = 0x02,
    .iSerialNumber      = 0x03,
    .bNumConfigurations = 0x01,
};

uint8_t const desc_configuration[] = {
    /* 配置描述符 */
    0x09, TUSB_DESC_CONFIGURATION, U16_TO_U8S_LE(CONFIG_TOTAL_LEN),
    0x01,   /* bNumInterfaces */
    0x01,   /* bConfigurationValue */
    0x00,   /* iConfiguration */
    0xA0,   /* bmAttributes: bus powered + remote wakeup */
    0xFA,   /* bMaxPower 500mA */
    /* 接口 0：控制数据 */
    0x09, TUSB_DESC_INTERFACE,
    0x00,   /* bInterfaceNumber */
    0x00,   /* bAlternateSetting */
    0x02,   /* bNumEndpoints */
    0xFF,   /* bInterfaceClass */
    0x5D,   /* bInterfaceSubClass */
    0x01,   /* bInterfaceProtocol */
    0x00,   /* iInterface */
    /* Xbox "Gamepad Descriptor"（0x21），xusb22 必需 */
    0x11, 0x21,
    0x00, 0x01,       /* bcdHID */
    0x01,             /* SUB_TYPE = gamepad */
    0x25,             /* reserved */
    0x81,             /* IN 端点 */
    0x14,             /* IN 最大包 20 */
    0x00, 0x00, 0x00, 0x00, 0x13,
    0x02,             /* OUT 端点 */
    0x08,             /* OUT 最大包 8 */
    0x00, 0x00,
    /* EP 0x81 IN —— 手柄状态，中断，32 字节，4ms（与正版 360 有线手柄一致） */
    0x07, TUSB_DESC_ENDPOINT, 0x81, 0x03, U16_TO_U8S_LE(32), 0x04,
    /* EP 0x02 OUT —— 震动/LED，中断，32 字节，8ms */
    0x07, TUSB_DESC_ENDPOINT, 0x02, 0x03, U16_TO_U8S_LE(32), 0x08,
};

uint8_t const *tud_descriptor_device_cb(void)
{
    return (uint8_t const *)&desc_device;
}

uint8_t const *tud_descriptor_configuration_cb(uint8_t index)
{
    (void)index;
    return desc_configuration;
}

static char const *string_desc_arr[] = {
    (const char[]){0x09, 0x04},          /* 0: 语言 en-US */
    "\xA9""Microsoft Corporation",        /* 1: 厂商 */
    "Controller",                         /* 2: 产品 */
    "",                                   /* 3: 序列号（运行时由芯片唯一 ID 生成） */
};

static uint16_t _desc_str[40];

/* 每块板子的序列号取自 RP2350 芯片唯一 ID，格式与正版 360 手柄一致（7 位十六进制）。
 * 避免所有板子共用同一个固定序列号这一容易识别的指纹。 */
static char const *serial_string(void)
{
    static char serial[8];
    static bool ready = false;
    if (!ready) {
        char uid[2 * PICO_UNIQUE_BOARD_ID_SIZE_BYTES + 1];
        pico_get_unique_board_id_string(uid, (uint)sizeof(uid));
        serial[0] = '0';
        for (int i = 0; i < 6; i++) serial[i + 1] = uid[i];
        serial[7] = '\0';
        ready = true;
    }
    return serial;
}

uint16_t const *tud_descriptor_string_cb(uint8_t index, uint16_t langid)
{
    (void)langid;
    uint8_t chr_count;

    if (index == 0) {
        memcpy(&_desc_str[1], string_desc_arr[0], 2);
        chr_count = 1;
    } else {
        if (index >= sizeof(string_desc_arr) / sizeof(string_desc_arr[0])) return NULL;
        const char *str = (index == 3) ? serial_string() : string_desc_arr[index];
        chr_count = (uint8_t)strlen(str);
        if (chr_count > 39) chr_count = 39;
        for (uint8_t i = 0; i < chr_count; i++) {
            _desc_str[1 + i] = (uint8_t)str[i];
        }
    }

    _desc_str[0] = (uint16_t)((TUSB_DESC_STRING << 8) | (2 * chr_count + 2));
    return _desc_str;
}
