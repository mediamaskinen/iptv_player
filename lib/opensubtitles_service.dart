import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class SubtitleStyleConfig {
  final double fontSize;
  final String textColorKey;
  final double bgOpacity;

  const SubtitleStyleConfig({
    this.fontSize = 32.0,
    this.textColorKey = 'white',
    this.bgOpacity = 0.55,
  });

  static const Map<String, String> colorLabels = {
    'white': 'Vit',
    'yellow': 'Gul',
    'cyan': 'Cyan',
    'green': 'Grön',
  };

  Color get textColor {
    switch (textColorKey) {
      case 'yellow':
        return Colors.yellow;
      case 'cyan':
        return Colors.cyanAccent;
      case 'green':
        return Colors.lightGreenAccent;
      case 'white':
      default:
        return Colors.white;
    }
  }

  Color get backgroundColor =>
      Colors.black.withValues(alpha: bgOpacity.clamp(0.0, 1.0));

  static const String prefsFontSize = 'subtitle_font_size';
  static const String prefsTextColor = 'subtitle_text_color';
  static const String prefsBgOpacity = 'subtitle_bg_opacity';

  static Future<SubtitleStyleConfig> load() async {
    final prefs = await SharedPreferences.getInstance();
    return SubtitleStyleConfig(
      fontSize: prefs.getDouble(prefsFontSize) ?? 32.0,
      textColorKey: prefs.getString(prefsTextColor) ?? 'white',
      bgOpacity: prefs.getDouble(prefsBgOpacity) ?? 0.55,
    );
  }

  static Future<void> save({
    required double fontSize,
    required String textColorKey,
    required double bgOpacity,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(prefsFontSize, fontSize);
    await prefs.setString(prefsTextColor, textColorKey);
    await prefs.setDouble(prefsBgOpacity, bgOpacity);
  }
}

class OpenSubtitleResult {
  final int fileId;
  final String fileName;
  final String language;
  final String? release;
  final int downloadCount;
  final bool hearingImpaired;
  final String? directUrl;

  const OpenSubtitleResult({
    this.fileId = 0,
    required this.fileName,
    required this.language,
    this.release,
    this.downloadCount = 0,
    this.hearingImpaired = false,
    this.directUrl,
  });

  factory OpenSubtitleResult.fromJson(Map<String, dynamic> json) {
    final attrs = json['attributes'] as Map<String, dynamic>? ?? {};
    final files = (attrs['files'] as List<dynamic>?) ?? const [];
    final firstFile =
        files.isNotEmpty ? (files.first as Map<String, dynamic>) : const {};

    return OpenSubtitleResult(
      fileId: int.tryParse(firstFile['file_id']?.toString() ?? '') ?? 0,
      fileName: firstFile['file_name']?.toString() ??
          attrs['release']?.toString() ??
          'Undertext',
      language: attrs['language']?.toString() ?? '',
      release: attrs['release']?.toString(),
      downloadCount:
          int.tryParse(attrs['download_count']?.toString() ?? '') ?? 0,
      hearingImpaired: attrs['hearing_impaired'] == true,
    );
  }
}

class OpenSubtitlesService {
  static const String _baseUrl = 'https://api.opensubtitles.com/api/v1';
  static const String _v3BaseUrl = 'https://opensubtitles-v3.strem.io';
  static const String _cinemetaUrl = 'https://v3-cinemeta.strem.io';
  static const String _userAgent = 'IPTVPlayerFlutter v1.0';

  static const String prefsApiKey = 'opensubtitles_api_key';
  static const String prefsLanguage = 'opensubtitles_language';
  static const String defaultLanguage = 'sv';

  static const Map<String, String> supportedLanguages = {
    'sv': 'Svenska',
    'en': 'Engelska',
    'no': 'Norska',
    'da': 'Danska',
    'fi': 'Finska',
    'de': 'Tyska',
    'es': 'Spanska',
    'fr': 'Franska',
    'it': 'Italienska',
    'nl': 'Nederländska',
    'pl': 'Polska',
    'ar': 'Arabiska',
    'tr': 'Turkiska',
  };

  /// Aliaser för ISO-koder, engelska och svenska namn – används både för
  /// OpenSubtitles-resultat och inbäddade undertexter från IPTV-strömmen.
  static const Map<String, List<String>> _langAliases = {
    'sv': [
      'sv', 'swe', 'sve', 'se', 'svenska', 'swedish', 'sv-se',
    ],
    'en': [
      'en', 'eng', 'en-us', 'en-gb', 'english', 'engelska',
    ],
    'no': [
      'no', 'nor', 'nob', 'nno', 'norska', 'norwegian',
    ],
    'da': [
      'da', 'dan', 'dk', 'danska', 'danish',
    ],
    'fi': [
      'fi', 'fin', 'suomi', 'finnish', 'finska',
    ],
    'de': [
      'de', 'ger', 'deu', 'tyska', 'german',
    ],
    'es': [
      'es', 'spa', 'spanska', 'spanish',
    ],
    'fr': [
      'fr', 'fre', 'fra', 'franska', 'french',
    ],
    'it': [
      'it', 'ita', 'italienska', 'italian',
    ],
    'nl': [
      'nl', 'dut', 'nld', 'nederländska', 'dutch',
    ],
    'pl': [
      'pl', 'pol', 'polska', 'polish',
    ],
    'ar': [
      'ar', 'ara', 'arabiska', 'arabic',
    ],
    'tr': [
      'tr', 'tur', 'turkiska', 'turkish',
    ],
  };

  static bool matchesLanguage(String subLang, String selectedLang) {
    return matchesTrackLanguage(subLang, selectedLang);
  }

  /// Matchar både korta koder ('sv', 'swe', 'sv-se') och textetiketter
  /// ('Svenska', 'Swedish', 'Danish', 'Danska') från inbäddade spår.
  static bool matchesTrackLanguage(String label, String selectedLang) {
    final norm = label.trim().toLowerCase();
    if (norm.isEmpty || norm == 'und' || norm == 'unknown') return false;
    final aliases = _langAliases[selectedLang] ?? [selectedLang.toLowerCase()];
    for (final alias in aliases) {
      if (alias.length <= 2) {
        final boundary = RegExp(
            r'(^|[^a-z0-9])${RegExp.escape(alias)}([^a-z0-9]|$)');
        if (boundary.hasMatch(norm)) return true;
      } else if (norm.contains(alias)) {
        return true;
      }
    }
    return false;
  }

  /// Översätter en ISO-kod eller alias ('swe', 'sv-se', 'Swedish') till
  /// svenskt språknamn, t.ex. 'Svenska'. Returnerar null om okänt.
  static String? displayLanguageName(String code) {
    final norm = code.trim().toLowerCase();
    for (final entry in _langAliases.entries) {
      if (entry.value.contains(norm)) {
        return supportedLanguages[entry.key];
      }
    }
    return null;
  }

  /// Fetch subtitles via OpenSubtitles v3 (Stremio addon) – no API key needed!
  static Future<List<OpenSubtitleResult>> fetchV3Subtitles({
    required String language,
    String? imdbId,
    String? query,
    bool isSeries = false,
    int? season,
    int? episode,
  }) async {
    String? resolvedImdbId = imdbId?.trim();
    bool resolvedIsSeries = isSeries;

    if ((resolvedImdbId == null || resolvedImdbId.isEmpty) &&
        query != null &&
        query.trim().isNotEmpty) {
      final found = await _lookupImdbIdByTitle(query.trim());
      if (found != null) {
        resolvedImdbId = found.$1;
        resolvedIsSeries = found.$2;
      }
    }

    if (resolvedImdbId == null || resolvedImdbId.isEmpty) {
      throw Exception(
          'Hittade inget IMDb-ID för "$query". Prova att förenkla sökordet (t.ex. bara filmtiteln).');
    }

    final type = resolvedIsSeries ? 'series' : 'movie';
    final idPart = (resolvedIsSeries && season != null && episode != null)
        ? '$resolvedImdbId:$season:$episode'
        : resolvedImdbId;

    final uri = Uri.parse('$_v3BaseUrl/subtitles/$type/$idPart.json');
    final res = await http.get(uri, headers: {'User-Agent': _userAgent});

    if (res.statusCode != 200) {
      throw Exception(
          'Kunde inte hämta undertexter från OpenSubtitles v3 (HTTP ${res.statusCode}).');
    }

    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final rawList = (body['subtitles'] as List<dynamic>?) ?? const [];

    final all = rawList
        .map((e) => e as Map<String, dynamic>)
        .map((m) {
          final url = m['url']?.toString() ?? '';
          final lang = m['lang']?.toString() ?? '';
          final id = m['id']?.toString() ?? 'Undertext';
          return OpenSubtitleResult(
            fileName: '${lang.toUpperCase()} • $id',
            language: lang,
            directUrl: url,
          );
        })
        .where((r) => r.directUrl != null && r.directUrl!.isNotEmpty)
        .toList();

    final filtered =
        all.where((r) => matchesLanguage(r.language, language)).toList();

    // Return matching language first; if none found, return empty so UI can inform user
    return filtered;
  }

  /// Looks up IMDb ID via Cinemeta (free, no key required).
  static Future<(String, bool)?> _lookupImdbIdByTitle(String title) async {
    final cleaned = title
        .replaceAll(RegExp(r'\(\d{4}\)'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final encoded = Uri.encodeComponent(cleaned);

    for (final type in ['movie', 'series']) {
      try {
        final uri =
            Uri.parse('$_cinemetaUrl/catalog/$type/top/search=$encoded.json');
        final res = await http.get(uri, headers: {'User-Agent': _userAgent});
        if (res.statusCode == 200) {
          final body = jsonDecode(res.body) as Map<String, dynamic>;
          final metas = (body['metas'] as List<dynamic>?) ?? const [];
          if (metas.isNotEmpty) {
            final first = metas.first as Map<String, dynamic>;
            final id = first['imdb_id']?.toString() ?? first['id']?.toString();
            if (id != null && id.startsWith('tt')) {
              return (id, type == 'series');
            }
          }
        }
      } catch (_) {
        // Ignore and try next type
      }
    }
    return null;
  }

  static Map<String, String> _headers(String apiKey) => {
        'Api-Key': apiKey.trim(),
        'User-Agent': _userAgent,
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      };

  static Future<List<OpenSubtitleResult>> searchSubtitles({
    required String apiKey,
    required String language,
    String? query,
    String? imdbId,
    int? season,
    int? episode,
  }) async {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) {
      throw Exception('Ingen OpenSubtitles API-nyckel är inställd.');
    }

    final params = <String, String>{
      if (language.isNotEmpty) 'languages': language,
      'order_by': 'download_count',
      'order_direction': 'desc',
    };

    if (imdbId != null && imdbId.trim().isNotEmpty) {
      final numeric = imdbId.replaceAll(RegExp(r'[^0-9]'), '');
      if (numeric.isNotEmpty) {
        params['imdb_id'] = numeric;
      }
    }
    if (query != null && query.trim().isNotEmpty) {
      params['query'] = query.trim();
    }
    if (season != null) params['season_number'] = season.toString();
    if (episode != null) params['episode_number'] = episode.toString();

    final uri =
        Uri.parse('$_baseUrl/subtitles').replace(queryParameters: params);
    final res = await http.get(uri, headers: _headers(trimmedKey));

    if (res.statusCode == 401 || res.statusCode == 403) {
      throw Exception('Ogiltig OpenSubtitles API-nyckel (${res.statusCode}).');
    }
    if (res.statusCode != 200) {
      throw Exception('Kunde inte söka undertexter (HTTP ${res.statusCode}).');
    }

    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final data = (body['data'] as List<dynamic>?) ?? const [];

    return data
        .map((e) => OpenSubtitleResult.fromJson(e as Map<String, dynamic>))
        .where((r) => r.fileId > 0)
        .toList();
  }

  static Future<String> getDownloadUrl({
    required String apiKey,
    required int fileId,
  }) async {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) {
      throw Exception('Ingen OpenSubtitles API-nyckel är inställd.');
    }

    final uri = Uri.parse('$_baseUrl/download');
    final res = await http.post(
      uri,
      headers: _headers(trimmedKey),
      body: jsonEncode({'file_id': fileId}),
    );

    if (res.statusCode == 406) {
      throw Exception('Daglig nedladdningsgräns på OpenSubtitles nådd.');
    }
    if (res.statusCode != 200) {
      throw Exception(
          'Kunde inte hämta nedladdningslänk (HTTP ${res.statusCode}).');
    }

    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final link = body['link']?.toString() ?? '';
    if (link.isEmpty) {
      throw Exception('OpenSubtitles returnerade ingen nedladdningslänk.');
    }
    return link;
  }
}


/// Globalt valt standardspråk för undertexter, synkat med Inställningar.
class SubtitleLanguageSettings {
  static final ValueNotifier<String> preferred =
      ValueNotifier<String>(OpenSubtitlesService.defaultLanguage);

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(OpenSubtitlesService.prefsLanguage) ??
        OpenSubtitlesService.defaultLanguage;
    preferred.value = OpenSubtitlesService.supportedLanguages.containsKey(saved)
        ? saved
        : OpenSubtitlesService.defaultLanguage;
  }

  static Future<void> setLanguage(String lang) async {
    preferred.value = lang;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(OpenSubtitlesService.prefsLanguage, lang);
  }
}
