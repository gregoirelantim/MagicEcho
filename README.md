# Magic Echo

Battle royale magique 2D en vue de dessus : Flutter + Flame côté client, serveur Dart autoritaire.

```
packages/game_core   simulation partagée (règles, héros, bots, réseau)
apps/client          jeu Flutter (Android, iOS, web)
apps/server          serveur de parties + sert la version web
tools/               serve.sh, tunnel.sh
```

## Lancer le serveur sur le PC

```bash
tools/serve.sh --web     # recompile la version web puis lance le serveur (port 8080)
tools/serve.sh           # serveur seul
```

Test dans un navigateur : http://localhost:8080. Le mode Entraînement marche sans serveur.

## Ouvrir le serveur sur Internet (Cloudflare)

Rapide, sans compte : l'adresse change à chaque lancement.

```bash
tools/tunnel.sh          # affiche https://xxxx.trycloudflare.com
```

Dans le jeu, va dans Accueil > SERVEUR et colle cette adresse.

Adresse fixe : il faut un compte Cloudflare et un nom de domaine. La configuration se fait une seule fois :

```bash
cloudflared tunnel login
cloudflared tunnel create magicecho
cloudflared tunnel route dns magicecho jeu.mondomaine.fr
```

Crée ensuite le fichier `~/.cloudflared/config.yml` :

```yaml
tunnel: magicecho
credentials-file: /home/<toi>/.cloudflared/<id>.json
ingress:
  - hostname: jeu.mondomaine.fr
    service: http://localhost:8080
  - service: http_status:404
```

Pour l'utiliser ensuite :

```bash
TUNNEL=magicecho tools/tunnel.sh
```

## Comptes et emails de vérification

Les comptes (email, pseudo unique, mot de passe haché, or, héros, rang) sont stockés dans
`apps/server/data/accounts.json` (dossier ignoré par git ; option `--data=` ou `MAGICECHO_DATA`).

Sans configuration SMTP, le code de vérification s'affiche dans la console du serveur.
Pour une bêta entre amis sans email, `dart run bin/server.dart --skip-verify` (ou `MAGICECHO_SKIP_VERIFY=1`)
supprime l'étape du code : le compte est utilisable dès sa création.
Pour envoyer de vrais emails, définir avant de lancer le serveur (port 465 recommandé) :

```bash
export MAGICECHO_SMTP_HOST=smtp-relay.brevo.com   # ou smtp.gmail.com (mot de passe d'application)
export MAGICECHO_SMTP_PORT=465
export MAGICECHO_SMTP_USER=identifiant_smtp
export MAGICECHO_SMTP_PASS=mot_de_passe_smtp
export MAGICECHO_SMTP_FROM=adresse_expediteur
```

## Android

```bash
cd apps/client
flutter build apk --release --dart-define=SERVER=https://jeu.mondomaine.fr
# -> build/app/outputs/flutter-apk/app-release.apk (à copier sur le téléphone)
```

Sur GitHub, le workflow « Android APK » produit aussi l'APK, à télécharger dans les Artifacts du run.

## iOS / TestFlight (sans Mac)

Le workflow `.github/workflows/ios-testflight.yml` compile sur un Mac de GitHub et envoie l'app sur TestFlight.

Mise en place, une seule fois :

1. **Compte Apple Developer** (99 €/an).
2. **Identifiant de l'app :** dans developer.apple.com > Identifiers, crée l'App ID `com.magicecho.magicEcho`. Si tu en changes, modifie aussi `PRODUCT_BUNDLE_IDENTIFIER` dans `apps/client/ios/Runner.xcodeproj/project.pbxproj`.
3. **Fiche de l'app :** dans App Store Connect > Apps > « + », crée l'app avec ce bundle ID.
4. **Clé d'API :** dans App Store Connect > Utilisateurs et accès > Intégrations > API App Store Connect, crée une clé avec le rôle **Admin**. Télécharge le `.p8` et note le Key ID et l'Issuer ID.
5. **Secrets GitHub :** dans le dépôt GitHub > Settings > Secrets and variables > Actions, ajoute :
   - `APPLE_TEAM_ID` : ton Team ID, visible sur developer.apple.com > Membership ;
   - `ASC_KEY_ID`, `ASC_ISSUER_ID` ;
   - `ASC_KEY_P8` : tout le contenu du fichier `.p8` ;
   - en option, la variable `MAGICECHO_SERVER` = l'adresse de ton serveur.
6. **Lancer le build :** onglet Actions > « iOS TestFlight » > Run workflow. Le build apparaît dans TestFlight après 10 à 30 minutes. Installe l'app TestFlight sur l'iPhone et ajoute-toi comme testeur interne.

## Tests

```bash
cd packages/game_core && dart test
cd apps/client && flutter test test/tutorial_test.dart
```

Liens utiles dans le navigateur :

- `?tab=1&hero=6` : onglet Héros, avec Vesper sélectionnée ;
- `?demo=1&hero=0&mode=solo&skip=40` : un bot joue une partie ;
- `?tuto=1` : tutoriel à l'étape 1.
