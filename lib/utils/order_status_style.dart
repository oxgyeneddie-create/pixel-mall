// lib/utils/order_status_style.dart
//
// Colour of an order's status tag, shared by the owner's order list and the
// order detail screen.

import 'package:flutter/material.dart';

import '../models/menu_order.dart';
import 'pm_theme.dart';

Color orderStatusColor(MenuOrderStatus status) {
  switch (status) {
    case MenuOrderStatus.newOrder:
      return PMColors.primary;
    case MenuOrderStatus.preparing:
      return PMColors.warning;
    case MenuOrderStatus.ready:
      return PMColors.success;
    case MenuOrderStatus.completed:
      return PMColors.textSecondary;
    case MenuOrderStatus.cancelled:
      return PMColors.error;
  }
}
