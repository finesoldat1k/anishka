/// Confirmed relation types returned by the Shikimori related-anime endpoint.
///
/// The [franchise] value is used only by the legacy franchise fallback. It is
/// deliberately visible in the UI so an inferred link is not presented as a
/// precise relationship.
enum AnimeRelationType {
  sequel('продолжение'),
  prequel('приквел'),
  sideStory('другая история'),
  parentStory('основная история'),
  alternativeVersion('альтернативная версия'),
  alternativeSetting('альтернативная вселенная'),
  summary('обобщение'),
  fullStory('полная история'),
  spinOff('спин-офф'),
  adaptation('адаптация'),
  character('история персонажа'),
  franchise('часть франшизы'),
  other('связанный релиз');

  const AnimeRelationType(this.label);

  final String label;

  /// Converts Shikimori's display value (for example, `Side Story`) into a
  /// stable application value. Unknown non-empty values remain confirmed
  /// relations and are shown as a generic related release.
  static AnimeRelationType? fromApi(String? value) {
    final normalized = value?.trim().toLowerCase().replaceAll(
      RegExp(r'[\s-]+'),
      '_',
    );
    if (normalized == null || normalized.isEmpty) return null;
    return switch (normalized) {
      'sequel' => sequel,
      'prequel' => prequel,
      'side_story' => sideStory,
      'parent_story' => parentStory,
      'alternative_version' => alternativeVersion,
      'alternative_setting' => alternativeSetting,
      'summary' => summary,
      'full_story' => fullStory,
      'spin_off' => spinOff,
      'adaptation' => adaptation,
      'character' => character,
      _ => other,
    };
  }
}
