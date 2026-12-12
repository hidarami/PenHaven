import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../data/entry_dao.dart';
import '../../models/story.dart';
import '../../models/published_entry.dart';
import '../../config/labels.dart';
import '../../providers/app_state.dart';
import '../../providers/palette_state.dart';
import '../../providers/community_state.dart';
import '../../services/image_service.dart';
import '../../services/permission_service.dart';
import '../../services/cloudflare_service.dart';
import '../../theme/app_colors.dart';
import '../story_cover.dart';
import 'community_entry_viewer.dart';
import 'public_profile_modal.dart';

class _BannerClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path();
    path.moveTo(0, 0);
    path.lineTo(size.width, 0);
    path.lineTo(size.width, size.height);
    // Deep fluid scoop — cubic bezier, both control points pull center sharply upward
    path.cubicTo(
      size.width * 0.80,
      size.height * 0.58,
      size.width * 0.20,
      size.height * 0.58,
      0,
      size.height,
    );
    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
  }

  Future<void> _init() async {
    if (_initialized) return;
    _initialized = true;
    final state = context.read<CommunityState>();
    await state.loadProfile();
    await state.loadBookmarks();
    if (CloudflareService.instance.isAuthenticated) {
      await state.loadMyPosts();
      if (state.feed.isEmpty) await state.loadFeed();
    }
    if (mounted) setState(() {});
  }

  Future<void> _pickProfileImage() async {
    final ok = await PermissionService.instance.ensurePhotos(context);
    if (!ok || !mounted) return;
    final path = await ImageService.instance.pickAndSave(
      context: context,
      allowCrop: true,
      cropAspectRatioX: 1,
      cropAspectRatioY: 1,
    );
    if (path != null && mounted) {
      await context.read<CommunityState>().saveProfile(imagePath: path);
    }
  }

  Future<void> _editBio(BuildContext ctx, CommunityState state, Color textColor,
      Color mutedColor, bool dark, Color bg) async {
    await showDialog<void>(
      context: ctx,
      builder: (dctx) => _BioEditDialog(
        state: state,
        textColor: textColor,
        mutedColor: mutedColor,
        bg: bg,
      ),
    );
  }

  Future<void> _editName(BuildContext ctx, CommunityState state, Color textColor,
      Color mutedColor, bool dark, Color bg) async {
    await showDialog<void>(
      context: ctx,
      builder: (dctx) => _NameEditDialog(
        state: state,
        textColor: textColor,
        mutedColor: mutedColor,
        bg: bg,
      ),
    );
  }

  Future<void> _pickBannerImage() async {
    final ok = await PermissionService.instance.ensurePhotos(context);
    if (!ok || !mounted) return;
    final path = await ImageService.instance.pickAndSave(
      context: context,
      allowCrop: true,
      cropAspectRatioX: 16,
      cropAspectRatioY: 9,
    );
    if (path != null && mounted) {
      await context.read<CommunityState>().saveProfile(bannerPath: path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.watch<AppState>().isDarkMode;
    final bg = context.watch<PaletteState>().backgroundFor(dark);
    final textColor = AppColors.readableText(bg);
    final mutedColor = AppColors.readableMuted(bg);
    final accentColor = context.watch<PaletteState>().accentColor;
    final communityState = context.watch<CommunityState>();
    final appState = context.watch<AppState>();
    final topPad = MediaQuery.of(context).padding.top;
    final divColor = dark ? AppColors.dividerDark : AppColors.dividerLight;

    final displayName = communityState.profileDisplayName ??
        (CloudflareService.instance.userEmail?.split('@').first ?? 'You');
    final email = CloudflareService.instance.userEmail ?? '';
    final rawHandle = email.isNotEmpty ? email.split('@').first : displayName;
    // No handle until there is an account to take it from.
    final handle = email.isEmpty
        ? ''
        : '@${rawHandle.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]'), '')}';
    final imagePath = communityState.profileImagePath;
    final hasImage = imagePath != null &&
        imagePath.isNotEmpty &&
        File(imagePath).existsSync();
    final bannerPath = communityState.profileBannerPath;
    final hasBanner = bannerPath != null &&
        bannerPath.isNotEmpty &&
        File(bannerPath).existsSync();
    final stories = appState.stories.where((s) => !s.isDeleted).toList();
    final publications = communityState.myPosts;
    final pubCount = publications.length;
    final appreciationsTotal =
        publications.fold<int>(0, (sum, p) => sum + p.clapCount);
    final totalReads = communityState.totalUniqueViews;
    final bio = communityState.profileBio;

    return Scaffold(
      backgroundColor: bg,
      body: GestureDetector(
        onHorizontalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) > 300 && Navigator.canPop(context)) {
            Navigator.of(context).pop();
          }
        },
        child: CustomScrollView(
          physics: const ClampingScrollPhysics(),
          slivers: [
            // ── Cover + Avatar (3:2 ratio, inward curve) ──────────────
            SliverToBoxAdapter(
              child: Builder(
                builder: (ctx) {
                  final screenW = MediaQuery.of(ctx).size.width;
                  final bannerContentH =
                      screenW * 9.0 / 16.0; // 16:9 — pulls content up
                  final bannerH = bannerContentH + topPad;
                  // Cubic bezier controls at 58% → scoop tip lands at ~68.5% of bannerH
                  final scoopTipY = bannerH * 0.685;
                  const avatarD = 96.0;
                  const avatarR = 48.0;
                  final avatarTopY =
                      scoopTipY - avatarR; // avatar center sits at scoop tip

                  return SizedBox(
                    height: avatarTopY + avatarD + 8,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // Banner
                        ClipPath(
                          clipper: _BannerClipper(),
                          child: GestureDetector(
                            onTap: _pickBannerImage,
                            child: SizedBox(
                              height: bannerH,
                              width: double.infinity,
                              child: hasBanner
                                  ? Image.file(File(bannerPath),
                                      width: double.infinity,
                                      height: bannerH,
                                      fit: BoxFit.cover)
                                  : hasImage
                                      ? Stack(fit: StackFit.expand, children: [
                                          ImageFiltered(
                                            imageFilter: ImageFilter.blur(
                                                sigmaX: 44, sigmaY: 44),
                                            child: Image.file(File(imagePath),
                                                fit: BoxFit.cover),
                                          ),
                                          Container(
                                              color: Colors.black
                                                  .withValues(alpha: 0.42)),
                                        ])
                                      : Container(
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              begin: Alignment.topLeft,
                                              end: Alignment.bottomRight,
                                              colors: dark
                                                  ? [
                                                      const Color(0xFF0D1A28),
                                                      const Color(0xFF1A3045)
                                                    ]
                                                  : [
                                                      const Color(0xFFB8CDE0),
                                                      const Color(0xFFD8E8F0)
                                                    ],
                                            ),
                                          ),
                                        ),
                            ),
                          ),
                        ),

                        // Avatar positioned at curve center peak
                        // Top 25% (24px) is inside banner, 75% hangs below
                        Positioned(
                          top: avatarTopY,
                          left: 0,
                          right: 0,
                          child: Center(
                            child: GestureDetector(
                              // Tap: view your own public profile
                              onTap: () {
                                final uid = CloudflareService.instance.userId;
                                if (uid != null) {
                                  PublicProfileModal.show(
                                    context,
                                    userId: uid,
                                    displayName:
                                        communityState.profileDisplayName ??
                                            CloudflareService.instance.userEmail
                                                ?.split('@')
                                                .first ??
                                            'You',
                                  );
                                }
                              },
                              // Long press: change profile photo
                              onLongPress: _pickProfileImage,
                              child: Container(
                                width: avatarD,
                                height: avatarD,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: dark
                                        ? AppColors.black
                                        : Colors.white,
                                    width: 4,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.15),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: ClipOval(
                                  child: hasImage
                                      ? Image.file(File(imagePath),
                                          width: avatarD,
                                          height: avatarD,
                                          fit: BoxFit.cover)
                                      : Container(
                                          color: accentColor.withValues(alpha: 0.18),
                                          child: Center(
                                            child: Text(
                                              displayName.isNotEmpty
                                                  ? displayName[0].toUpperCase()
                                                  : '?',
                                              style: GoogleFonts.crimsonPro(
                                                fontSize: 38,
                                                fontWeight: FontWeight.w700,
                                                color: accentColor,
                                              ),
                                            ),
                                          ),
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 10)),

            // ── Name, Handle, Bio, Stats ──────────────────────────────
            SliverToBoxAdapter(
              child: Column(
                children: [
                  GestureDetector(
                    onTap: () => _editName(context, communityState, textColor,
                        mutedColor, dark, bg),
                    child: Text(
                      displayName,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.crimsonPro(
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                    ),
                  ),
                  if (handle.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      handle,
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: accentColor,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),

                  // Bio — tap to edit
                  GestureDetector(
                    onTap: () => _editBio(context, communityState, textColor,
                        mutedColor, dark, bg),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 36),
                      child: bio != null && bio.isNotEmpty
                          ? Text(
                              bio,
                              textAlign: TextAlign.center,
                              style: GoogleFonts.crimsonPro(
                                fontSize: 15,
                                fontStyle: FontStyle.italic,
                                color: textColor.withValues(alpha: 0.7),
                                height: 1.5,
                              ),
                            )
                          : Text(
                              'Tap to add a bio...',
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                color: accentColor.withValues(alpha: 0.6),
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Stats row
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Row(
                      children: [
                        Expanded(
                            child: _StatItem(
                                count: pubCount,
                                label: 'Publications',
                                textColor: textColor,
                                mutedColor: mutedColor)),
                        Container(width: 0.5, height: 36, color: divColor),
                        Expanded(
                            child: _StatItem(
                                count: appreciationsTotal,
                                label: 'Appreciations',
                                textColor: textColor,
                                mutedColor: mutedColor)),
                        Container(width: 0.5, height: 36, color: divColor),
                        Expanded(
                            child: _StatItem(
                                count: totalReads,
                                label: 'Reads',
                                textColor: textColor,
                                mutedColor: mutedColor)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Divider(color: divColor, thickness: 0.5),
                  ),
                ],
              ),
            ),

            // ── Stories (cover-art strip — only shown when a collection has cover art; the
            // Library tab lists every collection regardless) ────
            if (stories.any((st) => (st.coverImage ?? '').isNotEmpty)) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 14),
                  child: Row(
                    children: [
                      Text(Labels.collections,
                          style: GoogleFonts.inter(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: textColor)),
                      const Spacer(),
                      Text('View all',
                          style: GoogleFonts.inter(
                              fontSize: 13,
                              color: accentColor,
                              fontWeight: FontWeight.w500)),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 160,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: stories.length,
                    itemBuilder: (ctx, i) => _ProfileStoryCard(
                      story: stories[i],
                      textColor: textColor,
                      mutedColor: mutedColor,
                    ),
                  ),
                ),
              ),
            ],

            // ── Recent Publications ──────────────────────────────────
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 14),
                child: Text('Recent Publications',
                    style: GoogleFonts.inter(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: textColor)),
              ),
            ),

            if (!CloudflareService.instance.isAuthenticated)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: Text('Sign in to view your publications.',
                      style: GoogleFonts.crimsonPro(
                          fontSize: 16,
                          fontStyle: FontStyle.italic,
                          color: mutedColor)),
                ),
              )
            else if (publications.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: Text("You haven't published anything yet.",
                      style: GoogleFonts.crimsonPro(
                          fontSize: 16,
                          fontStyle: FontStyle.italic,
                          color: mutedColor)),
                ),
              )
            else
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (ctx, i) => _PublicationTile(
                    entry: publications[i],
                    isDark: dark,
                    textColor: textColor,
                    mutedColor: mutedColor,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                          builder: (_) =>
                              CommunityEntryViewer(entry: publications[i])),
                    ),
                  ),
                  childCount: publications.length,
                ),
              ),

            // ── Bookmarked Entries ─────────────────────────────────────
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 14),
                child: Row(
                  children: [
                    Icon(Icons.bookmark_rounded, size: 16, color: accentColor),
                    const SizedBox(width: 8),
                    Text('Bookmarked',
                        style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: textColor)),
                  ],
                ),
              ),
            ),

            Builder(builder: (context) {
              final bookmarked = communityState.bookmarkedEntries;
              if (bookmarked.isEmpty) {
                return SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    child: Text(
                      'Nothing bookmarked yet. Tap the bookmark icon on any piece.',
                      style: GoogleFonts.crimsonPro(
                          fontSize: 15,
                          fontStyle: FontStyle.italic,
                          color: mutedColor),
                    ),
                  ),
                );
              }
              return SliverList(
                delegate: SliverChildBuilderDelegate(
                  (ctx, i) => _PublicationTile(
                    entry: bookmarked[i],
                    isDark: dark,
                    textColor: textColor,
                    mutedColor: mutedColor,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                          builder: (_) =>
                              CommunityEntryViewer(entry: bookmarked[i])),
                    ),
                  ),
                  childCount: bookmarked.length,
                ),
              );
            }),

            const SliverToBoxAdapter(child: SizedBox(height: 80)),
          ],
        ),
      ),
    );
  }
}

