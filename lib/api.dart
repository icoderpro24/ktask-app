import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Talks to the Kiran Task Manager REST API (same server & DB as the website).
class Api {
  static const String base = 'https://thekirangroup.org/taskmanager/api';

  /// ONE shared keep-alive client for the whole app. The server's TLS handshake
  /// is very slow (shared XAMPP under load) — ~20s. Reusing a single client keeps
  /// the TLS connection open so we pay that handshake only once, then every call
  /// after it is instant. (Top-level http.get/post open a NEW connection each
  /// time = a fresh 20s handshake per call = the "app is very slow" problem.)
  static final http.Client _client = http.Client();

  static String? _token;
  static Map<String, dynamic>? user;

  /// Fire-and-forget: open the TLS connection early (e.g. at app start / after
  /// login) so the first real screen doesn't eat the one-time handshake wait.
  static Future<void> warmUp() async {
    try {
      await _client
          .get(Uri.parse('$base/ping'))
          .timeout(const Duration(seconds: 60));
    } catch (_) {}
  }

  // ---- token persistence ----
  static Future<void> loadToken() async {
    final p = await SharedPreferences.getInstance();
    _token = p.getString('ktask_token');
    final u = p.getString('ktask_user');
    if (u != null) {
      try {
        user = jsonDecode(u) as Map<String, dynamic>;
      } catch (_) {}
    }
  }

  static bool get isLoggedIn => _token != null && _token!.isNotEmpty;

  static Future<void> _save(String token, Map<String, dynamic> u) async {
    _token = token;
    user = u;
    final p = await SharedPreferences.getInstance();
    await p.setString('ktask_token', token);
    await p.setString('ktask_user', jsonEncode(u));
  }

  static Future<void> _clear() async {
    _token = null;
    user = null;
    final p = await SharedPreferences.getInstance();
    await p.remove('ktask_token');
    await p.remove('ktask_user');
  }

