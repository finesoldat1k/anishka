import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:material_ui/material_ui.dart';

enum HomeTab {
  airing('сейчас', AppIcons.playCircle),
  favorites('избранное', AppIcons.heart),
  watching('смотрю', AppIcons.eye),
  planned('в планах', AppIcons.bookmarkSimple),
  completed('просмотрено', AppIcons.checkCircle);

  const HomeTab(this.label, this.icon);

  final String label;
  final IconData icon;
}
