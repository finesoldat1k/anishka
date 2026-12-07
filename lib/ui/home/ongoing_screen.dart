import 'dart:async';

import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/core/widgets/app_page.dart';
import 'package:anishka/ui/core/widgets/catalog_search_field.dart';
import 'package:anishka/ui/core/widgets/catalog_search_header.dart';
import 'package:anishka/ui/home/view_models/ongoing_view_model.dart';
import 'package:anishka/ui/home/widgets/ongoing_view.dart';
import 'package:anishka/utils/layout.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// The complete, paginated airing collection reached from the home selection.
class OngoingScreen extends StatefulWidget {
  const OngoingScreen({super.key});

  @override
  State<OngoingScreen> createState() => _OngoingScreenState();
}

class _OngoingScreenState extends State<OngoingScreen> {
  late final OngoingViewModel _model;
  final _controller = TextEditingController();
  final _focus = FocusNode(debugLabel: 'ongoing search');

  @override
  void initState() {
    super.initState();
    _model = OngoingViewModel(
      repository: context.read<AppServices>().repository,
      status: 'ongoing',
    )..load();
    _controller.addListener(_fieldChanged);
    _focus.addListener(_fieldChanged);
  }

  void _fieldChanged() => setState(() {});

  void _clear() {
    _controller.clear();
    _focus.requestFocus();
    unawaited(_model.submitQuery(''));
  }

  @override
  void dispose() {
    _controller.removeListener(_fieldChanged);
    _focus.removeListener(_fieldChanged);
    _controller.dispose();
    _focus.dispose();
    _model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mode = context.select<AppSettingsStore, AnimeViewMode>(
      (settings) => settings.viewMode,
    );
    final width = MediaQuery.sizeOf(context).width;
    return ListenableBuilder(
      listenable: _model,
      builder: (context, _) => AppPage(
        onBack: () => context.canPop() ? context.pop() : context.go('/'),
        child: RightEdgeScrollbarScope(
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kMaxContentWidth),
                child: Column(
                  children: [
                    const SizedBox(height: 60),
                    TextFieldTapRegion(
                      child: CatalogSearchHeader(
                        reserveBackButtonSpace: false,
                        field: CatalogSearchField(
                          key: const ValueKey('ongoing-search-field'),
                          controller: _controller,
                          focusNode: _focus,
                          loading: _model.loading,
                          hintText: 'поиск онгоингов',
                          autofocus: false,
                          onChanged: _model.changeQuery,
                          onSubmitted: _model.submitQuery,
                          onClear: _clear,
                        ),
                        action: CatalogSettingsButton(
                          onPressed: () => context.push('/settings'),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: pagePadding(width),
                        ),
                        child: OngoingView(
                          ongoingOnly: true,
                          model: _model,
                          onClearSearch: _clear,
                          grid: mode == AnimeViewMode.grid,
                          onOpen: (anime) => context.push(
                            '/anime/shikimori/${anime.id}',
                            extra: anime,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
