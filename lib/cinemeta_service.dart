import 'dart:convert';
import 'package:http/http.dart' as http;

class CinemetaItem {
  final String imdbId;
  final String type; // 'movie' eller 'series'
  final String name;
  final String? poster;
  final String? background;
  final String? description;
  final String? releaseInfo;
  final String? imdbRating;

  CinemetaItem({
    required this.imdbId,
    required this.type,
    required this.name,
    this.poster,
    this.background,
    this.description,
    this.releaseInfo,
    this.imdbRating,
  });

  factory CinemetaItem.fromJson(Map<String, dynamic> json) {
    return CinemetaItem(
      imdbId: json['id']?.toString() ?? '',
      type: json['type']?.toString() ?? 'movie',
      name: json['name']?.toString() ?? 'Okänd titel',
      poster: json['poster']?.toString(),
      background: json['background']?.toString(),
      description: json['description']?.toString(),
      releaseInfo: json['releaseInfo']?.toString(),
      imdbRating: json['imdbRating']?.toString(),
    );
  }
}

class CinemetaService {
  static const String _base = 'https://v3-cinemeta.strem.io';

  /// Hämtar katalog: catalogId = 'top' (Populärt) eller 'year' (Nytt)
  Future<List<CinemetaItem>> getCatalog({
    required String type, // 'movie' eller 'series'
    String catalogId = 'top',
  }) async {
    final url = '$_base/catalog/$type/$catalogId.json';
    final res = await http.get(Uri.parse(url));
    if (res.statusCode != 200) {
      throw Exception('Kunde inte hämta Cinemeta-katalog (${res.statusCode})');
    }
    final data = jsonDecode(res.body);
    final List metas = data['metas'] ?? [];
    final List<CinemetaItem> result = [];
    for (final m in metas) {
      if (m is Map) {
        result.add(CinemetaItem.fromJson(Map<String, dynamic>.from(m)));
      }
    }
    return result;
  }

  /// Söker i Cinemeta efter film eller serie
  Future<List<CinemetaItem>> search({
    required String type,
    required String query,
  }) async {
    final encoded = Uri.encodeComponent(query.trim());
    final url = '$_base/catalog/$type/top/search=$encoded.json';
    final res = await http.get(Uri.parse(url));
    if (res.statusCode != 200) return [];
    final data = jsonDecode(res.body);
    final List metas = data['metas'] ?? [];
    final List<CinemetaItem> result = [];
    for (final m in metas) {
      if (m is Map) {
        result.add(CinemetaItem.fromJson(Map<String, dynamic>.from(m)));
      }
    }
    return result;
  }
}
