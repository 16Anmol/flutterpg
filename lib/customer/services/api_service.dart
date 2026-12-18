import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Thrown when the backend says the customer hasn't paid the one-time chat
/// unlock yet (HTTP 402 with `chatLocked: true`). Screens catch this to open
/// the ₹199 paywall instead of showing a generic error.
class ChatLockedException implements Exception {
  final String message;
  final int fee;
  ChatLockedException(this.message, {this.fee = 199});
  @override
  String toString() => message;
}

class Api {
  // Pass --dart-define=API_BASE_URL=http://<pc-lan-ip>:5000/api when testing
  // on a real phone, or your Render https URL once deployed.
  // ════════════════════════════════════════════════════════════════
  //  >>> SET YOUR BACKEND URL HERE before building the release APK <<<
  //  Must END WITH /api, e.g.  https://lexnland-backend.onrender.com/api
  //  Leave localhost for your own emulator/web testing.
  //  You can also override without editing:
  //    flutter build apk --release --dart-define=API_BASE_URL=https://.../api
  // ════════════════════════════════════════════════════════════════
  static const base = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:5000/api', // local testing — switch to the AWS URL before release
  );

  /// Backend origin without the trailing "/api". Used to turn relative media
  /// paths from the server (e.g. "/uploads/photos/x.jpg") into full URLs.
  /// Full Cloudinary URLs already start with http and are used as-is.
  static String get mediaBase {
    var b = base;
    if (b.endsWith('/')) b = b.substring(0, b.length - 1);
    if (b.endsWith('/api')) b = b.substring(0, b.length - 4);
    return b;
  }

  // ── Prefs helpers ─────────────────────────────────────────────
  static Future<String?> getToken() async {
    final p = await SharedPreferences.getInstance();
    return p.getString('customer_token');
  }

  static Future<void> saveToken(String t) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('customer_token', t);
  }

  static Future<int> getUnreadChatCount() async {
    try {
      final res = await http.get(
        Uri.parse('$base/customers/chats/unread-count'),
        headers: await _headers(),
      );
      final out = _handle(res);
      return (out['count'] as num?)?.toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Verified plots that have a map pin (light fields for markers).
  static Future<List<Map<String, dynamic>>> getMapPlots() async {
    try {
      final res = await http.get(
        Uri.parse('$base/customers/plots/map'),
        headers: await _headers(),
      );
      final out = _handle(res);
      final list = (out['plots'] as List?) ?? [];
      return list.cast<Map<String, dynamic>>();
    } catch (_) {
      return [];
    }
  }

  /// Turn a typed place name into coordinates (for the map search box).
  static Future<List<Map<String, dynamic>>> geocode(String q) async {
    try {
      final res = await http.get(
        Uri.parse('$base/customers/geocode')
            .replace(queryParameters: {'q': q}),
        headers: await _headers(auth: false),
      );
      final out = _handle(res);
      final list = (out['results'] as List?) ?? [];
      return list.cast<Map<String, dynamic>>();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveUser(Map<String, dynamic> u) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('customer_user', jsonEncode(u));
  }

  static Future<Map<String, dynamic>?> getUser() async {
    final p = await SharedPreferences.getInstance();
    final d = p.getString('customer_user');
    return d != null ? jsonDecode(d) as Map<String, dynamic> : null;
  }

  static Future<void> logout() async {
    final p = await SharedPreferences.getInstance();
    await p.remove('customer_token');
    await p.remove('customer_user');
  }

  // ── Internal helpers ──────────────────────────────────────────
  static Future<Map<String, String>> _headers({bool auth = true}) async {
    final h = <String, String>{'Content-Type': 'application/json'};
    if (auth) {
      final t = await getToken();
      if (t != null) h['Authorization'] = 'Bearer $t';
    }
    return h;
  }

  static Map<String, dynamic> _handle(http.Response res) {
    // If the server returns HTML (a 404 page, a wrong base URL, a proxy error),
    // res.body starts with '<' and jsonDecode throws a cryptic FormatException.
    // Catch that and explain what actually went wrong.
    final ct = res.headers['content-type'] ?? '';
    final looksJson = ct.contains('json') ||
        res.body.trimLeft().startsWith('{') ||
        res.body.trimLeft().startsWith('[');
    if (!looksJson) {
      throw Exception(
          'Server did not return data (HTTP ${res.statusCode}). '
          'Check that the app is pointing at the right backend URL.');
    }
    late final Map<String, dynamic> body;
    try {
      body = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      throw Exception('Unexpected response from server (HTTP ${res.statusCode}).');
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return body;
    if (body['chatLocked'] == true) {
      throw ChatLockedException(
        (body['message'] as String?) ?? 'Unlock chat to message plot owners.',
        fee: (body['fee'] as num?)?.toInt() ?? 199,
      );
    }
    throw Exception(body['message'] ?? 'Request failed (${res.statusCode})');
  }

  // ── AUTH ─────────────────────────────────────────────────────
  static Future<Map<String, dynamic>> register({
    required String name,
    required String email,
    required String phone,
    required String password,
    String state = '',
    String city = '',
  }) async {
    final res = await http.post(
      Uri.parse('$base/customers/register'),
      headers: await _headers(auth: false),
      body: jsonEncode({
        'name': name,
        'email': email,
        'phone': phone,
        'password': password,
        'state': state,
        'city': city
      }),
    );
    final data = _handle(res);
    if (data['token'] != null) {
      await saveToken(data['token'] as String);
      if (data['customer'] != null)
        await saveUser(data['customer'] as Map<String, dynamic>);
    }
    return data;
  }

  static Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    final res = await http.post(
      Uri.parse('$base/customers/login'),
      headers: await _headers(auth: false),
      body: jsonEncode({'email': email, 'password': password}),
    );
    final data = _handle(res);
    if (data['token'] != null) {
      await saveToken(data['token'] as String);
      if (data['customer'] != null)
        await saveUser(data['customer'] as Map<String, dynamic>);
    }
    return data;
  }

  static Future<Map<String, dynamic>> googleSignIn(String idToken) async {
    final res = await http.post(
      Uri.parse('$base/customers/google'),
      headers: await _headers(auth: false),
      body: jsonEncode({'idToken': idToken}),
    );
    final data = _handle(res);
    if (data['token'] != null) {
      await saveToken(data['token'] as String);
      if (data['customer'] != null)
        await saveUser(data['customer'] as Map<String, dynamic>);
    }
    return data;
  }

  /// Permanently delete this customer account (Play / App Store requirement).
  static Future<void> deleteAccount() async {
    final res = await http.delete(
      Uri.parse('$base/customers/me'),
      headers: await _headers(),
      body: jsonEncode({'confirm': 'DELETE'}),
    );
    _handle(res);
    await logout();
  }

  static Future<Map<String, dynamic>> getMe() async {
    final res = await http.get(
      Uri.parse('$base/customers/me'),
      headers: await _headers(),
    );
    final out = _handle(res);
    if (out['customer'] != null)
      await saveUser(out['customer'] as Map<String, dynamic>);
    return out;
  }

  static Future<Map<String, dynamic>> updateProfile(
      Map<String, dynamic> data) async {
    final res = await http.patch(
      Uri.parse('$base/customers/me'),
      headers: await _headers(),
      body: jsonEncode(data),
    );
    final out = _handle(res);
    if (out['customer'] != null)
      await saveUser(out['customer'] as Map<String, dynamic>);
    return out;
  }

  static Future<List<String>> searchCities(String state, String query) async {
    if (state.isEmpty) return [];
    final uri = Uri.parse('$base/locations/cities')
        .replace(queryParameters: {'state': state, 'search': query});
    try {
      final res = await http.get(uri, headers: await _headers(auth: false));
      final data = _handle(res);
      return (data['cities'] as List? ?? []).map((e) => e.toString()).toList();
    } catch (_) {
      return [];
    }
  }

  // ── PLOTS ─────────────────────────────────────────────────────
  static Future<Map<String, dynamic>> getPlots({
    String? search,
    String? facing,
    String? plotType,
    int? minPrice,
    int? maxPrice,
    String? state,
    String? city,
    int page = 1,
  }) async {
    final params = <String, String>{'page': '$page', 'limit': '10'};
    if (search != null && search.isNotEmpty) params['search'] = search;
    if (facing != null && facing != 'Any') params['facing'] = facing;
    if (plotType != null && plotType != 'Any') params['plotType'] = plotType;
    if (minPrice != null) params['minPrice'] = '$minPrice';
    if (maxPrice != null) params['maxPrice'] = '$maxPrice';
    if (state != null && state.isNotEmpty) params['state'] = state;
    if (city != null && city.isNotEmpty) params['city'] = city;

    final uri =
        Uri.parse('$base/customers/plots').replace(queryParameters: params);
    // Send the token (when logged in) so the backend can hide the viewer's
    // own plots. Falls back gracefully when there's no token.
    final res = await http.get(uri, headers: await _headers(auth: true));
    return _handle(res);
  }

  static Future<Map<String, dynamic>> getPlotById(String id) async {
    final res = await http.get(
      Uri.parse('$base/customers/plots/$id'),
      headers: await _headers(auth: false),
    );
    return _handle(res);
  }

  // ── Ratings ──────────────────────────────────────────────
  static Future<Map<String, dynamic>> ratePlot(String id, int rating) async {
    final res = await http.post(
      Uri.parse('$base/customers/plots/$id/rate'),
      headers: await _headers(),
      body: jsonEncode({'rating': rating}),
    );
    return _handle(res);
  }

  static Future<Map<String, dynamic>> myPlotRating(String id) async {
    final res = await http.get(
      Uri.parse('$base/customers/plots/$id/my-rating'),
      headers: await _headers(),
    );
    return _handle(res);
  }

  // ── VISIT BOOKING ─────────────────────────────────────────────
  static Future<Map<String, dynamic>> bookVisit({
    required String plotId,
    required String visitorName,
    required String visitorPhone,
    required String visitDate,
    required String visitTime,
    String requirement = '',
  }) async {
    final res = await http.post(
      Uri.parse('$base/customers/visits'),
      headers: await _headers(), // send the logged-in customer's token
      body: jsonEncode({
        'propertyId': plotId,
        'visitorName': visitorName,
        'visitorPhone': visitorPhone,
        'visitDate': visitDate,
        'visitTime': visitTime,
        'requirement': requirement,
      }),
    );
    return _handle(res);
  }

  // ── CHAT ─────────────────────────────────────────────────────
  static Future<Map<String, dynamic>> getOrCreateChat({
    required String plotId,
    required String ownerId,
  }) async {
    final res = await http.post(
      Uri.parse('$base/customers/chats'),
      headers: await _headers(),
      body: jsonEncode({'plotId': plotId, 'ownerId': ownerId}),
    );
    return _handle(res);
  }

  static Future<Map<String, dynamic>> getMyChats() async {
    final res = await http.get(
      Uri.parse('$base/customers/chats'),
      headers: await _headers(),
    );
    return _handle(res);
  }

  static Future<Map<String, dynamic>> getChatMessages(
    String chatId, {
    int page = 1,
  }) async {
    final uri = Uri.parse('$base/customers/chats/$chatId/messages')
        .replace(queryParameters: {'page': '$page', 'limit': '30'});
    final res = await http.get(uri, headers: await _headers());
    return _handle(res);
  }

  static Future<Map<String, dynamic>> submitProblem(String message) async {
    final res = await http.post(
      Uri.parse('$base/customers/support'),
      headers: await _headers(),
      body: jsonEncode({'message': message}),
    );
    return _handle(res);
  }

  // ── Chat unlock (₹199, one-time, customers only) ──
  static Future<Map<String, dynamic>> chatAccess() async {
    final res = await http.get(
      Uri.parse('$base/customers/chat-access'),
      headers: await _headers(),
    );
    return _handle(res);
  }

  static Future<Map<String, dynamic>> chatCreateOrder() async {
    final res = await http.post(
      Uri.parse('$base/customers/chat-access/create-order'),
      headers: await _headers(),
    );
    return _handle(res);
  }

  static Future<Map<String, dynamic>> chatVerifyPayment({
    required String orderId,
    required String paymentId,
    required String signature,
  }) async {
    final res = await http.post(
      Uri.parse('$base/customers/chat-access/verify'),
      headers: await _headers(),
      body: jsonEncode({
        'razorpay_order_id': orderId,
        'razorpay_payment_id': paymentId,
        'razorpay_signature': signature,
      }),
    );
    return _handle(res);
  }

  // ── Legal service entitlement (₹399, one-time, per email) ──
  static Future<Map<String, dynamic>> legalEntitlement() async {
    final res = await http.get(
      Uri.parse('$base/legal-cases/entitlement'),
      headers: await _headers(),
    );
    return _handle(res);
  }

  static Future<Map<String, dynamic>> legalCreateOrder() async {
    final res = await http.post(
      Uri.parse('$base/legal-cases/pay/create-order'),
      headers: await _headers(),
    );
    return _handle(res);
  }

  static Future<Map<String, dynamic>> legalVerifyPayment({
    required String orderId,
    required String paymentId,
    required String signature,
  }) async {
    final res = await http.post(
      Uri.parse('$base/legal-cases/pay/verify'),
      headers: await _headers(),
      body: jsonEncode({
        'razorpay_order_id': orderId,
        'razorpay_payment_id': paymentId,
        'razorpay_signature': signature,
      }),
    );
    return _handle(res);
  }

  // ── Legal case creation (paid service request) ──
  static Future<List<dynamic>> legalServices({String? city}) async {
    final res = await http.get(
      Uri.parse(
          '$base/legal-cases/services${city != null ? '?city=$city' : ''}'),
      headers: await _headers(),
    );
    final data = _handle(res);
    return (data['services'] as List?) ?? [];
  }

  // ── Lawyer quote: client pays LexNLand (never the lawyer) ──
  static Future<Map<String, dynamic>> quoteCreateOrder(String caseId) async {
    final res = await http.post(
        Uri.parse('$base/legal-cases/$caseId/quote/create-order'),
        headers: await _headers());
    return _handle(res);
  }

  static Future<Map<String, dynamic>> quotePay(
    String caseId, {
    required String orderId,
    required String paymentId,
    required String signature,
  }) async {
    final res = await http.post(Uri.parse('$base/legal-cases/$caseId/quote/pay'),
        headers: await _headers(),
        body: jsonEncode({
          'razorpay_order_id': orderId,
          'razorpay_payment_id': paymentId,
          'razorpay_signature': signature,
        }));
    return _handle(res);
  }

  /// action: 'revise' (ask same lawyer for a new price) or 'another_lawyer'
  static Future<Map<String, dynamic>> quoteDecline(String caseId,
      {String action = 'revise', String reason = ''}) async {
    final res = await http.post(
        Uri.parse('$base/legal-cases/$caseId/quote/decline'),
        headers: await _headers(),
        body: jsonEncode({'action': action, 'reason': reason}));
    return _handle(res);
  }

  static Future<Map<String, dynamic>> cancelLegalCase(String caseId,
      {String reason = ''}) async {
    final res = await http.post(Uri.parse('$base/legal-cases/$caseId/cancel'),
        headers: await _headers(),
        body: jsonEncode({'reason': reason}));
    return _handle(res);
  }

  static Future<Map<String, dynamic>> legalCaseCreate({
    required String serviceSlug,
    required String city,
    required String state,
    String description = '',
  }) async {
    final res = await http.post(
      Uri.parse('$base/legal-cases/create'),
      headers: await _headers(),
      body: jsonEncode({
        'serviceSlug': serviceSlug,
        'city': city,
        'state': state,
        'description': description,
      }),
    );
    return _handle(res);
  }

  // ── Legal cases (full case flow — list + re-post expired) ──
  static Future<Map<String, dynamic>> myLegalCases() async {
    final res = await http.get(
      Uri.parse('$base/legal-cases/mine'),
      headers: await _headers(),
    );
    return _handle(res);
  }

  static Future<Map<String, dynamic>> repostLegalCase(String id) async {
    final res = await http.post(
      Uri.parse('$base/legal-cases/$id/repost'),
      headers: await _headers(),
    );
    return _handle(res);
  }

  // ── Lawyer ↔ client CASE chat (paid cases) ──
  static Future<Map<String, dynamic>> caseChat(String caseId) async {
    final res = await http.get(
      Uri.parse('$base/legal-cases/$caseId/chat'),
      headers: await _headers(),
    );
    return _handle(res);
  }

  static Future<Map<String, dynamic>> caseChatPoll(
      String caseId, String since) async {
    final res = await http.get(
      Uri.parse(
          '$base/legal-cases/$caseId/chat/poll?since=${Uri.encodeComponent(since)}'),
      headers: await _headers(),
    );
    return _handle(res);
  }

  static Future<Map<String, dynamic>> sendCaseMessage(
    String caseId, {
    String text = '',
    List<int>? fileBytes,
    String? fileName,
  }) async {
    final token = await getToken();
    final req = http.MultipartRequest(
        'POST', Uri.parse('$base/legal-cases/$caseId/chat'));
    if (token != null) req.headers['Authorization'] = 'Bearer $token';
    req.fields['text'] = text;
    if (fileBytes != null && fileName != null) {
      req.files.add(http.MultipartFile.fromBytes('file', fileBytes,
          filename: fileName, contentType: _mimeFor(fileName)));
    }
    final res = await http.Response.fromStream(await req.send());
    return _handle(res);
  }

  static Future<Map<String, dynamic>> reportCaseChat(String caseId,
      {String reason = '', String? messageId}) async {
    final res = await http.post(
      Uri.parse('$base/legal-cases/$caseId/chat/report'),
      headers: await _headers(),
      body: jsonEncode({
        'reason': reason,
        if (messageId != null) 'messageId': messageId,
      }),
    );
    return _handle(res);
  }

  static MediaType _mimeFor(String name) {
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    switch (ext) {
      case 'png':
        return MediaType('image', 'png');
      case 'webp':
        return MediaType('image', 'webp');
      case 'pdf':
        return MediaType('application', 'pdf');
      default:
        return MediaType('image', 'jpeg');
    }
  }

  // ── Legal queries (unified by email across customer + owner apps) ──
  static Future<List<dynamic>> myLegalQueries() async {
    final res = await http.get(
      Uri.parse('$base/legal-queries/mine'),
      headers: await _headers(),
    );
    final data = _handle(res);
    return (data['queries'] as List?) ?? [];
  }

  static Future<Map<String, dynamic>> submitLegalQuery({
    required String message,
    String subject = '',
    String serviceSlug = '',
    String? city,
    String? state,
  }) async {
    final res = await http.post(
      Uri.parse('$base/legal-queries'),
      headers: await _headers(),
      body: jsonEncode({
        'message': message,
        'subject': subject,
        'serviceSlug': serviceSlug,
        if (city != null) 'city': city,
        if (state != null) 'state': state,
      }),
    );
    return _handle(res);
  }

  static Future<Map<String, dynamic>> startLegalChat(String id) async {
    final res = await http.post(
      Uri.parse('$base/legal-queries/$id/start-chat'),
      headers: await _headers(),
      body: jsonEncode({'consent': true}),
    );
    return _handle(res);
  }

  static Future<Map<String, dynamic>> getLegalQuery(String id) async {
    final res = await http.get(Uri.parse('$base/legal-queries/$id'),
        headers: await _headers());
    return _handle(res);
  }

  static Future<Map<String, dynamic>> replyLegalQuery(
      String id, String text) async {
    final res = await http.post(
      Uri.parse('$base/legal-queries/$id/reply'),
      headers: await _headers(),
      body: jsonEncode({'text': text}),
    );
    return _handle(res);
  }

  static Future<Map<String, dynamic>> sendMessage({
    required String chatId,
    required String text,
    String? imageUrl,
    String? linkUrl,
  }) async {
    final res = await http.post(
      Uri.parse('$base/customers/chats/$chatId/messages'),
      headers: await _headers(),
      body: jsonEncode({
        'text': text,
        if (imageUrl != null) 'imageUrl': imageUrl,
        if (linkUrl != null) 'linkUrl': linkUrl,
      }),
    );
    return _handle(res);
  }

  static Future<Map<String, dynamic>> pollMessages(
    String chatId,
    String since,
  ) async {
    final uri = Uri.parse('$base/customers/chats/$chatId/poll')
        .replace(queryParameters: {'since': since});
    final res = await http.get(uri, headers: await _headers());
    return _handle(res);
  }

  // ── VISITS ─────────────────────────────────────────────────
  static Future<Map<String, dynamic>> getMyVisits() async {
    final res = await http.get(Uri.parse('$base/customers/visits'),
        headers: await _headers());
    return _handle(res);
  }

  static Future<Map<String, dynamic>> cancelVisit(String id) async {
    final res = await http.patch(Uri.parse('$base/customers/visits/$id/cancel'),
        headers: await _headers());
    return _handle(res);
  }

  // Customer accepts the slot currently on the table (e.g. owner's proposal)
  static Future<Map<String, dynamic>> acceptVisit(String id) async {
    final res = await http.patch(Uri.parse('$base/customers/visits/$id/accept'),
        headers: await _headers());
    return _handle(res);
  }

  // Customer counter-proposes a different slot
  static Future<Map<String, dynamic>> proposeVisit(
    String id, {
    required String newDate,
    required String newTime,
    String note = '',
  }) async {
    final res = await http.patch(
      Uri.parse('$base/customers/visits/$id/propose'),
      headers: await _headers(),
      body: jsonEncode({'newDate': newDate, 'newTime': newTime, 'note': note}),
    );
    return _handle(res);
  }

  // ── MESSAGE ACTIONS ──────────────────────────────────────
  static Future<Map<String, dynamic>> uploadChatAudio({
    required String chatId,
    required List<int> bytes,
    required String fileName,
    int duration = 0,
  }) async {
    final token = await getToken();
    final request = http.MultipartRequest(
        'POST', Uri.parse('$base/customers/chats/$chatId/audio'));
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    request.fields['duration'] = duration.toString();
    request.files.add(http.MultipartFile.fromBytes('audio', bytes,
        filename: fileName,
        contentType: fileName.toLowerCase().endsWith('.webm')
            ? MediaType('audio', 'webm')
            : MediaType('audio', 'mp4')));
    final streamed = await request.send();
    final res = await http.Response.fromStream(streamed);
    return _handle(res);
  }

  static Future<Map<String, dynamic>> uploadChatPhoto({
    required String chatId,
    required List<int> bytes,
    required String fileName,
  }) async {
    final token = await getToken();
    final request = http.MultipartRequest(
        'POST', Uri.parse('$base/customers/chats/$chatId/upload'));
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    final ext =
        fileName.contains('.') ? fileName.split('.').last.toLowerCase() : 'jpg';
    final mime = ext == 'png'
        ? 'image/png'
        : ext == 'webp'
            ? 'image/webp'
            : 'image/jpeg';
    request.files.add(http.MultipartFile.fromBytes('photo', bytes,
        filename: fileName, contentType: MediaType.parse(mime)));
    final streamed = await request.send();
    final res = await http.Response.fromStream(streamed);
    return _handle(res);
  }

  static Future<Map<String, dynamic>> editMessage({
    required String chatId,
    required String msgId,
    required String newText,
  }) async {
    final res = await http.patch(
      Uri.parse('$base/customers/chats/$chatId/messages/$msgId'),
      headers: await _headers(),
      body: jsonEncode({'text': newText}),
    );
    return _handle(res);
  }

  static Future<Map<String, dynamic>> deleteMessage({
    required String chatId,
    required String msgId,
    required String scope, // 'me' or 'everyone'
  }) async {
    final req = http.Request(
        'DELETE', Uri.parse('$base/customers/chats/$chatId/messages/$msgId'));
    req.headers.addAll(await _headers());
    req.body = jsonEncode({'scope': scope});
    final streamed = await req.send();
    final res = await http.Response.fromStream(streamed);
    return _handle(res);
  }

  // ── FAVOURITES ────────────────────────────────────────────
  static Future<Map<String, dynamic>> getFavourites() async {
    final res = await http.get(Uri.parse('$base/customers/favourites'),
        headers: await _headers());
    return _handle(res);
  }

  static Future<Map<String, dynamic>> getFavouriteIds() async {
    final res = await http.get(Uri.parse('$base/customers/favourites/ids'),
        headers: await _headers());
    return _handle(res);
  }

  static Future<Map<String, dynamic>> addFavourite(String plotId) async {
    final res = await http.post(Uri.parse('$base/customers/favourites/$plotId'),
        headers: await _headers());
    return _handle(res);
  }

  static Future<Map<String, dynamic>> removeFavourite(String plotId) async {
    final req =
        http.Request('DELETE', Uri.parse('$base/customers/favourites/$plotId'));
    req.headers.addAll(await _headers());
    final streamed = await req.send();
    final res = await http.Response.fromStream(streamed);
    return _handle(res);
  }

  static Future<Map<String, dynamic>> toggleFavourite(
      String plotId, bool currentlyFav) async {
    if (currentlyFav) return removeFavourite(plotId);
    return addFavourite(plotId);
  }
}
