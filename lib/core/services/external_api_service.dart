import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:http/http.dart' as http;
import 'logger_service.dart';
import 'api_client.dart';

/// Servicio singleton que envuelve múltiples APIs de medios de terceros (Google Books,
/// MyAnimeList, MangaDex, OMDb y TMDb).
///
/// TMDb, Google Books y MyAnimeList se enrutan a través del proxy del backend para
/// que las claves de API nunca se distribuyan en los binarios de la app. El resto de
/// fuentes (MangaDex, OMDb) se siguen llamando directamente.
///
/// Cada método devuelve una lista normalizada de registros `Map<String, dynamic>`
/// con campos consistentes entre fuentes (`name`, `description`, `imagePath`,
/// `year`, `externalRating`, etc.).
class ExternalApiService {
  /// Instancia global singleton.
  static final ExternalApiService instance = ExternalApiService._();
  final LoggerService _logger = LoggerService.instance;

  ExternalApiService._();

  /// Traduce una cadena de estado cruda de MAL/MangaDex al español.
  ///
  /// Devuelve [status] sin cambios cuando la cadena no coincide con ningún valor conocido,
  /// y devuelve una cadena vacía cuando [status] es `null`.
  String _translateStatus(String? status) {
    if (status == null) return '';
    switch (status.toLowerCase()) {
      case 'finished':
        return 'Finalizado';
      case 'airing':
        return 'En emisión';
      case 'completed':
        return 'Completado';
      case 'publishing':
        return 'Publicando';
      case 'hiatus':
        return 'En pausa';
      case 'discontinued':
        return 'Descontinuado';
      case 'not yet aired':
        return 'Sin emitir';
      case 'currently publishing':
        return 'En publicación';
      default:
        return status;
    }
  }

