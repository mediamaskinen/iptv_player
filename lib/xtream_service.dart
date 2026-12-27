import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class XtreamCategory {
  final String id;
  final String name;

  XtreamCategory({required this.id, required this.name});

  factory XtreamCategory.fromJson(Map<String, dynamic> json) {
    return XtreamCategory(
      id: json['category_id'].toString(),
      name: json['category_name']?.toString() ?? 'Okänd kategori',
    );
  }
}

class XtreamChannel {
  final int streamId;
  final String name;
  final String categoryId;
  final String? iconUrl;
  final String? epgChannelId;

  XtreamChannel({
    required this.streamId,
    required this.name,
    required this.categoryId,
    this.iconUrl,
    this.epgChannelId,
  });

  factory XtreamChannel.fromJson(Map<String, dynamic> json) {
    return XtreamChannel(
      streamId: int.tryParse(json['stream_id'].toString()) ?? 0,
      name: json['name']?.toString() ?? 'Okänd kanal',
      categoryId: json['category_id']?.toString() ?? '',
      iconUrl: json['stream_icon']?.toString(),
      epgChannelId: json['epg_channel_id']?.toString(),
    );
  }
}

class XtreamVodItem {
  final int streamId;
  final String name;
  final String categoryId;
  final String? iconUrl;
  final String containerExtension;
  final String? rating;
  final String? plot;
  final String? tmdbId;

  XtreamVodItem({
    required this.streamId,
    required this.name,
    required this.categoryId,
    this.iconUrl,
    this.containerExtension = 'mp4',
    this.rating,
    this.plot,
    this.tmdbId,
  });

  factory XtreamVodItem.fromJson(Map<String, dynamic> json) {
    return XtreamVodItem(
      streamId: int.tryParse(json['stream_id'].toString()) ?? 0,
      name: json['name']?.toString() ?? 'Okänd film',
      categoryId: json['category_id']?.toString() ?? '',
      iconUrl: json['stream_icon']?.toString(),
      containerExtension:
          json['container_extension']?.toString().isNotEmpty == true
              ? json['container_extension'].toString()
              : 'mp4',
      rating: json['rating']?.toString(),
      plot: json['plot']?.toString(),
      tmdbId: json['tmdb']?.toString(),
    );
  }
}

class XtreamSeriesItem {
  final int seriesId;
  final String name;
  final String categoryId;
  final String? coverUrl;
  final String? plot;
  final String? rating;

  XtreamSeriesItem({
    required this.seriesId,
    required this.name,
    required this.categoryId,
    this.coverUrl,
    this.plot,
    this.rating,
  });

  factory XtreamSeriesItem.fromJson(Map<String, dynamic> json) {
    return XtreamSeriesItem(
      seriesId: int.tryParse(json['series_id'].toString()) ?? 0,
      name: json['name']?.toString() ?? 'Okänd serie',
      categoryId: json['category_id']?.toString() ?? '',
      coverUrl: json['cover']?.toString(),
      plot: json['plot']?.toString(),
      rating: json['rating']?.toString(),
    );
  }
}

class XtreamEpisode {
  final String id;
  final int season;
  final int episodeNum;
  final String title;
  final String containerExtension;

  XtreamEpisode({
    required this.id,
    required this.season,
    required this.episodeNum,
    required this.title,
    this.containerExtension = 'mp4',
  });

  factory XtreamEpisode.fromJson(Map<String, dynamic> json, int season) {
    return XtreamEpisode(
      id: json['id'].toString(),
      season: season,
      episodeNum: int.tryParse(json['episode_num'].toString()) ?? 0,
      title: json['title']?.toString() ?? 'Avsnitt',
      containerExtension:
          json['container_extension']?.toString().isNotEmpty == true
              ? json['container_extension'].toString()
              : 'mp4',
    );
  }
}

class StremioStream {
  final String name;
  final String title;
  final String? url;
  final String? infoHash;

  StremioStream({
    required this.name,
    required this.title,
    this.url,
    this.infoHash,
  });

  bool get isDirectUrl => url != null && url!.isNotEmpty;
}

class XtreamEpgProgram {
  final String title;
  final String description;
  final DateTime? start;
  final DateTime? end;

  XtreamEpgProgram({
    required this.title,
    required this.description,
    this.start,
    this.end,
  });

