import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../state/list_query.dart';
import '../../state/list_tools.dart';
import '../design/aether_theme.dart';

/// Durum süzgeci seçeneği (rozetli sayaçla).
class ListFilterOption {
  const ListFilterOption(this.id, this.label, [this.count = 0]);
  final String id;
  final String label;
  final int count;
}

/// Süzgeç çipleri + arama + sıralama + kayıtlı görünümler (Task/Agent/Workflow
/// ortak başlığı). Durum [ListToolsController]'da tutulur.
class AetherListHeader extends StatefulWidget {
  const AetherListHeader({
    super.key,
    required this.tools,
    required this.filters,
    this.searchHint = 'Ara',
  });

  final ListToolsController tools;
  final List<ListFilterOption> filters;
  final String searchHint;

  @override
  State<AetherListHeader> createState() => _AetherListHeaderState();
}

class _AetherListHeaderState extends State<AetherListHeader> {
  late final TextEditingController _text =
      TextEditingController(text: widget.tools.query.text);

  @override
  void initState() {
    super.initState();
    widget.tools.addListener(_sync);
  }

  /// Kayıtlı görünüm uygulanınca arama kutusu da güncellensin.
  void _sync() {
    final q = widget.tools.query.text;
    if (_text.text != q) _text.text = q;
  }

  @override
  void dispose() {
    widget.tools.removeListener(_sync);
    _text.dispose();
    super.dispose();
  }

  String _filterLabel(String id) {
    for (final f in widget.filters) {
      if (f.id == id) return f.label;
    }
    return id;
  }

  Future<void> _saveDialog() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _SaveViewDialog(),
    );
    if (name != null && name.trim().isNotEmpty) {
      await widget.tools.saveCurrent(name.trim());
    }
  }

  Future<void> _viewsSheet() => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => ListenableBuilder(
          listenable: widget.tools,
          builder: (ctx, _) {
            final views = widget.tools.views;
            return SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: const Icon(Icons.bookmark_add_outlined),
                    title: Text(context.l10n.saveCurrentView),
                    onTap: () {
                      Navigator.pop(ctx);
                      _saveDialog();
                    },
                  ),
                  if (views.isEmpty)
                    Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(context.l10n.noSavedViews),
                    ),
                  for (final v in views)
                    ListTile(
                      leading: Icon(
                        widget.tools.activeViewName == v.name
                            ? Icons.bookmark
                            : Icons.bookmark_border,
                      ),
                      title: Text(v.name),
                      subtitle: Text(_describe(v.query)),
                      trailing: IconButton(
                        tooltip: context.l10n.delete,
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => widget.tools.deleteView(v.name),
                      ),
                      onTap: () {
                        widget.tools.applyView(v);
                        Navigator.pop(ctx);
                      },
                    ),
                ],
              ),
            );
          },
        ),
      );

  String _describe(ListQuery q) => [
        _filterLabel(q.filter),
        if (q.text.trim().isNotEmpty) '"${q.text.trim()}"',
        q.sort.label,
      ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    return ListenableBuilder(
      listenable: widget.tools,
      builder: (context, _) {
        final q = widget.tools.query;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                children: [
                  for (final f in widget.filters)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        selected: f.id == q.filter,
                        showCheckmark: false,
                        selectedColor: t.accent,
                        backgroundColor: t.elevated,
                        side: BorderSide(
                            color: f.id == q.filter ? t.accent : t.border),
                        label: Text(
                          f.count > 0 ? '${f.label} (${f.count})' : f.label,
                          style: AetherTypography.uiCaption.copyWith(
                            color: f.id == q.filter
                                ? t.onAccent
                                : t.textSecondary,
                          ),
                        ),
                        onSelected: (_) => widget.tools.setFilter(f.id),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _text,
                      onChanged: widget.tools.setText,
                      decoration: InputDecoration(
                        hintText: widget.searchHint,
                        prefixIcon: Icon(Icons.search,
                            size: 18, color: t.textTertiary),
                        suffixIcon: q.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: context.l10n.clearSearch,
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () {
                                  _text.clear();
                                  widget.tools.setText('');
                                },
                              ),
                        isDense: true,
                      ),
                    ),
                  ),
                  PopupMenuButton<ListSort>(
                    tooltip: context.l10n.sortBy(q.sort.label),
                    icon: const Icon(Icons.sort),
                    initialValue: q.sort,
                    onSelected: widget.tools.setSort,
                    itemBuilder: (_) => [
                      for (final s in ListSort.values)
                        PopupMenuItem(value: s, child: Text(s.label)),
                    ],
                  ),
                  IconButton(
                    tooltip: context.l10n.savedViews,
                    icon: Icon(widget.tools.activeViewName != null
                        ? Icons.bookmark
                        : Icons.bookmarks_outlined),
                    onPressed: _viewsSheet,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Görünüm adı diyaloğu. Denetleyiciyi kendisi yönetir: kapanış animasyonu
/// sürerken TextField hâlâ ağaçta olduğundan, denetleyici ancak diyalog
/// ağaçtan çıkınca (State.dispose) atılmalıdır.
class _SaveViewDialog extends StatefulWidget {
  const _SaveViewDialog();

  @override
  State<_SaveViewDialog> createState() => _SaveViewDialogState();
}

class _SaveViewDialogState extends State<_SaveViewDialog> {
  final _ctl = TextEditingController();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(context.l10n.saveView),
        content: TextField(
          controller: _ctl,
          autofocus: true,
          decoration: InputDecoration(labelText: context.l10n.viewName),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.l10n.cancel)),
          FilledButton(
              onPressed: () => Navigator.pop(context, _ctl.text),
              child: Text(context.l10n.save)),
        ],
      );
}