// ── Stat item ──────────────────────────────────────────────────────────────

class _BioEditDialog extends StatefulWidget {
  final CommunityState state;
  final Color textColor;
  final Color mutedColor;
  final Color bg;

  const _BioEditDialog({
    required this.state,
    required this.textColor,
    required this.mutedColor,
    required this.bg,
  });

  @override
  State<_BioEditDialog> createState() => _BioEditDialogState();
}

class _BioEditDialogState extends State<_BioEditDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.state.profileBio ?? '');
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: widget.bg,
      title: Text('Your Bio',
          style: GoogleFonts.crimsonPro(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: widget.textColor)),
      content: TextField(
        controller: _ctrl,
        maxLines: 4,
        maxLength: 150,
        autofocus: true,
        style: GoogleFonts.inter(fontSize: 14, color: widget.textColor),
        decoration: InputDecoration(
          hintText: 'A sentence or two about yourself...',
          hintStyle: GoogleFonts.inter(
              fontSize: 14,
              color: widget.mutedColor,
              fontStyle: FontStyle.italic),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        TextButton(
          onPressed: () async {
            await widget.state.saveProfile(bio: _ctrl.text.trim());
            if (context.mounted) Navigator.pop(context);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _NameEditDialog extends StatefulWidget {
  final CommunityState state;
  final Color textColor;
  final Color mutedColor;
  final Color bg;

  const _NameEditDialog({
    required this.state,
    required this.textColor,
    required this.mutedColor,
    required this.bg,
  });

  @override
  State<_NameEditDialog> createState() => _NameEditDialogState();
}

class _NameEditDialogState extends State<_NameEditDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.state.profileDisplayName ?? '');
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: widget.bg,
      title: Text('Your Name',
          style: GoogleFonts.crimsonPro(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: widget.textColor)),
      content: TextField(
        controller: _ctrl,
        maxLength: 40,
        autofocus: true,
        style: GoogleFonts.inter(fontSize: 14, color: widget.textColor),
        decoration: InputDecoration(
          hintText: 'Display name',
          hintStyle: GoogleFonts.inter(
              fontSize: 14, color: widget.mutedColor, fontStyle: FontStyle.italic),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        TextButton(
          onPressed: () async {
            final name = _ctrl.text.trim();
            if (name.isNotEmpty) {
              await widget.state.saveProfile(name: name);
            }
            if (context.mounted) Navigator.pop(context);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _StatItem extends StatelessWidget {
  final int count;
  final String label;
  final Color textColor;
  final Color mutedColor;

  const _StatItem({
    required this.count,
    required this.label,
    required this.textColor,
    required this.mutedColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text('$count',
            style: GoogleFonts.inter(
                fontSize: 18, fontWeight: FontWeight.w700, color: textColor)),
        const SizedBox(height: 2),
        Text(label,
            style: GoogleFonts.inter(fontSize: 11, color: mutedColor),
            textAlign: TextAlign.center),
      ],
    );
  }
}

// ── Profile story card (horizontal) ───────────────────────────────────────

class _ProfileStoryCard extends StatelessWidget {
  final Story story;
  final Color textColor;
  final Color mutedColor;

  const _ProfileStoryCard({
    required this.story,
    required this.textColor,
    required this.mutedColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 118,
      margin: const EdgeInsets.only(right: 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: FutureBuilder<int>(
          future: EntryDao.instance.countByStory(story.id),
          builder: (ctx, snap) {
            final count = snap.data ?? 0;
            return Stack(
              children: [
                StoryCoverWidget(
                  storyTitle: story.title,
                  imagePath: story.coverImage,
                  width: 118,
                  height: 158,
                ),
                // Gradient + text overlay inside image
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(8, 20, 8, 8),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Color(0xCC000000)],
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          story.title,
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            height: 1.3,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          Labels.pieceCount(count),
                          style: GoogleFonts.inter(
                            fontSize: 9,
                            color: Colors.white.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ── Publication tile ──────────────────────────────────────────────────────

class _PublicationTile extends StatelessWidget {
  final PublishedEntry entry;
  final bool isDark;
  final Color textColor;
  final Color mutedColor;
  final VoidCallback onTap;

  const _PublicationTile({
    required this.entry,
    required this.isDark,
    required this.textColor,
    required this.mutedColor,
    required this.onTap,
  });

  String _readTime(String content) {
    if (content.isEmpty) return '1 min read';
    final words =
        content.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    return '${(words / 200).ceil().clamp(1, 99)} min read';
  }

  String _relDate(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inDays == 0) return 'Today';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return DateFormat('MMM d').format(dt);
  }

  Color _catColor(String? cat) {
    switch ((cat ?? '').toLowerCase()) {
      case 'faith':
        return const Color(0xFF4A8A70);
      case 'identity':
        return const Color(0xFF5B8DB8);
      case 'philosophy':
        return const Color(0xFFD4820A);
      case 'reflections':
        return const Color(0xFF9472D4);
      case 'personal':
        return const Color(0xFFE87FA0);
      case 'love':
        return const Color(0xFFD45880);
      case 'growth':
        return const Color(0xFF3E9E5F);
      default:
        return AppColors.accent;
    }
  }

  @override
  Widget build(BuildContext context) {
    final catColor = _catColor(entry.category);
    final divColor = isDark ? AppColors.dividerDark : AppColors.dividerLight;
    final hasImage = entry.headerImage != null &&
        entry.headerImage!.isNotEmpty &&
        File(entry.headerImage!).existsSync();

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 64,
                    height: 64,
                    child: hasImage
                        ? Image.file(File(entry.headerImage!),
                            fit: BoxFit.cover)
                        : Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  catColor.withValues(alpha: 0.6),
                                  catColor.withValues(alpha: 0.3)
                                ],
                              ),
                            ),
                            child: Icon(Icons.auto_stories_outlined,
                                color: catColor, size: 22),
                          ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (entry.category != null && entry.category!.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Text(
                            entry.category!.toUpperCase(),
                            style: GoogleFonts.inter(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: catColor,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                      Text(
                        entry.title.isEmpty ? 'Untitled' : entry.title,
                        style: GoogleFonts.crimsonPro(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: textColor,
                          height: 1.2,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '${_readTime(entry.content)}  ·  ${_relDate(entry.createdAt)}',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: mutedColor.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Divider(
              color: divColor,
              thickness: 0.5,
              height: 0,
              indent: 20,
              endIndent: 20),
        ],
      ),
    );
  }
}
