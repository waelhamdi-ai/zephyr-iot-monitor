import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import 'database_helper.dart';

void main() {
  runApp(const SensorApp());
}

class SensorApp extends StatelessWidget {
  const SensorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sensor Monitor',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.teal,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const MainScreen(),
    );
  }
}

class _SensorReading {
  final double temp;
  final double hum;
  final DateTime time;
  _SensorReading(this.temp, this.hum, this.time);
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _tabIndex = 0;

  final _liveKey = GlobalKey<_LiveScreenState>();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tabIndex,
        children: [
          LiveScreen(key: _liveKey),
          const HistoryScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.sensors), label: 'Live'),
          NavigationDestination(icon: Icon(Icons.history), label: 'History'),
        ],
      ),
    );
  }
}

class LiveScreen extends StatefulWidget {
  const LiveScreen({super.key});

  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends State<LiveScreen>
    with SingleTickerProviderStateMixin {
  String _status = 'Connecting...';
  double _temp = 0;
  double _hum = 0;
  bool _connected = false;
  String _lastUpdate = '--';
  final List<_SensorReading> _recent = [];
  final _db = DatabaseHelper();
  late AnimationController _pulseController;

  MqttServerClient? _client;
  Timer? _reconnectTimer;
  int _totalCount = 0;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
    _loadCount();
    _connect();
  }

  Future<void> _loadCount() async {
    final c = await _db.getReadingCount();
    if (mounted) setState(() => _totalCount = c);
  }

  Future<void> _connect() async {
    final client = MqttServerClient(
      'broker.hivemq.com',
      'flutter_${DateTime.now().millisecondsSinceEpoch}',
    );
    client.port = 1883;
    client.logging(on: false);
    client.keepAlivePeriod = 60;
    client.setProtocolV311();
    client.autoReconnect = true;

    final connMsg = MqttConnectMessage()
        .withClientIdentifier(client.clientIdentifier)
        .startClean()
        .withWillQos(MqttQos.atMostOnce);
    client.connectionMessage = connMsg;

    try {
      await client.connect();
    } catch (e) {
      setState(() => _status = 'Connection failed');
      _scheduleReconnect();
      return;
    }

    if (client.connectionStatus?.state == MqttConnectionState.connected) {
      _client = client;
      setState(() {
        _status = 'Connected';
        _connected = true;
      });
      client.subscribe('sensors/environment', MqttQos.atMostOnce);
      client.updates?.listen(_onMessage);
    } else {
      setState(() => _status = 'Connection failed');
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 5), () {
      setState(() => _status = 'Reconnecting...');
      _connect();
    });
  }

  void _onMessage(List<MqttReceivedMessage<MqttMessage>> messages) {
    for (final msg in messages) {
      final payload = msg.payload as MqttPublishMessage;
      final data = utf8.decode(payload.payload.message);
      try {
        final json = jsonDecode(data) as Map<String, dynamic>;
        final temp = (json['temp'] as num).toDouble();
        final hum = (json['hum'] as num).toDouble();
        final now = DateTime.now();
        _db.insertReading(temp, hum, now);
        _db.trimOldReadings(5000);
        setState(() {
          _temp = temp;
          _hum = hum;
          _totalCount++;
          _lastUpdate = '${now.hour}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
          _status = 'Receiving';
          _connected = true;
          _recent.add(_SensorReading(temp, hum, now));
          if (_recent.length > 20) _recent.removeAt(0);
        });
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _reconnectTimer?.cancel();
    _client?.disconnect();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final w = MediaQuery.of(context).size.width;
    final narrow = w < 420;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Environmental Monitor'),
        centerTitle: true,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: _ConnectionDot(connected: _connected),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(narrow ? 16 : 24),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _SensorGauge(
                    label: 'Temperature',
                    value: _temp,
                    unit: '°C',
                    color: Colors.orange,
                    icon: Icons.thermostat,
                    pulseController: _pulseController,
                  ),
                ),
                SizedBox(width: narrow ? 12 : 16),
                Expanded(
                  child: _SensorGauge(
                    label: 'Humidity',
                    value: _hum,
                    unit: '%',
                    color: Colors.lightBlue,
                    icon: Icons.water_drop,
                    pulseController: _pulseController,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            _SparklineChart(history: _recent, color: Colors.teal),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.access_time, size: 14, color: theme.colorScheme.onSurfaceVariant),
                const SizedBox(width: 6),
                Text('Last update: $_lastUpdate',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    )),
                const SizedBox(width: 16),
                Icon(Icons.storage, size: 14, color: theme.colorScheme.onSurfaceVariant),
                const SizedBox(width: 6),
                Text('$_totalCount readings',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    )),
              ],
            ),
            const SizedBox(height: 24),
            _StatusFooter(status: _status, connected: _connected, theme: theme),
          ],
        ),
      ),
    );
  }
}

