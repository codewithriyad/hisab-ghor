import 'package:flutter/material.dart';
import 'api.dart';
import 'lang.dart';
import 'models.dart';
import 'profile_photo.dart';
import 'responsive.dart';
import 'screens.dart' show snack;
import 'utils.dart';

/// দোকানদারের জমা অনুরোধের তালিকা — সব দোকানের অপেক্ষমাণ
/// অনুরোধ একসাথে (দোকানের নামসহ), অনুমোদন/বাতিল করা যায়।
/// অনুমোদন করলেই কাস্টমারের জমা এন্ট্রি তৈরি হয়।
class JomaRequestsScreen extends StatefulWidget {
  final ApiClient api;
  final AppUser me;
  const JomaRequestsScreen({super.key, required this.api, required this.me});
  @override
  State<JomaRequestsScreen> createState() => _JomaRequestsScreenState();
}

class _JomaRequestsScreenState extends State<JomaRequestsScreen> {
  List<JomaRequest> _requests = [];
  bool _loading = true;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final reqs = await widget.api.listJomaRequests();
      if (mounted) {
        setState(() {
          _requests = reqs;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _decide(JomaRequest r, bool approve) async {
    setState(() => _busyId = r.id);
    try {
      if (approve) {
        await widget.api.approveJomaRequest(r.id);
        if (mounted) snack(context, Lang.t('joma_req_approved_msg'));
      } else {
        await widget.api.rejectJomaRequest(r.id);
        if (mounted) snack(context, Lang.t('joma_req_rejected_msg'));
      }
      await _load();
    } catch (e) {
      if (mounted) snack(context, e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  void _showProof(JomaRequest r) {
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Image.network(
            widget.api.jomaProofUrl(r.id),
            headers: widget.api.imageHeaders,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Text(Lang.t('proof_load_failed')),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(Lang.t('close'), style: const TextStyle(fontSize: 16))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(Lang.t('joma_req_title'),
              maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: ResponsiveBody(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _requests.isEmpty
                ? Center(
                    child: Text(Lang.t('joma_req_none'),
                        style: const TextStyle(fontSize: 16)))
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _requests.length,
                    itemBuilder: (c, i) {
                      final r = _requests[i];
                      final busy = _busyId == r.id;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                Expanded(
                                  child: Text(
                                    '${r.customerName ?? ''} • ${taka(r.amount)}',
                                    style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Chip(
                                  label: Text(r.statusLabel,
                                      style: const TextStyle(fontSize: 14)),
                                  visualDensity: VisualDensity.compact,
                                ),
                              ]),
                              const SizedBox(height: 4),
                              Text(
                                '${r.methodLabel}'
                                '${r.shopName == null ? '' : ' • ${r.shopName}'}'
                                '${r.customerPhone == null ? '' : ' • ${r.customerPhone}'}'
                                '${r.trxId == null || r.trxId!.isEmpty ? '' : ' • TrxID: ${r.trxId}'}'
                                '${r.note.isEmpty ? '' : ' — ${r.note}'}',
                                style: const TextStyle(fontSize: 15),
                              ),
                              if (r.hasProof) ...[
                                const SizedBox(height: 8),
                                GestureDetector(
                                  onTap: () => _showProof(r),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.network(
                                      widget.api.jomaProofUrl(r.id),
                                      headers: widget.api.imageHeaders,
                                      width: 72,
                                      height: 72,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) =>
                                          const SizedBox.shrink(),
                                    ),
                                  ),
                                ),
                              ],
                              if (jomaRequestCanDecide(r.status)) ...[
                                const SizedBox(height: 10),
                                Row(children: [
                                  Expanded(
                                    child: FilledButton.icon(
                                      onPressed: busy
                                          ? null
                                          : () => _decide(r, true),
                                      icon: const Icon(Icons.check),
                                      label: Text(Lang.t('approve_btn'),
                                          style: const TextStyle(fontSize: 16)),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: busy
                                          ? null
                                          : () => _decide(r, false),
                                      icon: const Icon(Icons.close,
                                          color: Colors.red),
                                      label: Text(Lang.t('joma_req_reject'),
                                          style: const TextStyle(
                                              fontSize: 16, color: Colors.red)),
                                    ),
                                  ),
                                ]),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}

/// কর্মচারীদের তালিকা — দোকানদার অনুমোদন/বন্ধ/সরাতে পারেন।
/// কর্মচারী নিজে রেজিস্টার করে দোকান কোড দিয়ে; অনুমোদন না
/// পেলে লগইন করতে পারে না।
class EmployeesScreen extends StatefulWidget {
  final ApiClient api;
  final AppUser me;
  const EmployeesScreen({super.key, required this.api, required this.me});
  @override
  State<EmployeesScreen> createState() => _EmployeesScreenState();
}

class _EmployeesScreenState extends State<EmployeesScreen> {
  List<AppUser> _employees = [];
  Map<String, String> _shopNames = {};
  bool _loading = true;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final emps = await widget.api.listEmployees();
      Map<String, String> names = {};
      try {
        final shops = await widget.api.listShops();
        names = {for (final s in shops) s.id: s.name};
      } catch (_) {}
      if (mounted) {
        setState(() {
          _employees = emps;
          _shopNames = names;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _run(String id, Future<void> Function() fn) async {
    setState(() => _busyId = id);
    try {
      await fn();
      await _load();
    } catch (e) {
      if (mounted) snack(context, e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _remove(AppUser e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        title: Text(Lang.t('remove_btn'),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Text(
              Lang.t('employee_remove_confirm').replaceAll('{name}', e.name),
              style: const TextStyle(fontSize: 16)),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(Lang.t('cancel'), style: const TextStyle(fontSize: 16))),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(Lang.t('remove_btn'),
                  style: const TextStyle(fontSize: 16))),
        ],
      ),
    );
    if (ok != true) return;
    await _run(e.id, () => widget.api.deleteEmployee(e.id));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(Lang.t('employees_section'),
              maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: ResponsiveBody(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _employees.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(
                        child: Text(Lang.t('employees_none'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 16))),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _employees.length,
                    itemBuilder: (c, i) {
                      final e = _employees[i];
                      final busy = _busyId == e.id;
                      final status = !e.isApproved
                          ? Lang.t('employee_pending')
                          : e.isBlocked
                              ? Lang.t('employee_blocked')
                              : Lang.t('employee_active');
                      final shopName = _shopNames[e.shopId] ?? e.shopName ?? '';
                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                UserAvatar(
                                    api: widget.api,
                                    user: e,
                                    radius: 24,
                                    fontSize: 18),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(e.name,
                                          style: const TextStyle(
                                              fontSize: 17,
                                              fontWeight: FontWeight.bold),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis),
                                      Text(
                                        '${e.phone}${shopName.isEmpty ? '' : ' • $shopName'}',
                                        style: const TextStyle(fontSize: 14),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                Chip(
                                  label: Text(status,
                                      style: const TextStyle(fontSize: 14)),
                                  visualDensity: VisualDensity.compact,
                                ),
                              ]),
                              const SizedBox(height: 10),
                              Wrap(spacing: 8, runSpacing: 8, children: [
                                if (!e.isApproved)
                                  FilledButton.icon(
                                    onPressed: busy
                                        ? null
                                        : () => _run(e.id, () async {
                                              await widget.api
                                                  .approveEmployee(e.id, true);
                                              if (mounted) {
                                                snack(
                                                    context,
                                                    Lang.t('employee_approved_msg')
                                                        .replaceAll(
                                                            '{name}', e.name));
                                              }
                                            }),
                                    icon: const Icon(Icons.check),
                                    label: Text(Lang.t('approve_btn')),
                                  )
                                else
                                  OutlinedButton(
                                    onPressed: busy
                                        ? null
                                        : () => _run(
                                            e.id,
                                            () => widget.api
                                                .approveEmployee(e.id, false)),
                                    child: Text(Lang.t('unapprove_btn')),
                                  ),
                                OutlinedButton(
                                  onPressed: busy
                                      ? null
                                      : () => _run(
                                          e.id,
                                          () => widget.api.blockEmployee(
                                              e.id, !e.isBlocked)),
                                  child: Text(Lang.t(e.isBlocked
                                      ? 'unblock_btn'
                                      : 'block_btn')),
                                ),
                                OutlinedButton.icon(
                                  onPressed: busy ? null : () => _remove(e),
                                  icon: const Icon(Icons.delete,
                                      color: Colors.red),
                                  label: Text(Lang.t('remove_btn'),
                                      style:
                                          const TextStyle(color: Colors.red)),
                                ),
                              ]),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}
