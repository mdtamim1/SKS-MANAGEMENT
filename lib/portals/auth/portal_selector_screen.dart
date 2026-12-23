import 'package:material_ui/material_ui.dart';

import 'login_screen.dart';

/// Backward-compatible wrapper routing directly to the clean Single-Operator [LoginScreen].
class PortalSelectorScreen extends StatelessWidget {
  const PortalSelectorScreen({
    super.key,
    this.allowSuperAdminPortal = true,
    this.initialPortal,
    this.errorMessage,
  });

  final bool allowSuperAdminPortal;
  final dynamic initialPortal;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    return LoginScreen(errorMessage: errorMessage);
  }
}
