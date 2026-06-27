// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/post.dart';

class CommentsScreen extends StatefulWidget {
  final Post post;
  final Function(Comment) onCommentAdded;

  const CommentsScreen({
    super.key,
    required this.post,
    required this.onCommentAdded,
  });

  @override
  State<CommentsScreen> createState() => _CommentsScreenState();
}

class _CommentsScreenState extends State<CommentsScreen> {
  final TextEditingController _commentController = TextEditingController();
  final List<Comment> _comments = [];
  bool _isLoading = true;
  String? _loadError;
  static const List<String> _quickComments = [
    '''Arabic

اللَّهُمَّ اغْفِرْ لِلْمُتَوَفَّى وَارْحَمْهُ، وَنَوِّرْ قَبْرَهُ، وَوَسِّعْ لَهُ فِيهِ، وَاجْعَلْهُ مِنْ أَهْلِ الْجَنَّةِ.

Transliteration

Allāhumma-ghfir lil-mutawaffā warhamhu, wa nawwir qabrahu, wa wassi lahu fīhi, wajʻalhu min ahli al-jannah.

Translation

O Allah, forgive the deceased and have mercy on them. Illuminate the grave, expand it, and make them among the people of Paradise. ''',

    '''Arabic

إِنَّا لِلَّهِ وَإِنَّا إِلَيْهِ رَاجِعُونَ

Transliteration

Innā lillāhi wa innā ilayhi rājiūn

Translation

We belong to Allah, and to Him we shall return.''',

    '''Arabic

اللَّهُمَّ أَلْهِمْ أَهْلَ الْمُتَوَفَّى الصَّبْرَ وَالسَّلْوَانَ، وَارْبِطَ عَلَى قُلُوبِهِمْ، وَاخْلُفْهُمْ خَيْرًا.

Transliteration

Allāhumma alhim ahla al-mutawaffā aş-şabra was-silwān, warbiț alā qulūbihim, wakhlufhum khayrā.

Translation

O Allah, grant patience and comfort to the family of the deceased. Strengthen their hearts and replace their loss with good.''',
  ];
  final Set<String> _expandedCommentIds = {};
  String _firstNWords(String text, int wordCount) {
    final words = text.trim().split(RegExp(r'\s+'));
    if (words.length <= wordCount) return text;
    return words.sublist(0, wordCount).join(' ');
  }

  @override
  void initState() {
    super.initState();
    _fetchComments();
  }

