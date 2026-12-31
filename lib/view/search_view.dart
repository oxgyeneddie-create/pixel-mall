// lib/view/search_view.dart
//
// Placeholder for the Search tab. The search itself is the next step.

import 'package:flutter/material.dart';

import '../utils/pm_theme.dart';

class SearchView extends StatelessWidget {
  const SearchView({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: PMColors.background,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Search',
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
              SizedBox(height: 8),
              Text('Coming in the next update.',
                  style: TextStyle(color: PMColors.textTertiary)),
            ],
          ),
        ),
      ),
    );
  }
}
