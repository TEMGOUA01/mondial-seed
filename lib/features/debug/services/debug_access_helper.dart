import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Helper pour gérer l'accès sécurisé au DebugHiveScreen
/// Accessible uniquement en mode debug via gestes secrets ou raccourcis
class DebugAccessHelper {
  DebugAccessHelper._();

  static final DebugAccessHelper instance = DebugAccessHelper._();

  /// Callback pour la navigation (doit être défini par l'appelant)
  VoidCallback? _navigateToDebugCallback;

  /// Configure les raccourcis clavier globaux pour Desktop/Web
  /// Doit être appelé dans initState() des écrans principaux
  void setupKeyboardShortcuts(BuildContext context, VoidCallback navigateCallback) {
    if (!kDebugMode) return;

    _navigateToDebugCallback = navigateCallback;
    // Créer un gestionnaire avec le callback
    ServicesBinding.instance.keyboard.addHandler(_handleKeyEvent);
  }

  /// Nettoie les raccourcis clavier
  /// Doit être appelé dans dispose()
  void disposeKeyboardShortcuts() {
    if (!kDebugMode) return;

    ServicesBinding.instance.keyboard.removeHandler(_handleKeyEvent);
    _navigateToDebugCallback = null;
  }

  /// Gestionnaire d'événements clavier
  bool _handleKeyEvent(KeyEvent event) {
    if (!kDebugMode || _navigateToDebugCallback == null) return false;

    // Détecter Ctrl + Shift + D
    if (event is KeyDownEvent &&
        (event.logicalKey == LogicalKeyboardKey.keyD) &&
        HardwareKeyboard.instance.isControlPressed &&
        HardwareKeyboard.instance.isShiftPressed) {

      _navigateToDebugCallback!();
      return true; // Consommé l'événement
    }

    return false; // Ne pas consommer l'événement
  }


  /// Widget pour envelopper le logo/titre avec geste secret
  Widget wrapWithSecretGesture({
    required Widget child,
    required BuildContext context,
    String? snackBarMessage,
    VoidCallback? onDebugActivated,
  }) {
    if (!kDebugMode) return child;

    return _SecretGestureDetector(
      onSecretGesture: () {
        if (onDebugActivated != null) {
          onDebugActivated();
        }
        if (snackBarMessage != null && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(snackBarMessage),
              duration: const Duration(seconds: 2),
              backgroundColor: Colors.blue,
            ),
          );
        }
      },
      requiredTaps: 5,
      timeWindow: const Duration(seconds: 3),
      child: child,
    );
  }

}

/// Widget détecteur de geste secret (5 taps en < 3 secondes)
class _SecretGestureDetector extends StatefulWidget {
  final Widget child;
  final VoidCallback onSecretGesture;
  final int requiredTaps;
  final Duration timeWindow;

  const _SecretGestureDetector({
    required this.child,
    required this.onSecretGesture,
    this.requiredTaps = 5,
    this.timeWindow = const Duration(seconds: 3),
  });

  @override
  State<_SecretGestureDetector> createState() => _SecretGestureDetectorState();
}

class _SecretGestureDetectorState extends State<_SecretGestureDetector> {
  final List<DateTime> _tapTimes = [];
  DateTime? _lastResetTime;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _handleTap,
      child: widget.child,
    );
  }

  void _handleTap() {
    final now = DateTime.now();

    // Reset si plus de timeWindow depuis le dernier tap
    if (_lastResetTime != null &&
        now.difference(_lastResetTime!) > widget.timeWindow) {
      _tapTimes.clear();
    }

    _tapTimes.add(now);
    _lastResetTime = now;

    // Garder seulement les taps récents
    _tapTimes.removeWhere((time) =>
        now.difference(time) > widget.timeWindow);

    // Vérifier si on a atteint le nombre requis
    if (_tapTimes.length >= widget.requiredTaps) {
      widget.onSecretGesture();
      _tapTimes.clear(); // Reset après activation
    }
  }
}
