import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/services/supabase_service.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../shop_owner/domain/models/shop_booking.dart';
import '../../../shop_owner/domain/models/shop_schedule.dart';
import '../../data/datasources/booking_remote_data_source.dart';
import '../../data/repositories/mock_booking_repository.dart';
import '../../data/repositories/supabase_booking_repository.dart';
import '../../domain/repositories/booking_repository.dart';

/// Internal singleton instance of [MockBookingRepository] used when running offline or in tests.
final _fallbackMockRepository = MockBookingRepository([
  ShopBooking(
    id: 'conf-1',
    token: '#Q-14',
    customerName: 'Jerry',
    customerPhone: '+91 98765 00001',
    shopId: 'urban_gents_barber',
    shopName: 'Urban Gents Barber',
    shopAddress: '100ft Road, Indiranagar • 1.2 km',
    serviceName: 'Haircut + Beard Sculpting',
    serviceDurationMinutes: 45,
    stylistName: 'Rahul S.',
    scheduledTime: DateTime.now().add(const Duration(hours: 1)),
    bookingStatus: BookingLifecycleStatus.confirmed,
    queueStatus: QueueLifecycleStatus.waiting,
    originalPricePaise: 65000,
    finalPricePaise: 65000,
    paymentMethod: PaymentCollectionMethod.directToShop,
    items: const [
      BookingServiceItem(
        serviceId: 'srv_ugb_haircut',
        serviceName: 'Men\'s Haircut',
        pricePaise: 35000,
        durationMinutes: 30,
        category: 'Hair',
      ),
      BookingServiceItem(
        serviceId: 'srv_ugb_beard',
        serviceName: 'Beard Trim',
        pricePaise: 30000,
        durationMinutes: 15,
        category: 'Beard',
      ),
    ],
  ),
]);

/// Riverpod provider for [BookingRepository].
///
/// Seamlessly provides [SupabaseBookingRepository] when Supabase credentials are valid
/// and active, and falls back gracefully to [MockBookingRepository] in tests and local demo mode.
final bookingRepositoryProvider = Provider<BookingRepository>((ref) {
  final isInitialized = ref.watch(isSupabaseInitializedProvider);
  final client = ref.watch(supabaseClientProvider);

  if (isInitialized && client != null) {
    final remoteDataSource = SupabaseBookingRemoteDataSource(client);
    return SupabaseBookingRepository(remoteDataSource);
  }

  return _fallbackMockRepository;
});

/// Riverpod provider that fetches and maintains customer bookings across page refreshes.
///
/// Security & Reactivity:
/// - Listens reactively to [authControllerProvider].
/// - Immediately clears private booking records on sign-out or account switching.
/// - Unauthenticated callers always receive an empty booking list.
class CustomerBookingsNotifier extends AsyncNotifier<List<ShopBooking>> {
  @override
  Future<List<ShopBooking>> build() async {
    final auth = ref.watch(authControllerProvider);
    return _fetchBookings(auth);
  }

  Future<List<ShopBooking>> _fetchBookings(AuthState auth) async {
    if (!auth.isAuthenticated || auth.userId == null) {
      return [];
    }

    final repository = ref.read(bookingRepositoryProvider);
    final client = ref.read(supabaseClientProvider);
    final isInitialized = ref.read(isSupabaseInitializedProvider);

    if (isInitialized && client != null) {
      final currentUser = client.auth.currentUser;
      if (currentUser == null) {
        return [];
      }
      return repository.getCustomerBookings(
        customerPhone: currentUser.phone ?? auth.phone ?? '+91 98765 00001',
        customerId: currentUser.id,
      );
    }

    // Local demo mode: uses consistent session customer phone and userId
    return repository.getCustomerBookings(
      customerPhone: auth.phone ?? '+91 98765 00001',
      customerId: auth.userId,
    );
  }

  /// Manually refresh customer bookings from persistence layer.
  Future<void> refresh() async {
    state = const AsyncValue.loading();
    final auth = ref.read(authControllerProvider);
    state = await AsyncValue.guard(() => _fetchBookings(auth));
  }

  /// Add newly confirmed booking directly to UI cache immediately.
  void addBooking(ShopBooking booking) {
    final current = state.asData?.value ?? [];
    state = AsyncValue.data([booking, ...current.where((b) => b.id != booking.id)]);
  }

  /// Update an existing booking directly in the UI cache.
  void updateBooking(ShopBooking updatedBooking) {
    final current = state.asData?.value ?? [];
    state = AsyncValue.data(
      current.map((b) => b.id == updatedBooking.id ? updatedBooking : b).toList(),
    );
  }
}

/// Central Riverpod provider for customer bookings list.
final customerBookingsProvider =
    AsyncNotifierProvider<CustomerBookingsNotifier, List<ShopBooking>>(
  CustomerBookingsNotifier.new,
);

/// Riverpod family provider for fetching date-specific schedule overrides for a shop.
final shopScheduleOverridesProvider =
    FutureProvider.family<List<ShopScheduleOverride>, String>((ref, shopId) async {
  final repository = ref.watch(bookingRepositoryProvider);
  return repository.getShopScheduleOverrides(shopId: shopId);
});