  static String _decodeBase64Safe(String raw) {
    if (raw.isEmpty) return '';
    try {
      return utf8.decode(base64Decode(raw));
    } catch (_) {
      return raw;
    }
  }

  static DateTime? _parseTimestamp(dynamic raw) {
    if (raw == null) return null;
    final secs = int.tryParse(raw.toString());
    if (secs != null && secs > 0) {
      return DateTime.fromMillisecondsSinceEpoch(secs * 1000);
    }
    return DateTime.tryParse(raw.toString());
  }

  factory XtreamEpgProgram.fromJson(Map<String, dynamic> json) {
    return XtreamEpgProgram(
      title: _decodeBase64Safe(json['title']?.toString() ?? ''),
      description: _decodeBase64Safe(json['description']?.toString() ?? ''),
      start: _parseTimestamp(json['start_timestamp'] ?? json['start']),
      end: _parseTimestamp(json['stop_timestamp'] ?? json['end']),
    );
  }

  bool get isNow {
    if (start == null || end == null) return false;
    final now = DateTime.now();
    return now.isAfter(start!) && now.isBefore(end!);
  }

  double get progress {
    if (start == null || end == null) return 0;
    final total = end!.difference(start!).inSeconds;
    if (total <= 0) return 0;
    final elapsed = DateTime.now().difference(start!).inSeconds;
    return (elapsed / total).clamp(0.0, 1.0);
  }
}

class _CacheEntry {
  final DateTime fetchedAt;
  final dynamic data;
  _CacheEntry(this.fetchedAt, this.data);
}

class XtreamService {
  static const String prefsCacheHours = 'xtream_cache_hours';
  static const int defaultCacheHours = 24;

  static const String prefsEpgEnabled = 'xtream_epg_enabled';
  static const String prefsEpgCacheHours = 'xtream_epg_cache_hours';
  static const int defaultEpgCacheHours = 6;

  static const Map<int, String> cacheIntervalOptions = {
    0: 'Varje gång (ingen cache)',
    6: 'Var 6:e timme',
    12: 'Var 12:e timme',
    24: 'Varje dygn (24 h)',
    168: 'Varje vecka (7 dagar)',
  };

  static const Map<int, String> epgCacheIntervalOptions = {
    0: 'Varje gång (ingen cache)',
    2: 'Var 2:a timme',
    6: 'Var 6:e timme',
    12: 'Var 12:e timme',
    24: 'Varje dygn (24 h)',
  };

  static final Map<String, _CacheEntry> _cache = {};
  static final Map<int, _CacheEntry> _epgCache = {};
  static _CacheEntry? _xmltvCache;

  /// Rensar all cachad IPTV- och EPG-data så nästa laddning hämtar nytt från leverantören.
  static void clearCache() {
    _cache.clear();
    _epgCache.clear();
    _xmltvCache = null;
  }

  /// Rensar enbart cachad EPG-data.
  static void clearEpgCache() {
    _epgCache.clear();
    _xmltvCache = null;
  }

  static Future<Duration> _getCacheDuration() async {
    final prefs = await SharedPreferences.getInstance();
    final hours = prefs.getInt(prefsCacheHours) ?? defaultCacheHours;
    return Duration(hours: hours);
  }

  Future<T> _cachedFetch<T>({
    required String cacheKey,
    required Future<T> Function() loader,
  }) async {
    final maxAge = await _getCacheDuration();
    if (maxAge > Duration.zero) {
      final entry = _cache[cacheKey];
      if (entry != null &&
          DateTime.now().difference(entry.fetchedAt) < maxAge &&
          entry.data is T) {
        return entry.data as T;
      }
    }
    final fresh = await loader();
    if (maxAge > Duration.zero) {
      _cache[cacheKey] = _CacheEntry(DateTime.now(), fresh);
    }
    return fresh;
  }

  final String serverUrl;
  final String username;
  final String password;

  XtreamService({
    required String serverUrl,
    required this.username,
    required this.password,
  }) : serverUrl = serverUrl.trim().replaceAll(RegExp(r'/$'), '');

  String get _baseApi =>
      '$serverUrl/player_api.php?username=${Uri.encodeComponent(username)}&password=${Uri.encodeComponent(password)}';

