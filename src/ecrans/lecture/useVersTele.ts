import { router } from 'expo-router';
import { useEffect } from 'react';
import { useMoyen } from '@/etat/tele';
import { remettreDroit } from './usePaysage';

/** Dès que la télé prend la vidéo, l’iPhone devient sa télécommande. */
export function useVersTele() {
  const moyen = useMoyen();
  useEffect(() => {
    if (moyen) void remettreDroit().then(() => router.replace('/diffusion'));
  }, [moyen]);
}
