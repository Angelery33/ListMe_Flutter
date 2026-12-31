import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../i18n/l10n_extension.dart';

/// Abre [url] fuera de la aplicación (navegador o pestaña nueva).
///
/// Si no se puede abrir, avisa con un [SnackBar].
Future<void> openExternalLink(BuildContext context, String url) async {
  final messenger = ScaffoldMessenger.of(context);
  final errorMessage = context.l10n.linkOpenError;
  var opened = false;
  try {
    opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!opened) {
    messenger.showSnackBar(SnackBar(content: Text(errorMessage)));
  }
}
