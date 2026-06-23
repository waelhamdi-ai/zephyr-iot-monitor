#include <zephyr/kernel.h>
#include <zephyr/device.h>
#include <zephyr/drivers/uart.h>
#include <zephyr/net/wifi_mgmt.h>
#include <zephyr/net/net_if.h>
#include <zephyr/net/net_mgmt.h>
#include <zephyr/net/socket.h>
#include <zephyr/net/mqtt.h>
#include <zephyr/random/random.h>
#include <uart_comm.h>
#include <sensor_data.h>
#include <string.h>

#define WIFI_SSID     "TOPNET_CWOW"
#define WIFI_PSK      "1xg75oixph"
#define MQTT_BROKER   "broker.hivemq.com"
#define MQTT_PORT     1883
#define MQTT_CLIENTID "esp32_gateway"
#define MQTT_TOPIC    "sensors/environment"
#define MQTT_BUF_SIZE 256

static struct mqtt_client mqtt_client;
static bool mqtt_connected;
static bool wifi_connected;
static uint8_t mqtt_rx_buf[MQTT_BUF_SIZE];
static uint8_t mqtt_tx_buf[MQTT_BUF_SIZE];
static struct k_sem wifi_sem;
static struct net_mgmt_event_callback wifi_mgmt_cb;

static void wifi_event_handler(struct net_mgmt_event_callback *cb,
			       uint32_t mgmt_event, struct net_if *iface)
{
	if (mgmt_event == NET_EVENT_WIFI_CONNECT_RESULT) {
		const struct wifi_status *status = (const struct wifi_status *)cb->info;
		if (status->status == 0) {
			printk("WiFi connected\n");
			wifi_connected = true;
		} else {
			printk("WiFi connection failed: %d\n", status->status);
		}
		k_sem_give(&wifi_sem);
	}
}

static void wifi_connect(void)
{
	struct net_if *iface = net_if_get_default();
	struct wifi_connect_req_params params = {
		.ssid = WIFI_SSID,
		.psk  = WIFI_PSK,
		.ssid_length = strlen(WIFI_SSID),
		.psk_length  = strlen(WIFI_PSK),
		.security = WIFI_SECURITY_TYPE_PSK,
		.channel  = WIFI_CHANNEL_ANY,
	};
	int ret;

	k_sem_init(&wifi_sem, 0, 1);

	net_mgmt_init_event_callback(&wifi_mgmt_cb, wifi_event_handler,
				     NET_EVENT_WIFI_CONNECT_RESULT);
	net_mgmt_add_event_callback(&wifi_mgmt_cb);

	printk("Connecting to WiFi SSID: %s\n", WIFI_SSID);
	ret = net_mgmt(NET_REQUEST_WIFI_CONNECT, iface, &params, sizeof(params));
	if (ret != 0) {
		printk("WiFi connect request failed: %d\n", ret);
		net_mgmt_del_event_callback(&wifi_mgmt_cb);
		return;
	}
	printk("WiFi connection request sent, waiting...\n");

	if (k_sem_take(&wifi_sem, K_SECONDS(30)) != 0) {
		printk("WiFi connection timeout\n");
	}

	net_mgmt_del_event_callback(&wifi_mgmt_cb);
}

static void mqtt_evt_handler(struct mqtt_client *const client,
			     const struct mqtt_evt *evt)
{
	switch (evt->type) {
	case MQTT_EVT_CONNACK:
		if (evt->result == 0) {
			mqtt_connected = true;
			printk("MQTT connected\n");
		} else {
			printk("MQTT connect failed: %d\n", evt->result);
		}
		break;
	case MQTT_EVT_DISCONNECT:
		mqtt_connected = false;
		printk("MQTT disconnected: %d\n", evt->result);
		break;
	default:
		break;
	}
}

static void mqtt_broker_connect(void)
{
	struct sockaddr_in broker_addr = {
		.sin_family = AF_INET,
		.sin_port = htons(MQTT_PORT),
	};
	struct zsock_addrinfo hints = {
		.ai_family = AF_INET,
		.ai_socktype = SOCK_STREAM,
	};
	struct zsock_addrinfo *res;
	int ret;

	ret = zsock_getaddrinfo(MQTT_BROKER, NULL, &hints, &res);
	if (ret == 0 && res != NULL) {
		broker_addr.sin_addr = ((struct sockaddr_in *)res->ai_addr)->sin_addr;
		zsock_freeaddrinfo(res);
	} else {
		printk("DNS resolution failed for %s (err %d)\n", MQTT_BROKER, ret);
		return;
	}

	mqtt_client_init(&mqtt_client);
	mqtt_client.broker = (struct sockaddr *)&broker_addr;
	mqtt_client.evt_cb = mqtt_evt_handler;
	mqtt_client.client_id.utf8 = (uint8_t *)MQTT_CLIENTID;
	mqtt_client.client_id.size = strlen(MQTT_CLIENTID);
	mqtt_client.protocol_version = MQTT_VERSION_3_1_1;
	mqtt_client.rx_buf = mqtt_rx_buf;
	mqtt_client.rx_buf_size = sizeof(mqtt_rx_buf);
	mqtt_client.tx_buf = mqtt_tx_buf;
	mqtt_client.tx_buf_size = sizeof(mqtt_tx_buf);
	mqtt_client.transport.type = MQTT_TRANSPORT_NON_SECURE;

	printk("Connecting to MQTT broker %s:%d\n", MQTT_BROKER, MQTT_PORT);
	if (mqtt_connect(&mqtt_client) != 0) {
		printk("MQTT connect failed\n");
	}
}

