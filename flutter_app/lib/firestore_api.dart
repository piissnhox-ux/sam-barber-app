import 'dart:convert';
import 'dart:io';

class FirestoreApi {
  static const String _base =
      'https://firestore.googleapis.com/v1/projects/sam-barber-shop-ca/databases/(default)/documents';

  static dynamic _fromVal(Map<String, dynamic>? v) {
    if (v == null) return null;
    if (v.containsKey('stringValue')) return v['stringValue'];
    if (v.containsKey('integerValue')) return int.tryParse(v['integerValue'].toString()) ?? 0;
    if (v.containsKey('doubleValue')) return (v['doubleValue'] as num).toDouble();
    if (v.containsKey('booleanValue')) return v['booleanValue'] == true;
    if (v.containsKey('timestampValue')) return v['timestampValue'];
    if (v.containsKey('arrayValue')) {
      final vals = (v['arrayValue']?['values'] as List<dynamic>?) ?? const [];
      return vals.map((e) => _fromVal(e as Map<String, dynamic>)).toList();
    }
    if (v.containsKey('mapValue')) {
      final fields = (v['mapValue']?['fields'] as Map<String, dynamic>?) ?? const {};
      return fields.map((k, val) => MapEntry(k, _fromVal(val as Map<String, dynamic>)));
    }
    return null;
  }

  static Map<String, dynamic> _toVal(dynamic val) {
    if (val == null) return {'nullValue': null};
    if (val is bool) return {'booleanValue': val};
    if (val is int) return {'integerValue': val.toString()};
    if (val is double) return {'doubleValue': val};
    if (val is String) return {'stringValue': val};
    if (val is List) {
      return {
        'arrayValue': {'values': val.map(_toVal).toList()}
      };
    }
    if (val is Map) {
      return {
        'mapValue': {
          'fields': val.map((k, v) => MapEntry(k.toString(), _toVal(v)))
        }
      };
    }
    return {'stringValue': val.toString()};
  }

  static Map<String, dynamic> _docToMap(Map<String, dynamic> doc) {
    final name = (doc['name'] as String?) ?? '';
    final id = name.split('/').last;
    final fields = (doc['fields'] as Map<String, dynamic>?) ?? const {};
    final out = <String, dynamic>{};
    for (final e in fields.entries) {
      out[e.key] = _fromVal(e.value as Map<String, dynamic>);
    }
    out['id'] ??= id;
    return out;
  }

  static Future<List<Map<String, dynamic>>> fetchAppointments() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.getUrl(Uri.parse('$_base/appointments?pageSize=200'));
      final res = await req.close();
      if (res.statusCode != 200) return [];
      final body = await res.transform(utf8.decoder).join();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final docs = (json['documents'] as List<dynamic>?) ?? const [];
      final list = docs.map((d) => _docToMap(d as Map<String, dynamic>)).toList();
      list.sort((a, b) {
        final ca = (a['createdAt'] is num) ? (a['createdAt'] as num).toInt() : 0;
        final cb = (b['createdAt'] is num) ? (b['createdAt'] as num).toInt() : 0;
        return cb.compareTo(ca);
      });
      return list;
    } finally {
      client.close();
    }
  }

  static Future<bool> upsertAppointment(String id, Map<String, dynamic> data) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.patchUrl(Uri.parse('$_base/appointments/$id'));
      req.headers.contentType = ContentType.json;
      final fields = data.map((k, v) => MapEntry(k, _toVal(v)));
      req.write(jsonEncode({'fields': fields}));
      final res = await req.close();
      await res.drain();
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (_) {
      return false;
    } finally {
      client.close();
    }
  }

  static Future<bool> patchAppointmentFields(String id, Map<String, dynamic> updates) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final masks = updates.keys.map((k) => 'updateMask.fieldPaths=${Uri.encodeQueryComponent(k)}').join('&');
      final req = await client.patchUrl(Uri.parse('$_base/appointments/$id?$masks'));
      req.headers.contentType = ContentType.json;
      final fields = updates.map((k, v) => MapEntry(k, _toVal(v)));
      req.write(jsonEncode({'fields': fields}));
      final res = await req.close();
      await res.drain();
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (_) {
      return false;
    } finally {
      client.close();
    }
  }

  static Future<bool> deleteAppointment(String id) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.deleteUrl(Uri.parse('$_base/appointments/$id'));
      final res = await req.close();
      await res.drain();
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (_) {
      return false;
    } finally {
      client.close();
    }
  }

  static Future<Map<String, dynamic>?> fetchShopConfig() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.getUrl(Uri.parse('$_base/shop_config/main'));
      final res = await req.close();
      if (res.statusCode != 200) return null;
      final body = await res.transform(utf8.decoder).join();
      final doc = jsonDecode(body) as Map<String, dynamic>;
      return _docToMap(doc);
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }

  static Future<bool> saveShopConfig(Map<String, dynamic> cfg) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.patchUrl(Uri.parse('$_base/shop_config/main'));
      req.headers.contentType = ContentType.json;
      final fields = cfg.map((k, v) => MapEntry(k, _toVal(v)));
      req.write(jsonEncode({'fields': fields}));
      final res = await req.close();
      await res.drain();
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (_) {
      return false;
    } finally {
      client.close();
    }
  }

  static Future<bool> saveFcmToken(String token, String platform) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final enc = Uri.encodeComponent(token);
      final req = await client.patchUrl(Uri.parse('$_base/fcm_tokens/$enc'));
      req.headers.contentType = ContentType.json;
      final fields = {
        'token': _toVal(token),
        'platform': _toVal(platform),
        'updatedAt': _toVal(DateTime.now().millisecondsSinceEpoch),
      };
      req.write(jsonEncode({'fields': fields}));
      final res = await req.close();
      await res.drain();
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (_) {
      return false;
    } finally {
      client.close();
    }
  }

  static Future<Map<String, int>> fetchCustomerCancelStreaks() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.getUrl(Uri.parse('$_base/customer_stats?pageSize=500'));
      final res = await req.close();
      if (res.statusCode != 200) return {};
      final body = await res.transform(utf8.decoder).join();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final docs = (json['documents'] as List?) ?? [];
      final out = <String, int>{};
      for (final d in docs) {
        final m = _docToMap(d as Map<String, dynamic>);
        final id = (m['id'] ?? '').toString();
        final streak = (m['cancelStreak'] as num?)?.toInt() ?? 0;
        if (id.isNotEmpty) out[id] = streak;
      }
      return out;
    } catch (_) {
      return {};
    } finally {
      client.close();
    }
  }

  static Future<bool> saveCustomerCancelStreak(String phoneKey, int cancelStreak, {String lastName = ''}) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final enc = Uri.encodeComponent(phoneKey);
      final req = await client.patchUrl(Uri.parse('$_base/customer_stats/$enc'));
      req.headers.contentType = ContentType.json;
      final fields = <String, dynamic>{
        'phone': _toVal(phoneKey),
        'cancelStreak': _toVal(cancelStreak < 0 ? 0 : cancelStreak),
        'updatedAt': _toVal(DateTime.now().millisecondsSinceEpoch),
      };
      if (lastName.trim().isNotEmpty) {
        fields['lastName'] = _toVal(lastName.trim());
      }
      req.write(jsonEncode({'fields': fields}));
      final res = await req.close();
      await res.drain();
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (_) {
      return false;
    } finally {
      client.close();
    }
  }
}
