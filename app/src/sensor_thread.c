#include <zephyr/kernel.h>
#include <zephyr/device.h>
#include <zephyr/drivers/sensor.h>
#include <zephyr/drivers/uart.h>
#include <uart_comm.h>
#include <sensor_data.h>

#define SEND_INTERVAL_S 2
#define UART_NODE DT_NODELABEL(usart1)

void sensor_thread(void *, void *, void *)
{
	const struct device *dht = DEVICE_DT_GET_ANY(aosong_dht);

	if (dht == NULL) {
		printk("DHT device not found!\n");
	} else if (!device_is_ready(dht)) {
		printk("DHT device not ready!\n");
	} else {
		printk("DHT device found and ready\n");
	}

	while (1) {
		if (dht == NULL || !device_is_ready(dht)) {
			k_sleep(K_SECONDS(SEND_INTERVAL_S));
			continue;
		}
		int rc = sensor_sample_fetch(dht);
		if (rc == 0) {
			struct sensor_value temp, hum;
			sensor_channel_get(dht, SENSOR_CHAN_AMBIENT_TEMP, &temp);
			sensor_channel_get(dht, SENSOR_CHAN_HUMIDITY, &hum);

			printk("Temp: %d.%06d C, Hum: %d.%06d %%\n",
			       temp.val1, temp.val2, hum.val1, hum.val2);

			k_mutex_lock(&g_data_mutex, K_FOREVER);
			g_sensor_data.temp_val1 = temp.val1;
			g_sensor_data.temp_val2 = temp.val2;
			g_sensor_data.hum_val1  = hum.val1;
			g_sensor_data.hum_val2  = hum.val2;
			k_mutex_unlock(&g_data_mutex);

			k_sem_give(&g_data_ready);
		} else {
			printk("DHT fetch failed: %d\n", rc);
		}
		k_sleep(K_SECONDS(SEND_INTERVAL_S));
	}
}

void uart_sender_thread(void *, void *, void *)
{
	const struct device *uart = DEVICE_DT_GET(UART_NODE);
	uint8_t buf[PKT_SIZE];

	if (!device_is_ready(uart)) {
		printk("UART device not ready!\n");
		return;
	}
	printk("UART sender ready\n");

	while (1) {
		k_sem_take(&g_data_ready, K_FOREVER);

		k_mutex_lock(&g_data_mutex, K_FOREVER);
		packet_encode(buf, &g_sensor_data);
		k_mutex_unlock(&g_data_mutex);

		printk("Sending %d bytes over UART\n", PKT_SIZE);
		for (int i = 0; i < PKT_SIZE; i++) {
			uart_poll_out(uart, buf[i]);
		}
	}
}

K_THREAD_DEFINE(sensor_tid, 1024, sensor_thread, NULL, NULL, NULL, 5, 0, 0);
K_THREAD_DEFINE(uart_tid,  1024, uart_sender_thread, NULL, NULL, NULL, 5, 0, 0);
