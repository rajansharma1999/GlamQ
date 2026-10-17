import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../shop_owner/data/repositories/shop_application_repository.dart';
import '../../../shop_owner/domain/models/shop_application.dart';

@immutable
class AdminApplicationsState {
  final List<ShopApplication> applications;
  final bool isLoading;
  final bool isReviewing;
  final String? errorMessage;
  final String? successMessage;
  final String selectedFilter; // 'pending', 'approved', 'rejected', 'all'

  const AdminApplicationsState({
    this.applications = const [],
    this.isLoading = false,
    this.isReviewing = false,
    this.errorMessage,
    this.successMessage,
    this.selectedFilter = 'pending',
  });

  AdminApplicationsState copyWith({
    List<ShopApplication>? applications,
    bool? isLoading,
    bool? isReviewing,
    String? errorMessage,
    String? successMessage,
    String? selectedFilter,
    bool clearError = false,
    bool clearSuccess = false,
  }) {
    return AdminApplicationsState(
      applications: applications ?? this.applications,
      isLoading: isLoading ?? this.isLoading,
      isReviewing: isReviewing ?? this.isReviewing,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      successMessage: clearSuccess ? null : (successMessage ?? this.successMessage),
      selectedFilter: selectedFilter ?? this.selectedFilter,
    );
  }

  int get pendingCount => applications.where((a) => a.isPending).length;
  int get approvedCount => applications.where((a) => a.isApproved).length;
  int get rejectedCount => applications.where((a) => a.isRejected).length;
}

final adminApplicationsProvider =
    NotifierProvider<AdminApplicationsNotifier, AdminApplicationsState>(
  AdminApplicationsNotifier.new,
);

class AdminApplicationsNotifier extends Notifier<AdminApplicationsState> {
  ShopApplicationRepository get _repository =>
      ref.read(shopApplicationRepositoryProvider);

  @override
  AdminApplicationsState build() {
    Future.microtask(() => loadApplications());
    return const AdminApplicationsState();
  }

  /// Loads shop applications with current filter applied.
  Future<void> loadApplications() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final filterParam = state.selectedFilter == 'all'
          ? null
          : (state.selectedFilter == 'pending' ? 'submitted' : state.selectedFilter);

      final apps = await _repository.getAdminApplications(statusFilter: filterParam);
      state = state.copyWith(
        applications: apps,
        isLoading: false,
        clearError: true,
      );
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Failed to load applications: $msg',
      );
    }
  }

  /// Sets queue filter ('pending', 'approved', 'rejected', 'all') and reloads.
  Future<void> setFilter(String filter) async {
    state = state.copyWith(selectedFilter: filter);
    await loadApplications();
  }

  /// Approves a pending application atomically.
  Future<bool> approveApplication(String applicationId) async {
    state = state.copyWith(isReviewing: true, clearError: true, clearSuccess: true);
    try {
      final updated = await _repository.adminReviewApplication(
        applicationId: applicationId,
        action: 'approved',
      );

      final updatedList = state.applications.map((app) {
        return app.id == applicationId ? updated : app;
      }).toList();

      state = state.copyWith(
        applications: updatedList,
        isReviewing: false,
        successMessage: 'Shop "${updated.shopName}" approved and activated!',
        clearError: true,
      );
      return true;
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '').replaceFirst('PostgrestException: ', '');
      state = state.copyWith(
        isReviewing: false,
        errorMessage: msg,
      );
      return false;
    }
  }

  /// Rejects an application with required reason.
  Future<bool> rejectApplication(String applicationId, String reason) async {
    if (reason.trim().isEmpty) {
      state = state.copyWith(errorMessage: 'Rejection reason is required.');
      return false;
    }

    state = state.copyWith(isReviewing: true, clearError: true, clearSuccess: true);
    try {
      final updated = await _repository.adminReviewApplication(
        applicationId: applicationId,
        action: 'rejected',
        rejectionReason: reason.trim(),
      );

      final updatedList = state.applications.map((app) {
        return app.id == applicationId ? updated : app;
      }).toList();

      state = state.copyWith(
        applications: updatedList,
        isReviewing: false,
        successMessage: 'Application for "${updated.shopName}" marked as rejected.',
        clearError: true,
      );
      return true;
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '').replaceFirst('PostgrestException: ', '');
      state = state.copyWith(
        isReviewing: false,
        errorMessage: msg,
      );
      return false;
    }
  }

  void clearMessages() {
    state = state.copyWith(clearError: true, clearSuccess: true);
  }
}
