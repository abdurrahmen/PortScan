import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// PsVinChip displays the last 6 characters of a VIN in a monospace chip.
/// It has an optional info button that can trigger detailed info.
class PsVinChip extends StatelessWidget {
  final String vin;
  final VoidCallback? onInfoTap;

  const PsVinChip({
    super.key,
    required this.vin,
    this.onInfoTap,
  });

  @override
  Widget build(BuildContext context) {
    // Normalise VIN to 17 characters if possible, otherwise display what we have
    final displayVin = vin.trim();
    final String prefix;
    final String suffix;

    if (displayVin.length >= 6) {
      prefix = '···';
      suffix = displayVin.substring(displayVin.length - 6);
    } else {
      prefix = '';
      suffix = displayVin;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          RichText(
            text: TextSpan(
              style: GoogleFonts.jetBrainsMono(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
              children: [
                if (prefix.isNotEmpty)
                  TextSpan(
                    text: 'VIN $prefix',
                    style: const TextStyle(color: AppColors.textMuted),
                  ),
                TextSpan(
                  text: suffix,
                  style: const TextStyle(color: AppColors.textPrimary),
                ),
              ],
            ),
          ),
          if (onInfoTap != null) ...[
            const SizedBox(width: 6),
            SizedBox(
              width: 20,
              height: 20,
              child: IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                icon: const Icon(
                  LucideIcons.info,
                  size: 16,
                  color: AppColors.textMuted,
                ),
                onPressed: onInfoTap,
                splashRadius: 18,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
