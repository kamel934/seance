import { NativeTabs } from 'expo-router/native-tabs';
import { MiniTele } from '@/composants/MiniTele';
import { useTelevise } from '@/etat/tele';
import { couleurs, polices } from '@/theme';

/** Barre d’onglets d’iOS, en verre ; la recherche est à part, à droite. */
export default function Onglets() {
  const televise = useTelevise();
  const ecran = { contentStyle: { backgroundColor: couleurs.fond }, disableAutomaticContentInsets: true };
  return (
    <NativeTabs minimizeBehavior="onScrollDown" tintColor={couleurs.blanc} iconColor={{ default: 'rgba(255,255,255,.86)', selected: couleurs.blanc }} labelStyle={{ default: { fontFamily: polices[500], color: 'rgba(255,255,255,.86)' }, selected: { fontFamily: polices[600], color: couleurs.blanc } }}>
      <NativeTabs.Trigger name="index" {...ecran}>
        <NativeTabs.Trigger.Icon sf={{ default: 'house', selected: 'house.fill' }} />
        <NativeTabs.Trigger.Label>Accueil</NativeTabs.Trigger.Label>
      </NativeTabs.Trigger>
      <NativeTabs.Trigger name="direct" {...ecran}>
        <NativeTabs.Trigger.Icon sf={{ default: 'tv', selected: 'tv.fill' }} />
        <NativeTabs.Trigger.Label>Direct</NativeTabs.Trigger.Label>
      </NativeTabs.Trigger>
      <NativeTabs.Trigger name="films" {...ecran}>
        <NativeTabs.Trigger.Icon sf={{ default: 'film', selected: 'film.fill' }} />
        <NativeTabs.Trigger.Label>Films</NativeTabs.Trigger.Label>
      </NativeTabs.Trigger>
      <NativeTabs.Trigger name="series" {...ecran}>
        <NativeTabs.Trigger.Icon sf={{ default: 'rectangle.stack', selected: 'rectangle.stack.fill' }} />
        <NativeTabs.Trigger.Label>Séries</NativeTabs.Trigger.Label>
      </NativeTabs.Trigger>
      <NativeTabs.Trigger name="recherche" role="search" contentStyle={{ backgroundColor: couleurs.fond }}>
        <NativeTabs.Trigger.Icon sf="magnifyingglass" />
        <NativeTabs.Trigger.Label>Rechercher</NativeTabs.Trigger.Label>
      </NativeTabs.Trigger>
      {televise && (
        <NativeTabs.BottomAccessory>
          <Accessoire />
        </NativeTabs.BottomAccessory>
      )}
    </NativeTabs>
  );
}

/** Se range à côté des onglets quand la barre se réduit. */
function Accessoire() {
  return <MiniTele etroit={NativeTabs.BottomAccessory.usePlacement() === 'inline'} />;
}
