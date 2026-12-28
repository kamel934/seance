import { useEffect } from 'react';
import { create } from 'zustand';
import { enFond } from '@/domaine/images';
import { couleurs } from '@/theme';
import { couleurMoyenne } from './couleur';

const useCouleurs = create<Record<string, string>>()(() => ({}));
const demandees = new Set<string>();

/** Fond de page accordé à une affiche ; le fond de l’appli en attendant. */
export function useCouleur(affiche: string | undefined): string {
  const couleur = useCouleurs((e) => (affiche ? e[affiche] : undefined));
  useEffect(() => {
    if (!affiche || demandees.has(affiche)) return;
    demandees.add(affiche);
    couleurMoyenne(affiche)
      .then((c) => c && useCouleurs.setState({ [affiche]: enFond(c) }))
      .catch(() => undefined);
  }, [affiche]);
  return couleur ?? couleurs.fond;
}
