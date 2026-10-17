import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/services/supabase_service.dart';
import '../../domain/models/shop_application.dart';

/// Central provider for the [ShopApplicationRepository].
final shopApplicationRepositoryProvider = Provider<ShopApplicationRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final isInitialized = ref.watch(isSupabaseInitializedProvider);
  return ShopApplicationRepository(client: client, isInitialized: isInitialized);
});

/// Repository handling persistent shop partner onboarding applications.
class ShopApplicationRepository {
  final SupabaseClient? client;
  final bool isInitialized;

  // In-memory application store for offline preview / unit tests
  ShopApplication? _inMemoryApplication;
  List<ShopApplication>? _mockAdminApplications;

  ShopApplicationRepository({
    this.client,
    required this.isInitialized,
  });

  /// Set in-memory mock application (useful for tests and offline preview).
  void setMockApplication(ShopApplication? app) {
    _inMemoryApplication = app;
  }

  /// Set in-memory mock applications for admin review queue.
  void setMockAdminApplications(List<ShopApplication> apps) {
    _mockAdminApplications = List.from(apps);
  }

  /// Initial seed for offline demo admin review queue.
  List<ShopApplication> _getInitialMockAdminApplications() {
    final now = DateTime.now();
    return [
      ShopApplication(
        id: 'app_demo_pending_01',
        ownerId: 'mock-applicant-1',
        applicantName: 'Sunita Rao',
        applicantPhone: '+91 98765 00042',
        applicantEmail: 'sunita@glowandgo.com',
        shopName: 'Glow & Go Salon',
        category: 'Salon',
        businessAddress: '14 Park Street, Metro Pillar 42, Bangalore',
        openingHours: '09:00 AM - 08:30 PM, Mon-Sat',
        services: const [
          ShopApplicationService(
            name: 'Hair Spa',
            category: 'Salon',
            pricePaise: 70000,
            durationMinutes: 45,
            description: 'Scalp conditioning and hair wash treatment',
          ),
          ShopApplicationService(
            name: 'Haircut & Styling',
            category: 'Salon',
            pricePaise: 35000,
            durationMinutes: 30,
            description: 'Standard hair styling and grooming',
          ),
        ],
        verificationDetails: const {
          'doc_type': 'GSTIN',
          'doc_number': '29ABCDE1234F1Z5',
        },
        status: ShopApplicationStatus.submitted,
        createdAt: now.subtract(const Duration(hours: 3)),
        updatedAt: now.subtract(const Duration(hours: 3)),
      ),
      ShopApplication(
        id: 'app_demo_pending_02',
        ownerId: 'mock-applicant-2',
        applicantName: 'Priya Verma',
        applicantPhone: '+91 98765 00088',
        applicantEmail: 'priya@radianceparlour.in',
        shopName: 'Radiance Beauty Parlour',
        category: 'Beauty Parlour',
        businessAddress: 'Shop 8, City Center Mall, 2nd Floor, Bangalore',
        openingHours: '10:00 AM - 07:00 PM, Daily',
        services: const [
          ShopApplicationService(
            name: 'Fruit Facial & Clean-up',
            category: 'Beauty Parlour',
            pricePaise: 65000,
            durationMinutes: 45,
            description: 'Herbal fruit facial cleansing and scrub',
          ),
        ],
        verificationDetails: const {
          'doc_type': 'Trade License',
          'doc_number': 'TL-BLR-2026-88771',
        },
        status: ShopApplicationStatus.submitted,
        createdAt: now.subtract(const Duration(days: 1)),
        updatedAt: now.subtract(const Duration(days: 1)),
      ),
    ];
  }

  /// Fetches the authenticated user's current or latest application.
  Future<ShopApplication?> getMyApplication() async {
    if (!isInitialized || client == null) {
      return _inMemoryApplication;
    }

    try {
      final res = await client!.rpc('get_my_shop_application');
      if (res != null && res is Map) {
        return ShopApplication.fromMap(Map<String, dynamic>.from(res));
      }
      return null;
    } on PostgrestException catch (e) {
      // If RPC is missing or table empty, return null
      if (e.code == 'PGRST116' || e.code == '42883') return null;
      rethrow;
    } catch (_) {
      return null;
    }
  }

