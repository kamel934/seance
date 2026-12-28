import { describe, expect, it } from 'vitest';
import { lireMessage, nettoyerServeur, xtreamDepuisLien } from '@/domaine/source';

const ATTENDU = { genre: 'xtream', serveur: 'http://exemple.test:8080', utilisateur: 'DUPONT12', motDePasse: 'abC-93x' };

describe('Coller le message du fournisseur', () => {
  it('lit un message en anglais avec des pictogrammes, même quand deux blocs sont collés', () => {
    expect(
      lireMessage(
        '🔗 M3U Playlist URL:\nhttp://exemple.test:8080/get.php?username=DUPONT12&password=abC-93x&type=m3u_plus&output=mpegtsXtream Codes:\n👤 Username: DUPONT12\n🔑 Password: abC-93x\n🌐 Server URL (Most Apps): http://exemple.test:8080',
      ),
    ).toEqual(ATTENDU);
  });

  it.each([
    ['en français', 'Bonjour, voici vos accès :\nServeur : http://exemple.test:8080/\nIdentifiant : DUPONT12\nMot de passe : abC-93x\nBon visionnage !'],
    ['avec le port à part', 'HOST: exemple.test\nPORT: 8080\nUSER: DUPONT12\nPASS: abC-93x'],
    ['valeurs à la ligne', 'URL\nhttp://exemple.test:8080\nUsername\nDUPONT12\nPassword\nabC-93x'],
    ['mise en forme de messagerie', '*Username:* DUPONT12\n*Password:* abC-93x\n*Portal URL:* http://exemple.test:8080/c/'],
    ['sur une ligne', 'Url = http://exemple.test:8080 | User = DUPONT12 | Pass = abC-93x'],
    ['le lien M3U seul', 'http://exemple.test:8080/get.php?username=DUPONT12&password=abC-93x&type=m3u_plus&output=ts'],
    ['un lien et des mots autour', 'Voilà ton lien http://exemple.test:8080/get.php?username=DUPONT12&password=abC-93x&type=m3u_plus, à garder pour toi'],
  ])('%s', (_, message) => {
    const lu = lireMessage(message);
    expect(lu).toEqual(ATTENDU);
  });

  it('reconnaît une simple liste M3U et son guide', () => {
    expect(lireMessage('Liste : https://listes.test/tv/salon.m3u\nGuide : https://listes.test/tv/guide.xml.gz')).toEqual({ genre: 'm3u', lien: 'https://listes.test/tv/salon.m3u', guide: 'https://listes.test/tv/guide.xml.gz' });
  });

  it.each(['', 'Salut, on se voit demain ?', 'Regarde https://exemple.test/photo.jpg', 'Username: DUPONT12'])('ne trouve rien dans « %s »', (message) => {
    expect(lireMessage(message)).toBeUndefined();
  });
});

describe('Accepter une adresse de serveur telle qu’on la tape', () => {
  it.each([
    ['http://exemple.test:8080', 'http://exemple.test:8080'],
    ['exemple.test:8080/', 'http://exemple.test:8080'],
    [' HTTP://Exemple.TEST:8080/c/ ', 'http://exemple.test:8080'],
    ['https://exemple.test/player_api.php?username=a&password=b', 'https://exemple.test'],
    ['http://exemple.test/iptv', 'http://exemple.test/iptv'],
    ['', undefined],
    ['http://', undefined],
  ])('%s', (saisie, attendu) => {
    expect(nettoyerServeur(saisie)).toBe(attendu);
  });

  it('retrouve les identifiants encodés dans un lien', () => {
    expect(xtreamDepuisLien('http://exemple.test/get.php?username=jean%40mail.test&password=a%26b&type=m3u_plus')).toEqual({ genre: 'xtream', serveur: 'http://exemple.test', utilisateur: 'jean@mail.test', motDePasse: 'a&b' });
    expect(xtreamDepuisLien('http://exemple.test/liste.m3u?username=a&password=b')).toBeUndefined();
  });
});
