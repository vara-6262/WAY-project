import 'dart:math';

/// Suggerimento automatico dell'icona dal nome della task.
/// Mappa parola-chiave -> chiave icona (IT + EN). Il match e'
/// indipendente dalla lingua UI: cerca comunque fra tutte le keyword.
class IconKeyword {
  final String key;
  final List<String> words;
  const IconKeyword(this.key, this.words);
}

const List<IconKeyword> iconKeywords = [
  IconKeyword('water', ['acqua', 'bere', 'bevi', 'idratazione', 'idratarsi', 'water', 'hydrate', 'hydration', 'drink water']),
  IconKeyword('supplement', ['integratore', 'integratori', 'vitamine', 'vitamina', 'melatonina', 'medicina', 'medicine', 'farmaco', 'pillola', 'supplement', 'vitamins', 'pills', 'meds', 'creatina', 'omega']),
  IconKeyword('teeth', ['denti', 'lavare i denti', 'spazzolino', 'filo interdentale', 'dentista', 'teeth', 'brush teeth', 'floss', 'dental']),
  IconKeyword('shower', ['doccia', 'docciarsi', 'shower', 'wash']),
  IconKeyword('weight', ['peso', 'pesarsi', 'bilancia', 'weight', 'weigh', 'scale']),
  IconKeyword('sun', ['sole', 'luce', 'luce mattutina', 'vitamina d', 'sun', 'sunlight', 'daylight', 'morning light']),
  IconKeyword('meditation', ['meditazione', 'meditare', 'mindfulness', 'yoga', 'respirazione', 'respirare', 'consapevolezza', 'calma', 'meditate', 'breathe', 'breathing', 'zen']),
  IconKeyword('journal', ['diario', 'journaling', 'gratitudine', 'riflessione', 'journal', 'diary', 'gratitude', 'reflect', 'note']),
  IconKeyword('mood', ['umore', 'emozioni', 'come mi sento', 'mood', 'feelings', 'emotion']),
  IconKeyword('sleep', ['dormire', 'sonno', 'a letto', 'andare a letto', 'riposo', 'sleep', 'bed', 'bedtime', 'rest']),
  IconKeyword('alarm', ['sveglia', 'svegliarsi', 'alzarsi', 'wake', 'wake up', 'alarm', 'get up', 'risveglio']),
  IconKeyword('moon', ['sera', 'notte', 'serale', 'evening', 'night', 'nighttime']),
  IconKeyword('food', ['mangiare', 'pasto', 'pranzo', 'cena', 'mangia', 'eat', 'meal', 'lunch', 'dinner', 'food']),
  IconKeyword('coffee', ['caffe', 'colazione', 'coffee', 'breakfast', 'tea', 'te']),
  IconKeyword('healthyfood', ['frutta', 'verdura', 'sano', 'dieta', 'mangiare sano', 'fruit', 'vegetables', 'veggies', 'healthy', 'diet', 'nutrition', 'salad']),
  IconKeyword('cook', ['cucinare', 'cucina', 'cook', 'cooking', 'meal prep', 'prepare']),
  IconKeyword('noalcohol', ['alcol', 'alcool', 'bere alcol', 'niente alcol', 'astinenza alcol', 'no alcohol', 'sober', 'drinking', 'quit drinking']),
  IconKeyword('run', ['corsa', 'correre', 'corri', 'cardio', 'jogging', 'run', 'running', 'jog']),
  IconKeyword('gym', ['palestra', 'allenamento', 'allenarsi', 'pesi', 'workout', 'gym', 'lift', 'training', 'fitness', 'forza']),
  IconKeyword('walk', ['camminare', 'passi', 'passeggiata', 'walk', 'steps', 'walking']),
  IconKeyword('bike', ['bici', 'bicicletta', 'ciclismo', 'bike', 'cycling', 'cycle']),
  IconKeyword('swim', ['nuoto', 'nuotare', 'piscina', 'swim', 'swimming', 'pool']),
  IconKeyword('stretch', ['stretching', 'allungamento', 'mobilita', 'stretch', 'mobility', 'warmup', 'riscaldamento']),
  IconKeyword('work', ['lavoro', 'lavorare', 'ufficio', 'work', 'office', 'job']),
  IconKeyword('focus', ['focus', 'sessione', 'pomodoro', 'concentrazione', 'deep work', 'focus session', 'sessione mattina', 'sessione pomeriggio']),
  IconKeyword('code', ['programmare', 'coding', 'codice', 'sviluppo', 'code', 'program', 'dev', 'leetcode']),
  IconKeyword('task', ['task', 'compito', 'to-do', 'lista', 'todo', 'checklist', 'faccende']),
  IconKeyword('email', ['email', 'mail', 'posta', 'inbox']),
  IconKeyword('book', ['leggere', 'lettura', 'libro', 'read', 'reading', 'book']),
  IconKeyword('study', ['studiare', 'studio', 'scuola', 'corso', 'imparare', 'lezione', 'study', 'learn', 'school', 'course', 'class', 'esame', 'exam']),
  IconKeyword('language', ['lingua', 'lingue', 'inglese', 'spagnolo', 'duolingo', 'language', 'english', 'spanish', 'vocabulary', 'vocaboli']),
  IconKeyword('write', ['scrivere', 'scrittura', 'write', 'writing', 'blog', 'tesi']),
  IconKeyword('music', ['musica', 'strumento', 'chitarra', 'piano', 'suonare', 'music', 'guitar', 'instrument', 'practice music']),
  IconKeyword('art', ['arte', 'disegno', 'disegnare', 'pittura', 'dipingere', 'art', 'draw', 'drawing', 'paint']),
  IconKeyword('camera', ['foto', 'fotografia', 'scattare', 'photo', 'photography', 'camera']),
  IconKeyword('movie', ['film', 'serie', 'cinema', 'movie', 'series', 'watch', 'show', 'netflix']),
  IconKeyword('game', ['videogiochi', 'giocare', 'gaming', 'game', 'videogame', 'console']),
  IconKeyword('mic', ['cantare', 'canto', 'podcast', 'registrare', 'voce', 'sing', 'singing', 'record']),
  IconKeyword('people', ['amici', 'sociale', 'uscire', 'gruppo', 'friends', 'social', 'hangout', 'socializzare']),
  IconKeyword('family', ['famiglia', 'genitori', 'figli', 'family', 'parents', 'kids', 'mamma', 'papa']),
  IconKeyword('love', ['amore', 'partner', 'coppia', 'cura di se', 'love', 'relationship', 'self-care', 'self care', 'gratitudine']),
  IconKeyword('pet', ['animale', 'cane', 'gatto', 'pet', 'dog', 'cat', 'walk dog']),
  IconKeyword('message', ['messaggio', 'messaggiare', 'chiamare', 'chiamata', 'telefonare', 'message', 'text', 'call', 'chat']),
  IconKeyword('home', ['casa', 'home', 'house', 'faccende domestiche']),
  IconKeyword('clean', ['pulire', 'pulizie', 'riordinare', 'clean', 'tidy', 'cleaning', 'ambiente di lavoro']),
  IconKeyword('laundry', ['bucato', 'lavatrice', 'laundry', 'washing', 'stirare']),
  IconKeyword('shopping', ['spesa', 'fare la spesa', 'shopping', 'groceries', 'supermercato']),
  IconKeyword('plant', ['piante', 'giardino', 'innaffiare', 'plant', 'garden', 'water plants', 'orto']),
  IconKeyword('money', ['spese', 'budget', 'soldi', 'spending', 'money', 'expense', 'finanze']),
  IconKeyword('savings', ['risparmio', 'risparmiare', 'savings', 'save money', 'investire', 'invest']),
  IconKeyword('nosmoke', ['fumo', 'fumare', 'sigaretta', 'smettere di fumare', 'smoking', 'cigarette', 'quit smoking', 'svapo', 'vape']),
  IconKeyword('nophone', ['telefono', 'social', 'scroll', 'detox', 'screen time', 'no phone', 'phone', 'social media', 'instagram', 'tiktok']),
  IconKeyword('avoid', ['astinenza', 'evitare', 'smettere', 'vizio', 'avoid', 'quit', 'abstain', 'nofap', 'porn']),
  IconKeyword('nature', ['natura', 'aria aperta', 'parco', 'outdoor', 'nature', 'outdoors', 'park', 'hiking', 'trekking']),
  IconKeyword('target', ['obiettivo', 'target', 'goal', 'obiettivi', 'mira']),
  IconKeyword('star', ['importante', 'preferito', 'star', 'favorite', 'important']),
  IconKeyword('trophy', ['premio', 'vittoria', 'ricompensa', 'trophy', 'reward', 'win', 'achievement']),
  IconKeyword('fire', ['streak', 'costanza', 'serie', 'fire', 'hot']),
  IconKeyword('bolt', ['energia', 'carica', 'bolt', 'energy', 'power', 'produttivita']),
  IconKeyword('diamond', ['status', 'valore', 'prezioso', 'premium', 'lusso', 'diamond', 'value']),
  IconKeyword('rocket', ['progetto', 'lancio', 'rocket', 'launch', 'project', 'side project']),
  IconKeyword('check', ['fatto', 'generico', 'done', 'check', 'habit', 'abitudine']),
];

