// Retain Material API compatibility with the rest of the app.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Shared offline brand illustration; native text and actions stay accessible.
class MakerStarsHero extends StatelessWidget {
  const MakerStarsHero({
    super.key,
    required this.onSing,
    required this.actionLabel,
  });

  static const asset = 'assets/brand/hero-studio.svg';
  final VoidCallback onSing;
  final String actionLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF30263F),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: const Color(0x55B5A2D0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: AspectRatio(
                aspectRatio: 2.25,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: ExcludeSemantics(
                    child: SvgPicture.asset(
                      asset,
                      fit: BoxFit.contain,
                      placeholderBuilder: (_) => const Center(
                        child: Icon(Icons.mic, color: Color(0xFFE5C48B)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Chaque voix mérite de briller',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          const Text('Chante, crée et partage ta passion.',
              textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onSing,
            icon: const Icon(Icons.mic),
            label: Text(actionLabel),
          ),
        ],
      ),
    );
  }
}
