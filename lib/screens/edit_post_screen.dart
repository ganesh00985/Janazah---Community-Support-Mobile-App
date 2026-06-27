import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import '../models/post.dart';
import '../widgets/draggable_framed_post_image.dart';

class EditPostScreen extends StatefulWidget {
  final Post post;
  const EditPostScreen({super.key, required this.post});

  @override
  State<EditPostScreen> createState() => _EditPostScreenState();
}

class _EditPostScreenState extends State<EditPostScreen> {
  // ---------- CONFIG ----------
  static const String editApiUrl = 'baseUrl/edit-post.php';
  // ----------------------------

  late final TextEditingController _contentController;
  late final TextEditingController _locationController;
  late final TextEditingController _nameController;
  final TextEditingController _yearOfDeathController = TextEditingController();
  DateTime? _lastDate;
  TimeOfDay? _lastTime;
  bool _saving = false;
  bool _loading = true;
  final ImagePicker _picker = ImagePicker();
  String? _pendingImagePath;
  String? _serverFilePath;
  String? _serverLastDate;

  // For Draggable/Croppable image
  final TransformationController _transformationController =
      TransformationController();

  @override
  void initState() {
    super.initState();
    _contentController = TextEditingController(text: widget.post.content);
    _locationController = TextEditingController(text: widget.post.location);
    _nameController = TextEditingController(
      text: widget.post.fullName.isNotEmpty
          ? widget.post.fullName
          : widget.post.name,
    );
    // Year of death: set initial text from the post if available
    _yearOfDeathController.text = widget.post.yearofdeath != 0
        ? widget.post.yearofdeath.toString()
        : '';
    // Initialize last date/time from passed Post if available
    if (widget.post.cremationDate != null &&
        widget.post.cremationDate!.isNotEmpty) {
      final parsed = DateTime.tryParse(widget.post.cremationDate!);
      if (parsed != null) _lastDate = parsed;
    }
    if (widget.post.cremationTime != null &&
        widget.post.cremationTime!.isNotEmpty) {
      final tod = _parseTimeStringToTimeOfDay(widget.post.cremationTime!);
      if (tod != null) _lastTime = tod;
    }
    _fetchPostDetails();
  }

