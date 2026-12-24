// lib/view/profile/service_welcome_screen.dart
//
// First screen of "Open a service centre". Welcomes the person, says what
// they gain, and Continue opens the list of service kinds.
//
// Layout (from the hand sketch):
//   - photo over the top half of the screen, its lower part blurred and
//     faded into the page background
//   - the words sit below the photo: heading, subtitle, the three aims
//   - Continue at the bottom right of the aims box
//
// The photo is assets/categories/services-welcome.webp (that folder is
// already declared in pubspec). Until the file exists the screen shows a
// tinted block with an icon, so nothing breaks.
//
// Pops with true once a centre has been created further down the flow, so
// the caller (service manager) can refresh.

import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../utils/pm_theme.dart';
import '../../utils/service_type.dart';
import 'service_category_picker_screen.dart';

class ServiceWelcomeScreen extends StatelessWidget {
  const ServiceWelcomeScreen({super.key});

  static const String _photoAsset = 'assets/categories/services-welcome.webp';

  static const List<String> _aims = [
    'Grow your services',
    'Reach more customers',
    'Build your reputation',
  ];

  Future<void> _continue(BuildContext context) async {
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const ServiceCategoryPickerScreen()),
    );
    if (created == true && context.mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final photoHeight = MediaQuery.sizeOf(context).height * 0.5;
    final topInset = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: PMColors.background,
      body: Stack(
        children: [
          Column(
            children: [
              SizedBox(
                height: photoHeight,
                width: double.infinity,
                child: const _WelcomePhoto(asset: _photoAsset),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    PMSpacing.md,
                    0,
                    PMSpacing.md,
                    PMSpacing.lg + MediaQuery.paddingOf(context).bottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          style: ServiceType.welcomeHeading,
                          children: const [
                            TextSpan(text: 'Welcome to\n'),
                            TextSpan(
                              text: 'Pixel Mall Services',
                              style: TextStyle(color: PMColors.primary),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: PMSpacing.sm),
                      const Text(
                        "Become one of Uganda's service providers. Bring your "
                        'skills, grow your business. Connect with customers.',
                        style: ServiceType.body,
                      ),
                      const SizedBox(height: PMSpacing.md),
                      _AimsBox(
                        aims: _aims,
                        onContinue: () => _continue(context),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          Positioned(
            left: PMSpacing.sm + 4,
            top: topInset + PMSpacing.sm,
            child: Semantics(
              button: true,
              label: 'Back',
              child: Material(
                color: Colors.black.withValues(alpha: 0.35),
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => Navigator.of(context).maybePop(),
                  child: const SizedBox(
                    width: 44,
                    height: 44,
                    child: Icon(Icons.arrow_back, color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
//  PHOTO: sharp on top, blurred and faded into the page at the bottom
//
//  The blurred copy is a second render of the same image masked with a
//  gradient. (A BackdropFilter inside a ShaderMask samples an empty layer
//  and shows no blur, so it is not used. Same approach as my_store_card.)
// ─────────────────────────────────────────

class _WelcomePhoto extends StatelessWidget {
  const _WelcomePhoto({required this.asset});

  final String asset;

  Widget _photo() => Image.asset(
        asset,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const ColoredBox(
          color: PMColors.primaryLight,
          child: Center(
            child: Icon(
              Icons.handyman_outlined,
              size: 64,
              color: PMColors.primary,
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        _photo(),
        ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.transparent, Colors.black],
            stops: [0.45, 0.9],
          ).createShader(bounds),
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
            child: _photo(),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x00F3EEE3), PMColors.background],
              stops: [0.7, 1.0],
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────
//  AIMS BOX + CONTINUE
//  Continue overlaps the bottom-right corner of the box.
// ─────────────────────────────────────────

class _AimsBox extends StatelessWidget {
  const _AimsBox({required this.aims, required this.onContinue});

  final List<String> aims;
  final VoidCallback onContinue;

  static const double _buttonHeight = 46;

  @override
  Widget build(BuildContext context) {
    return Padding(
      // Room for the half of the button that hangs below the box.
      padding: const EdgeInsets.only(bottom: _buttonHeight / 2),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(
              PMSpacing.md,
              PMSpacing.md,
              PMSpacing.md,
              PMSpacing.lg,
            ),
            decoration: BoxDecoration(
              color: PMColors.primaryLight,
              borderRadius: BorderRadius.circular(PMRadius.card),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < aims.length; i++) ...[
                  if (i > 0) const SizedBox(height: PMSpacing.sm + 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.check_circle_outline,
                        size: 20,
                        color: PMColors.primary,
                      ),
                      const SizedBox(width: PMSpacing.sm + 4),
                      Expanded(
                        child: Text(
                          aims[i],
                          style: ServiceType.categoryName,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          Positioned(
            right: PMSpacing.md,
            bottom: -_buttonHeight / 2,
            child: SizedBox(
              height: _buttonHeight,
              child: FilledButton(
                onPressed: onContinue,
                style: FilledButton.styleFrom(
                  backgroundColor: PMColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(PMRadius.button + 2),
                  ),
                ),
                child: const Text('Continue', style: ServiceType.button),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
