import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../config/monetization_config.dart';
import '../localization/app_strings.dart';
import '../localization/language_provider.dart';
import '../theme/app_colors.dart';
import 'app_toast.dart';

class DonateDialog extends StatelessWidget {
  const DonateDialog({super.key});

  static void show(BuildContext context) {
    showDialog(context: context, builder: (_) => const DonateDialog());
  }

  Future<void> _openUrl(BuildContext context, String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return LanguageReactiveBuilder(
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.backgroundSecondary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.borderSubtle),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.favorite_rounded,
                color: Colors.pinkAccent,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Text(
              tr(
                'Apoiar o Projeto FLRD',
                'Support the FLRD Project',
                'Apoyar el Proyecto FLRD',
              ),
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(
                  'FLRD é um projeto open-source mantido por Robson David (@iRoobsoN). Se esta ferramenta está ajudando sua produtividade, deixe uma estrela no repositório ou envie um apoio!',
                  'FLRD is an open-source project maintained by Robson David (@iRoobsoN). If this tool is helping your productivity, leave a star on the repository or send some support!',
                  'FLRD es un proyecto open-source mantenido por Robson David (@iRoobsoN). Si esta herramienta impulsa tu productividad, ¡deja una estrella en el repositorio o envía tu apoyo!',
                ),
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 18),
              // Pix Card
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.borderSubtle),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.success.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            tr('PIX (Brasil)', 'PIX (Brazil)', 'PIX (Brasil)'),
                            style: const TextStyle(
                              color: AppColors.success,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () async {
                            try {
                              await Clipboard.setData(
                                const ClipboardData(
                                    text: MonetizationConfig.pixKey),
                              );
                            } catch (_) {}
                            if (!context.mounted) return;
                            AppToast.success(
                              context,
                              tr(
                                'Chave Pix copiada: ${MonetizationConfig.pixKey}',
                                'Pix key copied: ${MonetizationConfig.pixKey}',
                                'Clave Pix copiada: ${MonetizationConfig.pixKey}',
                              ),
                              duration: const Duration(seconds: 2),
                            );
                          },
                          icon: const Icon(
                            Icons.copy_rounded,
                            size: 14,
                            color: AppColors.primary,
                          ),
                          label: Text(
                            tr('Copiar Chave', 'Copy Key', 'Copiar Clave'),
                            style: const TextStyle(
                              color: AppColors.primary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const SelectableText(
                      MonetizationConfig.pixKey,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              // PayPal Card
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  Navigator.of(context).pop();
                  _openUrl(
                    context,
                    MonetizationConfig.payPalUrl,
                  );
                },
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceCard,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.borderSubtle),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.payment_rounded,
                        color: AppColors.secondary,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'PayPal (Global)',
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              tr(
                                'Doação segura via cartão de crédito',
                                'Secure donation via credit card',
                                'Donación segura con tarjeta de crédito',
                              ),
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.open_in_new_rounded,
                        size: 16,
                        color: AppColors.textMuted,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              tr('Fechar', 'Close', 'Cerrar'),
              style: const TextStyle(color: AppColors.textMuted),
            ),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () {
              Navigator.of(context).pop();
              _openUrl(context, 'https://github.com/iRoobsoN/flrd');
            },
            icon: const Icon(
              Icons.star_rounded,
              size: 16,
              color: Colors.amber,
            ),
            label: Text(
              tr('Deixar Estrela ⭐', 'Leave a Star ⭐', 'Dejar Estrella ⭐'),
            ),
          ),
        ],
      ),
    );
  }
}
