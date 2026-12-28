import { router, useLocalSearchParams } from 'expo-router';
import { Grille } from '@/ecrans/Grille';

export default function Films() {
  const { categorie } = useLocalSearchParams<{ categorie?: string }>();
  return <Grille genre="films" categorie={categorie} onCategorie={(id) => router.setParams({ categorie: id })} />;
}
