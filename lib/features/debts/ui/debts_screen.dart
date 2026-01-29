import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/services/connectivity_service.dart';
import '../../../core/services/session_service.dart';
import '../../../core/theme/app_theme.dart';
import '../models/debt.dart';
import '../services/debt_service.dart';
import 'debt_detail_screen.dart';

class DebtsScreen extends StatefulWidget {
  const DebtsScreen({super.key});

  @override
  State<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends State<DebtsScreen> {
  String _status = 'open';

  @override
  Widget build(BuildContext context) {
    final storeId = context.read<SessionService>().currentUserStoreId;
    final connectivity = context.read<ConnectivityService>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Dettes'),
        backgroundColor: AppTheme.emeraldGreen,
        foregroundColor: Colors.white,
      ),
      body: (storeId == null || storeId.isEmpty)
          ? const Center(child: Text('Magasin non défini'))
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(AppTheme.spacingM),
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'open', label: Text('Ouvertes')),
                      ButtonSegment(value: 'paid', label: Text('Payées')),
                      ButtonSegment(value: 'cancelled', label: Text('Annulées')),
                    ],
                    selected: {_status},
                    onSelectionChanged: (s) {
                      setState(() => _status = s.first);
                    },
                  ),
                ),
                Expanded(
                  child: connectivity.isOnline
                      ? _OnlineDebtsList(storeId: storeId, status: _status)
                      : _OfflineDebtsList(storeId: storeId, status: _status),
                ),
              ],
            ),
    );
  }
}

class _OnlineDebtsList extends StatelessWidget {
  final String storeId;
  final String status;

  const _OnlineDebtsList({required this.storeId, required this.status});

  @override
  Widget build(BuildContext context) {
    final debtService = context.read<DebtService>();

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: debtService.debtsStream(storeId: storeId, status: status),
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text('Erreur: ${snap.error}'));
        }
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final docs = snap.data?.docs ?? const [];
        final debts = docs
            .map((d) => Debt.fromFirestore(d.id, d.data()))
            .where((d) => d.status == status)
            .toList();

        if (debts.isEmpty) {
          return Center(
            child: Text(
              status == 'open'
                  ? 'Aucune dette ouverte'
                  : status == 'paid'
                      ? 'Aucune dette payée'
                      : 'Aucune dette annulée',
            ),
          );
        }

        return _DebtsList(debts: debts);
      },
    );
  }
}

class _OfflineDebtsList extends StatelessWidget {
  final String storeId;
  final String status;

  const _OfflineDebtsList({required this.storeId, required this.status});

  @override
  Widget build(BuildContext context) {
    final debtService = context.read<DebtService>();

    return FutureBuilder<List<Debt>>(
      future: debtService.getDebtsOffline(storeId: storeId, status: status),
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text('Erreur: ${snap.error}'));
        }
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final debts = (snap.data ?? const []).where((d) => d.status == status).toList();
        if (debts.isEmpty) {
          return Center(
            child: Text(
              status == 'open'
                  ? 'Aucune dette ouverte (offline)'
                  : 'Aucune dette payée (offline)',
            ),
          );
        }

        return _DebtsList(debts: debts);
      },
    );
  }
}

class _DebtsList extends StatelessWidget {
  final List<Debt> debts;

  const _DebtsList({required this.debts});

  String _formatCFA(double amount) {
    final formatted = amount.toStringAsFixed(0);
    final buffer = StringBuffer();
    final length = formatted.length;

    for (int i = 0; i < length; i++) {
      if (i > 0 && (length - i) % 3 == 0) {
        buffer.write(' ');
      }
      buffer.write(formatted[i]);
    }

    return '${buffer.toString()} CFA';
  }

