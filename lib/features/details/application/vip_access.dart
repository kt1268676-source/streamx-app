import '../../../models/content_item.dart';
import '../../auth/domain/user_profile.dart';

/// Pure VIP-lock convenience check for the details screen (Phase 12).
///
/// UI-ONLY decision support: gates the "Watch Now" CTA into an upgrade
/// CTA so free users are not sent into a playback screen that the
/// server will refuse. The SERVER remains authoritative — even when
/// this helper returns `false`, `list_playable_sources` re-validates
/// `premium_until > now()` before handing out any source row.
bool isVipLockedForUser(ContentItem content, UserProfile? profile) =>
    content.isVip && !(profile?.isPremium ?? false);
