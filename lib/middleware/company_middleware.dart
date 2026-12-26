// lib/middleware/company_middleware.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../providers/company_provider.dart';
import '../screens/auth/company_selection_screen.dart';

class CompanyMiddleware extends StatelessWidget {
  final Widget child;

  const CompanyMiddleware({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Consumer<CompanyProvider>(
      builder: (context, companyProvider, _) {
        if (companyProvider.isLoading) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(),
            ),
          );
        }

        if (companyProvider.currentCompanyId == null) {
          return const CompanySelectionScreen();
        }

        return child;
      },
    );
  }
}
