import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';


/// Displays Privacy Policy or Terms of Service from markdown files.
/// 
/// Routes: /privacy-policy and /terms-of-service
class LegalDocumentScreen extends StatefulWidget {
  const LegalDocumentScreen({
    super.key,
    required this.documentType,
  });

  final LegalDocumentType documentType;

  @override
  State<LegalDocumentScreen> createState() => _LegalDocumentScreenState();
}

class _LegalDocumentScreenState extends State<LegalDocumentScreen> {
  String? _content;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadDocument();
  }

  Future<void> _loadDocument() async {
    try {
      final String path = widget.documentType == LegalDocumentType.privacy
          ? 'assets/legal/privacy_policy.md'
          : 'assets/legal/terms_of_service.md';
      
      final String content = await rootBundle.loadString(path);
      if (mounted) {
        setState(() {
          _content = content;
          _loading = false;
        });
      }
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Could not load document: $e';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: StreamXColors.canvas,
      appBar: AppBar(
        title: Text(
          widget.documentType == LegalDocumentType.privacy
              ? 'Privacy Policy'
              : 'Terms of Service',
          style: StreamXTypography.headlineSmall.copyWith(
            color: StreamXColors.onSurface,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(
                child: CircularProgressIndicator(
                  color: StreamXColors.primaryBright,
                ),
              )
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(StreamXSpacing.lg),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            size: 48,
                            color: StreamXColors.error,
                          ),
                          const SizedBox(height: StreamXSpacing.md),
                          Text(
                            _error!,
                            style: StreamXTypography.bodyMedium.copyWith(
                              color: StreamXColors.textMuted,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(StreamXSpacing.screenMargin),
                    child: SelectableText(
                      _content!,
                      style: StreamXTypography.bodyMedium.copyWith(
                        color: StreamXColors.onSurfaceVariant,
                        height: 1.6,
                      ),
                    ),
                  ),
      ),
    );
  }
}

enum LegalDocumentType {
  privacy,
  terms,
}
