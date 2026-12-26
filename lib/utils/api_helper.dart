import 'package:http/http.dart' as http;

class ApiHelper {
  /// Persistent HTTP client so consecutive requests to grabitt.in reuse the
  /// underlying TCP/TLS socket (Keep-Alive), saving handshake overhead.
  static final http.Client client = http.Client();

  static String? buildUrl(dynamic value) {
    if (value == null) return null;

    final s = value.toString().trim();
    if (s.isEmpty) return null;

    if (s.startsWith('http')) return s;

    return 'https://grabitt.in${s.startsWith('/') ? s : '/$s'}';
  }
}