class _ConnectionDot extends StatelessWidget {
  final bool connected;
  const _ConnectionDot({required this.connected});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(
        begin: connected ? Colors.green : Colors.red,
        end: connected ? Colors.greenAccent : Colors.redAccent,
      ),
      duration: const Duration(milliseconds: 800),
      builder: (_, color, __) {
        return Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            boxShadow: [
              BoxShadow(
                color: (connected ? Colors.green : Colors.red).withValues(alpha: 0.4),
                blurRadius: 6,
                spreadRadius: 1,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SensorGauge extends StatelessWidget {
  final String label;
  final double value;
  final String unit;
  final Color color;
  final IconData icon;
  final AnimationController pulseController;

  const _SensorGauge({
    required this.label,
    required this.value,
    required this.unit,
    required this.color,
    required this.icon,
    required this.pulseController,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedBuilder(
      animation: pulseController,
      builder: (_, child) {
        final pulse = 0.95 + 0.05 * pulseController.value;
        return Transform.scale(scale: pulse, child: child);
      },
      child: Card(
        elevation: 6,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                theme.colorScheme.surface,
                color.withValues(alpha: 0.08),
              ],
            ),
          ),
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 28, color: color),
              const SizedBox(height: 12),
              Text(label, style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              )),
              const SizedBox(height: 8),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: value == 0 && label == 'Temperature' ? 0 : value),
                duration: const Duration(milliseconds: 600),
                curve: Curves.easeOutCubic,
                builder: (_, v, __) {
                  final txt = value == 0 && label == 'Temperature' ? '--' : v.toStringAsFixed(1);
                  return Text(
                    '$txt $unit',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: color,
                      fontWeight: FontWeight.bold,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SparklineChart extends StatelessWidget {
  final List<_SensorReading> history;
  final Color color;

  const _SparklineChart({required this.history, required this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tempValues = history.map((r) => r.temp).toList();
    final humValues = history.map((r) => r.hum).toList();
    final hasData = history.length >= 2;

    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Recent Readings', style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            )),
            const SizedBox(height: 16),
            SizedBox(
              height: 100,
              child: hasData
                  ? CustomPaint(
                      size: Size.infinite,
                      painter: _SparklinePainter(
                        tempValues: tempValues,
                        humValues: humValues,
                        tempColor: Colors.orange,
                        humColor: Colors.lightBlue,
                        gridColor: theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
                      ),
                    )
                  : Center(
                      child: Text('Waiting for data...', style: theme.textTheme.bodySmall),
                    ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _LegendDot(color: Colors.orange, label: 'Temp'),
                const SizedBox(width: 24),
                _LegendDot(color: Colors.lightBlue, label: 'Humidity'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(
          color: color, shape: BoxShape.circle,
        )),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(fontSize: 11, color: color)),
      ],
    );
  }
}

class _SparklinePainter extends CustomPainter {
  final List<double> tempValues;
  final List<double> humValues;
  final Color tempColor;
  final Color humColor;
  final Color gridColor;

  _SparklinePainter({
    required this.tempValues,
    required this.humValues,
    required this.tempColor,
    required this.humColor,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.5;
    for (double y = size.height / 4; y < size.height; y += size.height / 4) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    _drawLine(canvas, size, tempValues, tempColor);
    _drawLine(canvas, size, humValues, humColor);
  }

  void _drawLine(Canvas canvas, Size size, List<double> values, Color color) {
    if (values.length < 2) return;
    final mn = values.reduce(min);
    final mx = values.reduce(max);
    final range = mx == mn ? 1.0 : mx - mn;
    final path = Path();
    final stepX = size.width / (values.length - 1);

    for (int i = 0; i < values.length; i++) {
      final x = i * stepX;
      final y = size.height - ((values[i] - mn) / range) * (size.height - 16) - 8;
      if (i == 0) { path.moveTo(x, y); }
      else { path.lineTo(x, y); }
    }

    canvas.drawPath(path, Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round);

    final dotPaint = Paint()..color = color;
    final lastX = (values.length - 1) * stepX;
    final lastY = size.height - ((values.last - mn) / range) * (size.height - 16) - 8;
    canvas.drawCircle(Offset(lastX, lastY), 4, dotPaint);
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter old) => true;
}

class _StatusFooter extends StatelessWidget {
  final String status;
  final bool connected;
  final ThemeData theme;

  const _StatusFooter({
    required this.status,
    required this.connected,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: connected ? Colors.green : Colors.red,
              boxShadow: [
                BoxShadow(
                  color: (connected ? Colors.green : Colors.red).withValues(alpha: 0.5),
                  blurRadius: 4,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(status, style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          )),
          const SizedBox(width: 12),
          Text('broker.hivemq.com:1883', style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
          )),
        ],
      ),
    );
  }
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _db = DatabaseHelper();
  List<Map<String, dynamic>> _readings = [];
  bool _loading = true;
  int _total = 0;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    final readings = await _db.getReadings(limit: 200);
    final total = await _db.getReadingCount();
    if (mounted) {
      setState(() {
        _readings = readings;
        _total = total;
        _loading = false;
      });
    }
  }

  Map<String, List<Map<String, dynamic>>> _groupByDate() {
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final r in _readings) {
      final dt = DateTime.parse(r['recorded_at'] as String);
      final key = '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
      groups.putIfAbsent(key, () => []).add(r);
    }
    return groups;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        centerTitle: true,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Text('$_total total', style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            )),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _readings.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.history, size: 64, color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.3)),
                      const SizedBox(height: 16),
                      Text('No readings yet', style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      )),
                      const SizedBox(height: 8),
                      Text('Data will appear here once received', style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                      )),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _HistoryChart(readings: _readings),
                      const SizedBox(height: 16),
                      ..._buildDateGroups(theme),
                    ],
                  ),
                ),
    );
  }

  List<Widget> _buildDateGroups(ThemeData theme) {
    final groups = _groupByDate();
    final widgets = <Widget>[];

    for (final entry in groups.entries) {
      widgets.add(Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 4),
        child: Text(entry.key, style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w600,
        )),
      ));

      for (final r in entry.value) {
        final dt = DateTime.parse(r['recorded_at'] as String);
        final time = '${dt.hour}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}';
        final temp = (r['temp'] as num).toDouble();
        final hum = (r['hum'] as num).toDouble();

        widgets.add(Card(
          margin: const EdgeInsets.symmetric(vertical: 3),
          child: ListTile(
            dense: true,
            leading: Icon(Icons.circle, size: 8, color: theme.colorScheme.primary),
            title: Text('$temp °C  /  $hum %RH',
                style: theme.textTheme.bodyMedium),
            trailing: Text(time, style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            )),
          ),
        ));
      }
    }
    return widgets;
  }
}

class _HistoryChart extends StatelessWidget {
  final List<Map<String, dynamic>> readings;
  const _HistoryChart({required this.readings});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tempValues = readings.map((r) => (r['temp'] as num).toDouble()).toList();
    final humValues = readings.map((r) => (r['hum'] as num).toDouble()).toList();

    if (readings.length < 2) return const SizedBox.shrink();

    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('All History', style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            )),
            const SizedBox(height: 12),
            SizedBox(
              height: 140,
              child: CustomPaint(
                size: Size.infinite,
                painter: _SparklinePainter(
                  tempValues: tempValues.reversed.toList(),
                  humValues: humValues.reversed.toList(),
                  tempColor: Colors.orange,
                  humColor: Colors.lightBlue,
                  gridColor: theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _LegendDot(color: Colors.orange, label: 'Temp'),
                const SizedBox(width: 24),
                _LegendDot(color: Colors.lightBlue, label: 'Humidity'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
