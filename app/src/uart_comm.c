#include <uart_comm.h>

void packet_encode(uint8_t *buf, const struct sensor_packet *pkt)
{
	buf[0] = PKT_HEADER;
	buf[1] = pkt->temp_val1 >> 8;
	buf[2] = pkt->temp_val1 & 0xFF;
	buf[3] = pkt->temp_val2 >> 8;
	buf[4] = pkt->temp_val2 & 0xFF;
	buf[5] = pkt->hum_val1 >> 8;
	buf[6] = pkt->hum_val1 & 0xFF;
	buf[7] = pkt->hum_val2 >> 8;
	buf[8] = pkt->hum_val2 & 0xFF;
	buf[9] = PKT_FOOTER;
}

int packet_decode(const uint8_t *buf, struct sensor_packet *pkt)
{
	if (buf[0] != PKT_HEADER || buf[9] != PKT_FOOTER) {
		return -1;
	}
	pkt->temp_val1 = (buf[1] << 8) | buf[2];
	pkt->temp_val2 = (buf[3] << 8) | buf[4];
	pkt->hum_val1  = (buf[5] << 8) | buf[6];
	pkt->hum_val2  = (buf[7] << 8) | buf[8];
	return 0;
}
