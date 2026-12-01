import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Set icone task ottimizzato: un simbolo per concetto, niente doppioni.
/// Le chiavi legacy restano risolvibili via [_iconAlias] (dati salvati).
const Map<String, IconData> taskIcons = {
  // Corpo
  'water': Symbols.water_drop,
  'supplement': Symbols.medication,
  'teeth': Symbols.dentistry,
  'shower': Icons.shower,
  'weight': Symbols.monitor_weight,
  'sun': Symbols.sunny,
  // Mente
  'meditation': Symbols.self_improvement,
  'journal': Symbols.edit_note,
  'mood': Symbols.sentiment_satisfied,
  // Sonno
  'sleep': Symbols.bedtime,
  'alarm': Symbols.alarm,
  'moon': Symbols.dark_mode,
  // Cibo
  'food': Symbols.restaurant,
  'coffee': Symbols.local_cafe,
  'healthyfood': Symbols.nutrition,
  'cook': Symbols.cooking,
  'noalcohol': Symbols.no_drinks,
  // Movimento
  'run': Symbols.directions_run,
  'gym': Symbols.fitness_center,
  'walk': Symbols.directions_walk,
  'bike': Symbols.directions_bike,
  'swim': Symbols.pool,
  'stretch': Symbols.exercise,
  // Lavoro
  'work': Symbols.work,
  'focus': Symbols.timer,
  'code': Symbols.code,
  'task': Symbols.checklist,
  'email': Symbols.mail,
  // Studio
  'book': Symbols.menu_book,
  'study': Symbols.school,
  'language': Symbols.translate,
  'write': Symbols.edit,
  // Creativita
  'music': Symbols.music_note,
  'art': Symbols.palette,
  'camera': Symbols.photo_camera,
  'movie': Symbols.movie,
  'game': Symbols.sports_esports,
  'mic': Symbols.mic,
  // Sociale
  'people': Symbols.groups,
  'family': Symbols.family_restroom,
  'love': Symbols.favorite,
  'pet': Symbols.pets,
  'message': Symbols.chat,
  // Casa
  'home': Symbols.home,
  'clean': Symbols.cleaning_services,
  'laundry': Symbols.local_laundry_service,
  'shopping': Symbols.shopping_cart,
  'plant': Symbols.potted_plant,
  // Finanze
  'money': Symbols.payments,
  'savings': Symbols.savings,
  // Smettere
  'nosmoke': Symbols.smoke_free,
  'nophone': Symbols.mobile_off,
  'avoid': Symbols.do_not_disturb_on,
  // Natura
  'nature': Symbols.forest,
  // Simbolici
  'target': Symbols.adjust,
  'star': Symbols.star,
  'trophy': Symbols.emoji_events,
  'fire': Symbols.local_fire_department,
  'bolt': Symbols.bolt,
  'diamond': Symbols.diamond,
  'rocket': Symbols.rocket_launch,
  'check': Symbols.check_circle,
};

/// Segni degli ambienti: volutamente diversi (outline) da quelli delle task.
/// Sono contesti/luoghi, non abitudini. Le chiavi vecchie restano per non
/// rompere gli ambienti gia' salvati.
const Map<String, IconData> placeGlyphs = {
  'home': Icons.home_outlined,
  'building': Icons.apartment_outlined,
  'work': Icons.work_outline,
  'school': Icons.school_outlined,
  'gym': Icons.fitness_center,
  'coffee': Icons.local_cafe_outlined,
  'kitchen': Icons.kitchen_outlined,
  'bed': Icons.bed_outlined,
  'living': Icons.weekend_outlined,
  'park': Icons.park_outlined,
  'car': Icons.directions_car_outlined,
  'plane': Icons.flight_outlined,
  'tent': Icons.cabin_outlined,
  'city': Icons.location_city_outlined,
  'pin': Icons.place_outlined,
};

/// Chiavi vecchie (rimosse o rinominate) -> chiave nuova, per non far
/// perdere l'icona alle task gia' salvate e ai vecchi pack.
const Map<String, String> _iconAlias = {
  'dumbbell': 'gym',
  'drop': 'water',
  'pen': 'write',
  'pool': 'swim',
  'school': 'study',
  'timer': 'focus',
  'heart': 'love',
  'person': 'people',
  'phone': 'message',
  'clock': 'focus',
  'repeat': 'check',
  'leaf': 'nature',
  'guitar': 'music',
  'camera_alt': 'camera',
  'calculator': 'study',
  'computer': 'code',
  'folder': 'work',
  'assignment': 'task',
  'paper': 'task',
  'morning_cleaning': 'shower',
  'order': 'check',
  'turbo': 'bolt',
  'plane': 'nature',
  'train': 'nature',
  'car': 'nature',
  'bus': 'nature',
  'calendar': 'focus',
  'wifi': 'check',
  'cloud': 'check',
  'lock': 'avoid',
  'settings': 'work',
};

IconData taskIcon(String key) =>
    taskIcons[key] ?? taskIcons[_iconAlias[key]] ?? Icons.circle_outlined;

IconData placeGlyph(String key) => placeGlyphs[key] ?? Icons.place_outlined;