static int publish_data(struct sensor_packet *pkt)
{
	struct mqtt_publish_param param;
	char payload[64];
	int len;

	len = snprintk(payload, sizeof(payload),
		       "{\"temp\":%d.%d,\"hum\":%d.%d}",
		       pkt->temp_val1, pkt->temp_val2,
		       pkt->hum_val1, pkt->hum_val2);

	param.message.topic.qos = MQTT_QOS_0_AT_MOST_ONCE;
	param.message.topic.topic.utf8 = (uint8_t *)MQTT_TOPIC;
	param.message.topic.topic.size = strlen(MQTT_TOPIC);
	param.message.payload.data = payload;
	param.message.payload.len = len;
	param.message_id = sys_rand32_get();
	param.dup_flag = 0U;
	param.retain_flag = 0U;

	return mqtt_publish(&mqtt_client, &param);
}

static int wait_for_mqtt(struct mqtt_client *client, int timeout_ms)
{
	if (client->transport.tcp.sock < 0) {
		return -1;
	}

	struct zsock_pollfd fds = {
		.fd = client->transport.tcp.sock,
		.events = ZSOCK_POLLIN,
	};

	int ret = zsock_poll(&fds, 1, timeout_ms);
	if (ret > 0) {
		mqtt_input(client);
	}
	return ret;
}

void mqtt_process_thread(void *, void *, void *)
{
	k_sleep(K_SECONDS(3));
	wifi_connect();
	if (wifi_connected) {
		mqtt_broker_connect();
	}

	while (1) {
		wait_for_mqtt(&mqtt_client, 100);

		int ret = mqtt_live(&mqtt_client);
		if (ret == 0) {
			mqtt_input(&mqtt_client);
		} else if (ret < 0 && ret != -EAGAIN) {
			printk("mqtt_live error: %d\n", ret);
		}

		if (mqtt_connected && k_sem_take(&g_data_ready, K_MSEC(500)) == 0) {
			k_mutex_lock(&g_data_mutex, K_FOREVER);
			struct sensor_packet pkt = g_sensor_data;
			k_mutex_unlock(&g_data_mutex);

			printk("STM32: Temp=%d.%d C  Humidity=%d.%d %%RH\n",
			       pkt.temp_val1, pkt.temp_val2,
			       pkt.hum_val1, pkt.hum_val2);

			if (mqtt_connected) {
				int ret = publish_data(&pkt);
				if (ret == 0) {
					printk("MQTT published\n");
				} else {
					printk("MQTT publish failed: %d\n", ret);
				}
			}
		}
	}
}

int uart_receiver_thread(void *, void *, void *)
{
	const struct device *uart = DEVICE_DT_GET(DT_NODELABEL(uart2));
	uint8_t buf[PKT_SIZE];
	int idx = 0;

	printk("ESP32 UART receiver started, waiting for STM32 data...\n");

	while (1) {
		uint8_t byte;
		if (uart_poll_in(uart, &byte) == 0) {
			if (idx == 0 && byte != PKT_HEADER) {
				continue;
			}
			buf[idx++] = byte;
			if (idx == PKT_SIZE) {
				struct sensor_packet pkt;
				if (packet_decode(buf, &pkt) == 0) {
					k_mutex_lock(&g_data_mutex, K_FOREVER);
					g_sensor_data = pkt;
					k_mutex_unlock(&g_data_mutex);
					k_sem_give(&g_data_ready);
				}
				idx = 0;
			}
		}
		k_yield();
	}
	return 0;
}

void wifi_mqtt_init(void)
{
	printk("Starting network threads...\n");
}

K_THREAD_DEFINE(uart_rx_tid, 1024, uart_receiver_thread, NULL, NULL, NULL, 5, 0, 0);
K_THREAD_DEFINE(mqtt_proc_tid, 2048, mqtt_process_thread, NULL, NULL, NULL, 5, 0, 0);
