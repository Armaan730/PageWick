import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import 'theme/tokens.dart';

/// The one error display used across the app. It also replaces Flutter's red
/// error screen (see `ErrorWidget.builder` in main.dart).
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, this.title, this.message});

  /// Replaces "Something went wrong" when the caller knows what failed,
  /// for example "Can't open this file".
  final String? title;

  /// Shown instead of the generic explanation when the caller knows more,
  /// for example "This file isn't a PDF".
  final String? message;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Tokens.space6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              size: Tokens.iconHero,
              color: theme.colorScheme.error,
            ),
            const SizedBox(height: Tokens.space4),
            Text(
              title ?? l10n.errorTitle,
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: Tokens.space2),
            Text(
              message ?? l10n.errorBody,
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
