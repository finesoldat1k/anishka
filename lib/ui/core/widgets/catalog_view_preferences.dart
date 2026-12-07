import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/core/widgets/preference_choices.dart';
import 'package:material_ui/material_ui.dart';

/// Catalog controls shared by settings and the setup draft.
class CatalogViewPreferences extends StatelessWidget {
  const CatalogViewPreferences({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final AnimeViewMode value;
  final ValueChanged<AnimeViewMode> onChanged;

  @override
  Widget build(BuildContext context) => PreferenceCard(
    title: 'вид каталога',
    subtitle: 'единый вид для каталога, библиотеки и поиска',
    icon: AppIcons.squaresFour,
    child: PreferenceChoices<AnimeViewMode>(
      value: value,
      options: const [
        PreferenceOption(
          key: ValueKey('catalog-view-grid'),
          value: AnimeViewMode.grid,
          title: 'сетка',
          subtitle: 'крупные постеры и акцент на обложках',
          icon: AppIcons.squaresFour,
        ),
        PreferenceOption(
          key: ValueKey('catalog-view-list'),
          value: AnimeViewMode.list,
          title: 'список',
          subtitle: 'больше информации о каждом тайтле',
          icon: AppIcons.list,
        ),
      ],
      onChanged: onChanged,
    ),
  );
}
