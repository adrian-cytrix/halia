import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/models/account.dart';

export 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

/// Stored category/account icon keys (kept from ZeroSum) → Lucide icons.
const _byKey = <String, IconData>{
  'tools-kitchen': LucideIcons.utensils,
  'pizza': LucideIcons.pizza,
  'salad': LucideIcons.salad,
  'coffee': LucideIcons.coffee,
  'car': LucideIcons.car,
  'plane': LucideIcons.plane,
  'shopping-bag': LucideIcons.shoppingBag,
  'shirt': LucideIcons.shirt,
  'receipt': LucideIcons.receipt,
  'building-bank': LucideIcons.landmark,
  'coin': LucideIcons.coins,
  'cash': LucideIcons.banknote,
  'gift': LucideIcons.gift,
  'movie': LucideIcons.film,
  'music': LucideIcons.music,
  'camera': LucideIcons.camera,
  'books': LucideIcons.bookOpen,
  'school': LucideIcons.graduationCap,
  'stethoscope': LucideIcons.stethoscope,
  'heartbeat': LucideIcons.heartPulse,
  'barbell': LucideIcons.dumbbell,
  'ball-football': LucideIcons.volleyball,
  'paw': LucideIcons.pawPrint,
  'home': LucideIcons.house,
  'brush': LucideIcons.brush,
  'device-laptop': LucideIcons.laptop,
  'dots': LucideIcons.ellipsis,
  'briefcase': LucideIcons.briefcase,
  'file-invoice': LucideIcons.fileText,
  'building-store': LucideIcons.store,
  'chart-line': LucideIcons.chartLine,
  'award': LucideIcons.award,
  'star': LucideIcons.star,
  'heart': LucideIcons.heart,
  'wallet': LucideIcons.wallet,
};

/// The icon for a stored key; unknown keys get a plain circle.
IconData iconForKey(String key) => _byKey[key] ?? LucideIcons.circle;

IconData iconForAccountType(AccountType type) => switch (type) {
  AccountType.bank => LucideIcons.landmark,
  AccountType.wallet => LucideIcons.wallet,
  AccountType.cash => LucideIcons.banknote,
  AccountType.broker => LucideIcons.chartLine,
};

String accountTypeLabel(AccountType type) => switch (type) {
  AccountType.bank => 'Bank',
  AccountType.wallet => 'E-wallet',
  AccountType.cash => 'Cash',
  AccountType.broker => 'Broker',
};
