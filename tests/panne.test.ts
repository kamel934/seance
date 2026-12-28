import { describe, expect, it } from 'vitest';
import { direPanne } from '@/domaine/lecture';

describe('Expliquer une vidéo qui ne démarre pas', () => {
  it('dit ce que le serveur a répondu', () => {
    expect(direPanne('film', { code: 404 })).toMatchObject({ titre: 'Ce film n’est plus sur le serveur' });
    expect(direPanne('episode', { code: 410 })).toMatchObject({ titre: 'Cet épisode n’est plus sur le serveur' });
    expect(direPanne('direct', { code: 404 })).toMatchObject({ titre: 'Cette chaîne n’émet pas en ce moment' });
    expect(direPanne('direct', { code: 403 }).detail).toContain('autre appareil');
    expect(direPanne('film', { code: 458 }).detail).toContain('autre appareil');
    expect(direPanne('direct', { code: 503 })).toMatchObject({ titre: 'Cette chaîne n’émet pas en ce moment' });
  });
  it('sans réponse, c’est la connexion', () => {
    expect(direPanne('film', { code: 0 }).detail).toContain('connexion');
  });
  it('le serveur répond bien : c’est le format', () => {
    expect(direPanne('film', { code: 206 }).titre).toBe('Ce film n’est pas lisible sur l’iPhone');
  });
  it('rien d’essayé : seul VLC saurait lire ce fichier', () => {
    expect(direPanne('film', { format: 'mkv' })).toEqual({ titre: 'Fichier MKV', detail: 'Expo Go ne sait pas lire ce format. La version complète de l’appli le lira.', definitive: true });
    expect(direPanne('direct', { format: 'ts' }).titre).toBe('Flux TS');
    expect(direPanne('film', { format: 'mkv', airplay: true })).toEqual({ titre: 'Fichier MKV', detail: 'AirPlay ne sait pas envoyer ce format. Regarde sur l’iPhone, ou utilise « Recopie de l’écran » dans le centre de contrôle.', definitive: true });
  });
  it('plus aucune adresse : la source a été retirée', () => {
    expect(direPanne('film', {})).toMatchObject({ definitive: true });
  });
});
