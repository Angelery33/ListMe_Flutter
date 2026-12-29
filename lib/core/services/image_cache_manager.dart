import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Gestor de la caché en disco de las imágenes remotas.
///
/// Equivale a [DefaultCacheManager] (misma clave, por lo que se conserva lo ya
/// descargado, y misma caducidad), pero admite más objetos: con el límite por
/// defecto de 200, una colección grande se volvía a descargar.
class AppImageCacheManager extends CacheManager with ImageCacheManager {
  static const maxObjects = 2000;

  static final AppImageCacheManager instance = AppImageCacheManager._();

  AppImageCacheManager._()
      : super(Config(DefaultCacheManager.key, maxNrOfCacheObjects: maxObjects));

  /// Lo establece como gestor de todos los [CachedNetworkImage].
  ///
  /// Debe llamarse antes de cargar la primera imagen, para que no convivan dos
  /// gestores sobre la misma clave.
  static void install() {
    CachedNetworkImageProvider.defaultCacheManager = instance;
  }
}
