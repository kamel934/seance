import { useWindowDimensions } from 'react-native';

/** Aperçu dans un navigateur : mêmes marges que sur un iPhone 17 Pro Max. */
export function useMarges() {
  const { width, height } = useWindowDimensions();
  return width > height ? { top: 0, bottom: 21, left: 62, right: 62 } : { top: 62, bottom: 34, left: 0, right: 0 };
}
