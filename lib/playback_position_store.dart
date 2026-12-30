import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class PlaybackPosition {
  final Duration position;
  final Duration? duration;
  final DateTime updatedAt;

  const PlaybackPosition({
    required this.position,
    this.duration,
    required this.updatedAt,
  });
}

/// Sparar senaste uppspelningsposition för VOD (filmer/serier) i SharedPreferences.
class PlaybackPositionStore {
  static const String _prefsKey = 'vod_playback_positions';
  static const Duration maxAge = Duration(days: 30);

  /// Stabil nyckel utan att spara hela URL:en (som kan innehålla lösenord).
  static String keyFor(String url) {
    const int offset = 0xcbf29ce484222325;
    const int prime = 0x100000001b3;
    var hash = offset;
    for (final byte in utf8.encode(url)) {
      hash ^= byte;
      hash = (hash * prime) & 0xFFFFFFFFFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(16, '0');
  }

  static Future<Map<String, dynamic>> _readAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      // ignore corrupt data
    }
    return {};
  }

  static Future<void> _writeAll(Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(data));
  }

  static Future<PlaybackPosition?> load(String key) async {
    final data = await _readAll();
    final entry = data[key];
    if (entry is! Map<String, dynamic>) return null;
    final posMs = entry['positionMs'];
    if (posMs is! int || posMs <= 0) return null;
    final updatedMs = entry['updatedAt'];
    final updatedAt = updatedMs is int
        ? DateTime.fromMillisecondsSinceEpoch(updatedMs)
        : DateTime.fromMillisecondsSinceEpoch(0);
    if (DateTime.now().difference(updatedAt) > maxAge) {
      await clear(key);
      return null;
    }
    final durMs = entry['durationMs'];
    return PlaybackPosition(
      position: Duration(milliseconds: posMs),
      duration: durMs is int && durMs > 0 ? Duration(milliseconds: durMs) : null,
      updatedAt: updatedAt,
    );
  }

  static Future<void> save(
    String key, {
    required Duration position,
    Duration? duration,
  }) async {
    final data = await _readAll();
    data[key] = {
      'positionMs': position.inMilliseconds,
      if (duration != null && duration.inMilliseconds > 0)
        'durationMs': duration.inMilliseconds,
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    };
    await _writeAll(data);
  }

  static Future<void> clear(String key) async {
    final data = await _readAll();
    if (data.remove(key) != null) {
      await _writeAll(data);
    }
  }
}
