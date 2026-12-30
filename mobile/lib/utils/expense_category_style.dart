import 'package:flutter/material.dart';
import 'package:tripthread/utils/money.dart';

class ExpenseCategoryStyle {
  final String category;
  final String label;
  final IconData icon;
  final Color color;

  const ExpenseCategoryStyle({
    required this.category,
    required this.label,
    required this.icon,
    required this.color,
  });
}

ExpenseCategoryStyle expenseCategoryStyle(String category) {
  switch (category) {
    case 'FOOD':
      return const ExpenseCategoryStyle(
        category: 'FOOD',
        label: 'Food',
        icon: Icons.restaurant_outlined,
        color: Color(0xFFE07A3D),
      );
    case 'STAY':
      return const ExpenseCategoryStyle(
        category: 'STAY',
        label: 'Stay',
        icon: Icons.hotel_outlined,
        color: Color(0xFF1D6FE8),
      );
    case 'TRANSPORT':
      return const ExpenseCategoryStyle(
        category: 'TRANSPORT',
        label: 'Transport',
        icon: Icons.directions_car_outlined,
        color: Color(0xFF0F9D8A),
      );
    case 'ACTIVITIES':
      return const ExpenseCategoryStyle(
        category: 'ACTIVITIES',
        label: 'Activities',
        icon: Icons.hiking_outlined,
        color: Color(0xFF7B5EA7),
      );
    case 'SHOPPING':
      return const ExpenseCategoryStyle(
        category: 'SHOPPING',
        label: 'Shopping',
        icon: Icons.shopping_bag_outlined,
        color: Color(0xFFD97706),
      );
    default:
      return ExpenseCategoryStyle(
        category: 'OTHER',
        label: categoryLabel(category),
        icon: Icons.receipt_long_outlined,
        color: const Color(0xFF78716C),
      );
  }
}
