/// Lexique du moteur interne de Lou.
///
/// Les métiers sont rattachés aux slugs RÉELS de `categories_services` : un
/// slug absent de la base est simplement ignoré, aucune catégorie n'est
/// inventée. Les mots-clés sont normalisés (minuscules, sans accents).
class LouServiceDef {
  final String slug;

  /// Formulation naturelle : « Vous cherchez un plombier ? »
  final String phrase;

  /// Mots-clés et expressions qui révèlent ce besoin.
  final List<String> keywords;

  /// Motifs ILIKE appliqués à `metier_personnalise` / `savoir_faire`
  /// (constantes : aucune saisie utilisateur n'entre dans les requêtes).
  /// « _ » remplace un caractère accentué ou non (« ma_on » → Maçon, Macon).
  final List<String> dbTerms;

  /// Slugs prioritaires : si l'un d'eux est aussi détecté, celui-ci s'efface
  /// (« livraison de gaz » → gaz plutôt que courses).
  final List<String> yieldsTo;

  const LouServiceDef(this.slug, this.phrase, this.keywords, this.dbTerms, {this.yieldsTo = const []});
}

class LouLexicon {
  LouLexicon._();

  static const services = <LouServiceDef>[
    LouServiceDef('plomberie', 'un plombier', [
      'plombier', 'plomberie', 'robinet', 'fuite', 'fuit', 'tuyau', 'canalisation', 'lavabo', 'evier',
      'toilette', 'wc', 'douche', 'chasse d eau', 'bouche', 'debouch', 'chauffe eau', 'sanitaire',
      'pas d eau', 'eau ne coule', 'inonde',
    ], ['plomb']),
    LouServiceDef('electricite', 'un électricien', [
      'electricien', 'electricite', 'courant', 'disjoncteur', 'disjoncte', 'prise', 'ampoule', 'lumiere',
      'cable', 'compteur', 'court circuit', 'coupure', 'electrique', 'interrupteur', 'ventilateur',
    ], ['lectric'], yieldsTo: ['climatisation']),
    LouServiceDef('climatisation', 'un frigoriste', [
      'climatisation', 'climatiseur', 'clim', 'frigo', 'refrigerateur', 'congelateur', 'frigoriste', 'chambre froide',
    ], ['frigor', 'clim', 'froid']),
    LouServiceDef('maconnerie', 'un maçon', [
      'macon', 'maconnerie', 'carrelage', 'carreleur', 'ciment', 'beton', 'fissure', 'construction',
      'construire', 'dalle', 'crepissage', 'muret', 'chantier de construction',
    ], ['ma_on', 'carrel']),
    LouServiceDef('menuiserie', 'un menuisier', [
      'menuisier', 'menuiserie', 'meuble', 'armoire', 'placard', 'ebeniste', 'charpente', 'porte en bois', 'lit en bois',
    ], ['menuis', '_b_niste']),
    LouServiceDef('peinture', 'un peintre', [
      'peinture', 'peindre', 'peintre', 'repeindre', 'peint',
    ], ['peint']),
    LouServiceDef('serrurerie', 'un serrurier', [
      'serrurier', 'serrure', 'verrou', 'cadenas', 'enferme', 'cle perdue', 'cles perdues', 'porte bloquee',
    ], ['serrur']),
    LouServiceDef('soudure', 'un soudeur', [
      'soudeur', 'soudure', 'souder', 'portail', 'ferronnerie', 'grille', 'fer forge',
    ], ['soud', 'ferron']),
    LouServiceDef('mecanique', 'un mécanicien', [
      'mecanicien', 'mecanique', 'voiture', 'vehicule', 'moto', 'garage', 'pneu', 'vidange',
      'demarre', 'batterie', 'embrayage', 'frein', 'moteur',
    ], ['canic', 'garag']),
    LouServiceDef('gaz', 'une livraison de gaz', [
      'gaz', 'bouteille', 'butane', 'recharge de gaz',
    ], ['gaz'], yieldsTo: ['climatisation']),
    LouServiceDef('livraison', 'un coursier', [
      'livraison', 'livrer', 'livreur', 'colis', 'coursier', 'course', 'commission', 'envoyer un', 'deposer un', 'expedier',
    ], ['livr', 'coursi'], yieldsTo: ['gaz']),
    LouServiceDef('nettoyage_pro', 'un service de nettoyage', [
      'nettoyage', 'nettoyer', 'desinfection', 'desinfecter', 'canape', 'apres chantier', 'grand nettoyage',
    ], ['nettoy', 'd_sinfect']),
    LouServiceDef('menage', 'une aide ménagère', [
      'menage', 'menagere', 'servante', 'domestique', 'nounou', 'femme de menage', 'aide a domicile',
    ], ['m_nag', 'servant']),
    LouServiceDef('lessive', 'une lessive à domicile', [
      'lessive', 'linge', 'laver mes habits', 'laver le linge', 'lavage',
    ], ['lessiv', 'linge']),
    LouServiceDef('repassage', 'un repassage à domicile', [
      'repassage', 'repasser',
    ], ['repass']),
    LouServiceDef('service_bar', 'une serveuse', [
      'serveuse', 'serveur', 'barmaid',
    ], ['serveu']),
    LouServiceDef('traiteur', 'un traiteur', [
      'traiteur', 'buffet', 'cocktail', 'repas pour',
    ], ['traiteur']),
    LouServiceDef('cuisinier', 'un cuisinier', [
      'cuisinier', 'cuisiniere', 'chef cuisinier', 'cuisiner', 'faire la cuisine',
    ], ['cuisin'], yieldsTo: ['menage', 'traiteur']),
    LouServiceDef('animateur', 'un animateur', [
      'animateur', 'maitre de ceremonie', 'ceremonie', 'animation', 'dj',
    ], ['animat']),
    LouServiceDef('homme-a-tout-faire', 'un homme à tout faire', [
      'homme a tout faire', 'bricolage', 'bricoler', 'bricoleur', 'monter un meuble', 'montage',
      'accrocher', 'petits travaux',
    ], ['tout_faire', 'bricol']),
  ];

