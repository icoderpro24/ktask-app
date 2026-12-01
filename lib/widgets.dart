import 'package:flutter/material.dart';
import 'api.dart';

/// Full-screen error / retry state for list screens. When the failure is a
/// connectivity problem (ApiException.offline) it shows a friendly "No internet"
/// state with a wifi icon and a "Connect & Retry" button — never a raw error
/// code. For other errors it still shows the message so real problems surface.
Widget errorView(Object? error, Future<void> Function() retry) {
  final offline = error is ApiException && error.offline;
  final icon = offline ? Icons.wifi_off_rounded : Icons.cloud_off;
  final title = offline ? 'No internet connection' : 'Something went wrong';
  final sub = offline
      ? 'Please check your internet connection and try again.'
      : (error?.toString().trim().isNotEmpty == true
          ? error.toString()
          : 'Could not load. Please try again.');
  return ListView(
    children: [
      const SizedBox(height: 110),
      Icon(icon, size: 58, color: const Color(0xFF94A3B8)),
      const SizedBox(height: 14),
      Center(
        child: Text(title,
            style: const TextStyle(
                fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF334155))),
      ),
      const SizedBox(height: 6),
      Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 36),
          child: Text(sub,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.black54, fontSize: 13)),
        ),
      ),
      const SizedBox(height: 18),
      Center(
        child: FilledButton.icon(
          onPressed: retry,
          icon: const Icon(Icons.refresh),
          label: Text(offline ? 'Connect & Retry' : 'Retry'),
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2563EB)),
        ),
      ),
    ],
  );
}

/// Centers content and caps width on wide/foldable/tablet screens.
class Responsive extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const Responsive({super.key, required this.child, this.maxWidth = 640});
  @override
  Widget build(BuildContext context) =>
      Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child));
}

/// A searchable picker bottom sheet. `items` = [{id, name, ...}].
/// Returns the selected item map, or null if cancelled.
Future<Map<String, dynamic>?> showSearchPicker(
  BuildContext context, {
  required String title,
  required List<Map<String, dynamic>> items,
  // When provided, each row shows a ⭐ toggle. The callback persists the change
  // (returns the new is_favorite: 1/0). Items with is_favorite==1 sort to the top.
  Future<int> Function(Map<String, dynamic> item)? onToggleFavorite,
}) {
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (ctx) {
      final controller = TextEditingController();
      List<Map<String, dynamic>> filtered = List.of(items);
      return StatefulBuilder(builder: (ctx, setSheet) {
        final h = MediaQuery.of(ctx).size.height * 0.75;
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: SizedBox(
            height: h,
            child: Column(children: [
              const SizedBox(height: 10),
              Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.black12, borderRadius: BorderRadius.circular(4))),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: controller,
                  autofocus: true,
                  decoration: const InputDecoration(hintText: 'Search…', prefixIcon: Icon(Icons.search)),
                  onChanged: (q) {
                    final s = q.toLowerCase().trim();
                    setSheet(() {
                      filtered = s.isEmpty
                          ? List.of(items)
                          : items.where((e) => (e['name']?.toString().toLowerCase() ?? '').contains(s)).toList();
                    });
                  },
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(child: Text('No results', style: TextStyle(color: Colors.black45)))
                    : ListView.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final e = filtered[i];
                          final dept = e['department']?.toString();
                          final fav = (int.tryParse((e['is_favorite'] ?? 0).toString()) ?? 0) == 1;
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: const Color(0xFFE0EDFF),
                              child: Text((e['name']?.toString() ?? '?').characters.first.toUpperCase(),
                                  style: const TextStyle(color: Color(0xFF2563EB), fontWeight: FontWeight.bold)),
                            ),
                            title: Text(e['name']?.toString() ?? ''),
                            subtitle: (dept != null && dept.isNotEmpty) ? Text(dept) : null,
                            trailing: onToggleFavorite == null
                                ? null
                                : IconButton(
                                    icon: Icon(fav ? Icons.star : Icons.star_border,
                                        color: fav ? const Color(0xFFF59E0B) : Colors.black26),
                                    tooltip: fav ? 'Remove from favourites' : 'Add to favourites',
                                    onPressed: () async {
                                      try {
                                        final ns = await onToggleFavorite(e);
                                        setSheet(() {
                                          e['is_favorite'] = ns;
                                          // keep the source list in sync + re-sort favourites first
                                          for (final it in items) { if (it['id'] == e['id']) it['is_favorite'] = ns; }
                                          items.sort((a, b) {
                                            final fa = (int.tryParse((a['is_favorite'] ?? 0).toString()) ?? 0);
                                            final fb = (int.tryParse((b['is_favorite'] ?? 0).toString()) ?? 0);
                                            if (fa != fb) return fb - fa;
                                            return (a['name']?.toString() ?? '').toLowerCase().compareTo((b['name']?.toString() ?? '').toLowerCase());
                                          });
                                          final s = controller.text.toLowerCase().trim();
                                          filtered = s.isEmpty ? List.of(items)
                                              : items.where((x) => (x['name']?.toString().toLowerCase() ?? '').contains(s)).toList();
                                        });
                                      } catch (_) {}
                                    },
                                  ),
                            onTap: () => Navigator.pop(ctx, e),
                          );
                        },
                      ),
              ),
            ]),
          ),
        );
      });
    },
  );
}
