import 'package:flutter/material.dart';

/// Centralized border radius scale for GlamQ.
///
/// Ensures balanced rounding across cards, buttons, text fields, and chips.
class AppRadius {
  AppRadius._();

  // Raw Radius Values
  static const double small = 6.0; // Tags, small chips
  static const double medium = 10.0; // Buttons, input fields, service items
  static const double large = 16.0; // Standard cards, bottom sheets
  static const double extraLarge = 24.0; // Hero sections, floating panels
  static const double pill = 999.0; // Status badges, capsule buttons

  // BorderRadius Instances
  static const BorderRadius borderSmall = BorderRadius.all(Radius.circular(small));
  static const BorderRadius borderMedium = BorderRadius.all(Radius.circular(medium));
  static const BorderRadius borderLarge = BorderRadius.all(Radius.circular(large));
  static const BorderRadius borderExtraLarge = BorderRadius.all(Radius.circular(extraLarge));
  static const BorderRadius borderPill = BorderRadius.all(Radius.circular(pill));

  // RoundedRectangleBorder Helpers for Buttons and Cards
  static const RoundedRectangleBorder shapeSmall = RoundedRectangleBorder(
    borderRadius: borderSmall,
  );
  static const RoundedRectangleBorder shapeMedium = RoundedRectangleBorder(
    borderRadius: borderMedium,
  );
  static const RoundedRectangleBorder shapeLarge = RoundedRectangleBorder(
    borderRadius: borderLarge,
  );
  static const RoundedRectangleBorder shapePill = RoundedRectangleBorder(
    borderRadius: borderPill,
  );
}
