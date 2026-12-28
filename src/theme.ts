/** Couleurs, lettres et mesures de la maquette. */
export const couleurs = {
  fond: '#14161b',
  blanc: '#fff',
  /** Texte posé sur un bouton blanc. */
  encre: '#101116',
  secondaire: 'rgba(255,255,255,.72)',
  discret: 'rgba(255,255,255,.62)',
  surface: 'rgba(255,255,255,.13)',
  filet: 'rgba(255,255,255,.09)',
  bord: 'rgba(255,255,255,.12)',
  menu: 'rgba(46,49,57,.92)',
  feuille: '#282a31',
  /** Réservé au direct. */
  rouge: '#ff453a',
  rougeTexte: '#ff6a60',
  etoile: '#ffd25e',
} as const;

export const polices = {
  400: 'InstrumentSans_400Regular',
  500: 'InstrumentSans_500Medium',
  600: 'InstrumentSans_600SemiBold',
  700: 'InstrumentSans_700Bold',
} as const;

/** Marge des bords de l’écran. */
export const MARGE = 20;
