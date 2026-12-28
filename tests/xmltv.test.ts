import * as fc from 'fast-check';
import { describe, expect, it } from 'vitest';
import { LecteurXMLTV } from '@/domaine/xmltv';

const XML = `\ufeff<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE tv SYSTEM "xmltv.dtd">
<tv generator-info-name="essai">
  <channel id="TF1.fr"><display-name lang="fr">TF1</display-name><icon src="http://images.test/tf1.png"/></channel>
  <channel id='c24'><display-name>France 24</display-name><display-name>FR: FRANCE 24 HD</display-name></channel>
  <channel id="inutile"><display-name>Autre</display-name></channel>
  <programme start="20261228200000 +0100" stop="20261228210500 +0100" channel="TF1.fr">
    <title lang="fr">Le Bazar &amp; compagnie</title>
    <sub-title>Épisode 3</sub-title>
    <desc lang="fr"><![CDATA[Un résumé <avec> des signes & des accents.]]></desc>
    <category lang="fr">Série</category>
  </programme>
  <programme channel="TF1.fr" stop="20261228220000 +0100" start="20261228210500 +0100"><title>L&apos;&#233;t&#xE9;</title></programme>
  <programme start="20261228194500 +0000" stop="20261228201500 +0000" channel="c24"><title>Journal</title><desc/></programme>
  <programme start="20261228194500 +0000" stop="20261228201500 +0000" channel="inutile"><title>Rien</title></programme>
  <programme start="20261220194500 +0000" stop="20261220201500 +0000" channel="c24"><title>Trop vieux</title></programme>
  <programme start="20261228201500" stop="20261228203000" channel="c24"><title>Sans fuseau</title></programme>
</tv>`;

const CHAINES = [
  { id: 'FR:tf1', epg: 'tf1.FR', nom: 'TF1' },
  { id: 'FR:france24', epg: undefined, nom: 'France 24' },
];
const FENETRE = { de: Date.UTC(2026, 11, 28), a: Date.UTC(2026, 11, 30) };
const lire = (morceaux: string[]) => {
  const l = new LecteurXMLTV(CHAINES, FENETRE);
  morceaux.forEach((m) => l.pousser(m));
  return l.terminer();
};

describe('Lire un guide TV au format XMLTV', () => {
  it('associe les programmes aux chaînes, par identifiant ou par nom', () => {
    expect(lire([XML])).toEqual({
      'FR:tf1': [
        { debut: Date.UTC(2026, 11, 28, 19), fin: Date.UTC(2026, 11, 28, 20, 5), titre: 'Le Bazar & compagnie', resume: 'Un résumé <avec> des signes & des accents.' },
        { debut: Date.UTC(2026, 11, 28, 20, 5), fin: Date.UTC(2026, 11, 28, 21), titre: 'L’été' },
      ],
      'FR:france24': [
        { debut: Date.UTC(2026, 11, 28, 19, 45), fin: Date.UTC(2026, 11, 28, 20, 15), titre: 'Journal' },
        { debut: Date.UTC(2026, 11, 28, 20, 15), fin: Date.UTC(2026, 11, 28, 20, 30), titre: 'Sans fuseau' },
      ],
    });
  });

  it('reconnaît un identifiant qui contient un « & », écrit ou non à la façon du XML', () => {
    const programme = '<programme start="20261228200000 +0000" stop="20261228210000 +0000" channel="A&amp;E.us"><title>Enquête</title></programme>';
    for (const epg of ['A&E.us', 'A&amp;E.us']) {
      const l = new LecteurXMLTV([{ id: 'ae', epg, nom: 'A&E' }], FENETRE);
      l.pousser(programme);
      expect(l.terminer()['ae']?.map((p) => p.titre)).toEqual(['Enquête']);
    }
  });

  it('donne le même résultat quel que soit le découpage du téléchargement', async () => {
    const entier = lire([XML]);
    await fc.assert(
      fc.property(fc.array(fc.integer({ min: 1, max: 211 }), { minLength: 1, maxLength: 40 }), (tailles) => {
        const morceaux: string[] = [];
        for (let i = 0, k = 0; i < XML.length; k++) {
          const pas = tailles[k % tailles.length] as number;
          morceaux.push(XML.slice(i, i + pas));
          i += pas;
        }
        expect(lire(morceaux)).toEqual(entier);
      }),
    );
  });

  it('ne plante sur aucun texte', async () => {
    const bouts = fc.constantFrom('<programme ', 'start="20261228200000"', ' stop="2026', '">', '<title>', '</title>', '</programme>', '<channel id="', '</channel>', '<![CDATA[', ']]>', '&#x110000;', '&#', '&amp', ';', ' ', '\n');
    await fc.assert(fc.property(fc.array(bouts, { maxLength: 40 }), (l) => void lire(l)));
  });
});
