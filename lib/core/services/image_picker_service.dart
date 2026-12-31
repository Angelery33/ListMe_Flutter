import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import '../i18n/l10n_extension.dart';
import 'logger_service.dart';

/// No se ha podido obtener o recortar una foto.
class ImagePickException implements Exception {
  const ImagePickException();
}

/// Servicio singleton que maneja la selección de imágenes de la cámara o galería,
/// incluyendo solicitudes de permisos en tiempo de ejecución y recorte cuadrado opcional.
///
/// En la web se omite el paso de recorte. En plataformas de escritorio (Windows, Linux,
/// macOS) la opción de cámara está oculta en la hoja de selección de fuente.
class ImagePickerService {
  static final ImagePickerService _instance = ImagePickerService._internal();
  final LoggerService _logger = LoggerService.instance;

  /// Devuelve la instancia singleton de [ImagePickerService].
  factory ImagePickerService() => _instance;
  ImagePickerService._internal();

  /// Selector del sistema. Se puede sustituir en las pruebas.
  @visibleForTesting
  ImagePicker picker = ImagePicker();

  /// Indica si el recortador funciona en esta plataforma. Solo está disponible en
  /// Android e iOS; en web y escritorio no debe ofrecerse la acción de recortar.
  static bool get canCrop => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Abre el selector de imágenes para la [source] dada y devuelve el [XFile] seleccionado,
  /// o `null` si el usuario cancela o se deniega un permiso.
  ///
  /// Para la cámara, el método solicita el permiso en tiempo de ejecución antes de
  /// abrirla; la galería no necesita ninguno. Cuando [cropToSquare] es `true` (por defecto),
  /// la imagen seleccionada se pasa a través de [ImageCropper] con una relación de aspecto bloqueada 1:1.
  ///
  /// [source] De dónde debe provenir la imagen ([ImageSource.camera] o
  /// [ImageSource.gallery]).
  /// [cropToSquare] Si se debe presentar la IU de recorte después de la selección. Por defecto es
  /// `true`. No tiene efecto en la web.
  Future<XFile?> pickImage({
    required ImageSource source,
    bool cropToSquare = true,
  }) async {
    if (!await _hasPermission(source)) return null;

    try {
      final XFile? image = await picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1920,
        maxHeight: 1920,
      );
      if (image == null) return null;

      if (!kIsWeb && cropToSquare) {
        final File? cropped = await _cropImage(image.path);
        if (cropped != null) return XFile(cropped.path);
      }

      return image;
    } on PlatformException catch (e) {
      _logger.error('PlatformException picking image', e);
      return null;
    } catch (e) {
      _logger.error('Error picking image', e);
      return null;
    }
  }

  /// Elige las fotos de un ítem, sin recortarlas y con la misma reducción de
  /// tamaño y calidad que [pickImage]. Desde la galería se pueden elegir varias
  /// a la vez; desde la cámara se obtiene una.
  ///
  /// Devuelve una lista vacía si el usuario cancela. A diferencia de [pickImage],
  /// lanza [ImagePickException] si la foto no se puede obtener, para que la
  /// pantalla pueda avisar en lugar de no hacer nada.
  Future<List<XFile>> pickItemPhotos(ImageSource source) async {
    try {
      if (!await _hasPermission(source)) {
        throw const ImagePickException();
      }
      if (source == ImageSource.camera) {
        final photo = await picker.pickImage(
          source: source,
          imageQuality: 85,
          maxWidth: 1920,
          maxHeight: 1920,
        );
        return [if (photo != null) await _keepOwnCopy(photo)];
      }
      final photos = await picker.pickMultiImage(
        imageQuality: 85,
        maxWidth: 1920,
        maxHeight: 1920,
      );
      return [for (final photo in photos) await _keepOwnCopy(photo)];
    } on ImagePickException {
      rethrow;
    } on PlatformException catch (e) {
      // Ya hay un selector abierto: ese entregará la foto.
      if (e.code == 'already_active') return const [];
      _logger.error('PlatformException picking item photos', e);
      throw const ImagePickException();
    } catch (e) {
      _logger.error('Error picking item photos', e);
      throw const ImagePickException();
    }
  }

  /// Android deja cada foto reducida como `scaled_<nombre>` en una única carpeta,
  /// así que otra con el mismo nombre la sobrescribe mientras sigue pendiente de
  /// guardar. Devuelve una copia en una carpeta propia, con el nombre original.
  Future<XFile> _keepOwnCopy(XFile photo) async {
    if (kIsWeb) return photo;
    final file = File(photo.path);
    final name = file.uri.pathSegments.last;
    if (!name.startsWith('scaled_')) return photo;
    try {
      final folder = await file.parent.createTemp('item_photo_');
      final copy = await file.copy('${folder.path}${Platform.pathSeparator}$name');
      return XFile(copy.path);
    } catch (e) {
      _logger.error('Error copying picked photo', e);
      return photo;
    }
  }

  /// Solo la cámara necesita permiso. La galería se abre con el selector del
  /// sistema, que entrega las fotos elegidas sin acceso a la biblioteca; pedirlo
  /// mostraba en Android 14+ un selector previo cuya elección no añadía nada.
  Future<bool> _hasPermission(ImageSource source) async {
    if (kIsWeb || source != ImageSource.camera) return true;
    final cameraStatus = await Permission.camera.request();
    if (cameraStatus.isGranted) return true;
    _logger.warning('Permiso de cámara denegado');
    return false;
  }

  /// Recorta una foto ya elegida con un rectángulo libre, ajustable desde sus
  /// esquinas y bordes. Devuelve el fichero recortado, o `null` si el usuario
  /// cancela. Lanza [ImagePickException] si el recortador falla. La foto
  /// original no se modifica.
  Future<XFile?> cropImage(String imagePath, {required String title}) async {
    try {
      final cropped = await ImageCropper().cropImage(
        sourcePath: imagePath,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: title,
            toolbarColor: Colors.black,
            toolbarWidgetColor: Colors.white,
            backgroundColor: Colors.black,
            initAspectRatio: CropAspectRatioPreset.original,
            lockAspectRatio: false,
            statusBarLight: false,
            showCropGrid: false,
            hideBottomControls: false,
          ),
          IOSUiSettings(title: title),
        ],
      );
      return cropped == null ? null : XFile(cropped.path);
    } catch (e) {
      _logger.error('Error cropping image', e);
      throw const ImagePickException();
    }
  }

  /// Recorte cuadrado obligatorio que se aplica al elegir la foto de perfil.
  Future<File?> _cropImage(String imagePath) async {
    try {
      final croppedFile = await ImageCropper().cropImage(
        sourcePath: imagePath,
        aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Recortar',
            toolbarColor: Colors.black,
            toolbarWidgetColor: Colors.white,
            backgroundColor: Colors.black,
            initAspectRatio: CropAspectRatioPreset.square,
            lockAspectRatio: true,
            statusBarLight: false,
            showCropGrid: false,
            hideBottomControls: false,
          ),
          IOSUiSettings(
            title: 'Recortar',
            aspectRatioLockEnabled: true,
            resetAspectRatioEnabled: false,
          ),
        ],
      );
      if (croppedFile != null) {
        return File(croppedFile.path);
      }
      return File(imagePath);
    } catch (e) {
      _logger.error('Error cropping image', e);
      return File(imagePath);
    }
  }

  /// Muestra una hoja inferior que permite al usuario elegir entre la galería y
  /// la cámara, luego llama a [onImagePicked] con el [XFile] resultante.
  ///
  /// La opción de cámara está oculta en la web y en las plataformas de escritorio. Si la cámara
  /// devuelve `null` (por ejemplo, permiso denegado), se muestra un error de snack-bar.
  ///
  /// [context] El [BuildContext] utilizado para mostrar la hoja modal.
  /// [onImagePicked] Callback invocado con el archivo seleccionado, o `null` si el
  /// usuario canceló o ocurrió un error.
  Future<void> showImageSourceDialog(
    BuildContext context, {
    required Function(XFile?) onImagePicked,
  }) {
    return showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: Text(context.l10n.imageGallery),
              onTap: () async {
                Navigator.pop(context);
                final file = await pickImage(source: ImageSource.gallery);
                onImagePicked(file);
              },
            ),
            if (!kIsWeb && !Platform.isWindows && !Platform.isLinux && !Platform.isMacOS)
              ListTile(
                leading: const Icon(Icons.photo_camera),
                title: Text(context.l10n.imageCamera),
                onTap: () async {
                  final cameraErr = context.l10n.imageCameraError;
                  Navigator.pop(context);
                  final file = await pickImage(source: ImageSource.camera);
                  if (file == null && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(cameraErr)),
                    );
                  }
                  onImagePicked(file);
                },
              ),
          ],
        ),
      ),
    );
  }
}
