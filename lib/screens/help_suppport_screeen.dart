import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  Future<void> _launchUrl(String url) async {
    final Uri uri = Uri.parse(url);
    if (!await launchUrl(uri)) {
      throw Exception('Could not launch $url');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF23282B),
      appBar: AppBar(
        backgroundColor: const Color(0xFF23282B),
        iconTheme: const IconThemeData(color: Color(0xFFFFE066)),
        title: const Text(
          "Help & Support",
          style: TextStyle(
            color: Color(0xFFFFE066),
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            /// Contact Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF2E3338),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  const Text(
                    "Need Immediate Help?",
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFFFE066),
                    ),
                  ),
                  const SizedBox(height: 15),

                  ListTile(
                    leading: const Icon(Icons.phone, color: Colors.green),
                    title: const Text(
                      "Call Support",
                      style: TextStyle(color: Colors.white),
                    ),
                    subtitle: const Text(
                      "+91 **********",
                      style: TextStyle(color: Colors.white70),
                    ),
                    onTap: () => _launchUrl("tel:+***********"),
                  ),

                  ListTile(
                    leading: const Icon(Icons.email, color: Colors.blue),
                    title: const Text(
                      "Email Support",
                      style: TextStyle(color: Colors.white),
                    ),
                    subtitle: const Text(
                      "support@example.in",
                      style: TextStyle(color: Colors.white70),
                    ),
                    onTap: () => _launchUrl("mailto:support@example.in"),
                  ),

                  ListTile(
                    leading: const Icon(Icons.chat, color: Color.fromARGB(255, 108, 111, 111)),
                    title: const Text(
                      "WhatsApp Support",
                      style: TextStyle(color: Colors.white),
                    ),
                    subtitle: const Text(
                      "Chat with us",
                      style: TextStyle(color: Colors.white70),
                    ),
                    onTap: () => _launchUrl("https://wa.me/********"),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 25),

            /// FAQ Section
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                "Frequently Asked Questions",
                style: TextStyle(
                  color: Color(0xFFFFE066),
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            const SizedBox(height: 10),

            _buildFAQ(
              "How do I create an account?",
              "Enter your name, email, and mobile number on the login screen. New users will be registered automatically.",
            ),
            _buildFAQ(
              "How do I edit my profile?",
              "Go to Profile screen and tap on Edit Profile to update your information.",
            ),
            _buildFAQ(
              "Is my data secure?",
              "Yes, your data is securely stored and protected.",
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFAQ(String question, String answer) {
    return Card(
      color: const Color(0xFF2E3338),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: ExpansionTile(
        iconColor: const Color(0xFFFFE066),
        collapsedIconColor: const Color(0xFFFFE066),
        title: Text(
          question,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.all(15),
            child: Text(answer, style: const TextStyle(color: Colors.white70)),
          ),
        ],
      ),
    );
  }
}
