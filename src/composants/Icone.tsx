import type { ReactElement } from 'react';
import Svg, { Circle, Path, Rect, Text } from 'react-native-svg';

/** Pictogrammes de la maquette, dans un cadre de 24 × 24. */
const DESSINS = {
  play: (c) => <Path d="M7.5 4.6v14.8a.8.8 0 0 0 1.2.7l11.6-7.4a.8.8 0 0 0 0-1.4L8.7 3.9a.8.8 0 0 0-1.2.7z" fill={c} stroke="none" />,
  pause: (c) => <><Rect x="6" y="4.5" width="4.2" height="15" rx="1.2" fill={c} stroke="none" /><Rect x="13.8" y="4.5" width="4.2" height="15" rx="1.2" fill={c} stroke="none" /></>,
  back10: (c) => <><Path d="M12 4.6a8.2 8.2 0 1 1-7.9 6" /><Path d="M12.6 1.6 9.2 4.6l3.4 3" /><Text x="12.2" y="15.9" textAnchor="middle" fontSize="7.6" fill={c} stroke="none" fontFamily="InstrumentSans_700Bold">10</Text></>,
  fwd10: (c) => <><Path d="M12 4.6a8.2 8.2 0 1 0 7.9 6" /><Path d="M11.4 1.6l3.4 3-3.4 3" /><Text x="11.8" y="15.9" textAnchor="middle" fontSize="7.6" fill={c} stroke="none" fontFamily="InstrumentSans_700Bold">10</Text></>,
  cast: (c) => <><Path d="M3 8.2V6.6A2.6 2.6 0 0 1 5.6 4h12.8A2.6 2.6 0 0 1 21 6.6v10.8a2.6 2.6 0 0 1-2.6 2.6H14" /><Path d="M3 12.2A7.8 7.8 0 0 1 10.8 20" /><Path d="M3 16.1A3.9 3.9 0 0 1 6.9 20" /><Circle cx="3.5" cy="19.5" r="1" fill={c} stroke="none" /></>,
  airplay: (c) => <><Path d="M6.6 17H5.6A2.6 2.6 0 0 1 3 14.4V6.6A2.6 2.6 0 0 1 5.6 4h12.8A2.6 2.6 0 0 1 21 6.6v7.8a2.6 2.6 0 0 1-2.6 2.6h-1" /><Path d="M12 13.8l5.2 6.4H6.8z" fill={c} strokeLinejoin="round" /></>,
  search: (c) => <><Circle cx="10.8" cy="10.8" r="6.6" /><Path d="M15.8 15.8 20.6 20.6" /></>,
  info: (c) => <><Circle cx="12" cy="12" r="8.6" /><Path d="M12 11.2v5M12 7.7h.01" /></>,
  plus: (c) => <Path d="M12 5v14M5 12h14" />,
  check: (c) => <Path d="M4.8 12.6l4.7 4.7L19.4 7" />,
  close: (c) => <Path d="M6 6l12 12M18 6 6 18" />,
  left: (c) => <Path d="M14.8 5 7.8 12l7 7" />,
  right: (c) => <Path d="M9.2 5l7 7-7 7" />,
  down: (c) => <Path d="M5 9.2l7 7 7-7" />,
  download: (c) => <Path d="M12 4v11M7.2 10.6 12 15.4l4.8-4.8M4.8 19.6h14.4" />,
  up: (c) => <Path d="M5 14.8l7-7 7 7" />,
  home: (c) => <><Path d="M4 11.2 12 4.4l8 6.8V19a1.2 1.2 0 0 1-1.2 1.2H5.2A1.2 1.2 0 0 1 4 19z" /><Path d="M9.6 20v-5.6h4.8V20" /></>,
  tv: (c) => <><Rect x="3" y="6.6" width="18" height="12.6" rx="2.4" /><Path d="M8.4 3 12 6.4 15.6 3" /></>,
  film: (c) => <><Rect x="3.4" y="4.4" width="17.2" height="15.2" rx="2.4" /><Path d="M8 4.6v14.8M16 4.6v14.8M3.6 9.4H8M3.6 14.6H8M16 9.4h4.4M16 14.6h4.4" /></>,
  serie: (c) => <><Rect x="3" y="9" width="18" height="11.4" rx="2.2" /><Path d="M5.6 6.2h12.8M8 3.4h8" /></>,
  star: (c) => <Path d="M12 3.6l2.6 5.4 5.900.8-4.3 4.1 1 5.9-5.2-2.8-5.2 2.8 1-5.9L3.5 9.8l5.9-.8z" />,
  pin: (c) => <Path d="M9 3.8h6l-.8 6 3 3.2H6.8l3-3.2zM12 13v7.2" />,
  list: (c) => <Path d="M8.4 6.4H20M8.4 12H20M8.4 17.6H20M4.2 6.4h.01M4.2 12h.01M4.2 17.6h.01" />,
  captions: (c) => <><Rect x="3" y="5" width="18" height="14" rx="2.6" /><Path d="M7 14.6h5M14.6 14.6H17M7 11h2.4M12 11h5" /></>,
  audio: (c) => <Path d="M4 9.8v4.4h3L11.2 18V6L7 9.8zM14.6 9.2a4 4 0 0 1 0 5.6M17.2 6.6a7.6 7.6 0 0 1 0 10.8" />,
  mute: (c) => <Path d="M4 9.8v4.4h3L11.2 18V6L7 9.8zM15 9.6l5 5M20 9.6l-5 5" />,
  bell: (c) => <Path d="M6.2 16.4V11a5.8 5.8 0 0 1 11.6 0v5.4l1.6 1.8H4.6zM10 20.4h4" />,
  clock: (c) => <><Circle cx="12" cy="12" r="8.2" /><Path d="M12 7.4V12l3 2.2" /></>,
  restart: (c) => <><Path d="M4.2 12a7.8 7.8 0 1 0 2.6-5.8" /><Path d="M4.2 3.6v4h4" /></>,
  gear: (c) => <><Path d="M10.36 5.71L10.54 3.22L13.46 3.22L13.64 5.71L15.29 6.39L17.17 4.76L19.24 6.83L17.61 8.71L18.29 10.36L20.78 10.54L20.78 13.46L18.29 13.64L17.61 15.29L19.24 17.17L17.17 19.24L15.29 17.61L13.64 18.29L13.46 20.78L10.54 20.78L10.36 18.29L8.71 17.61L6.83 19.24L4.76 17.17L6.39 15.29L5.71 13.64L3.22 13.46L3.22 10.54L5.71 10.36L6.39 8.71L4.76 6.83L6.83 4.76L8.71 6.39z" /><Circle cx="12" cy="12" r="2.8" /></>,
  sort: (c) => <Path d="M4 7h10.5M4 12h7.5M4 17h4.5M17.5 6.5v11M14.3 14.4l3.2 3.2 3.2-3.2" />,
  server: (c) => <><Rect x="3.6" y="4.4" width="16.8" height="6.4" rx="2" /><Rect x="3.6" y="13.2" width="16.8" height="6.4" rx="2" /><Path d="M7.2 7.6h.01M7.2 16.4h.01M11 7.6h5.6M11 16.4h5.6" /></>,
  link: (c) => <Path d="M10 14a4 4 0 0 0 5.7 0l3.1-3.1a4 4 0 1 0-5.7-5.7l-1.3 1.3M14 10a4 4 0 0 0-5.7 0l-3.1 3.1a4 4 0 1 0 5.7 5.7l1.3-1.3" />,
  file: (c) => <Path d="M6 5.2A1.8 1.8 0 0 1 7.8 3.4h6L18.4 8v10.8a1.8 1.8 0 0 1-1.8 1.8H7.8A1.8 1.8 0 0 1 6 18.8zM13.6 3.6V8.2h4.6" />,
  eye: (c) => <><Path d="M2.8 12S6 5.8 12 5.8 21.2 12 21.2 12 18 18.2 12 18.2 2.8 12 2.8 12z" /><Circle cx="12" cy="12" r="2.8" /></>,
  eyeoff: (c) => <Path d="M9.6 6.1A9 9 0 0 1 12 5.8c6 0 9.2 6.2 9.2 6.2a15 15 0 0 1-2.5 3.2M6.3 7.5A14.5 14.5 0 0 0 2.8 12S6 18.2 12 18.2a8.9 8.9 0 0 0 4.4-1.2M4 4l16 16" />,
  lock: (c) => <><Rect x="5" y="10.6" width="14" height="9.8" rx="2.4" /><Path d="M8 10.4V7.6a4 4 0 0 1 8 0v2.8" /></>,
  expand: (c) => <Path d="M14 4.4h5.6V10M19.2 4.8l-6 6M10 19.6H4.4V14M4.8 19.2l6-6" />,
  phone: (c) => <><Rect x="6.4" y="2.8" width="11.2" height="18.4" rx="2.6" /><Path d="M10.6 18.2h2.8" /></>,
  nosound: (c) => <Path d="M7 9.8v4.4h3L14.2 18V6L10 9.8z" />,
  pip: (c) => <><Path d="M21 11V7.2A2.2 2.2 0 0 0 18.8 5H5.2A2.2 2.2 0 0 0 3 7.2v9.6A2.2 2.2 0 0 0 5.2 19H10" /><Rect x="12.6" y="13" width="8.8" height="6.6" rx="1.6" fill={c} /></>,
  layers: (c) => <Path d="M12 3.8l8.6 4.6L12 13 3.4 8.4zM4.2 12.6 12 16.8l7.8-4.2M4.2 16.4 12 20.6l7.8-4.2" />,
  paste: (c) => <><Rect x="5" y="5" width="14" height="15.6" rx="2.2" /><Path d="M9 6.8V4.6a1.2 1.2 0 0 1 1.2-1.2h3.6A1.2 1.2 0 0 1 15 4.6v2.2zM8.8 11.6h6.4M8.8 15.4h4" /></>,
  clap: (c) => <><Rect x="3.6" y="10" width="16.8" height="10.2" rx="2" /><Path d="M3.8 9.8l-.6-2.6a1.4 1.4 0 0 1 1-1.7l13.6-3 .9 4z" /><Path d="M8.6 4.6l2.2 3.2M13.4 3.5l2.2 3.2" /></>,
  refresh: (c) => <><Path d="M19.8 12a7.8 7.8 0 1 1-2.6-5.8" /><Path d="M19.8 3.6v4h-4" /></>,
  trash: (c) => <Path d="M5 7h14M9.6 6.8V4.6h4.8v2.2M6.6 7.2l.9 12a1.4 1.4 0 0 0 1.4 1.3h6.2a1.4 1.4 0 0 0 1.4-1.3l.9-12" />,
  guide: (c) => <><Rect x="3.4" y="4.6" width="17.2" height="14.8" rx="2.4" /><Path d="M3.6 9.4h16.8M9 9.6v9.6M9 14.3h11.4" /></>,
  next: (c) => <><Path d="M6 5.4v13.2a.6.6 0 0 0 .9.5l9.3-6.6a.6.6 0 0 0 0-1L6.9 4.9a.6.6 0 0 0-.9.5z" fill={c} stroke="none" /><Path d="M18.6 5v14" strokeWidth="2.4" /></>,
  prev: (c) => <><Path d="M18 5.4v13.2a.6.6 0 0 1-.9.5l-9.3-6.6a.6.6 0 0 1 0-1l9.3-6.6a.6.6 0 0 1 .9.5z" fill={c} stroke="none" /><Path d="M5.4 5v14" strokeWidth="2.4" /></>,
} satisfies Record<string, (c: string) => ReactElement>;

export type NomIcone = keyof typeof DESSINS;

interface Props {
  nom: NomIcone;
  taille?: number;
  trait?: number;
  couleur?: string;
  /** Remplit la forme : étoile d’un favori, épingle d’une catégorie. */
  plein?: boolean;
}

/** Dans un navigateur, un dessin sans position passe derrière le verre. */
const DEVANT = { position: 'relative' } as const;

export function Icone({ nom, taille = 24, trait = 1.8, couleur = '#fff', plein = false }: Props) {
  return (
    <Svg width={taille} height={taille} viewBox="0 0 24 24" fill={plein ? couleur : 'none'} stroke={couleur} strokeWidth={trait} strokeLinecap="round" strokeLinejoin="round" style={DEVANT}>
      {DESSINS[nom](couleur)}
    </Svg>
  );
}