  /// Busca volúmenes en Google Books que coincidan con [query] y devuelve hasta 10
  /// resultados normalizados para la [page] dada.
  ///
  /// La búsqueda se realiza a través del proxy del backend para proteger la clave
  /// de API. El parámetro [apiKey] se ignora (se mantiene por compatibilidad).
  ///
  /// [query] La cadena de búsqueda (título, autor, ISBN, etc.).
  /// [page] Número de página basado en 1; convertido internamente a un `startIndex`.
  Future<List<Map<String, dynamic>>> searchBooks({
    int page = 1,
    required String query,
    String? apiKey,
    String? author,
    bool mangaMode = false,
    bool comicMode = false,
  }) async {
    final int startIndex = (page - 1) * 15;
    final effectiveQuery = (author != null && author.trim().isNotEmpty)
        ? '$query+inauthor:${Uri.encodeComponent(author.trim())}'
        : query;

    const _comicKeywords = [
      'comic', 'comics', 'graphic novel', 'graphic novels',
      'superhero', 'bd', 'bande dessinée',
      'cómic', 'cómics', 'novela gráfica', 'tebeo', 'historieta',
      'comic books', 'comic book',
    ];
    const _mangaKeywords = ['manga', 'manhwa', 'manhua'];

    // Para comic mode, busca en paralelo la query original y "{query} comics"
    // para encontrar ediciones españolas de títulos anglosajones.
    Future<List> _fetchItems(String q) async {
      try {
        final response = await ApiClient.instance.dio.get(
          '/search/books',
          queryParameters: {
            'query': q,
            'startIndex': startIndex,
            'maxResults': 15,
            'printType': 'books',
          },
        );
        if (response.statusCode == 200) {
          final data = response.data is String
              ? json.decode(response.data as String)
              : response.data;
          return data['items'] as List? ?? [];
        }
      } catch (_) {}
      return [];
    }

    try {
      List rawItems;
      if (comicMode) {
        final queryHasComicWord = effectiveQuery.toLowerCase().contains('comic');
        final futures = [
          _fetchItems(effectiveQuery),
          if (!queryHasComicWord) _fetchItems('$effectiveQuery comics'),
        ];
        final pages = await Future.wait(futures);
        // Fusionar y deduplicar por remoteId
        final seen = <String>{};
        rawItems = pages
            .expand((p) => p)
            .where((item) => seen.add(item['id'] as String))
            .toList();
      } else {
        rawItems = await _fetchItems(effectiveQuery);
      }

      const _bookExcludeTerms = [
        'proceedings', 'dissertation', 'thesis', 'working paper',
        'technical report', 'annual report', 'bulletin of',
        'conference on', 'conference proceedings', 'journal of',
        'law review', 'study guide', 'study aids',
        'acta ', 'transactions on', 'symposium on',
      ];
      const _descExcludeTerms = [
        'masterarbeit', 'bachelorarbeit', 'bachelor thesis', 'master thesis',
        'phd thesis', 'doctoral thesis', 'doctoral dissertation',
        'forschungsarbeit', 'seminararbeit', 'hausarbeit',
        'university press', 'academic press',
      ];

      final keywords = comicMode ? _comicKeywords : (mangaMode ? _mangaKeywords : null);

      final results = rawItems
          .where((item) {
            final info = item['volumeInfo'];
            if (info['title'] == null) return false;

            final title = (info['title'] ?? '').toString().toLowerCase();
            final categories = ((info['categories'] as List?) ?? [])
                .map((c) => c.toString().toLowerCase())
                .join(' ');

            if (keywords != null) {
              final description = (info['description'] ?? '').toString().toLowerCase();
              return keywords.any((k) =>
                  categories.contains(k) || title.contains(k) || description.contains(k));
            }

            // Modo libro normal: excluir papers, documentos académicos y contenido muy corto
            final pageCount = info['pageCount'] as int?;
            if (pageCount != null && pageCount < 30) return false;

            // Sin portada → muy probablemente paper o documento digitalizado
            final imageLinks = info['imageLinks'];
            if (imageLinks == null) return false;

            final combined = '$title $categories';
            if (_bookExcludeTerms.any((t) => combined.contains(t))) return false;

            final description = (info['description'] ?? '').toString().toLowerCase();
            if (_descExcludeTerms.any((t) => description.contains(t))) return false;

            return true;
          })
          .map((item) {
            final info = item['volumeInfo'];
            final industryIdentifiers =
                info['industryIdentifiers'] as List? ?? [];
            String? isbn;
            for (final id in industryIdentifiers) {
              if (id['type'] == 'ISBN_13') {
                isbn = id['identifier'];
                break;
              }
            }
            isbn ??= industryIdentifiers.isNotEmpty
                ? industryIdentifiers.first['identifier']
                : null;

            // Normalizar idioma
            String? language = info['language'];
            if (language == 'es') language = 'Español';
            else if (language == 'en') language = 'Inglés';
            else if (language == 'ja') language = 'Japonés';
            else if (language == 'fr') language = 'Francés';
            else if (language == 'de') language = 'Alemán';
            else if (language == 'it') language = 'Italiano';
            else if (language == 'pt') language = 'Portugués';

            // Extraer año
            String? publishedDate = info['publishedDate'];
            String? year;
            if (publishedDate != null && publishedDate.length >= 4) {
              year = publishedDate.substring(0, 4);
            }

            // Preferir smallThumbnail como fallback si no hay thumbnail
            final imageLinks = info['imageLinks'] as Map?;
            String? thumbnail = imageLinks?['thumbnail']
                ?? imageLinks?['smallThumbnail'];
            String? large = imageLinks?['large']
                ?? imageLinks?['extraLarge']
                ?? imageLinks?['medium']
                ?? thumbnail;

            return {
              'source': 'Google Books',
              'remoteId': item['id'],
              // No se usa `infoLink`: en los libros electrónicos apunta a
              // Google Play y arrastra la búsqueda del usuario.
              'googleBooksUrl':
                  'https://books.google.com/books?id=${Uri.encodeQueryComponent(item['id'] as String)}',
              'name': info['title'] ?? 'Sin título',
              'description': info['description'] ?? '',
              'imagePath': thumbnail?.replaceFirst('http:', 'https:'),
              'imagePathLarge': large?.replaceFirst('http:', 'https:'),
              'genre': (info['categories'] as List?)?.first ?? '',
              'author': (info['authors'] as List?)?.join(', ') ?? '',
              'publisher': info['publisher'] ?? '',
              'publishedDate': publishedDate ?? '',
              'year': year ?? '',
              'pageCount': info['pageCount'],
              'isbn': isbn,
              'language': language,
              'externalRating': (info['averageRating'] as num?)?.toDouble(),
              'ratingsCount': info['ratingsCount'],
            };
          })
          .toList();

      _sortResults(results, query);
      return results;
    } catch (e) {
      _logger.error('Error searching books: $e');
      if (e is Exception) rethrow;
      throw Exception('Error al buscar libros: $e');
    }
  }