  Future<void> _fetchPostDetails() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token') ?? '';
      final resp = await http
          .get(
            Uri.parse('baseUrl/get-customer-posts.php'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 20));
      if (resp.statusCode == 200) {
        final data = _extractLastJson(resp.body);
        final List<dynamic> postsJson = (data['posts'] ?? []) as List<dynamic>;
        final String idStr = widget.post.id.toString();
        final Map<String, dynamic>? match = postsJson
            .cast<Map<String, dynamic>?>()
            .firstWhere(
              (m) =>
                  (m?['post_id']?.toString() ?? m?['id']?.toString() ?? '') ==
                  idStr,
              orElse: () => null,
            );
        if (match != null) {
          final content = (match['content'] ?? widget.post.content).toString();
          final location = (match['location'] ?? widget.post.location)
              .toString();
          final filePath = (match['file_path'] ?? match['filePath'] ?? '')
              .toString();
          final lastDate = (match['last_date'] ?? match['cremation_date'] ?? '')
              .toString();
          final lastTimeRaw =
              (match['last_time'] ?? match['cremation_time'] ?? '').toString();

          if (mounted) {
            _contentController.text = content;
            _locationController.text = location;

            // Populate name if provided by server
            final serverName =
                (match['full_name'] ??
                        match['customer_name'] ??
                        match['name'] ??
                        '')
                    .toString();
            if (serverName.isNotEmpty) {
              _nameController.text = serverName;
            }

            // Populate year of death from server if present
            final serverYod =
                (match['year_of_death'] ??
                        match['yearofdeath'] ??
                        match['death_year'] ??
                        '')
                    .toString();
            if (serverYod.isNotEmpty) {
              _yearOfDeathController.text = serverYod;
            }

            _serverFilePath = filePath.isEmpty ? null : filePath;
            _serverLastDate = lastDate.isEmpty ? null : lastDate;
            if (_serverLastDate != null) {
              _lastDate = DateTime.tryParse(_serverLastDate!);
            }
            // parse time if provided from server (or derive from last_date)
            if (lastTimeRaw.isNotEmpty) {
              final tod = _parseTimeStringToTimeOfDay(lastTimeRaw);
              if (tod != null) _lastTime = tod;
            } else if (_serverLastDate != null && _lastTime == null) {
              // try to extract time component from last_date string
              final last = _serverLastDate!;
              final matchTime = RegExp(
                r"(\d{2}):(\d{2})(?::\d{2})?",
              ).firstMatch(last);
              if (matchTime != null) {
                final hh = int.tryParse(matchTime.group(1) ?? '0') ?? 0;
                final mm = int.tryParse(matchTime.group(2) ?? '0') ?? 0;
                _lastTime = TimeOfDay(hour: hh, minute: mm);
              }
            }
          }
        }
      } else {
        debugPrint('[EditPost] fetchPostDetails non-200: ${resp.statusCode}');
      }
    } catch (e) {
      debugPrint('[EditPost] Error fetching post details: $e');
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _contentController.dispose();
    _locationController.dispose();
    _nameController.dispose();
    _yearOfDeathController.dispose();
    super.dispose();
  }

  Future<void> _saveAll() async {
    final String newContent = _contentController.text.trim();
    final String newLocation = _locationController.text.trim();
    final String postIdStr = widget.post.id.toString();

    // Build last_date with time if available
    String? lastDateStr;
    if (_lastDate != null) {
      final dateStr =
          "${_lastDate!.year}-${_lastDate!.month.toString().padLeft(2, '0')}-${_lastDate!.day.toString().padLeft(2, '0')}";
      if (_lastTime != null) {
        final timeStr =
            "${_lastTime!.hour.toString().padLeft(2, '0')}:${_lastTime!.minute.toString().padLeft(2, '0')}";
        lastDateStr = "$dateStr $timeStr";
      } else {
        lastDateStr = dateStr;
      }
    } else {
      lastDateStr = _serverLastDate;
    }

    setState(() => _saving = true);

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token') ?? '';

      // Build payload - backend expects JSON with 'id' field required
      final Map<String, dynamic> payload = <String, dynamic>{};
      payload['id'] = postIdStr; // Required by backend
      payload['content'] = newContent.isNotEmpty
          ? newContent
          : widget.post.content;
      final newName = _nameController.text.trim();
      if (newName.isNotEmpty) {
        payload['full_name'] = newName;
        payload['customer_name'] = newName;
        payload['name'] = newName;
      }
      final yod = _yearOfDeathController.text.trim();
      if (yod.isNotEmpty) payload['year_of_death'] = yod;
      payload['location'] = newLocation;
      if (lastDateStr != null && lastDateStr.isNotEmpty) {
        payload['last_date'] = lastDateStr;
      }
      // Include existing file_path if no new image is selected
      // Only include if it exists and is not null/empty
      if (_pendingImagePath == null) {
        final existingFilePath = _serverFilePath ?? widget.post.filePath;
        if (existingFilePath != null && existingFilePath.trim().isNotEmpty) {
          payload['file_path'] = existingFilePath.trim();
        } else {
          debugPrint(
            '[EditPost] file_path is null/empty, not including in payload',
          );
        }
        // If file_path is null, don't include it in payload (backend will handle as null)
      }

      debugPrint('[EditPost] Payload before sending: ${jsonEncode(payload)}');

      http.Response response;

      // Use multipart when image is selected (like create-post does)
      // Backend can handle both JSON and multipart
      if (_pendingImagePath != null) {
        // Use multipart form data to upload the image file
        response = await _postMultipartWithImage(
          editApiUrl,
          token,
          payload,
          _pendingImagePath!,
        );
      } else {
        // Send JSON without image
        response = await _postJson(editApiUrl, token, payload);
      }

      debugPrint(
        '[EditPost] Response ${response.statusCode}: ${response.body}',
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final data = _extractLastJson(response.body);
        final success =
            (data['status']?.toString().toLowerCase() ?? '') == 'success';
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Post updated successfully')),
          );
          Navigator.pop(context, true);
        } else {
          final msg = data['message']?.toString() ?? 'Failed to update post';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(msg), backgroundColor: Colors.red),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Server error: ${response.statusCode}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      debugPrint('[EditPost] Error saving: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<http.Response> _postJson(String url, String token, Map payload) {
    return http
        .post(
          Uri.parse(url),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 30));
  }

  Future<http.Response> _postMultipartWithImage(
    String url,
    String token,
    Map<String, dynamic> payload,
    String localImagePath,
  ) async {
    final file = File(localImagePath);
    if (!await file.exists()) {
      throw Exception('Selected image file not found.');
    }

    final uri = Uri.parse(url);
    final request = http.MultipartRequest('POST', uri);
    request.headers['Authorization'] = 'Bearer $token';

    // Add all payload fields as form fields
    payload.forEach((key, value) {
      if (value != null) {
        request.fields[key] = value.toString();
      }
    });

    debugPrint(
      '[EditPost] Sending multipart with image. Fields: ${request.fields}',
    );

    // Attach the file under multiple common field names (like create-post does)
    final uploadFieldNames = ['file_path', 'image', 'file', 'media', 'photo'];
    for (final field in uploadFieldNames) {
      try {
        request.files.add(
          await http.MultipartFile.fromPath(field, localImagePath),
        );
      } catch (e) {
        debugPrint('[EditPost] Failed adding file for field $field: $e');
      }
    }

    final streamed = await request.send().timeout(const Duration(seconds: 60));
    return await http.Response.fromStream(streamed);
  }

  Map<String, dynamic> _extractLastJson(String input) {
    try {
      final lastBrace = input.lastIndexOf('}');
      if (lastBrace == -1) return {};
      final startPos = input.lastIndexOf('{', lastBrace);
      if (startPos == -1) return {};
      final jsonStr = input.substring(startPos, lastBrace + 1);
      final decoded = json.decode(jsonStr);
      if (decoded is Map<String, dynamic>) return decoded;
      return {};
    } catch (e) {
      debugPrint('[EditPost] _extractLastJson error: $e');
      try {
        final decoded = json.decode(input);
        if (decoded is Map<String, dynamic>) return decoded;
      } catch (_) {}
      return {};
    }
  }

  Future<void> _changeImage() async {
    final XFile? picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    setState(() {
      _pendingImagePath = picked.path;
      // Reset transformation
      _transformationController.value = Matrix4.identity();
    });
  }

  void _clearPendingImage() {
    setState(() {
      _pendingImagePath = null;
    });
  }

  TimeOfDay? _parseTimeStringToTimeOfDay(String input) {
    final s = input.trim();
    if (s.isEmpty) return null;
    // Try formats like "12:30 PM" or "23:15" or "YYYY-MM-DD HH:MM"
    // First try to find HH:MM with optional AM/PM
    final ampmMatch = RegExp(
      r'^(\d{1,2}):(\d{2})\s*([AaPp][Mm])?$',
    ).firstMatch(s);
    if (ampmMatch != null) {
      final h = int.tryParse(ampmMatch.group(1) ?? '0') ?? 0;
      final m = int.tryParse(ampmMatch.group(2) ?? '0') ?? 0;
      final ampm = ampmMatch.group(3);
      if (ampm != null && ampm.isNotEmpty) {
        final isPm = ampm.toLowerCase() == 'pm';
        final hour24 = (h % 12) + (isPm ? 12 : 0);
        return TimeOfDay(hour: hour24, minute: m);
      }
      return TimeOfDay(hour: h, minute: m);
    }
    // Try extract from datetime like "YYYY-MM-DD HH:MM[:SS]"
    final dtMatch = RegExp(
      r'\d{4}-\d{2}-\d{2}[ T](\d{2}):(\d{2})',
    ).firstMatch(s);
    if (dtMatch != null) {
      final hh = int.tryParse(dtMatch.group(1) ?? '0') ?? 0;
      final mm = int.tryParse(dtMatch.group(2) ?? '0') ?? 0;
      return TimeOfDay(hour: hh, minute: mm);
    }
    return null;
  }

  String _formatTimeOfDay(TimeOfDay time) {
    final int hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
    final String twoDigitMinutes = time.minute.toString().padLeft(2, '0');
    final String period = time.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour:$twoDigitMinutes $period';
  }

  Future<void> _fillCurrentLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Location services are disabled')),
          );
        }
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Location permission denied')),
            );
          }
          return;
        }
      }
      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Location permission permanently denied'),
            ),
          );
        }
        return;
      }

      final Position pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.best,
      );
      final List<Placemark> placemarks = await placemarkFromCoordinates(
        pos.latitude,
        pos.longitude,
      );
      if (placemarks.isNotEmpty) {
        final p = placemarks.first;
        final parts = <String>[];
        if (p.name != null && p.name!.isNotEmpty) parts.add(p.name!);
        if (p.locality != null && p.locality!.isNotEmpty)
          parts.add(p.locality!);
        if (p.subAdministrativeArea != null &&
            p.subAdministrativeArea!.isNotEmpty)
          parts.add(p.subAdministrativeArea!);
        if (p.administrativeArea != null && p.administrativeArea!.isNotEmpty)
          parts.add(p.administrativeArea!);
        if (p.country != null && p.country!.isNotEmpty) parts.add(p.country!);
        final address = parts.join(', ');
        setState(() {
          _locationController.text = address;
        });
      } else {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Unable to determine address')),
          );
      }
    } catch (e) {
      debugPrint('[EditPost] _fillCurrentLocation error: $e');
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Location error: $e')));
    }
  }

  String _buildFileUrl(String? filePath) {
    if (filePath == null) return '';
    final p = filePath.trim();
    if (p.isEmpty) return '';
    if (p.startsWith('http://') || p.startsWith('https://')) return p;
    final cleaned = p.startsWith('/') ? p.substring(1) : p;
    return 'baseUrl/$cleaned';
  }

  @override
  Widget build(BuildContext context) {
    // Build a normal list of widgets (no collection-if / spread)
    final List<Widget> columnChildren = <Widget>[];

    // main content area
    columnChildren.add(
      Expanded(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _buildInnerChildren(),
            ),
          ),
        ),
      ),
    );

    // action button area
    columnChildren.add(
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _saving ? null : _saveAll,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save, color: Color(0xFFFFE066)),
            label: const Text(
              'Save Changes',
              style: TextStyle(color: Colors.black),
            ),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color.fromARGB(
          255,
          35,
          40,
          43,
        ), // Gold background
        iconTheme: const IconThemeData(color: Color(0xFFFFE066)),
        title: const Text('Edit Post'),
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: Color(0xFFFFE066),
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
        actions: [
          if (_pendingImagePath != null)
            IconButton(
              icon: const Icon(Icons.clear, color: Color(0xFFFFE066)),
              tooltip: 'Clear selected image',
              onPressed: _clearPendingImage,
            ),
        ],
      ),
      backgroundColor: const Color.fromARGB(255, 35, 40, 43),
      body: SafeArea(child: Column(children: columnChildren)),
    );
  }

  // Build inner column children without using spread/collection-if
  List<Widget> _buildInnerChildren() {
    final List<Widget> children = <Widget>[];

    if (_loading) {
      children.add(
        const Padding(
          padding: EdgeInsets.only(top: 80),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
      return children;
    }

    // not loading -> add form controls
    children.addAll([
      Row(
        children: const [
          CircleAvatar(
            backgroundImage: AssetImage('assets/images/profile.png'),
            radius: 22,
          ),
          SizedBox(width: 10),
          Text(
            "You",
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: Colors.white,
            ),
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
      TextFormField(
        controller: _yearOfDeathController,
        keyboardType: TextInputType.number,
        maxLength: 4,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        style: const TextStyle(color: Colors.white),
        decoration: const InputDecoration(
          labelText: 'Year of Death',
          labelStyle: TextStyle(color: Colors.white),
          hintText: 'Year of Death',
          hintStyle: TextStyle(color: Colors.white54),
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
          return null;
        },
      ),

      const SizedBox(height: 10),
      const SizedBox(height: 16),
      const Text('Content', style: TextStyle(color: Colors.white)),
      const SizedBox(height: 6),
      TextField(
        controller: _contentController,
        maxLines: 5,
        style: const TextStyle(color: Colors.black),
        decoration: const InputDecoration(
          border: OutlineInputBorder(
            borderSide: BorderSide(color: Colors.grey),
          ),
          enabledBorder: OutlineInputBorder(
            borderSide: BorderSide(color: Colors.grey),
          ),
          focusedBorder: OutlineInputBorder(
            borderSide: BorderSide(color: Colors.grey),
          ),
          hintText: 'Write something... (content)',
          hintStyle: TextStyle(color: Colors.black),
          filled: true,
          fillColor: Colors.white,
        ),
      ),
      const SizedBox(height: 16),
    ]);

    if (_pendingImagePath != null) {
      children.add(
        DraggableFramedPostImage(
          imagePath: _pendingImagePath!,
          transformationController: _transformationController,
          caption: _nameController.text,
          deathyear: int.tryParse(_yearOfDeathController.text),
          cremationDate: _lastDate != null
              ? "${_lastDate!.year}-${_lastDate!.month.toString().padLeft(2, '0')}-${_lastDate!.day.toString().padLeft(2, '0')}"
              : null,
          cremationTime: _lastTime != null
              ? _formatTimeOfDay(_lastTime!)
              : null,
          onRemove: _clearPendingImage,
        ),
      );
    } else if ((_serverFilePath != null && _serverFilePath!.isNotEmpty) ||
        (widget.post.filePath != null && widget.post.filePath!.isNotEmpty)) {
      children.add(
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.network(
            _buildFileUrl(_serverFilePath ?? widget.post.filePath),
            fit: BoxFit.cover,
            height: 200,
            errorBuilder: (_, _, _) => Container(
              height: 200,
              color: Colors.white,
              alignment: Alignment.center,
              child: const Text(
                'Media unavailable',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ),
        ),
      );
    }

    children.add(const SizedBox(height: 8));
    children.add(
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: _changeImage,
          icon: const Icon(Icons.image_outlined, color: Color(0xFFFFE066)),
          label: const Text(
            'Pick Image',
            style: TextStyle(color: Colors.white),
          ),
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: Colors.grey),
          ),
        ),
      ),
    );

    children.addAll([
      const SizedBox(height: 20),
      const Text('Location', style: TextStyle(color: Colors.white)),
      const SizedBox(height: 6),
      TextField(
        controller: _locationController,
        style: const TextStyle(color: Colors.black),
        decoration: InputDecoration(
          border: const OutlineInputBorder(
            borderSide: BorderSide(color: Colors.grey),
          ),
          enabledBorder: const OutlineInputBorder(
            borderSide: BorderSide(color: Colors.grey),
          ),
          focusedBorder: const OutlineInputBorder(
            borderSide: BorderSide(color: Colors.grey),
          ),
          hintText: 'Add a location',
          hintStyle: const TextStyle(color: Colors.white),
          prefixIcon: const Icon(
            Icons.location_on_outlined,
            color: Color(0xFFFFE066),
          ),
          // Button to auto-fill current location (reverse-geocoded)
          suffixIcon: IconButton(
            icon: const Icon(Icons.my_location, color: Color(0xFFFFE066)),
            tooltip: 'Use current location',
            onPressed: _fillCurrentLocation,
          ),
          filled: true,
          fillColor: Colors.white,
        ),
      ),
      const SizedBox(height: 20),
      const Text('Last Date', style: TextStyle(color: Colors.white)),
      const SizedBox(height: 6),
    ]);

    // Date picker
    children.add(
      InkWell(
        onTap: () async {
          final DateTime initial = _lastDate ?? DateTime.now();
          final DateTime? picked = await showDatePicker(
            context: context,
            initialDate: initial,
            firstDate: DateTime(2000),
            lastDate: DateTime(2100),
            helpText: 'SELECT LAST DATE',
          );
          if (picked != null) {
            setState(() {
              _lastDate = picked;
            });
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: Colors.grey),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              const Icon(Icons.event_outlined, color: Color(0xFFFFE066)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _lastDate == null
                      ? (_serverLastDate == null
                            ? 'Select Last Date'
                            : 'Last Date: $_serverLastDate')
                      : 'Last Date: ${_lastDate!.day}/${_lastDate!.month}/${_lastDate!.year}',
                  style: const TextStyle(color: Colors.black),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    // Time picker - only show if date is selected
    if (_lastDate != null) {
      children.add(const SizedBox(height: 12));
      children.add(
        InkWell(
          onTap: () async {
            final TimeOfDay initial = _lastTime ?? TimeOfDay.now();
            final TimeOfDay? picked = await showTimePicker(
              context: context,
              initialTime: initial,
              helpText: 'SELECT TIME',
            );
            if (picked != null) {
              setState(() {
                _lastTime = picked;
              });
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: Colors.grey),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.access_time_outlined,
                  color: Color(0xFFFFE066),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _lastTime == null
                        ? 'Select Time'
                        : 'Time: ${_lastTime!.hour.toString().padLeft(2, '0')}:${_lastTime!.minute.toString().padLeft(2, '0')}',
                    style: const TextStyle(color: Colors.black),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return children;
  }
}
