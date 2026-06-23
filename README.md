# Zephyr IoT Environmental Monitor

STM32 Blue Pill (DHT11) → UART → ESP32 → WiFi → MQTT → Flutter Dashboard

A complete end-to-end IoT environmental monitoring system built with **Zephyr RTOS**. Temperature and humidity are read from a DHT11 sensor on an STM32 Blue Pill, sent over UART to an ESP32 gateway, published via MQTT to the cloud, and visualized in a Flutter mobile app.

## Hardware

| Component | Role |
|-----------|------|
| STM32 Blue Pill (STM32F103C8) | Reads DHT11, sends data over UART |
| ESP32-DevKitC | WiFi gateway, MQTT publisher |
| DHT11 | Temperature & humidity sensor |
| USB-TTL (optional) | For flashing & serial console |

### Wiring

| STM32 | ESP32 | DHT11 |
|-------|-------|-------|
| PA1 (GPIO) | — | DATA |
| PA9 (USART1 TX) | GPIO16 (UART2 RX) | — |
| PA10 (USART1 RX) | GPIO17 (UART2 TX) | — |
| 3.3V | — | VCC |
| GND | — | GND |

UART: **115200 baud**, 8N1.

### UART Packet Format (10 bytes)

```
[0x55] [temp_high] [temp_low] [hum_high] [hum_low] [0x00] [0x00] [0x00] [0x00] [0xAA]
```

Temperature and humidity are sent as big-endian int16 (value × 10). Header `0x55`, footer `0xAA`.

## Project Structure

```
├── app/                    # Zephyr firmware source
│   ├── src/                #  C source files
│   ├── include/            #  Headers
│   ├── boards/             #  Board overlays & configs
│   ├── prj.conf            #  Common Kconfig
│   ├── CMakeLists.txt      #  Build config
│   └── build/              #  STM32 build output
│   └── build_esp32/        #  ESP32 build output
├── sensor_app/             # Flutter mobile app
├── deps/                   # Zephyr tree (west managed)
├── west.yml                # West manifest
└── .gitignore
```

## Building & Flashing

### Prerequisites

- [Zephyr SDK](https://docs.zephyrproject.org/latest/develop/getting_started/index.html)
- `west` installed and initialized
- OpenOCD (for STM32 flashing)
- ESP32 toolchain & blobs (`west blobs fetch hal_espressif`)

### Setup

```bash
west init -l .
west update
```

### Build for STM32 Blue Pill

```bash
west build -b stm32_min_dev_blue -d app/build app
```

Flash with OpenOCD + ST-Link:

```bash
west flash -d app/build
```

### Build for ESP32-DevKitC

```bash
west build -b esp32_devkitc_wroom -d app/build_esp32 app
```

Flash via USB:

```bash
west flash -d app/build_esp32
```

### Configuration

| Setting | STM32 | ESP32 |
|---------|-------|-------|
| Console | USB CDC ACM | UART0 |
| DHT11 pin | PA1 (overlay) | GPIO4 (overlay) |
| UART for inter-board | USART1 (PA9/PA10) | UART2 (GPIO16/GPIO17) |
| WiFi | — | `TOPNET_CWOW` (set in `src/wifi_mqtt.c`) |
| MQTT broker | — | `broker.hivemq.com:1883` |
| MQTT topic | — | `sensors/environment` |

## Flutter App

The `sensor_app/` directory contains a cross-platform Flutter app that:

- Connects to `broker.hivemq.com:1883`
- Subscribes to topic `sensors/environment`
- Parses JSON: `{"temp":33.0,"hum":42.0}`
- Displays live temperature & humidity gauges
- Shows a sparkline chart of recent readings
- Stores all readings in a local SQLite database
- History tab with grouped readings and full chart

### Run

```bash
cd sensor_app
flutter run
```

Requires Android/iOS device or emulator. Internet permission is included.

## Architecture

```
┌─────────────┐    UART     ┌──────────┐    MQTT     ┌──────────────┐
│ STM32 Blue  │──────────►  │ ESP32    │──────────►  │ HiveMQ Cloud │
│  (DHT11)    │  115200 8N1 │ Gateway  │  sensors/   │ (broker.hive │
│             │             │          │ environment │  mq.com:1883)│
└─────────────┘             └──────────┘             └──────┬───────┘
                                                            │
                                                    ┌───────▼───────┐
                                                    │ Flutter App   │
                                                    │ (Android/iOS) │
                                                    └───────────────┘
```

## MQTT Topic

**Topic:** `sensors/environment`
**Format (JSON):**
```json
{"temp":33.0,"hum":42.0}
```
**QoS:** 0 (at most once)

## License

Distributed under the Apache 2.0 License. See `app/LICENSE` for details.
