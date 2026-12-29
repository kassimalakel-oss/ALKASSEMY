      final sp = Provider.of<SettingsProvider>(context, listen: false);
      final authService = Provider.of<AuthService>(context, listen: false);
,      final sp = Provider.of<SettingsProvider>(context, listen: false);
      final authService = Provider.of<AuthService>(context, listen: false);
      // Capture inherited dependencies before the first asynchronous gap.
      final voucherProvider = context.read<VoucherProvider>();
