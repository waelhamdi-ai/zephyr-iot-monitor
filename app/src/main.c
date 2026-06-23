#include <zephyr/kernel.h>
#include <zephyr/device.h>
#include <zephyr/drivers/uart.h>
#include <zephyr/usb/usb_device.h>

#if defined(CONFIG_WIFI)
void wifi_mqtt_init(void);
#endif

int main(void)
{
#if defined(CONFIG_USB_DEVICE_STACK)
	const struct device *console_dev;
	uint32_t dtr = 0U;

	usb_enable(NULL);
	console_dev = DEVICE_DT_GET(DT_CHOSEN(zephyr_console));
	if (device_is_ready(console_dev)) {
		while (true) {
			uart_line_ctrl_get(console_dev, UART_LINE_CTRL_DTR, &dtr);
			if (dtr) {
				break;
			}
			k_sleep(K_MSEC(100));
		}
	}
#endif
	printk("Board started\n");

#if defined(CONFIG_WIFI)
	wifi_mqtt_init();
#endif
	return 0;
}
