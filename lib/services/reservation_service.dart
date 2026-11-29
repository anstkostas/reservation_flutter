import 'package:dio/dio.dart';
import 'package:logger/logger.dart';

import 'package:antigravity_client/constants/api_constants.dart';
import 'package:antigravity_client/constants/reservation_view.dart';
import 'package:antigravity_client/models/app_exception.dart';
import 'package:antigravity_client/models/requests/requests.dart';
import 'dio_client.dart';

/// Handles raw HTTP calls for all reservation endpoints.
///
/// Accepts typed request models for mutation endpoints.
/// Returns decoded response data — model construction is [ReservationRepository]'s responsibility.
class ReservationService {
  ReservationService(this._client);

  final DioClient _client;
  final Logger _logger = Logger();

  /// GET [ApiConstants.myReservations] for one page of [limit] reservations of
  /// the authenticated customer, filtered and sorted server-side by [view].
  /// Pass the previous page's `meta.nextCursor` as [cursor] for the next page.
  ///
  /// Returns the raw `data` list and the raw `meta` map of the paginated envelope.
  /// Throws [AppException] on any API or network error.
  Future<({List<dynamic> items, Map<String, dynamic> meta})>
  getMyReservationsPage({
    required ReservationView view,
    String? cursor,
    required int limit,
  }) async {
    try {
      final response = await _client.dio.get(
        ApiConstants.myReservations,
        queryParameters: {
          'view': view.apiValue,
          'limit': limit,
          'cursor': ?cursor,
        },
      );
      return (
        items: response.data['data'] as List<dynamic>,
        meta: response.data['meta'] as Map<String, dynamic>,
      );
    } on DioException catch (e) {
      _logger.e('getMyReservationsPage failed', error: e.error);
      final error = e.error;
      throw error is AppException
          ? error
          : const AppException(message: 'Unexpected error', statusCode: 0);
    }
  }

  /// GET [ApiConstants.ownerReservations] for one page of [limit] reservations
  /// of the authenticated owner's restaurant, filtered and sorted server-side
  /// by [view]. [search] matches customer first name, last name or email
  /// (every word must match); it is sent only when non-empty.
  /// Pass the previous page's `meta.nextCursor` as [cursor] for the next page.
  ///
  /// Returns the raw `data` list and the raw `meta` map of the paginated envelope.
  /// Throws [AppException] on any API or network error.
  Future<({List<dynamic> items, Map<String, dynamic> meta})>
  getOwnerReservationsPage({
    required ReservationView view,
    String? search,
    String? cursor,
    required int limit,
  }) async {
    try {
      final response = await _client.dio.get(
        ApiConstants.ownerReservations,
        queryParameters: {
          'view': view.apiValue,
          'limit': limit,
          if (search != null && search.isNotEmpty) 'search': search,
          'cursor': ?cursor,
        },
      );
      return (
        items: response.data['data'] as List<dynamic>,
        meta: response.data['meta'] as Map<String, dynamic>,
      );
    } on DioException catch (e) {
      _logger.e('getOwnerReservationsPage failed', error: e.error);
      final error = e.error;
      throw error is AppException
          ? error
          : const AppException(message: 'Unexpected error', statusCode: 0);
    }
  }

  /// POST [ApiConstants.createReservation] for [restaurantId] with [request] as
  /// the request body. Returns the raw created reservation object.
  ///
  /// Throws [AppException] on any API or network error.
  Future<Map<String, dynamic>> create(
    String restaurantId,
    CreateReservationRequest request,
  ) async {
    try {
      final response = await _client.dio.post(
        ApiConstants.createReservation(restaurantId),
        data: request.toMap(),
      );
      return response.data['data'] as Map<String, dynamic>;
    } on DioException catch (e) {
      _logger.e('create reservation failed', error: e.error);
      final error = e.error;
      throw error is AppException
          ? error
          : const AppException(message: 'Unexpected error', statusCode: 0);
    }
  }

  /// PUT [ApiConstants.updateReservation] for [id] with [request] as the request body.
  /// Returns the raw updated reservation object.
  ///
  /// Throws [AppException] on any API or network error.
  Future<Map<String, dynamic>> update(
    String id,
    UpdateReservationRequest request,
  ) async {
    try {
      final response = await _client.dio.put(
        ApiConstants.updateReservation(id),
        data: request.toMap(),
      );
      return response.data['data'] as Map<String, dynamic>;
    } on DioException catch (e) {
      _logger.e('update reservation failed', error: e.error);
      final error = e.error;
      throw error is AppException
          ? error
          : const AppException(message: 'Unexpected error', statusCode: 0);
    }
  }

  /// DELETE [ApiConstants.cancelReservation] for [id].
  /// Soft-cancels the reservation — no row is deleted on the server.
  ///
  /// Throws [AppException] on any API or network error.
  Future<void> cancel(String id) async {
    try {
      await _client.dio.delete(ApiConstants.cancelReservation(id));
    } on DioException catch (e) {
      _logger.e('cancel reservation failed', error: e.error);
      final error = e.error;
      throw error is AppException
          ? error
          : const AppException(message: 'Unexpected error', statusCode: 0);
    }
  }

  /// POST [ApiConstants.resolveReservation] for [id] with [request] as the request body.
  /// Returns the raw updated reservation object.
  ///
  /// Throws [AppException] on any API or network error.
  Future<Map<String, dynamic>> resolve(
    String id,
    ResolveReservationRequest request,
  ) async {
    try {
      final response = await _client.dio.post(
        ApiConstants.resolveReservation(id),
        data: request.toMap(),
      );
      return response.data['data'] as Map<String, dynamic>;
    } on DioException catch (e) {
      _logger.e('resolve reservation failed', error: e.error);
      final error = e.error;
      throw error is AppException
          ? error
          : const AppException(message: 'Unexpected error', statusCode: 0);
    }
  }
}
