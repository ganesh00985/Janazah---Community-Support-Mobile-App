import 'dart:io';
import 'dart:convert';
import 'package:my App/login_screen.dart';
import 'package:my App/screens/help_suppport_screeen.dart';
import 'package:my App/screens/privacy_policy.dart';
import 'package:my App/screens/profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/post.dart';
import 'comments_screen.dart';
import 'donate_screen.dart';
import 'share_screen.dart';
import 'post_history_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // current user name (read from prefs / profile api)
  String? _userName;
  final String profileApi = "baseUrl/get-customer-profile.php";

  List<Post> posts = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMorePosts = true;
  int _currentPage = 1;
  final int _postsPerPage = 16;
  final ScrollController _scrollController = ScrollController();
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    fetchPosts();
    _loadUserNameFromPrefs();
    _fetchAndStoreUserName();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  // Safely call setState only when the State object is still mounted.
  void _safeSetState(VoidCallback fn) {
    if (!mounted) return;
    setState(fn);
  }

  void _onScroll() {
    // Only load more if we have a valid scroll position and not on initial load
    if (_scrollController.hasClients &&
        _scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 200 &&
        !_isLoadingMore &&
        _hasMorePosts &&
        !_isLoading &&
        posts.isNotEmpty &&
        _currentPage > 0) {
      debugPrint('[HomeScreen] Loading more posts, page: $_currentPage');
      loadMorePosts();
    }
  }

  /// read previously‑saved name so drawer can display immediately
  Future<void> _loadUserNameFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString('user_name');
    if (name != null && name.isNotEmpty) {
      _safeSetState(() {
        _userName = name;
      });
    }
  }

  /// contact profile API once to refresh the name; also writes prefs
  Future<void> _fetchAndStoreUserName() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token');
      if (token == null) return;

      final resp = await http.get(
        Uri.parse(profileApi),
        headers: {
          "Content-Type": "application/json",
          "Authorization": "Bearer $token",
        },
      );
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body);
        if (data["status"] == "success" || data["success"] == true) {
          final name = (data["data"] ?? data)["name"] as String?;
          if (name != null && name.isNotEmpty) {
            prefs.setString('user_name', name);
            _safeSetState(() {
              _userName = name;
            });
          }
        }
      }
    } catch (_) {
      // ignore errors; drawer uses whatever is already stored
    }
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

  String buildFileUrl(String? filePath) {
    if (filePath == null) return '';
    final p = filePath.trim();
    if (p.isEmpty) return '';
    if (p.startsWith('http://') || p.startsWith('https://')) return p;
    final cleaned = p.startsWith('/') ? p.substring(1) : p;
    return 'baseUrl/$cleaned';
  }

  String formatCremationDate(String? dateStr) {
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
        'Sept',
        'Oct',
        'Nov',
        'Dec',
      ];
      return '${months[date.month - 1]} ${date.day}, ${date.year}';
    } catch (e) {
      // If parsing fails, return the original string
      return dateStr;
    }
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

  Future<void> fetchPosts({bool refresh = false}) async {
    if (refresh) {
      _safeSetState(() {
        _currentPage = 1;
        _hasMorePosts = true;
        posts.clear();
        _errorMessage = null;
      });
    }

    const apiUrl = 'baseUrl/get-all-posts.php';
    _safeSetState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token') ?? '';

      // Build URL with pagination parameters
      final uri = Uri.parse(apiUrl).replace(
        queryParameters: {
          'page': _currentPage.toString(),
          'limit': _postsPerPage.toString(),
        },
      );

      final resp = await http
          .get(
            uri,
            headers: {
              'Accept': 'application/json',
              if (token.isNotEmpty) 'Authorization': 'Bearer $token',
            },
          )
          .timeout(const Duration(seconds: 30));

      if (resp.statusCode == 401) {
        _safeSetState(() {
          _errorMessage = 'Session expired. Please log in again.';
          _isLoading = false;
        });
        return;
      }

      if (resp.statusCode == 403) {
        _safeSetState(() {
          _errorMessage =
              'Access denied. You don\'t have permission to view posts.';
          _isLoading = false;
        });
        return;
      }

      if (resp.statusCode == 404) {
        _safeSetState(() {
          _errorMessage = 'API endpoint not found. Please contact support.';
          _isLoading = false;
        });
        return;
      }

      if (resp.statusCode == 500) {
        _safeSetState(() {
          _errorMessage = 'Server error. Please try again later.';
          _isLoading = false;
        });
        return;
      }

      if (resp.statusCode != 200) {
        _safeSetState(() {
          _errorMessage =
              'Failed to load posts. Server returned error ${resp.statusCode}.';
          _isLoading = false;
        });
        return;
      }

      Map<String, dynamic> data;
      try {
        data = jsonDecode(resp.body);
      } catch (e) {
        _safeSetState(() {
          _errorMessage = 'Invalid response from server. Please try again.';
          _isLoading = false;
        });
        return;
      }

      if (data['status'] == 'success' && data['data'] is List) {
        final List<dynamic> list = data['data'];

        debugPrint(
          '[HomeScreen] fetchPosts: Page $_currentPage, Received ${list.length} posts',
        );

        // Check if we got no posts or fewer posts than requested (end of list)
        if (list.isEmpty || list.length < _postsPerPage) {
          _hasMorePosts = false;
          debugPrint(
            '[HomeScreen] Reached end of posts (empty: ${list.isEmpty}, less than $_postsPerPage: ${list.length < _postsPerPage})',
          );
        }

        // If we got no posts on first page, it's actually empty (not an error)
        if (list.isEmpty && _currentPage == 1) {
          _safeSetState(() {
            _isLoading = false;
            _hasMorePosts = false;
            _errorMessage = null; // No error, just no posts exist
          });
          return;
        }

        // If we got no posts on subsequent pages, we've reached the end
        if (list.isEmpty) {
          _safeSetState(() {
            _isLoading = false;
            _hasMorePosts = false;
          });
          return;
        }

        final fetched = list.map((item) {
          final m = item as Map<String, dynamic>;
          final mediaUrl = buildFileUrl(m['file_path'] as String?);
          final avatarUrl = buildFileUrl(
            m['customer_profile_photo'] as String?,
          );
          // Extract cremation_date - try multiple field name variations
          final cremationDateRaw =
              m['last_date'] ??
              m['cremationDate'] ??
              m['cremation_date_time'] ??
              '';
          final cremationDateStr = cremationDateRaw.toString().trim();
          final cremationDateValue =
              cremationDateStr.isNotEmpty &&
                  cremationDateStr != 'null' &&
                  cremationDateStr != 'NULL'
              ? cremationDateStr
              : null;

          // Extract or derive cremation_time
          String? cremationTimeValue;
          final rawTime = (m['cremation_time'] ?? m['last_time'] ?? '')
              .toString()
              .trim();
          if (rawTime.isNotEmpty && rawTime.toLowerCase() != 'null') {
            cremationTimeValue = rawTime;
          } else if (cremationDateValue != null) {
            // Try to derive time from last_date if it contains time
            DateTime? parsed = DateTime.tryParse(cremationDateValue);
            if (parsed == null) {
              final match = RegExp(
                r'^\d{4}-\d{2}-\d{2}[ T](\d{2}):(\d{2})(?::\d{2})?$',
              ).firstMatch(cremationDateValue);
              if (match != null) {
                final hh24 = int.tryParse(match.group(1) ?? '');
                final mm = int.tryParse(match.group(2) ?? '');
                if (hh24 != null && mm != null) {
                  final hour12 = (hh24 % 12 == 0) ? 12 : (hh24 % 12);
                  final minuteStr = mm.toString().padLeft(2, '0');
                  final period = hh24 < 12 ? 'AM' : 'PM';
                  cremationTimeValue = '$hour12:$minuteStr $period';
                }
              }
            } else {
              final hh = parsed.hour % 12 == 0 ? 12 : parsed.hour % 12;
              final mm = parsed.minute.toString().padLeft(2, '0');
              final period = parsed.hour < 12 ? 'AM' : 'PM';
              cremationTimeValue = '$hh:$mm $period';
            }
          }

          // Debug logging
          if (cremationDateValue != null) {
            debugPrint(
              '[HomeScreen] Found cremation_date for post ${m['post_id']}: $cremationDateValue',
            );
          } else {
            debugPrint(
              '[HomeScreen] No cremation_date for post ${m['post_id']}. Available keys: ${m.keys.toList()}',
            );
          }

          return Post(
            id: (m['post_id'] ?? '').toString(),
            name: (m['customer_name'] ?? 'User').toString(),
            fullName: (m['full_name'] ?? '')
                .toString(), // NEW: preserve full_name separately
            //  yearofbirth: (m['year_of_birth'] ?? 2000),
            yearofdeath: (m['year_of_death'] ?? 2025),
            time: (m['created_at'] ?? '').toString(),
            avatar: avatarUrl.isEmpty ? 'assets/images/image.png' : avatarUrl,
            content: (m['content'] ?? '').toString(),
            mediaPath: mediaUrl,
            location: (m['location'] ?? '').toString(),
            burriedlocation: (m['burried_location'] ?? '').toString(),

            likes: 0,
            comments: const [],
            isLiked: false,
            isVideo:
                mediaUrl.toLowerCase().endsWith('.mp4') ||
                mediaUrl.toLowerCase().endsWith('.mov') ||
                mediaUrl.toLowerCase().endsWith('.m4v') ||
                mediaUrl.toLowerCase().endsWith('.avi') ||
                mediaUrl.toLowerCase().endsWith('.webm'),
            cremationDate: cremationDateValue,
            cremationTime: cremationTimeValue,
          );
        }).toList();

        _safeSetState(() {
          if (refresh || _currentPage == 1) {
            posts = fetched.cast<Post>();
          } else {
            // Filter out duplicates by post ID before adding
            final existingIds = posts.map((p) => p.id).toSet();
            final newPosts = fetched
                .where((p) => !existingIds.contains(p.id))
                .cast<Post>()
                .toList();

            // Only add posts that don't already exist
            posts.addAll(newPosts);
            // If no new posts were added, we've reached the end
            if (newPosts.isEmpty) {
              _hasMorePosts = false;
              debugPrint(
                '[HomeScreen] No new posts in initial fetch, stopping pagination',
              );
            }
          }
          _isLoading = false;
          _errorMessage = null; // Clear any previous errors
        });
      } else {
        // API returned error status
        final errorMsg =
            data['message']?.toString() ??
            'Failed to load posts. Please try again.';
        _safeSetState(() {
          _isLoading = false;
          _hasMorePosts = false;
          _errorMessage = errorMsg;
        });
      }
    } catch (e) {
      String errorMsg;
      if (e.toString().contains('TimeoutException') ||
          e.toString().contains('timeout')) {
        errorMsg =
            'Request timeout. Please check your internet connection and try again.';
      } else if (e.toString().contains('SocketException') ||
          e.toString().contains('Network is unreachable')) {
        errorMsg =
            'No internet connection. Please check your network and try again.';
      } else if (e.toString().contains('FormatException')) {
        errorMsg = 'Invalid data received from server. Please try again.';
      } else {
        errorMsg = 'Error loading posts: ${e.toString()}';
      }

      _safeSetState(() {
        _isLoading = false;
        _errorMessage = errorMsg;
      });

      debugPrint('[HomeScreen] Error fetching posts: $e');
    }
  }

  Future<void> loadMorePosts() async {
    if (_isLoadingMore || !_hasMorePosts) return;

    _safeSetState(() {
      _isLoadingMore = true;
      _currentPage++;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token') ?? '';

      final uri = Uri.parse('baseUrl/get-all-posts.php').replace(
        queryParameters: {
          'page': _currentPage.toString(),
          'limit': _postsPerPage.toString(),
        },
      );

      final resp = await http.get(
        uri,
        headers: {
          'Accept': 'application/json',
          if (token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
      );

      if (resp.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(resp.body);
        if (data['status'] == 'success' && data['data'] is List) {
          final List<dynamic> list = data['data'];

          debugPrint(
            '[HomeScreen] loadMorePosts: Page $_currentPage, Received ${list.length} posts, Current total: ${posts.length}',
          );

          // Check if we got no posts or fewer posts than requested (end of list)
          if (list.isEmpty || list.length < _postsPerPage) {
            _hasMorePosts = false;
            debugPrint(
              '[HomeScreen] Reached end of posts (empty: ${list.isEmpty}, less than $_postsPerPage: ${list.length < _postsPerPage})',
            );
          }

          // If we got no posts, stop loading more
          if (list.isEmpty) {
            _safeSetState(() {
              _hasMorePosts = false;
              _isLoadingMore = false;
            });
            return;
          }

          final fetched = list.map((item) {
            final m = item as Map<String, dynamic>;
            final mediaUrl = buildFileUrl(m['file_path'] as String?);
            final avatarUrl = buildFileUrl(
              m['customer_profile_photo'] as String?,
            );
            final cremationDateRaw =
                m['last_date'] ??
                m['cremationDate'] ??
                m['cremation_date_time'] ??
                '';
            final cremationDateStr = cremationDateRaw.toString().trim();
            final cremationDateValue =
                cremationDateStr.isNotEmpty &&
                    cremationDateStr != 'null' &&
                    cremationDateStr != 'NULL'
                ? cremationDateStr
                : null;

            // Extract or derive cremation_time
            String? cremationTimeValue;
            final rawTime = (m['cremation_time'] ?? m['last_time'] ?? '')
                .toString()
                .trim();
            if (rawTime.isNotEmpty && rawTime.toLowerCase() != 'null') {
              cremationTimeValue = rawTime;
            } else if (cremationDateValue != null) {
              DateTime? parsed = DateTime.tryParse(cremationDateValue);
              if (parsed == null) {
                final match = RegExp(
                  r'^\d{4}-\d{2}-\d{2}[ T](\d{2}):(\d{2})(?::\d{2})?$',
                ).firstMatch(cremationDateValue);
                if (match != null) {
                  final hh24 = int.tryParse(match.group(1) ?? '');
                  final mm = int.tryParse(match.group(2) ?? '');
                  if (hh24 != null && mm != null) {
                    final hour12 = (hh24 % 12 == 0) ? 12 : (hh24 % 12);
                    final minuteStr = mm.toString().padLeft(2, '0');
                    final period = hh24 < 12 ? 'AM' : 'PM';
                    cremationTimeValue = '$hour12:$minuteStr $period';
                  }
                }
              } else {
                final hh = parsed.hour % 12 == 0 ? 12 : parsed.hour % 12;
                final mm = parsed.minute.toString().padLeft(2, '0');
                final period = parsed.hour < 12 ? 'AM' : 'PM';
                cremationTimeValue = '$hh:$mm $period';
              }
            }

            return Post(
              id: (m['post_id'] ?? '').toString(),
              name: (m['customer_name'] ?? 'User').toString(),
              fullName: (m['full_name'] ?? '')
                  .toString(), // NEW: preserve full_name separately
              // yearofbirth:
              //     int.tryParse((m['year_of_birth'] ?? '').toString()) ?? 2000,
              yearofdeath:
                  int.tryParse((m['year_of_death'] ?? '').toString()) ??
                  DateTime.now().year,
              time: (m['created_at'] ?? '').toString(),
              avatar: avatarUrl.isEmpty ? 'assets/images/image.png' : avatarUrl,
              content: (m['content'] ?? '').toString(),
              mediaPath: mediaUrl,
              location: (m['location'] ?? '').toString(),
              burriedlocation: (m['burried_location'] ?? '').toString(),

              likes: 0,
              comments: const [],
              isLiked: false,
              isVideo:
                  mediaUrl.toLowerCase().endsWith('.mp4') ||
                  mediaUrl.toLowerCase().endsWith('.mov') ||
                  mediaUrl.toLowerCase().endsWith('.m4v') ||
                  mediaUrl.toLowerCase().endsWith('.avi') ||
                  mediaUrl.toLowerCase().endsWith('.webm'),
              cremationDate: cremationDateValue,
              cremationTime: cremationTimeValue,
            );
          }).toList();

          // Filter out duplicates by post ID before adding
          final existingIds = posts.map((p) => p.id).toSet();
          final newPosts = fetched
              .where((p) => !existingIds.contains(p.id))
              .cast<Post>()
              .toList();

          debugPrint(
            '[HomeScreen] After filtering duplicates: ${newPosts.length} new posts out of ${fetched.length} fetched',
          );

          _safeSetState(() {
            // Only add posts that don't already exist
            posts.addAll(newPosts);
            // If no new posts were added, we've reached the end (possibly API returned duplicates or wrapped around)
            if (newPosts.isEmpty) {
              _hasMorePosts = false;
              debugPrint(
                '[HomeScreen] No new posts found (all duplicates or API wrapped around), stopping pagination',
              );
            }
            _isLoadingMore = false;
          });
        } else {
          _safeSetState(() {
            _hasMorePosts = false;
            _isLoadingMore = false;
          });
        }
      } else {
        _safeSetState(() {
          _currentPage--; // Revert page increment on error
          _isLoadingMore = false;
        });
      }
    } catch (_) {
      _safeSetState(() {
        _currentPage--; // Revert page increment on error
        _isLoadingMore = false;
      });
    }
  }

  Future<int> fetchCommentCount(String postId) async {
    const apiUrl = 'baseUrl/get-comments.php';
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token') ?? '';
      final headers = {
        'Content-Type': 'application/json',
        if (token.isNotEmpty) 'Authorization': 'Bearer $token',
      };
      final resp = await http.post(
        Uri.parse(apiUrl),
        headers: headers,
        body: jsonEncode({'post_id': postId}),
      );
      // Robust parser to find the last object with 'comments'
      final objects = <String>[];
      final text = resp.body;
      int startIdx = 0;
      for (int i = 1; i < text.length; i++) {
        if (text[i] == '{' && text[i - 1] == '}') {
          objects.add(text.substring(startIdx, i));
          startIdx = i;
        }
      }
      objects.add(text.substring(startIdx));
      int count = 0;
      for (final objText in objects) {
        try {
          final obj = jsonDecode(objText);
          if (obj is Map && obj['total_comments'] != null) {
            count = int.tryParse(obj['total_comments'].toString()) ?? 0;
            break;
          } else if (obj is Map && obj['comments'] is List) {
            count = (obj['comments'] as List).length;
            break;
          }
        } catch (_) {}
      }
      return count;
    } catch (e) {
      return 0;
    }
  }

  void _showCommentDrawer(int postIndex) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return CommentsScreen(
          post: posts[postIndex],
          onCommentAdded: (Comment comment) {
            _safeSetState(() {
              // posts[postIndex].comments.add(comment);
            });
          },
        );
      },
    );
  }

  void _showShareOptions(Post post, int index) {
    showModalBottomSheet(
      context: context,
      // post share sheet background color
      backgroundColor: Colors.white,

      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (context) {
        return ShareScreen(post: post);
      },
    );
  }

  void _showDonateDrawer() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const DonateScreen()),
    );
  }

  /// show dialog allowing user to enter reason and send report for [post]
  void _showReportDialog(Post post) {
    final controller = TextEditingController();

    showDialog(
      context: context,
      builder: (context) {
        return Dialog(
          backgroundColor: const Color(0xFF2E3338),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                /// Title
                const Text(
                  "Report Post",
                  style: TextStyle(
                    color: Color(0xFFFFE066),
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 15),

                /// Description
                const Text(
                  "Please describe the issue clearly.",
                  style: TextStyle(color: Colors.white70),
                ),

                const SizedBox(height: 15),

                /// Input Field
                TextField(
                  controller: controller,
                  maxLines: 4,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: "Fake, fraud, wrong information...",
                    hintStyle: const TextStyle(color: Colors.white38),
                    filled: true,
                    fillColor: const Color(0xFF3A3F44),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                /// Buttons Row
                Row(
                  children: [
                    /// Cancel
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Colors.white24),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () => Navigator.pop(context),
                        child: const Text(
                          "Cancel",
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                    ),

                    const SizedBox(width: 10),

                    /// Send
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFFFE066),
                          foregroundColor: Colors.black,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () async {
                          final reason = controller.text.trim();

                          if (reason.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text("Please enter report reason"),
                              ),
                            );
                            return;
                          }

                          Navigator.pop(context);
                          await _submitReport(post.id, reason);
                        },
                        child: const Text(
                          "Send",
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _submitReport(String postId, String reason) async {
    if (reason.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a reason for the report.')),
      );
      return;
    }

    const reportApi = 'baseUrl/report-post.php';
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token') ?? '';
      final resp = await http
          .post(
            Uri.parse(reportApi),
            headers: {
              'Content-Type': 'application/json',
              if (token.isNotEmpty) 'Authorization': 'Bearer $token',
            },
            body: jsonEncode({'post_id': postId, 'reason': reason}),
          )
          .timeout(const Duration(seconds: 30));

      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body);
        if (data['status'] == 'success' || data['success'] == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Report submitted successfully.')),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(data['message'] ?? 'Failed to submit report.'),
            ),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Report failed (${resp.statusCode})')),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error submitting report: $e')));
    }
  }

  Widget _buildPostItem(Post post, int index) {
    final isLocal =
        post.mediaPath.isNotEmpty && !post.mediaPath.startsWith('http');

    // Create a future for comment count
    final Future<int> commentCountFuture = fetchCommentCount(post.id);
    // total post container background color
    return Container(
      color: Color.fromARGB(255, 35, 40, 43),

      margin: const EdgeInsets.only(top: 1),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          //  Post header
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: Color(0xFFFFE066),
                child: Text(
                  (post.name.isNotEmpty ? post.name.trim()[0] : '?')
                      .toUpperCase(),
                  style: const TextStyle(
                    // circle avatar text color
                    color: Colors.black,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              // const SizedBox(width: 8),
              // PopupMenuButton<String>(
              //   itemBuilder: (context) => [
              //     const PopupMenuItem(value: 'report', child: Text('Report')),
              //   ],
              //   onSelected: (value) {
              //     if (value == 'report') {
              //       _showReportDialog(post);
              //     }
              //   },
              //   icon: const Icon(Icons.more_vert, color: Color(0xFFFFE066)),
              // ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      post.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        // post name text color
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      (() {
                        final hasCremation =
                            post.cremationDate != null &&
                            post.cremationDate!.trim().isNotEmpty &&
                            post.cremationDate != 'null';
                        if (hasCremation) {
                          //  final formatted = formatCremationDate(post.cremationDate);
                          //  return '${post.time} • $formatted';
                        }
                        return post.time;
                      })(),
                      // this is post time text color
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<String>(
                itemBuilder: (context) => [
                  const PopupMenuItem(value: 'report', child: Text('Report')),
                ],
                onSelected: (value) {
                  if (value == 'report') {
                    _showReportDialog(post);
                  }
                },
                icon: const Icon(Icons.more_vert, color: Color(0xFFFFE066)),
              ),
            ],
          ),

          // Cremation Date Display
          Builder(
            builder: (context) {
              final cremationDate = post.cremationDate;
              if (cremationDate != null &&
                  cremationDate.trim().isNotEmpty &&
                  cremationDate != 'null') {
                final formattedDate = formatCremationDate(cremationDate);
                debugPrint(
                  '[HomeScreen] Displaying Salat al my App for post ${post.id}: $cremationDate -> $formattedDate',
                );
                return Container(
                  margin: const EdgeInsets.only(top: 12, bottom: 8),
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
                      // salat icon  color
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
              debugPrint(
                '[HomeScreen] Not displaying cremation date for post ${post.id}. Value: $cremationDate',
              );
              return const SizedBox.shrink();
            },
          ),

          const SizedBox(height: 12),

          // Mandatory dua banner (placed below content)
          const _InnaLillahiBanner(),

          // Post content
          const SizedBox(height: 10),

          // Media
          if (post.mediaPath.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: post.isVideo
                  ? _VideoPreviewWidget(filePath: post.mediaPath)
                  : _FramedPostImage(
                      imagePath: post.mediaPath,
                      isLocal: isLocal,
                      caption: post.fullName,
                      // birthyear: post.yearofbirth,
                      deathyear: post.yearofdeath,
                      cremationDate: post.cremationDate,
                      cremationTime: post.cremationTime,

                      location: post.location,

                      onLocationTap: () => _openLocationInMaps(post.location),
                      burriedlocation: post.burriedlocation,
                    ),
            ),

          const SizedBox(height: 10),
          // Post content
          if (post.content.isNotEmpty) ExpandableText(text: post.content),
          const SizedBox(height: 10),
          // Location
          // Location + Buried Location
          if (post.location.isNotEmpty || post.burriedlocation.isNotEmpty)
            Column(
              children: [
                // 📍 Location
                if (post.location.isNotEmpty)
                  InkWell(
                    onTap: () => _openLocationInMaps(post.location),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: const Color.fromARGB(255, 35, 40, 43),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.location_on,
                            color: Color(0xFFFFE066),
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              //============================ this is location text show the location adrees ======================
                              // post.location,
                              'Salat al my App Location',
                              style: const TextStyle(color: Colors.white),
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

                // 🪦 Buried Location (below location)
                if (post.burriedlocation.isNotEmpty)
                  InkWell(
                    onTap: () => _openLocationInMaps(post.burriedlocation),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: const Color.fromARGB(255, 35, 40, 43),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.place,
                            color: Color(0xFFFFE066),
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    //============================ this is burriel  location text ===================================
                                    //  post.burriedlocation,
                                    'Burial Location',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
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
                        ],
                      ),
                    ),
                  ),
              ],
            ),

          // Action buttons
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              InkWell(
                onTap: () => _showCommentDrawer(index),
                child: Row(
                  children: [
                    const Icon(
                      Icons.comment_outlined,
                      color: Color(0xFFFFE066),
                    ),
                    const SizedBox(width: 5),
                    FutureBuilder<int>(
                      future: commentCountFuture,
                      builder: (context, snapshot) {
                        final count = snapshot.data ?? 0;
                        return Text(
                          "$count Dua${count != 1 ? 's' : ''}",
                          style: const TextStyle(
                            // home screen comment text color
                            color: Colors.white,
                            fontWeight: FontWeight.w500,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              InkWell(
                onTap: () => _showShareOptions(post, index),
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
    );
  }

  Future<void> _logout(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear(); // removes token

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (context) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.menu, color: Color(0xFFFFE066)),
            onPressed: () {
              Scaffold.of(context).openDrawer();
            },
          ),
        ),

        backgroundColor: const Color.fromARGB(
          255,
          35,
          40,
          43,
        ), // Gold background
        // foregroundColor: Colors.white, // White icons & text
        title: const Text(
          'Home',
          style: TextStyle(
            color: Color(0xFFFFE066),
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            // add post icon color in home screen app bar
            icon: const Icon(Icons.exit_to_app, color: Color(0xFFFFE066)),
            onPressed: () {
              Navigator.pop(context);
            },
          ),
        ],
        elevation: 4,
        // ignore: deprecated_member_use
        shadowColor: Colors.white.withOpacity(0.4),
      ),
      drawer: Drawer(
        backgroundColor: const Color.fromARGB(255, 35, 40, 43),
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            DrawerHeader(
              decoration: const BoxDecoration(
                color: Color.fromARGB(255, 35, 40, 43),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,

                children: [
                  SizedBox(height: 20),
                  const CircleAvatar(
                    radius: 30,
                    backgroundImage: AssetImage('assets/images/profile.png'),
                  ),
                  const SizedBox(height: 15),
                  Text(
                    "Welcome ${_userName ?? 'User'}",
                    style: const TextStyle(color: Colors.white, fontSize: 18),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            ListTile(
              leading: const Icon(Icons.person, color: Color(0xFFFFE066)),
              title: const Text(
                "Profile",
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const ProfileScreen(),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.history, color: Color(0xFFFFE066)),
              title: const Text(
                "My Posts",
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const PostHistoryScreen(),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.privacy_tip, color: Color(0xFFFFE066)),
              title: const Text(
                "Privacy Policy",
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const PrivacyPolicyScreen(),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.support_agent,
                color: Color(0xFFFFE066),
              ),
              title: const Text(
                "Help & Support",
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const HelpSupportScreen(),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.logout, color: Color(0xFFFFE066)),
              title: const Text(
                "Logout",
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                showDialog(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text("Logout"),
                    content: const Text("Are you sure you want to logout?"),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text("Cancel"),
                      ),
                      TextButton(
                        onPressed: () async {
                          Navigator.pop(context);
                          await _logout(context);
                        },
                        child: const Text("Logout"),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
      backgroundColor: Colors.grey,
      //               crossAxisAlignment: CrossAxisAlignment.start,
      //               children: const [
      //                 CircleAvatar(
      //                   radius: 30,
      //                   backgroundImage: AssetImage(
      //                     'assets/images/profile.png',
      //                   ),
      //                 ),
      //                 SizedBox(height: 10),
      //                 Text(
      //                   "Welcome User",
      //                   style: TextStyle(color: Color.fromARGB(255, 0, 0, 0), fontSize: 18),
      //                 ),
      //               ],
      //             ),
      //           ),

      //           // ListTile(
      //           //   leading: const Icon(Icons.home),
      //           //   title: const Text("Home"),
      //           //   onTap: () {
      //           //     Navigator.pop(context);
      //           //   },
      //           // ),
      //           SizedBox(height: 10),
      //           ListTile(
      //             leading: const Icon(Icons.person, color: Color(0xFFFFE066)),
      //             title: const Text(
      //               "Profile",
      //               style: TextStyle(color: Colors.white),
      //             ),
      //             onTap: () {
      //               Navigator.push(
      //                 context,
      //                 MaterialPageRoute(
      //                   builder: (context) => const ProfileScreen(),
      //                 ),
      //               );
      //             },
      //           ),
      //           ListTile(
      //             leading: const Icon(Icons.history, color: Color(0xFFFFE066)),
      //             title: const Text(
      //               "My Posts",
      //               style: TextStyle(color: Colors.white),
      //             ),
      //             onTap: () {
      //               Navigator.push(
      //                 context,
      //                 MaterialPageRoute(
      //                   builder: (context) => const PostHistoryScreen(),
      //                 ),
      //               );
      //             },
      //           ),
      //           ListTile(
      //             leading: const Icon(
      //               Icons.support_agent,
      //               color: Color(0xFFFFE066),
      //             ),
      //             title: const Text(
      //               "Privacy Policy",
      //               style: TextStyle(color: Colors.white),
      //             ),
      //             onTap: () {
      //               Navigator.push(
      //                 context,
      //                 MaterialPageRoute(
      //                   builder: (context) => const HelpSupportScreen(),
      //                 ),
      //               );
      //             },
      //           ),

      //           ListTile(
      //             leading: const Icon(
      //               Icons.support_agent,
      //               color: Color(0xFFFFE066),
      //             ),
      //             title: const Text(
      //               "Help & Support",
      //               style: TextStyle(color: Colors.white),
      //             ),
      //             onTap: () {
      //               Navigator.push(
      //                 context,
      //                 MaterialPageRoute(
      //                   builder: (context) => const HelpSupportScreen(),
      //                 ),
      //               );
      //             },
      //           ),

      //           ListTile(
      //             leading: const Icon(Icons.logout, color: Color(0xFFFFE066)),
      //             title: const Text(
      //               "Logout",
      //               style: TextStyle(color: Colors.white),
      //             ),
      //             onTap: () {
      //               showDialog(
      //                 context: context,
      //                 builder: (context) => AlertDialog(
      //                   title: const Text("Logout"),
      //                   content: const Text("Are you sure you want to logout?"),
      //                   actions: [
      //                     TextButton(
      //                       onPressed: () => Navigator.pop(context),
      //                       child: const Text("Cancel"),
      //                     ),
      //                     TextButton(
      //                       onPressed: () async {
      //                         Navigator.pop(context);
      //                         await _logout(context);
      //                       },
      //                       child: const Text("Logout"),
      //                     ),
      //                   ],
      //                 ),
      //               );
      //             },
      //           ),
      //         ],
      //       ),
      //     ),
      //   ),
      //  ),
      // total app background color
      // backgroundColor: Colors.grey,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : (posts.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            _errorMessage != null
                                ? Icons.error_outline
                                : Icons.inbox_outlined,
                            size: 64,
                            color: _errorMessage != null
                                ? Colors.red[400]
                                : Colors.grey[400],
                          ),
                          const SizedBox(height: 16),
                          Text(
                            _errorMessage ?? 'No posts available',
                            style: TextStyle(
                              color: _errorMessage != null
                                  ? Colors.red[700]
                                  : Colors.grey[600],
                              fontSize: 18,
                              fontWeight: FontWeight.w500,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          if (_errorMessage == null) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Pull down to refresh or tap retry',
                              style: TextStyle(
                                color: Colors.grey[500],
                                fontSize: 14,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                          const SizedBox(height: 24),
                          ElevatedButton.icon(
                            onPressed: () {
                              fetchPosts(refresh: true);
                            },
                            icon: const Icon(Icons.refresh),
                            label: const Text('Retry'),
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: () => fetchPosts(refresh: true),
                    child: ListView.builder(
                      controller: _scrollController,
                      itemCount:
                          posts.length +
                          (_isLoadingMore ? 1 : 0) +
                          (!_hasMorePosts && posts.isNotEmpty ? 1 : 0),
                      itemBuilder: (context, i) {
                        // Show loading indicator when loading more
                        if (_isLoadingMore && i == posts.length) {
                          return const Padding(
                            padding: EdgeInsets.all(20.0),
                            child: Center(child: CircularProgressIndicator()),
                          );
                        }
                        // Show "No more posts" message when all posts are loaded
                        if (!_hasMorePosts &&
                            posts.isNotEmpty &&
                            i == posts.length) {
                          return Padding(
                            padding: const EdgeInsets.all(20.0),
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.inbox_outlined,
                                    size: 48,
                                    color: Colors.grey[400],
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'No more posts',
                                    style: TextStyle(
                                      fontSize: 16,
                                      color: Colors.grey[600],
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'New posts coming soon!',
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: Colors.grey[500],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }
                        return _buildPostItem(posts[i], i);
                      },
                    ),
                  )),
      floatingActionButton: FloatingActionButton(
        onPressed: _showDonateDrawer,
        backgroundColor: Color(0xFFFFE066),
        tooltip: 'Donate',
        child: const Icon(
          Icons.volunteer_activism,
          color: Colors.black,
          size: 28,
        ),
      ),
    );
  }
}

class ExpandableText extends StatefulWidget {
  final String text;
  const ExpandableText({super.key, required this.text});
  @override
  State<ExpandableText> createState() => _ExpandableTextState();
}

class _ExpandableTextState extends State<ExpandableText> {
  bool _expanded = false;
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final defaultStyle = DefaultTextStyle.of(context).style;
        final textSpan = TextSpan(text: widget.text, style: defaultStyle);
        final textPainter = TextPainter(
          text: textSpan,
          maxLines: 2,
          textDirection: Directionality.of(context),
        )..layout(maxWidth: constraints.maxWidth);

        final bool isOverflowing = textPainter.didExceedMaxLines;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.text,

              maxLines: _expanded ? null : 2,
              overflow: TextOverflow.ellipsis,
              // home screen post content text color
              style: const TextStyle(color: Colors.white), // Added this line
            ),
            if (isOverflowing)
              GestureDetector(
                onTap: () => setState(() => _expanded = !_expanded),
                child: Text(
                  _expanded ? "View less" : "View more",
                  style: const TextStyle(
                    color: Color(0xFFFFE066),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _VideoPreviewWidget extends StatefulWidget {
  final String filePath;
  const _VideoPreviewWidget({required this.filePath});
  @override
  State<_VideoPreviewWidget> createState() => _VideoPreviewWidgetState();
}

class _VideoPreviewWidgetState extends State<_VideoPreviewWidget> {
  late VideoPlayerController _controller;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.file(File(widget.filePath))
      ..initialize().then((_) {
        if (!mounted) return;
        setState(() {});
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _controller.value.isInitialized
        ? Stack(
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
          )
        : const Center(child: CircularProgressIndicator());
  }
}

class _OptimizedImageWidget extends StatelessWidget {
  final String imagePath;
  final bool isLocal;

  const _OptimizedImageWidget({required this.imagePath, required this.isLocal});

  @override
  Widget build(BuildContext context) {
    if (isLocal) {
      return Image.file(
        File(imagePath),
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
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded) return child;
          return AnimatedOpacity(
            opacity: frame == null ? 0 : 1,
            duration: const Duration(milliseconds: 300),
            child: child,
          );
        },
      );
    } else {
      // Normalize: use absolute URL as-is; if only a file name, assume uploads/posts/
      final String finalUrl = (() {
        final p = imagePath.trim();
        if (p.startsWith('http://') || p.startsWith('https://')) return p;
        String cleaned = p.startsWith('/') ? p.substring(1) : p;
        // If API returned just the file name (no path separators), default to api/uploads/posts/
        if (!cleaned.contains('/')) {
          cleaned = 'api/uploads/$cleaned';
        }
        return 'baseUrl/$cleaned';
      })();

      return CachedNetworkImage(
        imageUrl: finalUrl,
        fit: BoxFit.cover,
        width: double.infinity,
        height: 300,
        placeholder: (context, url) => Container(
          height: 300,
          color: Colors.grey[300],
          child: const Center(child: CircularProgressIndicator()),
        ),
        errorWidget: (context, url, error) => Container(
          height: 300,
          color: Colors.grey[300],
          child: const Center(child: Icon(Icons.error, color: Colors.red)),
        ),
        memCacheWidth: 1080,
        memCacheHeight: 1080,
        maxWidthDiskCache: 1080,
        maxHeightDiskCache: 1080,
      );
    }
  }
}

class _FramedPostImage extends StatelessWidget {
  final String imagePath;
  final bool isLocal;
  final String? caption;
  // final int? birthyear;
  final int? deathyear;
  final String? cremationDate;
  final String? cremationTime;
  // final String? postId;

  final String? location;
  final String? burriedlocation;

  final VoidCallback? onLocationTap;

  const _FramedPostImage({
    required this.imagePath,
    required this.isLocal,
    required this.burriedlocation,
    this.caption,
    this.cremationDate,
    this.cremationTime,
    // this.postId,
    this.deathyear,
    this.location,
    this.onLocationTap,
  });

  @override
  Widget build(BuildContext context) {
    const double containerHeight = 447;
    const double portraitDiameter = 208.7;

    return SizedBox(
      width: double.infinity,
      height: containerHeight,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Frame background (full-bleed)
          Positioned.fill(
            child: Image.asset('assets/images/ja.png', fit: BoxFit.cover),
          ),

          // Circular clipped portrait in the center
          Positioned(
            top: 84, // LOWER VALUE = MOVE UP, HIGHER = MOVE DOWN
            right: 62.7,
            child: SizedBox(
              width: portraitDiameter,
              height: portraitDiameter,
              child: ClipOval(
                child: _OptimizedImageWidget(
                  imagePath: imagePath,
                  isLocal: isLocal,
                ),
              ),
            ),
          ),

          // Caption + location button placed below the portrait inside the frame
          Column(
            children: [
              SizedBox(height: 331), // adjust according to your frame
              Stack(
                alignment: Alignment.center,
                children: [
                  // Image
                  // SizedBox(
                  //   width: 220,
                  //   height: 220,
                  //   child: ClipOval(
                  //     child: Image.asset(
                  //     //  'asstes/images/ja.png',
                  //      // fit: BoxFit.cover,
                  //    // ),
                  //   ),
                  // ),
                  Text(
                    caption ?? "",
                    textAlign: TextAlign.center,
                    style: GoogleFonts.ibarraRealNova(
                      fontStyle: FontStyle.italic,
                      //  fontFamily: "Cinzel",
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: Colors.black,
                      letterSpacing: 1.2,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),

              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Text(
                  //   "$birthyear -",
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
                  //  const SizedBox(width: 10),
                  Text(
                    deathyear.toString(),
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
              const SizedBox(height: 5),
              // put this inside Column where you want the ribbon + cremation box
              Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 25),
                    child: Stack(
                      alignment:
                          Alignment.center, // text appears at center of ribbon
                      children: [
                        Image.asset(
                          "assets/images/ribbon.png",
                          width: 125,
                          height: 47,
                          //  fit: BoxFit.contain,
                        ),
                        Text(
                          "  My App",
                          style: GoogleFonts.ibarraRealNova(
                            fontStyle: FontStyle.italic,

                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Colors.black, // adjust for your ribbon color
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(width: 1),

                  // Rest of your cremation container
                  if (cremationDate != null &&
                      cremationDate!.trim().isNotEmpty &&
                      cremationDate!.toLowerCase() != 'null')
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.only(top: 1, bottom: 1),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            // const Icon(
                            //   Icons.event,
                            //   color: Color.fromARGB(255, 255, 204, 0),
                            //   size: 18,
                            // ),
                            //  const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                (() {
                                  final t = cremationTime;
                                  final dateText = _formatCremationDate(
                                    cremationDate,
                                  );
                                  if (t != null &&
                                      t.trim().isNotEmpty &&
                                      t.toLowerCase() != 'null') {
                                    return ' $dateText . $t';
                                  }
                                  return ' $dateText';
                                })(),
                                style: GoogleFonts.ibarraRealNova(
                                  fontStyle: FontStyle.italic,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.black,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),

              // Location button (shown only if location is provided)
              // if (location != null && location!.trim().isNotEmpty)
              //   Padding(
              //     padding: const EdgeInsets.only(top: 6.0),
              //     child: InkWell(
              //       onTap: onLocationTap,
              //       borderRadius: BorderRadius.circular(8),
              //       child: Container(
              //         padding: const EdgeInsets.symmetric(
              //           horizontal: 16,
              //           vertical: 4,
              //         ),
              //         decoration: BoxDecoration(
              //           color: Colors.black.withOpacity(0.35),
              //           borderRadius: BorderRadius.circular(20),
              //           border: Border.all(color: Colors.white24),
              //         ),
              //         child: Row(
              //           mainAxisSize: MainAxisSize.min,
              //           children: [
              //             const Icon(
              //               Icons.location_on,
              //               size: 16,
              //               color: Color(0xFFFFE066),
              //             ),
              //             const SizedBox(width: 8),
              //             ConstrainedBox(
              //               constraints: const BoxConstraints(maxWidth: 180),
              //               child: Text(
              //                 location!,
              //                 overflow: TextOverflow.ellipsis,
              //                 style: const TextStyle(
              //                   color: Colors.white,
              //                   fontSize: 14,
              //                   fontWeight: FontWeight.w600,
              //                 ),
              //               ),
              //             ),
              //           ],
              //         ),
              //       ),
              //     ),
              //   ),

              // SizedBox(height: 6),
            ],
          ),
        ],
      ),
    );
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
          'Inna lillahi wa inna ilayhi raji’un',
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

//#1b1f22
