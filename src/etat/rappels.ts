import * as Notifications from 'expo-notifications';
import type { Chaine } from '@/domaine/catalogue';
import { heure } from '@/domaine/temps';
import type { Programme } from '@/domaine/xtream';
import { usePreferences } from './preferences';

export const cleRappel = (chaine: Pick<Chaine, 'id'>, programme: Pick<Programme, 'debut'>) => `${chaine.id}@${programme.debut}`;

/** On prévient un peu avant le début. */
const AVANCE = 2 * 60_000;

Notifications.setNotificationHandler({
  handleNotification: () => Promise.resolve({ shouldShowBanner: true, shouldShowList: true, shouldPlaySound: true, shouldSetBadge: false }),
});

/** Programme ou retire le rappel d’un programme. Rend `false` si l’iPhone refuse les notifications. */
export async function basculerRappel(chaine: Chaine, programme: Programme): Promise<boolean> {
  const cle = cleRappel(chaine, programme);
  const { [cle]: programmee, ...autres } = usePreferences.getState().rappels;
  if (programmee) {
    await Notifications.cancelScheduledNotificationAsync(programmee).catch(() => undefined);
    usePreferences.setState({ rappels: autres });
    return true;
  }
  const { granted } = await Notifications.requestPermissionsAsync();
  if (!granted) return false;
  const id = await Notifications.scheduleNotificationAsync({
    content: { title: programme.titre, body: `À ${heure(programme.debut)} sur ${chaine.nom}`, data: { chaine: chaine.id } },
    trigger: { type: Notifications.SchedulableTriggerInputTypes.DATE, date: Math.max(Date.now() + 5000, programme.debut - AVANCE) },
  });
  // Les rappels passés ne servent plus.
  const encore = Object.fromEntries(Object.entries(usePreferences.getState().rappels).filter(([k]) => Number(k.slice(k.lastIndexOf('@') + 1)) > Date.now()));
  usePreferences.setState({ rappels: { ...encore, [cle]: id } });
  return true;
}

/** Chaîne du rappel touché par l’utilisateur ; rend de quoi arrêter l’écoute. */
export function ecouterRappels(ouvrir: (chaine: string) => void): () => void {
  const traiter = (r: Notifications.NotificationResponse | null) => {
    const chaine = r?.notification.request.content.data?.chaine;
    if (typeof chaine !== 'string') return;
    Notifications.clearLastNotificationResponse();
    ouvrir(chaine);
  };
  traiter(Notifications.getLastNotificationResponse());
  const ecoute = Notifications.addNotificationResponseReceivedListener(traiter);
  return () => ecoute.remove();
}
