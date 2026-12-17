import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_scope.dart';
import '../settings/settings.dart';
import '../ui/expressive.dart';
import '../ui/surfaces.dart';
import '../ui/theme.dart';

/// To-dos: your own list, kept on this device, and the to-dos of your
/// calendar feeds.
class TasksPage extends StatelessWidget {
  const TasksPage({super.key, required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context).settings;
    final tasks = settings.tasks;
    void save(List<TaskItem> next) => controller.update((s) => s.copyWith(tasks: next));
    final left = tasks.where((t) => !t.done).length;
    final done = tasks.length - left;

    final calendar = AppScope.of(context).calendar;
    // Open to-dos from the calendars count too.
    final header = ListenableBuilder(
      listenable: calendar,
      builder: (context, _) => _Header(
        left: left + calendar.data.tasks.where((t) => !t.done).length,
        done: done,
        onClearDone: done == 0 ? null : () => save([for (final t in tasks) if (!t.done) t]),
      ),
    );
    final list = RestPanel(
      radius: 40,
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
      child: Column(children: [
        _AddTask(onAdd: (title) => save([...tasks, TaskItem(title: title)])),
        const SizedBox(height: 8),
        Expanded(
          child: ListenableBuilder(
            listenable: AppScope.of(context).calendar,
            builder: (context, _) {
              final feed = AppScope.of(context).calendar.data.tasks.where((t) => !t.done).toList()
                ..sort((a, b) => (a.due ?? DateTime(9999)).compareTo(b.due ?? DateTime(9999)));
              if (tasks.isEmpty && feed.isEmpty) return const _Empty();
              return ListView(padding: EdgeInsets.zero, children: [
                for (final (i, t) in tasks.indexed)
                  _TaskRow(
                    key: ValueKey(('local', i, t.title)),
                    title: t.title,
                    done: t.done,
                    onToggle: () => save([...tasks]..[i] = TaskItem(title: t.title, done: !t.done)),
                    onDelete: () => save([...tasks]..removeAt(i)),
                  ),
                if (feed.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                    child: Text('From your calendars',
                        style: TextStyle(fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.primary)),
                  ),
                  for (final t in feed) _TaskRow(title: t.title, due: t.due),
                ],
              ]);
            },
          ),
        ),
      ]),
    );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 76),
        child: OrientationBuilder(
          builder: (context, o) => o == Orientation.landscape
              ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(flex: 2, child: header),
                  const SizedBox(width: 16),
                  Expanded(flex: 3, child: list),
                ])
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(height: 200, child: header),
                  const SizedBox(height: 16),
                  Expanded(child: list),
                ]),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.left, required this.done, required this.onClearDone});

  final int left;
  final int done;
  final VoidCallback? onClearDone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    return RestPanel(
      radius: 40,
      child: SizedBox.expand(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            ShapeBadge(
              shape: const WavyShape.clover(),
              size: 120,
              color: glass ? Colors.white.withValues(alpha: 0.9) : scheme.tertiaryContainer,
              child: Text('$left',
                  style: displayFont(weight: 800, size: 56, color: glass ? Colors.black : scheme.onTertiaryContainer)),
            ),
            const SizedBox(height: 16),
            Text('Tasks', style: displayFont(weight: 750, size: 52, color: scheme.onSurface)),
            Text(
              left == 0 && done == 0 ? 'Nothing to do' : '$left to do · $done done',
              style: TextStyle(fontSize: 20, color: scheme.onSurfaceVariant),
            ),
            if (onClearDone != null) ...[
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: onClearDone,
                icon: const Icon(Icons.done_all_rounded),
                label: const Text('Clear done'),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

class _AddTask extends StatefulWidget {
  const _AddTask({required this.onAdd});

  final ValueChanged<String> onAdd;

  @override
  State<_AddTask> createState() => _AddTaskState();
}

class _AddTaskState extends State<_AddTask> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _add() {
    final title = _text.text.trim();
    if (title.isEmpty) return;
    widget.onAdd(title);
    _text.clear();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(children: [
      Expanded(
        child: TextField(
          controller: _text,
          onSubmitted: (_) => _add(),
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            hintText: 'Add a task',
            filled: true,
            fillColor: scheme.onSurface.withValues(alpha: 0.06),
            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
          ),
        ),
      ),
      const SizedBox(width: 8),
      IconButton.filled(
        onPressed: _add,
        tooltip: 'Add task',
        icon: const Icon(Icons.add_rounded),
        style: IconButton.styleFrom(minimumSize: const Size(56, 56)),
      ),
    ]);
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({super.key, required this.title, this.done = false, this.due, this.onToggle, this.onDelete});

  final String title;
  final bool done;
  final DateTime? due;
  final VoidCallback? onToggle;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    final accent = glass ? Colors.white : scheme.primary;
    return ListTile(
      onTap: onToggle,
      leading: onToggle == null
          ? Icon(Icons.event_available_rounded, color: scheme.onSurfaceVariant)
          : AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? accent : Colors.transparent,
                border: Border.all(color: done ? accent : scheme.onSurfaceVariant, width: 2.5),
              ),
              child: done ? Icon(Icons.check_rounded, size: 18, color: glass ? Colors.black : scheme.onPrimary) : null,
            ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: done ? scheme.onSurfaceVariant : scheme.onSurface,
          decoration: done ? TextDecoration.lineThrough : null,
        ),
      ),
      subtitle: due == null ? null : Text('Due ${DateFormat('EEE d MMM').format(due!)}'),
      trailing: onDelete == null
          ? null
          : IconButton(onPressed: onDelete, tooltip: 'Delete', icon: const Icon(Icons.close_rounded)),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.checklist_rounded, size: 48, color: scheme.onSurfaceVariant),
        const SizedBox(height: 8),
        Text('Add a task above, or a calendar link in Settings',
            textAlign: TextAlign.center, style: TextStyle(color: scheme.onSurfaceVariant)),
      ]),
    );
  }
}
