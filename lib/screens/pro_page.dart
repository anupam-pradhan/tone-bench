import 'package:material_ui/material_ui.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/models/pro_feature.dart';
import 'package:tonebench/services/audio_engine.dart';
import 'package:tonebench/services/billing_service.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/ui_kit.dart';
import 'package:tonebench/widgets/motion.dart';

/// Opens the unlock page unless Pro is already on.
Future<bool> requirePro(BuildContext context, BillingService billing, AudioEngine engine) async {
  if (billing.isPro) return true;
  await openPage<void>(context, ProPage(billing: billing, engine: engine));
  return billing.isPro;
}

/// Shows exactly what Pro unlocks and the two ways to get it.
class ProPage extends StatelessWidget {
  const ProPage({super.key, required this.billing, required this.engine});

  final BillingService billing;
  final AudioEngine engine;

  String? _problemText() => switch (billing.problem) {
    BillingProblem.storeUnavailable => tr(
      'Google Play is not available right now. Please try again later.',
    ),
    BillingProblem.purchaseFailed => tr(
      'The purchase did not go through. Check your Google Play account and try again.',
    ),
    BillingProblem.nothingToRestore => tr('No earlier purchase was found for this Google account.'),
    null => null,
  };

  /// Only Google's reviewers are told about this, so it stays in English.
  Future<void> _askReviewerCode(BuildContext context) async {
    var code = '';
    final messenger = ScaffoldMessenger.of(context);
    final entered = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reviewer code'),
        content: TextField(
          autofocus: true,
          autocorrect: false,
          textCapitalization: TextCapitalization.characters,
          onChanged: (value) => code = value,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Unlock')),
        ],
      ),
    );
    if (entered != true) return;
    if (await billing.unlockForReview(code)) return;
    messenger.showSnackBar(const SnackBar(content: Text('That code is not valid.')));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: billing,
      builder: (context, _) {
        final t = AppThemes.byId(engine.settings.themeId);
        final problem = _problemText();
        final price = billing.formattedPrice;
        return AppPage(
          theme: t,
          title: 'ToneBench Pro',
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
            children: [
              Text(
                billing.isPro
                    ? tr('Pro is yours. Thank you!')
                    : tr('Go further with your measurements'),
                style: TextStyle(
                  color: t.textPrimary,
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 16),
              for (final f in ProFeature.values)
                Appear(
                  order: f.index,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr(f.title),
                                style: TextStyle(
                                  color: t.textPrimary,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                tr(f.description),
                                style: TextStyle(
                                  color: t.textSecondary,
                                  fontSize: 14,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 22),
              if (!billing.isPro) ...[
                AppCard(
                  theme: t,
                  accent: t.primary,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      GestureDetector(
                        onLongPress: () => _askReviewerCode(context),
                        child: Text(
                          tr('Buy once, keep forever'),
                          style: TextStyle(
                            color: t.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tr('One payment through Google Play. No subscription.'),
                        style: TextStyle(color: t.textSecondary, fontSize: 14),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        height: 50,
                        child: FilledButton(
                          onPressed: billing.isLoading || billing.isPending ? null : billing.buyPro,
                          child: billing.isLoading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Text(
                                  price == null
                                      ? tr('Buy Pro')
                                      : tr('Buy Pro for {price}', {'price': price}),
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                                ),
                        ),
                      ),
                      TextButton(
                        onPressed: billing.isLoading ? null : billing.restorePurchases,
                        child: Text(tr('Restore an earlier purchase')),
                      ),
                      if (billing.isPending)
                        Text(
                          tr('Google Play is still confirming your payment.'),
                          style: TextStyle(color: t.warning, fontSize: 14),
                        ),
                      if (problem != null)
                        Semantics(
                          liveRegion: true,
                          child: Text(problem, style: TextStyle(color: t.danger, fontSize: 14)),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  tr('ToneBench has no ads and no tracking, with or without Pro.'),
                  style: TextStyle(color: t.textSecondary, fontSize: 14, height: 1.4),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
