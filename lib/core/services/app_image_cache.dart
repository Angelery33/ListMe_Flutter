import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Caché en disco de las fotos, más grande que la de por defecto (200 ficheros
/// y 30 días).
///
/// Usa la misma clave que [DefaultCacheManager] para conservar lo ya
/// descargado. Por eso no debe usarse también [DefaultCacheManager]: habría dos
/// gestores sobre los mismos ficheros.
class AppImageCache extends CacheManager with ImageCacheManager {
  AppImageCache._()
      : super(Config(
          DefaultCacheManager.key,
          stalePeriod: const Duration(days: 180),
          maxNrOfCacheObjects: 2000,
        ));

  static final AppImageCache instance = AppImageCache._();
}
