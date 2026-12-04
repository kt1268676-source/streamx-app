import '../../../models/content_item.dart';
import '../domain/content_draft.dart';

/// Pure validation rules for the admin content editor form. Kept out of
/// the widgets so the exact public behavior of "Save" is unit-testable.
abstract final class ContentFormRules {
  /// Title must be non-empty after trimming (DB: text not null).
  static String? validateTitle(String raw) {
    if (raw.trim().isEmpty) {
      return 'Title is required.';
    }
    return null;
  }

  /// Optional release year: blank is fine; otherwise 1900–2100, matching
  /// the `content.release_year` CHECK constraint in 002_content.sql.
  static String? validateReleaseYear(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final int? year = int.tryParse(trimmed);
    if (year == null || year < 1900 || year > 2100) {
      return 'Enter a year between 1900 and 2100.';
    }
    return null;
  }

  /// Built usable draft or `null` when [validateTitle] fails for [title].
  static ContentDraft? draftFrom({
    required String title,
    required ContentType type,
    required String description,
    required String posterUrl,
    required String bannerUrl,
    required String rawReleaseYear,
    required bool isVip,
    required bool published,
  }) {
    if (validateTitle(title) != null) return null;
    if (validateReleaseYear(rawReleaseYear) != null) return null;

    return ContentDraft(
      title: title.trim(),
      type: type,
      description: _blankToNull(description),
      posterUrl: _blankToNull(posterUrl),
      bannerUrl: _blankToNull(bannerUrl),
      releaseYear: rawReleaseYear.trim().isEmpty
          ? null
          : int.tryParse(rawReleaseYear.trim()),
      status: published ? ContentStatus.published : ContentStatus.unpublished,
      isVip: isVip,
    );
  }

  static String? _blankToNull(String raw) =>
      raw.trim().isEmpty ? null : raw.trim();
}
