import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/auth_service.dart';
import '../../services/company_service.dart';
import '../../utils/theme_helper.dart';

import 'package:easy_localization/easy_localization.dart';
class CompanyLogoSettingsScreen extends StatefulWidget {
  const CompanyLogoSettingsScreen({super.key});

  @override
  State<CompanyLogoSettingsScreen> createState() =>
      _CompanyLogoSettingsScreenState();
}

class _CompanyLogoSettingsScreenState extends State<CompanyLogoSettingsScreen> {
  final ImagePicker _picker = ImagePicker();

  bool _loading = true;
  bool _uploading = false;
  String? _logoUrl;
  String? _companyId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadCompany();
  }

  Future<void> _loadCompany() async {
    try {
      final auth = context.read<AuthService>();
      final companyService = context.read<CompanyService>();

      final id = await auth.getCurrentCompanyId();

      if (id == null) {
        throw Exception('company_logo_no_company'.tr());
      }

      final company = await companyService.getCompanyById(id);

      if (company == null) {
        throw Exception('company_logo_company_not_found'.tr());
      }

      if (!mounted) return;

      setState(() {
        _companyId = id;
        _logoUrl = company.logoUrl;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  String _fileExtension(XFile file) {
    final name = file.name.toLowerCase();
    if (name.endsWith('.png')) return 'png';
    if (name.endsWith('.webp')) return 'webp';
    if (name.endsWith('.jpg') || name.endsWith('.jpeg')) return 'jpg';
    return '';
  }

  Future<void> _chooseAndUploadLogo() async {
    if (_uploading || _companyId == null) return;

    try {
      final companyService = context.read<CompanyService>();
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1200,
        maxHeight: 1200,
      );

      if (file == null) return;

      final extension = _fileExtension(file);

      if (extension.isEmpty) {
        _showMessage('choose_image_format'.tr());
        return;
      }

      final Uint8List bytes = await file.readAsBytes();

      if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
        _showMessage('image_size_limit'.tr());
        return;
      }

      setState(() => _uploading = true);

      final supabase = Supabase.instance.client;
      final path = '${_companyId!}/logo.$extension';

      final contentType = switch (extension) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => 'image/jpeg',
      };

      await supabase.storage.from('company-logos').uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              upsert: true,
              contentType: contentType,
            ),
          );

      final url = supabase.storage.from('company-logos').getPublicUrl(path);

      final saved = await companyService.updateCompany(
        _companyId!,
        {'logo_url': url},
      );

      if (!saved) {
        throw Exception('company_logo_url_save_failed'.tr());
      }

      if (!mounted) return;

      setState(() {
        _logoUrl = url;
        _uploading = false;
      });

      _showMessage('logo_saved_successfully'.tr());
    } catch (e) {
      if (!mounted) return;

      setState(() => _uploading = false);
      _showMessage('lbl_تعذر_حفظ_الشعار'.tr(args: [e.toString()]));
    }
  }

  Future<void> _deleteLogo() async {
    if (_uploading || _companyId == null || _logoUrl == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('delete_logo'.tr()),
        content: Text('confirm_delete_logo'.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text('unlink'.tr()),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text('confirm_delete_stock'.tr()),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    setState(() => _uploading = true);

    try {
      // نحذف الرابط من قاعدة البيانات أولاً، حتى لا يبقى
      // الشعار القديم مرتبطاً بالشركة إذا فشل حذف الملف.
      final saved = await context.read<CompanyService>().updateCompany(
        _companyId!,
        {'logo_url': null},
      );

      if (!saved) {
        throw Exception('company_logo_url_remove_failed'.tr());
      }

      if (_logoUrl != null) {
        final uri = Uri.tryParse(_logoUrl!);
        final segments = uri?.pathSegments ?? [];
        final marker = segments.indexOf('company-logos');

        if (marker >= 0 && marker + 1 < segments.length) {
          final path = segments.sublist(marker + 1).join('/');
          await Supabase.instance.client.storage
              .from('company-logos')
              .remove([Uri.decodeComponent(path)]);
        }
      }

      if (!mounted) return;

      setState(() {
        _logoUrl = null;
        _uploading = false;
      });

      _showMessage('logo_deleted_successfully'.tr());
    } catch (e) {
      if (!mounted) return;

      setState(() => _uploading = false);
      _showMessage('lbl_تعذر_حذف_الشعار'.tr(args: [e.toString()]));
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.onSurfaceVariant;

    return Scaffold(
      appBar: AppBar(
        title: Text('company_logo'.tr()),
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_error!),
                  ),
                )
              : Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 220,
                          height: 220,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Theme.of(context).colorScheme.outlineVariant,
                            ),
                          ),
                          child: _logoUrl != null && _logoUrl!.isNotEmpty
                              ? Image.network(
                                  _logoUrl!,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, __, ___) => const Icon(
                                    Icons.broken_image_outlined,
                                    size: 72,
                                  ),
                                )
                              : Icon(
                                  Icons.business,
                                  size: 80,
                                  color: primaryColor,
                                ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'company_logo'.tr(),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'company_logo_description'.tr(),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                              foregroundColor: Theme.of(context).colorScheme.onSurface,
                              elevation: 0,
                            ),
                            onPressed: _uploading ? null : _chooseAndUploadLogo,
                            icon: const Icon(Icons.upload),
                            label: Text(
                              _logoUrl == null
                                  ? 'add_logo'.tr()
                                  : 'change_logo'.tr(),
                            ),
                          ),
                        ),
                        if (_logoUrl != null) ...[
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Theme.of(context).colorScheme.onSurface,
                                side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
                              ),
                              onPressed: _uploading ? null : _deleteLogo,
                              icon: const Icon(Icons.delete_outline),
                              label: Text('delete_logo'.tr()),
                            ),
                          ),
                        ],
                        if (_uploading) ...[
                          const SizedBox(height: 20),
                          const CircularProgressIndicator(),
                          const SizedBox(height: 8),
                          Text('logo_uploading'.tr()),
                        ],
                      ],
                    ),
                  ),
                ),
    );
  }
}
