import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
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

String errorLabel(Object error) {
  if (error is FirebaseAuthException) {
    return switch (error.code) {
      'invalid-email' => 'Địa chỉ email không hợp lệ.',
      'email-already-in-use' => 'Email này đã được đăng ký.',
      'weak-password' => 'Mật khẩu cần ít nhất 6 ký tự.',
      'network-request-failed' => 'Không thể kết nối dịch vụ xác thực.',
      'invalid-credential' ||
      'user-not-found' ||
      'wrong-password' => 'Email hoặc mật khẩu không đúng.',
      _ => 'Không thể xác thực. Vui lòng thử lại.',
    };
  }
  if (error is FormatException) return error.message;
  if (error is FirebaseFunctionsException) {
    if ([
      'deadline-exceeded',
      'unavailable',
      'cancelled',
    ].contains(error.code)) {
      return 'Kết nối gián đoạn. Hãy thử lại khi có mạng.';
    }
    if (error.code == 'permission-denied') {
      return 'Bạn không còn quyền truy cập nội dung này.';
    }
    return error.code == 'internal' || error.message == null
        ? 'Không thể kết nối hoặc xử lý yêu cầu. Vui lòng thử lại.'
        : error.message!;
  }
  return 'Có lỗi xảy ra. Vui lòng thử lại.';
}

class WorkspaceRepository {
  Future<Data> call(String action, [Data fields = const {}]) async {
    final response = await FirebaseFunctions.instance
        .httpsCallable('workspace')
        .call<dynamic>({...fields, 'action': action});
    return data(response.data);
  }

  Future<Data> ask(Data fields) async {
    final response = await FirebaseFunctions.instance
        .httpsCallable(
          'assistant',
          options: HttpsCallableOptions(timeout: const Duration(seconds: 100)),
        )
        .call<dynamic>(fields);
    return data(response.data);
  }
}

class Session extends ChangeNotifier {
  Session(this.repository) {
    subscription = FirebaseAuth.instance.authStateChanges().listen(
      (next) {
        user = next;
        waiting = false;
        notifyListeners();
      },
      onError: (Object _) {
        waiting = false;
        notifyListeners();
      },
    );
  }
  late final StreamSubscription<User?> subscription;
  final WorkspaceRepository repository;
  bool waiting = true;
  bool creatingAccount = false;
  User? user;

  Future<void> register(String email, String password, String name) async {
    creatingAccount = true;
    try {
      final credential = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(email: email, password: password);
      await credential.user?.updateDisplayName(name);
      await repository.call('profile', {'fullName': name});
    } finally {
      creatingAccount = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    subscription.cancel();
    super.dispose();
  }
}
