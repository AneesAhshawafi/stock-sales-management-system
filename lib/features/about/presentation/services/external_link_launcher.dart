import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// Abstraction over external URL launching (`mailto:`, `tel:`, `https://wa.me/...`)
/// so widget tests can verify contact actions deterministically.
abstract interface class ExternalLinkLauncher {
  Future<bool> openEmail(String email);
  Future<bool> openPhoneDialer(String phoneNumber);
  Future<bool> openWhatsApp(String internationalDigitsOnly);
}

class UrlLauncherExternalLinkLauncher implements ExternalLinkLauncher {
  const UrlLauncherExternalLinkLauncher();

  @override
  Future<bool> openEmail(String email) async {
    final uri = Uri(scheme: 'mailto', path: email.trim());
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Future<bool> openPhoneDialer(String phoneNumber) async {
    final uri = Uri(scheme: 'tel', path: phoneNumber.trim());
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Future<bool> openWhatsApp(String internationalDigitsOnly) async {
    final sanitized = internationalDigitsOnly.replaceAll(RegExp(r'[^0-9]'), '');
    final whatsappUri = Uri.parse('whatsapp://send?phone=$sanitized');
    try {
      if (await canLaunchUrl(whatsappUri)) {
        final launched = await launchUrl(
          whatsappUri,
          mode: LaunchMode.externalApplication,
        );
        if (launched) return true;
      }
    } catch (_) {
      // Fall through to universal HTTPS link in external browser.
    }

    final webUri = Uri.parse('https://wa.me/$sanitized');
    return launchUrl(webUri, mode: LaunchMode.externalApplication);
  }
}

final externalLinkLauncherProvider = Provider<ExternalLinkLauncher>(
  (ref) => const UrlLauncherExternalLinkLauncher(),
);