  /// Busca anime en MyAnimeList (API oficial, a través del backend) que coincida con [query].
  ///
  /// [query] El título del anime a buscar.
  /// [page] Número de página basado en 1.
  Future<List<Map<String, dynamic>>> searchAnime({
    required String query,
    int page = 1,
  }) async {
    return _searchMAL('anime', query, page: page);
  }

  /// Busca manga en MyAnimeList (API oficial, a través del backend) que coincida con [query].
  ///
  /// [query] El título del manga a buscar.
  /// [page] Número de página basado en 1.
  Future<List<Map<String, dynamic>>> searchMangaMAL({
    required String query,
    int page = 1,
  }) async {
    return _searchMAL('manga', query, page: page);
  }

  /// Busca manga combinando MAL, Google Books (Tomos) y MangaDex en paralelo.
  ///
  /// Cuando [query] contiene un número (indicador de volumen), intenta primero con Google
  /// Books y devuelve esos resultados si los encuentra, ya que suelen ser más precisos
  /// para búsquedas de volúmenes concretos. De lo contrario, consulta las tres fuentes
  /// en paralelo, fusiona y ordena los resultados.
  ///
  /// [query] El título del manga/volumen a buscar.
  /// [page] Número de página basado en 1 reenviado a cada subfuente.
  Future<List<Map<String, dynamic>>> searchManga({
    required String query,
    int page = 1,
    String? googleBooksApiKey,
  }) async {
    final hasVolumeIndicator = RegExp(r'\d+').hasMatch(query);

    // La consulta a Books ya se hizo y no devolvió nada: no se repite.
    var booksAlreadyEmpty = false;

    if (hasVolumeIndicator) {
      try {
        final booksResults = await searchBooks(
          query: query,
          page: page,
          apiKey: googleBooksApiKey,
          mangaMode: true,
        );
        if (booksResults.isNotEmpty) {
          return booksResults
              .map((b) => {...b, 'source': 'Manga (Tomos)'})
              .toList();
        }
        booksAlreadyEmpty = true;
      } catch (_) {}
    }

    final results = await Future.wait([
      (booksAlreadyEmpty
              ? Future.value(<Map<String, dynamic>>[])
              : searchBooks(query: query, page: page, apiKey: googleBooksApiKey, mangaMode: true))
          .then((list) => list.map((b) => {...b, 'source': 'Manga (Tomos)'}).toList())
          .catchError((_) => <Map<String, dynamic>>[]),
      searchMangaMAL(query: query, page: page)
          .catchError((_) => <Map<String, dynamic>>[]),
      searchMangaDex(query: query, page: page)
          .catchError((_) => <Map<String, dynamic>>[]),
    ]);

    final combined = results.expand((x) => x).toList();
    _sortResults(combined, query);
    return combined;
  }