  static Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (_token != null) 'Authorization': 'Bearer $_token',
      };

  // ---- low-level ----
  // Runs a request and maps any connectivity failure (no network, DNS, timeout,
  // TLS handshake) to a friendly offline ApiException. Server/HTTP errors from
  // _decode propagate unchanged so real problems still surface.
  static Future<Map<String, dynamic>> _send(
      Future<http.Response> Function() run) async {
    http.Response r;
    try {
      r = await run().timeout(const Duration(seconds: 60));
    } on SocketException {
      throw ApiException('No internet connection', offline: true);
    } on TimeoutException {
      throw ApiException('No internet connection', offline: true);
    } on HandshakeException {
      throw ApiException('No internet connection', offline: true);
    } on http.ClientException {
      throw ApiException('No internet connection', offline: true);
    }
    return _decode(r);
  }

  static Future<Map<String, dynamic>> _get(String path) =>
      _send(() => _client.get(Uri.parse('$base$path'), headers: _headers));

  static Future<Map<String, dynamic>> _post(String path,
          [Map<String, dynamic>? body]) =>
      _send(() => _client.post(Uri.parse('$base$path'),
          headers: _headers, body: jsonEncode(body ?? {})));

  static Map<String, dynamic> _decode(http.Response r) {
    Map<String, dynamic> j;
    try {
      j = jsonDecode(r.body) as Map<String, dynamic>;
    } catch (_) {
      throw ApiException('Server error (${r.statusCode})');
    }
    if (r.statusCode == 401) {
      _clear();
      throw ApiException(j['message']?.toString() ?? 'Session expired', code: 401);
    }
    if (j['ok'] != true) {
      throw ApiException(j['message']?.toString() ?? 'Request failed',
          code: r.statusCode);
    }
    return j;
  }

  // ---- auth ----
  static Future<Map<String, dynamic>> sendOtp(String identifier) =>
      _post('/auth/send-otp', {'identifier': identifier});

  static Future<void> verifyOtp(int userId, String otp) async {
    final j = await _post('/auth/verify-otp', {'user_id': userId, 'otp': otp});
    await _save(j['token'] as String, (j['user'] as Map).cast<String, dynamic>());
  }

  static Future<void> logout() async {
    try {
      await _post('/auth/logout');
    } catch (_) {}
    await _clear();
  }

  /// Refresh the cached user from the server (picks up web-side changes like a
  /// new profile photo). Safe no-op if not logged in or offline.
  static Future<void> refreshMe() async {
    if (!isLoggedIn) return;
    try {
      final j = await _get('/me');
      if (j['user'] is Map) {
        user = (j['user'] as Map).cast<String, dynamic>();
        final p = await SharedPreferences.getInstance();
        await p.setString('ktask_user', jsonEncode(user));
      }
    } catch (_) {}
  }

  // ---- data ----
  static Future<Map<String, dynamic>> dashboard() => _get('/dashboard');

  static Future<Map<String, dynamic>> tasks(
          {String scope = 'all', String status = 'all', int page = 1}) =>
      _get('/tasks?scope=$scope&status=$status&page=$page&limit=30');

  // Latest published app build + update URL (for the in-app update prompt).
  static Future<Map<String, dynamic>> appVersion() => _get('/app-version');

  // One task by id — used to open the exact task from a notification tap.
  static Future<Map<String, dynamic>> taskById(int id) => _get('/task?id=$id');

  // Meeting (agenda) tasks assigned to me — view + mark done.
  static Future<Map<String, dynamic>> meetingTasks({String status = 'open'}) =>
      _get('/meeting-tasks?status=$status');

  static Future<Map<String, dynamic>> meetingTaskDone(int agendaId, {String remark = ''}) =>
      _post('/meeting-tasks/done',
          {'agenda_id': agendaId, if (remark.isNotEmpty) 'remark': remark});

  // Set any status: not_started | in_progress | completed | dropped
  static Future<Map<String, dynamic>> meetingTaskStatus(int agendaId, String status) =>
      _post('/meeting-tasks/status', {'agenda_id': agendaId, 'status': status});

  static Future<Map<String, dynamic>> employees() => _get('/employees');

  // Favourite employees (per-user). toggleFavorite returns the new is_favorite (1/0).
  static Future<int> toggleFavorite(int empId) async {
    final j = await _post('/favorites/toggle', {'emp_id': empId});
    return int.tryParse((j['is_favorite'] ?? 0).toString()) ?? 0;
  }

  static Future<Map<String, dynamic>> vendors() => _get('/vendors');

  static Future<Map<String, dynamic>> teamPerformance() => _get('/team-performance');

  static Future<Map<String, dynamic>> notifications() => _get('/notifications');

  static Future<Map<String, dynamic>> clearNotifications() => _post('/notifications/clear');

  static Future<Map<String, dynamic>> employeeTasks(int empId, {String status = 'all'}) =>
      _get('/employee-tasks?emp_id=$empId&status=$status');

  static Future<Map<String, dynamic>> reassignTask(int id, int newAssignToId) =>
      _post('/tasks/reassign', {'task_id': id, 'new_assignto_id': newAssignToId});

  /// Last time the user opened the notifications screen (for the unread badge).
  static Future<DateTime?> notifLastSeen() async {
    try {
      final p = await SharedPreferences.getInstance();
      final s = p.getString('ktask_notif_seen');
      return s == null ? null : DateTime.tryParse(s);
    } catch (_) { return null; }
  }

  static Future<void> setNotifSeen() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('ktask_notif_seen', DateTime.now().toIso8601String());
    } catch (_) {}
  }

  // ---- Task Scheduler (recurring) ----
  static Future<Map<String, dynamic>> schedulers() => _get('/schedulers');

  static Future<Map<String, dynamic>> createScheduler({
    required int assignToId, required String details,
    required String repeatUnit, required int repeatValue,
    required String startDate, String? assignTime, String? dueTime,
    int dueDays = 0, bool active = true,
  }) =>
      _post('/schedulers/create', {
        'assignto_id': assignToId, 'details': details,
        'repeat_unit': repeatUnit, 'repeat_value': repeatValue,
        'start_date': startDate,
        if (assignTime != null) 'assign_time': assignTime,
        if (dueTime != null) 'due_time': dueTime,
        'duedays': dueDays, 'active': active ? 1 : 0,
      });

  static Future<Map<String, dynamic>> toggleScheduler(int id, bool active) =>
      _post('/schedulers/toggle', {'id': id, 'active': active ? 1 : 0});

  static Future<Map<String, dynamic>> deleteScheduler(int id) =>
      _post('/schedulers/delete', {'id': id});

  static Future<Map<String, dynamic>> departments() => _get('/departments');

  static Future<Map<String, dynamic>> designations() => _get('/designations');

  static bool get isAdmin {
    final t = int.tryParse((user?['type'] ?? 0).toString()) ?? 0;
    return t == 1 || t == 2;
  }

  /// Right to add employees/vendors — admins, or the per-user can_add_employee flag.
  static bool get canAddEmployee {
    if (isAdmin) return true;
    return (int.tryParse((user?['can_add_employee'] ?? 0).toString()) ?? 0) == 1;
  }

  /// Update own profile; refreshes the cached user on success.
  static Future<Map<String, dynamic>> updateProfile({
    required String name, String email = '', String mobile = '', String mobile2 = '',
  }) async {
    final j = await _post('/profile/update',
        {'name': name, 'email': email, 'mobile': mobile, 'mobile2': mobile2});
    if (j['user'] is Map) {
      user = (j['user'] as Map).cast<String, dynamic>();
      final p = await SharedPreferences.getInstance();
      await p.setString('ktask_user', jsonEncode(user));
    }
    return j;
  }

  static Future<Map<String, dynamic>> createEmployee({
    required String name, required String mobile, String email = '', String mobile2 = '',
    required int departmentId, required int loginType, int? managerId,
  }) =>
      _post('/employees/create', {
        'name': name, 'mobile': mobile, 'email': email, 'mobile2': mobile2,
        'department_id': departmentId, 'login_type': loginType,
        if (managerId != null) 'manager_id': managerId,
      });

  static Future<Map<String, dynamic>> createVendor({
    required String name, required String mobile, String email = '',
  }) =>
      _post('/vendors/create', {'name': name, 'mobile': mobile, 'email': email});

  static Future<Map<String, dynamic>> taskDone(int id, {String remark = '', String? imageBase64}) =>
      _post('/tasks/done', {
        'task_id': id, 'remark': remark,
        if (imageBase64 != null) 'image_base64': imageBase64,
      });

  static Future<Map<String, dynamic>> taskHold(int id, String remark) =>
      _post('/tasks/hold', {'task_id': id, 'remark': remark});

  // ---- Approvals: tasks someone marked done, awaiting MY (assigner) approval ----
  static Future<Map<String, dynamic>> pendingApprovals() =>
      _get('/tasks/pending-approvals');
  static Future<Map<String, dynamic>> approveTask(int id) =>
      _post('/tasks/approve', {'task_id': id});
  static Future<Map<String, dynamic>> rejectTask(int id, {String remark = ''}) =>
      _post('/tasks/reject', {'task_id': id, 'remark': remark});

  static Future<Map<String, dynamic>> taskReminder(int id) =>
      _post('/tasks/reminder', {'task_id': id});

  static Future<Map<String, dynamic>> taskDelete(int id) =>
      _post('/tasks/delete', {'task_id': id});

  static Future<Map<String, dynamic>> markSeen(int id) =>
      _post('/tasks/seen', {'task_id': id});

  static Future<Map<String, dynamic>> taskComments(int id) =>
      _get('/tasks/comments?task_id=$id');

  static Future<Map<String, dynamic>> addComment(int id, String comment) =>
      _post('/tasks/comment', {'task_id': id, 'comment': comment});

  /// Edit an existing task (assigner/admin only on the server side).
  static Future<Map<String, dynamic>> updateTask({
    required int id, required String details, required String dueDate, String? severity,
  }) =>
      _post('/tasks/update', {
        'task_id': id, 'details': details, 'due_date': dueDate,
        if (severity != null) 'severity': severity,
      });

  /// Upload own profile photo (base64 JPEG/PNG); refreshes cached user.
  static Future<Map<String, dynamic>> uploadPhoto(String base64Image) async {
    final j = await _post('/profile/photo', {'image_base64': base64Image});
    if (j['user'] is Map) {
      user = (j['user'] as Map).cast<String, dynamic>();
      final p = await SharedPreferences.getInstance();
      await p.setString('ktask_user', jsonEncode(user));
    }
    return j;
  }

  /// Register this device's FCM token so the server can push notifications.
  static Future<Map<String, dynamic>> registerDevice(String fcmToken,
          {String platform = 'android'}) =>
      _post('/register-device', {'fcm_token': fcmToken, 'platform': platform});

  /// Assign a new / next due date to a task (also resumes a held task).
  /// [nextDueDate] format: 'YYYY-MM-DD HH:MM:SS'.
  static Future<Map<String, dynamic>> taskReschedule(int id, String nextDueDate,
          [String remark = '']) =>
      _post('/tasks/reschedule',
          {'task_id': id, 'next_duedate': nextDueDate, 'remark': remark});

  static Future<Map<String, dynamic>> createTask({
    String assignType = 'employee', // 'employee' | 'vendor'
    int? assignToId,
    List<int>? assignToIds, // multiple employees at once
    int? vendorId,
    required String details,
    required String dueDate, // 'YYYY-MM-DD HH:MM:SS'
    String severity = 'minor',
    double frequency = 0, // hours between repeat reminders (0 = none)
    String? reminderStart, // 'YYYY-MM-DD HH:MM:SS' — when reminders begin (optional)
    String? reminderEnd,   // 'YYYY-MM-DD HH:MM:SS' — when reminders stop (optional)
  }) =>
      _post('/tasks/create', {
        'assign_type': assignType,
        if (assignToIds != null && assignToIds.isNotEmpty) 'assignto_ids': assignToIds,
        if (assignToId != null) 'assignto_id': assignToId,
        if (vendorId != null) 'vendor_id': vendorId,
        'details': details,
        'due_date': dueDate,
        'severity': severity,
        'frequency': frequency,
        if (reminderStart != null && reminderStart.isNotEmpty) 'reminder_start': reminderStart,
        if (reminderEnd != null && reminderEnd.isNotEmpty) 'reminder_end': reminderEnd,
      });
}

class ApiException implements Exception {
  final String message;
  final int? code;
  final bool offline; // true = a connectivity failure (no internet / timeout)
  ApiException(this.message, {this.code, this.offline = false});
  @override
  String toString() => message;
}
