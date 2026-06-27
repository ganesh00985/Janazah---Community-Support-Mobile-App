import 'package:app_settings/app_settings.dart';
import 'package:flutter/material.dart';
import 'package:my App/screens/home_screen.dart';
import 'package:my App/screens/post_creation_screen.dart';
import 'package:http/http.dart' as client;

class FirstScreen extends StatefulWidget {
  final bool showSuccess;

  const FirstScreen({super.key, this.showSuccess = false});

  @override
  State<FirstScreen> createState() => _FirstScreenState();
}

class _FirstScreenState extends State<FirstScreen> {
  final bool _navigated = false;

  @override
  void initState() {
    super.initState();

    /// ✅ SHOW SUCCESS SNACKBAR AFTER NAVIGATION
    if (widget.showSuccess) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'my App posted successfully 🤍',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 3),
          ),
        );
      });
    }
  }

  Future<void> _goHome() async {
    if (_navigated) return;
    final hasInternet = await _hasInternet();
    if (!hasInternet) {
      _showNoInternetDialog();
      return;
    }
    //_navigated = true;

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const HomeScreen()),
    );
  }

  Future<void> _showNoInternetDialog() async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 40,
            vertical: 24,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.1),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.signal_cellular_connected_no_internet_4_bar,
                  size: 50,
                  color: Colors.redAccent,
                ),
                const SizedBox(height: 16),
                const Text(
                  "No Internet Connection",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  "You are offline. Please enable mobile data or Wi-Fi to continue.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    color: Colors.black54,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          backgroundColor: Colors.grey.shade200,
                        ),
                        child: const Text(
                          "OK",
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.black87,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextButton(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          AppSettings.openAppSettings(
                            type: AppSettingsType.wifi,
                          );
                        },
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          backgroundColor: const Color(0xFF4CAF50),
                        ),
                        child: const Text(
                          "Settings",
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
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

  // ----------------------------- Internet check -----------------------------
  Future<bool> _hasInternet() async {
    try {
      // Use a very light endpoint that returns 204 when online.
      final uri = Uri.parse('https://clients3.google.com/generate_204');
      final resp = await client.get(uri).timeout(const Duration(seconds: 3));
      return resp.statusCode == 204 || resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color.fromARGB(255, 35, 40, 43),
      body: SafeArea(
        child: Column(
          children: [
            /// 🔹 TEXT CARD
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Card(
                  color: const Color.fromARGB(255, 35, 40, 43),
                  elevation: 6,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Center(
                      child: SingleChildScrollView(
                        child: Text(
                          '''Arabic

اللَّهُمَّ اغْفِرْ لَهُ وَلَهَا وَارْحَمْهُ وَارْحَمْهَا وَعَافِهِ وَعَافِهَا وَاعْفُ عَنْهُ وَعَنْهَا

Roman

Allahumma ghfir lahu wa laha warhamhu wa
warhamha wa ‘aafihi wa ‘aafiha wa‘fu ‘anhu
wa ‘anha.

English

O Allah, forgive him and her, have mercy on him and her, grant him and her.''',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: "Cinzel",
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: Color(0xFFFFE066),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            /// 🔹 BUTTONS
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Row(
                children: [
                  /// ATTEND my App
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _goHome,
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFFFFE066)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: const Text(
                        'Attend my App',
                        style: TextStyle(
                          color: Color(0xFFFFE066),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),

                  /// REPORT my App
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () async {
                        final hasInternet = await _hasInternet();
                        if (!hasInternet) {
                          _showNoInternetDialog();
                          return;
                        }
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PostCreationScreen(
                              onPostCreated:
                                  (
                                    content,
                                    mediaFile,
                                    location,
                                    buriedLocation,
                                    isVideo,
                                    cremationDate,
                                    customerName,
                                    yearOfDeath,
                                    createdAt,
                                    cremationTime,
                                  ) {},
                            ),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFFE066),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: const Text(
                        'Report my App',
                        style: TextStyle(
                          color: Colors.black,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
