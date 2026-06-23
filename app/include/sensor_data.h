#ifndef SENSOR_DATA_H
#define SENSOR_DATA_H

#include <zephyr/kernel.h>
#include <uart_comm.h>

extern struct sensor_packet g_sensor_data;
extern struct k_mutex g_data_mutex;
extern struct k_sem g_data_ready;

#endif
