import 'package:flutter/material.dart';
import '../../core/i18n/l10n_extension.dart';
import '../../core/utils/external_link.dart';

/// Pantalla de información de la aplicación ListMe.
///
/// Muestra información sobre la aplicación, como su nombre, versión y autor.
class InfoScreen extends StatelessWidget {
  const InfoScreen({super.key});

  /// Aviso que exigen las condiciones de la API de TMDb. Es un texto literal:
  /// no se traduce ni se modifica.
  static const tmdbNotice =
      'This product uses TMDB and the TMDB APIs but is not endorsed, '
      'certified, or otherwise approved by TMDB.';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.infoTitle),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const SizedBox(height: 20),
            Center(
              child: Image.asset(
                'assets/images/logobiblio.png',
                height: 100,
              ),
            ),
            const SizedBox(height: 32),
            Text(
              'ListMe',
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            Text('${context.l10n.settingsVersion} 0.2.0 (Build 2)'),
            const SizedBox(height: 40),
            _buildInfoTile(
              context,
              title: context.l10n.infoTitle,
              content:
                  'ListMe es una aplicación avanzada para la gestión de listas personales y compartidas, diseñada con Flutter.',
            ),
            const SizedBox(height: 16),
            _buildCredits(context),
          ],
        ),
      ),
    );
  }

  /// Construye las atribuciones de las fuentes de datos externas.
  Widget _buildCredits(BuildContext context) {
    final l = context.l10n;
    return _buildCard(
      context,
      title: l.creditsTitle,
      children: [
        Text(l.creditsTmdb),
        const SizedBox(height: 12),
        // Más pequeño que el logo de ListMe, como piden sus condiciones.
        Image.asset(
          'assets/images/tmdb_logo.png',
          height: 16,
          semanticLabel: 'TMDB',
        ),
        const SizedBox(height: 12),
        const Text(tmdbNotice),
        _buildLink(context, 'themoviedb.org', 'https://www.themoviedb.org'),
        const Divider(height: 24),
        Text(l.creditsGoogleBooks),
        _buildLink(context, 'Google Books', 'https://books.google.com'),
        const Divider(height: 24),
        Text(l.creditsMyAnimeList),
        _buildLink(context, 'MyAnimeList', 'https://myanimelist.net'),
        const Divider(height: 24),
        Text(l.creditsMangaDex),
        _buildLink(context, 'MangaDex', 'https://mangadex.org'),
        const Divider(height: 24),
        Text(l.creditsNoEndorsement),
      ],
    );
  }

  Widget _buildLink(BuildContext context, String label, String url) {
    return TextButton.icon(
      style: TextButton.styleFrom(padding: EdgeInsets.zero),
      onPressed: () => openExternalLink(context, url),
      icon: const Icon(Icons.open_in_new, size: 16),
      label: Text(label),
    );
  }

  /// Construye un mosaico de tarjeta redondeada que muestra un [title] y un cuerpo de [content].
  ///
  /// Se utiliza para presentar cada bloque de información en la pantalla de información con un
  /// estilo visual consistente.
  Widget _buildInfoTile(BuildContext context,
      {required String title, required String content}) {
    return _buildCard(context, title: title, children: [Text(content)]);
  }

  /// Tarjeta redondeada con un [title] sobre sus [children].
  Widget _buildCard(BuildContext context,
      {required String title, required List<Widget> children}) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }
}
