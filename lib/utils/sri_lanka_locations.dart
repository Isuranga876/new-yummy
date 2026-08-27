/// Comprehensive hierarchical location map of Sri Lanka:
/// Provinces → Districts → Towns.
class SriLankaLocations {
  static const Map<String, List<String>> provinceDistricts = {
    'Western': ['Colombo', 'Gampaha', 'Kalutara'],
    'Central': ['Kandy', 'Matale', 'Nuwara Eliya'],
    'Southern': ['Galle', 'Matara', 'Hambantota'],
    'Northern': ['Jaffna', 'Kilinochchi', 'Mannar', 'Vavuniya', 'Mullaitivu'],
    'Eastern': ['Batticaloa', 'Ampara', 'Trincomalee'],
    'North Western': ['Kurunegala', 'Puttalam'],
    'North Central': ['Anuradhapura', 'Polonnaruwa'],
    'Uva': ['Badulla', 'Monaragala'],
    'Sabaragamuwa': ['Ratnapura', 'Kegalle'],
  };

  static const Map<String, List<String>> districtTowns = {
    // ==========================================
    // Western Province
    // ==========================================
    'Colombo': [
      'Colombo 01-15',
      'Avissawella',
      'Battaramulla',
      'Boralesgamuwa',
      'Dehiwala',
      'Hanwella',
      'Homagama',
      'Kaduwela',
      'Kesbewa',
      'Kohuwala',
      'Kolonnawa',
      'Kosgama',
      'Kottawa',
      'Maharagama',
      'Malabe',
      'Moratuwa',
      'Mount Lavinia',
      'Nawala',
      'Nugegoda',
      'Padukka',
      'Pannipitiya',
      'Piliyandala',
      'Rajagiriya',
      'Ratmalana',
      'Talawatugoda',
    ],
    'Gampaha': [
      'Gampaha',
      'Biyagama',
      'Delgoda',
      'Divulapitiya',
      'Dompe',
      'Ganemulla',
      'Ja-Ela',
      'Kadawatha',
      'Kandana',
      'Katunayake',
      'Kelaniya',
      'Kiribathgoda',
      'Minuwangoda',
      'Mirigama',
      'Negombo',
      'Nittambuwa',
      'Ragama',
      'Seeduwa',
      'Veyangoda',
      'Wattala',
      'Weliweriya',
      'Yakkala',
    ],
    'Kalutara': [
      'Kalutara',
      'Aluthgama',
      'Bandaragama',
      'Beruwala',
      'Bulathsinhala',
      'Dodangoda',
      'Horana',
      'Ingiriya',
      'Madurawala',
      'Mathugama',
      'Millaniya',
      'Panadura',
      'Pelawatta',
      'Wadduwa',
      'Walallavita',
    ],

    // ==========================================
    // Central Province
    // ==========================================
    'Kandy': [
      'Kandy City',
      'Akurana',
      'Alawatugoda',
      'Ampitiya',
      'Daulagala',
      'Digana',
      'Galagedara',
      'Galaha',
      'Gampola',
      'Hasalaka',
      'Hatharaliyadda',
      'Kadugannawa',
      'Katugastota',
      'Kundasale',
      'Madawala',
      'Medadumbara',
      'Menikhinna',
      'Nawalapitiya',
      'Panwila',
      'Peradeniya',
      'Pilimathalawa',
      'Poojapitiya',
      'Pussellawa',
      'Talatuoya',
      'Teldeniya',
      'Udadumbara',
      'Ulapane',
      'Wattegama',
      'Werellagama',
      'Yatinuwara',
    ],
    'Matale': [
      'Matale Town',
      'Dambulla',
      'Galewela',
      'Kaikawala',
      'Naula',
      'Palapathwela',
      'Pallepola',
      'Rattota',
      'Sigiriya',
      'Ukuwela',
      'Wilgamuwa',
      'Yatawatta',
    ],
    'Nuwara Eliya': [
      'Nuwara Eliya',
      'Agarapathana',
      'Ambewela',
      'Bogawantalawa',
      'Dayagama',
      'Ginigathena',
      'Hanguranketha',
      'Hapugastalawa',
      'Hatton',
      'Kotagala',
      'Kotmale',
      'Maskeliya',
      'Nanuoya',
      'Norwood',
      'Pundaluoya',
      'Ragala',
      'Rikillagaskada',
      'Rozella',
      'Talawakele',
      'Walapane',
      'Watawala',
    ],

    // ==========================================
    // Southern Province
    // ==========================================
    'Galle': [
      'Galle Fort / City',
      'Ahangama',
      'Ahungalla',
      'Ambalangoda',
      'Baddegama',
      'Batapola',
      'Bentota',
      'Elpitiya',
      'Habaraduwa',
      'Hikkaduwa',
      'Imaduwa',
      'Karandeniya',
      'Karapitiya',
      'Koggala',
      'Nagoda',
      'Neluwa',
      'Pitigala',
      'Rathgama',
      'Tawalama',
      'Udugama',
      'Unawatuna',
      'Yakkalamulla',
    ],
    'Matara': [
      'Matara City',
      'Akuressa',
      'Athuraliya',
      'Deniyaya',
      'Devinuwara (Dondra)',
      'Dickwella',
      'Gandara',
      'Hakmana',
      'Kamburupitiya',
      'Kekanadurra',
      'Kotapola',
      'Malimbada',
      'Mirissa',
      'Morawaka',
      'Pasgoda',
      'Thihagoda',
      'Urubokka',
      'Weligama',
      'Yatiyana',
    ],
    'Hambantota': [
      'Hambantota',
      'Ambalantota',
      'Angunakolapelessa',
      'Beliatta',
      'Katuwana',
      'Lunugamvehera',
      'Middeniya',
      'Okewela',
      'Ranna',
      'Sooriyawewa',
      'Tangalle',
      'Tissamaharama',
      'Walasmulla',
      'Weeraketiya',
      'Wirawila',
    ],

    // ==========================================
    // Northern Province
    // ==========================================
    'Jaffna': [
      'Jaffna Town',
      'Chavakachcheri',
      'Chunnakam',
      'Kankesanthurai',
      'Karainagar',
      'Kayts',
      'Manipay',
      'Nallur',
      'Point Pedro',
      'Sandilipay',
      'Tellippalai',
      'Uduvil',
      'Vaddukoddai',
      'Valvettithurai',
      'Velanai',
    ],
    'Kilinochchi': [
      'Kilinochchi',
      'Iranamadu',
      'Kandavalai',
      'Pallai',
      'Paranthan',
      'Poonakary',
    ],
    'Mannar': [
      'Mannar Town',
      'Adampan',
      'Madhu',
      'Murunkan',
      'Nanattan',
      'Pesalai',
      'Talaimannar',
    ],
    'Vavuniya': [
      'Vavuniya Town',
      'Cheddikulam',
      'Nedunkeni',
      'Omanthai',
      'Puliyankulam',
    ],
    'Mullaitivu': [
      'Mullaitivu',
      'Mallavi',
      'Mankulam',
      'Oddusuddan',
      'Puthukkudiyiruppu',
      'Thunukkai',
    ],

    // ==========================================
    // Eastern Province
    // ==========================================
    'Batticaloa': [
      'Batticaloa Town',
      'Chenkalady',
      'Eravur',
      'Kallady',
      'Kaluwanchikudy',
      'Kattankudy',
      'Oddamavadi',
      'Valaichchenai',
      'Vavunathivu',
    ],
    'Ampara': [
      'Ampara Town',
      'Akkaraipattu',
      'Dehiattakandiya',
      'Kalmunai',
      'Mahaoya',
      'Nintavur',
      'Padiyathalawa',
      'Pottuvil / Arugam Bay',
      'Sainthamaruthu',
      'Sammanthurai',
      'Uhana',
    ],
    'Trincomalee': [
      'Trincomalee Town',
      'Gomarankadawala',
      'Kantale',
      'Kinniya',
      'Kuchchaveli',
      'Muttur',
      'Nilaveli',
      'Serunuwara',
      'Thampalakamam',
    ],

    // ==========================================
    // North Western Province
    // ==========================================
    'Kurunegala': [
      'Kurunegala City',
      'Alawwa',
      'Bingiriya',
      'Dambadeniya',
      'Galgamuwa',
      'Giriulla',
      'Hettipola',
      'Ibbagamuwa',
      'Katupotha',
      'Kuliyapitiya',
      'Maho',
      'Mawathagama',
      'Narammala',
      'Nikaweratiya',
      'Panduwasnuwara',
      'Pannala',
      'Polgahawela',
      'Ridigama',
      'Wariyapola',
      'Weerambugedara',
    ],
    'Puttalam': [
      'Puttalam Town',
      'Anamaduwa',
      'Chilaw',
      'Dankotuwa',
      'Kalpitiya',
      'Madampe',
      'Mahawewa',
      'Marawila',
      'Nattandiya',
      'Nawagattegama',
      'Vanathavilluwa',
      'Wennappuwa',
    ],

    // ==========================================
    // North Central Province
    // ==========================================
    'Anuradhapura': [
      'Anuradhapura Town',
      'Eppawala',
      'Galenbindunuwewa',
      'Galnewa',
      'Habarana',
      'Horowpathana',
      'Kahatagasdigiliya',
      'Kebithigollewa',
      'Kekirawa',
      'Medawachchiya',
      'Mihintale',
      'Nochchiyagama',
      'Padaviya',
      'Talawa',
      'Tambuttegama',
      'Thirappane',
    ],
    'Polonnaruwa': [
      'Polonnaruwa Town',
      'Aralaganwila',
      'Bakamuna',
      'Dimbulagala',
      'Elahera',
      'Giritale',
      'Hingurakgoda',
      'Kaduruwela',
      'Medirigiriya',
      'Minneriya',
      'Welikanda',
    ],

    // ==========================================
    // Uva Province
    // ==========================================
    'Badulla': [
      'Badulla Town',
      'Bandarawela',
      'Diyatalawa',
      'Ella',
      'Haldummulla',
      'Hali Ela',
      'Haputale',
      'Kandaketiya',
      'Lunugala',
      'Mahiyanganaya',
      'Meegahakivula',
      'Passara',
      'Ridikimaliyadda',
      'Uva Paranagama',
      'Welimada',
    ],
    'Monaragala': [
      'Monaragala Town',
      'Badalkumbura',
      'Bibile',
      'Buttala',
      'Kataragama',
      'Madulla',
      'Medagama',
      'Sevanagala',
      'Siyambalanduwa',
      'Tanamalwila',
      'Wellawaya',
    ],

    // ==========================================
    // Sabaragamuwa Province
    // ==========================================
    'Ratnapura': [
      'Ratnapura City',
      'Ayagama',
      'Balangoda',
      'Eheliyagoda',
      'Elapatha',
      'Embilipitiya',
      'Godakawela',
      'Imbulpe',
      'Kahawatta',
      'Kalawana',
      'Kiriella',
      'Kolonna',
      'Kuruwita',
      'Nivitigala',
      'Opanayaka',
      'Pelmadulla',
      'Rakwana',
      'Weligepola',
    ],
    'Kegalle': [
      'Kegalle Town',
      'Aranayaka',
      'Bulathkohupitiya',
      'Dehiowita',
      'Deraniyagala',
      'Galigamuwa',
      'Hemmathagama',
      'Kitulgala',
      'Mawanella',
      'Rambukkana',
      'Ruwanwella',
      'Warakapola',
      'Yatiyantota',
    ],
  };

  static List<String> get provinces => provinceDistricts.keys.toList();

  static List<String> getDistricts(String? province) {
    if (province == null || !provinceDistricts.containsKey(province)) {
      return allDistricts;
    }
    return provinceDistricts[province]!;
  }

  static List<String> getTowns(String? district) {
    if (district == null || !districtTowns.containsKey(district)) {
      return allTowns;
    }
    return districtTowns[district]!;
  }

  static List<String> get allDistricts {
    final list = <String>[];
    for (final districts in provinceDistricts.values) {
      list.addAll(districts);
    }
    list.sort();
    return list;
  }

  static List<String> get allTowns {
    final list = <String>[];
    for (final towns in districtTowns.values) {
      list.addAll(towns);
    }
    list.sort();
    return list;
  }
}
