// Art gallery entry point:
//   flutter run -d chrome -t lib/main_gallery.dart
//   flutter build web -t lib/main_gallery.dart --web-renderer canvaskit -o build/gallery
// Pages: ?page=scene|heroes|closeup|env|icons|vfx
import 'package:flutter/material.dart';

import 'dev/art_gallery.dart';

void main() => runApp(const ArtGalleryApp());
