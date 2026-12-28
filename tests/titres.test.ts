import { describe, expect, it } from 'vitest';
import { lireNomCategorie, lireNomChaine, lireTitre, plat } from '@/domaine/titres';

/** Ne garde que les champs comparés, absents ou non. */
const champs = <T extends object, K extends keyof T>(objet: T, ...cles: K[]) => cles.map((c) => objet[c]);

describe('Lire le titre d’un film ou d’une série tel que le fournisseur l’écrit', () => {
  it.each([
    // [ce que le fournisseur écrit, titre affiché, année, qualité, langue, pays]
    ['Titanic (1997)', 'Titanic', 1997, undefined, undefined, undefined],
    ['FR - Titanic (1997)', 'Titanic', 1997, undefined, undefined, 'FR'],
    ['|FR| Titanic (1997) 4K', 'Titanic', 1997, '4K', undefined, 'FR'],
    ['[FR] Titanic - 1997', 'Titanic', 1997, undefined, undefined, 'FR'],
    ['4K-FR - Avatar : La Voie de l’eau (2022)', 'Avatar : La Voie de l’eau', 2022, '4K', undefined, 'FR'],
    ['VOSTFR - Perfect Days (2023)', 'Perfect Days', 2023, undefined, 'VOST', undefined],
    ['Perfect Days (2023) [VOSTFR] FHD', 'Perfect Days', 2023, 'FHD', 'VOST', undefined],
    ['Oppenheimer 2023 TRUEFRENCH 1080p', 'Oppenheimer', 2023, 'FHD', 'VF', undefined],
    ['Le.Comte.de.Monte-Cristo.2024.MULTi.2160p.WEB-DL.x265', 'Le Comte de Monte-Cristo', 2024, '4K', 'MULTI', undefined],
    ['The Batman (2022) (4K) (HDR)', 'The Batman', 2022, '4K', undefined, undefined],
    ['FR ✪ Dune : Deuxième partie (2024) ᴴᴰ', 'Dune : Deuxième partie', 2024, 'HD', undefined, 'FR'],
    ['🇫🇷 Astérix & Obélix (2002)', 'Astérix & Obélix', 2002, undefined, undefined, 'FR'],
    ['Vaiana 2 (2024) HDCAM', 'Vaiana 2', 2024, 'CAM', undefined, undefined],
    ['LE COMTE DE MONTE-CRISTO (2024)', 'Le Comte de Monte-Cristo', 2024, undefined, undefined, undefined],
    ['ROCKY II (1979)', 'Rocky II', 1979, undefined, undefined, undefined],
  ])('%s', (brut, titre, annee, qualite, langue, pays) => {
    expect(champs(lireTitre(brut), 'titre', 'annee', 'qualite', 'langue', 'pays')).toEqual([titre, annee, qualite, langue, pays]);
  });

  it.each([
    // Des titres qui contiennent un nombre, un sigle ou un mot technique restent entiers.
    ['1917 (2019)', '1917', 2019],
    ['2012 (2009)', '2012', 2009],
    ['2001 : l’Odyssée de l’espace (1968)', '2001 : l’Odyssée de l’espace', 1968],
    ['Blade Runner 2049', 'Blade Runner 2049', undefined],
    ['Wonder Woman 1984', 'Wonder Woman 1984', undefined],
    ['CAM (2018)', 'CAM', 2018],
    ['Raw (2016) VOSTFR', 'Raw', 2016],
    ['EN - IT: Chapter Two (2019)', 'IT: Chapter Two', 2019],
    ['8½ (1963)', '8½', 1963],
    ['Blade Runner (1982) (Final Cut)', 'Blade Runner (Final Cut)', 1982],
    ['HD', 'HD', undefined],
  ])('garde le titre entier : %s', (brut, titre, annee) => {
    expect(champs(lireTitre(brut), 'titre', 'annee')).toEqual([titre, annee]);
  });

  it.each([
    // Un mot courant collé au titre en fait partie, même suivi d’une année ou d’une qualité.
    ['Scary Movie (2000)', 'Scary Movie'],
    ['Scary Movie (2000) 4K', 'Scary Movie'],
    ['The Lego Movie (2014)', 'The Lego Movie'],
    ['Dark Web (2018)', 'Dark Web'],
    ['Super Film [4K]', 'Super Film'],
    ['Big Top (2019)', 'Big Top'],
    ['Brand New (2020)', 'Brand New'],
    // Isolé par un séparateur, c’est une étiquette.
    ['Titanic (1997) | FILM', 'Titanic'],
  ])('garde les mots courants du titre : %s', (brut, titre) => {
    expect(lireTitre(brut).titre).toBe(titre);
  });

  it('donne la même clé à deux écritures du même titre', () => {
    const cles = ['FR - Avatar: La voie de l\'eau (2022) 4K', 'Avatar - La Voie de l’eau (2022)', 'AVATAR LA VOIE DE L’EAU (2022) FHD'].map((b) => lireTitre(b).cle);
    expect(new Set(cles).size).toBe(1);
    expect(lireTitre('Astérix et Obélix').cle).toBe(lireTitre('ASTERIX & OBELIX').cle);
  });
});

