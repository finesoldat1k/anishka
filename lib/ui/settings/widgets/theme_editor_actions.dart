import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:material_ui/material_ui.dart';

class ThemeEditorActions extends StatelessWidget {
  const ThemeEditorActions({
    super.key,
    required this.error,
    required this.saving,
    required this.canSave,
    required this.onCancel,
    required this.onSave,
  });

  final String? error;
  final bool saving;
  final bool canSave;
  final VoidCallback onCancel;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  error!,
                  key: const ValueKey('theme-validation-error'),
                  style: TextStyle(color: AppColors.danger, fontSize: 12),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              TextButton(
                onPressed: saving ? null : onCancel,
                child: const Text('отмена'),
              ),
              FilledButton.icon(
                key: const ValueKey('save-theme-button'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.text,
                  foregroundColor: AppColors.background,
                ),
                onPressed: saving || !canSave ? null : onSave,
                icon: saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const AppIcon(AppIcons.check, size: 18),
                label: const Text('сохранить и применить'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
