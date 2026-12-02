import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_empty_state.dart';
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../../../shared/widgets/glam_text_field.dart';
import '../../../../core/services/supabase_service.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../domain/models/customer_address.dart';
import '../providers/customer_address_provider.dart';

/// Screen for managing saved customer addresses (Home, Work, Other).
class CustomerAddressesScreen extends ConsumerStatefulWidget {
  const CustomerAddressesScreen({super.key});

  @override
  ConsumerState<CustomerAddressesScreen> createState() =>
      _CustomerAddressesScreenState();
}

class _CustomerAddressesScreenState
    extends ConsumerState<CustomerAddressesScreen> {

  void _showAddressFormDialog({CustomerAddress? existingAddress}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _AddressFormSheet(
        existingAddress: existingAddress,
        onSave: (address) async {
          bool success;
          if (existingAddress == null) {
            success = await ref.read(customerAddressesProvider.notifier).addAddress(
                  label: address.label,
                  type: address.type,
                  recipientName: address.recipientName,
                  recipientPhone: address.recipientPhone,
                  addressLine1: address.addressLine1,
                  addressLine2: address.addressLine2,
                  city: address.city,
                  stateName: address.state,
                  postalCode: address.postalCode,
                  landmark: address.landmark,
                  deliveryInstructions: address.deliveryInstructions,
                  isDefault: address.isDefault,
                );
          } else {
            success = await ref.read(customerAddressesProvider.notifier).updateAddress(address);
          }
          if (!mounted) return;
          if (!success) {
            final err = ref.read(customerAddressesProvider.notifier).errorMessage ?? 'Failed to save address.';
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(err), backgroundColor: AppColors.error),
            );
          }
        },
      ),
    );
  }

  void _confirmDelete(CustomerAddress address) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Address?'),
        content: Text(
          'Are you sure you want to remove "${address.label}" (${address.addressLine1})? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              final success = await ref.read(customerAddressesProvider.notifier).deleteAddress(address.id);
              if (!mounted) return;
              if (success) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Address "${address.label}" deleted.'),
                    duration: const Duration(seconds: 2),
                  ),
                );
              } else {
                final err = ref.read(customerAddressesProvider.notifier).errorMessage ?? 'Failed to delete address.';
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(err), backgroundColor: AppColors.error),
                );
              }
            },
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final addresses = ref.watch(customerAddressesProvider);
    final authState = ref.watch(authControllerProvider);
    final isInitialized = ref.watch(isSupabaseInitializedProvider);
    final isPersisted = isInitialized && authState.isAuthenticated && !authState.isMockSession;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Saved Addresses',
          style: AppTypography.titleLarge(AppColors.textInverse).copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Add Address',
            onPressed: () => _showAddressFormDialog(),
          ),
        ],
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 720,
          child: Column(
            children: [
              // Notice banner explaining storage status
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: const BoxDecoration(
                  color: AppColors.surfaceVariant,
                  border: Border(
                    bottom: BorderSide(color: AppColors.border),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      isPersisted ? Icons.cloud_done_outlined : Icons.info_outline,
                      size: 16,
                      color: isPersisted ? AppColors.success : AppColors.textSecondary,
                    ),
                    AppSpacing.gapHorizontalXs,
                    Expanded(
                      child: Text(
                        isPersisted
                            ? 'Cloud Synced · Addresses are saved securely to your account for doorstep beauty and grooming services.'
                            : 'Local Demo Session · Addresses are held in memory and are not retained after a browser refresh.',
                        style: AppTypography.caption(AppColors.textSecondary),
                      ),
                    ),
                  ],
                ),
              ),

              // Address list or empty state
              Expanded(
                child: addresses.isEmpty
                    ? GlamEmptyState(
                        icon: Icons.location_on_outlined,
                        title: 'No Addresses Saved',
                        description:
                            'Save your home, office, or frequent locations for doorstep beauty and grooming services.',
                        actionLabel: 'Add New Address',
                        onActionPressed: () => _showAddressFormDialog(),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        itemCount: addresses.length,
                        separatorBuilder: (_, _) => AppSpacing.gapVerticalSm,
                        itemBuilder: (context, index) {
                          final address = addresses[index];
                          return GlamCard(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      address.type.icon,
                                      color: AppColors.primary,
                                      size: 20,
                                    ),
                                    AppSpacing.gapHorizontalXs,
                                    Text(
                                      address.label,
                                      style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    AppSpacing.gapHorizontalSm,
                                    if (address.isDefault)
                                      const GlamStatusChip(
                                        label: 'Default',
                                        variant: GlamStatusVariant.success,
                                      ),
                                    const Spacer(),
                                    PopupMenuButton<String>(
                                      icon: const Icon(Icons.more_vert, size: 20, color: AppColors.textSecondary),
                                      onSelected: (action) async {
                                        if (action == 'edit') {
                                          _showAddressFormDialog(existingAddress: address);
                                        } else if (action == 'default') {
                                          final messenger = ScaffoldMessenger.of(context);
                                          final success = await ref.read(customerAddressesProvider.notifier).setDefault(address.id);
                                          if (!mounted) return;
                                          if (!success) {
                                            final err = ref.read(customerAddressesProvider.notifier).errorMessage ?? 'Failed to set default address.';
                                            messenger.showSnackBar(
                                              SnackBar(content: Text(err), backgroundColor: AppColors.error),
                                            );
                                          }
                                        } else if (action == 'delete') {
                                          _confirmDelete(address);
                                        }
                                      },
                                      itemBuilder: (ctx) => [
                                        const PopupMenuItem(
                                          value: 'edit',
                                          child: Row(
                                            children: [
                                              Icon(Icons.edit_outlined, size: 18),
                                              SizedBox(width: 8),
                                              Text('Edit'),
                                            ],
                                          ),
                                        ),
                                        if (!address.isDefault)
                                          const PopupMenuItem(
                                            value: 'default',
                                            child: Row(
                                              children: [
                                                Icon(Icons.check_circle_outline, size: 18),
                                                SizedBox(width: 8),
                                                Text('Set as Default'),
                                              ],
                                            ),
                                          ),
                                        const PopupMenuItem(
                                          value: 'delete',
                                          child: Row(
                                            children: [
                                              Icon(Icons.delete_outline, size: 18, color: AppColors.error),
                                              SizedBox(width: 8),
                                              Text('Delete', style: TextStyle(color: AppColors.error)),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                AppSpacing.gapVerticalSm,
                                Text(
                                  address.formattedAddress,
                                  style: AppTypography.bodyMedium(AppColors.textPrimary),
                                ),
                                AppSpacing.gapVerticalXxs,
                                Text(
                                  'Contact: ${address.recipientName} (${address.recipientPhone})',
                                  style: AppTypography.bodySmall(AppColors.textSecondary),
                                ),
                                if (address.deliveryInstructions != null &&
                                    address.deliveryInstructions!.isNotEmpty) ...[
                                  AppSpacing.gapVerticalXs,
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: AppColors.surfaceVariant,
                                      borderRadius: AppRadius.borderSmall,
                                    ),
                                    child: Text(
                                      'Note: ${address.deliveryInstructions}',
                                      style: AppTypography.caption(AppColors.textSecondary),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
              ),

              // Bottom add button
              if (addresses.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: GlamPrimaryButton(
                    label: 'Add Another Address',
                    icon: const Icon(Icons.add, size: 18),
                    onPressed: () => _showAddressFormDialog(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet modal containing the add/edit address form.
class _AddressFormSheet extends StatefulWidget {
  final CustomerAddress? existingAddress;
  final ValueChanged<CustomerAddress> onSave;

  const _AddressFormSheet({
    this.existingAddress,
    required this.onSave,
  });

  @override
  State<_AddressFormSheet> createState() => _AddressFormSheetState();
}

class _AddressFormSheetState extends State<_AddressFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late AddressLabelType _type;
  late TextEditingController _labelController;
  late TextEditingController _nameController;
  late TextEditingController _phoneController;
  late TextEditingController _line1Controller;
  late TextEditingController _line2Controller;
  late TextEditingController _cityController;
  late TextEditingController _stateController;
  late TextEditingController _postalController;
  late TextEditingController _landmarkController;
  late TextEditingController _instructionsController;
  late bool _isDefault;

  @override
  void initState() {
    super.initState();
    final a = widget.existingAddress;
    _type = a?.type ?? AddressLabelType.home;
    _labelController = TextEditingController(text: a?.label ?? 'Home');
    _nameController = TextEditingController(text: a?.recipientName ?? 'Jerry');
    _phoneController = TextEditingController(text: a?.recipientPhone ?? '+91 98765 00001');
    _line1Controller = TextEditingController(text: a?.addressLine1 ?? '');
    _line2Controller = TextEditingController(text: a?.addressLine2 ?? '');
    _cityController = TextEditingController(text: a?.city ?? 'Gurugram');
    _stateController = TextEditingController(text: a?.state ?? 'Haryana');
    _postalController = TextEditingController(text: a?.postalCode ?? '');
    _landmarkController = TextEditingController(text: a?.landmark ?? '');
    _instructionsController = TextEditingController(text: a?.deliveryInstructions ?? '');
    _isDefault = a?.isDefault ?? false;
  }

  @override
  void dispose() {
    _labelController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _line1Controller.dispose();
    _line2Controller.dispose();
    _cityController.dispose();
    _stateController.dispose();
    _postalController.dispose();
    _landmarkController.dispose();
    _instructionsController.dispose();
    super.dispose();
  }

  void _handleSubmit() {
    if (!_formKey.currentState!.validate()) return;

    final updated = CustomerAddress(
      id: widget.existingAddress?.id ?? '',
      label: _labelController.text.trim(),
      type: _type,
      recipientName: _nameController.text.trim(),
      recipientPhone: _phoneController.text.trim(),
      addressLine1: _line1Controller.text.trim(),
      addressLine2: _line2Controller.text.trim(),
      city: _cityController.text.trim(),
      state: _stateController.text.trim(),
      postalCode: _postalController.text.trim(),
      landmark: _landmarkController.text.trim(),
      deliveryInstructions: _instructionsController.text.trim(),
      isDefault: _isDefault,
      createdAt: widget.existingAddress?.createdAt ?? DateTime.now(),
    );

    widget.onSave(updated);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md + bottomInset,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    widget.existingAddress == null ? 'Add New Address' : 'Edit Address',
                    style: AppTypography.titleLarge(AppColors.textPrimary).copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const Divider(height: 1),
              AppSpacing.gapVerticalMd,

              // Type Selector Chips
              Row(
                children: AddressLabelType.values.map((type) {
                  final isSelected = _type == type;
                  return Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.sm),
                    child: FilterChip(
                      selected: isSelected,
                      label: Text(type.label),
                      avatar: Icon(type.icon, size: 16),
                      onSelected: (val) {
                        setState(() {
                          _type = type;
                          if (_labelController.text.isEmpty ||
                              AddressLabelType.values.any((t) => t.label == _labelController.text)) {
                            _labelController.text = type.label;
                          }
                        });
                      },
                    ),
                  );
                }).toList(),
              ),
              AppSpacing.gapVerticalMd,

              GlamTextField(
                controller: _labelController,
                label: 'Address Label *',
                hintText: 'e.g. Home, Office, Parent’s House',
                validator: (val) => val == null || val.trim().isEmpty ? 'Please provide a label' : null,
              ),
              AppSpacing.gapVerticalSm,

              GlamTextField(
                controller: _nameController,
                label: 'Contact Name *',
                hintText: 'e.g. Jerry',
                validator: (val) => val == null || val.trim().isEmpty ? 'Please provide a name' : null,
              ),
              AppSpacing.gapVerticalSm,

              GlamTextField(
                controller: _phoneController,
                label: 'Contact Phone *',
                hintText: 'e.g. +91 98765 00001',
                keyboardType: TextInputType.phone,
                validator: (val) => val == null || val.trim().isEmpty ? 'Please provide a phone number' : null,
              ),
              AppSpacing.gapVerticalSm,

              GlamTextField(
                controller: _line1Controller,
                label: 'Address Line 1 (Flat/House/Street) *',
                hintText: 'e.g. Flat 402, Block B, Palm Heights',
                validator: (val) => val == null || val.trim().isEmpty ? 'Please provide address details' : null,
              ),
              AppSpacing.gapVerticalSm,

              GlamTextField(
                controller: _line2Controller,
                label: 'Address Line 2 (Area/Locality)',
                hintText: 'e.g. Golf Course Road, Sector 54',
              ),
              AppSpacing.gapVerticalSm,

              Row(
                children: [
                  Expanded(
                    child: GlamTextField(
                      controller: _cityController,
                      label: 'City *',
                      hintText: 'Gurugram',
                      validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
                    ),
                  ),
                  AppSpacing.gapHorizontalSm,
                  Expanded(
                    child: GlamTextField(
                      controller: _postalController,
                      label: 'Postal Code *',
                      hintText: '122002',
                      keyboardType: TextInputType.number,
                      validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
                    ),
                  ),
                ],
              ),
              AppSpacing.gapVerticalSm,

              GlamTextField(
                controller: _instructionsController,
                label: 'Location Note (Optional)',
                hintText: 'e.g. Ring bell twice, entrance via Gate 2',
              ),
              AppSpacing.gapVerticalSm,

              CheckboxListTile(
                value: _isDefault,
                contentPadding: EdgeInsets.zero,
                title: const Text('Set as Default Address'),
                onChanged: (val) => setState(() => _isDefault = val ?? false),
              ),
              AppSpacing.gapVerticalMd,

              GlamPrimaryButton(
                label: widget.existingAddress == null ? 'Save Address' : 'Update Address',
                onPressed: _handleSubmit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
