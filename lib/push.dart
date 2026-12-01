import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'api.dart';

/// Background/terminated message handler — must be a top-level function.
@pragma('vm:entry-point')
Future<void> _bgHandler(RemoteMessage message) async {
  // When the app is in the background/killed and the message carries a
  // `notification` block, Android shows it automatically. Nothing to do here,
  // but the handler must exist and Firebase must be initialised.
  await Firebase.initializeApp();
}

class Push {
  static final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();

  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'ktask_tasks',
    'Task Notifications',
    description: 'New tasks, reminders and due-date updates',
    importance: Importance.high,
    playSound: true,
  );

  static bool _started = false;

  /// HomeScreen listens to these when a notification is tapped:
  ///  - requestedTaskId:  open that task's detail (a specific task push)
  ///  - requestedApproval: open the Approvals screen (an approval-request push)
  ///  - requestedTab:     switch to a tab (1 = My Tasks, 2 = Meeting)
  /// -1 = nothing pending.
  static final ValueNotifier<int> requestedTab = ValueNotifier<int>(-1);
  static final ValueNotifier<int> requestedTaskId = ValueNotifier<int>(-1);
  static final ValueNotifier<int> requestedApproval = ValueNotifier<int>(-1);

  /// Route a tapped notification by its data payload:
  ///  - meeting task       → Meeting tab
  ///  - approval_request   → Approvals screen (assigner can approve/reject)
  ///  - has task_id        → open that exact task
  ///  - otherwise          → My Tasks list (e.g. morning briefing)
  static void _route(Map<String, dynamic> data) {
    final type = (data['type'] ?? '').toString();
    final tid = int.tryParse((data['task_id'] ?? '').toString()) ?? 0;
    if (type == 'meeting_task_assigned') {
      requestedTab.value = 2;
    } else if (type == 'approval_request') {
      // Someone marked a task I assigned as done → open Approvals (value = task_id,
      // or 0 as a plain "open approvals" signal).
      requestedApproval.value = tid > 0 ? tid : 0;
    } else if (tid > 0) {
      requestedTaskId.value = tid;
    } else {
      requestedTab.value = 1;
    }
  }

  static void _routeFromMessage(RemoteMessage? m) => _route(m?.data ?? const {});

  /// Call after Firebase.initializeApp() in main().
  static Future<void> init() async {
    if (_started) return;
    _started = true;

    FirebaseMessaging.onBackgroundMessage(_bgHandler);

    // Local notifications (used to display messages while app is in foreground).
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);
    await _local.initialize(
      settings: initSettings,
      // Foreground notification tapped → route by its stored payload (data).
      onDidReceiveNotificationResponse: (resp) {
        try {
          final p = resp.payload;
          if (p != null && p.isNotEmpty) {
            final m = jsonDecode(p);
            if (m is Map) { _route(Map<String, dynamic>.from(m)); return; }
          }
        } catch (_) {}
        requestedTab.value = 1;
      },
    );
    await _local
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(_channel);

    // Ask permission (Android 13+ / iOS).
    await FirebaseMessaging.instance.requestPermission(alert: true, badge: true, sound: true);

    // Foreground messages → show a heads-up local notification with sound.
    FirebaseMessaging.onMessage.listen((RemoteMessage m) {
      final n = m.notification;
      if (n == null) return;
      _local.show(
        id: n.hashCode,
        title: n.title ?? 'Kiran Task Manager',
        body: n.body ?? '',
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channel.id, _channel.name,
            channelDescription: _channel.description,
            importance: Importance.high,
            priority: Priority.high,
            playSound: true,
            icon: '@mipmap/ic_launcher',
          ),
        ),
        payload: jsonEncode(m.data), // so a foreground tap can deep-link
      );
    });

    // Notification tapped while app was in the BACKGROUND → open My Tasks.
    FirebaseMessaging.onMessageOpenedApp.listen(_routeFromMessage);

    // App launched from TERMINATED by tapping a notification → open My Tasks.
    final initialMsg = await FirebaseMessaging.instance.getInitialMessage();
    if (initialMsg != null) _routeFromMessage(initialMsg);

    // Register the token now and whenever it refreshes.
    await registerToken();
    FirebaseMessaging.instance.onTokenRefresh.listen((t) {
      Api.registerDevice(t).catchError((_) => <String, dynamic>{});
    });
  }

  /// Push the current FCM token to the server (only when logged in).
  static Future<void> registerToken() async {
    if (!Api.isLoggedIn) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await Api.registerDevice(token);
      }
    } catch (_) {}
  }
}
