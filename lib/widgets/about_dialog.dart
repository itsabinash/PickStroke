import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/api_config.dart';
import '../theme/fretpulse_theme.dart';

void showFretPulseAboutDialog(BuildContext context) {
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: FretPulseColors.surface,
      title: const Text('About Pickstroke'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Pickstroke v${ApiConfig.appVersion} — Precision Guitar Companion\n'
            'Metronome, Speed Trainer, Indian Taal & Strumming Visualizer, '
            'Chromatic Tuner, and Song Chord Practice.',
            style: TextStyle(fontSize: 13, color: FretPulseColors.textSecondary),
          ),
          const SizedBox(height: 16),
          const Text(
            'LEGAL & LINKS',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: FretPulseColors.textMuted,
            ),
          ),
          const SizedBox(height: 8),
          _linkRow(
            icon: Icons.privacy_tip_outlined,
            label: 'Privacy Policy',
            url: ApiConfig.privacyPolicyUrl,
          ),
          const SizedBox(height: 8),
          _linkRow(
            icon: Icons.description_outlined,
            label: 'Terms of Use & Disclaimers',
            url: ApiConfig.termsUrl,
          ),
          const SizedBox(height: 8),
          _linkRow(
            icon: Icons.public_rounded,
            label: 'Pickstroke Website',
            url: ApiConfig.websiteUrl,
          ),
          const SizedBox(height: 12),
          const Divider(color: FretPulseColors.border, height: 1),
          const SizedBox(height: 10),
          _linkRow(
            icon: Icons.music_note_rounded,
            label: 'Tempo & Key data by GetSongBPM.com',
            url: ApiConfig.getSongBpmAttributionUrl,
            color: FretPulseColors.textSecondary,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

Widget _linkRow({
  required IconData icon,
  required String label,
  required String url,
  Color color = FretPulseColors.amber,
}) {
  return InkWell(
    borderRadius: BorderRadius.circular(8),
    onTap: () => launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: color,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
          Icon(Icons.open_in_new_rounded, size: 14, color: color.withValues(alpha: 0.7)),
        ],
      ),
    ),
  );
}
