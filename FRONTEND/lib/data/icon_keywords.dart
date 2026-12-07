import 'dart:math';

/// Suggerimento automatico dell'icona dal nome della task.
/// Mappa parola-chiave -> chiave icona (IT + EN + ES + FR). Il match e'
/// indipendente dalla lingua UI: cerca comunque fra tutte le keyword.
class IconKeyword {
  final String key;
  final List<String> words;
  const IconKeyword(this.key, this.words);
}

const List<IconKeyword> iconKeywords = [
  IconKeyword('water', ['acqua', 'bere', 'bevi', 'idratazione', 'idratarsi', 'water', 'hydrate', 'hydration', 'drink water', 'agua', 'beber', 'hidratacion', 'eau', 'boire', 'hydratation']),
  IconKeyword('supplement', ['integratore', 'integratori', 'vitamine', 'vitamina', 'melatonina', 'medicina', 'medicine', 'farmaco', 'pillola', 'supplement', 'vitamins', 'pills', 'meds', 'creatina', 'omega', 'suplemento', 'vitaminas', 'medicina', 'pastilla', 'complement', 'vitamines', 'medicament', 'pilule']),
  IconKeyword('teeth', ['denti', 'lavare i denti', 'spazzolino', 'filo interdentale', 'dentista', 'teeth', 'brush teeth', 'floss', 'dental', 'dientes', 'cepillarse', 'dental', 'dents', 'brosser', 'dentaire']),
  IconKeyword('shower', ['doccia', 'docciarsi', 'shower', 'wash', 'ducha', 'ducharse', 'douche']),
  IconKeyword('weight', ['peso', 'pesarsi', 'bilancia', 'weight', 'weigh', 'scale', 'peso', 'pesarse', 'bascula', 'poids', 'peser', 'balance']),
  IconKeyword('sun', ['sole', 'luce', 'luce mattutina', 'vitamina d', 'sun', 'sunlight', 'daylight', 'morning light', 'sol', 'luz', 'luz matinal', 'soleil', 'lumiere', 'lumiere du matin']),
  IconKeyword('meditation', ['meditazione', 'meditare', 'mindfulness', 'yoga', 'respirazione', 'respirare', 'consapevolezza', 'calma', 'meditate', 'breathe', 'breathing', 'zen', 'meditacion', 'meditar', 'respiracion', 'yoga', 'meditation', 'mediter', 'respiration', 'respirer']),
  IconKeyword('journal', ['diario', 'journaling', 'gratitudine', 'riflessione', 'journal', 'diary', 'gratitude', 'reflect', 'note', 'diario', 'gratitud', 'reflexion', 'journal', 'gratitude']),
  IconKeyword('mood', ['umore', 'emozioni', 'come mi sento', 'mood', 'feelings', 'emotion', 'humor', 'animo', 'emociones', 'humeur', 'emotions']),
  IconKeyword('sleep', ['dormire', 'sonno', 'a letto', 'andare a letto', 'riposo', 'sleep', 'bed', 'bedtime', 'rest', 'dormir', 'sueno', 'cama', 'sommeil', 'lit']),
  IconKeyword('alarm', ['sveglia', 'svegliarsi', 'alzarsi', 'wake', 'wake up', 'alarm', 'get up', 'risveglio', 'despertar', 'despertador', 'levantarse', 'reveil', 'se reveiller', 'se lever']),
  IconKeyword('moon', ['sera', 'notte', 'serale', 'evening', 'night', 'nighttime', 'noche', 'tarde', 'nuit', 'soir']),
  IconKeyword('food', ['mangiare', 'pasto', 'pranzo', 'cena', 'mangia', 'eat', 'meal', 'lunch', 'dinner', 'food', 'comer', 'comida', 'almuerzo', 'cena', 'manger', 'repas', 'dejeuner', 'diner']),
  IconKeyword('coffee', ['caffe', 'colazione', 'coffee', 'breakfast', 'tea', 'te', 'cafe', 'desayuno', 'petit dejeuner']),
  IconKeyword('healthyfood', ['frutta', 'verdura', 'sano', 'dieta', 'mangiare sano', 'fruit', 'vegetables', 'veggies', 'healthy', 'diet', 'nutrition', 'salad', 'fruta', 'verdura', 'sano', 'dieta', 'fruit', 'legumes', 'sain', 'regime']),
  IconKeyword('cook', ['cucinare', 'cucina', 'cook', 'cooking', 'meal prep', 'prepare', 'cocinar', 'cocina', 'cuisiner', 'cuisine']),
  IconKeyword('noalcohol', ['alcol', 'alcool', 'bere alcol', 'niente alcol', 'astinenza alcol', 'no alcohol', 'sober', 'drinking', 'quit drinking', 'alcohol', 'sin alcohol', 'sobrio', 'alcool', 'sans alcool', 'sobre']),
  IconKeyword('run', ['corsa', 'correre', 'corri', 'cardio', 'jogging', 'run', 'running', 'jog', 'correr', 'carrera', 'courir', 'course']),
  IconKeyword('gym', ['palestra', 'allenamento', 'allenarsi', 'pesi', 'workout', 'gym', 'lift', 'training', 'fitness', 'forza', 'gimnasio', 'entrenar', 'pesas', 'musculation', 'entrainement', 'salle']),
  IconKeyword('walk', ['camminare', 'passi', 'passeggiata', 'walk', 'steps', 'walking', 'caminar', 'pasos', 'paseo', 'marcher', 'marche', 'pas']),
  IconKeyword('bike', ['bici', 'bicicletta', 'ciclismo', 'bike', 'cycling', 'cycle', 'bicicleta', 'ciclismo', 'velo', 'cyclisme']),
  IconKeyword('swim', ['nuoto', 'nuotare', 'piscina', 'swim', 'swimming', 'pool', 'nadar', 'natacion', 'piscina', 'nager', 'natation', 'piscine']),
  IconKeyword('stretch', ['stretching', 'allungamento', 'mobilita', 'stretch', 'mobility', 'warmup', 'riscaldamento', 'estiramiento', 'movilidad', 'etirements', 'mobilite', 'echauffement']),
  IconKeyword('work', ['lavoro', 'lavorare', 'ufficio', 'work', 'office', 'job', 'trabajo', 'oficina', 'travail', 'bureau', 'boulot']),
  IconKeyword('focus', ['focus', 'sessione', 'pomodoro', 'concentrazione', 'deep work', 'focus session', 'sessione mattina', 'sessione pomeriggio', 'concentracion', 'sesion', 'enfoque', 'concentration', 'session']),
  IconKeyword('code', ['programmare', 'coding', 'codice', 'sviluppo', 'code', 'program', 'dev', 'leetcode', 'programar', 'codigo', 'coder', 'programmation']),
  IconKeyword('task', ['task', 'compito', 'to-do', 'lista', 'todo', 'checklist', 'faccende', 'tarea', 'lista', 'pendientes', 'tache', 'a faire']),
  IconKeyword('email', ['email', 'mail', 'posta', 'inbox', 'correo', 'bandeja', 'courriel', 'mail']),
  IconKeyword('book', ['leggere', 'lettura', 'libro', 'read', 'reading', 'book', 'leer', 'lectura', 'libro', 'lire', 'lecture', 'livre']),
  IconKeyword('study', ['studiare', 'studio', 'scuola', 'corso', 'imparare', 'lezione', 'study', 'learn', 'school', 'course', 'class', 'esame', 'exam', 'estudiar', 'escuela', 'curso', 'aprender', 'etudier', 'ecole', 'cours', 'apprendre']),
  IconKeyword('language', ['lingua', 'lingue', 'inglese', 'spagnolo', 'duolingo', 'language', 'english', 'spanish', 'vocabulary', 'vocaboli', 'idioma', 'ingles', 'vocabulario', 'langue', 'anglais', 'vocabulaire']),
  IconKeyword('write', ['scrivere', 'scrittura', 'write', 'writing', 'blog', 'tesi', 'escribir', 'escritura', 'ecrire', 'ecriture']),
  IconKeyword('music', ['musica', 'strumento', 'chitarra', 'piano', 'suonare', 'music', 'guitar', 'instrument', 'practice music', 'musica', 'guitarra', 'instrumento', 'musique', 'guitare', 'instrument']),
  IconKeyword('art', ['arte', 'disegno', 'disegnare', 'pittura', 'dipingere', 'art', 'draw', 'drawing', 'paint', 'arte', 'dibujo', 'pintar', 'dessin', 'peinture', 'dessiner']),
  IconKeyword('camera', ['foto', 'fotografia', 'scattare', 'photo', 'photography', 'camera', 'foto', 'fotografia', 'photo', 'photographie']),
  IconKeyword('movie', ['film', 'serie', 'cinema', 'movie', 'series', 'watch', 'show', 'netflix', 'pelicula', 'serie', 'cine', 'film', 'cinema']),
  IconKeyword('game', ['videogiochi', 'giocare', 'gaming', 'game', 'videogame', 'console', 'videojuegos', 'jugar', 'jeux video', 'jouer', 'jeu']),
  IconKeyword('mic', ['cantare', 'canto', 'podcast', 'registrare', 'voce', 'sing', 'singing', 'record', 'cantar', 'podcast', 'grabar', 'chanter', 'enregistrer']),
  IconKeyword('people', ['amici', 'sociale', 'uscire', 'gruppo', 'friends', 'social', 'hangout', 'socializzare', 'amigos', 'social', 'salir', 'amis', 'sortir']),
  IconKeyword('family', ['famiglia', 'genitori', 'figli', 'family', 'parents', 'kids', 'mamma', 'papa', 'familia', 'padres', 'hijos', 'famille', 'parents', 'enfants']),
  IconKeyword('love', ['amore', 'partner', 'coppia', 'cura di se', 'love', 'relationship', 'self-care', 'self care', 'gratitudine', 'amor', 'pareja', 'autocuidado', 'amour', 'couple', 'soin de soi']),
  IconKeyword('pet', ['animale', 'cane', 'gatto', 'pet', 'dog', 'cat', 'walk dog', 'mascota', 'perro', 'gato', 'animal', 'chien', 'chat']),
  IconKeyword('message', ['messaggio', 'messaggiare', 'chiamare', 'chiamata', 'telefonare', 'message', 'text', 'call', 'chat', 'mensaje', 'llamar', 'mensajes', 'appeler', 'texto', 'sms']),
  IconKeyword('home', ['casa', 'home', 'house', 'faccende domestiche', 'casa', 'hogar', 'maison', 'foyer']),
  IconKeyword('clean', ['pulire', 'pulizie', 'riordinare', 'clean', 'tidy', 'cleaning', 'ambiente di lavoro', 'limpiar', 'limpieza', 'ordenar', 'nettoyer', 'menage', 'ranger']),
  IconKeyword('laundry', ['bucato', 'lavatrice', 'laundry', 'washing', 'stirare', 'colada', 'lavadora', 'lessive', 'linge']),
  IconKeyword('shopping', ['spesa', 'fare la spesa', 'shopping', 'groceries', 'supermercato', 'compra', 'supermercado', 'courses', 'supermarche']),
  IconKeyword('plant', ['piante', 'giardino', 'innaffiare', 'plant', 'garden', 'water plants', 'orto', 'plantas', 'jardin', 'regar', 'plantes', 'arroser']),
  IconKeyword('money', ['spese', 'budget', 'soldi', 'spending', 'money', 'expense', 'finanze', 'gastos', 'presupuesto', 'dinero', 'depenses', 'budget', 'argent']),
  IconKeyword('savings', ['risparmio', 'risparmiare', 'savings', 'save money', 'investire', 'invest', 'ahorro', 'ahorrar', 'invertir', 'epargne', 'economiser', 'investir']),
  IconKeyword('nosmoke', ['fumo', 'fumare', 'sigaretta', 'smettere di fumare', 'smoking', 'cigarette', 'quit smoking', 'svapo', 'vape', 'fumar', 'cigarrillo', 'dejar de fumar', 'fumer', 'cigarette', 'arreter de fumer']),
  IconKeyword('nophone', ['telefono', 'social', 'scroll', 'detox', 'screen time', 'no phone', 'phone', 'social media', 'instagram', 'tiktok', 'telefono', 'redes', 'pantalla', 'reseaux', 'ecran']),
  IconKeyword('avoid', ['astinenza', 'evitare', 'smettere', 'vizio', 'avoid', 'quit', 'abstain', 'nofap', 'porn', 'abstinencia', 'evitar', 'dejar', 'vicio', 'abstinence', 'eviter', 'arreter', 'addiction']),
  IconKeyword('nature', ['natura', 'aria aperta', 'parco', 'outdoor', 'nature', 'outdoors', 'park', 'hiking', 'trekking', 'naturaleza', 'aire libre', 'parque', 'plein air', 'parc']),
  IconKeyword('target', ['obiettivo', 'target', 'goal', 'obiettivi', 'mira', 'objetivo', 'meta', 'cible', 'but']),
  IconKeyword('star', ['importante', 'preferito', 'star', 'favorite', 'important', 'importante', 'favorito', 'favori']),
  IconKeyword('trophy', ['premio', 'vittoria', 'ricompensa', 'trophy', 'reward', 'win', 'achievement', 'premio', 'recompensa', 'logro', 'recompense', 'trophee']),
  IconKeyword('fire', ['streak', 'costanza', 'serie', 'fire', 'hot', 'racha', 'constancia', 'serie', 'regularite', 'feu']),
  IconKeyword('bolt', ['energia', 'carica', 'bolt', 'energy', 'power', 'produttivita', 'energia', 'productividad', 'energie', 'productivite']),
  IconKeyword('diamond', ['status', 'valore', 'prezioso', 'premium', 'lusso', 'diamond', 'value', 'estatus', 'valor', 'premium', 'statut', 'valeur']),
  IconKeyword('rocket', ['progetto', 'lancio', 'rocket', 'launch', 'project', 'side project', 'proyecto', 'lanzamiento', 'projet', 'lancement']),
  IconKeyword('check', ['fatto', 'generico', 'done', 'check', 'habit', 'abitudine', 'hecho', 'habito', 'fait', 'habitude']),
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

/// Come [suggestIcon], ma ricade sull'icona generica 'check'.
String guessIcon(String name) => suggestIcon(name) ?? 'check';
