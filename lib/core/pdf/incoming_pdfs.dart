import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// A PDF sent to the app by another app, copied to a temporary file.
class IncomingPdf {
  const IncomingPdf({this.path, this.name, this.error});

  final String? path;
  final String? name;
  final String? error;
}

/// Bridge to the iOS "Open in Study PDF" handler.
class IncomingPdfs {
  static const channel = MethodChannel('study_pdf/incoming');

  static bool get _supported => defaultTargetPlatform == TargetPlatform.iOS;

  static void listen(VoidCallback? onAvailable) {
    if (!_supported) return;
    channel.setMethodCallHandler(
      onAvailable == null
          ? null
          : (call) async {
              if (call.method == 'available') onAvailable();
            },
    );
  }

  static Future<List<IncomingPdf>> takePending() async {
    if (!_supported) return const [];
    try {
      final items = await channel.invokeListMethod<Map<Object?, Object?>>(
        'takePending',
      );
      return [
        for (final item in items ?? const <Map<Object?, Object?>>[])
          IncomingPdf(
            path: item['path'] as String?,
            name: item['name'] as String?,
            error: item['error'] as String?,
          ),
      ];
    } on MissingPluginException {
      return const [];
    }
  }
}
