import 'package:flutter/material.dart';

import '../../../core/i18n/l10n_extension.dart';
import '../../../core/utils/external_link.dart';

/// Atribución que Google exige junto a los resultados de Google Books.
///
/// El logo "powered by Google" se muestra sin alterar, sobre fondo blanco para
/// que se lea también en el tema oscuro.
class GoogleBooksAttribution extends StatelessWidget {
  const GoogleBooksAttribution({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Flexible(
            child: Text(
              context.l10n.searchImportGoogleBooksResults,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            link: true,
            child: InkWell(
              onTap: () => openExternalLink(context, 'https://www.google.com'),
              child: Container(
                color: Colors.white,
                padding: const EdgeInsets.all(2),
                child: Image.asset(
                  'assets/images/powered_by_google.png',
                  width: 62,
                  height: 30,
                  semanticLabel: 'powered by Google',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
