import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../theme/app_colors.dart';

/// PsVinChip displays the last 6 characters of a VIN in a monospace chip.
///
/// Pass [query] (from a search field) to highlight matching characters
/// in the visible suffix. The `···` prefix is never highlighted.
class PsVinChip extends StatelessWidget {
  final String vin;
  final String query;
  final VoidCallback? onInfoTap;

  const PsVinChip({
    super.key,
    required this.vin,
    this.query = '',
    this.onInfoTap,
  });

  @override
  Widget build(BuildContext context) {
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

    final monoBase = GoogleFonts.jetBrainsMono(
      fontSize: 14,
      fontWeight: FontWeight.w600,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.borderStrong, width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A0F172A),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Build the VIN text — highlight suffix when query is non-empty
          if (query.isEmpty)
            // Enhanced bold suffix rendering
            RichText(
              text: TextSpan(
                style: monoBase,
                children: [
                  if (prefix.isNotEmpty)
                    TextSpan(
                      text: 'VIN $prefix ',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textMuted,
                      ),
                    ),
                  TextSpan(
                    text: suffix,
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
            )
          else
            // Highlighted rendering — split suffix into highlighted spans
            RichText(
              text: TextSpan(
                style: monoBase,
                children: [
                  if (prefix.isNotEmpty)
                    TextSpan(
                      text: 'VIN $prefix',
                      style: const TextStyle(color: AppColors.textMuted),
                    ),
                  ..._buildHighlightedSpans(suffix, query, monoBase),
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

  /// Builds [TextSpan] children for [text] with occurrences of [query]
  /// highlighted in yellow. Case-insensitive.
  static List<TextSpan> _buildHighlightedSpans(
      String text, String query, TextStyle base) {
    if (query.isEmpty) {
      return [TextSpan(text: text, style: const TextStyle(color: AppColors.textPrimary))];
    }

    final lowerText = text.toLowerCase();
    final lowerQuery = query.toLowerCase();

    if (!lowerText.contains(lowerQuery)) {
      return [TextSpan(text: text, style: const TextStyle(color: AppColors.textPrimary))];
    }

    const highlightStyle = TextStyle(
      backgroundColor: Color(0xFFFFF176), // yellow highlight
      color: Colors.black,
      fontWeight: FontWeight.bold,
    );

    final spans = <TextSpan>[];
    int start = 0;
    for (final match in lowerQuery.allMatches(lowerText)) {
      if (match.start > start) {
        spans.add(TextSpan(
          text: text.substring(start, match.start),
          style: const TextStyle(color: AppColors.textPrimary),
        ));
      }
      spans.add(TextSpan(
        text: text.substring(match.start, match.end),
        style: base.merge(highlightStyle),
      ));
      start = match.end;
    }
    if (start < text.length) {
      spans.add(TextSpan(
        text: text.substring(start),
        style: const TextStyle(color: AppColors.textPrimary),
      ));
    }
    return spans;
  }
}