  @override
  Widget build(BuildContext context) {
    // Re-use name resolution util via service private? Can't.
    // We'll do a lightweight one-shot lookup using Firestore for visible list.
    final ids = debts.map((d) => d.commercialId).toSet();

    return FutureBuilder<Map<String, String>>(
      future: _resolveNames(ids),
      builder: (context, namesSnap) {
        final names = namesSnap.data ?? const <String, String>{};

        return ListView.separated(
          padding: const EdgeInsets.all(AppTheme.spacingL),
          itemCount: debts.length,
          separatorBuilder: (_, __) => const SizedBox(height: AppTheme.spacingM),
          itemBuilder: (context, i) {
            final d = debts[i];
            final name = names[d.commercialId];
            final who = (name == null || name.isEmpty)
                ? d.commercialId
                : '$name (${d.commercialId})';

            return Card(
              child: ListTile(
                title: Text('${d.clientName} (${d.clientType})'),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => DebtDetailScreen(debt: d),
                    ),
                  );
                },
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 4),
                    Text('Montant: ${_formatCFA(d.totalAmount)}'),
                    Text('Commercial: $who'),
                    Text('Date: ${d.createdAt.toLocal()}'),
                    if (d.status == 'cancelled' &&
                        d.cancelReason != null &&
                        d.cancelReason!.trim().isNotEmpty)
                      Text('Raison: ${d.cancelReason}'),
                    if (!d.isSynced)
                      const Text(
                        'Non synchronisée',
                        style: TextStyle(color: Colors.orange),
                      ),
                  ],
                ),
                trailing: d.status == 'open'
                    ? PopupMenuButton<String>(
                        onSelected: (v) async {
                          final messenger = ScaffoldMessenger.of(context);
                          final debtService = context.read<DebtService>();
                          if (v == 'paid') {
                            try {
                              await debtService.markDebtAsPaid(debtId: d.id);
                              if (!context.mounted) return;
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text('Dette marquée payée'),
                                ),
                              );
                            } catch (e) {
                              if (!context.mounted) return;
                              messenger.showSnackBar(
                                SnackBar(content: Text('Erreur: $e')),
                              );
                            }
                          }

                          if (v == 'cancelled') {
                            final reasonCtrl = TextEditingController();
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text('Annuler la dette'),
                                content: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Text(
                                      'Confirmer l\'annulation de cette dette ?\nVeuillez indiquer la raison.',
                                    ),
                                    const SizedBox(height: 12),
                                    TextField(
                                      controller: reasonCtrl,
                                      decoration: const InputDecoration(
                                        labelText: 'Raison',
                                      ),
                                    ),
                                  ],
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.of(ctx).pop(false),
                                    child: const Text('Non'),
                                  ),
                                  ElevatedButton(
                                    onPressed: () {
                                      if (reasonCtrl.text.trim().isEmpty) return;
                                      Navigator.of(ctx).pop(true);
                                    },
                                    child: const Text('Oui, annuler'),
                                  ),
                                ],
                              ),
                            );

                            if (ok != true) return;

                            try {
                              await debtService.markDebtAsCancelled(
                                debtId: d.id,
                                cancelReason: reasonCtrl.text,
                              );
                              if (!context.mounted) return;
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text('Dette annulée'),
                                ),
                              );
                            } catch (e) {
                              if (!context.mounted) return;
                              messenger.showSnackBar(
                                SnackBar(content: Text('Erreur: $e')),
                              );
                            }
                          }
                        },
                        itemBuilder: (ctx) => const [
                          PopupMenuItem(
                            value: 'paid',
                            child: Text('Marquer payée'),
                          ),
                          PopupMenuItem(
                            value: 'cancelled',
                            child: Text('Annuler'),
                          ),
                        ],
                      )
                    : null,
              ),
            );
          },
        );
      },
    );
  }

  Future<Map<String, String>> _resolveNames(Set<String> ids) async {
    final clean = ids.where((e) => e.isNotEmpty).toList();
    if (clean.isEmpty) return <String, String>{};

    final FirebaseFirestore firestore = FirebaseFirestore.instance;
    final Map<String, String> result = {};

    for (int i = 0; i < clean.length; i += 10) {
      final chunk = clean.sublist(i, (i + 10 > clean.length) ? clean.length : i + 10);
      final snap = await firestore
          .collection('users')
          .where(FieldPath.documentId, whereIn: chunk)
          .get();

      for (final doc in snap.docs) {
        final data = doc.data();
        final name = (data['name'] ?? '').toString().trim();
        if (name.isNotEmpty) {
          result[doc.id] = name;
        }
      }
    }

    return result;
  }
}
