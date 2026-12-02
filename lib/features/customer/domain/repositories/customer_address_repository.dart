import '../models/customer_address.dart';

/// Contract for managing customer addresses.
abstract class CustomerAddressRepository {
  /// Fetches all saved addresses for the specified customer ID.
  Future<List<CustomerAddress>> getAddresses(String customerId);

  /// Saves a new address or updates an existing address for the customer.
  Future<CustomerAddress> saveAddress({
    required String customerId,
    required CustomerAddress address,
  });

  /// Deletes an address by ID for the specified customer.
  Future<void> deleteAddress({
    required String customerId,
    required String addressId,
  });

  /// Sets an address as the default for the specified customer.
  Future<void> setDefaultAddress({
    required String customerId,
    required String addressId,
  });
}
