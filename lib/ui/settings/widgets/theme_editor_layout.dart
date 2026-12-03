import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:material_ui/material_ui.dart';

/// Places the form and preview side by side or in one scrollable column.
class ThemeEditorLayout extends StatelessWidget {
  const ThemeEditorLayout({
    super.key,
    required this.editor,
    required this.preview,
    required this.formScroll,
    required this.previewScroll,
  });

  final Widget editor;
  final Widget preview;
  final ScrollController formScroll;
  final ScrollController previewScroll;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide =
          constraints.maxWidth >=
          940 * (MediaQuery.textScalerOf(context).scale(14) / 14);
      return Padding(
        padding: EdgeInsets.fromLTRB(wide ? 28 : 16, 16, wide ? 28 : 16, 0),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1140),
            child: wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          controller: formScroll,
                          padding: const EdgeInsets.only(bottom: 24),
                          child: editor,
                        ),
                      ),
                      const SizedBox(width: 28),
                      SizedBox(
                        width: (constraints.maxWidth * .36).clamp(320, 420),
                        child: SingleChildScrollView(
                          controller: previewScroll,
                          padding: const EdgeInsets.only(bottom: 24),
                          child: preview,
                        ),
                      ),
                    ],
                  )
                : SingleChildScrollView(
                    controller: formScroll,
                    padding: const EdgeInsets.only(bottom: 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ExpansionTile(
                          tilePadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                          ),
                          childrenPadding: const EdgeInsets.only(bottom: 16),
                          shape: const Border(),
                          collapsedShape: const Border(),
                          leading: const AppIcon(AppIcons.eye, size: 20),
                          title: const Text('предпросмотр темы'),
                          subtitle: Text(
                            'текст, карточки и акценты',
                            style: preferenceHintStyle,
                          ),
                          children: [preview],
                        ),
                        const SizedBox(height: 16),
                        editor,
                      ],
                    ),
                  ),
          ),
        ),
      );
    },
  );
}
