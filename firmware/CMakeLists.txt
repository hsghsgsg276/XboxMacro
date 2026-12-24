cmake_minimum_required(VERSION 3.13)

include(${PICO_SDK_PATH}/external/pico_sdk_import.cmake)

project(xbox_macro C CXX ASM)
set(CMAKE_C_STANDARD 11)
set(CMAKE_CXX_STANDARD 17)

pico_sdk_init()

# ---------------- 第三方库：Pico-PIO-USB（USB-A 口做 host） ----------------
set(PIO_USB_DIR ${CMAKE_CURRENT_SOURCE_DIR}/../tools/pio_usb)
add_library(pio_usb STATIC
    ${PIO_USB_DIR}/src/pio_usb.c
    ${PIO_USB_DIR}/src/pio_usb_host.c
    ${PIO_USB_DIR}/src/usb_crc.c
)
target_include_directories(pio_usb PUBLIC ${PIO_USB_DIR}/src)
# 直接用仓库里自带的 usb_tx.pio.h / usb_rx.pio.h（预生成），
# 这样不需要在 Windows 上编译 pioasm 这个宿主工具。
target_link_libraries(pio_usb PUBLIC pico_stdlib hardware_pio hardware_dma hardware_irq pico_multicore)

# ---------------- 第三方库：tusb_xinput（Xbox 360 / Xbox One 主机侧解析） ----------------
set(TUSB_XINPUT_DIR ${CMAKE_CURRENT_SOURCE_DIR}/../tools/tusb_xinput)

add_executable(xbox_macro
    src/main.c
    src/usb_descriptors.c
    src/xinput_device.c
    src/macro.c
    ${TUSB_XINPUT_DIR}/xinput_host.c
)

target_include_directories(xbox_macro PRIVATE src ${TUSB_XINPUT_DIR})

# pico-sdk 的 tinyusb 库默认只编译 hcd_rp2040.c，PIO-USB 主机驱动要手动加进来
target_sources(xbox_macro PRIVATE
    ${PICO_SDK_PATH}/lib/tinyusb/src/portable/raspberrypi/pio_usb/hcd_pio_usb.c
)
# 本项目源码开启常用告警；第三方库保持原有编译选项
target_compile_options(xbox_macro PRIVATE -Wall -Wextra)

target_link_libraries(xbox_macro
    pico_stdlib
    pico_multicore
    pico_unique_id
    tinyusb_device
    tinyusb_host
    pio_usb
)

pico_enable_stdio_usb(xbox_macro 0)
pico_enable_stdio_uart(xbox_macro 0)
pico_add_extra_outputs(xbox_macro)
