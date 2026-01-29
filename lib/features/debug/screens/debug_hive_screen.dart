import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../services/debug_hive_service.dart';

/// Écran de debug pour visualiser le contenu des boxes Hive
/// Accessible uniquement en mode debug
class DebugHiveScreen extends StatelessWidget {
  const DebugHiveScreen({super.key});

  static const routeName = '/debug/hive';

  @override
  Widget build(BuildContext context) {
    // Vérification du mode debug
    assert(kDebugMode, 'Cet écran ne doit être accessible qu\'en mode debug');

    if (!kDebugMode) {
      return const Scaffold(
        body: Center(
          child: Text('Cet écran n\'est disponible qu\'en mode debug'),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Debug Hive Boxes'),
        backgroundColor: Colors.redAccent,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              // Force le rebuild du body
              _DebugHiveBodyState? state = context.findAncestorStateOfType<_DebugHiveBodyState>();
              state?.refresh();
            },
            tooltip: 'Rafraîchir',
          ),
          IconButton(
            icon: const Icon(Icons.folder_open),
            onPressed: () async {
              // Tenter d'ouvrir toutes les boxes connues
              for (final boxName in DebugHiveService.knownBoxNames) {
                try {
                  if (!Hive.isBoxOpen(boxName)) {
                    await Hive.openBox(boxName);
                    debugPrint('✅ Box $boxName ouverte depuis DebugScreen');
                  }
                } catch (e) {
                  debugPrint('❌ Impossible d\'ouvrir $boxName: $e');
                }
              }
              if (!context.mounted) return;
              _DebugHiveBodyState? state =
                  context.findAncestorStateOfType<_DebugHiveBodyState>();
              state?.refresh();
            },
            tooltip: 'Ouvrir toutes les boxes',
          ),
        ],
      ),
      body: const _DebugHiveBody(),
    );
  }
}

class _DebugHiveBody extends StatefulWidget {
  const _DebugHiveBody();

  @override
  State<_DebugHiveBody> createState() => _DebugHiveBodyState();
}

class _DebugHiveBodyState extends State<_DebugHiveBody> {
  final DebugHiveService _debugService = DebugHiveService.instance;

  void refresh() {
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final openedBoxes = _debugService.getOpenedBoxes();

    debugPrint('🐛 DebugHiveScreen: ${openedBoxes.length} boxes trouvées');

    if (openedBoxes.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.storage, size: 64, color: Colors.grey),
            const SizedBox(height: 16),
            const Text(
              'Aucune box Hive ouverte',
              style: TextStyle(fontSize: 18, color: Colors.grey),
            ),
            const SizedBox(height: 16),
            Text(
              'Boxes recherchées: ${DebugHiveService.knownBoxNames.join(", ")}',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: () {
                // Cette méthode sera appelée depuis _DebugHiveBodyState
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _DebugHiveBodyState? state = context.findAncestorStateOfType<_DebugHiveBodyState>();
                  state?.refresh();
                });
              },
              child: const Text('Rafraîchir'),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: openedBoxes.length,
      itemBuilder: (context, index) {
        final box = openedBoxes[index];
        return _HiveBoxCard(box: box);
      },
    );
  }
}

class _HiveBoxCard extends StatelessWidget {
  final Box box;

  const _HiveBoxCard({required this.box});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header de la box
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.blueGrey.shade50,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(12),
                topRight: Radius.circular(12),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        box.name,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${box.length} élément${box.length > 1 ? 's' : ''}',
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                // Bouton Clear (debug only)
                if (kDebugMode)
                  IconButton(
                    icon: const Icon(Icons.delete_forever, color: Colors.red),
                    onPressed: () => _showClearConfirmation(context),
                    tooltip: 'Vider la box',
                  ),
              ],
            ),
          ),

          // Contenu de la box
          ValueListenableBuilder<Box>(
            valueListenable: box.listenable(),
            builder: (context, box, child) {
              final boxInfo = DebugHiveService.instance.getBoxInfo(box);

              if (boxInfo.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(32),
                  alignment: Alignment.center,
                  child: Text(
                    'Box vide',
                    style: TextStyle(
                      color: Colors.grey.shade500,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                );
              }

              return ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: boxInfo.entries.length,
                itemBuilder: (context, index) {
                  final entry = boxInfo.entries[index];
                  return _HiveEntryTile(entry: entry);
                },
              );
            },
          ),
        ],
      ),
    );
  }

  void _showClearConfirmation(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmer la suppression'),
        content: Text(
          'Êtes-vous sûr de vouloir vider la box "${box.name}" ?\n\nCette action est irréversible.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(context).pop();
              try {
                await DebugHiveService.instance.clearBox(box.name);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Box "${box.name}" vidée avec succès'),
                      backgroundColor: Colors.green,
                    ),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Erreur: $e'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Vider'),
          ),
        ],
      ),
    );
  }
}

class _HiveEntryTile extends StatefulWidget {
  final HiveBoxEntry entry;

  const _HiveEntryTile({required this.entry});

  @override
  State<_HiveEntryTile> createState() => _HiveEntryTileState();
}

class _HiveEntryTileState extends State<_HiveEntryTile> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ListTile(
          dense: true,
          title: Text(
            'Clé: ${widget.entry.key}',
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
          subtitle: Text(
            widget.entry.value.toString(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: IconButton(
            icon: Icon(
              _isExpanded ? Icons.expand_less : Icons.expand_more,
            ),
            onPressed: () {
              setState(() {
                _isExpanded = !_isExpanded;
              });
            },
          ),
          onTap: () {
            setState(() {
              _isExpanded = !_isExpanded;
            });
          },
        ),
        if (_isExpanded)
          Container(
            padding: const EdgeInsets.all(16),
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SelectableText(
                widget.entry.jsonValue,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
