import { Image } from 'expo-image';
import logo from '../../assets/demarrage.png';

/** Le logo de l’appli : un V de velours. Le même dessin sert à l’icône et à l’écran de démarrage. */
export const Marque = ({ taille = 64 }: { taille?: number }) => <Image source={logo} style={{ width: taille, height: taille }} accessible={false} />;