  Future<void> _fetchComments() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    const String apiUrl = 'baseUrl/get-comments.php';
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
        body: jsonEncode({'post_id': widget.post.id}),
      );

      debugPrint('Comments API status: ${resp.statusCode}');
      debugPrint(
        'Comments API body (first 1000 chars): ${resp.body.length > 1000 ? "${resp.body.substring(0, 1000)}...(truncated)" : resp.body}',
      );

      if (resp.statusCode == 401) {
        setState(() {
          _loadError = 'Session expired. Please log in again.';
          _isLoading = false;
        });
        return;
      }
      if (resp.statusCode != 200) {
        setState(() {
          _loadError = 'Server error: ${resp.statusCode}';
          _isLoading = false;
        });
        return;
      }

      final responseText = resp.body;
      // Split at all positions where a new JSON object starts (every '{' after the first '}')
      final objects = <String>[];
      int startIdx = 0;
      for (int i = 1; i < responseText.length; i++) {
        if (responseText[i] == '{' && responseText[i - 1] == '}') {
          objects.add(responseText.substring(startIdx, i));
          startIdx = i;
        }
      }
      objects.add(responseText.substring(startIdx)); // Add last object

      List<dynamic> items = [];
      for (final objText in objects) {
        try {
          final obj = jsonDecode(objText);
          if (obj is Map && obj['comments'] is List) {
            items = obj['comments'];
            break;
          }
        } catch (e) {
          // Ignore JSON parse errors
        }
      }

      final parsed = <Comment>[];
      for (final it in items) {
        if (it is Map) {
          parsed.add(Comment.fromJson(Map<String, dynamic>.from(it)));
        }
      }
      setState(() {
        _comments
          ..clear()
          ..addAll(parsed);
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _loadError = 'Error: $e';
        _isLoading = false;
      });
    }
  }

  // ... existing code ...
  Future<void> _addComment(String content) async {
    final optimistic = Comment(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      name: "You",
      content: content,
      time: "Now",
    );
    widget.onCommentAdded(optimistic);
    setState(() => _comments.insert(0, optimistic));
    _commentController.clear();

    try {
      const String apiUrl = 'baseUrl/add-comment.php';
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token') ?? '';

      final resp = await http.post(
        Uri.parse(apiUrl),
        headers: {
          'Content-Type': 'text/plain',
          if (token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
        body: jsonEncode({'post_id': widget.post.id, 'comment_text': content}),
      );

      // Add these lines for debug logging:
      debugPrint("Add Comment Status: ${resp.statusCode}");
      debugPrint("Add Comment Response Body: ${resp.body}");

      if (resp.statusCode != 200) {
        setState(() {
          _comments.removeWhere((c) => c.id == optimistic.id);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to send comment (${resp.statusCode})'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
      final responseText = resp.body;
      // Split at all positions where a new JSON object starts (every '{' after a '}')
      final objects = <String>[];
      int startIdx = 0;
      for (int i = 1; i < responseText.length; i++) {
        if (responseText[i] == '{' && responseText[i - 1] == '}') {
          objects.add(responseText.substring(startIdx, i));
          startIdx = i;
        }
      }
      objects.add(responseText.substring(startIdx)); // Add last object

      Map<String, dynamic>? decoded;
      for (final objText in objects) {
        try {
          final obj = jsonDecode(objText);
          // Use the one containing 'comment'
          if (obj is Map && obj['comment'] != null) {
            decoded = Map<String, dynamic>.from(
              obj,
            ); // <-- this cast fixes the error
            break;
          }
        } catch (_) {}
      }

      if (decoded != null &&
          (decoded['status'] == 'success' || decoded['status'] == true)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Comment posted'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 1),
          ),
        );
        //_fetchComments();
      } else {
        setState(() {
          _comments.removeWhere((c) => c.id == optimistic.id);
        });
        final msg = (decoded is Map && decoded!['message'] is String)
            ? decoded['message'] as String
            : 'Unknown error';
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $msg')));
      }
    } catch (e, stack) {
      debugPrint('AddComment exception: $e');
      debugPrint('StackTrace: $stack');
      setState(() {
        _comments.removeWhere((c) => c.id == optimistic.id);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Network error: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // ... existing code ...
  @override
  Widget build(BuildContext context) {
    // Move keyboard inset handling to outer padding so the whole sheet shifts up
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return AnimatedPadding(
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: bottomInset),
      child: FractionallySizedBox(
        heightFactor:
            0.85, // 85% of screen height - more robust than fixed pixels
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
          ),
          child: Column(
            children: [
              // Handle bar
              Container(
                width: 50,
                height: 5,
                margin: const EdgeInsets.symmetric(vertical: 15),
                decoration: BoxDecoration(
                  color: Colors.grey[400],
                  borderRadius: BorderRadius.circular(10),
                ),
              ),

              // Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Color(0xFFFFE066),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.comment_outlined,
                        color: Colors.black,

                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "Dua",
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                          Text(
                            "${_comments.length} comment${_comments.length != 1 ? 's' : ''}",
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.grey[600],
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close, color: Colors.grey),
                    ),
                  ],
                ),
              ),

              const Divider(height: 30),

              // Comments list (Expanded so it shrinks when keyboard shows)
              Expanded(
                child: Builder(
                  builder: (context) {
                    if (_isLoading) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (_loadError != null) {
                      return Center(
                        child: Text(
                          _loadError!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      );
                    }

                    if (_comments.isEmpty) {
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.comment_outlined,
                              size: 60,
                              color: Colors.grey[400],
                            ),
                            const SizedBox(height: 16),
                            Text(
                              "No Dua yet",
                              style: TextStyle(
                                fontSize: 18,
                                color: Colors.grey[600],
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              "Be the first to comment on tap post button!",
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.grey[500],
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    return ListView.builder(
                      padding: const EdgeInsets.fromLTRB(
                        20,
                        0,
                        20,
                        20,
                      ), // bottom padding so last item is visible above input
                      itemCount: _comments.length,
                      itemBuilder: (context, index) {
                        final comment = _comments[index];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 15),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CircleAvatar(
                                radius: 18,
                                backgroundColor: Color(0xFFFFE066),
                                backgroundImage:
                                    (comment.profilePhoto != null &&
                                        comment.profilePhoto!.isNotEmpty)
                                    ? NetworkImage(comment.profilePhoto!)
                                    : null,
                                child:
                                    (comment.profilePhoto == null ||
                                        comment.profilePhoto!.isEmpty)
                                    ? Text(
                                        comment.name[0].toUpperCase(),
                                        style: const TextStyle(
                                          color: Colors.black,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                        ),
                                      )
                                    : null,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Colors.grey[50],
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: Colors.grey[200]!,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Text(
                                            comment.name,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 14,
                                              color: Colors.black87,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          // Text(
                                          //   comment.time,
                                          //   style: TextStyle(
                                          //     fontSize: 12,
                                          //     color: Colors.grey[500],
                                          //   ),
                                          // ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Builder(
                                        builder: (_) {
                                          final isExpanded = _expandedCommentIds
                                              .contains(comment.id);
                                          final displayText = isExpanded
                                              ? comment.content
                                              : _firstNWords(
                                                      comment.content,
                                                      100,
                                                    ) +
                                                    (comment.content
                                                                .trim()
                                                                .split(
                                                                  RegExp(
                                                                    r'\s+',
                                                                  ),
                                                                )
                                                                .length >
                                                            100
                                                        ? ' ...'
                                                        : '');
                                          return Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                displayText,
                                                style: const TextStyle(
                                                  fontSize: 14,
                                                  color: Colors.black87,
                                                  height: 1.4,
                                                ),
                                              ),
                                              if (comment.content
                                                      .trim()
                                                      .split(RegExp(r'\s+'))
                                                      .length >
                                                  100)
                                                TextButton(
                                                  onPressed: () {
                                                    setState(() {
                                                      if (isExpanded) {
                                                        _expandedCommentIds
                                                            .remove(comment.id);
                                                      } else {
                                                        _expandedCommentIds
                                                            .clear();
                                                        _expandedCommentIds.add(
                                                          comment.id,
                                                        );
                                                      }
                                                    });
                                                  },
                                                  style: TextButton.styleFrom(
                                                    padding: EdgeInsets.zero,
                                                    minimumSize: Size.zero,
                                                    tapTargetSize:
                                                        MaterialTapTargetSize
                                                            .shrinkWrap,
                                                  ),
                                                  child: Text(
                                                    isExpanded
                                                        ? 'See less'
                                                        : 'See more',
                                                    style: TextStyle(
                                                      color: Color(0xFFFFE066),
                                                      fontSize: 13,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),

              // Comment input (DO NOT add viewInsets.bottom here)
              Container(
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: Colors.grey.shade300)),
                  color: Colors.white,
                ),
                padding: const EdgeInsets.all(16),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxHeight: 240, // 🔑 stops overflow
                  ),
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    child: Column(
                      children: List.generate(_quickComments.length, (i) {
                        final text = _quickComments[i];
                        final words = text.trim().split(RegExp(r'\s+'));
                        final isLong = words.length > 40;
                        final preview =
                            _firstNWords(text, 20) + (isLong ? " ..." : "");

                        return InkWell(
                          onTap: () => _addComment(text),
                          child: Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade50,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.grey.shade300),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isLong ? preview : text,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    height: 1.35,
                                  ),
                                ),
                                if (isLong)
                                  TextButton(
                                    onPressed: () {
                                      showModalBottomSheet(
                                        context: context,
                                        isScrollControlled: true,
                                        builder: (ctx) => SafeArea(
                                          child: SingleChildScrollView(
                                            padding: const EdgeInsets.all(16),
                                            child: Column(
                                              children: [
                                                Text(text),
                                                const SizedBox(height: 12),
                                                ElevatedButton(
                                                  onPressed: () {
                                                    Navigator.pop(ctx);
                                                    _addComment(text);
                                                  },
                                                  child: const Text("Post"),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                    child: const Text("See more"),
                                  ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
