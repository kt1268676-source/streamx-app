import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/feedback/feedback_service.dart';
import '../application/manga_providers.dart';
import '../application/mangadex_client.dart';
import '../data/manga_source.dart';
import 'manga_motion.dart';

/// Vertical/page manga reader. Saves the exact chapter + page position
/// into `reading_progress` after every page turn so the hub's
/// "Continue Reading" rail can resume precisely.
class MangaReaderScreen extends ConsumerStatefulWidget {
  const MangaReaderScreen({super.key, required this.mangaId});

  final String mangaId;

  @override
  ConsumerState<MangaReaderScreen> createState() => _MangaReaderScreenState();
}

class _MangaReaderScreenState extends ConsumerState<MangaReaderScreen> {
  final Map<String, List<String>> _pagesByChapter = <String, List<String>>{};
  List<MangaChapter>? _chapters;
  MangaEntry? _entry;
  int _chapterIndex = 0;
  int _page = 0;
  String? _error;
  bool _loading = true;
  bool _chromeVisible = true;
  bool _pageTurnForward = true;

  /// Set right after a chapter transition so the next-chapter card slides
  /// up once, then cleared when the user advances.
  bool _showNextChapterCard = false;

  String get _chapterLabel {
    final double chapter = _chapters![_chapterIndex].chapter;
    return 'Ch ${chapter % 1 == 0 ? chapter.toStringAsFixed(0) : chapter.toString()}';
  }

  String get _nextChapterLabel {
    if (_chapters == null || _chapterIndex + 1 >= _chapters!.length) return '';
    final double chapter = _chapters![_chapterIndex + 1].chapter;
    return 'Ch ${chapter % 1 == 0 ? chapter.toStringAsFixed(0) : chapter.toString()}';
  }

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  /// Titles from the hub carry their source as an id prefix. Unknown ids
  /// (plain MangaDex UUIDs from history) keep using the MangaDex client.
  MangaSource? _sourceFor(String id) {
    final String prefix = id.split(':').first;
    for (final MangaSource source in ref.read(mangaSourcesProvider)) {
      if (source.sourceId == prefix) return source;
    }
    return null;
  }

