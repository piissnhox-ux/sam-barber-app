import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:local_auth/local_auth.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

const String kAdminUrl = 'https://sam-barber-shop-ca.web.app/admin';
const String kAppointmentsApi =
    'https://firestore.googleapis.com/v1/projects/sam-barber-shop-ca/databases/(default)/documents/appointments?pageSize=100';

final FlutterLocalNotificationsPlugin _notifs = FlutterLocalNotificationsPlugin();
final FlutterTts _tts = FlutterTts();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Color(0xFF091628),
    statusBarIconBrightness: Brightness.light,
  ));

  const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
  const iosInit = DarwinInitializationSettings(
    requestAlertPermission: true,
    requestBadgePermission: true,
    requestSoundPermission: true,
  );
  await _notifs.initialize(const InitializationSettings(android: androidInit, iOS: iosInit));
  if (Platform.isAndroid) {
    await _notifs
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }
  await _tts.setLanguage('en-US');
  await _tts.setSpeechRate(0.48);
  await _tts.setVolume(1.0);
  if (Platform.isIOS) {
    await _tts.setSharedInstance(true);
    await _tts.setIosAudioCategory(
      IosTextToSpeechAudioCategory.playback,
      [
        IosTextToSpeechAudioCategoryOptions.allowBluetooth,
        IosTextToSpeechAudioCategoryOptions.mixWithOthers,
      ],
    );
  }

  runApp(const SamBarberApp());
}

class SamBarberApp extends StatelessWidget {
  const SamBarberApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sam Barber Admin',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF091628)),
        useMaterial3: true,
      ),
      home: const AdminHomePage(),
    );
  }
}

class AdminHomePage extends StatefulWidget {
  const AdminHomePage({super.key});

  @override
  State<AdminHomePage> createState() => _AdminHomePageState();
}

class _AdminHomePageState extends State<AdminHomePage> {
  late final WebViewController _controller;
  final LocalAuthentication _localAuth = LocalAuthentication();
  Timer? _pollTimer;
  final Set<String> _seenIds = <String>{};
  bool _initialLoaded = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFFF4F2ED))
      ..addJavaScriptChannel(
        'SamNativeAuth',
        onMessageReceived: (msg) async {
          bool ok = false;
          try {
            ok = await _localAuth.authenticate(
              localizedReason: 'Verify with Face ID or Passcode to open Settings',
              options: const AuthenticationOptions(
                biometricOnly: false,
                stickyAuth: true,
              ),
            );
          } catch (_) {
            ok = false;
          }
          await _controller.runJavaScript(
            'window.__samNativeAuthResult && window.__samNativeAuthResult(${ok ? "true" : "false"});',
          );
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onNavigationRequest: (req) {
            final uri = Uri.tryParse(req.url);
            if (uri != null && uri.host != 'sam-barber-shop-ca.web.app') {
              launchUrl(uri, mode: LaunchMode.externalApplication);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(kAdminUrl));

    _pollAppointments();
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) => _pollAppointments());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  String _monthDayPhrase(String dateStr) {
    final now = DateTime.now();
    final todayIso =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    if (dateStr == todayIso || dateStr.isEmpty) return 'today';
    final parts = dateStr.split('-');
    if (parts.length != 3) return '';
    final m = int.tryParse(parts[1]) ?? 0;
    final d = int.tryParse(parts[2]) ?? 0;
    if (m < 1 || m > 12 || d < 1 || d > 31) return '';
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December'
    ];
    String ord = '${d}th';
    if (d < 11 || d > 13) {
      final mod = d % 10;
      if (mod == 1) ord = '${d}st';
      if (mod == 2) ord = '${d}nd';
      if (mod == 3) ord = '${d}rd';
    }
    return 'on ${months[m - 1]} $ord';
  }

  Future<void> _pollAppointments() async {
    try {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
      final req = await client.getUrl(Uri.parse(kAppointmentsApi));
      final res = await req.close();
      if (res.statusCode != 200) {
        client.close();
        return;
      }
      final body = await res.transform(utf8.decoder).join();
      client.close();
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final docs = (decoded['documents'] as List<dynamic>?) ?? const [];

      final newlyAdded = <Map<String, String>>[];
      for (final item in docs) {
        final doc = item as Map<String, dynamic>;
        final namePath = (doc['name'] as String?) ?? '';
        final id = namePath.split('/').last;
        if (id.isEmpty) continue;
        final fields = (doc['fields'] as Map<String, dynamic>?) ?? const {};
        String str(String k) => (fields[k]?['stringValue'] as String?) ?? '';

        if (_initialLoaded && !_seenIds.contains(id)) {
          newlyAdded.add({
            'id': id,
            'name': str('name').isEmpty ? 'Customer' : str('name'),
            'services': str('services'),
            'date': str('date'),
            'time': str('time'),
          });
        }
        _seenIds.add(id);
      }
      _initialLoaded = true;

      if (newlyAdded.isNotEmpty) {
        final b = newlyAdded.first;
        const androidDetails = AndroidNotificationDetails(
          'sam_barber_bookings',
          'New Appointments',
          channelDescription: 'Alerts when a customer books an appointment',
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
        );
        const iosDetails = DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        );
        await _notifs.show(
          DateTime.now().millisecondsSinceEpoch % 100000,
          '✂️ New Booking: ${b['name']}',
          '${b['services']} · ${b['date']} at ${b['time']}',
          const NotificationDetails(android: androidDetails, iOS: iosDetails),
        );
        final phrase = _monthDayPhrase(b['date'] ?? '');
        await _tts.speak('New appointment from ${b['name']}, $phrase at ${b['time']}.');
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF091628),
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            WebViewWidget(controller: _controller),
            if (_loading)
              const Center(
                child: CircularProgressIndicator(color: Color(0xFFC81E2B)),
              ),
          ],
        ),
      ),
    );
  }
}
