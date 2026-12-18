import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Shown on Home when the saved city isn't a real city of the saved state
/// (old accounts could type anything, e.g. "abc"). The backend sets
/// `locationNeedsFix` on GET /me.
class FixCityBanner extends StatelessWidget {
  final String city;
  final String state;
  final VoidCallback onFix;
  const FixCityBanner(
      {super.key, required this.city, required this.state, required this.onFix});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3E0),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFFCC80)),
      ),
      child: Row(children: [
        const Icon(Icons.edit_location_alt_rounded,
            color: Color(0xFFE65100), size: 24),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Fix your city',
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark)),
            const SizedBox(height: 2),
            Text(
              '"$city" isn\'t a city in ${state.isEmpty ? 'your state' : state}. '
              'Pick your real city so we can show plots near you.',
              style: const TextStyle(
                  fontSize: 12, color: AppColors.textMuted, height: 1.35),
            ),
          ]),
        ),
        const SizedBox(width: 8),
        TextButton(
          onPressed: onFix,
          style: TextButton.styleFrom(
            backgroundColor: const Color(0xFFE65100),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10)),
          ),
          child: const Text('Fix',
              style: TextStyle(fontWeight: FontWeight.w700)),
        ),
      ]),
    );
  }
}