const Map<String, String> _accents = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a',
  'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e',
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i',
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o',
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u',
  'ç': 'c', 'ñ': 'n',
};

String _norm(String s) {
  final b = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    final a = _accents[ch] ?? ch;
    final ok = (a.codeUnitAt(0) >= 97 && a.codeUnitAt(0) <= 122) ||
        (a.codeUnitAt(0) >= 48 && a.codeUnitAt(0) <= 57);
    b.write(ok ? a : ' ');
  }
  return b.toString().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).join(' ');
}

/// Restituisce la chiave icona piu' probabile per [name], o null se nessuna
/// keyword aggancia (in quel caso il chiamante tiene l'icona corrente).
String? suggestIcon(String name) {
  final n = _norm(name);
  if (n.isEmpty) return null;
  final words = n.split(' ');
  String? best;
  var bestScore = 0;
  for (final e in iconKeywords) {
    for (final kwRaw in e.words) {
      final kw = _norm(kwRaw);
      if (kw.isEmpty) continue;
      var sc = 0;
      if (kw.contains(' ')) {
        if (n.contains(kw)) sc = 100 + kw.length; // frase intera
      } else {
        for (final w in words) {
          if (w == kw) {
            sc = max(sc, 50 + kw.length); // parola esatta
          } else if (w.length >= 4 &&
              kw.length >= 4 &&
              (w.startsWith(kw) || kw.startsWith(w))) {
            sc = max(sc, 20 + min(w.length, kw.length)); // prefisso
          }
        }
      }
      if (sc > bestScore) {
        bestScore = sc;
        best = e.key;
      }
    }
  }
  return best;
}
