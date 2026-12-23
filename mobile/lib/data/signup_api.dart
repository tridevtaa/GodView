import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as image;
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'api.dart';
import 'models.dart';

Uint8List _portrait(Uint8List bytes) {
  final decoded = image.decodeImage(bytes);
  if (decoded == null) throw const FormatException();
  final square = image.copyResizeCropSquare(image.bakeOrientation(decoded), size: 480);
  return image.encodeJpg(square, quality: 85);
}

class SignupApi {
  const SignupApi();

  bool isCurrent(String userId) => db.auth.currentUser?.id == userId;

  Future<List<DbRow>> requests() async => List<DbRow>.from(await db.rpc('my_access_requests').timeout(const Duration(seconds: 12)));

  Future<List<DbRow>> lookup(String code) async =>
      List<DbRow>.from(await db.rpc('lookup_join_code', params: {'code': code}).timeout(const Duration(seconds: 12)));

  Future<Uint8List?> pickPhoto() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 90,
      requestFullMetadata: false,
    );
    if (file == null) return null;
    return compute(_portrait, await file.readAsBytes());
  }

  Future<void> submit({
    required String userId,
    required Uint8List photo,
    required String code,
    required String name,
    required String job,
    required String phone,
    required String subjects,
    required bool agreed,
  }) async {
    final path = 'requests/$userId.jpg';
    await db.storage.from('photos').uploadBinary(path, photo, fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'));
    if (!isCurrent(userId)) return;
    await db.rpc(
      'request_access',
      params: {
        'p_code': code,
        'p_full_name': name,
        'p_designation': job,
        'p_phone': phone,
        'p_subjects': subjects,
        'p_note': '',
        'p_photo_path': path,
        'p_policy_agreed': agreed,
        'p_id_proof_path': null,
        'p_address_proof_type': null,
        'p_address_proof_path': null,
        'p_education_cert_path': null,
        'p_joining_date': null,
      },
    );
  }
}