  Future<void> _bootstrap() async {
    try {
      final MangaSource? source = _sourceFor(widget.mangaId);
      final MangadexClient client = ref.read(mangadexClientProvider);
      Map<String, dynamic>? progress;
      try {
        progress = await ref
            .read(readingProgressRepositoryProvider)
            .forManga(widget.mangaId);
      } catch (_) {
        // Progress is optional; an offline backend must not block reading.
      }
      final List<MangaChapter> chapters = source != null
          ? await source.chapters(widget.mangaId)
          : await client.chapters(widget.mangaId);
      MangaEntry? entry;
      try {
        entry = source != null
            ? await source.byId(widget.mangaId)
            : await client.byId(widget.mangaId);
      } catch (_) {
        // Header metadata is optional — the reader still works.
      }
      if (!mounted) return;
      setState(() {
        _chapters = chapters;
        _entry = entry;
        _loading = false;
      });
      if (chapters.isEmpty) {
        setState(() => _error = 'No English chapters available yet.');
        return;
      }
      // Resume into the saved chapter (next chapter when the last page
      // was already reached).
      if (progress != null) {
        final String savedChapterId = progress['chapter_id'] as String? ?? '';
        final int savedPage = (progress['page'] as num?)?.toInt() ?? 1;
        final int index =
            chapters.indexWhere((MangaChapter c) => c.id == savedChapterId);
        if (index >= 0) {
          setState(() {
            _chapterIndex = index;
            _page = savedPage - 1;
          });
        }
      }
      await _loadChapter();
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Could not load chapters. Check connection and retry.';
        });
      }
    }
  }

  Future<void> _loadChapter() async {
    final MangaChapter chapter = _chapters![_chapterIndex];
    if (_pagesByChapter.containsKey(chapter.id)) {
      setState(() {});
      return;
    }
    setState(() => _loading = true);
    try {
      final MangaSource? source = _sourceFor(widget.mangaId);
      final List<String> pages = source != null
          ? await source.pages(chapter.id)
          : await ref.read(mangadexClientProvider).pages(chapter.id);
      _pagesByChapter[chapter.id] = pages;
      if (!mounted) return;
      setState(() => _loading = false);
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Chapter images failed to load.';
        });
      }
    }
  }

  Future<void> _saveProgress() async {
    // Called from async chapter-load continuations; the screen can be gone.
    if (!mounted) return;
    if (_chapters == null || _chapters!.isEmpty) return;
    final MangaChapter chapter = _chapters![_chapterIndex];
    final List<String>? pages = _pagesByChapter[chapter.id];
    try {
      await ref.read(readingProgressRepositoryProvider).save(
            mangaId: widget.mangaId,
            mangaTitle: _entry?.title ?? widget.mangaId,
            chapterId: chapter.id,
            chapterLabel: _chapterLabel,
            page: _page + 1,
            totalPages: pages?.length ?? 0,
            mangaCover: _entry?.coverUrl,
          );
    } catch (_) {
      // Offline backend: reading continues without saved progress.
    }
  }

  void _nextPage() {
    final List<String>? pages = _pagesByChapter[_chapters![_chapterIndex].id];
    if (pages == null) return;
    if (_page + 1 < pages.length) {
      setState(() {
        _page += 1;
        _pageTurnForward = true;
      });
      ref.read(feedbackServiceProvider).trigger(FeedbackType.pageTurn);
      _saveProgress();
    } else if (_chapterIndex + 1 < _chapters!.length) {
      setState(() {
        _chapterIndex += 1;
        _page = 0;
        _pageTurnForward = true;
        _showNextChapterCard = true;
      });
      ref.read(feedbackServiceProvider).trigger(FeedbackType.pageTurn);
      _loadChapter().then((_) => _saveProgress());
    }
  }

  void _prevPage() {
    if (_page > 0) {
      setState(() {
        _page -= 1;
        _pageTurnForward = false;
      });
      ref.read(feedbackServiceProvider).trigger(FeedbackType.pageTurn);
      _saveProgress();
    } else if (_chapterIndex > 0) {
      setState(() {
        _chapterIndex -= 1;
        _pageTurnForward = false;
        _showNextChapterCard = false;
      });
      ref.read(feedbackServiceProvider).trigger(FeedbackType.pageTurn);
      _loadChapter().then((_) {
        final List<String>? pages =
            _pagesByChapter[_chapters![_chapterIndex].id];
        if (pages != null && mounted) {
          setState(() => _page = pages.length - 1);
          _saveProgress();
        }
      });
    }
  }

  void _goToNextChapter() {
    if (_chapterIndex + 1 >= _chapters!.length) return;
    setState(() {
      _chapterIndex += 1;
      _page = 0;
      _pageTurnForward = true;
      _showNextChapterCard = false;
    });
    ref.read(feedbackServiceProvider).trigger(FeedbackType.pageTurn);
    _loadChapter().then((_) => _saveProgress());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: _buildBody(context),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading && _chapters == null) {
      return const Center(
        child: CircularProgressIndicator(color: StreamXColors.primaryBright),
      );
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _error!,
              style: StreamXTypography.bodyMedium.copyWith(
                color: StreamXColors.onSurface,
              ),
            ),
            const SizedBox(height: StreamXSpacing.md),
            OutlinedButton(
              onPressed: () => context.pop(),
              child: const Text('Back'),
            ),
          ],
        ),
      );
    }
    final List<String>? pages = _pagesByChapter[_chapters![_chapterIndex].id];
    // While a chapter is loading the page list is absent — show the
    // spinner instead of the "No pages" placeholder.
    if (_loading && pages == null) {
      return const Center(
        child: CircularProgressIndicator(color: StreamXColors.primaryBright),
      );
    }
    return Stack(
      children: [
        if (pages == null || pages.isEmpty)
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'No pages',
                  style: TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: StreamXSpacing.md),
                OutlinedButton(
                  onPressed: _loadChapter,
                  child: const Text('Retry'),
                ),
              ],
            ),
          )
        else
          GestureDetector(
            onTap: () => setState(() => _chromeVisible = !_chromeVisible),
            child: MangaPageTurn(
              pageKey: '$_chapterIndex:$_page',
              forward: _pageTurnForward,
              child: InteractiveViewer(
                key: ValueKey<String>('$_chapterIndex:$_page'),
                minScale: 1.0,
                maxScale: 4.0,
                panEnabled: true,
                boundaryMargin: const EdgeInsets.all(24),
                child: Center(
                  child: CachedNetworkImage(
                    imageUrl: pages[_page],
                    httpHeaders: pages[_page].contains('webtoon-phinf')
                        ? const <String, String>{
                            'Referer': 'https://www.webtoons.com/',
                          }
                        : const <String, String>{},
                    fit: BoxFit.contain,
                    errorWidget: (_, _, _) => const Icon(
                      Icons.broken_image_rounded,
                      color: Colors.white24,
                    ),
                  ),
                ),
              ),
            ),
          ),
        // Navigation hot-zones + visible arrow buttons.
        if (pages != null && pages.isNotEmpty) ...[
          Positioned.fill(
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: _prevPage,
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: _nextPage,
                  ),
                ),
              ],
            ),
          ),
          if (_chromeVisible) ...[
            if (_page > 0 || _chapterIndex > 0)
              Positioned(
                left: StreamXSpacing.md,
                top: 0,
                bottom: 0,
                child: Center(
                  child: IconButton(
                    icon: const Icon(Icons.chevron_left_rounded, size: 40, color: Colors.white70),
                    onPressed: _prevPage,
                  ),
                ),
              ),
            if (_page + 1 < pages.length || _chapterIndex + 1 < _chapters!.length)
              Positioned(
                right: StreamXSpacing.md,
                top: 0,
                bottom: 0,
                child: Center(
                  child: IconButton(
                    icon: const Icon(Icons.chevron_right_rounded, size: 40, color: Colors.white70),
                    onPressed: _nextPage,
                  ),
                ),
              ),
          ],
        ],
        if (_chromeVisible)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: MangaChromeFade(
              visible: _chromeVisible,
              child: Container(
              color: Colors.black87,
              padding: const EdgeInsets.symmetric(
                horizontal: StreamXSpacing.md,
                vertical: StreamXSpacing.xs,
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back_rounded,
                        color: Colors.white),
                    onPressed: () => context.pop(),
                  ),
                  Expanded(
                    child: Text(
                      _entry?.title ?? 'Manga',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: StreamXTypography.titleMedium.copyWith(
                        color: Colors.white,
                      ),
                    ),
                  ),
                  Text(
                    pages == null || pages.isEmpty
                        ? _chapterLabel
                        : '$_chapterLabel · ${_page + 1}/${pages.length}',
                    style: StreamXTypography.labelSmall.copyWith(
                      color: Colors.white70,
                    ),
                  ),
                  const SizedBox(width: StreamXSpacing.sm),
                  IconButton(
                    icon: const Icon(Icons.skip_next_rounded,
                        color: Colors.white),
                    onPressed: _chapterIndex + 1 < _chapters!.length
                        ? _goToNextChapter
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_showNextChapterCard && _chapterIndex + 1 < _chapters!.length)
          Positioned.fill(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: NextChapterCard(
                label: 'Next: $_nextChapterLabel',
                onTap: _goToNextChapter,
              ),
            ),
          ),

      ],
    );
  }
}
