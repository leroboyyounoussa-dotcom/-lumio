import 'package:supabase_flutter/supabase_flutter.dart';

class CallRepository {
  final SupabaseClient _c = Supabase.instance.client;

  String get myId => _c.auth.currentUser!.id;

  /// Leve une erreur claire si le serveur d'appels (LiveKit) n'est pas configure.
  Future<void> ensureConfigured() async {
    await _c.functions.invoke('call-token', body: {'check': true});
  }

  Future<Map<String, dynamic>> start(String calleeId, String kind) async {
    final r = await _c
        .rpc('start_call', params: {'p_callee': calleeId, 'p_kind': kind});
    return Map<String, dynamic>.from(r as Map);
  }

  Future<void> answer(String id) async {
    await _c.rpc('answer_call', params: {'p_id': id});
  }

  Future<void> decline(String id) async {
    await _c.rpc('decline_call', params: {'p_id': id});
  }

  Future<void> cancel(String id, {bool missed = false}) async {
    await _c.rpc('cancel_call', params: {'p_id': id, 'p_missed': missed});
  }

  Future<void> end(String id) async {
    await _c.rpc('end_call', params: {'p_id': id});
  }

  Future<({String url, String token})> token(String callId) async {
    final res =
        await _c.functions.invoke('call-token', body: {'call_id': callId});
    final data = Map<String, dynamic>.from(res.data as Map);
    return (url: data['url'] as String, token: data['token'] as String);
  }

  Stream<List<Map<String, dynamic>>> watch(String id) {
    return _c.from('calls').stream(primaryKey: ['id']).eq('id', id);
  }

  /// Appel entrant en cours de sonnerie (s'il y en a un).
  Future<Map<String, dynamic>?> ringingForMe() async {
    final row = await _c
        .from('calls')
        .select()
        .eq('callee_id', myId)
        .eq('status', 'ringing')
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    return row;
  }
}
