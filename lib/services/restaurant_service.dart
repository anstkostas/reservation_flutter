import 'package:dio/dio.dart';
import 'package:logger/logger.dart';

import 'package:antigravity_client/constants/api_constants.dart';
import 'package:antigravity_client/models/app_exception.dart';
import 'package:antigravity_client/models/requests/update_restaurant_request.dart';
import 'dio_client.dart';

/// Handles raw HTTP calls for all restaurant endpoints.
///
/// Returns decoded response data — model construction is [RestaurantRepository]'s responsibility.
class RestaurantService {
  RestaurantService(this._client);

  final DioClient _client;
  final Logger _logger = Logger();

  /// GET [ApiConstants.restaurants] for one page of [limit] restaurants,
  /// sorted by name. Pass the previous page's `meta.nextCursor` as [cursor]
  /// to get the next page; omit it for the first page.
  ///
  /// Returns the raw `data` list and the raw `meta` map of the paginated envelope.
  /// Throws [AppException] on any API or network error.
  Future<({List<dynamic> items, Map<String, dynamic> meta})> getPage({
    String? cursor,
    required int limit,
  }) async {
    try {
      final response = await _client.dio.get(
        ApiConstants.restaurants,
        // `?cursor` omits the key entirely when cursor is null (first page).
        queryParameters: {'limit': limit, 'cursor': ?cursor},
      );
      return (
        items: response.data['data'] as List<dynamic>,
        meta: response.data['meta'] as Map<String, dynamic>,
      );
    } on DioException catch (e) {
      _logger.e('getPage restaurants failed', error: e.error);
      final error = e.error;
      throw error is AppException
          ? error
          : const AppException(message: 'Unexpected error', statusCode: 0);
    }
  }

  /// GET [ApiConstants.restaurantById] and return the raw restaurant object.
  ///
  /// Throws [AppException] on any API or network error.
  Future<Map<String, dynamic>> getById(String id) async {
    try {
      final response = await _client.dio.get(ApiConstants.restaurantById(id));
      return response.data['data'] as Map<String, dynamic>;
    } on DioException catch (e) {
      _logger.e('getById restaurant failed', error: e.error);
      final error = e.error;
      throw error is AppException
          ? error
          : const AppException(message: 'Unexpected error', statusCode: 0);
    }
  }

  /// GET [ApiConstants.ownRestaurant] and return the raw private restaurant object.
  ///
  /// Throws [AppException] on any API or network error.
  Future<Map<String, dynamic>> getOwn() async {
    try {
      final response = await _client.dio.get(ApiConstants.ownRestaurant);
      return response.data['data'] as Map<String, dynamic>;
    } on DioException catch (e) {
      _logger.e('getOwn restaurant failed', error: e.error);
      final error = e.error;
      throw error is AppException
          ? error
          : const AppException(message: 'Unexpected error', statusCode: 0);
    }
  }

  /// PUT [ApiConstants.ownRestaurant] with [request] and return the updated raw restaurant object.
  ///
  /// Throws [AppException] on any API or network error.
  Future<Map<String, dynamic>> updateOwn(
    UpdateRestaurantRequest request,
  ) async {
    try {
      final response = await _client.dio.put(
        ApiConstants.ownRestaurant,
        data: request.toMap(),
      );
      return response.data['data'] as Map<String, dynamic>;
    } on DioException catch (e) {
      _logger.e('updateOwn restaurant failed', error: e.error);
      final error = e.error;
      throw error is AppException
          ? error
          : const AppException(message: 'Unexpected error', statusCode: 0);
    }
  }

  /// GET [ApiConstants.unownedRestaurants] and return the raw list of restaurants
  /// with no owner — used in the owner signup flow.
  ///
  /// Throws [AppException] on any API or network error.
  Future<List<dynamic>> getUnowned() async {
    try {
      final response = await _client.dio.get(ApiConstants.unownedRestaurants);
      return response.data['data'] as List<dynamic>;
    } on DioException catch (e) {
      _logger.e('getUnowned restaurants failed', error: e.error);
      final error = e.error;
      throw error is AppException
          ? error
          : const AppException(message: 'Unexpected error', statusCode: 0);
    }
  }
}
