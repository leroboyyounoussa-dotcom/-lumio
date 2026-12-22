import 'package:flutter/foundation.dart';

/// Incremente quand une video est publiee ou supprimee,
/// pour rafraichir l'accueil et les profils.
final ValueNotifier<int> videosChanged = ValueNotifier<int>(0);
