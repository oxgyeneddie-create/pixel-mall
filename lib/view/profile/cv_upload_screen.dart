import 'package:flutter/material.dart';
import '../../models/user_model.dart';
import '../../utils/pm_theme.dart';

class CvUploadScreen extends StatefulWidget {
  final UserModel user;
  const CvUploadScreen({super.key, required this.user});

  @override
  State<CvUploadScreen> createState() => _CvUploadScreenState();
}

class _CvUploadScreenState extends State<CvUploadScreen> {
  bool _uploading = false;
  bool _uploaded = false;
  String? _fileName;

  Future<void> _pickAndUpload() async {
    // TODO: integrate file_picker package
    setState(() => _uploading = true);
    await Future.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    setState(() {
      _uploading = false;
      _uploaded = true;
      _fileName = 'Ediger_Nakato_CV_2025.pdf';
    });
  }

  void _save() {
    if (!_uploaded && !widget.user.hasCv) return;
    final updated = widget.user.copyWith(
      hasCv: true,
      cvUpdatedAt: DateTime.now(),
    );
    Navigator.pop(context, updated);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PMColors.background,
      appBar: AppBar(
        backgroundColor: PMColors.background,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, size: 20, color: PMColors.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.user.hasCv ? 'Update CV' : 'Upload CV',
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: PMColors.textPrimary,
          ),
        ),
        centerTitle: false,
        actions: [
          if (_uploaded || widget.user.hasCv)
            Padding(
              padding: const EdgeInsets.only(right: PMSpacing.md),
              child: GestureDetector(
                onTap: _save,
                child: const Text(
                  'Save',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: PMColors.orange,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(PMSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(PMSpacing.md),
              decoration: BoxDecoration(
                color: PMColors.orangeLight,
                borderRadius: BorderRadius.circular(PMRadius.card),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, size: 18, color: PMColors.orange),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Your CV auto-attaches when you tap Apply on any job. You only need to upload it once.',
                      style: TextStyle(
                          fontSize: 13, color: PMColors.orange, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: PMSpacing.lg),
            GestureDetector(
              onTap: _uploading ? null : _pickAndUpload,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 40),
                decoration: BoxDecoration(
                  color: PMColors.cardLight,
                  borderRadius: BorderRadius.circular(PMRadius.card),
                  border: Border.all(
                    color: _uploaded ? PMColors.success : PMColors.divider,
                    width: 1.5,
                  ),
                  boxShadow: PMShadows.card,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_uploading)
                      const CircularProgressIndicator(
                          color: PMColors.orange, strokeWidth: 2.5)
                    else if (_uploaded)
                      const Icon(Icons.check_circle_outline,
                          size: 48, color: PMColors.success)
                    else
                      const Icon(Icons.upload_file_outlined,
                          size: 48, color: PMColors.textTertiary),
                    const SizedBox(height: 14),
                    if (_uploading)
                      const Text('Uploading...',
                          style: TextStyle(
                              fontSize: 15, color: PMColors.textSecondary))
                    else if (_uploaded)
                      Column(children: [
                        const Text('CV Uploaded',
                            style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: PMColors.success)),
                        const SizedBox(height: 4),
                        Text(_fileName ?? '',
                            style: const TextStyle(
                                fontSize: 12, color: PMColors.textTertiary)),
                      ])
                    else
                      const Column(children: [
                        Text('Tap to upload your CV',
                            style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                                color: PMColors.textPrimary)),
                        SizedBox(height: 4),
                        Text('PDF only · Max 5MB',
                            style: TextStyle(
                                fontSize: 12, color: PMColors.textTertiary)),
                      ]),
                  ],
                ),
              ),
            ),
            const SizedBox(height: PMSpacing.md),
            if (widget.user.hasCv && !_uploaded)
              Container(
                padding: const EdgeInsets.all(PMSpacing.md),
                decoration: BoxDecoration(
                  color: PMColors.cardLight,
                  borderRadius: BorderRadius.circular(PMRadius.card),
                  boxShadow: PMShadows.card,
                ),
                child: Row(
                  children: [
                    const Icon(Icons.description_outlined,
                        size: 20, color: PMColors.success),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Current CV',
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: PMColors.textPrimary)),
                          SizedBox(height: 2),
                          Text('Tap the box above to replace it',
                              style: TextStyle(
                                  fontSize: 12, color: PMColors.textTertiary)),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                          color: PMColors.success.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(6)),
                      child: const Text('Active',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: PMColors.success)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
