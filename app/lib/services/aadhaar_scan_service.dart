import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../core/strings.dart';
import 'api_client.dart';

/// Aadhaar card ki photo se naam, janm tithi, aakhri 4 digit — phone par hi (offline).
/// Photo kabhi save/upload nahi hoti; poora 12 digit number bhi kahin nahi jaata.
class AadhaarResult {
  const AadhaarResult({this.name, this.dob, this.last4});

  final String? name;
  final String? dob; // "12/05/1985" ya "1985"
  final String? last4;

  bool get isEmpty => name == null && dob == null && last4 == null;
  bool get isComplete => name != null && last4 != null;
}

class AadhaarScanService {
  AadhaarScanService._();

  /// Camera kholo => text padho => photo mitao. Cancel => null.
  static Future<AadhaarResult?> scan() async {
    if (kIsWeb) throw AppError(S.aadhaarScanWebOnly);
    final photo = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1800, imageQuality: 90);
    if (photo == null) return null;
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final text = await recognizer.processImage(InputImage.fromFilePath(photo.path));
      return await compute(parse, text.text);
    } finally {
      await recognizer.close();
      try {
        await File(photo.path).delete(); // photo phone me bhi nahi rehti
      } catch (_) {}
    }
  }

  static const _skipWords = [
    'government', 'india', 'govt', 'dob', 'birth', 'male', 'female', 'father', 'address', 'uidai',
    'aadhaar', 'aadhar', 'unique', 'identification', 'authority', 'enrol', 'download', 'issue', 'vid', 'help',
  ];

  /// OCR ka text => naam / DOB / aakhri 4. Jo na mile wo null. (Unit test isi ka hota hai.)
  static AadhaarResult parse(String text) {
    final lines = text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();

    // Aadhaar: 12 digit (4-4-4), pehla 2-9. 16 digit wala VID nahi lena.
    String? last4;
    final num = RegExp(r'(?<![\d])([2-9]\d{3})\s?(\d{4})\s?(\d{4})(?![\s]?\d)');
    for (final l in lines) {
      if (l.toLowerCase().contains('vid')) continue;
      final m = num.firstMatch(l);
      if (m != null) {
        last4 = m.group(3);
        break;
      }
    }

    // DOB: 12/05/1985 (ya 12-05-1985); nahi to "Year of Birth : 1985"
    String? dob;
    var dobLine = -1;
    for (var i = 0; i < lines.length && dob == null; i++) {
      final m = RegExp(r'(\d{2})[/\-.](\d{2})[/\-.]((?:19|20)\d{2})').firstMatch(lines[i]);
      if (m != null) {
        dob = '${m.group(1)}/${m.group(2)}/${m.group(3)}';
        dobLine = i;
      } else if (RegExp(r'year of birth|yob', caseSensitive: false).hasMatch(lines[i])) {
        final y = RegExp(r'(?:19|20)\d{2}').firstMatch(lines[i]);
        if (y != null) {
          dob = y.group(0);
          dobLine = i;
        }
      }
    }

    // Naam: DOB wali line ke upar sabse paas ki English naam jaisi line
    String? name;
    final from = dobLine >= 0 ? dobLine - 1 : lines.length - 1;
    for (var i = from; i >= 0; i--) {
      if (_looksLikeName(lines[i])) {
        name = _titleCase(lines[i]);
        break;
      }
    }
    return AadhaarResult(name: name, dob: dob, last4: last4);
  }

  static bool _looksLikeName(String line) {
    if (!RegExp(r"^[A-Za-z][A-Za-z .']{2,40}$").hasMatch(line)) return false;
    final words = line.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty || words.length > 4) return false;
    final lower = line.toLowerCase();
    return !_skipWords.any(lower.contains);
  }

  static String _titleCase(String s) => s
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
      .join(' ');
}
