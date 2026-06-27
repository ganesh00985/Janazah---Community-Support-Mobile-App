import 'dart:io';
import 'dart:convert';

import 'package:my App/screens/first_screeen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';
import 'package:http/http.dart' as http;
//import 'package:google_fonts/google_fonts.dart';
// import 'package:crop_image/crop_image.dart';
import 'package:path_provider/path_provider.dart';
import 'package:image/image.dart' as img;
import '../utils/media_optimizer.dart';
import '../utils/push_service.dart';
import '../widgets/draggable_framed_post_image.dart';

class PostCreationScreen extends StatefulWidget {
  final Function(
    String,
    File?,
    String?,
    String?,
    bool,
    String?,
    String?,
    //int?,
    int?,
    String?,
    String?,
  )
  onPostCreated;

  const PostCreationScreen({super.key, required this.onPostCreated});

  @override
  State<PostCreationScreen> createState() => _PostCreationScreenState();
}

class _PostCreationScreenState extends State<PostCreationScreen> {
  final TextEditingController _textController = TextEditingController();
  final TextEditingController _locationController = TextEditingController();
  final TextEditingController _buriedLocationController =
      TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  //final TextEditingController _yearOfBirthController = TextEditingController();
  final TextEditingController _yearOfDeathController = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  File? _mediaFile;
  // Keep original for re-cropping if needed
  final TransformationController _transformationController =
      TransformationController();

  bool _isVideo = false;
  VideoPlayerController? _videoController;
  bool _isUploading = false;
  DateTime? _cremationDate;
  TimeOfDay? _cremationTime = TimeOfDay.now();
  bool _locating = false;
  bool _searching = false;
  String? _locationError;

  void _setError(String? message) {
    if (!mounted) return;
    setState(() {
      _locationError = message;
    });
  }

  void safeSetState(VoidCallback fn) {
    if (!mounted) return;
    setState(fn);
  }

