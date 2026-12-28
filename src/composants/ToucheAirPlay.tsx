import { VideoAirPlayButton } from 'expo-video';
import { Platform, StyleSheet } from 'react-native';

/** Bouton d’Apple, invisible, posé sur un des nôtres : lui seul a le droit d’ouvrir la liste AirPlay. */
export function ToucheAirPlay({ onOuvrir, onFermer }: { onOuvrir?: () => void; onFermer?: () => void }) {
  if (Platform.OS !== 'ios') return null;
  return <VideoAirPlayButton tint="transparent" activeTint="transparent" prioritizeVideoDevices onBeginPresentingRoutes={onOuvrir} onEndPresentingRoutes={onFermer} style={StyleSheet.absoluteFill} />;
}
