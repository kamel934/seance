import { Alert } from 'react-native';

/** Question d’iOS avant une action qu’on ne peut pas défaire. */
export function confirmer(titre: string, message: string, action: string, faire: () => void) {
  Alert.alert(titre, message, [
    { text: 'Annuler', style: 'cancel' },
    { text: action, style: 'destructive', onPress: faire },
  ]);
}

export function demanderTexte(titre: string, valeur: string, faire: (texte: string) => void) {
  Alert.prompt(
    titre,
    undefined,
    [
      { text: 'Annuler', style: 'cancel' },
      { text: 'Enregistrer', onPress: (texte?: string) => texte?.trim() && faire(texte.trim()) },
    ],
    'plain-text',
    valeur,
  );
}
