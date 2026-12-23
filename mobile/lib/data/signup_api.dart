import 'package:file_selector/file_selector.dart';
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

  // Their own photo on the request (private: a link for an hour).
  Future<String?> photo(String userId) async {
    try {
      return await db.storage.from('photos').createSignedUrl('requests/$userId.jpg', 3600);
    } catch (_) {
      return null;
    }
  }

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

  // A photo or scan of a document. Null if they changed their mind.
  Future<SignupDocument?> pickDocument(DocumentSource from) async {
    if (from == DocumentSource.file) {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'PDF', extensions: ['pdf'], mimeTypes: ['application/pdf'], uniformTypeIdentifiers: ['com.adobe.pdf']),
        ],
      );
      return file == null ? null : SignupDocument(await file.readAsBytes(), 'pdf', 'application/pdf');
    }
    final file = await ImagePicker().pickImage(
      source: from == DocumentSource.camera ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 2200,
      maxHeight: 2200,
      imageQuality: 80,
      requestFullMetadata: false,
    );
    if (file == null) return null;
    final png = file.path.toLowerCase().endsWith('.png');
    return SignupDocument(await file.readAsBytes(), png ? 'png' : 'jpg', png ? 'image/png' : 'image/jpeg');
  }

  // Uploads one document (id_proof, address_proof or education_cert) and
  // puts it on their waiting request. Returns where it's kept.
  Future<String> addDocument(String userId, String requestId, String kind, SignupDocument doc) async {
    final path = 'requests/$userId/$kind.${doc.ext}';
    await db.storage.from('staff-documents').uploadBinary(path, doc.bytes, fileOptions: FileOptions(upsert: true, contentType: doc.type));
    await update(requestId, {'${kind}_path': path});
    return path;
  }

  // Only what's passed changes.
  Future<void> update(String requestId, DbRow details) => db.rpc('update_my_access_request', params: {'p_request': requestId, 'p_details': details});
}

enum DocumentSource { camera, photos, file }

class SignupDocument {
  const SignupDocument(this.bytes, this.ext, this.type);
  final Uint8List bytes;
  final String ext, type;
}
