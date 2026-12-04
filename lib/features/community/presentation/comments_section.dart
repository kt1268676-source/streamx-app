import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/providers/backend_providers.dart';
import '../../../core/widgets/streamx_buttons.dart';
import '../../../core/widgets/streamx_card.dart';
import '../application/community_providers.dart';
import '../../admin/application/admin_providers.dart';
import '../domain/community_models.dart';

class CommentsSection extends ConsumerStatefulWidget {
  const CommentsSection({super.key, required this.contentId});

  final String contentId;

  @override
  ConsumerState<CommentsSection> createState() => _CommentsSectionState();
}

class _CommentsSectionState extends ConsumerState<CommentsSection> {
  final TextEditingController _controller = TextEditingController();
  bool _sending = false;
  String? _replyTo;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await ref.read(communityRepositoryProvider).addComment(
            contentId: widget.contentId,
            text: text,
            parentId: _replyTo,
          );
      _replyTo = null;
      _controller.clear();
      ref.invalidate(commentsProvider(widget.contentId));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not post comment.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final comments = ref.watch(commentsProvider(widget.contentId));
    final isAdmin = ref.watch(adminAccessProvider).value == true;
    return StreamXCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Community', style: StreamXTypography.titleMedium),
          const SizedBox(height: StreamXSpacing.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 2000,
                  decoration: const InputDecoration(
                    hintText: 'Write a review or comment…',
                    counterText: '',
                  ),
                ),
              ),
              const SizedBox(width: StreamXSpacing.sm),
              StreamXPrimaryButton(
                label: _sending ? '…' : 'Post',
                height: 44,
                onPressed: _sending ? null : _send,
              ),
            ],
          ),
          const SizedBox(height: StreamXSpacing.sm),
          comments.when(
            loading: () => const LinearProgressIndicator(),
            error: (_, _) => Text(
              'Comments unavailable right now.',
              style: StreamXTypography.bodySmall.copyWith(
                color: StreamXColors.textMuted,
              ),
            ),
            data: (items) => items.isEmpty
                ? Text(
                    'Be the first to comment.',
                    style: StreamXTypography.bodySmall.copyWith(
                      color: StreamXColors.textMuted,
                    ),
                  )
                : Column(
                    children: [
                      for (final StreamXComment item in items)
                        _CommentTile(
                          comment: item,
                          canReply: isAdmin,
                          onReply: () => setState(() => _replyTo = item.id),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _CommentTile extends StatelessWidget {
  const _CommentTile({required this.comment, required this.canReply, required this.onReply});

  final StreamXComment comment;
  final bool canReply;
  final VoidCallback onReply;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: StreamXSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: StreamXColors.badgeCodeFill,
            child: Text(
              comment.userName.isEmpty ? '?' : comment.userName[0].toUpperCase(),
            ),
          ),
          const SizedBox(width: StreamXSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: StreamXSpacing.xs,
                  children: [
                    Text(comment.userName, style: StreamXTypography.labelLarge),
                    if (comment.isAdmin)
                      const Chip(
                        label: Text('ADMIN'),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(comment.commentText, style: StreamXTypography.bodySmall),
                if (canReply)
                  TextButton.icon(
                    onPressed: onReply,
                    icon: const Icon(Icons.reply, size: 15),
                    label: const Text('Reply'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
