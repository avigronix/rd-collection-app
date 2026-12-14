import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';

import 'package:get/get.dart';

import '../core/formatters.dart';
import '../core/config.dart';
import '../models/customer.dart';
import '../models/payment.dart';
import '../models/rd_account.dart';
import 'api_client.dart';
import 'background_sync.dart';
import 'api_service.dart';
import 'local_db.dart';

/// Server <=> phone. Hamesha pehle PUSH (phone ki baaki entries server ko), phir PULL (server ka naya data phone me).
/// Kab: app khule, app wapas saamne aaye, net wapas aaye, "Abhi sync karo", aur peeche har 15 min (background_sync.dart).
class SyncService extends GetxService with WidgetsBindingObserver {
  SyncService(this.api, this.db);

  final ApiService api;
  final LocalDb db;

  static const batchSize = 50; // ek push me kitni entries

  final busy = false.obs;
  final lastSync = Rxn<DateTime>();
  final changed = 0.obs; // badhta hai => screens phone ka data dobara padhein
  final pending = 0.obs; // outbox me kitni (badge)
  final failed = 0.obs; // jinme server ne galti batayi
  final lastError = RxnString(); // aakhri sync ki galti (jaise net nahi)

  Future<void>? _running;
  StreamSubscription<List<ConnectivityResult>>? _net;

  Future<SyncService> init() async {
    final t = await db.getMeta('last_sync');
    lastSync.value = t == null ? null : DateTime.tryParse(t);
    await refreshPending();
    return this;
  }

  /// Badge ki ginti dobara (entry save ke baad bhi bulao).
  Future<void> refreshPending() async {
    pending.value = await db.outboxCount();
    failed.value = await db.outboxErrorCount();
  }

  /// Ek hi sync ek waqt me (dobara bulaya to wahi chal raha wala). Galti => AppError.
  Future<void> syncNow() => _running ??= _sync().whenComplete(() => _running = null);

  /// Peeche chupchaap — galti dikhani nahi (badge par dikhti hai).
  Future<void> syncQuietly() async {
    try {
      await syncNow();
    } catch (_) {}
  }

  Future<void> _sync() async {
    busy.value = true;
    try {
      await _push();
      await _pull();
      lastError.value = null;
    } on AppError catch (e) {
      lastError.value = e.message;
      rethrow;
    } finally {
      await refreshPending();
      busy.value = false;
    }
  }

  // ---------------------------------------------------------------- apne-aap sync (app khula ho tab)

  /// Admin / vasuli wale ka ghar khulte hi (pehle frame ke baad): purana time padho, apne-aap sync chalu, abhi sync.
  /// (init dobara: logout/naye login ke baad purana "aakhri sync" time na dikhe)
  Future<void> startForHome() async {
    await init();
    startAuto();
    await BackgroundSync.start(); // app band ho tab bhi (phone par)
    await syncQuietly();
  }

  /// Net wapas aaye ya app saamne aaye => sync.
  void startAuto() {
    if (_net != null) return;
    WidgetsBinding.instance.addObserver(this);
    _net = Connectivity().onConnectivityChanged.listen((r) {
      if (r.any((x) => x != ConnectivityResult.none)) syncQuietly();
    });
  }

  void stopAuto() {
    _net?.cancel();
    _net = null;
    WidgetsBinding.instance.removeObserver(this);
  }

