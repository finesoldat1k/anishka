import 'package:anishka/data/models/anime_search_filters.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:material_ui/material_ui.dart';

class SearchFiltersDialog extends StatefulWidget {
  const SearchFiltersDialog({
    super.key,
    required this.filters,
    required this.loadGenres,
  });

  final AnimeSearchFilters filters;
  final Future<List<AnimeGenre>> Function() loadGenres;

  @override
  State<SearchFiltersDialog> createState() => _SearchFiltersDialogState();
}

class _SearchFiltersDialogState extends State<SearchFiltersDialog> {
  String? _kind;
  String? _status;
  int? _year;
  int? _minScore;
  int? _genreId;
  String _order = 'popularity';
  late Future<List<AnimeGenre>> _genres;

  @override
  void initState() {
    super.initState();
    _setFilters(widget.filters);
    _genres = widget.loadGenres();
  }

  void _setFilters(AnimeSearchFilters filters) {
    _kind = filters.kind;
    _status = filters.status;
    _year = filters.year;
    _minScore = filters.minScore;
    _genreId = filters.genreId;
    _order = filters.order;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final contentWidth = (constraints.maxWidth - 128).clamp(1.0, 520.0);
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final width = contentWidth >= 440 * scale
          ? (contentWidth - 16) / 2
          : contentWidth;
      return AlertDialog(
        title: const Text('фильтры поиска'),
        scrollable: true,
        content: SizedBox(
          width: contentWidth,
          child: Wrap(
            spacing: 16,
            runSpacing: 20,
            children: [
              SizedBox(
                width: width,
                child: _FilterSelect(
                  id: 'kind',
                  label: 'формат',
                  value: _kind ?? '',
                  options: const {
                    '': 'любой формат',
                    'tv': 'сериал',
                    'movie': 'фильм',
                    'ova': 'OVA',
                    'ona': 'ONA',
                    'special': 'спецвыпуск',
                    'tv_special': 'ТВ-спецвыпуск',
                    'music': 'клип',
                  },
                  onChanged: (value) =>
                      setState(() => _kind = value.isEmpty ? null : value),
                ),
              ),
              SizedBox(
                width: width,
                child: _FilterSelect(
                  id: 'status',
                  label: 'статус',
                  value: _status ?? '',
                  options: const {
                    '': 'любой статус',
                    'ongoing': 'выходит',
                    'released': 'вышло',
                    'anons': 'анонсировано',
                  },
                  onChanged: (value) =>
                      setState(() => _status = value.isEmpty ? null : value),
                ),
              ),
              SizedBox(
                width: width,
                child: _FilterSelect(
                  id: 'year',
                  label: 'год выхода',
                  value: _year ?? 0,
                  options: {
                    0: 'любой год',
                    for (
                      var year = DateTime.now().year + 1;
                      year >= 1900;
                      year--
                    )
                      year: '$year',
                  },
                  onChanged: (value) =>
                      setState(() => _year = value == 0 ? null : value),
                ),
              ),
              SizedBox(
                width: width,
                child: _FilterSelect(
                  id: 'score',
                  label: 'оценка от',
                  value: _minScore ?? 0,
                  options: {
                    0: 'любая оценка',
                    for (var score = 9; score >= 1; score--)
                      score: '$score и выше',
                  },
                  onChanged: (value) =>
                      setState(() => _minScore = value == 0 ? null : value),
                ),
              ),
              SizedBox(
                width: width,
                child: FutureBuilder<List<AnimeGenre>>(
                  future: _genres,
                  builder: (context, snapshot) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _FilterSelect(
                        id: 'genre',
                        label: 'жанр',
                        value: _genreId ?? 0,
                        options: {
                          0: snapshot.connectionState == ConnectionState.waiting
                              ? 'загружаем жанры…'
                              : 'все жанры',
                          if (_genreId case final int id) id: 'выбранный жанр',
                          for (final genre in snapshot.data ?? <AnimeGenre>[])
                            genre.id: genre.name,
                        },
                        onChanged: (value) => setState(
                          () => _genreId = value == 0 ? null : value,
                        ),
                      ),
                      if (snapshot.hasError)
                        TextButton(
                          key: const ValueKey('search-genres-retry'),
                          onPressed: () =>
                              setState(() => _genres = widget.loadGenres()),
                          child: const Text('загрузить жанры ещё раз'),
                        ),
                    ],
                  ),
                ),
              ),
              SizedBox(
                width: width,
                child: _FilterSelect(
                  id: 'order',
                  label: 'сортировка',
                  value: _order,
                  options: const {
                    'popularity': 'по популярности',
                    'ranked': 'по оценке',
                    'aired_on': 'по дате выхода',
                    'name': 'по названию',
                    'id_desc': 'сначала новые в каталоге',
                  },
                  onChanged: (value) => setState(() => _order = value),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            key: const ValueKey('search-filters-reset'),
            onPressed: () =>
                setState(() => _setFilters(const AnimeSearchFilters())),
            child: const Text('сбросить'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('отмена'),
          ),
          FilledButton(
            key: const ValueKey('search-filters-apply'),
            onPressed: () => Navigator.of(context).pop(
              AnimeSearchFilters(
                kind: _kind,
                status: _status,
                year: _year,
                minScore: _minScore,
                genreId: _genreId,
                order: _order,
              ),
            ),
            child: const Text('применить'),
          ),
        ],
      );
    },
  );
}

class _FilterSelect<T> extends StatelessWidget {
  const _FilterSelect({
    required this.id,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String id;
  final String label;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => InputDecorator(
    decoration: InputDecoration(labelText: label, isDense: true),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        key: ValueKey('search-filter-$id'),
        value: value,
        isExpanded: true,
        isDense: true,
        menuMaxHeight: 320,
        dropdownColor: AppColors.surfaceHigh,
        items: [
          for (final option in options.entries)
            DropdownMenuItem(
              value: option.key,
              child: Text(
                option.value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: (value) {
          if (value != null) onChanged(value);
        },
      ),
    ),
  );
}
