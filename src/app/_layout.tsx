import { InstrumentSans_400Regular } from '@expo-google-fonts/instrument-sans/400Regular';
import { InstrumentSans_500Medium } from '@expo-google-fonts/instrument-sans/500Medium';
import { InstrumentSans_600SemiBold } from '@expo-google-fonts/instrument-sans/600SemiBold';
import { InstrumentSans_700Bold } from '@expo-google-fonts/instrument-sans/700Bold';
import { useFonts } from 'expo-font';
import { DarkTheme, Stack, ThemeProvider } from 'expo-router';
import * as SplashScreen from 'expo-splash-screen';
import { StatusBar } from 'expo-status-bar';
import { useEffect } from 'react';
import { StyleSheet } from 'react-native';
import { GestureHandlerRootView } from 'react-native-gesture-handler';
import { aller } from '@/ecrans/aller';
import { ouvrirCatalogues, useCatalogues } from '@/etat/catalogue';
import { ecouterRappels } from '@/etat/rappels';
import { useSources } from '@/etat/sources';
import { ouvrirTmdb } from '@/etat/tmdb';
import { couleurs } from '@/theme';

void SplashScreen.preventAutoHideAsync();

const THEME = { ...DarkTheme, colors: { ...DarkTheme.colors, background: couleurs.fond, card: couleurs.fond, primary: couleurs.blanc, text: couleurs.blanc } };

const PLEIN_ECRAN = { presentation: 'fullScreenModal', animation: 'fade', contentStyle: { backgroundColor: '#000' } } as const;

export default function Racine() {
  const [lettres, erreur] = useFonts({ InstrumentSans_400Regular, InstrumentSans_500Medium, InstrumentSans_600SemiBold, InstrumentSans_700Bold });
  const pretes = useSources((e) => e.pretes);
  const ouvert = useCatalogues((e) => e.ouvert);
  const vide = useSources((e) => e.sources.length === 0);

  useEffect(() => {
    void ouvrirTmdb();
  }, []);

  useEffect(() => {
    if (pretes) void ouvrirCatalogues(useSources.getState().sources);
  }, [pretes]);

  const pret = (lettres || !!erreur) && ouvert;
  useEffect(() => {
    if (pret) SplashScreen.hide();
  }, [pret]);

  // Toucher un rappel ouvre sa chaîne, une fois les écrans en place.
  const utilisable = pret && !vide;
  useEffect(() => (utilisable ? ecouterRappels(aller.chaine) : undefined), [utilisable]);

  if (!pret) return null;
  return (
    <GestureHandlerRootView style={styles.racine}>
      <StatusBar style="light" />
      <ThemeProvider value={THEME}>
        <Stack screenOptions={{ headerShown: false, contentStyle: styles.racine }}>
          <Stack.Protected guard={vide}>
            <Stack.Screen name="bienvenue" options={{ animation: 'fade' }} />
          </Stack.Protected>
          <Stack.Protected guard={!vide}>
            <Stack.Screen name="(onglets)" options={{ animation: 'fade' }} />
            <Stack.Screen name="film/[id]" />
            <Stack.Screen name="serie/[id]" />
            <Stack.Screen name="categories" />
            <Stack.Screen name="sources" />
            <Stack.Screen name="ce-soir" />
            <Stack.Screen name="favoris" />
            <Stack.Screen name="telechargements" />
            <Stack.Screen name="diffusion" options={{ presentation: 'transparentModal', animation: 'fade', contentStyle: styles.transparent }} />
            <Stack.Screen name="lecteur" options={PLEIN_ECRAN} />
            <Stack.Screen name="plein-ecran" options={PLEIN_ECRAN} />
          </Stack.Protected>
        </Stack>
      </ThemeProvider>
    </GestureHandlerRootView>
  );
}

const styles = StyleSheet.create({
  racine: { flex: 1, backgroundColor: couleurs.fond },
  transparent: { backgroundColor: 'transparent' },
});
