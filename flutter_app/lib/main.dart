import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:local_auth/local_auth.dart';
import 'package:url_launcher/url_launcher.dart';

import 'firestore_api.dart';

const Color kNavy = Color(0xFF0F223D);
const Color kNavyDeep = Color(0xFF091628);
const Color kRed = Color(0xFFC81E2B);
const Color kBg = Color(0xFFF4F2ED);
const Color kGold = Color(0xFFFFD369);
const Color kGreen = Color(0xFF147D4B);

final FlutterLocalNotificationsPlugin _notifs = FlutterLocalNotificationsPlugin();
final FlutterTts _tts = FlutterTts();
final AudioPlayer _chimePlayer = AudioPlayer();
final AudioPlayer _voicePlayer = AudioPlayer();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp();
  } catch (_) {}
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: kNavyDeep,
    statusBarIconBrightness: Brightness.light,
  ));

  const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
  const iosInit = DarwinInitializationSettings(
    requestAlertPermission: true,
    requestBadgePermission: true,
    requestSoundPermission: true,
  );
  await _notifs.initialize(const InitializationSettings(android: androidInit, iOS: iosInit));
  await _notifs
      .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
      ?.requestNotificationsPermission();

  await _tts.setLanguage('en-US');
  await _tts.setSpeechRate(0.48);
  await _tts.setVolume(1.0);

  runApp(const SamBarberNativeApp());
}

class SamBarberNativeApp extends StatelessWidget {
  const SamBarberNativeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sam Barber',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        scaffoldBackgroundColor: kBg,
        colorScheme: ColorScheme.fromSeed(seedColor: kNavy),
        useMaterial3: true,
      ),
      home: const AdminShellPage(),
    );
  }
}

Map<String, dynamic> _defaultConfig() => {
      'shopName': 'Sam Barber Shop',
      'address': '9632 Emerald Oak Dr #F, Elk Grove, CA 95624',
      'phone': '(916) 479-6439',
      'email': 'sambarber076@gmail.com',
      'mapsUrl': 'https://maps.google.com/?q=9632+Emerald+Oak+Dr+%23F+Elk+Grove+CA+95624',
      'facebookUrl': 'https://www.facebook.com/profile.php?id=61596510823009',
      'webhookUrl': '',
      'webhookEnabled': false,
      'payments': ['Cash', 'Zelle', 'Venmo', 'Check'],
      'barbers': ['Sam (Master Barber)', 'Station 2 Barber', 'Station 3 Barber'],
      'promoEnabled': true,
      'promoAmount': 10,
      'promoText': '🎉 Grand Opening Special — \$10 Off for Haircut',
      'hours': [
        {'day': 0, 'label': 'Sunday', 'closed': false, 'open': 10, 'close': 17},
        {'day': 1, 'label': 'Monday', 'closed': true, 'open': 10, 'close': 18},
        {'day': 2, 'label': 'Tuesday', 'closed': false, 'open': 10, 'close': 18},
        {'day': 3, 'label': 'Wednesday', 'closed': false, 'open': 10, 'close': 18},
        {'day': 4, 'label': 'Thursday', 'closed': false, 'open': 10, 'close': 18},
        {'day': 5, 'label': 'Friday', 'closed': false, 'open': 10, 'close': 18},
        {'day': 6, 'label': 'Saturday', 'closed': false, 'open': 10, 'close': 18},
      ],
      'services': [
        {'id': 'classic', 'name': 'Classic Haircut', 'price': 30, 'duration': '30 min', 'isHaircut': true},
        {'id': 'regular', 'name': 'Regular Haircut', 'price': 30, 'duration': '30 min', 'isHaircut': true},
        {'id': 'fade', 'name': 'Fade Cut', 'price': 30, 'duration': '35 min', 'isHaircut': true},
        {'id': 'taper', 'name': 'Low Taper Fade', 'price': 30, 'duration': '35 min', 'isHaircut': true},
        {'id': 'kid', 'name': 'Kid Haircut (Under 10)', 'price': 25, 'duration': '25 min', 'isHaircut': true},
        {'id': 'beard', 'name': 'Beard Trim', 'price': 15, 'duration': '15 min', 'isHaircut': false},
        {'id': 'wash', 'name': 'Hair Wash', 'price': 5, 'duration': '10 min', 'isHaircut': false},
        {'id': 'color', 'name': 'Men Colors', 'price': 40, 'duration': '45 min', 'isHaircut': false},
      ],
      'images': {
        'logo': 'assets/logo.png',
        'banner': 'assets/banner.png',
        'exterior': 'assets/exterior.png',
        'interior1': 'assets/interior-1.png',
        'interior2': 'assets/interior-2.png',
        'interior3': 'assets/interior-3.png',
      },
      'security': {
        'lockEnabled': true,
        'pin': '1234',
      },
    };

class AdminShellPage extends StatefulWidget {
  const AdminShellPage({super.key});

  @override
  State<AdminShellPage> createState() => _AdminShellPageState();
}

class _AdminShellPageState extends State<AdminShellPage> {
  final LocalAuthentication _localAuth = LocalAuthentication();
  final ScrollController _scrollCtrl = ScrollController();
  final TextEditingController _unlockPinCtrl = TextEditingController();
  String? _unlockPinErr;

  int _tabIndex = 0; // 0: Today, 1: All + Calendar, 2: Services & Hours
  bool _menuOpen = false;
  bool _soundOn = true;
  bool _settingsUnlocked = false;
  String _pinCode = '1234';
  bool _lockEnabled = true;

  Map<String, dynamic> _config = _defaultConfig();
  List<Map<String, dynamic>> _bookings = [];
  final Set<String> _seenIds = {};
  Map<String, int> _cancelStreaks = {};
  bool _initialLoaded = false;
  Timer? _pollTimer;
  Timer? _autoSaveTimer;
  bool _autoSaving = false;

  // Filters
  String _search = '';
  String _barberFilter = 'ALL';
  String _statusFilter = 'ALL';

  // Calendar state
  int _calYear = DateTime.now().year;
  int _calMonth = DateTime.now().month;
  String _calSelectedDate = '';

  // Floating banner & highlight
  Map<String, dynamic>? _toastBooking;
  String? _highlightedId;
  Timer? _highlightTimer;

  // Voice list
  List<Map<String, String>> _enVoices = [];
  String _selectedVoiceName = '';

  String get _todayIso {
    final n = DateTime.now();
    return '${n.year.toString().padLeft(4, '0')}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
  }

