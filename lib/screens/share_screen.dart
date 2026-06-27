import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../models/post.dart';

class ShareScreen extends StatelessWidget {
  final Post post;

  const ShareScreen({super.key, required this.post});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 50,
            height: 5,
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(
             color: Color.fromARGB(255, 255, 204, 0),
              borderRadius: BorderRadius.circular(10),
            ),
          ),

          const Text(
            "Share Post",
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Colors.black,
            ),
          ),

          const SizedBox(height: 20),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildShareIconOption(
                icon: Icons.link,
                label: "Copy Link",
                onTap: () => _sharePostUrl(context),
              ),
              //if (post.mediaPath.isNotEmpty)
              // _buildShareIconOption(
              //   icon: post.isVideo ? Icons.video_library : Icons.image,
              //   label: post.isVideo ? "Share Video" : "Share Image",
              //   onTap: () => _shareMedia(context),
              // ),
              _buildShareIconOption(
                icon: Icons.apps,
                label: "Share App",
                onTap: () => _shareAppUrl(context),
              ),
              // _buildShareIconOption(
              //   icon: Icons.message,
              //   label: "Message",
              //   onTap: () => _sharePostUrl(context),
              // ),
            ],
          ),

          const SizedBox(height: 20),

          // _buildShareOption(
          //   icon: Icons.copy,
          //   title: "Copy Post Text",
          //   subtitle: "Copy the post content to clipboard",
          //   onTap: () => _copyPostText(context),
          // ),

          // const SizedBox(height: 12),

          // _buildShareOption(
          //   icon: Icons.share,
          //   title: "Share Everything",
          //   subtitle: "Share post with text and media",
          //   onTap: () => _shareEverything(context),
          // ),

          //    const SizedBox(height: 12),

          // _buildShareOption(
          //   icon: Icons.download,
          //   title: "Save Post",
          //   subtitle: "Save this post for later",
          //   onTap: () => _savePost(context),
          // ),

          // const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildShareIconOption({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
            color: Color(0xFFFFE066),
                borderRadius: BorderRadius.circular(50),
              ),
              child: Icon(icon, color: Colors.black, size: 28),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: Colors.black,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _sharePostUrl(BuildContext context) async {
    final postUrl = "https://yourapp.com/post/${post.id}";
    String shareText = "";
    if (post.content.isNotEmpty) {
      shareText = "${post.content}\n\n";
    }
    shareText += "Check out this post: $postUrl";

    try {
      // ignore: deprecated_member_use
      await Share.share(
        shareText,
        subject: "Check out this post from ${post.name}",
      );
      Navigator.pop(context);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error sharing post: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _shareAppUrl(BuildContext context) async {
    const appUrl = "https://play.google.com/store/apps/details?id=com.yourapp";
    const shareText =
        "Check out this amazing app!\n\nDownload it from: $appUrl";

    try {
      // ignore: deprecated_member_use
      await Share.share(shareText, subject: "Check out this app!");
      Navigator.pop(context);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error sharing app: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
}
