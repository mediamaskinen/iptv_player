import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Globala inställningar för videouppspelning (media_kit / libmpv).
class PlayerSettings {
  static const String prefsBufferKb = 'player_buffer_kb';
  static const String _legacyPrefsBufferMb = 'player_buffer_mb';
  static const int defaultBufferKb = 32 * 1024;
  static const int minBufferKb = 512;

  /// Väljbara buffertstorlekar i kB.
  static const Map<int, String> bufferOptions = {
    512: 'Minimal (512 kB – snabbast)',
    1024: 'Liten (1 MB – snabb start)',
    4 * 1024: 'Standard-liten (4 MB)',
    16 * 1024: 'Standard (16 MB)',
    32 * 1024: 'Stor (32 MB)',
    64 * 1024: 'Extra stor (64 MB)',
    128 * 1024: 'Maximal (128 MB)',
  };

  static int _bufferKb = defaultBufferKb;

  static int get bufferKb =>
      bufferOptions.containsKey(_bufferKb) ? _bufferKb : minBufferKb;

  static int get bufferBytes => bufferKb * 1024;

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final savedKb = prefs.getInt(prefsBufferKb);
    if (savedKb != null) {
      _bufferKb =
          bufferOptions.containsKey(savedKb) ? savedKb : defaultBufferKb;
      return;
    }
    // Migrera från äldre inställning i MB.
    final legacyMb = prefs.getInt(_legacyPrefsBufferMb);
    if (legacyMb != null) {
      final kb = legacyMb <= 0 ? minBufferKb : legacyMb * 1024;
      _bufferKb = bufferOptions.containsKey(kb) ? kb : defaultBufferKb;
      await prefs.setInt(prefsBufferKb, _bufferKb);
      await prefs.remove(_legacyPrefsBufferMb);
      return;
    }
    _bufferKb = defaultBufferKb;
  }

  static Future<void> setBufferKb(int kb) async {
    final value = bufferOptions.containsKey(kb) ? kb : minBufferKb;
    _bufferKb = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(prefsBufferKb, value);
  }
}

/// Inställning för overlayn som visar videoströmmens kvalitet/codec/ljud.
class StreamInfoSettings {
  static const String prefsShow = 'show_stream_info_overlay';
  static final ValueNotifier<bool> visible = ValueNotifier<bool>(true);

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    visible.value = prefs.getBool(prefsShow) ?? true;
  }

  static Future<void> setVisible(bool value) async {
    visible.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(prefsShow, value);
  }
}
