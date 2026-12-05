# Hermes dans votre poche

Un client iPhone et un petit canal HTTP pour parler à votre propre agent
[Hermes](https://github.com/NousResearch/hermes-agent) depuis votre téléphone.

Ce n'est pas un service, c'est une recette : votre serveur, votre Hermes, votre
clé. Personne au milieu.

```
 iPhone  ──HTTPS──►  canal (Python, ~200 lignes)  ──►  hermes chat -c <session>
```

*En español: [README.md](README.md) · In English: [README.en.md](README.en.md)*

---

## Ce que ça résout

Hermes vit sur une machine. Cette app vous donne un écran de discussion sur le
téléphone, avec notes vocales et fichiers, contre ce même agent : même mémoire,
mêmes outils, mêmes permissions.

| Oui | Non |
|---|---|
| Fil de conversation persistant | Plusieurs utilisateurs par serveur |
| Notes vocales transcrites | Réponses vocales (pas encore) |
| Fichiers dans les deux sens | Notifications push |
| Plusieurs profils Hermes | Comptes ou facturation |
| Tâches longues en file, annulables | Chiffrement au-delà de HTTPS |

Une clé, un propriétaire. Le canal n'est pas fait pour être partagé : qui a le
jeton a l'agent entier, avec accès à la machine.

## Ce qu'il faut

Sur le serveur : Hermes installé (`hermes --version`), Python 3.9 ou plus (seule
la bibliothèque standard, aucune dépendance), et un domaine avec HTTPS devant —
iOS n'accepte rien d'autre.

Sur le Mac : Xcode 16 ou plus, iOS 17 sur le simulateur ou le téléphone.

## Installer le serveur

```bash
git clone <ce dépôt>
cd hermes-mobile/server
./install.sh
```

L'installateur génère la clé, écrit la configuration et laisse un service systemd
d'utilisateur nommé `hermes-canal`. À la fin il affiche le jeton et une vérification
avec `curl`.

La configuration est dans `~/.hermes-canal/config.env` : port, sessions, dossier
de travail, délais. La transcription vocale est optionnelle et passe par
OpenRouter ; sans clé, l'app fonctionne quand même pour le texte et les fichiers.

### HTTPS

Avec Caddy, deux lignes :

```
app.votredomaine.com {
    reverse_proxy 127.0.0.1:8770
}
```

Avec Traefik, un routeur vers `http://127.0.0.1:8770`. Pas de domaine sous la
main ? `votre-ip.nip.io` résout vers votre IP et suffit pour commencer.

## Compiler l'app

```bash
cd ios
xcodegen generate
open HermesPhone.xcodeproj
```

Pas de XcodeGen ? Créez une app iOS vide dans Xcode et glissez les fichiers de
`ios/Sources/`. Ensuite, entrez l'adresse du serveur et la clé : les deux vont
dans le trousseau du téléphone.

Pour l'installer sur l'iPhone sans passer par l'App Store, utilisez un profil Ad
Hoc avec votre compte développeur. Les étapes sont dans `ios/README.md`.

L'interface suit la langue du téléphone : espagnol, anglais et français.


### Installer sur l'iPhone

| Voie | Durée | Qui le fait |
|---|---|---|
| Simulateur sur le Mac | le temps de la session | n'importe qui, sans compte |
| Apple ID gratuit | 7 jours, à réinstaller | n'importe qui avec un Mac |
| Profil Ad Hoc | 1 an, jusqu'à 100 appareils | un compte à 99 dollars |
| TestFlight | 90 jours par compilation | un compte à 99 dollars |

TestFlight est la meilleure voie pour partager : un seul compte développeur permet
à cent personnes d'installer sans Mac, sans compte et sans la limite de sept jours.
Chaque compilation expire au bout de 90 jours.

Pour un usage personnel stable, le profil Ad Hoc est le moins gênant : signé une
fois, valable un an.

L'app demande toujours l'adresse du serveur et la clé au premier lancement : une
seule compilation sert pour n'importe quelle installation du canal.

## API, pour votre propre client

Toutes les routes demandent `Authorization: Bearer <jeton>` sauf `/salud` et
`/descarga`.

| Route | Rôle |
|---|---|
| `GET /salud` | Vérifier que le canal répond |
| `POST /hablar` | `{"texto": "...", "sesion": "iphone", "adjuntos": [chemins]}` et attend |
| `POST /trabajo` | Idem, répond un identifiant tout de suite |
| `GET /trabajo/<id>` | État et résultat |
| `POST /trabajo/<id>/cancelar` | Annuler une tâche en cours |
| `POST /adjuntar` | `{"nombre": "...", "datos": "<base64>"}` |
| `GET /archivos` | Liste des fichiers |
| `GET /descarga/<chemin>` | Télécharger un fichier |

Les notes vocales sont transcrites automatiquement : envoyez l'audio dans
`adjuntos` sans `texto` et le serveur le passe en texte avant que l'agent le voie.

## Sécurité

- Le jeton est la seule porte. 48 caractères, mode `600`. S'il fuit, supprimez le
  fichier et redémarrez le service pour le renouveler.
- Les envois et téléchargements restent dans les deux dossiers du canal.
- L'agent tourne avec vos permissions. Si votre utilisateur peut effacer la
  machine, le canal aussi. Ne l'exposez pas sans HTTPS et ne distribuez pas le
  jeton.

## État

Ça marche et sert tous les jours, mais c'est petit exprès : un fichier Python et
une app SwiftUI. Sans dépendances, sans base de données, sans services tiers.

Il manque, par ordre d'utilité : notifications push, réponses mot à mot et
réponses vocales.

## Traductions

Espagnol, anglais et français sont là. D'autres langues sont bienvenues : les
chaînes sont dans `ios/Sources/Textos.swift`, un dictionnaire par langue. Envoyez
une pull request et ça rentre.

## Licence

MIT. Utilisez, modifiez, publiez.
