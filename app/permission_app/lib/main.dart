import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:http/http.dart' as http;

// 전역 알림 플러그인
final FlutterLocalNotificationsPlugin notificationsPlugin =
    FlutterLocalNotificationsPlugin();

// 전역 상태 (알림 액션 처리용)
String? currentRequestId;
String? currentServerAddress; // HTTP 응답용 서버 주소
WebSocketChannel? globalChannel;
String? lastNotificationDecision; // 알림에서 처리한 결정 값
Function()? onRequestHandled; // 앱 UI 업데이트 콜백

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initNotifications();
  runApp(const PermissionApp());
}

// 알림 초기화
Future<void> initNotifications() async {
  const androidSettings =
      AndroidInitializationSettings('@mipmap/ic_launcher');
  const iosSettings = DarwinInitializationSettings();
  const settings =
      InitializationSettings(android: androidSettings, iOS: iosSettings);

  await notificationsPlugin.initialize(
    settings,
    onDidReceiveNotificationResponse: onNotificationAction,
    onDidReceiveBackgroundNotificationResponse: onBackgroundNotificationAction,
  );

  // Android 알림 채널 생성
  const androidChannel = AndroidNotificationChannel(
    'permission_channel',
    'Permission Requests',
    description: 'Claude Code permission request notifications',
    importance: Importance.high,
  );

  await notificationsPlugin
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(androidChannel);
}

// 알림 액션 핸들러 (포그라운드)
void onNotificationAction(NotificationResponse response) async {
  final action = response.actionId;

  // 버튼이 아닌 알림 자체 탭 - 앱으로 이동만 (처리는 앱에서)
  if (action == null || action.isEmpty) return;

  String decision = 'deny';
  if (action == 'allow' || action == 'allow_always') {
    decision = 'allow';
  }

  // 항상 SharedPreferences에서 정보 가져오기 (더 안정적)
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload(); // 캐시 새로고침 (중요!)
  final serverAddress = prefs.getString('server_address');
  final requestId = prefs.getString('current_request_id');

  if (requestId == null || serverAddress == null) return;

  // HTTP로 응답 전송 (가장 안정적인 방법)
  try {
    final host = serverAddress.split(':')[0];
    final url = Uri.parse('http://$host:8765/response');
    await http.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'request_id': requestId,
        'decision': decision,
      }),
    );
    await prefs.remove('current_request_id');
    await prefs.setString('last_decision', decision); // 결정 저장 (앱 복귀 시 사용)
    currentRequestId = null;
    lastNotificationDecision = decision;
    notificationsPlugin.cancel(0);
    onRequestHandled?.call();
  } catch (e) {
    // HTTP 실패 시 WebSocket 시도
    if (currentRequestId != null && globalChannel != null) {
      globalChannel!.sink.add(jsonEncode({
        'request_id': currentRequestId,
        'decision': decision,
      }));
      currentRequestId = null;
      lastNotificationDecision = decision;
      notificationsPlugin.cancel(0);
      await prefs.remove('current_request_id');
      await prefs.setString('last_decision', decision);
      onRequestHandled?.call();
    }
  }
}

// 백그라운드 알림 액션 핸들러 - top-level 함수여야 함
@pragma('vm:entry-point')
void onBackgroundNotificationAction(NotificationResponse response) async {
  // 백그라운드 isolate에서 Flutter 바인딩 초기화
  WidgetsFlutterBinding.ensureInitialized();

  final action = response.actionId;
  if (action == null || action.isEmpty) return;

  // SharedPreferences에서 서버 주소와 request_id 가져오기
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload(); // 캐시 새로고침 (중요!)
  final serverAddress = prefs.getString('server_address');
  final requestId = prefs.getString('current_request_id');

  if (serverAddress == null || requestId == null) return;

  String decision = 'deny';
  if (action == 'allow' || action == 'allow_always') {
    decision = 'allow';
  }

  // HTTP로 서버에 응답 전송
  try {
    final host = serverAddress.split(':')[0];
    final url = Uri.parse('http://$host:8765/response');
    await http.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'request_id': requestId,
        'decision': decision,
      }),
    );
    // request_id 제거 및 결정 저장
    await prefs.remove('current_request_id');
    await prefs.setString('last_decision', decision);
  } catch (e) {
    // 오류 무시 (백그라운드에서는 로깅 어려움)
  }
}

// 알림 표시 (액션 버튼 포함)
Future<void> showNotification(String title, String body) async {
  const androidDetails = AndroidNotificationDetails(
    'permission_channel',
    'Permission Requests',
    channelDescription: 'Claude Code permission request notifications',
    importance: Importance.high,
    priority: Priority.high,
    actions: <AndroidNotificationAction>[
      AndroidNotificationAction('allow_always', 'Always', showsUserInterface: false, cancelNotification: true),
      AndroidNotificationAction('deny', 'Deny', showsUserInterface: false, cancelNotification: true),
      AndroidNotificationAction('allow', 'Allow', showsUserInterface: false, cancelNotification: true),
    ],
  );
  const iosDetails =
      DarwinNotificationDetails(presentAlert: true, presentSound: true);
  const details =
      NotificationDetails(android: androidDetails, iOS: iosDetails);
  await notificationsPlugin.show(0, title, body, details);
}

