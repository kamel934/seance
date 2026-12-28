import * as ScreenOrientation from 'expo-screen-orientation';
import { useEffect } from 'react';

const { LANDSCAPE, PORTRAIT_UP } = ScreenOrientation.OrientationLock;
const tourner = (sens: ScreenOrientation.OrientationLock) => ScreenOrientation.lockAsync(sens).catch(() => undefined);

export const remettreDroit = () => tourner(PORTRAIT_UP);

/** Les vidéos se regardent couché. Si le système refuse de tourner, l’écran s’adapte à la place qu’il a. */
export function usePaysage() {
  useEffect(() => {
    void tourner(LANDSCAPE);
    return () => void remettreDroit();
  }, []);
}
