class AvatarModel {
  String bodyType; // "M" or "F"
  String skinTone; // "light" "tan" "brown" "dark"

  // hair
  String hairStyle; // Stable style IDs; existing saves remain compatible.
  String hairColor;
  String outfit;
  String outfitColor;
  String glasses;
  String facialHair;
  String faceShape;

  /// One of the ready-made faces, 1 to [faceCount]. The same number is the
  /// same background on both bodies.
  int face;
  String earrings; // 'none' 'studs' 'hoops'
  String makeup; // 'none' 'natural' 'evening'
  String brows; // 'thin' 'natural' 'thick'

  AvatarModel({
    this.bodyType = "M",
    this.skinTone = "light",
    this.hairStyle = defaultHair,
    this.hairColor = 'natural',
    this.outfit = 'sweater',
    this.outfitColor = 'sage',
    this.glasses = 'none',
    this.facialHair = 'none',
    this.faceShape = 'oval',
    this.face = 1,
    this.earrings = 'none',
    this.makeup = 'none',
    this.brows = 'natural',
  });

  static const faceCount = 6;

  /// A new user's hair (no saved avatar yet).
  static const defaultHair = 'short';

  /// The hair each body starts with when it is first picked.
  static String startHairFor(String body) => body == 'F' ? 'long' : defaultHair;

  /// What a *saved* avatar map without 'hair' always showed: kept, so
  /// nobody's character changes.
  static const savedHairFallback = 'dreads';

  factory AvatarModel.fromMap(Map<String, dynamic>? map) => AvatarModel(
    bodyType: map?['body'] ?? 'M',
    skinTone: map?['skin'] ?? 'light',
    hairStyle: map == null ? defaultHair : (map['hair'] ?? savedHairFallback),
    hairColor: map?['hairColor'] ?? 'natural',
    outfit: map?['outfit'] ?? 'sweater',
    outfitColor: map?['outfitColor'] ?? 'sage',
    glasses: map?['glasses'] ?? 'none',
    facialHair: map?['facialHair'] ?? 'none',
    faceShape: map?['faceShape'] ?? 'oval',
    face: switch (map?['face']) {
      final int n when n >= 1 && n <= faceCount => n,
      _ => 1,
    },
    earrings: map?['earrings'] ?? 'none',
    makeup: map?['makeup'] ?? 'none',
    brows: map?['brows'] ?? 'natural',
  );

  Map<String, dynamic> toMap() => {
    'body': bodyType,
    'skin': skinTone,
    'hair': hairStyle,
    'hairColor': hairColor,
    'outfit': outfit,
    'outfitColor': outfitColor,
    'glasses': glasses,
    'facialHair': facialHair,
    'faceShape': faceShape,
    // Newer choices are only written once made, so an older save stays
    // exactly as it was.
    if (face != 1) 'face': face,
    if (earrings != 'none') 'earrings': earrings,
    if (makeup != 'none') 'makeup': makeup,
    if (brows != 'natural') 'brows': brows,
  };

  String get bodyAsset => bodyType == "F"
      ? "assets/avatar/body/base_f.png"
      : "assets/avatar/body/base_m.png";

  String get skinAsset {
    // your naming uses skin_lightF.png for female, skin_light.png for male
    final suffix = bodyType == "F" ? "F" : "";
    return "assets/avatar/skin/skin_$skinTone$suffix.png";
  }

  String get hairAsset => "assets/avatar/hair/$hairStyle.png";
}