class PermissionApp extends StatelessWidget {
  const PermissionApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Claude Permission',
      theme: ThemeData(primarySwatch: Colors.blue, useMaterial3: true),
      darkTheme: ThemeData.dark(useMaterial3: true),
      themeMode: ThemeMode.system,
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final TextEditingController _addressController = TextEditingController();
  bool _isConnecting = false;
  bool _isConnected = false;
  bool _keepAwake = false;
  WebSocketChannel? _channel;
  Map<String, dynamic>? _currentRequest;
  final List<Map<String, dynamic>> _history = [];
  Timer? _reconnectTimer;
  Timer? _pingTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadSettings();
    _requestNotificationPermission();
    // 알림 액션 처리 후 UI 업데이트 콜백 등록
    onRequestHandled = _onNotificationHandled;
  }

  void _onNotificationHandled() {
    // 알림에서 처리된 경우 앱 UI 업데이트
    if (_currentRequest != null) {
      final decision = lastNotificationDecision ?? 'allow';
      setState(() {
        _history.insert(0, {..._currentRequest!, 'decision': decision});
        _currentRequest = null;
      });
      lastNotificationDecision = null;
    }
  }

  Future<void> _requestNotificationPermission() async {
    final android = notificationsPlugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      await android.requestNotificationsPermission();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 앱이 백그라운드로 갈 때도 연결 유지
    if (state == AppLifecycleState.paused) {
      // 연결이 되어 있으면 ping 시작하여 연결 유지
      _startPing();
    } else if (state == AppLifecycleState.resumed) {
      _stopPing();
      // 연결이 끊어졌으면 재연결
      if (_isConnecting && !_isConnected) {
        _connect();
      }
      // 백그라운드에서 처리되었는지 확인
      _checkIfHandledInBackground();
    }
  }

  Future<void> _checkIfHandledInBackground() async {
    if (_currentRequest == null) return;

    final prefs = await SharedPreferences.getInstance();
    await prefs.reload(); // 캐시 새로고침
    final savedRequestId = prefs.getString('current_request_id');
    final lastDecision = prefs.getString('last_decision');

    // SharedPreferences에 request_id가 없으면 백그라운드에서 처리된 것
    if (savedRequestId == null) {
      setState(() {
        _history.insert(0, {..._currentRequest!, 'decision': lastDecision ?? 'allow'});
        _currentRequest = null;
      });
      // last_decision 정리
      await prefs.remove('last_decision');
    }
  }

  void _startPing() {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      if (_channel != null && _isConnected) {
        try {
          _channel!.sink.add(jsonEncode({'type': 'ping'}));
        } catch (_) {
          _handleDisconnect();
        }
      }
    });
  }

  void _stopPing() {
    _pingTimer?.cancel();
    _pingTimer = null;
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _addressController.text =
        prefs.getString('server_address') ?? '192.168.0.10:8766';
    setState(() {});
  }

  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('server_address', _addressController.text);
  }

  void _connect() {
    if (_isConnected) return;

    setState(() {
      _isConnecting = true;
    });

    _saveSettings();

    try {
      final address = _addressController.text.trim();
      _channel = WebSocketChannel.connect(Uri.parse('ws://$address'));
      globalChannel = _channel;

      _channel!.stream.listen(
        (message) async {
          final data = jsonDecode(message);
          if (data['type'] == 'permission_request') {
            currentRequestId = data['request_id'];
            // 백그라운드 핸들러용으로 SharedPreferences에 request_id 저장
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString('current_request_id', data['request_id']);

            final toolInput = data['tool_input'];
            String body = data['tool_name'] ?? 'Unknown';
            if (toolInput is Map && toolInput['command'] != null) {
              body = toolInput['command'].toString();
            } else if (toolInput is Map && toolInput['file_path'] != null) {
              body = toolInput['file_path'].toString();
            }
            showNotification('Claude Permission', body);
            setState(() {
              _currentRequest = Map<String, dynamic>.from(data);
            });
          } else if (data['type'] == 'pong') {
            // ping 응답 - 연결 유지
          }
        },
        onError: (error) {
          _handleDisconnect();
        },
        onDone: () {
          _handleDisconnect();
        },
      );

      setState(() {
        _isConnected = true;
      });
    } catch (e) {
      _handleDisconnect();
    }
  }

  void _handleDisconnect() {
    setState(() {
      _isConnected = false;
    });
    _channel = null;
    globalChannel = null;

    // 자동 재연결 (연결 시도 중인 경우에만)
    if (_isConnecting) {
      _reconnectTimer?.cancel();
      _reconnectTimer = Timer(const Duration(seconds: 5), () {
        if (_isConnecting && !_isConnected) {
          _connect();
        }
      });
    }
  }

  void _disconnect() {
    _reconnectTimer?.cancel();
    _pingTimer?.cancel();
    _channel?.sink.close();
    _channel = null;
    globalChannel = null;
    setState(() {
      _isConnecting = false;
      _isConnected = false;
      _currentRequest = null;
    });
  }

  void _toggleKeepAwake() async {
    setState(() {
      _keepAwake = !_keepAwake;
    });
    if (_keepAwake) {
      await WakelockPlus.enable();
    } else {
      await WakelockPlus.disable();
    }
  }

  void _respond(String decision) async {
    if (_currentRequest == null || _channel == null) return;

    _channel!.sink.add(jsonEncode({
      'request_id': _currentRequest!['request_id'],
      'decision': decision,
    }));

    // 알림 닫기
    notificationsPlugin.cancel(0);
    currentRequestId = null;

    // SharedPreferences에서도 request_id 제거 (중요!)
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('current_request_id');

    setState(() {
      _history.insert(0, {..._currentRequest!, 'decision': decision});
      _currentRequest = null;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reconnectTimer?.cancel();
    _pingTimer?.cancel();
    _channel?.sink.close();
    _addressController.dispose();
    WakelockPlus.disable();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Claude Permission'),
        actions: [
          // 화면 유지 토글
          IconButton(
            icon: Icon(_keepAwake ? Icons.light_mode : Icons.light_mode_outlined),
            onPressed: _toggleKeepAwake,
            tooltip: _keepAwake ? 'Screen always on' : 'Screen auto off',
          ),
          // 연결 상태 아이콘
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Icon(
              _isConnected
                  ? Icons.cloud_done
                  : (_isConnecting ? Icons.cloud_queue : Icons.cloud_off),
              color: _isConnected
                  ? Colors.green
                  : (_isConnecting ? Colors.orange : Colors.grey),
            ),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 서버 설정 카드
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Server',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _addressController,
                      decoration: const InputDecoration(
                        labelText: 'Server (IP:Port)',
                        border: OutlineInputBorder(),
                        hintText: '192.168.0.10:8766',
                      ),
                      enabled: !_isConnecting,
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _isConnecting ? _disconnect : _connect,
                        icon: Icon(_isConnecting ? Icons.stop : Icons.play_arrow),
                        label: Text(_isConnecting ? 'Disconnect' : 'Connect'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor:
                              _isConnecting ? Colors.red : Colors.green,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                    if (_isConnecting) ...[
                      const SizedBox(height: 8),
                      Text(
                        _isConnected ? 'Connected to server' : 'Connecting...',
                        style: TextStyle(
                          color: _isConnected ? Colors.green : Colors.orange,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 권한 요청 카드
            if (_currentRequest != null)
              Card(
                color: Colors.orange.shade50,
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.warning, color: Colors.orange.shade700),
                          const SizedBox(width: 8),
                          const Text('Permission Request',
                              style: TextStyle(
                                  fontSize: 18, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text('Tool: ${_currentRequest!['tool_name']}',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade200,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          _formatInput(_currentRequest!['tool_input']),
                          style: const TextStyle(fontFamily: 'monospace'),
                          maxLines: 5,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () => _respond('allow'),
                              icon: const Icon(Icons.check_circle, size: 18),
                              label: const Text('Always', style: TextStyle(fontSize: 12)),
                              style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.blue,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12)),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () => _respond('deny'),
                              icon: const Icon(Icons.close, size: 18),
                              label: const Text('Deny', style: TextStyle(fontSize: 12)),
                              style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.red,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12)),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () => _respond('allow'),
                              icon: const Icon(Icons.check, size: 18),
                              label: const Text('Allow', style: TextStyle(fontSize: 12)),
                              style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.green,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

            // 대기 중 카드
            if (_currentRequest == null && _isConnected)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(32.0),
                  child: Column(
                    children: const [
                      Icon(Icons.hourglass_empty, size: 48, color: Colors.grey),
                      SizedBox(height: 12),
                      Text('Waiting for requests...',
                          style: TextStyle(color: Colors.grey)),
                    ],
                  ),
                ),
              ),

            // 히스토리 리스트
            if (_history.isNotEmpty)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text('History',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: _history.length,
                        itemBuilder: (_, i) {
                          final item = _history[i];
                          final ok = item['decision'] == 'allow';
                          return Card(
                            child: ListTile(
                              leading: Icon(
                                  ok ? Icons.check_circle : Icons.cancel,
                                  color: ok ? Colors.green : Colors.red),
                              title: Text(item['tool_name'] ?? ''),
                              subtitle: Text(_formatInput(item['tool_input']),
                                  maxLines: 1, overflow: TextOverflow.ellipsis),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _formatInput(dynamic input) {
    if (input == null) return '';
    if (input is Map && input['command'] != null) {
      return input['command'].toString();
    }
    if (input is Map && input['file_path'] != null) {
      return input['file_path'].toString();
    }
    return input.toString();
  }
}