  /// Consulta la API oficial de MyAnimeList a través del proxy del backend, que
  /// guarda el Client ID.
  ///
  /// Lanza una [Exception] con el código de estado si la búsqueda falla, para que
  /// la pantalla pueda distinguir un error de una búsqueda sin resultados.
  Future<List<Map<String, dynamic>>> _searchMAL(
    String type,
    String query, {
    int page = 1,
  }) async {
    try {
      final response = await ApiClient.instance.dio.get(
        '/search/mal',
        queryParameters: {'query': query, 'type': type, 'page': page},
      );
      final data = response.data is String
          ? json.decode(response.data as String)
          : response.data;
      final items = data['data'] as List? ?? [];
      return items
          .map((item) => _mapMALNode(type, item['node'] as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      // MAL responde 400 a consultas que no admite (por ejemplo, muy cortas).
      if (status == 400) return [];
      _logger.error('Error searching MAL $type: $e');
      throw Exception(status == null
          ? 'SocketException: no se pudo contactar con el servidor'
          : 'Error de MyAnimeList ($status)');
    }
  }

  /// Convierte un resultado de MyAnimeList a los campos comunes de la app.
  Map<String, dynamic> _mapMALNode(String type, Map<String, dynamic> node) {
    final isAnime = type == 'anime';

    // MAL usa 0 cuando todavía no conoce el total
    int? known(dynamic value) => value is int && value > 0 ? value : null;

    final startDate = node['start_date']?.toString();
    final year = startDate != null && startDate.length >= 4
        ? startDate.substring(0, 4)
        : '';
    final genres = ((node['genres'] as List?) ?? [])
        .map((g) => g['name'].toString())
        .toList();
    final studios = (node['studios'] as List?) ?? [];
    final authors = ((node['authors'] as List?) ?? [])
        .map((a) => '${a['node']?['first_name'] ?? ''} ${a['node']?['last_name'] ?? ''}'.trim())
        .where((name) => name.isNotEmpty)
        .join(', ');
    final seconds = known(node['average_episode_duration']);
    final score = (node['mean'] as num?)?.toDouble();
    final image = node['main_picture']?['medium'];
    final titles = node['alternative_titles'] as Map?;
    String? title(String key) {
      final value = titles?[key]?.toString() ?? '';
      return value.isEmpty ? null : value;
    }

    final episodes = known(node['num_episodes']);
    final chapters = known(node['num_chapters']);
    final volumes = known(node['num_volumes']);

    return {
      'source': isAnime ? 'MyAnimeList (Anime)' : 'MyAnimeList (Manga)',
      'remoteId': node['id'].toString(),
      'name': node['title'] ?? 'Sin título',
      'nameEnglish': title('en'),
      'nameJapanese': title('ja'),
      'description': node['synopsis'] ?? '',
      'imagePath': image,
      'imagePathLarge': node['main_picture']?['large'],
      'imagePathSmall': image,
      'genre': genres.isNotEmpty ? genres.first : '',
      'genres': genres.join(', '),
      'year': year,
      'score': score ?? 0.0,
      'episodes': episodes,
      'totalEpisodes': episodes,
      'chapters': chapters,
      'totalChapters': chapters,
      'volumes': volumes,
      'totalVolumes': volumes,
      'author': authors.isEmpty ? null : authors,
      'durationMinutes': seconds == null ? null : (seconds / 60).round(),
      'status': _translateMALStatus(node['status']?.toString()),
      'statusRaw': node['status'],
      'rating': node['rating'],
      'studio': studios.isNotEmpty ? studios.first['name'] : null,
      'externalRating': score,
      'rank': node['rank'],
      'popularity': node['popularity'],
    };
  }

  /// Traduce los códigos de estado de MyAnimeList al español.
  String _translateMALStatus(String? status) {
    switch (status) {
      case 'finished_airing':
      case 'finished':
        return 'Finalizado';
      case 'currently_airing':
        return 'En emisión';
      case 'not_yet_aired':
        return 'Sin emitir';
      case 'currently_publishing':
        return 'En publicación';
      case 'not_yet_published':
        return 'Sin publicar';
      case 'on_hiatus':
        return 'En pausa';
      case 'discontinued':
        return 'Descontinuado';
      default:
        return status ?? '';
    }
  }

  /// Busca manga en MangaDex que coincida con [query] y devuelve hasta 10 resultados
  /// para la [page] dada.
  ///
  /// Incluye arte de portada, autor y relaciones de artistas. Los títulos se devuelven
  /// con prioridad ES > EN > JA para adaptarse mejor a la audiencia principal de la aplicación.
  ///
  /// [query] El título del manga a buscar.
  /// [page] Número de página basado en 1.
  Future<List<Map<String, dynamic>>> searchMangaDex({
    required String query,
    int page = 1,
  }) async {
    final offset = (page - 1) * 10;
    final url = Uri.parse(
      'https://api.mangadex.org/manga?title=${Uri.encodeComponent(query)}&limit=10&offset=$offset&includes[]=cover_art&includes[]=author&includes[]=artist',
    );
    try {
      final response = await http.get(url).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final items = data['data'] as List? ?? [];
        return items.map((item) {
          final attributes = item['attributes'];
          final relationships = item['relationships'] as List? ?? [];

          // Buscar cover art
          String? coverFileName;
          for (var rel in relationships) {
            if (rel['type'] == 'cover_art') {
              coverFileName = rel['attributes']?['fileName'];
              break;
            }
          }

          String? imageUrl;
          if (coverFileName != null) {
            imageUrl =
                'https://uploads.mangadex.org/covers/${item['id']}/$coverFileName.256.jpg';
          }

          // Título prioritario: ES > EN > JA
          final titleMap = attributes['title'] as Map? ?? {};
          final altTitles = attributes['altTitles'] as List? ?? [];

          String name = 'Sin título';
          if (titleMap['es'] != null) {
            name = titleMap['es'];
          } else if (titleMap['en'] != null) {
            name = titleMap['en'];
          } else if (titleMap['ja'] != null || titleMap['ja-ro'] != null) {
            name = titleMap['ja'] ?? titleMap['ja-ro'];
          } else {
            for (var alt in altTitles) {
              if (alt['es'] != null) {
                name = alt['es'];
                break;
              }
              if (alt['en'] != null) {
                name = alt['en'];
                break;
              }
            }
            if (name == 'Sin título')
              name = titleMap.values.firstOrNull ?? 'Sin título';
          }

          // Descripción
          final descMap = attributes['description'] as Map? ?? {};
          final description = descMap['es'] ?? descMap['en'] ?? '';

          // Año
          String? year;
          final pubDate = attributes['year'];
          if (pubDate != null) year = pubDate.toString();

          // Estado
          String status = _translateStatus(attributes['status']);

          // Autor
          String? author;
          for (var rel in relationships) {
            if (rel['type'] == 'author') {
              author = rel['attributes']?['name'];
              break;
            }
          }

          // Etiquetas (géneros)
          List<String> tagNames = [];
          final tagsList = attributes['tags'] as List?;
          if (tagsList != null) {
            for (var t in tagsList) {
              final tagGroup = t['attributes']?['group'];
              if (tagGroup == 'genre') {
                final tagName = t['attributes']?['name']?['en'];
                if (tagName != null) {
                  tagNames.add(tagName);
                  if (tagNames.length >= 3) break;
                }
              }
            }
          }
          final tags = tagNames.isNotEmpty ? tagNames.join(', ') : '';

          return {
            'source': 'MangaDex',
            'remoteId': item['id'],
            'name': name,
            'description': description,
            'imagePath': imageUrl,
            'imagePathLarge': imageUrl != null
                ? imageUrl.replaceAll('.256.jpg', '.512.jpg')
                : null,
            'genre': tags,
            'genres': tags,
            'year': year ?? '',
            'author': author ?? '',
            'status': status,
            'statusRaw': attributes['status'],
            'lastChapter': attributes['lastChapter'],
            'externalRating': null,
          };
        }).toList();
      }
    } catch (e) {
      _logger.error('Error searching MangaDex: $e');
    }
    return [];
  }

  /// Busca películas o series en OMDb que coincidan con [query].
  ///
  /// Lanza una [Exception] cuando [apiKey] está vacía, la clave de API es inválida,
  /// o el servidor devuelve un código de estado que no es 200.
  ///
  /// [query] El título a buscar.
  /// [apiKey] Una clave de API de OMDb válida.
  /// [page] Número de página basado en 1.
  /// [type] Filtro de tipo OMDb opcional (`'movie'`, `'series'`, `'episode'`).
  Future<List<Map<String, dynamic>>> searchMovies({
    required String query,
    required String apiKey,
    int page = 1,
    String? type,
  }) async {
    if (apiKey.isEmpty) {
      _logger.warning('OMDb API Key no configurada');
      throw Exception('API Key no configurada');
    }
    final typeParam = type != null ? "&type=$type" : "";
    final url = Uri.parse(
      'https://www.omdbapi.com/?s=${Uri.encodeComponent(query)}&page=$page&apikey=$apiKey$typeParam',
    );
    try {
      final response = await http.get(url).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['Response'] == 'True') {
          final items = data['Search'] as List? ?? [];
          return items.map((item) {
            return {
              'source': 'OMDb',
              'remoteId': item['imdbID'],
              'name': item['Title'] ?? 'Sin título',
              'imagePath': item['Poster'] != 'N/A' ? item['Poster'] : null,
              'year': item['Year'],
              'type': item['Type'],
              'description': '',
              'genre': '',
              'externalRating': null,
            };
          }).toList();
        } else {
          final error = data['Error'] ?? 'Error desconocido de OMDb';
          if (error == 'Too many results.')
            throw Exception('Demasiados resultados. Sé más específico.');
          if (error == 'Movie not found!') return [];
          if (error == 'Invalid API key!')
            throw Exception('Clave de API inválida.');
          throw Exception(error);
        }
      } else {
        throw Exception('Error del servidor (${response.statusCode})');
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception('Error inesperado al buscar películas: $e');
    }
  }