  Future<void> _pickImageGallery() async {
    final file = await _picker.pickImage(source: ImageSource.gallery);
    if (file == null) return;

    _clearVideo();

    final originalFile = File(file.path);
    final fileSize = await MediaOptimizer.getFileSizeMB(originalFile);

    if (!await MediaOptimizer.isFileSizeAcceptable(originalFile)) {
      // ignore: use_build_context_synchronously
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Image too large (${MediaOptimizer.formatFileSize(fileSize)}).',
          ),
        ),
      );
      return;
    }

    final optimizedFile = await MediaOptimizer.getOptimizedImage(originalFile);
    setState(() {
      _mediaFile = optimizedFile;
      _isVideo = false;
      // Reset transformation when new image is picked
      _transformationController.value = Matrix4.identity();
    });
  }

  Future<void> _captureCamera() async {
    final file = await _picker.pickImage(source: ImageSource.camera);
    if (file == null) return;

    _clearVideo();

    final originalFile = File(file.path);
    final fileSize = await MediaOptimizer.getFileSizeMB(originalFile);

    if (!await MediaOptimizer.isFileSizeAcceptable(originalFile)) {
      // ignore: use_build_context_synchronously
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Image too large (${MediaOptimizer.formatFileSize(fileSize)}).',
          ),
        ),
      );
      return;
    }

    final optimizedFile = await MediaOptimizer.getOptimizedImage(originalFile);
    setState(() {
      _mediaFile = optimizedFile;
      _isVideo = false;
      // Reset transformation when new image is picked
      _transformationController.value = Matrix4.identity();
    });
  }

  void _clearVideo() {
    _videoController?.dispose();
    _videoController = null;
    _mediaFile = null;
  }

  // Save FCM token to server
  Future<void> _saveFcmTokenToServer() async {
    debugPrint('[PostCreation] _saveFcmTokenToServer() called');
    try {
      // Get FCM token
      debugPrint('[PostCreation] Fetching FCM token...');
      final fcmToken = await PushService.getStoredToken();
      debugPrint(
        '[PostCreation] FCM token: ${fcmToken != null ? "Found (${fcmToken.length} chars)" : "NULL"}',
      );

      if (fcmToken == null || fcmToken.isEmpty) {
        debugPrint('[PostCreation] No FCM token available to save');
        return;
      }

      // Get auth token
      debugPrint('[PostCreation] Fetching auth token...');
      final prefs = await SharedPreferences.getInstance();
      final authToken = prefs.getString('auth_token');
      debugPrint(
        '[PostCreation] Auth token: ${authToken != null ? "Found (${authToken.length} chars)" : "NULL"}',
      );

      if (authToken == null || authToken.isEmpty) {
        debugPrint('[PostCreation] No auth token available');
        return;
      }

      // Determine device type
      final deviceType = defaultTargetPlatform == TargetPlatform.iOS
          ? 'ios'
          : 'android';
      debugPrint('[PostCreation] Device type: $deviceType');

      // Call save FCM token API
      const apiUrl = 'baseUrl/save-fcm-token.php';
      debugPrint('[PostCreation] Calling FCM token save API: $apiUrl');

      final response = await http.post(
        Uri.parse(apiUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $authToken',
        },
        body: jsonEncode({'fcm_token': fcmToken, 'device_type': deviceType}),
      );

      debugPrint(
        '[PostCreation] FCM token API response status: ${response.statusCode}',
      );
      debugPrint(
        '[PostCreation] FCM token API response body: ${response.body}',
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        debugPrint(
          '[PostCreation] FCM token saved successfully: ${data['message'] ?? 'Success'}',
        );
      } else {
        debugPrint(
          '[PostCreation] Failed to save FCM token: ${response.statusCode} - ${response.body}',
        );
      }
    } catch (e, stackTrace) {
      debugPrint('[PostCreation] Error saving FCM token: $e');
      debugPrint('[PostCreation] Stack trace: $stackTrace');
      // Don't show error to user, just log it
    }
    debugPrint('[PostCreation] _saveFcmTokenToServer() completed');
  }

  // ✅ Implemented API call using raw JSON POST
  // ✅ Implemented API call using raw JSON POST + Bearer token
  Future<void> _uploadPost() async {
    if (_isUploading) return;

    // Validate name is entered
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please enter a name"),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    // Validate cremation date is selected
    if (_cremationDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Cremation date add"),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    // final birthdate = _yearOfBirthController.text.trim();
    // if (birthdate.isEmpty) {
    //   ScaffoldMessenger.of(context).showSnackBar(
    //     const SnackBar(
    //       content: Text("Please enter a birth date"),
    //       backgroundColor: Colors.red,
    //       duration: Duration(seconds: 2),
    //     ),
    //   );
    //   return;
    // }

    final deathdate = _yearOfDeathController.text.trim();
    if (deathdate.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please enter a death date"),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    setState(() => _isUploading = true);

    try {
      // If we have an image and crop controller, we need to crop it first
      File? finalFileToUpload = _mediaFile;

      if (!_isVideo && _mediaFile != null) {
        // Crop the image using the controller
        try {
          final croppedFile = await _cropImage(
            _mediaFile!,
            _transformationController.value,
            208.7, // Viewport size used in DraggableFramedPostImage
          );
          if (croppedFile != null) {
            finalFileToUpload = croppedFile;
          }
        } catch (e) {
          debugPrint("Error cropping image: $e");
          // Fallback to original file if cropping fails
        }
      }

      const apiUrl = 'baseUrl/create-post.php';
      final uri = Uri.parse(apiUrl);

      // 🔹 Get token from local prefs
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token') ?? '';

      if (token.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("No auth token found, please login again"),
          ),
        );
        setState(() => _isUploading = false);
        return;
      }

      final content = _textController.text.trim();
      final location = _locationController.text.trim();
      final buriedLocation = _buriedLocationController.text.trim();

      debugPrint("🔸 Sending POST request to: $apiUrl");
      debugPrint(
        "🔸 Using Token: Bearer ${token.substring(0, token.length > 8 ? 8 : token.length)}...",
      );

      http.Response response;

      if (finalFileToUpload == null) {
        // Combine cremation date and time into a single ISO8601 string for last_date
        final TimeOfDay time = _cremationTime ?? TimeOfDay.now();
        final DateTime combined = DateTime(
          _cremationDate!.year,
          _cremationDate!.month,
          _cremationDate!.day,
          time.hour,
          time.minute,
        );
        final String lastDateIso = combined.toIso8601String();
        final String cremationDateOnly =
            "${_cremationDate!.year}-${_cremationDate!.month.toString().padLeft(2, '0')}-${_cremationDate!.day.toString().padLeft(2, '0')}";

        // No media: send raw JSON
        final body = <String, dynamic>{
          "content": content,
          "last_date": lastDateIso,
          // Keep cremation_date (date-only) for backward compatibility
          "cremation_date": cremationDateOnly,
          "file_path": "",
          "location": location,
          "burried_location": buriedLocation,
          //"year_of_birth": _yearOfBirthController.text.trim(),
          "year_of_death": _yearOfDeathController.text.trim(),
          "full_name": _nameController.text.trim(),
          "customer_name": _nameController.text.trim(),
          "name": _nameController.text.trim(),
        };

        debugPrint("🔸 Mode: JSON, Body: $body");
        response = await http.post(
          uri,
          headers: {
            "Content-Type": "application/json",
            "Authorization": "Bearer $token",
          },
          body: jsonEncode(body),
        );
      } else {
        // With media: use multipart and attach the file under 'file_path'
        final request = http.MultipartRequest('POST', uri);
        request.headers["Authorization"] = "Bearer $token";
        request.fields['content'] = content;
        final enteredName = _nameController.text.trim();
        if (enteredName.isNotEmpty) {
          request.fields['full_name'] = enteredName;
          request.fields['customer_name'] = enteredName;
          request.fields['name'] = enteredName;
        }

        // final birthyear = _yearOfBirthController.text.trim();

        //request.fields['year_of_birth'] = birthyear;

        final deathyear = _yearOfDeathController.text.trim();

        request.fields['year_of_death'] = deathyear;

        // Combine cremation date and time into ISO8601 for last_date
        final TimeOfDay time = _cremationTime ?? TimeOfDay.now();
        final DateTime combined = DateTime(
          _cremationDate!.year,
          _cremationDate!.month,
          _cremationDate!.day,
          time.hour,
          time.minute,
        );
        final String lastDateIso = combined.toIso8601String();
        request.fields['last_date'] = lastDateIso;

        // Keep cremation_date (date-only) for compatibility
        final cremationDateOnly =
            "${_cremationDate!.year}-${_cremationDate!.month.toString().padLeft(2, '0')}-${_cremationDate!.day.toString().padLeft(2, '0')}";
        request.fields['cremation_date'] = cremationDateOnly;

        request.fields['location'] = location;
        request.fields['burried_location'] = buriedLocation;

        debugPrint("🔸 Mode: multipart, fields: ${request.fields}");

        // Attach the file under multiple common field names to match backend
        final uploadFieldNames = [
          'file_path',
          'image',
          'file',
          'media',
          'photo',
        ];
        for (final field in uploadFieldNames) {
          request.files.add(
            await http.MultipartFile.fromPath(field, finalFileToUpload.path),
          );
        }

        final streamed = await request.send();
        response = await http.Response.fromStream(streamed);
      }

      debugPrint("Response status: ${response.statusCode}");
      debugPrint("Response body: ${response.body}");

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        if (data["status"] == "success") {
          // ScaffoldMessenger.of(context).showSnackBar(
          //   const SnackBar(content: Text("Post added successfully!")),
          // );

          debugPrint(
            '[PostCreation] Post created successfully, calling _saveFcmTokenToServer()',
          );

          // Save FCM token to server after successful post creation
          await _saveFcmTokenToServer();

          // Format cremation date as YYYY-MM-DD to pass to callback
          final cremationDateFormatted = _cremationDate != null
              ? "${_cremationDate!.year}-${_cremationDate!.month.toString().padLeft(2, '0')}-${_cremationDate!.day.toString().padLeft(2, '0')}"
              : null;

          // Extract name and time from API response if available
          final postData = data["post"] ?? data;
          final customerName =
              postData["customer_name"] ??
              postData["name"] ??
              postData["user_name"] ??
              'You';
          final createdAt =
              postData["created_at"] ??
              postData["time"] ??
              DateTime.now().toIso8601String();

          // Cremation time from picker
          final cremationTimeFormatted = _cremationTime != null
              ? _formatTimeOfDay(_cremationTime!)
              : null;

          // final yearOfBirth = postData["year_of_birth"];
          final yearOfDeath = postData["year_of_death"];

          widget.onPostCreated(
            _textController.text,
            _mediaFile,
            _locationController.text,
            _buriedLocationController.text,
            _isVideo,
            cremationDateFormatted,
            customerName.toString(),
            //  yearOfBirth,
            yearOfDeath,
            createdAt.toString(),
            cremationTimeFormatted,
          );
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(
              builder: (ctx) => const FirstScreen(showSuccess: true),
            ),
            (route) => false,
          );

          //Navigator.pop(context);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(data["message"] ?? "Failed to create post."),
            ),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Server error: ${response.statusCode}")),
        );
      }
    } catch (e) {
      debugPrint("Error uploading post: $e");
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Error: $e")));
    } finally {
      setState(() => _isUploading = false);
    }
  }

  /// Helper to crop image based on InteractiveViewer transformation
  Future<File?> _cropImage(
    File imageFile,
    Matrix4 transform,
    double viewportSize,
  ) async {
    try {
      final bytes = await imageFile.readAsBytes();
      final originalImage = img.decodeImage(bytes);
      if (originalImage == null) return null;

      // Calculate how BoxFit.cover displayed the image in the square viewport
      // The child of InteractiveViewer is SizedBox(viewport, viewport) -> Image(fit: cover)
      // So first we simulate BoxFit.cover scaling
      double scaleBase;
      double dxBase = 0;
      double dyBase = 0;

      final double imgW = originalImage.width.toDouble();
      final double imgH = originalImage.height.toDouble();

      if (imgW / imgH > 1.0) {
        // Landscape or Square: scale height to fit viewport
        scaleBase = viewportSize / imgH;
        // Check if width is enough
        if (imgW * scaleBase < viewportSize) {
          scaleBase = viewportSize / imgW;
        }
      } else {
        // Portrait: scale width to fit viewport
        scaleBase = viewportSize / imgW;
        if (imgH * scaleBase < viewportSize) {
          scaleBase = viewportSize / imgH;
        }
      }

      // Standard BoxFit.cover logic:
      if (viewportSize / imgW > viewportSize / imgH) {
        scaleBase = viewportSize / imgW;
      } else {
        scaleBase = viewportSize / imgH;
      }

      final double displayW = imgW * scaleBase;
      final double displayH = imgH * scaleBase;

      dxBase = (viewportSize - displayW) / 2;
      dyBase = (viewportSize - displayH) / 2;

      // Now apply InteractiveViewer transformation
      // Transform matrix T:
      // x_final = x_base * s + tx
      // y_final = y_base * s + ty
      final double s = transform[0];
      final double tx = transform[12];
      final double ty = transform[13];

      // We see the viewport rectangle (0,0, viewportSize, viewportSize)
      // We want to find which part of the "Base Image" corresponds to this viewport.
      // 0 = x_base * s + tx  => x_base = -tx / s
      // viewportSize = x_base * s + tx => x_base = (viewportSize - tx) / s

      final double visibleBaseLeft = -tx / s;
      final double visibleBaseTop = -ty / s;
      final double visibleBaseWidth = viewportSize / s;
      final double visibleBaseHeight = viewportSize / s;

      // Now map "Base Image" coordinates back to Original Image pixels
      // x_base = x_orig * scaleBase + dxBase
      // x_orig = (x_base - dxBase) / scaleBase

      final double cropX = (visibleBaseLeft - dxBase) / scaleBase;
      final double cropY = (visibleBaseTop - dyBase) / scaleBase;
      final double cropW = visibleBaseWidth / scaleBase;
      final double cropH = visibleBaseHeight / scaleBase;

      // Perform crop
      final cropped = img.copyCrop(
        originalImage,
        x: cropX.round(),
        y: cropY.round(),
        width: cropW.round(),
        height: cropH.round(),
      );

      // Resize to reasonable quality (e.g. 1080x1080 or keep original resolution)
      // Since user wants high quality, let's keep it, or resize to max 1080 if huge.
      // But typically for profile/frame, 1080 is good.
      // Let's ensure it's at least decent size.
      // If the crop is tiny (user zoomed in a lot), we shouldn't upscale excessively, but for upload we might want a standard size.
      // Let's return the cropped image as is (closest to what user saw).

      final tempDir = await getTemporaryDirectory();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final path = '${tempDir.path}/cropped_final_$timestamp.jpg';
      final file = File(path);
      await file.writeAsBytes(img.encodeJpg(cropped, quality: 90));
      return file;
    } catch (e) {
      debugPrint("Crop logic error: $e");
      return null;
    }
  }

  @override
  void dispose() {
    _videoController?.dispose();
    MediaOptimizer.cleanupTempFiles();
    _buriedLocationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "New Announcement",
          style: TextStyle(
            color: Color(0xFFFFE066),
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
        backgroundColor: Color.fromARGB(255, 35, 40, 43),
        iconTheme: const IconThemeData(color: Color(0xFFFFE066)),
        actions: [
          TextButton(
            onPressed: _uploadPost,
            child: _isUploading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.blue,
                    ),
                  )
                : const Text(
                    "Post",
                    style: TextStyle(
                      color: Color(0xFFFFE066),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
          ),
        ],
      ),
      backgroundColor: Color(0xFF1B1F22),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: SingleChildScrollView(
          child: Column(
            children: [
              Row(
                children: const [
                  CircleAvatar(
                    backgroundImage: AssetImage('assets/images/profile.png'),
                    radius: 22,
                  ),
                  SizedBox(width: 10),
                  Text(
                    "You",
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _nameController,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  hintText: 'Name',
                  hintStyle: TextStyle(color: Colors.white),
                  border: InputBorder.none,
                ),
              ),
              const SizedBox(height: 10),

              // TextField(
              //   controller: _yearOfBirthController,
              //   onChanged: (_) => setState(() {}),
              //   style: const TextStyle(color: Colors.white),
              //   decoration: const InputDecoration(
              //     hintText: 'Year of Birth',
              //     hintStyle: TextStyle(color: Colors.white),
              //     border: InputBorder.none,
              //   ),
              // ),
              //  const SizedBox(height: 10),
              TextFormField(
                controller: _yearOfDeathController,
                keyboardType: TextInputType.number,
                maxLength: 4,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  hintText: 'Year of Death',
                  hintStyle: TextStyle(color: Colors.white),
                  border: InputBorder.none,
                  counterText: '',
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Year of death is required';
                  }

                  if (value.length != 4) {
                    return 'Enter a valid 4-digit year';
                  }

                  final year = int.tryParse(value);
                  if (year == null) {
                    return 'Invalid year';
                  }

                  final currentYear = DateTime.now().year;
                  if (year < 1900 || year > currentYear) {
                    return 'Year must be between 1900 and $currentYear';
                  }

                  return null; // ✅ VALID
                },
              ),

              const SizedBox(height: 10),
              TextField(
                controller: _textController,
                maxLines: 6,
                style: const TextStyle(
                  //
                  color: Colors.white, // <-- text color
                ),
                decoration: const InputDecoration(
                  hintText: "What's on your mind?",
                  hintStyle: TextStyle(
                    color: Colors.white,
                  ), // optional: hint also white-ish
                  border: InputBorder.none,
                ),
              ),

              const SizedBox(height: 10),

              if (_mediaFile != null && !_isVideo)
                DraggableFramedPostImage(
                  imagePath: _mediaFile!.path,
                  transformationController: _transformationController,
                  caption: _nameController.text,
                  //  birthyear: int.tryParse(_yearOfBirthController.text),
                  deathyear: int.tryParse(_yearOfDeathController.text),
                  cremationDate: _cremationDate != null
                      ? "${_cremationDate!.year}-${_cremationDate!.month.toString().padLeft(2, '0')}-${_cremationDate!.day.toString().padLeft(2, '0')}"
                      : null,
                  cremationTime: _cremationTime != null
                      ? _formatTimeOfDay(_cremationTime!)
                      : null,
                  location: _locationController.text,
                  onRemove: () => setState(() {
                    _mediaFile = null;
                  }),
                ),

              if (_isVideo && _videoController != null)
                Stack(
                  children: [
                    AspectRatio(
                      aspectRatio: _videoController!.value.aspectRatio,
                      child: VideoPlayer(_videoController!),
                    ),
                    Positioned(
                      right: 0,
                      top: 0,
                      child: IconButton(
                        icon: const Icon(Icons.close, color: Colors.red),
                        onPressed: _clearVideo,
                      ),
                    ),
                  ],
                ),

              const SizedBox(height: 20),

              Wrap(
                spacing: 10,
                children: [
                  OutlinedButton.icon(
                    onPressed: _captureCamera,
                    icon: const Icon(
                      Icons.camera_alt,
                      color: Color(0xFFFFE066),
                    ),
                    label: const Text(
                      "Camera",
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _pickImageGallery,
                    icon: const Icon(Icons.image, color: Color(0xFFFFE066)),
                    label: const Text(
                      "Gallery",
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                  // OutlinedButton.icon(
                  //   onPressed: _pickVideo,
                  //   icon: const Icon(
                  //     Icons.video_library,
                  //     color: Color(0xFFFFE066),
                  //   ),
                  //   label: const Text(
                  //     "Video",
                  //     style: TextStyle(color: Colors.white),
                  //   ),
                  // ),
                ],
              ),

              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _locationController,
                      style: const TextStyle(
                        color: Colors.white, // <-- text color
                      ),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(
                          Icons.location_on,
                          color: Color(0xFFFFE066),
                        ),
                        hintText: 'Salt AL-my App Location',

                        border: const OutlineInputBorder(),
                        hintStyle: TextStyle(
                          color: Colors.white,
                        ), // optional: hint also white-ish
                        errorText: _locationError,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 42,
                    height: 40,
                    child: OutlinedButton(
                      onPressed: _locating ? null : _getCurrentLocationAndTime,
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(40, 40),
                      ),
                      child: _locating
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(
                              Icons.my_location,
                              color: Color(0xFFFFE066),
                            ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _buriedLocationController,
                      style: const TextStyle(
                        color: Colors.white, // <-- text color
                      ),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(
                          Icons.location_on,
                          color: Color(0xFFFFE066),
                        ),
                        hintText: ' Burial Location',

                        border: const OutlineInputBorder(),
                        hintStyle: TextStyle(
                          color: Colors.white,
                        ), // optional: hint also white-ish
                        errorText: _locationError,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 42,
                    height: 40,
                    child: OutlinedButton(
                      onPressed: _searching
                          ? null
                          : _searchCurrentLocationAndTime,
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(40, 40),
                      ),
                      child: _searching
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(
                              Icons.my_location,
                              color: Color(0xFFFFE066),
                            ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              InkWell(
                onTap: () async {
                  final DateTime? picked = await showDatePicker(
                    context: context,
                    initialDate: _cremationDate ?? DateTime.now(),
                    firstDate: DateTime(1900),
                    lastDate: DateTime(2100),
                    helpText: 'SELECT DATE',
                  );
                  if (picked != null) {
                    final TimeOfDay? timePicked = await showTimePicker(
                      context: context,
                      initialTime: _cremationTime ?? TimeOfDay.now(),
                    );
                    setState(() {
                      _cremationDate = picked;
                      if (timePicked != null) {
                        _cremationTime = timePicked;
                      }
                    });
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 15,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.calendar_today, color: Color(0xFFFFE066)),
                      const SizedBox(width: 10),
                      Text(
                        _cremationDate == null
                            ? 'Select Salat al my App (Required)'
                            : 'Burial Date: ${_cremationDate!.day}/${_cremationDate!.month}/${_cremationDate!.year}${_cremationTime != null ? ' • ${_formatTimeOfDay(_cremationTime!)}' : ''}',
                        style: TextStyle(
                          color: _cremationDate == null
                              ? Colors.white
                              : Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // const SizedBox(height: 12),
              // Row(
              //   children: [
              //     const Icon(Icons.event_available, color: Colors.teal),
              //     const SizedBox(width: 10),
              //     // Expanded(
              //     //   child: Text(
              //     //     _lastDate != null
              //     //         ? 'Last Date: ${_lastDate!.day}/${_lastDate!.month}/${_lastDate!.year}'
              //     //         : 'Last Date will be set after selecting cremation date',
              //     //     style: TextStyle(
              //     //       color: _lastDate == null
              //     //           ? Colors.white
              //     //           : Colors.white,
              //     //     ),
              //     //   ),
              //     // ),
              //   ],
              // ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _getCurrentLocationAndTime() async {
    _setError(null);

    print("BUTTON PRESSED");

    final allow = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text("Use Current Location?"),
          content: const Text(
            "This will use your device location to autofill address.",
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: const Text("Cancel"),
            ),
            TextButton(
              onPressed: () {
                print("ALLOW CLICKED");
                Navigator.of(dialogContext).pop(true);
              },
              child: const Text("Allow"),
            ),
          ],
        );
      },
    );

    print("ALLOW VALUE: $allow");

    if (allow != true) return;

    safeSetState(() => _locating = true);

    try {
      // Check location service
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _setError('Location is OFF. Opening settings...');
        await Geolocator.openLocationSettings();
        return;
      }

      // Check permission
      LocationPermission permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        _setError('Location permission denied');
        return;
      }

      if (permission == LocationPermission.deniedForever) {
        _setError('Permission permanently denied. Opening settings...');
        await Geolocator.openAppSettings();
        return;
      }

      print("GETTING LOCATION...");

      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      String area = '';
      try {
        final placemarks = await placemarkFromCoordinates(
          pos.latitude,
          pos.longitude,
        );

        if (placemarks.isNotEmpty) {
          final place = placemarks.first;
          area = [
            place.locality,
            place.administrativeArea,
            place.country,
          ].where((e) => e != null && e.isNotEmpty).join(', ');
        }
      } catch (e) {
        print("Geocoding error: $e");
      }

      safeSetState(() {
        _locationController.text = area.isNotEmpty
            ? area
            : '${pos.latitude}, ${pos.longitude}';
      });
    } catch (e) {
      _setError('Error: $e');
    } finally {
      safeSetState(() => _locating = false);
    }
  }

  Future<void> _searchCurrentLocationAndTime() async {
    _setError(null);

    final allow = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text("Use Current Location?"),
          content: const Text(
            "This will use your device location to autofill burial location.",
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: const Text("Cancel"),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              child: const Text("Allow"),
            ),
          ],
        );
      },
    );

    if (allow != true) return;

    safeSetState(() => _searching = true);

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _setError('Location is OFF. Opening settings...');
        await Geolocator.openLocationSettings();
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        _setError('Location permission denied');
        return;
      }

      if (permission == LocationPermission.deniedForever) {
        _setError('Permission permanently denied. Opening settings...');
        await Geolocator.openAppSettings();
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      String area = '';
      try {
        final placemarks = await placemarkFromCoordinates(
          pos.latitude,
          pos.longitude,
        );

        if (placemarks.isNotEmpty) {
          final place = placemarks.first;
          area = [
            place.locality,
            place.administrativeArea,
            place.country,
          ].where((e) => e != null && e.isNotEmpty).join(', ');
        }
      } catch (_) {}

      safeSetState(() {
        _buriedLocationController.text = area.isNotEmpty
            ? area
            : '${pos.latitude}, ${pos.longitude}';
      });
    } catch (e) {
      _setError('Error: $e');
    } finally {
      safeSetState(() => _searching = false);
    }
  }

  String _formatTimeOfDay(TimeOfDay time) {
    final int hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
    final String twoDigitMinutes = time.minute.toString().padLeft(2, '0');
    final String period = time.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour:$twoDigitMinutes $period';
  }
}
