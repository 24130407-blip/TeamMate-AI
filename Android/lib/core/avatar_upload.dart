import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';

Future<String?> pickAvatar() async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) return null;
  final selected = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: 768,
    maxHeight: 768,
    imageQuality: 88,
  );
  if (selected == null) return null;
  final extension = selected.name.split('.').last.toLowerCase();
  final contentType = switch (extension) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'webp' => 'image/webp',
    _ => null,
  };
  if (contentType == null || await selected.length() > 5 * 1024 * 1024) {
    throw const FormatException('Chọn ảnh JPEG, PNG hoặc WebP tối đa 5 MB.');
  }
  final file = FirebaseStorage.instance.ref(
    'avatars/${user.uid}/${DateTime.now().microsecondsSinceEpoch}.$extension',
  );
  await file.putData(
    await selected.readAsBytes(),
    SettableMetadata(contentType: contentType),
  );
  return file.getDownloadURL();
}