  /// Obtiene detalles completos de películas/series de OMDb para el [imdbId] dado.
  ///
  /// Devuelve un mapa normalizado con campos extendidos (trama, duración, director,
  /// actores, premios, etc.) o `null` si la solicitud falla.
  ///
  /// [imdbId] El identificador de IMDb (ej. `'tt0133093'`).
  /// [apiKey] Una clave de API de OMDb válida.
  Future<Map<String, dynamic>?> getMovieDetails(
    String imdbId,
    String apiKey,
  ) async {
    final url = Uri.parse(
      'https://www.omdbapi.com/?i=$imdbId&apikey=$apiKey&plot=full',
    );
    try {
      final response = await http.get(url).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['Response'] == 'True') {
          // Extraer duración en minutos
          int? runtimeMinutes;
          if (data['Runtime'] != null && data['Runtime'] != 'N/A') {
            final runtimeStr = data['Runtime'].toString();
            final match = RegExp(r'(\d+)').firstMatch(runtimeStr);
            if (match != null) {
              runtimeMinutes = int.tryParse(match.group(1)!);
            }
          }

          // Extraer año
          String? year;
          if (data['Year'] != null) {
            final yearStr = data['Year'].toString();
            if (yearStr.length >= 4) {
              year = yearStr.substring(0, 4);
            }
          }

          return {
            'description': data['Plot'] ?? '',
            'fullDescription': data['Plot'] ?? '',
            'genre': (data['Genre'] as String?)?.split(',').first.trim() ?? '',
            'genres': data['Genre'] ?? '',
            'score': double.tryParse(data['imdbRating'] ?? '0') ?? 0.0,
            'runtime': runtimeMinutes,
            'runtimeRaw': data['Runtime'],
            'year': year ?? '',
            'director': data['Director'],
            'actors': data['Actors'],
            'writer': data['Writer'],
            'language': data['Language'],
            'country': data['Country'],
            'awards': data['Awards'],
            'imdbVotes': data['imdbVotes'],
            'externalRating': double.tryParse(data['imdbRating'] ?? '0') ?? 0.0,
          };
        }
      }
    } catch (e) {
      _logger.error('Error getting movie details', e);
      rethrow;
    }
    return null;
  }

  /// Busca películas o series de TV en TMDb que coincidan con [query].
  ///
  /// La búsqueda se realiza a través del proxy del backend para proteger la clave
  /// de API. El parámetro [apiKey] se ignora (se mantiene por compatibilidad).
  ///
  /// [query] El título a buscar.
  /// [apiKey] Ignorado — la clave se gestiona en el servidor.
  /// [page] Número de página basado en 1.
  /// [type] `'movie'` (por defecto) o `'tv'`.
  Future<List<Map<String, dynamic>>> searchTMDb({
    required String query,
    required String apiKey,
    int page = 1,
    String type = 'movie',
  }) async {
    try {
      final response = await ApiClient.instance.dio.get(
        '/search/tmdb',
        queryParameters: {
          'query': query,
          'page': page,
          'type': type,
          'language': 'es-ES',
        },
      );

      if (response.statusCode == 200) {
        final data = response.data is String
            ? json.decode(response.data as String)
            : response.data;
        final results = data['results'] as List? ?? [];
        final isMovie = type == 'movie';
        return results.map<Map<String, dynamic>>((item) {
          return {
            'source': 'TMDb',
            'remoteId': item['id'].toString(),
            'name': item[isMovie ? 'title' : 'name'] ?? 'Sin título',
            'imagePath': item['poster_path'] != null
                ? 'https://image.tmdb.org/t/p/w500${item['poster_path']}'
                : null,
            'imagePathLarge': item['poster_path'] != null
                ? 'https://image.tmdb.org/t/p/original${item['poster_path']}'
                : null,
            'imagePathBackdrop': item['backdrop_path'] != null
                ? 'https://image.tmdb.org/t/p/w780${item['backdrop_path']}'
                : null,
            'year': (item[isMovie ? 'release_date' : 'first_air_date'] as String?)
                    ?.split('-')
                    .first ??
                '',
            'type': isMovie ? 'movie' : 'series',
            'description': item['overview'],
            'genreIds': item['genre_ids'],
            'externalRating': (item['vote_average'] as num?)?.toDouble(),
            'voteCount': item['vote_count'],
            'popularity': item['popularity'],
            'adult': item['adult'],
          };
        }).toList();
      } else {
        throw Exception('Error de TMDb (${response.statusCode})');
      }
    } catch (e) {
      throw Exception('Error en búsqueda TMDb: $e');
    }
  }

  /// Obtiene detalles completos de películas o series de TV de TMDb para el [id] dado.
  ///
  /// La petición se realiza a través del proxy del backend. El parámetro [apiKey]
  /// se ignora (se mantiene por compatibilidad).
  ///
  /// [id] El identificador numérico de TMDb como cadena.
  /// [apiKey] Ignorado — la clave se gestiona en el servidor.
  /// [type] `'movie'` (por defecto) o `'tv'`.
  Future<Map<String, dynamic>?> getTMDbDetails(
    String id,
    String apiKey, {
    String type = 'movie',
  }) async {
    try {
      final response = await ApiClient.instance.dio.get(
        '/search/tmdb/details',
        queryParameters: {'id': id, 'type': type, 'language': 'es-ES'},
      );

      if (response.statusCode == 200) {
        final data = response.data is String
            ? json.decode(response.data as String)
            : response.data;
        final isMovie = type == 'movie';

        // Extraer géneros
        final genres = (data['genres'] as List?)
            ?.map((g) => g['name'])
            .join(', ');

        // Extraer duración
        int? runtimeMinutes = data['runtime'];
        if (runtimeMinutes == null && data['episode_run_time'] != null) {
          final runTimes = data['episode_run_time'] as List;
          if (runTimes.isNotEmpty) {
            runtimeMinutes = runTimes[0];
          }
        }

        // Extraer temporadas y episodios
        int? seasons;
        int? episodes;
        if (!isMovie) {
          seasons = data['number_of_seasons'];
          episodes = data['number_of_episodes'];
        }

        // Extraer estudio/producción
        String? studio;
        if (data['production_companies'] != null &&
            (data['production_companies'] as List).isNotEmpty) {
          studio = data['production_companies'][0]['name'];
        }

        // Extraer año
        String? year;
        if (isMovie && data['release_date'] != null) {
          year = data['release_date'].toString().substring(0, 4);
        } else if (!isMovie && data['first_air_date'] != null) {
          year = data['first_air_date'].toString().substring(0, 4);
        }

        // Extraer tagline y información adicional
        String? tagline = data['tagline'];
        int? budget = data['budget'];
        int? revenue = data['revenue'];

        return {
          'description': data['overview'],
          'fullDescription': data['overview'],
          'genre': genres?.split(',').first ?? '',
          'genres': genres,
          'externalRating': (data['vote_average'] as num?)?.toDouble(),
          'voteCount': data['vote_count'],
          'runtime': runtimeMinutes,
          'runtimeRaw': isMovie ? data['runtime'] : data['episode_run_time'],
          'seasons': seasons,
          'totalSeasons': seasons,
          'episodes': episodes,
          'totalEpisodes': episodes,
          'year': year ?? '',
          'studio': studio,
          'tagline': tagline,
          'budget': budget,
          'revenue': revenue,
          'status': data['status'],
          'productionCountries': (data['production_countries'] as List?)
              ?.map((c) => c['name'])
              .join(', '),
          'originalLanguage': data['original_language'],
          'imdbId': data['imdb_id'],
        };
      }
    } catch (e) {
      _logger.error('Error fetching TMDb details', e);
    }
    return null;
  }

  /// Ordena [results] en el lugar priorizando los títulos que coinciden exactamente con [query],
  /// luego los que empiezan por él, luego los que lo contienen, y finalmente
  /// los demás alfabéticamente.
  ///
  /// Cuando dos resultados comparten el mismo prefijo de texto antes del primer número,
  /// se ordenan numéricamente por ese número (útil para listas de volúmenes).
  void _sortResults(List<Map<String, dynamic>> results, String query) {
    final lowerQuery = query.toLowerCase().trim();

    results.sort((a, b) {
      final nameA = (a['name'] as String).toLowerCase();
      final nameB = (b['name'] as String).toLowerCase();

      int priorityA = 3;
      int priorityB = 3;

      if (nameA == lowerQuery)
        priorityA = 0;
      else if (nameA.startsWith(lowerQuery))
        priorityA = 1;
      else if (nameA.contains(lowerQuery))
        priorityA = 2;

      if (nameB == lowerQuery)
        priorityB = 0;
      else if (nameB.startsWith(lowerQuery))
        priorityB = 1;
      else if (nameB.contains(lowerQuery))
        priorityB = 2;

      if (priorityA != priorityB) return priorityA.compareTo(priorityB);

      final regExp = RegExp(r'\d+');
      final matchA = regExp.firstMatch(nameA);
      final matchB = regExp.firstMatch(nameB);

      if (matchA != null && matchB != null) {
        final prefixA = nameA.substring(0, matchA.start);
        final prefixB = nameB.substring(0, matchB.start);

        if (prefixA == prefixB) {
          try {
            final numA = int.parse(matchA.group(1)!);
            final numB = int.parse(matchB.group(1)!);
            return numA.compareTo(numB);
          } catch (_) {}
        }
      }

      return nameA.compareTo(nameB);
    });
  }
}