  Future<bool> checkLogin() async {
    final res = await http.get(Uri.parse(_baseApi));
    if (res.statusCode != 200) return false;
    final data = jsonDecode(res.body);
    return data is Map && data['user_info']?['auth'] == 1;
  }

  // --- LIVE TV ---
  Future<List<XtreamCategory>> getLiveCategories() async {
    final url = '$_baseApi&action=get_live_categories';
    return _cachedFetch(
      cacheKey: url,
      loader: () async {
        final res = await http.get(Uri.parse(url));
        if (res.statusCode != 200) {
          throw Exception(
              'Kunde inte hämta live-kategorier (${res.statusCode})');
        }
        final List data = jsonDecode(res.body);
        return data.map((e) => XtreamCategory.fromJson(e)).toList();
      },
    );
  }

  Future<List<XtreamChannel>> getLiveStreams({String? categoryId}) async {
    var url = '$_baseApi&action=get_live_streams';
    if (categoryId != null && categoryId.isNotEmpty) {
      url += '&category_id=${Uri.encodeComponent(categoryId)}';
    }
    return _cachedFetch(
      cacheKey: url,
      loader: () async {
        final res = await http.get(Uri.parse(url));
        if (res.statusCode != 200) {
          throw Exception('Kunde inte hämta kanaler (${res.statusCode})');
        }
        final List data = jsonDecode(res.body);
        return data.map((e) => XtreamChannel.fromJson(e)).toList();
      },
    );
  }

  String getLiveStreamUrl(int streamId, {String ext = 'm3u8'}) {
    return '$serverUrl/live/$username/$password/$streamId.$ext';
  }

  /// Hämtar kort EPG (TV-tablå) för en Live TV-kanal, med cache enligt inställningar.
  Future<List<XtreamEpgProgram>> getShortEpg(int streamId,
      {int limit = 8}) async {
    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool(prefsEpgEnabled) ?? true;
    final hours = prefs.getInt(prefsEpgCacheHours) ?? defaultEpgCacheHours;
    final maxAge = Duration(hours: hours);

    if (enabled && maxAge > Duration.zero) {
      final entry = _epgCache[streamId];
      if (entry != null &&
          DateTime.now().difference(entry.fetchedAt) < maxAge &&
          entry.data is List<XtreamEpgProgram>) {
        return entry.data as List<XtreamEpgProgram>;
      }
    }

    final url =
        '$_baseApi&action=get_short_epg&stream_id=$streamId&limit=$limit';
    final res = await http.get(Uri.parse(url));
    if (res.statusCode != 200) {
      throw Exception('Kunde inte hämta EPG (${res.statusCode})');
    }
    final data = jsonDecode(res.body);
    final List listings = (data is Map && data['epg_listings'] is List)
        ? data['epg_listings'] as List
        : const [];
    final programs = listings
        .whereType<Map>()
        .map((e) => XtreamEpgProgram.fromJson(Map<String, dynamic>.from(e)))
        .where((p) => p.title.isNotEmpty)
        .toList();

    if (enabled && maxAge > Duration.zero) {
      _epgCache[streamId] = _CacheEntry(DateTime.now(), programs);
    }
    return programs;
  }

  static String _unescapeXml(String input) {
    return input
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&#39;', "'");
  }

  static DateTime? _parseXmltvTime(String raw) {
    // Format: 20261227193000 +0100  (or without timezone)
    final m = RegExp(r'^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})(?:\s*([+-]\d{4}))?')
        .firstMatch(raw.trim());
    if (m == null) return null;
    final y = int.parse(m.group(1)!);
    final mo = int.parse(m.group(2)!);
    final d = int.parse(m.group(3)!);
    final h = int.parse(m.group(4)!);
    final mi = int.parse(m.group(5)!);
    final s = int.parse(m.group(6)!);
    final tz = m.group(7);
    if (tz != null) {
      final sign = tz.startsWith('-') ? -1 : 1;
      final tzH = int.parse(tz.substring(1, 3));
      final tzM = int.parse(tz.substring(3, 5));
      final offset = Duration(hours: tzH, minutes: tzM) * sign;
      return DateTime.utc(y, mo, d, h, mi, s).subtract(offset).toLocal();
    }
    return DateTime(y, mo, d, h, mi, s);
  }

