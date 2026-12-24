import 'package:flutter/material.dart';
import '../../models/application_model.dart';
import '../../utils/pm_theme.dart';
import '../../widgets/profile/pm_profile_widgets.dart';

class MyApplicationsScreen extends StatefulWidget {
  final String userId;
  const MyApplicationsScreen({super.key, required this.userId});

  @override
  State<MyApplicationsScreen> createState() => _MyApplicationsScreenState();
}

class _MyApplicationsScreenState extends State<MyApplicationsScreen> {
  List<ApplicationModel>? _applications;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final apps = await ApplicationModel.fetchByUserId(widget.userId);
    if (!mounted) return;
    setState(() {
      _applications = apps;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PMColors.background,
      appBar: AppBar(
        backgroundColor: PMColors.background,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios,
              size: 18, color: PMColors.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('My Applications', style: PMTextStyles.headline2),
        centerTitle: false,
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: PMColors.orange))
          : _applications == null || _applications!.isEmpty
              ? _buildEmpty()
              : RefreshIndicator(
                  color: PMColors.orange,
                  onRefresh: _load,
                  child: ListView.separated(
                    padding: const EdgeInsets.all(PMSpacing.md),
                    itemCount: _applications!.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: PMSpacing.sm),
                    itemBuilder: (_, i) =>
                        _ApplicationTile(app: _applications![i]),
                  ),
                ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.folder_open_outlined,
              size: 52, color: PMColors.textTertiary),
          const SizedBox(height: PMSpacing.md),
          const Text("No applications yet", style: PMTextStyles.headline2),
          const SizedBox(height: 6),
          Text(
            "Browse jobs in the Talent tab and apply",
            style: PMTextStyles.bodyRegular
                .copyWith(color: PMColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _ApplicationTile extends StatelessWidget {
  final ApplicationModel app;
  const _ApplicationTile({required this.app});

  Color get _statusColor {
    switch (app.status) {
      case ApplicationStatus.pending:
        return PMColors.warning;
      case ApplicationStatus.viewed:
        return PMColors.info;
      case ApplicationStatus.accepted:
        return PMColors.success;
      case ApplicationStatus.rejected:
        return PMColors.error;
    }
  }

  String get _timeAgo {
    final diff = DateTime.now().difference(app.appliedAt);
    if (diff.inDays > 0) return '${diff.inDays}d ago';
    if (diff.inHours > 0) return '${diff.inHours}h ago';
    return 'Just now';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(PMSpacing.md),
      decoration: BoxDecoration(
        color: PMColors.cardLight,
        borderRadius: BorderRadius.circular(PMRadius.card),
        boxShadow: PMShadows.card,
      ),
      child: Row(
        children: [
          // Company logo placeholder
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: PMColors.background,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: Text(
                app.companyName[0],
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: PMColors.textSecondary,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(app.jobTitle, style: PMTextStyles.bodyMedium),
                const SizedBox(height: 3),
                Text(app.companyName, style: PMTextStyles.caption),
                const SizedBox(height: 6),
                Text(_timeAgo,
                    style: PMTextStyles.caption
                        .copyWith(color: PMColors.textTertiary)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: _statusColor.withOpacity(0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              app.statusLabel,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _statusColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
