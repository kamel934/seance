import { router, useLocalSearchParams } from 'expo-router';
import { Grille } from '@/ecrans/Grille';

export default function Series() {
  const { categorie } = useLocalSearchParams<{ categorie?: string }>();
  return <Grille genre="series" categorie={categorie} onCategorie={(id) => router.setParams({ categorie: id })} />;
}