  /// Hämtar full EPG från IPTV-leverantörens egna `xmltv.php` (1 anrop för alla kanaler).
  /// Returnerar en karta `channelId -> List<XtreamEpgProgram>` filtrerad till [-6h, +36h].
  Future<Map<String, List<XtreamEpgProgram>>> getXmltvEpg() async {
    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool(prefsEpgEnabled) ?? true;
    final hours = prefs.getInt(prefsEpgCacheHours) ?? defaultEpgCacheHours;
    final maxAge = Duration(hours: hours);

    if (enabled && maxAge > Duration.zero && _xmltvCache != null) {
      if (DateTime.now().difference(_xmltvCache!.fetchedAt) < maxAge &&
          _xmltvCache!.data is Map<String, List<XtreamEpgProgram>>) {
        return _xmltvCache!.data as Map<String, List<XtreamEpgProgram>>;
      }
    }

    final url =
        '$serverUrl/xmltv.php?username=${Uri.encodeComponent(username)}&password=${Uri.encodeComponent(password)}';
    final res = await http.get(Uri.parse(url));
    if (res.statusCode != 200) {
      // ignore: avoid_print
      print('XMLTV HTTP ERROR: ${res.statusCode}');
      throw Exception('Kunde inte hämta XMLTV EPG (${res.statusCode})');
    }

    final xml = utf8.decode(res.bodyBytes, allowMalformed: true);
    // ignore: avoid_print
    print('XMLTV LOADED: ${res.bodyBytes.length} bytes');
    final now = DateTime.now();
    final minTime = now.subtract(const Duration(hours: 6));
    final maxTime = now.add(const Duration(hours: 36));

    final progRegex = RegExp(
      r'<programme\s+([^>]+)>([\s\S]*?)</programme>',
    );
    final startAttrRegex = RegExp(r'''start=["']([^"']+)["']''');
    final stopAttrRegex = RegExp(r'''stop=["']([^"']+)["']''');
    final channelAttrRegex = RegExp(r'''channel=["']([^"']+)["']''');
    final titleRegex = RegExp(r'<title[^>]*>([\s\S]*?)</title>');
    final descRegex = RegExp(r'<desc[^>]*>([\s\S]*?)</desc>');

    final Map<String, List<XtreamEpgProgram>> result = {};

    for (final m in progRegex.allMatches(xml)) {
      final attrs = m.group(1)!;
      final startM = startAttrRegex.firstMatch(attrs);
      final stopM = stopAttrRegex.firstMatch(attrs);
      final chanM = channelAttrRegex.firstMatch(attrs);
      if (startM == null || stopM == null || chanM == null) continue;

      final start = _parseXmltvTime(startM.group(1)!);
      final end = _parseXmltvTime(stopM.group(1)!);
      if (start == null || end == null) continue;
      if (end.isBefore(minTime) || start.isAfter(maxTime)) continue;

      final channelId = _unescapeXml(chanM.group(1)!).trim().toLowerCase();
      final body = m.group(2)!;
      final titleMatch = titleRegex.firstMatch(body);
      final title = titleMatch != null
          ? _unescapeXml(titleMatch.group(1)!).trim()
          : '';
      if (title.isEmpty) continue;
      final descMatch = descRegex.firstMatch(body);
      final desc = descMatch != null
          ? _unescapeXml(descMatch.group(1)!).trim()
          : '';

      result.putIfAbsent(channelId, () => []).add(
            XtreamEpgProgram(
              title: title,
              description: desc,
              start: start,
              end: end,
            ),
          );
    }

    for (final list in result.values) {
      list.sort((a, b) =>
          (a.start ?? DateTime(0)).compareTo(b.start ?? DateTime(0)));
    }
    // ignore: avoid_print
    print('XMLTV PARSED: ${result.length} channels (sample: ${result.keys.take(3).toList()})');

    if (enabled && maxAge > Duration.zero) {
      _xmltvCache = _CacheEntry(DateTime.now(), result);
    }
    return result;
  }

  // --- VOD / FILMER ---
  Future<List<XtreamCategory>> getVodCategories() async {
    final url = '$_baseApi&action=get_vod_categories';
    return _cachedFetch(
      cacheKey: url,
      loader: () async {
        final res = await http.get(Uri.parse(url));
        if (res.statusCode != 200) {
          throw Exception(
              'Kunde inte hämta filmkategorier (${res.statusCode})');
        }
        final List data = jsonDecode(res.body);
        return data.map((e) => XtreamCategory.fromJson(e)).toList();
      },
    );
  }

