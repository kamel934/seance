/** Codes de pays et de langues que les fournisseurs collent devant les noms : « FR| », « EN - », « [AR] »… */
const PAYS: Record<string, [nom: string, ...alias: string[]]> = {
  FR: ['Français', 'FRA', 'FRENCH', 'FRANCE', 'FRANCAIS'],
  BE: ['Belgique', 'BEL', 'BELGIQUE', 'BELGIUM'],
  CH: ['Suisse', 'SUI', 'SUISSE', 'SWISS'],
  CA: ['Canada', 'CAN', 'CANADA', 'QC', 'QUEBEC'],
  AFR: ['Afrique', 'AFRIQUE', 'AFRICA', 'AFRICAN'],
  HT: ['Haïti', 'HAITI'],
  EN: ['Anglais', 'ENG', 'ENGLISH'],
  UK: ['Royaume-Uni', 'GB', 'GBR'],
  US: ['États-Unis', 'USA'],
  AU: ['Australie', 'AUS', 'AUSTRALIA'],
  IE: ['Irlande', 'IRL', 'IRELAND'],
  DE: ['Allemand', 'GER', 'DEU', 'GERMAN', 'GERMANY'],
  AT: ['Autriche', 'AUT', 'AUSTRIA'],
  ES: ['Espagnol', 'ESP', 'SPA', 'SPAIN', 'SPANISH'],
  LAT: ['Amérique latine', 'LATAM', 'LATINO', 'LATIN'],
  MX: ['Mexique', 'MEX', 'MEXICO'],
  IT: ['Italien', 'ITA', 'ITALY', 'ITALIA', 'ITALIAN'],
  PT: ['Portugais', 'POR', 'PORTUGAL', 'PRT'],
  BR: ['Brésil', 'BRA', 'BRAZIL', 'BRASIL'],
  NL: ['Néerlandais', 'NED', 'NLD', 'HOLLAND', 'NETHERLANDS', 'DUTCH'],
  AR: ['Arabe', 'ARA', 'ARAB', 'ARABIC', 'ARABE'],
  MA: ['Maroc', 'MAR', 'MAROC', 'MOROCCO'],
  DZ: ['Algérie', 'DZA', 'ALGERIE', 'ALGERIA'],
  TN: ['Tunisie', 'TUN', 'TUNISIE', 'TUNISIA'],
  EG: ['Égypte', 'EGY', 'EGYPT'],
  LB: ['Liban', 'LBN', 'LEBANON'],
  KSA: ['Arabie saoudite', 'SAUDI'],
  UAE: ['Émirats', 'EMIRATES'],
  QA: ['Qatar', 'QAT', 'QATAR'],
  IQ: ['Irak', 'IRQ', 'IRAQ'],
  SY: ['Syrie', 'SYR', 'SYRIA'],
  TR: ['Turc', 'TUR', 'TURK', 'TURKEY', 'TURKISH', 'TURQUIE'],
  KU: ['Kurde', 'KUR', 'KURD', 'KURDISH', 'KURDISTAN'],
  IR: ['Persan', 'IRN', 'IRAN', 'PERSIAN'],
  AFG: ['Afghanistan'],
  IL: ['Israël', 'ISR', 'ISRAEL'],
  PL: ['Polonais', 'POL', 'POLAND', 'POLISH'],
  RO: ['Roumain', 'ROU', 'ROM', 'ROMANIA'],
  BG: ['Bulgare', 'BGR', 'BUL', 'BULGARIA'],
  GR: ['Grec', 'GRC', 'GRE', 'GREECE', 'GREEK'],
  AL: ['Albanais', 'ALB', 'ALBANIA'],
  XK: ['Kosovo', 'KOSOVO'],
  EXYU: ['Ex-Yougoslavie', 'EX-YU', 'YU', 'BALKAN'],
  RS: ['Serbe', 'SRB', 'SERBIA'],
  HR: ['Croate', 'HRV', 'CRO', 'CROATIA'],
  BA: ['Bosnie', 'BIH', 'BOSNIA'],
  SI: ['Slovène', 'SVN', 'SLO', 'SLOVENIA'],
  MK: ['Macédoine', 'MKD', 'MACEDONIA'],
  RU: ['Russe', 'RUS', 'RUSSIA', 'RUSSIAN'],
  UA: ['Ukraine', 'UKR', 'UKRAINE'],
  CZ: ['Tchèque', 'CZE', 'CZECH'],
  SK: ['Slovaque', 'SVK', 'SLOVAKIA'],
  HU: ['Hongrois', 'HUN', 'HUNGARY'],
  SE: ['Suédois', 'SWE', 'SWEDEN', 'SWEDISH'],
  NO: ['Norvégien', 'NOR', 'NORWAY'],
  DK: ['Danois', 'DNK', 'DEN', 'DENMARK'],
  FI: ['Finnois', 'FIN', 'FINLAND'],
  IN: ['Inde', 'IND', 'INDIA', 'INDIAN', 'HINDI'],
  PK: ['Pakistan', 'PAK', 'PAKISTAN'],
  BD: ['Bangladesh', 'BGD', 'BANGLA'],
  PH: ['Philippines', 'PHL'],
  TH: ['Thaïlande', 'THA', 'THAILAND'],
  VN: ['Viêt Nam', 'VNM', 'VIETNAM'],
  CN: ['Chinois', 'CHN', 'CHINA', 'CHINESE'],
  JP: ['Japonais', 'JPN', 'JAPAN'],
  KR: ['Coréen', 'KOR', 'KOREA', 'KOREAN'],
};

const parAlias = new Map<string, string>();
for (const [code, [, ...alias]] of Object.entries(PAYS)) {
  parAlias.set(code, code);
  for (const a of alias) parAlias.set(a, code);
}

/** Le code canonique d’une étiquette. Un sigle court doit être écrit en majuscules : « US » est un pays, « Us » un titre. */
export function lirePays(etiquette: string): string | undefined {
  const haut = etiquette.toUpperCase();
  if (etiquette.length <= 3 && etiquette !== haut && haut !== 'FR') return undefined;
  return parAlias.get(haut.normalize('NFD').replace(/[\u0300-\u036f]/g, ''));
}

export const nomPays = (code: string): string => PAYS[code]?.[0] ?? code;
