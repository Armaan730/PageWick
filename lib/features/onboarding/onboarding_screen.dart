import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/readable_width.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/on_windows.dart';
import '../../core/storage/settings_store.dart';
import '../../l10n/app_localizations.dart';
import '../library/storage_access.dart';

class OnboardingDoneNotifier extends Notifier<bool> {
  @override
  bool build() => ref.watch(settingsStoreProvider).onboardingDone;

  Future<void> finish() async {
    state = true;
    await ref.read(settingsStoreProvider).setOnboardingDone();
  }
}

final onboardingDoneProvider = NotifierProvider<OnboardingDoneNotifier, bool>(
  OnboardingDoneNotifier.new,
);

/// Shown on first launch, before the folder browser, to explain and ask for
/// All files access; on Windows, for a folder. Either answer moves on to the home screen.
class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final onboarding = ref.read(onboardingDoneProvider.notifier);
    // Fills the screen with the buttons at the bottom when it fits, and
    // scrolls when it doesn't (large text, landscape). The width limit sits
    // outside the scroll view: inside, the height would be measured at the
    // full width and come out too short.
    return Scaffold(
      body: SafeArea(
        child: ReadableWidth(
          maxWidth: Tokens.readableWidth * 0.75,
          child: CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.all(Tokens.space6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Spacer(),
                      Icon(
                        Icons.folder_open_outlined,
                        size: Tokens.iconHero,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(height: Tokens.space6),
                      Text(
                        l10n.onboardingTitle,
                        style: theme.textTheme.headlineSmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: Tokens.space4),
                      Text(
                        onWindows
                            ? l10n.onboardingBodyWindows
                            : l10n.onboardingBody,
                        style: theme.textTheme.bodyLarge,
                      ),
                      const SizedBox(height: Tokens.space4),
                      Text(
                        onWindows
                            ? l10n.onboardingWithoutWindows
                            : l10n.onboardingWithout,
                        style: theme.textTheme.bodyMedium,
                      ),
                      const Spacer(),
                      FilledButton(
                        onPressed: () async {
                          await ref
                              .read(storageAccessProvider.notifier)
                              .request();
                          await onboarding.finish();
                        },
                        child: Text(
                          onWindows ? l10n.chooseFolder : l10n.onboardingAllow,
                        ),
                      ),
                      const SizedBox(height: Tokens.space2),
                      TextButton(
                        onPressed: onboarding.finish,
                        child: Text(l10n.onboardingNotNow),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