  Future<List<XtreamVodItem>> getVodStreams({String? categoryId}) async {
    var url = '$_baseApi&action=get_vod_streams';
    if (categoryId != null && categoryId.isNotEmpty) {
      url += '&category_id=${Uri.encodeComponent(categoryId)}';
    }
    return _cachedFetch(
      cacheKey: url,
      loader: () async {
        final res = await http.get(Uri.parse(url));
        if (res.statusCode != 200) {
          throw Exception('Kunde inte hämta filmer (${res.statusCode})');
        }
        final List data = jsonDecode(res.body);
        return data.map((e) => XtreamVodItem.fromJson(e)).toList();
      },
    );
  }

  String getVodStreamUrl(int streamId, String ext) {
    return '$serverUrl/movie/$username/$password/$streamId.$ext';
  }

  // --- SERIER ---
  Future<List<XtreamCategory>> getSeriesCategories() async {
    final url = '$_baseApi&action=get_series_categories';
    return _cachedFetch(
      cacheKey: url,
      loader: () async {
        final res = await http.get(Uri.parse(url));
        if (res.statusCode != 200) {
          throw Exception(
              'Kunde inte hämta seriekategorier (${res.statusCode})');
        }
        final List data = jsonDecode(res.body);
        return data.map((e) => XtreamCategory.fromJson(e)).toList();
      },
    );
  }

  Future<List<XtreamSeriesItem>> getSeries({String? categoryId}) async {
    var url = '$_baseApi&action=get_series';
    if (categoryId != null && categoryId.isNotEmpty) {
      url += '&category_id=${Uri.encodeComponent(categoryId)}';
    }
    return _cachedFetch(
      cacheKey: url,
      loader: () async {
        final res = await http.get(Uri.parse(url));
        if (res.statusCode != 200) {
          throw Exception('Kunde inte hämta serier (${res.statusCode})');
        }
        final List data = jsonDecode(res.body);
        return data.map((e) => XtreamSeriesItem.fromJson(e)).toList();
      },
    );
  }

  Future<List<XtreamEpisode>> getSeriesEpisodes(int seriesId) async {
    final res = await http
        .get(Uri.parse('$_baseApi&action=get_series_info&series_id=$seriesId'));
    if (res.statusCode != 200) {
      throw Exception('Kunde inte hämta avsnitt (${res.statusCode})');
    }
    final data = jsonDecode(res.body);
    final episodesMap = data['episodes'];
    final List<XtreamEpisode> result = [];
    if (episodesMap is Map) {
      episodesMap.forEach((seasonKey, list) {
        final season = int.tryParse(seasonKey.toString()) ?? 1;
        if (list is List) {
          for (final ep in list) {
            result.add(XtreamEpisode.fromJson(ep, season));
          }
        }
      });
    }
    return result;
  }

  String getSeriesEpisodeUrl(String episodeId, String ext) {
    return '$serverUrl/series/$username/$password/$episodeId.$ext';
  }

  // --- STREMIO ADDON (läser både HTTPS-url och infoHash) ---
  Future<List<StremioStream>> fetchStremioStreams({
    required String addonManifestUrl,
    required String type, // 'movie' eller 'series'
    required String imdbId,
  }) async {
    final base = addonManifestUrl
        .trim()
        .replaceAll(RegExp(r'/manifest\.json$'), '')
        .replaceAll(RegExp(r'/$'), '');
    if (base.isEmpty || imdbId.isEmpty) return [];

    final res = await http.get(Uri.parse('$base/stream/$type/$imdbId.json'));
    if (res.statusCode != 200) return [];
    final data = jsonDecode(res.body);
    final List streams = data['streams'] ?? [];
    final List<StremioStream> result = [];

    for (final s in streams) {
      if (s is Map) {
        final url = s['url']?.toString();
        final infoHash = s['infoHash']?.toString();
        if ((url != null && url.isNotEmpty) ||
            (infoHash != null && infoHash.isNotEmpty)) {
          result.add(
            StremioStream(
              name: s['name']?.toString() ?? 'Stremio',
              title: s['title']?.toString() ??
                  s['description']?.toString() ??
                  'Ström',
              url: url,
              infoHash: infoHash,
            ),
          );
        }
      }
    }
    return result;
  }
}