describe('Lire le nom d’une chaîne', () => {
  it.each([
    ['FR: TF1 FHD', 'TF1', 'FHD', 'FR'],
    ['|FR| TF1 HD', 'TF1', 'HD', 'FR'],
    ['FR ▎FRANCE 2 ⁴ᴷ', 'FRANCE 2', '4K', 'FR'],
    ['┃FR┃ BEIN SPORTS 1 HEVC', 'BEIN SPORTS 1', undefined, 'FR'],
    ['CANAL+ SPORT FHD (BACKUP)', 'CANAL+ SPORT', 'FHD', undefined],
    ['TF1 +1', 'TF1 +1', undefined, undefined],
    ['ARTE [FR] 1080p 50fps', 'ARTE', 'FHD', 'FR'],
    ['DE| SPORT 1 UHD', 'SPORT 1', '4K', 'DE'],
    ['TF1 HD ◉', 'TF1', 'HD', undefined],
  ])('%s', (brut, nom, qualite, pays) => {
    expect(champs(lireNomChaine(brut), 'nom', 'qualite', 'pays', 'separateur')).toEqual([nom, qualite, pays, false]);
  });

  it.each(['##### FRANCE #####', '=== SPORT ===', '▂▃▅▆ BEIN SPORTS ▆▅▃▂', '---- FR | TNT ----', '★★★ VIP ★★★', '   ', '******'])('reconnaît une ligne de décoration : %s', (brut) => {
    expect(lireNomChaine(brut).separateur).toBe(true);
  });

  it('ne confond pas CANAL+ SERIES avec CANAL+', () => {
    expect(lireNomChaine('CANAL+ SERIES FHD').cle).not.toBe(lireNomChaine('CANAL+ FHD').cle);
  });

  it('réunit les écritures d’une même chaîne sans mélanger les pays ni les décalages', () => {
    const cle = (b: string) => lireNomChaine(b).cle;
    expect(cle('FR: BEIN SPORTS 1 4K')).toBe(cle('FR| beIN SPORTS 1 HD'));
    expect(cle('FR: NRJ12')).toBe(cle('FR: NRJ 12 HD'));
    expect(cle('FR: CANAL+')).toBe(cle('FR: CANAL PLUS FHD'));
    expect(cle('FR: SPORT 1')).not.toBe(cle('DE: SPORT 1'));
    expect(cle('FR: TF1')).not.toBe(cle('FR: TF1 +1'));
    expect(cle('FR: CANAL+')).not.toBe(cle('FR: CANAL+ SPORT'));
  });
});

describe('Lire le nom d’une catégorie', () => {
  it.each([
    ['FR | FILMS ACTION', 'Action', 'FR'],
    ['VOD - COMEDIE [FR]', 'Comédie', 'FR'],
    ['|FR| SERIES NETFLIX', 'Netflix', 'FR'],
    ['FR| GENERALISTES FHD', 'Généralistes', 'FR'],
    ['FR ✦ SCIENCE FICTION', 'Science-fiction', 'FR'],
    ['EN | ACTION MOVIES', 'Action', 'EN'],
    ['FR| BEIN SPORTS', 'beIN Sports', 'FR'],
    ['FR| TNT', 'TNT', 'FR'],
    ['FR| FILMS 4K', 'En 4K', 'FR'],
    ['FILMS VOSTFR', 'VOST', undefined],
    ['Dessins animés', 'Dessins animés', undefined],
    ['FR| FILMS', 'Films', 'FR'],
  ])('%s', (brut, nom, pays) => {
    expect(champs(lireNomCategorie(brut), 'nom', 'pays')).toEqual([nom, pays]);
  });

  it.each(['XXX | ADULTS', 'FR| ADULTES +18', 'FOR ADULTS'])('repère les catégories pour adultes : %s', (brut) => {
    expect(lireNomCategorie(brut).adulte).toBe(true);
  });

  it('ne prend pas une catégorie ordinaire pour une catégorie adulte', () => {
    expect(lireNomCategorie('FR| JEUNES ADULTES ROMANCE').adulte).toBe(false);
    expect(lireNomCategorie('FR| ESSEX').adulte).toBe(false);
  });
});

describe('Aplatir un texte pour le comparer', () => {
  it('retire accents, casse et ponctuation', () => {
    expect(plat('Élémentaire, mon CŒUR… l’été !')).toBe('elementaire mon coeur l ete');
  });
});
