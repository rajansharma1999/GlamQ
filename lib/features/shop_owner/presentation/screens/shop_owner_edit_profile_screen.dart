import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_text_field.dart';
import '../providers/shop_owner_provider.dart';

/// Screen allowing shop owners to edit their storefront profile (Name, Address, About, Amenities).
///
/// Updates are validated client-side and saved through the authoritative
/// `update_shop_storefront_profile` RPC.
class ShopOwnerEditProfileScreen extends ConsumerStatefulWidget {
  const ShopOwnerEditProfileScreen({super.key});

  @override
  ConsumerState<ShopOwnerEditProfileScreen> createState() =>
      _ShopOwnerEditProfileScreenState();
}

class _ShopOwnerEditProfileScreenState
    extends ConsumerState<ShopOwnerEditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _addressController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _customAmenityController;

  final List<String> _selectedAmenities = [];
  bool _isSaving = false;
  String? _errorMessage;

  static const List<String> _predefinedAmenities = [
    'Air Conditioned',
    'High-Speed WiFi',
    'Card & UPI Accepted',
    'Sanitized Stations',
    'Complimentary Coffee',
    'Parking Available',
    'Wheelchair Accessible',
  ];

  @override
  void initState() {
    super.initState();
    final state = ref.read(shopOwnerProvider);
    _nameController = TextEditingController(text: state.activeShopName ?? '');
    _addressController =
        TextEditingController(text: state.activeShopAddress ?? '');
    _descriptionController =
        TextEditingController(text: state.activeShopDescription ?? '');
    _customAmenityController = TextEditingController();

    if (state.activeShopAmenities.isNotEmpty) {
      _selectedAmenities.addAll(state.activeShopAmenities);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _descriptionController.dispose();
    _customAmenityController.dispose();
    super.dispose();
  }

  void _addCustomAmenity() {
    final text = _customAmenityController.text.trim();
    if (text.isEmpty) return;

    if (text.length > 40) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Amenity name cannot exceed 40 characters.'),
        ),
      );
      return;
    }

    if (_selectedAmenities.length >= 30) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Maximum 30 amenities allowed.'),
        ),
      );
      return;
    }

    if (!_selectedAmenities.any((a) => a.toLowerCase() == text.toLowerCase())) {
      setState(() {
        _selectedAmenities.add(text);
        _customAmenityController.clear();
      });
    } else {
      _customAmenityController.clear();
    }
  }

  void _toggleAmenity(String amenity) {
    setState(() {
      if (_selectedAmenities.contains(amenity)) {
        _selectedAmenities.remove(amenity);
      } else {
        if (_selectedAmenities.length >= 30) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Maximum 30 amenities allowed.'),
            ),
          );
          return;
        }
        _selectedAmenities.add(amenity);
      }
    });
  }

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      await ref.read(shopOwnerProvider.notifier).updateStorefrontProfile(
            name: _nameController.text.trim(),
            address: _addressController.text.trim(),
            description: _descriptionController.text.trim(),
            amenities: _selectedAmenities,
          );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Storefront profile updated successfully!'),
            backgroundColor: AppColors.success,
          ),
        );
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Failed to update profile. Please try again.';
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Edit Storefront Profile',
          style: AppTypography.titleLarge(AppColors.textInverse).copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 680,
          child: SingleChildScrollView(
            padding: AppSpacing.screenPadding,
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_errorMessage != null) ...[
                    Container(
                      padding: AppSpacing.paddingAllMd,
                      decoration: BoxDecoration(
                        color: AppColors.error.withValues(alpha: 0.1),
                        borderRadius: AppRadius.borderMedium,
                        border: Border.all(
                          color: AppColors.error.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline,
                              color: AppColors.error, size: 20),
                          AppSpacing.gapHorizontalSm,
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: AppTypography.bodySmall(AppColors.error),
                            ),
                          ),
                        ],
                      ),
                    ),
                    AppSpacing.gapVerticalMd,
                  ],

                  // 1. BASIC STOREFRONT IDENTITY
                  GlamCard(
                    padding: AppSpacing.paddingAllMd,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Storefront Identity',
                          style: AppTypography.titleMedium(AppColors.textPrimary)
                              .copyWith(fontWeight: FontWeight.bold),
                        ),
                        AppSpacing.gapVerticalXs,
                        Text(
                          'Public details displayed to customers on your storefront profile.',
                          style: AppTypography.bodySmall(AppColors.textSecondary),
                        ),
                        AppSpacing.gapVerticalMd,
                        GlamTextField(
                          controller: _nameController,
                          label: 'Business / Shop Name *',
                          hintText: 'Enter your business name',
                          prefixIcon: const Icon(Icons.storefront_outlined),
                          validator: (val) {
                            final trimmed = val?.trim() ?? '';
                            if (trimmed.length < 2) {
                              return 'Name must be at least 2 characters.';
                            }
                            if (trimmed.length > 120) {
                              return 'Name cannot exceed 120 characters.';
                            }
                            return null;
                          },
                        ),
                        AppSpacing.gapVerticalMd,
                        GlamTextField(
                          controller: _addressController,
                          label: 'Physical Address *',
                          hintText: 'Enter complete business address',
                          prefixIcon: const Icon(Icons.location_on_outlined),
                          maxLines: 2,
                          validator: (val) {
                            final trimmed = val?.trim() ?? '';
                            if (trimmed.length < 5) {
                              return 'Address must be at least 5 characters.';
                            }
                            if (trimmed.length > 300) {
                              return 'Address cannot exceed 300 characters.';
                            }
                            return null;
                          },
                        ),
                      ],
                    ),
                  ),
                  AppSpacing.gapVerticalMd,

                  // 2. ABOUT / DESCRIPTION
                  GlamCard(
                    padding: AppSpacing.paddingAllMd,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'About the Business',
                          style: AppTypography.titleMedium(AppColors.textPrimary)
                              .copyWith(fontWeight: FontWeight.bold),
                        ),
                        AppSpacing.gapVerticalXs,
                        Text(
                          'Describe your specialties, environment, and services to prospective customers.',
                          style: AppTypography.bodySmall(AppColors.textSecondary),
                        ),
                        AppSpacing.gapVerticalMd,
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _descriptionController,
                          builder: (context, value, _) {
                            final count = value.text.length;
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                TextFormField(
                                  controller: _descriptionController,
                                  maxLines: 4,
                                  maxLength: 2000,
                                  decoration: InputDecoration(
                                    hintText:
                                        'Tell customers about your business, expertise, and customer experience...',
                                    counterText: '',
                                    border: OutlineInputBorder(
                                      borderRadius: AppRadius.borderMedium,
                                      borderSide: const BorderSide(
                                        color: AppColors.border,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: AppRadius.borderMedium,
                                      borderSide: const BorderSide(
                                        color: AppColors.primary,
                                        width: 1.5,
                                      ),
                                    ),
                                  ),
                                  validator: (val) {
                                    if (val != null && val.length > 2000) {
                                      return 'Description cannot exceed 2000 characters.';
                                    }
                                    return null;
                                  },
                                ),
                                AppSpacing.gapVerticalXxs,
                                Text(
                                  '$count / 2000 characters',
                                  style: AppTypography.caption(
                                    count > 2000
                                        ? AppColors.error
                                        : AppColors.textDisabled,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  AppSpacing.gapVerticalMd,

                  // 3. AMENITIES & FACILITIES
                  GlamCard(
                    padding: AppSpacing.paddingAllMd,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Verified Amenities & Facilities',
                          style: AppTypography.titleMedium(AppColors.textPrimary)
                              .copyWith(fontWeight: FontWeight.bold),
                        ),
                        AppSpacing.gapVerticalXs,
                        Text(
                          'Select on-site features offered to customers (max 30).',
                          style: AppTypography.bodySmall(AppColors.textSecondary),
                        ),
                        AppSpacing.gapVerticalMd,
                        Text(
                          'Suggestions:',
                          style: AppTypography.labelSmall(AppColors.textSecondary)
                              .copyWith(fontWeight: FontWeight.bold),
                        ),
                        AppSpacing.gapVerticalXs,
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _predefinedAmenities.map((amenity) {
                            final isSelected =
                                _selectedAmenities.contains(amenity);
                            return FilterChip(
                              label: Text(amenity),
                              selected: isSelected,
                              onSelected: (_) => _toggleAmenity(amenity),
                              selectedColor:
                                  AppColors.primary.withValues(alpha: 0.15),
                              checkmarkColor: AppColors.primary,
                              labelStyle: AppTypography.bodySmall(
                                isSelected
                                    ? AppColors.primary
                                    : AppColors.textPrimary,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: AppRadius.borderSmall,
                                side: BorderSide(
                                  color: isSelected
                                      ? AppColors.primary
                                      : AppColors.border,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        AppSpacing.gapVerticalMd,
                        const Divider(),
                        AppSpacing.gapVerticalSm,
                        Text(
                          'Custom Amenity:',
                          style: AppTypography.labelSmall(AppColors.textSecondary)
                              .copyWith(fontWeight: FontWeight.bold),
                        ),
                        AppSpacing.gapVerticalXs,
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _customAmenityController,
                                maxLength: 40,
                                decoration: InputDecoration(
                                  hintText: 'e.g. Free Beverage, Private Rooms',
                                  counterText: '',
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: AppRadius.borderSmall,
                                    borderSide: const BorderSide(
                                      color: AppColors.border,
                                    ),
                                  ),
                                ),
                                onFieldSubmitted: (_) => _addCustomAmenity(),
                              ),
                            ),
                            AppSpacing.gapHorizontalSm,
                            IconButton.filled(
                              icon: const Icon(Icons.add),
                              tooltip: 'Add Amenity',
                              onPressed: _addCustomAmenity,
                            ),
                          ],
                        ),
                        if (_selectedAmenities.isNotEmpty) ...[
                          AppSpacing.gapVerticalMd,
                          Text(
                            'Active Selected Amenities (${_selectedAmenities.length}/30):',
                            style: AppTypography.labelSmall(
                                    AppColors.textSecondary)
                                .copyWith(fontWeight: FontWeight.bold),
                          ),
                          AppSpacing.gapVerticalXs,
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _selectedAmenities.map((amenity) {
                              return Chip(
                                label: Text(amenity),
                                onDeleted: () => _toggleAmenity(amenity),
                                deleteIconColor: AppColors.error,
                                shape: RoundedRectangleBorder(
                                  borderRadius: AppRadius.borderSmall,
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ],
                    ),
                  ),
                  AppSpacing.gapVerticalLg,

                  // 4. ACTION BUTTON
                  GlamPrimaryButton(
                    label: _isSaving ? 'Saving Changes...' : 'Save Profile',
                    icon: _isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.textInverse,
                            ),
                          )
                        : const Icon(Icons.check, size: 18),
                    onPressed: _isSaving ? null : _handleSave,
                  ),
                  AppSpacing.gapVerticalMd,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

