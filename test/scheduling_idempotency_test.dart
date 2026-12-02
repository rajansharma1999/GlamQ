import 'package:flutter_test/flutter_test.dart';
import 'package:glamq/core/errors/app_exceptions.dart';
import 'package:glamq/core/errors/failure.dart';
import 'package:glamq/features/booking/data/datasources/booking_remote_data_source.dart';
import 'package:glamq/features/booking/data/repositories/mock_booking_repository.dart';
import 'package:glamq/features/customer/domain/models/customer_cart.dart';
import 'package:glamq/features/shop_owner/domain/models/shop_booking.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Dummy fake client for constructor compatibility
class _DummySupabaseClient extends Fake implements SupabaseClient {}

void main() {
  group('Scheduling Idempotency & Resource Canonicalization Tests (Fix 3)', () {
    test('1. Legacy request serialization contains zero resource_id', () {
      const item = BookingServiceItem(
        serviceId: 'srv-1',
        serviceName: 'Haircut',
        pricePaise: 35000,
        durationMinutes: 30,
        category: 'Hair',
        stylistName: 'Rajan',
      );

      final map = item.toMap();
      expect(map.containsKey('resource_id'), isFalse);
      expect(map['service_id'], equals('srv-1'));
      expect(map['stylist_name'], equals('Rajan'));
    });

    test('2. V2 explicit-resource request includes non-empty resource_id in map', () {
      const item = BookingServiceItem(
        serviceId: 'srv-1',
        serviceName: 'Haircut',
        pricePaise: 35000,
        durationMinutes: 30,
        category: 'Hair',
        stylistName: 'Rajan',
        resourceId: 'res_12345',
      );

      final map = item.toMap();
      expect(map.containsKey('resource_id'), isTrue);
      expect(map['resource_id'], equals('res_12345'));
    });

    test('3. CustomerCart detects resource consistency: legacy vs v2 vs mixed', () {
      // Legacy auto-allocation: no items specify resourceId
      const legacyCart = CustomerCart(
        shopId: 'shop-1',
        items: [
          CustomerCartItem(serviceId: 's1', serviceName: 'Cut', pricePaise: 30000, durationMinutes: 30, category: 'Hair'),
          CustomerCartItem(serviceId: 's2', serviceName: 'Shave', pricePaise: 15000, durationMinutes: 15, category: 'Barber'),
        ],
      );
      expect(legacyCart.isLegacyAutoAllocation, isTrue);
      expect(legacyCart.isResourceAware, isFalse);
      expect(legacyCart.hasMixedResourceAssignments, isFalse);

      // V2 Resource-aware: all items specify resourceId
      const v2Cart = CustomerCart(
        shopId: 'shop-1',
        items: [
          CustomerCartItem(serviceId: 's1', serviceName: 'Cut', pricePaise: 30000, durationMinutes: 30, category: 'Hair', resourceId: 'res-1'),
          CustomerCartItem(serviceId: 's2', serviceName: 'Shave', pricePaise: 15000, durationMinutes: 15, category: 'Barber', resourceId: 'res-2'),
        ],
      );
      expect(v2Cart.isLegacyAutoAllocation, isFalse);
      expect(v2Cart.isResourceAware, isTrue);
      expect(v2Cart.hasMixedResourceAssignments, isFalse);

      // Mixed: some specify, some do not (INVALID)
      const mixedCart = CustomerCart(
        shopId: 'shop-1',
        items: [
          CustomerCartItem(serviceId: 's1', serviceName: 'Cut', pricePaise: 30000, durationMinutes: 30, category: 'Hair', resourceId: 'res-1'),
          CustomerCartItem(serviceId: 's2', serviceName: 'Shave', pricePaise: 15000, durationMinutes: 15, category: 'Barber'), // Missing resourceId!
        ],
      );
      expect(mixedCart.isLegacyAutoAllocation, isFalse);
      expect(mixedCart.isResourceAware, isFalse);
      expect(mixedCart.hasMixedResourceAssignments, isTrue);
    });

    test('4. MockBookingRepository rejects mixed resource requests with clear failure', () async {
      final repo = MockBookingRepository();

      final mixedItems = [
        const BookingServiceItem(serviceId: 's1', serviceName: 'Cut', pricePaise: 30000, durationMinutes: 30, resourceId: 'res-1'),
        const BookingServiceItem(serviceId: 's2', serviceName: 'Shave', pricePaise: 15000, durationMinutes: 15), // null resourceId
      ];

      expect(
        () => repo.createBooking(
          shopId: 'shop-1',
          shopName: 'Urban Gents',
          customerName: 'Test Customer',
          customerPhone: '+91 99999 88888',
          items: mixedItems,
          scheduledTime: DateTime.now().add(const Duration(days: 1)),
          paymentMethod: PaymentCollectionMethod.directToShop,
        ),
        throwsA(isA<ServerFailure>().having(
          (e) => e.message,
          'message',
          contains('Mixed requests are not allowed'),
        )),
      );
    });

    test('5. SupabaseBookingRemoteDataSource rejects mixed resource requests client-side', () async {
      final dataSource = SupabaseBookingRemoteDataSource(_DummySupabaseClient());

      final mixedItems = [
        const BookingServiceItem(serviceId: 's1', serviceName: 'Cut', pricePaise: 30000, durationMinutes: 30, resourceId: 'res-1'),
        const BookingServiceItem(serviceId: 's2', serviceName: 'Shave', pricePaise: 15000, durationMinutes: 15),
      ];

      expect(
        () => dataSource.createCustomerBooking(
          shopId: 'shop-1',
          shopName: 'Urban Gents',
          customerName: 'Test Customer',
          customerPhone: '+91 99999 88888',
          items: mixedItems,
          scheduledTime: DateTime.now().add(const Duration(days: 1)),
          paymentMethod: PaymentCollectionMethod.directToShop,
        ),
        throwsA(isA<ServerException>().having(
          (e) => e.message,
          'message',
          contains('Mixed requests are not allowed'),
        )),
      );
    });
  });
}
