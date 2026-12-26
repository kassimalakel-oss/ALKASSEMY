// lib/middleware/auth_middleware.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../services/auth_service.dart';
import '../services/security_service.dart';
import '../screens/auth/login_screen.dart';

class AuthMiddleware extends StatelessWidget {
  final Widget child;

  const AuthMiddleware({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _checkAuth(context),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasData && snapshot.data == true) {
          return child;
        }

        return const LoginScreen();
      },
    );
  }

  Future<bool> _checkAuth(BuildContext context) async {
    final securityService = SecurityService();
    final authService = Provider.of<AuthService>(context, listen: false);

    final isSessionValid = await securityService.isSessionValid();
    if (!isSessionValid) {
      await authService.signOut();
      return false;
    }

    final user = authService.currentUser;
    if (user == null) {
      return false;
    }

    return true;
  }
}
