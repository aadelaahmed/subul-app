import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

/// A picture the admin picked from the phone (or the computer, on the web): its bytes and its type.
class PickedPicture {
  const PickedPicture(this.bytes, this.contentType);

  final Uint8List bytes;

  /// e.g. image/jpeg, sent as the upload's Content-Type.
  final String contentType;
}

/// Picks a clip's own picture (doc 38) from the phone's photos. A seam: tests set [pick] to return a picture without
/// opening anything, and put it back afterwards.
class PicturePicker {
  PicturePicker._();

  static Future<PickedPicture?> Function() pick = _fromPhotos;

  /// The system photo picker (no permission on Android). Made smaller on the phone first (at most 1600 px, JPEG 85):
  /// the server keeps 800 px anyway, and a phone photo of several MB would take long to send.
  static Future<PickedPicture?> _fromPhotos() async {
    final file = await ImagePicker()
        .pickImage(source: ImageSource.gallery, maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
    if (file == null) return null;
    return PickedPicture(await file.readAsBytes(), file.mimeType ?? typeOf(file.name));
  }

  /// The type from a file name, when the picker does not say it.
  static String typeOf(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }
}
