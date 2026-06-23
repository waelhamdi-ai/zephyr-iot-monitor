#ifndef UART_COMM_H
#define UART_COMM_H

#include <zephyr/kernel.h>
#include <stdint.h>

#define PKT_HEADER 0x55
#define PKT_FOOTER 0xAA
#define PKT_SIZE   10

struct sensor_packet {
	int16_t temp_val1;
	int16_t temp_val2;
	int16_t hum_val1;
	int16_t hum_val2;
};

void packet_encode(uint8_t *buf, const struct sensor_packet *pkt);
int  packet_decode(const uint8_t *buf, struct sensor_packet *pkt);

#endif
