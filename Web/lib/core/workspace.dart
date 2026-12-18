import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';

typedef Data = Map<String, dynamic>;

Data data(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : {};
List<Data> rows(Object? value) => value is List ? value.map(data).toList() : [];
List<String> strings(Object? value) =>
    value is List ? value.whereType<String>().toList() : [];
String label(Object? value, [String fallback = '']) =>
    value?.toString() ?? fallback;

const states = {
  'todo': 'Chưa bắt đầu',
  'progress': 'Đang thực hiện',
  'review': 'Chờ kiểm tra',
  'done': 'Hoàn thành',
};
const priorities = {
  'low': 'Thấp',
  'medium': 'Trung bình',
  'high': 'Cao',
  'urgent': 'Khẩn cấp',
};
const projectStates = {
  'active': 'Đang hoạt động',
  'completed': 'Hoàn thành',
  'archived': 'Lưu trữ',
};
const activityLabels = {
  'report': 'Gửi báo cáo',
  'checklist': 'Cập nhật danh sách con',
  'edit': 'Chỉnh sửa nhiệm vụ',
  'create': 'Tạo nhiệm vụ',
  'status': 'Đổi trạng thái',
  'progress': 'Tự báo cáo tiến độ',
  'comment': 'Bình luận',
  'assign': 'Phân công nhiệm vụ',
};

String dateLabel(Object? value) {
  if (value is! num) return '—';
  final date = DateTime.fromMillisecondsSinceEpoch(value.toInt()).toLocal();
  return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
}

class ServiceError implements Exception {
  const ServiceError(this.code, this.message);
  final String code, message;
}

String errorLabel(Object error) {
  if (error is FormatException) return error.message;
  if (error is ServiceError) return error.message;
  return 'Mất kết nối với máy chủ của nhóm. Hãy thử lại.';
}

const apiHeaders = {'X-TeamMate-Client': 'web'};
Uri api(String path) => Uri.base.resolve('/api/$path');

class WorkspaceRepository {
  VoidCallback? onExpired;
  Future<Data> request(String path, [Data fields = const {}]) async {
    try {
      final res = await http
          .post(
            api(path),
            headers: {...apiHeaders, 'Content-Type': 'application/json'},
            body: jsonEncode(fields),
          )
          .timeout(const Duration(seconds: 95));
      if (res.statusCode == 401 && path != 'login' && path != 'session') {
        onExpired?.call();
      }
      final body = data(jsonDecode(utf8.decode(res.bodyBytes)));
      if (res.statusCode != 200) {
        throw ServiceError(
          label(body['code'], 'unavailable'),
          label(body['message'], 'Máy chủ đang gián đoạn. Vui lòng thử lại.'),
        );
      }
      return body;
    } on ServiceError {
      rethrow;
    } catch (_) {
      throw const ServiceError(
        'unavailable',
        'Mất kết nối. Kiểm tra mạng và đường dẫn mới nhất từ Bảo.',
      );
    }
  }

  Future<Data> call(String action, [Data fields = const {}]) =>
      request('workspace', {...fields, 'action': action});
  Future<Data> ask(Data fields) => request('assistant', fields);
}

class RemoteUser {
  final String uid, displayName, email;
  RemoteUser(Data d)
    : uid = d['uid'],
      displayName = d['name'],
      email = d['email'];
}

class Session extends ChangeNotifier {
  Session(this.repository) {
    repository.onExpired = clear;
    restore();
  }
  final WorkspaceRepository repository;
  bool waiting = true;
  RemoteUser? user;
  void clear() {
    if (user != null) {
      user = null;
      notifyListeners();
    }
  }

  Future<void> restore() async {
    try {
      user = RemoteUser(await repository.request('session'));
    } catch (_) {
      user = null;
    }
    waiting = false;
    notifyListeners();
  }

  Future<void> login(String code) async {
    user = RemoteUser(await repository.request('login', {'code': code.trim()}));
    notifyListeners();
  }

  Future<void> logout() async {
    try {
      await repository.request('logout');
    } finally {
      clear();
    }
  }

  @override
  void dispose() {
    repository.onExpired = null;
    super.dispose();
  }
}
