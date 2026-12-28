import { useTelevise } from '@/etat/tele';

const ONGLETS = 124;
const MINI_TELE = 62;

/** Place à laisser sous une liste : la barre d’onglets, et le mini-lecteur quand la télé est en marche. */
export const useBas = () => (useTelevise() ? ONGLETS + MINI_TELE : ONGLETS);