  /// Submits a new shop onboarding application using server-authoritative RPC.
  Future<ShopApplication> submitApplication({
    required String applicantName,
    required String applicantPhone,
    required String applicantEmail,
    required String shopName,
    required String category,
    required String businessAddress,
    required String openingHours,
    List<ShopApplicationService> services = const [],
    Map<String, dynamic> verificationDetails = const {},
    String? ownerId,
  }) async {
    if (!isInitialized || client == null) {
      final app = ShopApplication(
        id: 'app_mock_${DateTime.now().millisecondsSinceEpoch}',
        ownerId: ownerId ?? 'mock-applicant-1',
        applicantName: applicantName,
        applicantPhone: applicantPhone,
        applicantEmail: applicantEmail,
        shopName: shopName,
        category: category,
        businessAddress: businessAddress,
        openingHours: openingHours,
        services: services,
        verificationDetails: verificationDetails,
        status: ShopApplicationStatus.submitted,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      _inMemoryApplication = app;
      _mockAdminApplications ??= _getInitialMockAdminApplications();
      _mockAdminApplications!.insert(0, app);
      return app;
    }

    final servicesPayload = services.map((s) => s.toMap()).toList();

    final res = await client!.rpc('submit_shop_application', params: {
      'p_applicant_name': applicantName,
      'p_applicant_phone': applicantPhone,
      'p_applicant_email': applicantEmail,
      'p_shop_name': shopName,
      'p_category': category,
      'p_business_address': businessAddress,
      'p_opening_hours': openingHours,
      'p_services': servicesPayload,
      'p_verification_details': verificationDetails,
    });

    if (res is Map) {
      return ShopApplication.fromMap(Map<String, dynamic>.from(res));
    }

    throw const FormatException('Invalid server response format for application submission.');
  }

  /// Resubmits a previously rejected application with corrected information.
  Future<ShopApplication> resubmitApplication({
    required String applicationId,
    required String shopName,
    required String category,
    required String businessAddress,
    required String openingHours,
    List<ShopApplicationService> services = const [],
    Map<String, dynamic> verificationDetails = const {},
  }) async {
    if (!isInitialized || client == null) {
      if (_inMemoryApplication != null) {
        _inMemoryApplication = _inMemoryApplication!.copyWith(
          shopName: shopName,
          category: category,
          businessAddress: businessAddress,
          openingHours: openingHours,
          services: services,
          verificationDetails: verificationDetails,
          status: ShopApplicationStatus.submitted,
          rejectionReason: null,
          updatedAt: DateTime.now(),
        );
        return _inMemoryApplication!;
      }
      throw StateError('No in-memory application found to resubmit.');
    }

    final servicesPayload = services.map((s) => s.toMap()).toList();

    final res = await client!.rpc('resubmit_shop_application', params: {
      'p_application_id': applicationId,
      'p_shop_name': shopName,
      'p_category': category,
      'p_business_address': businessAddress,
      'p_opening_hours': openingHours,
      'p_services': servicesPayload,
      'p_verification_details': verificationDetails,
    });

    if (res is Map) {
      return ShopApplication.fromMap(Map<String, dynamic>.from(res));
    }

    throw const FormatException('Invalid server response format for application resubmission.');
  }

  /// Fetches applications queue for authorized platform administrators.
  Future<List<ShopApplication>> getAdminApplications({String? statusFilter}) async {
    if (!isInitialized || client == null) {
      _mockAdminApplications ??= _getInitialMockAdminApplications();
      if (statusFilter == null) return List.from(_mockAdminApplications!);
      return _mockAdminApplications!
          .where((a) => a.status.name == statusFilter || (statusFilter == 'pending' && a.isPending))
          .toList();
    }

    final res = await client!.rpc('get_admin_shop_applications', params: {
      if (statusFilter != null && statusFilter.isNotEmpty) 'p_status': statusFilter,
    });

    if (res is List) {
      return res
          .map((item) => ShopApplication.fromMap(Map<String, dynamic>.from(item as Map)))
          .toList();
    }

    return const [];
  }

  /// Executes administrative review action (approve or reject) server-authoritatively.
  Future<ShopApplication> adminReviewApplication({
    required String applicationId,
    required String action,
    String? rejectionReason,
  }) async {
    if (!isInitialized || client == null) {
      _mockAdminApplications ??= _getInitialMockAdminApplications();
      final index = _mockAdminApplications!.indexWhere((a) => a.id == applicationId);
      if (index == -1) {
        throw StateError('Application not found: $applicationId');
      }

      final current = _mockAdminApplications![index];
      if (action == 'approved') {
        final updated = current.copyWith(
          status: ShopApplicationStatus.approved,
          approvedShopId: 'shop_mock_${DateTime.now().millisecondsSinceEpoch}',
          rejectionReason: null,
          updatedAt: DateTime.now(),
        );
        _mockAdminApplications![index] = updated;
        return updated;
      } else {
        if (rejectionReason == null || rejectionReason.trim().isEmpty) {
          throw ArgumentError('Rejection reason is required.');
        }
        final updated = current.copyWith(
          status: ShopApplicationStatus.rejected,
          rejectionReason: rejectionReason.trim(),
          updatedAt: DateTime.now(),
        );
        _mockAdminApplications![index] = updated;
        return updated;
      }
    }

    final res = await client!.rpc('admin_review_shop_application', params: {
      'p_application_id': applicationId,
      'p_action': action,
      if (rejectionReason != null && rejectionReason.isNotEmpty)
        'p_rejection_reason': rejectionReason.trim(),
    });

    if (res is Map) {
      return ShopApplication.fromMap(Map<String, dynamic>.from(res));
    }

    throw const FormatException('Invalid server response format for application review.');
  }
}
