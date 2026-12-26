import 'dart:convert';
import 'package:grabitt/models/store_feed_model.dart';
import 'package:grabitt/utils/api_helper.dart';
import 'package:grabitt/utils/app_logger.dart';

const String _tag = 'StoreFeedService';
const String _baseUrl = 'https://grabitt.in';

class StoreFeedService {
  StoreFeedService._();
  static final StoreFeedService instance = StoreFeedService._();

  /// Fetches the location-based store feed (categories, vendors, banners, serviceability).
  Future<StoreFeedResponse> getStoreFeed({
    String pincode = '',
    String lat = '',
    String lon = '',
    String lang = 'en',
    String categoryId = '',
    int page = 1,
    int pageSize = 10,
    bool throwOnError = false,
  }) async {
    try {
      final queryParams = <String, String>{
        'pincode': pincode.trim(),
        'lat': lat.trim(),
        'lon': lon.trim(),
        'lang': lang.trim().isEmpty ? 'en' : lang.trim(),
        'category_id': categoryId.trim(),
        'page': page.toString(),
        'pageSize': pageSize.toString(),
      };

      final uri = Uri.parse('$_baseUrl/webservice.asmx/GetStoreFeedByLocation')
          .replace(queryParameters: queryParams);

      AppLogger.d(_tag, 'Fetching store feed: $uri');

      final response =
          await ApiHelper.client.get(uri).timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        if (throwOnError) throw const FormatException('Store feed unavailable');
        AppLogger.w(
          _tag,
          'getStoreFeed: HTTP ${response.statusCode} - ${response.body}',
        );
        return StoreFeedResponse.unserviceable(
          pincode: pincode,
          message: 'Unable to connect to server. Please try again.',
        );
      }

      final rawBody = response.body.trim();
      final cleaned = rawBody.replaceAll(RegExp(r'<[^>]*>'), '').trim();

      if (cleaned.isEmpty || cleaned.toLowerCase() == 'fail') {
        throw const FormatException('Empty store feed');
      }

      final dynamic decoded = jsonDecode(cleaned);
      if (decoded is! Map<String, dynamic>) {
        if (throwOnError) throw const FormatException('Invalid store feed');
        AppLogger.w(_tag, 'getStoreFeed: unexpected JSON root type');
        return StoreFeedResponse.unserviceable(pincode: pincode);
      }

      final feed = StoreFeedResponse.fromJson(decoded);
      if (feed.status.toLowerCase() != 'success') {
        throw const FormatException('Store feed request failed');
      }
      return feed;
    } catch (e, st) {
      if (throwOnError) rethrow;
      AppLogger.e(_tag, 'getStoreFeed exception', e, st);
      return StoreFeedResponse.unserviceable(
        pincode: pincode,
        message: 'Could not load store feed. Please check your connection.',
      );
    }
  }
}