  @override
  void onClose() {
    stopAuto();
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) syncQuietly();
  }

  // ---------------------------------------------------------------- push (outbox => server)

  /// Saari baaki entries 50-50 karke. Server "ok" bole tabhi outbox se hatti hai; galti => outbox me hi (agli sync me dobara).
  /// Same client_id dobara jaye to server ek hi entry rakhta hai.
  Future<void> _push() async {
    final rows = await db.outboxPending();
    final lastReceipt = await db.getMeta('last_receipt_no');
    // Kuch baaki na ho tab bhi ek khaali push: server ko "aakhri sync" + "0 baaki" pata chale (admin ko dikhta hai).
    for (var i = 0; i == 0 || i < rows.length; i += batchSize) {
      final chunk = rows.sublist(i, min(i + batchSize, rows.length));
      final res = await api.syncPush({
        'device_now': DateTime.now().toUtc().toIso8601String(),
        'pending_count': rows.length - i,
        'last_receipt_no': lastReceipt,
        'items': [
          for (final r in chunk)
            {
              'client_id': r['client_id'],
              'type': r['type'],
              'data': r['item'],
              'device_time': (r['item'] as Map)['device_time'] ?? r['created_at'],
            },
        ],
      });
      final done = <String>[];
      for (final r in _list(res['results'])) {
        final id = r['client_id'].toString();
        if (r['ok'] == true) {
          done.add(id);
          await _markPaymentSynced(id, r['server_id']);
        } else {
          await db.outboxFailed(id, (r['error'] ?? '').toString());
        }
      }
      await db.outboxMarkDone(done);
    }
  }

  /// Phone ki "Sync baaki" entry ab server par hai (pull poora na ho tab bhi chip hat jaye).
  Future<void> _markPaymentSynced(String clientId, Object? serverId) async {
    final rows = await db.query('payments', where: 'client_id = ?', args: [clientId]);
    if (rows.isEmpty) return;
    final p = Payment.fromDb(rows.first);
    await db.insert('payments', Payment({...p.json, 'id': serverId}).toDb());
  }

  /// Outbox ki wo entries jinme server ne galti batayi (sync sheet).
  Future<List<Map<String, dynamic>>> failedItems() async =>
      (await db.outboxPending()).where((r) => r['last_error'] != null).toList();

  // ---------------------------------------------------------------- pull (server => phone)

  Future<void> _pull() async {
    final since = await db.getMeta('cursor');
    String? after;
    while (true) {
      final page = await api.syncPull(since: since, after: after);
      await _savePayments(_list(page['payments']));
      if (page['has_more'] == true) {
        after = page['next_after'] as String?;
        continue;
      }
      await _saveLastPage(page);
      break;
    }
    final now = DateTime.now().toUtc();
    lastSync.value = now;
    await db.setMeta('last_sync', now.toIso8601String());
    changed.value++;
  }

  Future<void> _savePayments(List<Map<String, dynamic>> rows) async {
    final gone = rows.where((p) => p['active'] == false).map((p) => p['client_id'].toString()).toList();
    await db.upsertMany('payments', [
      for (final p in rows)
        if (p['active'] != false) Payment.fromJson(p).toDb(),
    ]);
    for (final id in gone) {
      await db.delete('payments', where: 'client_id = ?', args: [id]);
    }
  }

  Future<void> _saveLastPage(Map<String, dynamic> page) async {
    for (final c in _list(page['customers'])) {
      await saveCustomer(c);
    }
    for (final a in _list(page['accounts'])) {
      await saveAccount(a);
    }
    await db.upsertMany('visits', [
      for (final v in _list(page['visits']))
        {
          'client_id': v['client_id'].toString(),
          'id': v['id'],
          'customer_id': v['customer_id'],
          'visit_on': v['visit_on'],
          'synced': 1,
          'json': jsonEncode(v),
        },
    ]);
    // jo customer ab is user ke nahi (ya hat gaye) => phone se hatao. Phone par bane (id minus) tab tak rakho
    // jab tak unka customer/khata outbox me hai (server par pahunchte hi server wala aa jata hai).
    final scope = (page['scope_customer_ids'] as List?)?.cast<int>();
    if (scope != null) {
      final keep = scope.isEmpty ? '-1' : scope.join(',');
      final waiting = (await db.outboxPending()).any((r) => r['type'] == 'customer' || r['type'] == 'account');
      final local = waiting ? ' AND customer_id >= 0' : '';
      for (final t in ['payments', 'rd_accounts', 'visits']) {
        await db.delete(t, where: 'customer_id NOT IN ($keep)$local');
      }
      if (!waiting) await db.delete('rd_accounts', where: 'id < 0'); // server ka khata aa gaya
      await db.delete('customers', where: 'id NOT IN ($keep)${waiting ? ' AND id >= 0' : ''}');
    }
    // "Statement baaki": customer => Online diya jo bank statement me abhi nahi aaya
    if (page['claims'] != null) await db.setMeta('claims', jsonEncode(page['claims']));
    // 3 mahine se purani (synced) entries phone se hatao — server par sab rehti hain
    final oldest = Fmt.apiDate(Fmt.todayIndia().subtract(const Duration(days: 92)));
    await db.delete('payments', where: 'synced = 1 AND received_on < ?', args: [oldest]);
    // offline message + hisaab ke liye
    if (page['templates'] != null) await db.setMeta('templates', jsonEncode(page['templates']));
    await db.setMeta('skip_sundays', '${page['skip_sundays'] == true}');
    await db.setMeta('cursor', page['cursor'] as String?);
  }

  /// Server se aaya customer phone me (hata hua => phone se bhi hatao). Detail ke accounts bhi.
  Future<void> saveCustomer(Map<String, dynamic> json) async {
    final c = Customer.fromJson(json);
    if (!c.active) {
      for (final t in ['payments', 'rd_accounts', 'visits']) {
        await db.delete(t, where: 'customer_id = ?', args: [c.id]);
      }
      await db.delete('customers', where: 'id = ?', args: [c.id]);
      return;
    }
    final accounts = json['accounts'] as List?;
    final row = Map<String, dynamic>.from(json)..remove('accounts');
    await db.insert('customers', Customer.fromJson(row).toDb());
    if (accounts != null) {
      final ids = <int>[];
      for (final a in accounts) {
        final acc = Map<String, dynamic>.from(a as Map);
        ids.add(acc['id'] as int);
        await saveAccount(acc);
      }
      // detail me jo account nahi aaya (closed) => phone se hatao
      await db.delete(
        'rd_accounts',
        where: 'customer_id = ? AND id NOT IN (${ids.isEmpty ? '-1' : ids.join(',')})',
        args: [c.id],
      );
    }
  }

  Future<void> saveAccount(Map<String, dynamic> json) async {
    final a = RdAccount.fromJson(json);
    if (!a.active) {
      await db.delete('rd_accounts', where: 'id = ?', args: [a.id]);
      return;
    }
    await db.insert('rd_accounts', a.toDb());
  }

  /// Phone ke data se customer dhoondho: naam, mobile, customer QR, khate ka purana QR ya PO no. (Nayi entry / statement jodna).
  Future<List<Customer>> searchCustomers(String q) async {
    final like = '%${q.trim()}%';
    final rows = await db.rawQuery('''
      SELECT DISTINCT c.json AS json, c.name AS name FROM customers c LEFT JOIN rd_accounts a ON a.customer_id = c.id
      WHERE c.name LIKE ? OR c.mobile LIKE ? OR c.json LIKE ? OR a.qr_code LIKE ? OR a.json LIKE ? OR a.json LIKE ?
      ORDER BY c.name COLLATE NOCASE LIMIT ?''',
        [like, like, q.trim().isEmpty ? like : '%"qr_code":"%${q.trim()}%', like,
          q.trim().isEmpty ? like : '%"po_account_no":"%${q.trim()}%',
          q.trim().isEmpty ? like : '%"holder_name":"%${q.trim()}%', Config.pageSize]);
    return [for (final r in rows) Customer.fromDb(r)];
  }

  static List<Map<String, dynamic>> _list(Object? v) =>
      (v as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
}