  @override
  void initState() {
    super.initState();
    _loadVoices();
    _refreshAll();
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) => _pollBookings());
    _initPushNotifications();
  }

  Future<void> _initPushNotifications() async {
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      final token = await messaging.getToken();
      final plat = defaultTargetPlatform == TargetPlatform.iOS
          ? 'ios'
          : (defaultTargetPlatform == TargetPlatform.android ? 'android' : 'web');
      if (token != null && token.isNotEmpty) {
        await FirestoreApi.saveFcmToken(token, plat);
      }
      messaging.onTokenRefresh.listen((newToken) {
        if (newToken.isNotEmpty) FirestoreApi.saveFcmToken(newToken, plat);
      });
    } catch (_) {
      // AltStore free Apple IDs do not have APNs entitlement; silently skip push setup.
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _highlightTimer?.cancel();
    _autoSaveTimer?.cancel();
    _scrollCtrl.dispose();
    _unlockPinCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadVoices() async {
    try {
      final raw = await _tts.getVoices;
      if (raw is List) {
        final list = <Map<String, String>>[];
        for (final v in raw) {
          if (v is Map) {
            final name = (v['name'] ?? '').toString();
            final locale = (v['locale'] ?? '').toString();
            if (locale.toLowerCase().startsWith('en') && name.isNotEmpty) {
              list.add({'name': name, 'locale': locale});
            }
          }
        }
        if (mounted) setState(() => _enVoices = list);
      }
    } catch (_) {}
  }

  Future<void> _refreshAll() async {
    final cfg = await FirestoreApi.fetchShopConfig();
    if (cfg != null && mounted) {
      setState(() {
        _config = {..._defaultConfig(), ...cfg};
        final sec = _config['security'];
        if (sec is Map) {
          _lockEnabled = sec['lockEnabled'] != false;
          final p = (sec['pin'] ?? '').toString().trim();
          if (p.isNotEmpty) _pinCode = p;
        }
      });
    }
    await _pollBookings();
  }

  Future<void> _pollBookings() async {
    final list = await FirestoreApi.fetchAppointments();
    final streaks = await FirestoreApi.fetchCustomerCancelStreaks();
    if (!mounted) return;
    final newlyAdded = <Map<String, dynamic>>[];
    for (final b in list) {
      final id = (b['id'] ?? '').toString();
      if (_initialLoaded && id.isNotEmpty && !_seenIds.contains(id)) {
        newlyAdded.add(b);
      }
      if (id.isNotEmpty) _seenIds.add(id);
    }
    _initialLoaded = true;
    setState(() {
      _bookings = list;
      _cancelStreaks = streaks;
    });

    if (newlyAdded.isNotEmpty) {
      _onNewBooking(newlyAdded.first);
    }
  }

  String _monthDayPhrase(String dateStr) {
    if (dateStr.isEmpty || dateStr == _todayIso) return 'today';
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

  Future<void> _speak(String text, {bool withChime = false}) async {
    if (!_soundOn) return;
    try {
      if (withChime) {
        await _chimePlayer.stop();
        await _chimePlayer.play(AssetSource('chime.wav'), volume: 1.0);
        await Future.delayed(const Duration(milliseconds: 620));
      }
      if (_selectedVoiceName.isEmpty) {
        try {
          await _voicePlayer.stop();
          final ttsUrl = 'https://translate.google.com/translate_tts?ie=UTF-8&tl=en&client=tw-ob&q=${Uri.encodeComponent(text)}';
          await _voicePlayer.play(UrlSource(ttsUrl), volume: 1.0);
          return;
        } catch (_) {}
      }
      await _tts.stop();
      if (_selectedVoiceName.isNotEmpty) {
        final match = _enVoices.where((v) => v['name'] == _selectedVoiceName).toList();
        if (match.isNotEmpty) {
          await _tts.setVoice({'name': match.first['name']!, 'locale': match.first['locale']!});
        }
      }
      await _tts.speak(text);
    } catch (_) {}
  }

  Future<void> _onNewBooking(Map<String, dynamic> b) async {
    setState(() => _toastBooking = b);
    final bDate = (b['date'] ?? '').toString();
    if (_tabIndex == 1 || (_tabIndex == 0 && bDate == _todayIso)) {
      _setHighlight((b['id'] ?? '').toString(), const Duration(seconds: 30));
    }
    if (_soundOn) {
      try {
        await _notifs.show(
          DateTime.now().millisecondsSinceEpoch % 100000,
          '✂️ New Booking: ${b['name'] ?? 'Customer'}',
          '${b['services'] ?? ''} · $bDate at ${b['time'] ?? ''}',
          const NotificationDetails(
            android: AndroidNotificationDetails(
              'sam_barber_bookings',
              'New Appointments',
              importance: Importance.max,
              priority: Priority.high,
            ),
            iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
          ),
        );
      } catch (_) {}
      final phrase = _monthDayPhrase(bDate);
      await _speak('New appointment from ${b['name'] ?? 'Customer'}, $phrase at ${b['time'] ?? ''}.', withChime: true);
    }
  }

  void _setHighlight(String id, Duration dur) {
    _highlightTimer?.cancel();
    setState(() => _highlightedId = id);
    _highlightTimer = Timer(dur, () {
      if (mounted) setState(() => _highlightedId = null);
    });
  }

  void _handleViewToast() {
    final b = _toastBooking;
    setState(() => _toastBooking = null);
    if (b == null) return;
    final bDate = (b['date'] ?? '').toString();
    if (bDate.isNotEmpty && bDate != _todayIso) {
      final parts = bDate.split('-');
      if (parts.length == 3) {
        _calYear = int.tryParse(parts[0]) ?? _calYear;
        _calMonth = int.tryParse(parts[1]) ?? _calMonth;
      }
      setState(() {
        _tabIndex = 1;
        _settingsUnlocked = false;
        _calSelectedDate = bDate;
      });
    } else {
      setState(() {
        _tabIndex = 0;
        _settingsUnlocked = false;
      });
    }
    _setHighlight((b['id'] ?? '').toString(), const Duration(seconds: 10));
  }

  String _maskPhone(dynamic p) {
    final s = (p ?? '').toString().trim();
    if (s.isEmpty || s == 'Walk-in' || s == 'Not provided') return s.isEmpty ? '—' : s;
    final digits = s.replaceAll(RegExp(r'\D'), '');
    return digits.length >= 3 ? '****${digits.substring(digits.length - 3)}' : s;
  }

  String _phoneKey(dynamic p) {
    final s = (p ?? '').toString().trim();
    if (s.isEmpty || s == 'Walk-in' || s == 'Not provided') return '';
    final digits = s.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 7) return '';
    return digits.length > 10 ? digits.substring(digits.length - 10) : digits;
  }

  Future<void> _updateCustomerStreakForStatus(dynamic phone, String prevStatus, String nextStatus, {String name = ''}) async {
    final pk = _phoneKey(phone);
    if (pk.isEmpty) return;
    if (prevStatus != 'cancelled' && nextStatus == 'cancelled') {
      final next = (_cancelStreaks[pk] ?? 0) + 1;
      setState(() => _cancelStreaks[pk] = next);
      await FirestoreApi.saveCustomerCancelStreak(pk, next, lastName: name);
    } else if (prevStatus != 'completed' && nextStatus == 'completed') {
      setState(() => _cancelStreaks[pk] = 0);
      await FirestoreApi.saveCustomerCancelStreak(pk, 0, lastName: name);
    }
  }

  Future<void> _setStatus(String id, String nextStatus) async {
    final existing = _bookings.firstWhere((b) => b['id'] == id, orElse: () => {});
    final prevStatus = (existing['status'] ?? '').toString();
    setState(() {
      _bookings = _bookings.map((b) => b['id'] == id ? {...b, 'status': nextStatus} : b).toList();
    });
    await FirestoreApi.patchAppointmentFields(id, {
      'status': nextStatus,
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    });
    await _updateCustomerStreakForStatus(
      existing['phone'],
      prevStatus,
      nextStatus,
      name: (existing['name'] ?? '').toString(),
    );
  }

  Future<void> _deleteBooking(String id) async {
    setState(() {
      _bookings.removeWhere((b) => b['id'] == id);
      _seenIds.remove(id);
    });
    await FirestoreApi.deleteAppointment(id);
  }

  Future<int?> _pickHourWheel(int currentHour) async {
    int selected = currentHour.clamp(6, 23);
    final ctrl = FixedExtentScrollController(initialItem: selected - 6);
    String fmt(int h) {
      final hr = h > 12 ? h - 12 : (h == 0 ? 12 : h);
      return '$hr:00 ${h >= 12 ? "PM" : "AM"}';
    }
    return showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (ctx) => SizedBox(
        height: 270,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                  const Text('Select Hour', style: TextStyle(fontWeight: FontWeight.w800, color: kNavy)),
                  TextButton(onPressed: () => Navigator.pop(ctx, selected), child: const Text('Done', style: TextStyle(fontWeight: FontWeight.w800, color: kRed))),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: CupertinoPicker(
                scrollController: ctrl,
                itemExtent: 40,
                onSelectedItemChanged: (idx) => selected = 6 + idx,
                children: List.generate(
                  18,
                  (idx) => Center(child: Text(fmt(6 + idx), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: kNavy))),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<bool> _verifyAuth({required String reason}) async {
    try {
      final ok = await _localAuth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(biometricOnly: false, stickyAuth: true),
      );
      if (ok) return true;
    } catch (_) {}
    if (!mounted) return false;
    final ctrl = TextEditingController();
    String? err;
    final expected = _pinCode.trim().isEmpty ? '1234' : _pinCode.trim();
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Passcode Required'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Enter passcode to view & edit customer details.', style: TextStyle(fontSize: 13)),
              const SizedBox(height: 10),
              TextField(
                controller: ctrl,
                obscureText: true,
                autofocus: true,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  hintText: 'Passcode',
                  errorText: err,
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                onSubmitted: (_) {
                  if (ctrl.text.trim() == expected) {
                    Navigator.pop(ctx, true);
                  } else {
                    setD(() => err = 'Incorrect passcode');
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                if (ctrl.text.trim() == expected) {
                  Navigator.pop(ctx, true);
                } else {
                  setD(() => err = 'Incorrect passcode');
                }
              },
              child: const Text('Unlock'),
            ),
          ],
        ),
      ),
    );
    return res == true;
  }

  Future<void> _openEditWithAuth(Map<String, dynamic> b) async {
    final ok = await _verifyAuth(reason: 'Verify with Face ID, Fingerprint, or Passcode to edit booking');
    if (ok && mounted) _openEditModal(b);
  }

  Future<void> _callBookingPhoneWithAuth(dynamic rawPhone) async {
    final s = (rawPhone ?? '').toString().trim();
    if (s.isEmpty || s == 'Walk-in' || s == 'Not provided') return;
    final clean = s.replaceAll(RegExp(r'[^0-9+]'), '');
    if (clean.length < 3) return;
    final ok = await _verifyAuth(reason: 'Verify with Face ID, Fingerprint, or Passcode to call customer');
    if (ok) {
      await launchUrl(Uri(scheme: 'tel', path: clean));
    }
  }

  Future<void> _tryBiometricUnlock() async {
    try {
      final ok = await _localAuth.authenticate(
        localizedReason: 'Verify with Face ID, Fingerprint, or Passcode to open Settings',
        options: const AuthenticationOptions(biometricOnly: false, stickyAuth: true),
      );
      if (ok && mounted) {
        setState(() => _settingsUnlocked = true);
      }
    } catch (_) {}
  }

  void _openWalkInModal() {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final timeCtrl = TextEditingController(text: 'Now / Next');
    final extraFeeCtrl = TextEditingController(text: '0');
    final svcs = List<Map<String, dynamic>>.from((_config['services'] as List?) ?? []);
    final barbers = [...List<String>.from((_config['barbers'] as List?) ?? []), 'Any Available Barber'];
    final pays = List<String>.from((_config['payments'] as List?) ?? ['Cash', 'Zelle', 'Venmo', 'Check']);

    int selSvcIdx = 0;
    String selBarber = barbers.first;
    String selPay = pays.first;
    String selType = 'walkin';
    bool promo = true;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(18, 18, 18, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('ADD WALK-IN OR APPOINTMENT',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kNavy)),
                const SizedBox(height: 12),
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Customer Name *', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone Number', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: selType,
                        decoration: const InputDecoration(labelText: 'Type', border: OutlineInputBorder()),
                        items: const [
                          DropdownMenuItem(value: 'walkin', child: Text('Walk-In')),
                          DropdownMenuItem(value: 'online', child: Text('Phone / Appt')),
                        ],
                        onChanged: (v) => setS(() => selType = v ?? 'walkin'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: TextField(controller: timeCtrl, decoration: const InputDecoration(labelText: 'Time', border: OutlineInputBorder()))),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  value: selSvcIdx,
                  decoration: const InputDecoration(labelText: 'Service', border: OutlineInputBorder()),
                  items: List.generate(
                    svcs.length,
                    (i) => DropdownMenuItem(value: i, child: Text('${svcs[i]['name']} (\$${svcs[i]['price']})')),
                  ),
                  onChanged: (v) => setS(() => selSvcIdx = v ?? 0),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: selBarber,
                        decoration: const InputDecoration(labelText: 'Barber', border: OutlineInputBorder()),
                        items: barbers.map((b) => DropdownMenuItem(value: b, child: Text(b, overflow: TextOverflow.ellipsis))).toList(),
                        onChanged: (v) => setS(() => selBarber = v ?? barbers.first),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: selPay,
                        decoration: const InputDecoration(labelText: 'Payment', border: OutlineInputBorder()),
                        items: pays.map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(),
                        onChanged: (v) => setS(() => selPay = v ?? pays.first),
                      ),
                    ),
                  ],
                ),
                CheckboxListTile(
                  value: promo,
                  contentPadding: EdgeInsets.zero,
                  title: Text('Apply -\$${_config['promoAmount'] ?? 10} Promo'),
                  onChanged: (v) => setS(() => promo = v ?? false),
                ),
                TextField(
                  controller: extraFeeCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Tip / Extra Fee (\$)', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: kRed, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14)),
                  onPressed: () async {
                    final name = nameCtrl.text.trim();
                    if (name.isEmpty) return;
                    final prefix = selType == 'walkin' ? 'WI' : 'BK';
                    int maxN = 0;
                    for (final b in _bookings) {
                      final id = (b['id'] ?? '').toString();
                      if (id.startsWith('$prefix-')) {
                        final n = int.tryParse(id.substring(prefix.length + 1)) ?? 0;
                        if (n > maxN) maxN = n;
                      }
                    }
                    final code = '$prefix-${(maxN + 1).toString().padLeft(3, '0')}';
                    final basePrice = (svcs[selSvcIdx]['price'] as num?)?.toInt() ?? 30;
                    final promoAmt = (_config['promoAmount'] as num?)?.toInt() ?? 10;
                    final extraFee = (int.tryParse(extraFeeCtrl.text.trim()) ?? 0).clamp(0, 10000);
                    final total = (promo ? (basePrice - promoAmt).clamp(0, 9999) : basePrice) + extraFee;
                    final rec = {
                      'id': code,
                      'code': code,
                      'date': _todayIso,
                      'time': timeCtrl.text.trim().isEmpty ? 'Walk-In' : timeCtrl.text.trim(),
                      'name': name,
                      'phone': phoneCtrl.text.trim().isEmpty ? 'Walk-in' : phoneCtrl.text.trim(),
                      'services': svcs[selSvcIdx]['name'].toString(),
                      'barber': selBarber,
                      'extraFee': extraFee,
                      'total': total,
                      'payment': selPay,
                      'type': selType,
                      'status': 'confirmed',
                      'notes': promo ? '-\$$promoAmt Grand Opening promo' : '',
                      'promoApplied': promo,
                      'createdAt': DateTime.now().millisecondsSinceEpoch,
                    };
                    Navigator.pop(ctx);
                    setState(() {
                      _bookings.insert(0, rec);
                      _seenIds.add(code);
                    });
                    await FirestoreApi.upsertAppointment(code, rec);
                  },
                  child: const Text('Add to Queue', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openEditModal(Map<String, dynamic> b) {
    final nameCtrl = TextEditingController(text: (b['name'] ?? '').toString());
    final phoneCtrl = TextEditingController(text: (b['phone'] ?? '').toString());
    final dateCtrl = TextEditingController(text: (b['date'] ?? _todayIso).toString());
    final timeCtrl = TextEditingController(text: (b['time'] ?? '').toString());
    final notesCtrl = TextEditingController(text: (b['notes'] ?? '').toString());

    final svcs = List<Map<String, dynamic>>.from((_config['services'] as List?) ?? []);
    final currentNames = (b['services'] ?? '').toString().split('+').map((e) => e.trim().toLowerCase()).toSet();
    final checked = <int>{};
    for (int i = 0; i < svcs.length; i++) {
      if (currentNames.contains(svcs[i]['name'].toString().toLowerCase())) checked.add(i);
    }
    bool promo = b['promoApplied'] == true;
    final extraFeeCtrl = TextEditingController(text: ((b['extraFee'] as num?)?.toInt() ?? 0).toString());
    final totalCtrl = TextEditingController(text: ((b['total'] as num?)?.toInt() ?? 0).toString());

    final barbers = [...List<String>.from((_config['barbers'] as List?) ?? []), 'Any Available Barber'];
    String selBarber = barbers.contains(b['barber']) ? b['barber'].toString() : barbers.first;
    final pays = List<String>.from((_config['payments'] as List?) ?? ['Cash', 'Zelle', 'Venmo', 'Check']);
    String selPay = pays.contains(b['payment']) ? b['payment'].toString() : pays.first;

    void recalc() {
      int sum = 0;
      bool hasCut = false;
      for (final idx in checked) {
        sum += (svcs[idx]['price'] as num?)?.toInt() ?? 0;
        if (svcs[idx]['isHaircut'] == true) hasCut = true;
      }
      final promoAmt = (_config['promoAmount'] as num?)?.toInt() ?? 10;
      final disc = (promo && hasCut && _config['promoEnabled'] == true) ? promoAmt : 0;
      final extraFee = (int.tryParse(extraFeeCtrl.text.trim()) ?? 0).clamp(0, 10000);
      totalCtrl.text = ((sum - disc).clamp(0, 9999) + extraFee).toString();
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(18, 18, 18, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.82,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('EDIT APPOINTMENT · ${b['id']}',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kNavy)),
                const SizedBox(height: 10),
                Expanded(
                  child: ListView(
                    children: [
                      TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Customer Name *', border: OutlineInputBorder())),
                      const SizedBox(height: 10),
                      TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Phone', border: OutlineInputBorder())),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(child: TextField(controller: dateCtrl, decoration: const InputDecoration(labelText: 'Date (YYYY-MM-DD)', border: OutlineInputBorder()))),
                          const SizedBox(width: 10),
                          Expanded(child: TextField(controller: timeCtrl, decoration: const InputDecoration(labelText: 'Time', border: OutlineInputBorder()))),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: selBarber,
                              decoration: const InputDecoration(labelText: 'Barber', border: OutlineInputBorder()),
                              items: barbers.map((x) => DropdownMenuItem(value: x, child: Text(x, overflow: TextOverflow.ellipsis))).toList(),
                              onChanged: (v) => setS(() => selBarber = v ?? selBarber),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: selPay,
                              decoration: const InputDecoration(labelText: 'Payment', border: OutlineInputBorder()),
                              items: pays.map((x) => DropdownMenuItem(value: x, child: Text(x))).toList(),
                              onChanged: (v) => setS(() => selPay = v ?? selPay),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text('Services (Tap to add or remove)', style: TextStyle(fontWeight: FontWeight.w700, color: kNavy)),
                      const SizedBox(height: 6),
                      ...List.generate(svcs.length, (i) {
                        final s = svcs[i];
                        return CheckboxListTile(
                          dense: true,
                          value: checked.contains(i),
                          title: Text('${s['name']} (\$${s['price']})'),
                          onChanged: (v) => setS(() {
                            if (v == true) {
                              checked.add(i);
                            } else {
                              checked.remove(i);
                            }
                            recalc();
                          }),
                        );
                      }),
                      CheckboxListTile(
                        value: promo,
                        title: Text('Apply Haircut Promo (-\$${_config['promoAmount'] ?? 10})'),
                        onChanged: (v) => setS(() {
                          promo = v ?? false;
                          recalc();
                        }),
                      ),
                      TextField(
                        controller: extraFeeCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => recalc(),
                        decoration: const InputDecoration(labelText: 'Tip / Extra Fee (\$)', border: OutlineInputBorder()),
                      ),
                      const SizedBox(height: 10),
                      TextField(controller: totalCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Total (\$)', border: OutlineInputBorder())),
                      const SizedBox(height: 10),
                      TextField(controller: notesCtrl, decoration: const InputDecoration(labelText: 'Notes', border: OutlineInputBorder())),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: kRed, foregroundColor: Colors.white),
                        onPressed: () async {
                          if (nameCtrl.text.trim().isEmpty || checked.isEmpty) return;
                          final chosenSvcs = checked.map((i) => svcs[i]['name'].toString()).join(' + ');
                          final updates = {
                            'name': nameCtrl.text.trim(),
                            'phone': phoneCtrl.text.trim().isEmpty ? 'Walk-in' : phoneCtrl.text.trim(),
                            'date': dateCtrl.text.trim(),
                            'time': timeCtrl.text.trim(),
                            'barber': selBarber,
                            'payment': selPay,
                            'services': chosenSvcs,
                            'extraFee': (int.tryParse(extraFeeCtrl.text.trim()) ?? 0).clamp(0, 10000),
                            'total': int.tryParse(totalCtrl.text.trim()) ?? 0,
                            'promoApplied': promo,
                            'notes': notesCtrl.text.trim(),
                            'updatedAt': DateTime.now().millisecondsSinceEpoch,
                          };
                          final id = b['id'].toString();
                          Navigator.pop(ctx);
                          setState(() {
                            _bookings = _bookings.map((x) => x['id'] == id ? {...x, ...updates} : x).toList();
                          });
                          await FirestoreApi.patchAppointmentFields(id, updates);
                        },
                        child: const Text('Save Changes'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final todayList = _bookings.where((b) => b['date'] == _todayIso).toList();
    final activeCount = todayList.where((b) => b['status'] == 'confirmed' || b['status'] == 'in_chair').length;
    final doneList = todayList.where((b) => b['status'] == 'completed').toList();
    final revenue = doneList.fold<int>(0, (s, b) => s + ((b['total'] as num?)?.toInt() ?? 0));

    return Scaffold(
      appBar: AppBar(
        backgroundColor: kNavyDeep,
        foregroundColor: Colors.white,
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Image.asset('assets/icon.png', width: 34, height: 34, fit: BoxFit.cover),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('SAM BARBER SHOP', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  Text('Admin & Booking Alerts', style: TextStyle(fontSize: 11, color: Color(0xFF9CB0C9))),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(_soundOn ? Icons.notifications_active : Icons.notifications_off),
            onPressed: () {
              setState(() => _soundOn = !_soundOn);
              if (_soundOn) _speak('Sam Barber. Voice and chime alerts are enabled.', withChime: true);
            },
          ),
          IconButton(
            icon: Icon(_menuOpen ? Icons.close : Icons.menu),
            onPressed: () => setState(() => _menuOpen = !_menuOpen),
          ),
        ],
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: _refreshAll,
            child: _tabIndex == 2
                ? _buildSettingsTab()
                : _buildBookingsTab(todayList, activeCount, doneList.length, revenue),
          ),
          if (_toastBooking != null)
            Positioned(
              top: 10,
              left: 12,
              right: 12,
              child: Material(
                elevation: 8,
                borderRadius: BorderRadius.circular(14),
                color: kNavy,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: kGold, width: 2),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('🔔 NEW APPOINTMENT',
                                style: TextStyle(color: kGold, fontSize: 11, fontWeight: FontWeight.w800)),
                            Text(
                              '${_toastBooking!['id']} · ${_toastBooking!['name']} (${_toastBooking!['time']})',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: kGold, foregroundColor: kNavy),
                        onPressed: _handleViewToast,
                        child: const Text('View', style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (_menuOpen) ...[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => setState(() => _menuOpen = false),
              ),
            ),
            Positioned(
              top: 6,
              right: 12,
              width: 248,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: kNavyDeep,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white.withOpacity(0.14)),
                    boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.32), blurRadius: 18, offset: const Offset(0, 8))],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _navMenuRow(0, '📋', 'Today & Queue', count: todayList.length),
                      const SizedBox(height: 5),
                      _navMenuRow(1, '🗓️', 'All Appointments', count: _bookings.length),
                      const SizedBox(height: 5),
                      _navMenuRow(2, '✂️', 'Services & Hours'),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
      floatingActionButton: _tabIndex == 2
          ? null
          : FloatingActionButton.extended(
              backgroundColor: kRed,
              foregroundColor: Colors.white,
              onPressed: _openWalkInModal,
              icon: const Icon(Icons.add),
              label: const Text('Walk-In / Appt'),
            ),
    );
  }

  Widget _navMenuRow(int idx, String icon, String label, {int? count}) {
    final active = _tabIndex == idx;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () {
        setState(() {
          _menuOpen = false;
          _tabIndex = idx;
          if (idx != 2) _settingsUnlocked = false;
        });
        if (idx == 2 && _lockEnabled && !_settingsUnlocked) _tryBiometricUnlock();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: active ? kRed : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Text(icon, style: const TextStyle(fontSize: 15)),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
            if (count != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(active ? 0.25 : 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$count',
                  style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBookingsTab(List<Map<String, dynamic>> todayList, int activeCount, int doneCount, int revenue) {
    final baseList = _tabIndex == 0 ? todayList : _bookings;
    final filtered = baseList.where((b) {
      if (_tabIndex == 1 && _calSelectedDate.isNotEmpty && b['date'] != _calSelectedDate) return false;
      if (_barberFilter != 'ALL' && b['barber'] != _barberFilter) return false;
      if (_statusFilter != 'ALL' && b['status'] != _statusFilter) return false;
      if (_search.isNotEmpty) {
        final q = _search.toLowerCase();
        final hay = '${b['id']} ${b['name']} ${b['phone']} ${b['services']}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    int parseTimeMin(dynamic raw) {
      final s = (raw ?? '').toString().trim();
      if (s.isEmpty || s.toLowerCase().contains('now')) return 0;
      final m = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)?$', caseSensitive: false).firstMatch(s);
      if (m == null) return 9999;
      var hr = int.tryParse(m.group(1) ?? '') ?? 0;
      final min = int.tryParse(m.group(2) ?? '') ?? 0;
      final ap = (m.group(3) ?? '').toUpperCase();
      if (ap == 'PM' && hr < 12) hr += 12;
      if (ap == 'AM' && hr == 12) hr = 0;
      return hr * 60 + min;
    }

    filtered.sort((a, b) {
      final da = (a['date'] ?? '').toString();
      final db = (b['date'] ?? '').toString();
      if (da != db) return da.compareTo(db);
      final ta = parseTimeMin(a['time']);
      final tb = parseTimeMin(b['time']);
      if (ta != tb) return ta.compareTo(tb);
      final ca = (a['createdAt'] as num?)?.toInt() ?? 0;
      final cb = (b['createdAt'] as num?)?.toInt() ?? 0;
      return ca.compareTo(cb);
    });

    final barbers = ['ALL', ...List<String>.from((_config['barbers'] as List?) ?? []), 'Any Available Barber'];

    return ListView(
      controller: _scrollCtrl,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
      children: [
        GridView(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: MediaQuery.of(context).size.width >= 600 ? 4 : 2,
            mainAxisExtent: 86,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
          ),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            _kpiCard("TODAY'S CLIENTS", '${todayList.length}'),
            _kpiCard('IN CHAIR / WAITING', '$activeCount'),
            _kpiCard('COMPLETED CUTS', '$doneCount'),
            _kpiCard('COLLECTED TODAY', '\$$revenue'),
          ],
        ),
        const SizedBox(height: 12),
        if (_tabIndex == 1) _buildCalendarCard(),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search name, code, or service...',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _search = v),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: barbers.contains(_barberFilter) ? _barberFilter : 'ALL',
                        isExpanded: true,
                        decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                        items: barbers
                            .map((b) => DropdownMenuItem(value: b, child: Text(b == 'ALL' ? 'All Barbers' : b, overflow: TextOverflow.ellipsis)))
                            .toList(),
                        onChanged: (v) => setState(() => _barberFilter = v ?? 'ALL'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _statusFilter,
                        isExpanded: true,
                        decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                        items: const [
                          DropdownMenuItem(value: 'ALL', child: Text('All Statuses')),
                          DropdownMenuItem(value: 'confirmed', child: Text('Confirmed')),
                          DropdownMenuItem(value: 'in_chair', child: Text('In Chair')),
                          DropdownMenuItem(value: 'completed', child: Text('Completed')),
                          DropdownMenuItem(value: 'cancelled', child: Text('Cancelled')),
                        ],
                        onChanged: (v) => setState(() => _statusFilter = v ?? 'ALL'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (filtered.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(28),
              child: Center(child: Text('No appointments match this filter.')),
            ),
          )
        else
          ...filtered.map((b) => _buildBookingCard(b)),
      ],
    );
  }

  Widget _kpiCard(String label, String value) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2DED6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF5A6573))),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: kNavy)),
        ],
      ),
    );
  }

  Widget _buildCalendarCard() {
    const monthNames = [
      '', 'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December'
    ];
    final counts = <String, int>{};
    for (final b in _bookings) {
      if (b['status'] == 'cancelled') continue;
      final d = (b['date'] ?? '').toString();
      if (d.isNotEmpty) counts[d] = (counts[d] ?? 0) + 1;
    }
    final firstDow = DateTime(_calYear, _calMonth, 1).weekday % 7;
    final daysInMonth = DateTime(_calYear, _calMonth + 1, 0).day;
    final cells = <Widget>[];
    const dows = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
    for (final d in dows) {
      cells.add(Center(child: Text(d, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF5A6573)))));
    }
    for (int i = 0; i < firstDow; i++) {
      cells.add(const SizedBox.shrink());
    }
    for (int day = 1; day <= daysInMonth; day++) {
      final iso = '${_calYear.toString().padLeft(4, '0')}-${_calMonth.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
      final cnt = counts[iso] ?? 0;
      final selected = iso == _calSelectedDate;
      final isToday = iso == _todayIso;
      cells.add(
        InkWell(
          onTap: () => setState(() => _calSelectedDate = selected ? '' : iso),
          borderRadius: BorderRadius.circular(8),
          child: Container(
            decoration: BoxDecoration(
              color: selected ? kNavy : (cnt > 0 ? const Color(0xFFFFF8E1) : Colors.white),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: isToday ? kRed : (cnt > 0 ? const Color(0xFFE6B84C) : const Color(0xFFE2DED6)), width: isToday ? 1.5 : 1),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('$day', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: selected ? Colors.white : kNavy)),
                if (cnt > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(color: selected ? kGold : kRed, borderRadius: BorderRadius.circular(99)),
                    child: Text('$cnt', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: selected ? kNavy : Colors.white)),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => setState(() {
                    _calMonth--;
                    if (_calMonth < 1) {
                      _calMonth = 12;
                      _calYear--;
                    }
                  }),
                ),
                Expanded(
                  child: Text('${monthNames[_calMonth]} $_calYear',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: kNavy)),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => setState(() {
                    _calMonth++;
                    if (_calMonth > 12) {
                      _calMonth = 1;
                      _calYear++;
                    }
                  }),
                ),
              ],
            ),
            if (_calSelectedDate.isNotEmpty)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => setState(() => _calSelectedDate = ''),
                  child: Text('Show All Dates (filtered: $_calSelectedDate)'),
                ),
              ),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
              childAspectRatio: 0.95,
              children: cells,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBookingCard(Map<String, dynamic> b) {
    final id = (b['id'] ?? '').toString();
    final status = (b['status'] ?? 'confirmed').toString();
    final highlighted = _highlightedId == id;

    Color badgeBg = const Color(0xFFE8F1FF);
    Color badgeFg = const Color(0xFF1D5BBF);
    String badgeTxt = 'Confirmed';
    if (status == 'in_chair') {
      badgeBg = const Color(0xFFFFF3DB);
      badgeFg = const Color(0xFFB4690E);
      badgeTxt = 'In Chair';
    } else if (status == 'completed') {
      badgeBg = const Color(0xFFE6F6EE);
      badgeFg = kGreen;
      badgeTxt = 'Completed';
    } else if (status == 'cancelled') {
      badgeBg = const Color(0xFFFDEBEC);
      badgeFg = kRed;
      badgeTxt = 'Cancelled';
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _SwipeToClearCard(
        key: ValueKey('bk_$id'),
        onClear: () => _deleteBooking(id),
        child: InkWell(
          onTap: () => _openEditWithAuth(b),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: highlighted ? const Color(0xFFFFF8DC) : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: highlighted ? const Color(0xFFD49B27) : const Color(0xFFE2DED6),
                width: highlighted ? 2.5 : 1.2,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if ((_cancelStreaks[_phoneKey(b['phone'])] ?? 0) >= 3)
                      Tooltip(
                        message: 'Customer cancelled 3+ times',
                        child: Container(
                          width: 18,
                          height: 18,
                          margin: const EdgeInsets.only(right: 6),
                          decoration: const BoxDecoration(color: kRed, shape: BoxShape.circle),
                          alignment: Alignment.center,
                          child: const Text('!', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900, height: 1)),
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(color: const Color(0xFFEEF2F7), borderRadius: BorderRadius.circular(6)),
                      child: Text(id, style: const TextStyle(fontWeight: FontWeight.w800, color: kNavy, fontSize: 12)),
                    ),
                    const SizedBox(width: 8),
                    Text('${b['time'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    if (_tabIndex == 1)
                      Text(' · ${b['date'] ?? ''}', style: const TextStyle(fontSize: 11, color: Color(0xFF5A6573))),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(99)),
                      child: Text(badgeTxt, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: badgeFg)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(child: Text('${b['name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
                    InkWell(
                      onTap: () => _callBookingPhoneWithAuth(b['phone']),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if ((b['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '').length >= 3)
                              const Padding(
                                padding: EdgeInsets.only(right: 4),
                                child: Icon(Icons.phone_outlined, size: 13, color: kNavy),
                              ),
                            Text(
                              _maskPhone(b['phone']),
                              style: TextStyle(
                                fontSize: 12,
                                color: (b['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '').length >= 3
                                    ? kNavy
                                    : const Color(0xFF5A6573),
                                fontWeight: FontWeight.w700,
                                decoration: (b['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '').length >= 3
                                    ? TextDecoration.underline
                                    : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text('${b['services'] ?? ''} · ${b['barber'] ?? ''}', style: const TextStyle(fontSize: 13)),
                if ((b['notes'] ?? '').toString().isNotEmpty)
                  Text('Note: ${b['notes']}', style: const TextStyle(fontSize: 12, color: Color(0xFF5A6573))),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text('\$${b['total'] ?? 0} (${b['payment'] ?? 'Cash'})',
                        style: const TextStyle(fontWeight: FontWeight.w800, color: kNavy)),
                    const Spacer(),
                    if (status == 'confirmed')
                      OutlinedButton(
                        onPressed: () => _setStatus(id, 'in_chair'),
                        style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                        child: const Text('Seat'),
                      ),
                    if (status == 'confirmed' || status == 'in_chair') ...[
                      const SizedBox(width: 6),
                      ElevatedButton(
                        onPressed: () => _setStatus(id, 'completed'),
                        style: ElevatedButton.styleFrom(backgroundColor: kNavy, foregroundColor: Colors.white, visualDensity: VisualDensity.compact),
                        child: const Text('Done'),
                      ),
                    ],
                    if (status != 'cancelled' && status != 'completed') ...[
                      const SizedBox(width: 6),
                      OutlinedButton(
                        onPressed: () => _setStatus(id, 'cancelled'),
                        style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                        child: const Text('Cancel'),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _saveSettingsNow() async {
    _autoSaveTimer?.cancel();
    if (mounted) setState(() => _autoSaving = true);
    final clean = Map<String, dynamic>.from(_config);
    clean['security'] = {'lockEnabled': _lockEnabled, 'pin': _pinCode};
    clean['updatedAt'] = DateTime.now().millisecondsSinceEpoch;
    await FirestoreApi.saveShopConfig(clean);
    if (mounted) setState(() => _autoSaving = false);
  }

  void _scheduleSettingsSave() {
    _autoSaveTimer?.cancel();
    _autoSaveTimer = Timer(const Duration(milliseconds: 450), () {
      _saveSettingsNow();
    });
  }

  Widget _buildSettingsTab() {
    if (_lockEnabled && !_settingsUnlocked) {
      void submitPin() {
        final expected = _pinCode.trim().isEmpty ? '1234' : _pinCode.trim();
        if (_unlockPinCtrl.text.trim() == expected) {
          _unlockPinCtrl.clear();
          setState(() {
            _unlockPinErr = null;
            _settingsUnlocked = true;
          });
        } else {
          setState(() => _unlockPinErr = 'Incorrect passcode');
        }
      }

      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.lock, size: 46, color: kNavy),
                    const SizedBox(height: 10),
                    const Text('SETTINGS LOCKED', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: kNavy)),
                    const SizedBox(height: 6),
                    const Text('Use Face ID / Fingerprint or enter passcode (default: 1234).', textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: kRed, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(46)),
                      onPressed: _tryBiometricUnlock,
                      icon: const Icon(Icons.fingerprint),
                      label: const Text('Unlock with Face ID / Biometrics'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _unlockPinCtrl,
                      obscureText: true,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      decoration: InputDecoration(
                        hintText: 'Enter passcode',
                        errorText: _unlockPinErr,
                        border: const OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => submitPin(),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: submitPin,
                      child: const Text('Unlock with Passcode'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final svcs = List<Map<String, dynamic>>.from((_config['services'] as List?) ?? []);
    final hours = List<Map<String, dynamic>>.from((_config['hours'] as List?) ?? []);
    final barbers = List<String>.from((_config['barbers'] as List?) ?? []);
    final images = Map<String, dynamic>.from((_config['images'] as Map?) ?? {});
    final imgKeys = [
      {'key': 'logo', 'label': 'Shop Logo (Round)'},
      {'key': 'banner', 'label': 'Hero Banner / Promo'},
      {'key': 'exterior', 'label': 'Storefront Exterior'},
      {'key': 'interior1', 'label': 'Shop Interior 1'},
      {'key': 'interior2', 'label': 'Shop Interior 2'},
      {'key': 'interior3', 'label': 'Shop Interior 3'},
    ];

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('WEBSITE & SHOP SETTINGS', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kNavy)),
            OutlinedButton(
              onPressed: () => launchUrl(Uri.parse('https://sam-barber-shop-ca.web.app'), mode: LaunchMode.externalApplication),
              child: const Text('Customer View'),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: _autoSaving ? const Color(0xFFFEF3C7) : const Color(0xFFE6F6EE),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                _autoSaving ? 'Saving...' : '✓ Auto-save',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _autoSaving ? const Color(0xFF92400E) : kGreen,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(child: Text('SERVICES & PRICES', style: TextStyle(fontWeight: FontWeight.w800, color: kNavy))),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          svcs.add({'id': 'svc_${DateTime.now().millisecondsSinceEpoch}', 'name': 'New Service', 'price': 25, 'duration': '30 min', 'isHaircut': false});
                          _config['services'] = svcs;
                        });
                        _saveSettingsNow();
                      },
                      child: const Text('+ Add Service'),
                    ),
                  ],
                ),
                ...List.generate(svcs.length, (i) {
                  final s = svcs[i];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFFFAF9F6), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFE2DED6))),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                initialValue: s['name'].toString(),
                                decoration: const InputDecoration(labelText: 'Service Name', isDense: true),
                                onChanged: (v) { s['name'] = v; _scheduleSettingsSave(); },
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close, color: kRed),
                              onPressed: svcs.length <= 1 ? null : () { setState(() { svcs.removeAt(i); _config['services'] = svcs; }); _saveSettingsNow(); },
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                initialValue: (s['price'] ?? 0).toString(),
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'Price (\$)', isDense: true),
                                onChanged: (v) { s['price'] = int.tryParse(v) ?? 0; _scheduleSettingsSave(); },
                              ),
                            ),
                            const SizedBox(width: 10),
                            IconButton(
                              icon: const Icon(Icons.remove_circle_outline),
                              onPressed: () {
                                setState(() {
                                  final cur = int.tryParse(s['duration'].toString().split(' ').first) ?? 30;
                                  s['duration'] = '${(cur - 5).clamp(5, 180)} min';
                                });
                                _saveSettingsNow();
                              },
                            ),
                            Text(s['duration'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                            IconButton(
                              icon: const Icon(Icons.add_circle_outline),
                              onPressed: () {
                                setState(() {
                                  final cur = int.tryParse(s['duration'].toString().split(' ').first) ?? 30;
                                  s['duration'] = '${(cur + 5).clamp(5, 180)} min';
                                });
                                _saveSettingsNow();
                              },
                            ),
                          ],
                        ),
                        CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: s['isHaircut'] == true,
                          title: const Text('Eligible for Haircut Promo Discount', style: TextStyle(fontSize: 12)),
                          onChanged: (v) { setState(() => s['isHaircut'] = v ?? false); _saveSettingsNow(); },
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('WEEKLY HOURS', style: TextStyle(fontWeight: FontWeight.w800, color: kNavy)),
                const SizedBox(height: 8),
                ...List.generate(hours.length, (i) {
                  final h = hours[i];
                  final closed = h['closed'] == true;
                  final openH = (h['open'] as num?)?.toInt() ?? 10;
                  final closeH = (h['close'] as num?)?.toInt() ?? 18;
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(h['label'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Checkbox(value: closed, onChanged: (v) { setState(() => h['closed'] = v ?? false); _saveSettingsNow(); }),
                        if (!closed) ...[
                          TextButton(
                            onPressed: () async {
                              final picked = await _pickHourWheel(openH);
                              if (picked != null) { setState(() => h['open'] = picked); _saveSettingsNow(); }
                            },
                            child: Text('${openH > 12 ? openH - 12 : openH}:00 ${openH >= 12 ? "PM" : "AM"}'),
                          ),
                          const Text('–'),
                          TextButton(
                            onPressed: () async {
                              final picked = await _pickHourWheel(closeH);
                              if (picked != null) { setState(() => h['close'] = picked); _saveSettingsNow(); }
                            },
                            child: Text('${closeH > 12 ? closeH - 12 : closeH}:00 ${closeH >= 12 ? "PM" : "AM"}'),
                          ),
                        ] else
                          const Text('Closed', style: TextStyle(color: kRed, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('NOTIFICATION VOICE', style: TextStyle(fontWeight: FontWeight.w800, color: kNavy)),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: _enVoices.any((v) => v['name'] == _selectedVoiceName) ? _selectedVoiceName : '',
                  isExpanded: true,
                  decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('Fixed Voice (Same on All Devices)')),
                    ..._enVoices.map((v) => DropdownMenuItem(value: v['name'], child: Text('${v['name']} (${v['locale']})', overflow: TextOverflow.ellipsis))),
                  ],
                  onChanged: (v) => setState(() => _selectedVoiceName = v ?? ''),
                ),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: kNavy, foregroundColor: Colors.white),
                  onPressed: () => _speak('New appointment from Kevin, on December 20th at 10:30 AM.', withChime: true),
                  icon: const Icon(Icons.volume_up),
                  label: const Text('Test Voice'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('SHOP INFO, CONTACT & LINKS', style: TextStyle(fontWeight: FontWeight.w800, color: kNavy)),
                const SizedBox(height: 8),
                TextFormField(initialValue: (_config['shopName'] ?? '').toString(), decoration: const InputDecoration(labelText: 'Shop Name', isDense: true), onChanged: (v) { _config['shopName'] = v; _scheduleSettingsSave(); }),
                const SizedBox(height: 8),
                TextFormField(initialValue: (_config['phone'] ?? '').toString(), decoration: const InputDecoration(labelText: 'Phone Number', isDense: true), onChanged: (v) { _config['phone'] = v; _scheduleSettingsSave(); }),
                const SizedBox(height: 8),
                TextFormField(initialValue: (_config['email'] ?? '').toString(), decoration: const InputDecoration(labelText: 'Email', isDense: true), onChanged: (v) { _config['email'] = v; _scheduleSettingsSave(); }),
                const SizedBox(height: 8),
                TextFormField(initialValue: (_config['address'] ?? '').toString(), decoration: const InputDecoration(labelText: 'Address', isDense: true), onChanged: (v) { _config['address'] = v; _scheduleSettingsSave(); }),
                const SizedBox(height: 8),
                TextFormField(initialValue: (_config['mapsUrl'] ?? '').toString(), decoration: const InputDecoration(labelText: 'Google Maps Link', isDense: true), onChanged: (v) { _config['mapsUrl'] = v; _scheduleSettingsSave(); }),
                const SizedBox(height: 8),
                TextFormField(initialValue: (_config['facebookUrl'] ?? '').toString(), decoration: const InputDecoration(labelText: 'Facebook Link', isDense: true), onChanged: (v) { _config['facebookUrl'] = v; _scheduleSettingsSave(); }),
                const SizedBox(height: 8),
                TextFormField(
                  initialValue: ((_config['payments'] as List?) ?? []).join(', '),
                  decoration: const InputDecoration(labelText: 'Payment Methods (comma separated)', isDense: true),
                  onChanged: (v) { _config['payments'] = v.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(); _scheduleSettingsSave(); },
                ),
                const SizedBox(height: 8),
                TextFormField(initialValue: (_config['webhookUrl'] ?? '').toString(), decoration: const InputDecoration(labelText: 'Apps Script Webhook URL', isDense: true), onChanged: (v) { _config['webhookUrl'] = v; _scheduleSettingsSave(); }),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Auto Send Confirmation Email'),
                  value: _config['emailEnabled'] != null ? _config['emailEnabled'] == true : _config['webhookEnabled'] == true,
                  onChanged: (v) {
                    setState(() {
                      _config['emailEnabled'] = v;
                      final calOn = _config['calendarEnabled'] != null ? _config['calendarEnabled'] == true : _config['webhookEnabled'] == true;
                      _config['webhookEnabled'] = v || calOn;
                    });
                    _saveSettingsNow();
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Auto Add to Google Calendar'),
                  value: _config['calendarEnabled'] != null ? _config['calendarEnabled'] == true : _config['webhookEnabled'] == true,
                  onChanged: (v) {
                    setState(() {
                      _config['calendarEnabled'] = v;
                      final emailOn = _config['emailEnabled'] != null ? _config['emailEnabled'] == true : _config['webhookEnabled'] == true;
                      _config['webhookEnabled'] = emailOn || v;
                    });
                    _saveSettingsNow();
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('PROMOTION SETTINGS', style: TextStyle(fontWeight: FontWeight.w800, color: kNavy)),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Show Promo on Customer Web'),
                  value: _config['promoEnabled'] == true,
                  onChanged: (v) { setState(() => _config['promoEnabled'] = v); _saveSettingsNow(); },
                ),
                TextFormField(
                  initialValue: (_config['promoAmount'] ?? 10).toString(),
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Haircut Discount (\$)', isDense: true),
                  onChanged: (v) { _config['promoAmount'] = int.tryParse(v) ?? 0; _scheduleSettingsSave(); },
                ),
                const SizedBox(height: 8),
                TextFormField(
                  initialValue: (_config['promoText'] ?? '').toString(),
                  decoration: const InputDecoration(labelText: 'Promo Banner Text', isDense: true),
                  onChanged: (v) { _config['promoText'] = v; _scheduleSettingsSave(); },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(child: Text('BARBERS & STATIONS', style: TextStyle(fontWeight: FontWeight.w800, color: kNavy))),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          barbers.add('Barber ${barbers.length + 1}');
                          _config['barbers'] = barbers;
                        });
                        _saveSettingsNow();
                      },
                      child: const Text('+ Add Barber'),
                    ),
                  ],
                ),
                ...List.generate(barbers.length, (i) => Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        initialValue: barbers[i],
                        decoration: InputDecoration(labelText: 'Barber ${i + 1}', isDense: true),
                        onChanged: (v) { barbers[i] = v; _config['barbers'] = barbers; _scheduleSettingsSave(); },
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: kRed),
                      onPressed: barbers.length <= 1 ? null : () { setState(() { barbers.removeAt(i); _config['barbers'] = barbers; }); _saveSettingsNow(); },
                    ),
                  ],
                )),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('WEBSITE IMAGES', style: TextStyle(fontWeight: FontWeight.w800, color: kNavy)),
                const SizedBox(height: 8),
                ...imgKeys.map((item) {
                  final k = item['key']!;
                  final val = (images[k] ?? '').toString();
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFFFAF9F6), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFE2DED6))),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item['label']!, style: const TextStyle(fontWeight: FontWeight.w700, color: kNavy)),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                key: ValueKey('img_${k}_${val.length}'),
                                initialValue: val.startsWith('data:') ? '(Uploaded Image)' : val,
                                decoration: const InputDecoration(labelText: 'Image URL', isDense: true),
                                onChanged: (v) {
                                  if (!v.startsWith('(Uploaded')) {
                                    images[k] = v;
                                    _config['images'] = images;
                                    _scheduleSettingsSave();
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              icon: const Icon(Icons.photo_library, size: 16),
                              label: const Text('Upload'),
                              onPressed: () async {
                                try {
                                  final picker = ImagePicker();
                                  final picked = await picker.pickImage(source: ImageSource.gallery, maxWidth: 1080, imageQuality: 82);
                                  if (picked != null) {
                                    final bytes = await picked.readAsBytes();
                                    final b64 = base64Encode(bytes);
                                    setState(() {
                                      images[k] = 'data:image/jpeg;base64,$b64';
                                      _config['images'] = images;
                                    });
                                    await _saveSettingsNow();
                                  }
                                } catch (_) {}
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('DEVICE SECURITY & PASSCODE', style: TextStyle(fontWeight: FontWeight.w800, color: kNavy)),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Require Face ID / Passcode on Settings'),
                  value: _lockEnabled,
                  onChanged: (v) { setState(() => _lockEnabled = v); _saveSettingsNow(); },
                ),
                TextFormField(
                  initialValue: _pinCode,
                  decoration: const InputDecoration(labelText: 'Settings Passcode / Password', isDense: true),
                  onChanged: (v) { _pinCode = v.trim().isEmpty ? '1234' : v.trim(); _scheduleSettingsSave(); },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 30),
      ],
    );
  }
}

