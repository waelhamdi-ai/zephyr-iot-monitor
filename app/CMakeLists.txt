cmake_minimum_required(VERSION 3.20.0)
find_package(Zephyr REQUIRED HINTS $ENV{ZEPHYR_BASE})
project(app)

target_include_directories(app PRIVATE include)

target_sources(app PRIVATE
  src/main.c
  src/uart_comm.c
  src/sensor_data.c
)

if(CONFIG_BOARD_STM32_MIN_DEV_BLUE)
  target_sources(app PRIVATE src/sensor_thread.c)
endif()

if(CONFIG_BOARD_ESP32_DEVKITC_WROOM)
  target_sources(app PRIVATE src/wifi_mqtt.c)
endif()
