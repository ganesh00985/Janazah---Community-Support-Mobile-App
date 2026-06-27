import 'dart:convert';
import 'dart:io';
import 'package:my App/login_screen.dart';
import 'package:my App/screens/edit_post_screen.dart';
import 'package:my App/screens/share_screen.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
//import 'package:cached_network_image/cached_network_image.dart';
import 'package:video_player/video_player.dart';
import '../models/post.dart';
import 'comments_screen.dart'; // <-- added

class PostHistoryScreen extends StatefulWidget {
  const PostHistoryScreen({super.key});

  @override
  _PostHistoryScreenState createState() => _PostHistoryScreenState();
}

class _PostHistoryScreenState extends State<PostHistoryScreen> {
  List<Post> postHistory = [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    fetchPostHistory();
  }

  Future<void> fetchPostHistory() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token');

      if (token == null) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'You need to login first';
        });
        return;
      }

      final response = await http.get(
        Uri.parse('baseUrl/get-customer-posts.php'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final List<dynamic> postsJson = data['posts'] ?? [];
        debugPrint(
          'Raw post data sample: ${jsonEncode(postsJson.take(1).toList())}',
        );

        final List<Post> list = postsJson
            .map((jsonItem) {
              // Defensive copy and normalization of server keys
              final map = Map<String, dynamic>.from(
                jsonItem as Map<String, dynamic>,
              );

              // Ensure id exists (backend uses post_id)
              if ((map['id'] == null || map['id'].toString().isEmpty) &&
                  map['post_id'] != null) {
                map['id'] = map['post_id'].toString();
              }

              // Normalize file path keys used by different endpoints
              if ((map['filePath'] == null ||
                      map['filePath'].toString().isEmpty) &&
                  map['file_path'] != null) {
                map['filePath'] = map['file_path'];
              }
              if ((map['file_path'] == null ||
                      map['file_path'].toString().isEmpty) &&
                  map['filePath'] != null) {
                map['file_path'] = map['filePath'];
              }

              // Normalize created date
              if ((map['createdAt'] == null ||
                      map['createdAt'].toString().isEmpty) &&
                  map['created_at'] != null) {
                map['createdAt'] = map['created_at'];
              }
              if ((map['created_at'] == null ||
                      map['created_at'].toString().isEmpty) &&
                  map['createdAt'] != null) {
                map['created_at'] = map['createdAt'];
              }

              // Normalize profile / avatar fields (API uses profile_photo)
              if ((map['avatar'] == null || map['avatar'].toString().isEmpty) &&
                  map['profile_photo'] != null) {
                map['avatar'] = map['profile_photo'];
              }
              if ((map['customer_profile_photo'] == null ||
                      map['customer_profile_photo'].toString().isEmpty) &&
                  map['profile_photo'] != null) {
                map['customer_profile_photo'] = map['profile_photo'];
              }
              if ((map['profile_photo'] == null ||
                      map['profile_photo'].toString().isEmpty) &&
                  map['avatar'] != null) {
                map['profile_photo'] = map['avatar'];
              }

              // Ensure a display name exists: prefer full_name, then customer_name
              if (map['name'] == null || map['name'].toString().isEmpty) {
                if (map['full_name'] != null &&
                    map['full_name'].toString().isNotEmpty) {
                  map['name'] = map['full_name'];
                } else if (map['customer_name'] != null) {
                  map['name'] = map['customer_name'];
                }
              }

              // Now try to build the Post
              try {
                return Post.fromJson(map);
              } catch (e) {
                // Fallback manual mapping (mirrors HomeScreen mapping)
                final mediaUrl = buildFileUrl(
                  (map['file_path'] ?? map['filePath'] ?? '').toString(),
                );
                final avatarUrl = buildFileUrl(
                  (map['profile_photo'] ??
                          map['customer_profile_photo'] ??
                          map['avatar'] ??
                          '')
                      .toString(),
                );
                // Extract cremation_date - try multiple field name variations
                final cremationDateRaw =
                    map['last_date'] ??
                    map['cremationDate'] ??
                    map['cremation_date_time'] ??
                    map['cremation_date'] ??
                    '';
                final cremationDateStr = cremationDateRaw.toString().trim();
                final cremationDateValue =
                    cremationDateStr.isNotEmpty &&
                        cremationDateStr != 'null' &&
                        cremationDateStr != 'NULL'
                    ? cremationDateStr
                    : null;
                // Extract cremation time from multiple possible fields
                final cremationTimeRaw =
                    map['last_time'] ??
                    map['cremation_time'] ??
                    map['cremationTime'] ??
                    '';
                final cremationTimeStr = cremationTimeRaw.toString().trim();
                final cremationTimeValue =
                    cremationTimeStr.isNotEmpty &&
                        cremationTimeStr != 'null' &&
                        cremationTimeStr != 'NULL'
                    ? cremationTimeStr
                    : null;

                return Post(
                  id: (map['id'] ?? map['post_id'] ?? '').toString(),
                  name: (map['customer_name'] ?? 'User').toString(),
                  fullName: (map['customer_name'] ?? 'User').toString(),
                  time: (map['created_at'] ?? map['createdAt'] ?? '')
                      .toString(),
                  // yearofbirth: (map['year_of_birth'] ?? ''),
                  yearofdeath: (map['year_of_death'] ?? ''),
                  avatar: avatarUrl.isEmpty
                      ? 'assets/images/image.png'
                      : avatarUrl,
                  content: (map['content'] ?? '').toString(),
                  mediaPath: mediaUrl,
                  location: (map['location'] ?? '').toString(),
                  burriedlocation: (map['burried_location'] ?? '').toString(),

                  likes: 0,
                  comments: map['comments'] is List
                      ? List.from(map['comments'])
                      : const [],
                  isLiked: false,
                  isVideo:
                      mediaUrl.toLowerCase().endsWith('.mp4') ||
                      mediaUrl.toLowerCase().endsWith('.mov') ||
                      mediaUrl.toLowerCase().endsWith('.webm'),
                  cremationDate: cremationDateValue,
                  cremationTime: cremationTimeValue,
                );
              }
            })
            .cast<Post>()
            .toList();

        setState(() {
          postHistory = list;
          _isLoading = false;
        });

        // Debug: confirm IDs
        if (postHistory.isNotEmpty) {
          debugPrint(
            'PostHistory fetched ${postHistory.length} posts. sample id => "${postHistory[0].id}"',
          );
        } else {
          debugPrint('PostHistory: no posts returned from API.');
        }
      } else {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load post history: ${response.statusCode}';
        });
      }
    } catch (e) {
      //setState(() {
      _isLoading = false;
      _errorMessage = 'Error: ${e.toString()}';
      //});
    }
  }

  String buildFileUrl(String? filePath) {
    if (filePath == null || filePath.trim().isEmpty) return '';
    final p = filePath.trim();
    if (p.startsWith('http')) return p;
    final cleaned = p.startsWith('/') ? p.substring(1) : p;
    return 'baseUrl/$cleaned';
  }

  Future<void> _openLocationInMaps(String locationQuery) async {
    final Uri mapsUri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(locationQuery)}',
    );
    final bool launched = await launchUrl(
      mapsUri,
      mode: LaunchMode.externalApplication,
    );
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open Google Maps')),
      );
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontSize: 14)),

        backgroundColor: Colors.blueAccent,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // NEW: helper to open the same comment bottom sheet as HomeScreen
  void _showCommentDrawerForPost(Post post) {
    debugPrint('Opening comments for post.id => "${post.id}"');
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return CommentsScreen(
          post: post,
          onCommentAdded: (comment) {
            // refresh to update counts (or update item in-place)
            fetchPostHistory();
          },
        );
      },
    );
  }

  void _showShareOptions(Post post) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,

      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (BuildContext context) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: ShareScreen(post: post),
        );
      },
    );
  }

  // Open full edit screen and refresh on success
  void _onEditPost(Post post) async {
    final updated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => EditPostScreen(post: post)),
    );
    if (updated == true) {
      await fetchPostHistory();
    }
  }

  // edit API moved into EditPostScreen

  void _onDeletePost(Post post) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Post'),
        content: const Text('Are you sure you want to delete this post?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    final success = await _deletePostApi(post.id);
    if (success) {
      setState(() => postHistory.removeWhere((p) => p.id == post.id));
      _showSnackBar('Post deleted.');
    } else {
      _showSnackBar('Failed to delete post.');
    }
  }

  Future<bool> _deletePostApi(String postId) async {
    const String apiUrl = 'baseUrl/delete-customer-post.php';
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token') ?? '';
      final payload = {'post_id': postId};
      debugPrint('[DELETE] Sending: ${jsonEncode(payload)}');
      final response = await http.post(
        Uri.parse(apiUrl),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(payload),
      );
      debugPrint('[DELETE] Response status: ${response.statusCode}');
      debugPrint('[DELETE] Response body: ${response.body}');
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == 'success') return true;
        if (data['message'] != null) {
          _showSnackBar('Delete failed: ' + data['message']);
        }
        return false;
      }
      _showSnackBar('Delete failed: Server error ${response.statusCode}');
      return false;
    } catch (e) {
      debugPrint('[DELETE] Exception: $e');
      _showSnackBar('Delete failed: Network error');
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color.fromARGB(255, 35, 40, 43),
        title: const Text(
          "My Posts",
          style: TextStyle(
            color: Color(0xFFFFE066),
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
        iconTheme: const IconThemeData(color: Color(0xFFFFE066)),

        //   actions: [
        //     IconButton(
        //       icon: const Icon(Icons.logout),
        //    onPressed: () {
        //   showDialog(
        //     context: context,
        //     builder: (context) => AlertDialog(
        //       title: const Text("Logout"),
        //       content: const Text("Are you sure you want to logout?"),
        //       actions: [
        //         TextButton(
        //           onPressed: () => Navigator.pop(context),
        //           child: const Text("Cancel"),
        //         ),
        //         TextButton(
        //           onPressed: () async {
        //             Navigator.pop(context);
        //             //await _logout(context);
        //           },
        //           child: const Text("Logout"),
        //         ),
        //       ],
        //     ),
        //   );
        // },
        //     ),
        //   ],
      ),
      // total my post screen background color
      backgroundColor: Color.fromARGB(255, 35, 40, 43),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
          ? Center(
              child: Text(
                _errorMessage!,
                style: const TextStyle(color: Colors.red),
              ),
            )
          : postHistory.isEmpty
          ? const Center(
              child: Text(
                'No post history available',
                style: TextStyle(color: Colors.white, fontSize: 16),
              ),
            )
          : RefreshIndicator(
              onRefresh: fetchPostHistory,
              child: ListView.builder(
                itemCount: postHistory.length,
                itemBuilder: (context, i) =>
                    _buildPostHistoryItem(postHistory[i]),
              ),
            ),
    );
  }

  Widget _buildPostHistoryItem(Post post) {
    final displayName = post.fullName.isNotEmpty == true
        ? post.fullName
        : 'You';
    final timeText = post.createdAt != null
        ? _getTimeAgo(post.createdAt)
        : 'Unknown time';

    return Card(
      // my post screen post card background color
      color: Color(0xFF1B1F22),
      //margin: const EdgeInsets.only(top: 10, left: 12, right: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: Color(0xFFFFE066),
                  child: Text(
                    (displayName.isNotEmpty
                        ? displayName[0].toUpperCase()
                        : "U"),
                    style: const TextStyle(
                      color: Colors.black,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),

                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          // my post screen post person name text color
                          color: Colors.white,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        timeText,
                        // my post screen post time text color
                        style: TextStyle(color: Colors.white, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                // Added 3-dots popup menu / removed 'Active' badge
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert, color: Color(0xFFFFE066)),
                  onSelected: (String value) {
                    if (value == 'edit') {
                      // TODO: Add edit navigation logic
                      _onEditPost(post);
                    } else if (value == 'delete') {
                      // TODO: Add delete logic
                      _onDeletePost(post);
                    }
                  },
                  itemBuilder: (BuildContext context) =>
                      <PopupMenuEntry<String>>[
                        const PopupMenuItem<String>(
                          value: 'edit',
                          child: Text('Edit'),
                        ),
                        const PopupMenuItem<String>(
                          value: 'delete',
                          child: Text('Delete'),
                        ),
                      ],
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Cremation Date Display
            Builder(
              builder: (context) {
                final cremationDate = post.cremationDate;
                if (cremationDate != null &&
                    cremationDate.trim().isNotEmpty &&
                    cremationDate != 'null') {
                  final formattedDate = formatCremationDateGlobal(
                    cremationDate,
                  );
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      // home screen salat al my App background color
                      color: const Color.fromARGB(255, 35, 40, 43),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.grey),
                    ),
                    child: Row(
                      children: [
                        // my post screen salat al my App icon color
                        Icon(
                          Icons.event,
                          color: Color.fromARGB(255, 255, 204, 0),
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            (() {
                              final t = post.cremationTime;
                              if (t != null &&
                                  t.trim().isNotEmpty &&
                                  t != 'null') {
                                return 'Salat al my App: $formattedDate • $t';
                              }
                              return 'Salat al my App: $formattedDate';
                            })(),
                            style: TextStyle(
                              // home screen salat al my App text color
                              color: _isCremationPast(cremationDate)
                                  ? Colors.red
                                  : Colors.green,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }
                return const SizedBox.shrink();
              },
            ),

            const SizedBox(height: 12),

            // Mandatory dua banner (always at top of post body)
            const _InnaLillahiBanner(),

            const SizedBox(height: 10),

            // Content
            // if (post.content.isNotEmpty == true)
            //   Text(
            //     post.content,
            //     maxLines: 8,
            //     overflow: TextOverflow.ellipsis,
            //     // post content text color
            //     style: const TextStyle(color: Colors.white),
            //   ),
            // if (post.content.isNotEmpty == true) const SizedBox(height: 10),

            // Media
            if (post.mediaPath.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: post.isVideo
                    ? _VideoPreviewWidget(filePath: post.mediaPath)
                    : _FramedPostImage(
                        imagePath: post.mediaPath,
                        //   isLocal: isLocal,
                        caption: post.name,
                        //   birthyear: post.yearofbirth,
                        deathyear: post.yearofdeath,
                        cremationDate: post.cremationDate,
                        cremationTime: post.cremationTime,

                        location: post.location,
                        onLocationTap: () => _openLocationInMaps(post.location),
                      ),
              ),

            const SizedBox(height: 10),
            if (post.content.isNotEmpty == true)
              Text(
                post.content,
                maxLines: 8,
                overflow: TextOverflow.ellipsis,
                // post content text color
                style: const TextStyle(color: Colors.white),
              ),
            if (post.content.isNotEmpty == true) const SizedBox(height: 10),

            const SizedBox(height: 10),
            // Location
            if (post.location.isNotEmpty == true)
              InkWell(
                onTap: () => _openLocationInMaps(post.location),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    // location container box background color
                    color: const Color.fromARGB(255, 35, 40, 43),
                    borderRadius: BorderRadius.circular(8),
                    // location container box border color
                    border: Border.all(color: Colors.grey[300]!),
                  ),
                  child: Row(
                    children: [
                      // location icon color
                      Icon(
                        Icons.location_on,
                        color: Color(0xFFFFE066),
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          post.location,
                          style: TextStyle(
                            // location text color
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(
                        Icons.open_in_new,
                        size: 16,
                        color: Color(0xFFFFE066),
                      ),
                    ],
                  ),
                ),
              ),

            const SizedBox(height: 6),

            // Actions
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                InkWell(
                  // changed to open the comment sheet and print debug info
                  onTap: () {
                    debugPrint(
                      'View Comments tapped for post.id => "${post.id}"',
                    );
                    _showCommentDrawerForPost(post);
                  },
                  child: Row(
                    children: const [
                      Icon(Icons.comment_outlined, color: Color(0xFFFFE066)),
                      SizedBox(width: 6),
                      Text(
                        'Duas',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),

                InkWell(
                  onTap: () => _showShareOptions(post),
                  child: const Row(
                    children: [
                      Icon(Icons.share, color: Color(0xFFFFE066)),
                      SizedBox(width: 5),
                      Text(
                        "Share",
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  bool _isCremationPast(String? dateStr) {
    if (dateStr == null) return false;
    final s = dateStr.trim();
    if (s.isEmpty || s.toLowerCase() == 'null') return false;
    DateTime? dt = DateTime.tryParse(s);
    if (dt != null) {
      final local = dt.isUtc ? dt.toLocal() : dt;
      return local.isBefore(DateTime.now());
    }
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(s);
    if (m != null) {
      final y = int.tryParse(m.group(1) ?? '');
      final mo = int.tryParse(m.group(2) ?? '');
      final d = int.tryParse(m.group(3) ?? '');
      if (y != null && mo != null && d != null) {
        final dateOnly = DateTime(y, mo, d);
        final now = DateTime.now();
        final todayDate = DateTime(now.year, now.month, now.day);
        return dateOnly.isBefore(todayDate);
      }
    }
    return false;
  }

  String _getTimeAgo(DateTime? dateTime) {
    if (dateTime == null) return 'unknown time ago';
    final diff = DateTime.now().difference(dateTime);
    if (diff.inDays > 365) return '${(diff.inDays / 365).floor()} years ago';
    if (diff.inDays > 30) return '${(diff.inDays / 30).floor()} months ago';
    if (diff.inDays > 0) return '${diff.inDays} days ago';
    if (diff.inHours > 0) return '${diff.inHours} hours ago';
    if (diff.inMinutes > 0) return '${diff.inMinutes} minutes ago';
    return 'just now';
  }
}

// Global helper functions for cremation date formatting
String formatCremationDateGlobal(String? dateStr) {
  if (dateStr == null || dateStr.trim().isEmpty) return '';
  try {
    final date = DateTime.parse(dateStr.trim());
    final months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'June',
      'July',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  } catch (e) {
    return dateStr;
  }
}

bool isCremationPastGlobal(String? dateStr) {
  if (dateStr == null) return false;
  final s = dateStr.trim();
  if (s.isEmpty || s.toLowerCase() == 'null') return false;
  DateTime? dt = DateTime.tryParse(s);
  if (dt != null) {
    final local = dt.isUtc ? dt.toLocal() : dt;
    return local.isBefore(DateTime.now());
  }
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(s);
  if (m != null) {
    final y = int.tryParse(m.group(1) ?? '');
    final mo = int.tryParse(m.group(2) ?? '');
    final d = int.tryParse(m.group(3) ?? '');
    if (y != null && mo != null && d != null) {
      final dateOnly = DateTime(y, mo, d);
      final now = DateTime.now();
      final todayDate = DateTime(now.year, now.month, now.day);
      return dateOnly.isBefore(todayDate);
    }
  }
  return false;
}

/// Format a cremation time string into a user-friendly 12-hour form, e.g. `3:45 PM`.
String formatCremationTimeGlobal(String? raw) {
  if (raw == null) return '';
  final s = raw.trim();
  if (s.isEmpty || s.toLowerCase() == 'null') return '';

  // Already in AM/PM form like '3:45 PM' (case-insensitive)
  // ignore: valid_regexps
  final ampmMatch = RegExp(r'(?i)^(\d{1,2}):(\d{2})\s*(am|pm)\$').firstMatch(s);
  if (ampmMatch != null) {
    final hh = int.tryParse(ampmMatch.group(1) ?? '');
    final mm = (ampmMatch.group(2) ?? '00').padLeft(2, '0');
    final period = (ampmMatch.group(3) ?? '').toUpperCase();
    if (hh != null) return '$hh:$mm $period';
  }

  // ISO / full datetime parse
  DateTime? dt = DateTime.tryParse(s);
  if (dt != null) {
    final h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final mm = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour < 12 ? 'AM' : 'PM';
    return '$h12:$mm $period';
  }

  // Common 'YYYY-MM-DD HH:mm[:ss]' or 'YYYY-MM-DDTHH:mm[:ss]' formats
  final match = RegExp(
    r'^(?:\d{4}-\d{2}-\d{2})[ T](\d{2}):(\d{2})(?::\d{2})?\$',
  ).firstMatch(s);
  if (match != null) {
    final hh24 = int.tryParse(match.group(1) ?? '');
    final mm = (match.group(2) ?? '00').padLeft(2, '0');
    if (hh24 != null) {
      final h12 = hh24 % 12 == 0 ? 12 : hh24 % 12;
      final period = hh24 < 12 ? 'AM' : 'PM';
      return '$h12:$mm $period';
    }
  }

  // 24-hour time like '14:30' or '4:05'
  final hm = RegExp(r'^(\d{1,2}):(\d{2})\$').firstMatch(s);
  if (hm != null) {
    final hh24 = int.tryParse(hm.group(1) ?? '');
    final mm = (hm.group(2) ?? '00').padLeft(2, '0');
    if (hh24 != null) {
      final h12 = hh24 % 12 == 0 ? 12 : hh24 % 12;
      final period = hh24 < 12 ? 'AM' : 'PM';
      return '$h12:$mm $period';
    }
  }

  // Fallback: return original trimmed string
  return s;
}

class _VideoPreviewWidget extends StatefulWidget {
  final String filePath;
  const _VideoPreviewWidget({required this.filePath});
  @override
  State<_VideoPreviewWidget> createState() => _VideoPreviewWidgetState();
}

class _VideoPreviewWidgetState extends State<_VideoPreviewWidget> {
  late VideoPlayerController _controller;
  bool _isInitialized = false;

  @override
  void initState() {
    super.initState();
    // Check if it's a network URL or local file
    if (widget.filePath.startsWith('http://') ||
        widget.filePath.startsWith('https://')) {
      _controller = VideoPlayerController.networkUrl(
        Uri.parse(widget.filePath),
      );
    } else {
      _controller = VideoPlayerController.file(File(widget.filePath));
    }
    _controller.initialize().then((_) {
      if (mounted) {
        setState(() {
          _isInitialized = true;
        });
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInitialized) {
      return SizedBox(
        height: 300,
        // color: Colors.white,
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    return Stack(
      alignment: Alignment.center,
      children: [
        AspectRatio(
          aspectRatio: _controller.value.aspectRatio,
          child: VideoPlayer(_controller),
        ),
        IconButton(
          icon: Icon(
            _controller.value.isPlaying
                ? Icons.pause_circle
                : Icons.play_circle,
            color: Colors.white,
            size: 50,
          ),
          onPressed: () {
            setState(() {
              _controller.value.isPlaying
                  ? _controller.pause()
                  : _controller.play();
            });
          },
        ),
      ],
    );
  }
}

class _OptimizedImageWidget extends StatelessWidget {
  final String imagePath;

  const _OptimizedImageWidget({required this.imagePath});

  @override
  Widget build(BuildContext context) {
    final String finalUrl = (() {
      final p = imagePath.trim();
      if (p.startsWith('http://') || p.startsWith('https://')) return p;

      String cleaned = p.startsWith('/') ? p.substring(1) : p;
      if (!cleaned.contains('/')) {
        cleaned = 'api/uploads/posts/$cleaned';
      }
      return 'baseUrl/$cleaned';
    })();

    return Image.network(
      finalUrl,
      fit: BoxFit.cover,
      width: double.infinity,
      height: 300,
      errorBuilder: (context, error, stackTrace) {
        return Container(
          height: 300,
          color: Colors.grey[300],
          child: const Center(child: Icon(Icons.error, color: Colors.red)),
        );
      },
    );
  }
}

class _FramedPostImage extends StatelessWidget {
  final String imagePath;

  /// final bool isLocal;
  final String? caption;
  //final int? birthyear;
  final int? deathyear;
  final String? cremationDate;
  final String? cremationTime;
  // final String? postId;
  final String? location;
  final VoidCallback? onLocationTap;

  const _FramedPostImage({
    required this.imagePath,
    //  required this.isLocal,
    this.caption,
    this.deathyear,
    this.cremationDate,
    this.cremationTime,
    //this.postId,
    this.location,
    this.onLocationTap,
  });

  @override
  Widget build(BuildContext context) {
    const double containerHeight = 447;
    const double portraitDiameter = 208.5;

    return SizedBox(
      width: double.infinity,
      height: containerHeight,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: Image.asset('assets/images/ja.png', fit: BoxFit.cover),
          ),
          Positioned(
            top: 84, // LOWER VALUE = MOVE UP, HIGHER = MOVE DOWN
            right: 58.75,
            child: SizedBox(
              width: portraitDiameter,
              height: portraitDiameter,
              child: ClipOval(
                child: _OptimizedImageWidget(
                  imagePath: imagePath,
                  //  isLocal: isLocal,
                ),
              ),
            ),
          ),

          Positioned.fill(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                SizedBox(height: 330), // adjust according to your frame
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          caption ?? "",
                          textAlign: TextAlign.center,
                          style: GoogleFonts.ibarraRealNova(
                            fontStyle: FontStyle.italic,
                            //  fontFamily: "Cinzel",
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: Colors.black,
                            letterSpacing: 1.2,
                            height: 1.2,
                          ),
                        ),

                        SizedBox(height: 8),

                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            // Text(
                            //   "${birthyear ?? ''} -",
                            //   textAlign: TextAlign.center,
                            //   style: GoogleFonts.ibarraRealNova(
                            //     fontStyle: FontStyle.italic,

                            //     fontSize: 17,
                            //     fontWeight: FontWeight.bold,
                            //     color: Colors.black,
                            //     letterSpacing: 1.2,
                            //     height: 1.2,
                            //   ),
                            // ),
                            // const SizedBox(width: 10),
                            Text(
                              "${deathyear ?? ''}",
                              textAlign: TextAlign.center,
                              style: GoogleFonts.ibarraRealNova(
                                fontStyle: FontStyle.italic,
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: Colors.black,
                                letterSpacing: 1.2,
                                height: 1.2,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),

                        SizedBox(
                          //width: double.infinity,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(left: 18),
                                child: Stack(
                                  alignment: Alignment
                                      .center, // text appears at center of ribbon
                                  children: [
                                    Image.asset(
                                      "assets/images/ribbon.png",
                                      width: 125,
                                      height: 47,
                                      fit: BoxFit.contain,
                                    ),
                                    Text(
                                      "  My App",
                                      style: GoogleFonts.ibarraRealNova(
                                        fontStyle: FontStyle.italic,

                                        fontSize: 22,
                                        fontWeight: FontWeight.bold,
                                        color: Colors
                                            .black, // adjust for your ribbon color
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              const SizedBox(width: 1),

                              // Rest of your cremation container
                              Builder(
                                builder: (context) {
                                  final cremationDate = this.cremationDate;
                                  if (cremationDate != null &&
                                      cremationDate.trim().isNotEmpty &&
                                      cremationDate != 'null') {
                                    formatCremationDateGlobal(cremationDate);
                                    return Expanded(
                                      child: Container(
                                        // margin: const EdgeInsets.only(
                                        //   bottom: 8,
                                        // ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 2,
                                          vertical: 8,
                                        ),
                                        // decoration: BoxDecoration(
                                        //   // home screen salat al my App background color
                                        //   color: const Color.fromARGB(
                                        //       255, 35, 40, 43),
                                        //   borderRadius:
                                        //       BorderRadius.circular(8),
                                        //   border:
                                        //       Border.all(color: Colors.grey),
                                        // ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            // my post screen salat al my App icon color
                                            // Icon(
                                            //   Icons.event,
                                            //   color: Color.fromARGB(
                                            //       255, 255, 204, 0),
                                            //   size: 18,
                                            // ),
                                            //const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                (() {
                                                  final t = cremationTime;
                                                  final dateText =
                                                      _formatCremationDate(
                                                        cremationDate,
                                                      );
                                                  if (t != null &&
                                                      t.trim().isNotEmpty &&
                                                      t.toLowerCase() !=
                                                          'null') {
                                                    return ' $dateText . $t';
                                                  }
                                                  return ' $dateText';
                                                })(),
                                                style:
                                                    GoogleFonts.ibarraRealNova(
                                                      fontStyle:
                                                          FontStyle.italic,
                                                      fontSize: 14,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      color: Colors.black,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  }
                                  return const SizedBox.shrink();
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _formatCremationDate(String? dateStr) {
  if (dateStr == null || dateStr.trim().isEmpty) return '';
  try {
    final date = DateTime.parse(dateStr.trim());
    final months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'June',
      'July',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  } catch (_) {
    return dateStr;
  }
}

class _InnaLillahiBanner extends StatelessWidget {
  const _InnaLillahiBanner();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          'إِنَّا لِلَّهِ وَإِنَّآ إِلَيْهِ رَٰجِعُونَ',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: Color(0xFFFFE066),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Inna lillahi wa inna ilayhi raji\'un',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            color: Colors.white,
            fontStyle: FontStyle.italic,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Surely to Allah we belong and to Him we will all return.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: Colors.white),
        ),
      ],
    );
  }
}