class _SwipeToClearCard extends StatefulWidget {
  final Widget child;
  final VoidCallback onClear;
  const _SwipeToClearCard({super.key, required this.child, required this.onClear});

  @override
  State<_SwipeToClearCard> createState() => _SwipeToClearCardState();
}

class _SwipeToClearCardState extends State<_SwipeToClearCard> {
  double _offset = 0;
  static const double _revealWidth = 84;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        children: [
          Positioned.fill(
            child: Container(
              color: kRed,
              alignment: Alignment.centerRight,
              child: SizedBox(
                width: _revealWidth,
                height: double.infinity,
                child: TextButton(
                  onPressed: widget.onClear,
                  child: const Text('Clear', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                ),
              ),
            ),
          ),
          GestureDetector(
            onHorizontalDragUpdate: (d) {
              setState(() {
                _offset = (_offset + d.delta.dx).clamp(-_revealWidth, 0.0);
              });
            },
            onHorizontalDragEnd: (_) {
              setState(() {
                _offset = _offset < -_revealWidth * 0.4 ? -_revealWidth : 0.0;
              });
            },
            onTap: _offset < 0 ? () => setState(() => _offset = 0.0) : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOut,
              transform: Matrix4.translationValues(_offset, 0, 0),
              child: widget.child,
            ),
          ),
        ],
      ),
    );
  }
}
