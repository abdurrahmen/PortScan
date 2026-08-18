import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A custom PageRoute that transitions smoothly from light theme into the
/// dark immersive camera experience using a seamless fade and dark overlay style.
class CameraPageRoute<T> extends PageRouteBuilder<T> {
  final Widget child;

  CameraPageRoute({required this.child})
      : super(
          pageBuilder: (context, animation, secondaryAnimation) => child,
          opaque: true,
          barrierColor: Colors.black,
          fullscreenDialog: true,
          transitionDuration: const Duration(milliseconds: 300),
          reverseTransitionDuration: const Duration(milliseconds: 250),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeInOut,
            );
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: const SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness: Brightness.light,
                statusBarBrightness: Brightness.dark,
                systemNavigationBarColor: Colors.black,
                systemNavigationBarIconBrightness: Brightness.light,
              ),
              child: ColoredBox(
                color: Colors.black,
                child: FadeTransition(
                  opacity: curved,
                  child: child,
                ),
              ),
            );
          },
        );
}
