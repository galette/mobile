import 'package:material_ui/material_ui.dart';

/// A titled card, with a line between its rows.
class Section extends StatelessWidget {
  const Section({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 4, bottom: 8),
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
          ),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, child) in children.indexed) ...[
                  if (i > 0) const Divider(height: 1),
                  // screen readers: a button does not extend to the other rows
                  Semantics(container: true, child: child),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A value and what it is.
class SectionValue extends StatelessWidget {
  const SectionValue({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: MergeSemantics(
        // a value too long to sit beside its label goes below
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 20,
          children: [
            Text(
              label,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 15,
                height: 1.45,
              ),
            ),
            Text(value, style: const TextStyle(fontSize: 16, height: 1.36)),
          ],
        ),
      ),
    );
  }
}
