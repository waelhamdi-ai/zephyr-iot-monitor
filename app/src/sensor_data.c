#include <sensor_data.h>

struct sensor_packet g_sensor_data;
K_MUTEX_DEFINE(g_data_mutex);
K_SEM_DEFINE(g_data_ready, 0, 1);