  /// Besoins vagues : Lou demande une précision au lieu de deviner.
  static const vague = <String, List<String>>{
    'panne': ['electricite', 'mecanique', 'climatisation'],
    'reparer': ['plomberie', 'electricite', 'mecanique', 'menuiserie'],
    'reparation': ['plomberie', 'electricite', 'mecanique', 'menuiserie'],
    'depannage': ['electricite', 'plomberie', 'mecanique'],
    'travaux': ['maconnerie', 'peinture', 'homme-a-tout-faire'],
  };

  /// Questions de précision par besoin vague.
  static const vagueQuestion = {
    'panne': "D'accord. C'est une panne de courant, de voiture, ou d'un appareil (clim, frigo) ?",
    'travaux': 'Quels travaux souhaitez-vous faire : maçonnerie, peinture ou petits travaux ?',
  };

  /// Lieux connus → (libellé, ville de rattachement, pays).
  static const places = <String, (String, String, String)>{
    // Côte d'Ivoire — communes et quartiers d'Abidjan
    'abobo': ('Abobo', 'Abidjan', 'CIV'),
    'adjame': ('Adjamé', 'Abidjan', 'CIV'),
    'attecoube': ('Attécoubé', 'Abidjan', 'CIV'),
    'cocody': ('Cocody', 'Abidjan', 'CIV'),
    'koumassi': ('Koumassi', 'Abidjan', 'CIV'),
    'marcory': ('Marcory', 'Abidjan', 'CIV'),
    'plateau': ('Plateau', 'Abidjan', 'CIV'),
    'port bouet': ('Port-Bouët', 'Abidjan', 'CIV'),
    'treichville': ('Treichville', 'Abidjan', 'CIV'),
    'yopougon': ('Yopougon', 'Abidjan', 'CIV'),
    'yop': ('Yopougon', 'Abidjan', 'CIV'),
    'bingerville': ('Bingerville', 'Abidjan', 'CIV'),
    'songon': ('Songon', 'Abidjan', 'CIV'),
    'anyama': ('Anyama', 'Abidjan', 'CIV'),
    'angre': ('Angré', 'Abidjan', 'CIV'),
    'riviera': ('Riviera', 'Abidjan', 'CIV'),
    'deux plateaux': ('Deux-Plateaux', 'Abidjan', 'CIV'),
    '2 plateaux': ('Deux-Plateaux', 'Abidjan', 'CIV'),
    'palmeraie': ('Palmeraie', 'Abidjan', 'CIV'),
    'zone 4': ('Zone 4', 'Abidjan', 'CIV'),
    'bietry': ('Biétry', 'Abidjan', 'CIV'),
    'niangon': ('Niangon', 'Abidjan', 'CIV'),
    'williamsville': ('Williamsville', 'Abidjan', 'CIV'),
    // Côte d'Ivoire — villes
    'abidjan': ('Abidjan', 'Abidjan', 'CIV'),
    'bouake': ('Bouaké', 'Bouaké', 'CIV'),
    'yamoussoukro': ('Yamoussoukro', 'Yamoussoukro', 'CIV'),
    'yakro': ('Yamoussoukro', 'Yamoussoukro', 'CIV'),
    'san pedro': ('San-Pédro', 'San-Pédro', 'CIV'),
    'korhogo': ('Korhogo', 'Korhogo', 'CIV'),
    'daloa': ('Daloa', 'Daloa', 'CIV'),
    'gagnoa': ('Gagnoa', 'Gagnoa', 'CIV'),
    'grand bassam': ('Grand-Bassam', 'Grand-Bassam', 'CIV'),
    // Cameroun — quartiers de Douala
    'akwa': ('Akwa', 'Douala', 'CMR'),
    'bonapriso': ('Bonapriso', 'Douala', 'CMR'),
    'bonanjo': ('Bonanjo', 'Douala', 'CMR'),
    'bonaberi': ('Bonabéri', 'Douala', 'CMR'),
    'deido': ('Deido', 'Douala', 'CMR'),
    'makepe': ('Makepe', 'Douala', 'CMR'),
    'logbessou': ('Logbessou', 'Douala', 'CMR'),
    'kotto': ('Kotto', 'Douala', 'CMR'),
    'bepanda': ('Bépanda', 'Douala', 'CMR'),
    'ndokoti': ('Ndokoti', 'Douala', 'CMR'),
    'bonamoussadi': ('Bonamoussadi', 'Douala', 'CMR'),
    // Cameroun — quartiers de Yaoundé
    'bastos': ('Bastos', 'Yaoundé', 'CMR'),
    'mvan': ('Mvan', 'Yaoundé', 'CMR'),
    'essos': ('Essos', 'Yaoundé', 'CMR'),
    'biyem assi': ('Biyem-Assi', 'Yaoundé', 'CMR'),
    'mendong': ('Mendong', 'Yaoundé', 'CMR'),
    'nkolbisson': ('Nkolbisson', 'Yaoundé', 'CMR'),
    'emana': ('Emana', 'Yaoundé', 'CMR'),
    'ngousso': ('Ngousso', 'Yaoundé', 'CMR'),
    'mokolo': ('Mokolo', 'Yaoundé', 'CMR'),
    'nlongkak': ('Nlongkak', 'Yaoundé', 'CMR'),
    // Cameroun — villes
    'douala': ('Douala', 'Douala', 'CMR'),
    'yaounde': ('Yaoundé', 'Yaoundé', 'CMR'),
    'bafoussam': ('Bafoussam', 'Bafoussam', 'CMR'),
    'garoua': ('Garoua', 'Garoua', 'CMR'),
    'bamenda': ('Bamenda', 'Bamenda', 'CMR'),
    'kribi': ('Kribi', 'Kribi', 'CMR'),
    'limbe': ('Limbé', 'Limbé', 'CMR'),
    'buea': ('Buéa', 'Buéa', 'CMR'),
    'maroua': ('Maroua', 'Maroua', 'CMR'),
    'ngaoundere': ('Ngaoundéré', 'Ngaoundéré', 'CMR'),
  };

  static const urgent = [
    'urgent', 'urgence', 'vite', 'rapidement', 'tout de suite', 'maintenant', 'immediatement',
    'au plus vite', 'des que possible', 'asap', 'aujourd hui',
  ];

  static const anywhere = ['peu importe', 'n importe ou', 'partout', 'pas d importance', 'nimporte ou', 'tout le pays'];
}
