cmake_minimum_required(VERSION 3.13)
include(${PICO_SDK_PATH}/external/pico_sdk_import.cmake)

project(xbox_diag C CXX ASM)
set(CMAKE_C_STANDARD 11)
pico_sdk_init()

set(PIO_USB_DIR ${CMAKE_CURRENT_SOURCE_DIR}/../tools/pio_usb)
add_library(pio_usb STATIC
    ${PIO_USB_DIR}/src/pio_usb.c
    ${PIO_USB_DIR}/src/pio_usb_host.c
    ${PIO_USB_DIR}/src/usb_crc.c
)
target_include_directories(pio_usb PUBLIC ${PIO_USB_DIR}/src)
target_link_libraries(pio_usb PUBLIC pico_stdlib hardware_pio hardware_dma hardware_irq pico_multicore)

set(TUSB_XINPUT_DIR ${CMAKE_CURRENT_SOURCE_DIR}/../tools/tusb_xinput)

add_executable(xbox_diag
    src/main.c
    src/usb_descriptors.c
    ${TUSB_XINPUT_DIR}/xinput_host.c
    ${PICO_SDK_PATH}/lib/tinyusb/src/portable/raspberrypi/pio_usb/hcd_pio_usb.c
)

target_include_directories(xbox_diag PRIVATE src ${TUSB_XINPUT_DIR})
target_compile_definitions(xbox_diag PRIVATE CFG_TUH_XINPUT=1)

target_link_libraries(xbox_diag pico_stdlib pico_multicore tinyusb_device tinyusb_host pio_usb)

pico_enable_stdio_usb(xbox_diag 0)
pico_enable_stdio_uart(xbox_diag 0)
pico_add_extra_outputs(xbox_diag)

