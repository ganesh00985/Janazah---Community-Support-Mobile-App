import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class DraggableFramedPostImage extends StatelessWidget {
  final String imagePath;
  final TransformationController? transformationController;
  final String? caption;
  final int? birthyear;
  final int? deathyear;
  final String? cremationDate;
  final String? cremationTime;
  final String? location;
  final VoidCallback? onRemove;

  const DraggableFramedPostImage({
    super.key,
    required this.imagePath,
    this.transformationController,
    this.caption,
    this.birthyear,
    this.deathyear,
    this.cremationDate,
    this.cremationTime,
    this.location,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    const double containerHeight = 447;
    const double portraitDiameter = 208.7;

    return SizedBox(
      // Wrapped in SizedBox to constrain height and prevent overflow
      height: containerHeight,
      width: double.infinity,
      child: Stack(
        children: [
          SizedBox(
            width: double.infinity,
            height: containerHeight,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Frame background (full-bleed)
                Positioned.fill(
                  child: Image.asset('assets/images/ja.png', fit: BoxFit.cover),
                ),

                // Circular clipped portrait in the center - Draggable!
                Positioned(
                  top: 84,
                  right: 62.7,
                  child: SizedBox(
                    width: portraitDiameter,
                    height: portraitDiameter,
                    child: ClipOval(
                      child: InteractiveViewer(
                        transformationController: transformationController,
                        boundaryMargin: const EdgeInsets.all(100),
                        minScale: 1.0,
                        maxScale: 5.0,
                        constrained:
                            true, // Force child to match viewport size initially
                        child: SizedBox(
                          width: portraitDiameter,
                          height: portraitDiameter,
                          child: Image.file(
                            File(imagePath),
                            fit: BoxFit.cover,
                            width: portraitDiameter,
                            height: portraitDiameter,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Caption + details
                IgnorePointer(
                  child: Column(
                    children: [
                      const SizedBox(height: 331),

                      // Name/Caption
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 40),
                        child: Text(
                          caption ?? "",
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.ibarraRealNova(
                            fontStyle: FontStyle.italic,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: Colors.black,
                            letterSpacing: 1.2,
                            height: 1.2,
                          ),
                        ),
                      ),

                      const SizedBox(height: 5),

                      // Years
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

                      const SizedBox(height: 5),

                      // Ribbon + Cremation Info
                      Row(
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(left: 25),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Image.asset(
                                  "assets/images/ribbon.png",
                                  width: 125,
                                  height: 47,
                                ),
                                Text(
                                  "  My App",
                                  style: GoogleFonts.ibarraRealNova(
                                    fontStyle: FontStyle.italic,
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.black,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(width: 1),

                          if (cremationDate != null &&
                              cremationDate!.trim().isNotEmpty &&
                              cremationDate!.toLowerCase() != 'null')
                            Expanded(
                              child: Container(
                                margin: const EdgeInsets.only(
                                  top: 1,
                                  bottom: 1,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 2,
                                  vertical: 8,
                                ),
                                child: Row(
                                  children: [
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
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Remove button
          if (onRemove != null)
            Positioned(
              right: 10,
              top: 10,
              child: CircleAvatar(
                backgroundColor: Colors.black54,
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: onRemove,
                ),
              ),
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
