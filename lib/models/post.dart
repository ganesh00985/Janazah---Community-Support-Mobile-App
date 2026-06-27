class Post {
  final String id;
  final String name;
  final String fullName;
 // final int yearofbirth;
  final int yearofdeath;
  final String time;
  final String avatar;
  final String content;
  final String mediaPath;
  final String location;
  final String burriedlocation;
  int likes;
  final List<Comment> comments;
  bool isLiked;
  final bool isVideo;
  final int totalComments;
  final DateTime? createdAt;
  final String? filePath;
  final String? cremationDate;
  final String? cremationTime;

  Post({
    required this.id,
    required this.name,
    this.fullName = "", // ✅ no longer required, no more errors
   // required this.yearofbirth,
    required this.yearofdeath,
    required this.time,
    required this.avatar,
    required this.content,
    required this.mediaPath,
    required this.location,
    required this.burriedlocation,
    this.likes = 0,
    this.comments = const [],
    this.isLiked = false,
    this.isVideo = false,
    this.totalComments = 0,
    this.createdAt,
    this.filePath,
    this.cremationDate,
    this.cremationTime,
  });

  // Optionally, add a copyWith
  Post copyWith({
    int? totalComments,
    DateTime? createdAt,
    String? filePath,
    String? cremationDate,
    String? cremationTime,
  }) {
    return Post(
      id: id,
      name: name,
      time: time,
      avatar: avatar,
      content: content,
     // yearofbirth: yearofbirth,
      yearofdeath: yearofdeath,
      mediaPath: mediaPath,
      location: location,
      burriedlocation: burriedlocation,
      likes: likes,
      comments: comments,
      isLiked: isLiked,
      isVideo: isVideo,
      totalComments: totalComments ?? this.totalComments,
      createdAt: createdAt ?? this.createdAt,
      filePath: filePath ?? this.filePath,
      cremationDate: cremationDate ?? this.cremationDate,
      cremationTime: cremationTime ?? this.cremationTime,
    );
  }

  factory Post.fromJson(Map<String, dynamic> json) {
    return Post(
      // Handle all possible ID key names
      id: (json['_id'] ?? json['id'] ?? json['post_id'] ?? json['postId'] ?? '')
          .toString(),

      // Handle names from different sources (prefer full_name)
      name:
          (json['full_name'] ??
                  json['user_name'] ??
                  json['customer_name'] ??
                  json['name'] ??
                  'Unknown User')
              .toString(),

      // Created time (string field)
      time: (json['created_at'] ?? json['time'] ?? '').toString(),

    //  yearofbirth: int.tryParse((json['year_of_birth'] ?? '').toString()) ?? 0,
      yearofdeath: int.tryParse((json['year_of_death'] ?? '').toString()) ?? 0,

      // Avatar handling with fallback
      avatar:
          (json['profile_photo'] ??
                  json['avatar'] ??
                  'https://i.pravatar.cc/150?img=4')
              .toString(),

      // Post content
      content: (json['content'] ?? '').toString(),

      // Media file path - handle null properly
      mediaPath:
          json['file_path'] != null &&
              json['file_path'].toString().trim().isNotEmpty
          ? json['file_path'].toString().trim()
          : (json['filePath'] != null &&
                    json['filePath'].toString().trim().isNotEmpty
                ? json['filePath'].toString().trim()
                : ''),

      // Location
      location: (json['location'] ?? '').toString(),
         burriedlocation:  (json['burried_location'] ?? '').toString(),

      // Likes (convert numeric/string safely)
      likes: int.tryParse(json['likes']?.toString() ?? '0') ?? 0,

      // Comments (ensure List)
      comments: json['comments'] is List ? List.from(json['comments']) : [],

      // Liked status
      isLiked: json['isLiked'] == true || json['liked'] == true,

      // Check if file is video type
      isVideo:
          (json['file_path']?.toString().toLowerCase().endsWith('.mp4') ??
              false) ||
          (json['file_path']?.toString().toLowerCase().endsWith('.mov') ??
              false) ||
          (json['file_path']?.toString().toLowerCase().endsWith('.webm') ??
              false),

      // Total comments
      totalComments:
          int.tryParse(json['comments_count']?.toString() ?? '0') ?? 0,

      // File path again (for consistency) - handle null properly
      filePath:
          json['file_path'] != null &&
              json['file_path'].toString().trim().isNotEmpty
          ? json['file_path'].toString().trim()
          : (json['filePath'] != null &&
                    json['filePath'].toString().trim().isNotEmpty
                ? json['filePath'].toString().trim()
                : null),

      // Created date (safe parsing)
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,

      // Cremation date (prefer explicit cremation_date, fallback to last_date)
      cremationDate: (() {
        final cd = (json['cremation_date'] ?? '').toString().trim();
        if (cd.isNotEmpty && cd.toLowerCase() != 'null') return cd;
        final ld = (json['last_date'] ?? '').toString().trim();
        return ld.isNotEmpty && ld.toLowerCase() != 'null' ? ld : null;
      })(),

      // Cremation time (optional) - accept multiple keys (last_time or cremation_time).
      // If not provided, derive from last_date if it includes a time component (ISO or 'YYYY-MM-DD HH:mm[:ss]').
      cremationTime: (() {
        final raw =
            (json['cremation_time'] ??
                    json['cremationTime'] ??
                    json['last_time'] ??
                    '')
                .toString()
                .trim();
        if (raw.isNotEmpty) return raw;
        final lastDateRaw = (json['last_date'] ?? '').toString().trim();
        if (lastDateRaw.isEmpty) return null;
        // Try strict parse first (ISO 8601)
        DateTime? parsed = DateTime.tryParse(lastDateRaw);
        if (parsed == null) {
          // Fallback: common "YYYY-MM-DD HH:mm[:ss]" format
          final match = RegExp(
            r'^\d{4}-\d{2}-\d{2}[ T](\d{2}):(\d{2})(?::\d{2})?$',
          ).firstMatch(lastDateRaw);
          if (match != null) {
            final hh24 = int.tryParse(match.group(1) ?? '');
            final mm = int.tryParse(match.group(2) ?? '');
            if (hh24 != null && mm != null) {
              final hour12 = (hh24 % 12 == 0) ? 12 : (hh24 % 12);
              final minuteStr = mm.toString().padLeft(2, '0');
              final period = hh24 < 12 ? 'AM' : 'PM';
              return '$hour12:$minuteStr $period';
            }
          }
          return null;
        }
        final hh = parsed.hour % 12 == 0 ? 12 : parsed.hour % 12;
        final mm = parsed.minute.toString().padLeft(2, '0');
        final period = parsed.hour < 12 ? 'AM' : 'PM';
        return '$hh:$mm $period';
      })(),
    );
  }
}

class Comment {
  final String id;
  final String name;
  final String content;
  final String time;
  final String? profilePhoto;

  Comment({
    required this.id,
    required this.name,
     required this.content,
    required this.time,
    this.profilePhoto,
  });

  factory Comment.fromJson(Map<String, dynamic> json) {
    return Comment(
      id: (json['id'] ?? json['comment_id'] ?? '').toString(),
      name:
          (json['commenter_name'] ??
                  json['customer_name'] ??
                  json['name'] ??
                  'User')
              .toString(),
      content:
          (json['comment_text'] ?? json['comment'] ?? json['content'] ?? '')
              .toString(),
      time: (json['created_at'] ?? json['time'] ?? '').toString(),
      profilePhoto: json['profile_photo']?.toString(),
    );
  }
}
