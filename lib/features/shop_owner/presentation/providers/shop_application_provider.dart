import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../data/repositories/shop_application_repository.dart';
import '../../domain/models/shop_application.dart';

@immutable
class ShopApplicationState {
  final ShopApplication? application;
  final bool isLoading;
  final bool isSubmitting;
  final String? errorMessage;
  final bool hasLoaded;

  const ShopApplicationState({
    this.application,
    this.isLoading = false,
    this.isSubmitting = false,
    this.errorMessage,
    this.hasLoaded = false,
  });

  ShopApplicationState copyWith({
    ShopApplication? application,
    bool? isLoading,
    bool? isSubmitting,
    String? errorMessage,
    bool? hasLoaded,
    bool clearError = false,
    bool clearApplication = false,
  }) {
    return ShopApplicationState(
      application: clearApplication ? null : (application ?? this.application),
      isLoading: isLoading ?? this.isLoading,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      hasLoaded: hasLoaded ?? this.hasLoaded,
    );
  }
}

final shopApplicationProvider =
    NotifierProvider<ShopApplicationNotifier, ShopApplicationState>(
  ShopApplicationNotifier.new,
);

class ShopApplicationNotifier extends Notifier<ShopApplicationState> {
  ShopApplicationRepository get _repository =>
      ref.read(shopApplicationRepositoryProvider);

  @override
  ShopApplicationState build() {
    // Listen to auth changes and reset or reload
    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      if (previous?.userId != next.userId) {
        if (!next.isAuthenticated) {
          clear();
        } else {
          loadApplication();
        }
      }
    });

    return const ShopApplicationState();
  }

  /// Loads the authenticated applicant's existing application.
  Future<void> loadApplication() async {
    final authState = ref.read(authControllerProvider);
    if (!authState.isAuthenticated) {
      state = state.copyWith(clearApplication: true, hasLoaded: true);
      return;
    }

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final app = await _repository.getMyApplication();
      state = state.copyWith(
        application: app,
        clearApplication: app == null,
        isLoading: false,
        hasLoaded: true,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        hasLoaded: true,
        errorMessage: 'Failed to load application: $e',
      );
    }
  }

  /// Submits a new shop application.
  Future<bool> submitApplication({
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
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final activeUser = ref.read(authControllerProvider);
      final app = await _repository.submitApplication(
        applicantName: applicantName,
        applicantPhone: applicantPhone,
        applicantEmail: applicantEmail,
        shopName: shopName,
        category: category,
        businessAddress: businessAddress,
        openingHours: openingHours,
        services: services,
        verificationDetails: verificationDetails,
        ownerId: ownerId ?? activeUser.userId,
      );

      state = state.copyWith(
        application: app,
        isSubmitting: false,
        clearError: true,
        hasLoaded: true,
      );
      return true;
    } catch (e) {
      final message = e
          .toString()
          .replaceFirst('Exception: ', '')
          .replaceFirst('PostgrestException: ', '');
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: message,
      );
      return false;
    }
  }

  /// Resubmits a previously rejected application.
  Future<bool> resubmitApplication({
    required String applicationId,
    required String shopName,
    required String category,
    required String businessAddress,
    required String openingHours,
    List<ShopApplicationService> services = const [],
    Map<String, dynamic> verificationDetails = const {},
  }) async {
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final app = await _repository.resubmitApplication(
        applicationId: applicationId,
        shopName: shopName,
        category: category,
        businessAddress: businessAddress,
        openingHours: openingHours,
        services: services,
        verificationDetails: verificationDetails,
      );

      state = state.copyWith(
        application: app,
        isSubmitting: false,
        clearError: true,
        hasLoaded: true,
      );
      return true;
    } catch (e) {
      final message = e
          .toString()
          .replaceFirst('Exception: ', '')
          .replaceFirst('PostgrestException: ', '');
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: message,
      );
      return false;
    }
  }

  /// Clears in-memory application state upon sign out.
  void clear() {
    state = const ShopApplicationState();
  }
}
