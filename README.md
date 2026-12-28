# Lumio — messagerie + vidéos (Flutter + Supabase)

Ce zip contient TOUT ce qu'il faut : l'application, la base de données, la
fonction de notifications et la signature de l'APK.

## Contenu

| Dossier / fichier | Rôle |
|---|---|
| `lib/` | Code de l'application (Flutter) |
| `supabase/migrations/` | Base de données complète (tables, sécurité, stockage, administration), à exécuter dans l'ordre 01 → 08 |
| `supabase/functions/send-push/` | Fonction qui envoie les notifications (Firebase) |
| `supabase/functions/call-token/` | Fonction qui délivre les accès aux appels (LiveKit) |
| `cloudflare/` | Stockage des vidéos sur Cloudflare R2 — code prêt mais **désactivé** (voir `cloudflare/README.md`) |
| `tool/` | Réglages de compilation Android + clé de signature `lumio-debug.keystore` |
| `.github/workflows/` | Compilation automatique de l'APK sur GitHub |

## Mettre à jour l'application (depuis un téléphone)

1. GitHub → votre dépôt → **Add file → Upload files** → envoyez ce `lumio.zip` → **Commit changes**.
2. **Actions → Unzip project → Run workflow** (attendre la coche verte).
3. **Actions → Build APK → Run workflow** (attendre la coche verte, ~5 min).
4. Ouvrez l'exécution terminée → **Artifacts → lumio-apk** → installez `app-release.apk`.

> **Important :** gardez le dépôt GitHub en **Privé** (Settings → General → Danger Zone → Change visibility),
> car il contient la clé de signature.

### Signature fixe
Depuis cette version, toutes les compilations sont signées avec la même clé
(`tool/lumio-debug.keystore`). Conséquences :
- **Une seule fois** : désinstallez l'ancienne version avant d'installer celle-ci (clé différente).
- Ensuite, chaque nouvelle version s'installe **par-dessus** l'ancienne, sans rien perdre.
- Cette clé est de type « debug » (mot de passe `android`) : parfaite pour installer vos APK,
  mais pas pour publier sur le Play Store (il faudra alors une clé de publication à part).
- Empreinte SHA-1 : `9E:CB:34:68:F9:95:09:09:83:84:E9:87:7D:3A:1D:A3:72:57:7B:8B`

## Supabase (backend)

Projet actuel : `aweivvscxjudpfnhkhbr` — tout est déjà en place.

Pour recréer le backend sur un autre projet :
1. SQL Editor → exécuter `01` à `08` dans l'ordre.
   (Dans `05`, remplacez l'URL du projet dans la fonction `tg_push`.)
2. Authentication → Emails : modèles « Confirm sign up » et « Reset password » avec `{{ .Token }}` ; SMTP personnalisé (ex. Brevo).
3. Authentication → Sign In / Providers → Email : « Confirm email » activé.
4. Remplacer l'URL et la clé dans `lib/core/config.dart`.
5. Déployer `supabase/functions/send-push` avec « Verify JWT » **désactivé**, et `supabase/functions/call-token` avec « Verify JWT » **activé**.

### Administration
Le compte propriétaire (`leroboyyounoussa@gmail.com`) est administrateur. Dans l'application :
**Profil → Administration** (visible uniquement pour un administrateur) :
- **Statistiques** : utilisateurs, activité sur 24 h, vidéos, messages, graphique des inscriptions.
- **Signalements** : liste (en attente / traités), contenu signalé, suppression, suspension de l'auteur, « examiné » ou « ignoré ».
- **Utilisateurs** : recherche (nom, identifiant, e-mail, téléphone), fiche, suspension / réactivation, suppression définitive.
- **Journal d'activité** : chaque action d'administration est enregistrée.
- Dans le fil vidéo, le menu ⋮ d'une vidéo d'un autre propose « Supprimer (administrateur) ».

Tout est contrôlé **côté serveur** : même avec une application modifiée, un compte non administrateur est refusé.
Un compte suspendu voit « Compte suspendu » et ne peut plus rien publier ni envoyer.

Donner ou retirer le rôle (seule méthode, volontairement hors de l'application) — SQL Editor :
`update public.profiles set is_admin = true where username = 'IDENTIFIANT';` (`false` pour retirer).

## Notifications quand l'application est fermée (facultatif)

Sans cette étape, tout marche, mais sans notification d'arrière-plan.

1. https://console.firebase.google.com → **Ajouter un projet**.
2. Dans le projet → **Ajouter une application Android** → nom du package : `com.lumio.app`
   (SHA-1 : celui ci-dessus). Téléchargez `google-services.json`.
3. Ouvrez ce fichier et copiez 4 valeurs dans `lib/core/firebase_config.dart` :
   - `current_key` → `apiKey`
   - `mobilesdk_app_id` → `appId`
   - `project_number` → `messagingSenderId`
   - `project_id` → `projectId`
4. Firebase → ⚙ Paramètres du projet → **Comptes de service** → **Générer une nouvelle clé privée** (fichier JSON).
5. Supabase → Edge Functions → **Secrets** → créer `FCM_SERVICE_ACCOUNT` avec le **contenu complet** de ce JSON.
   (Ce fichier est secret : ne le mettez jamais dans GitHub.)
6. Recompilez l'application. Au premier lancement, acceptez les notifications.

Les notifications couvrent : messages (sauf discussions en sourdine ou bloquées), likes,
commentaires, réponses, nouveaux abonnés, demandes d'amis, nouvelles vidéos des créateurs suivis.

## Appels audio et vidéo (LiveKit) — configuration requise

L'application est prête, mais les appels ne marchent qu'une fois LiveKit configuré
(sinon un message « Les appels ne sont pas encore configurés » s'affiche, sans déranger l'autre personne).

1. https://livekit.io → créer un compte → **Cloud** → créer un projet (offre gratuite, quotas à vérifier sur leur site).
2. Dans le projet : notez l'adresse **WebSocket** (`wss://xxxx.livekit.cloud`), puis **Settings → Keys → Create key** :
   notez la **clé API** et le **secret**.
3. Supabase → Edge Functions → **Secrets** → créer 3 secrets :
   `LIVEKIT_URL` (l'adresse wss://…), `LIVEKIT_API_KEY`, `LIVEKIT_API_SECRET`.
   (Le secret ne doit jamais être mis dans GitHub ni partagé.)
4. Aucune recompilation n'est nécessaire.

Fonctionnement : le bouton 📞 / 📹 de la discussion appelle un ami. Le téléphone de l'autre sonne
**tant que l'application est ouverte** (temps réel). Chaque appel laisse une ligne dans la discussion
(durée, manqué, refusé). Appels privés uniquement (pas d'appel de groupe).
Limites actuelles : pas de sonnerie quand l'application est fermée ; l'appel peut se couper si Android
met l'application en veille écran verrouillé.

## Fonctions de l'application

Inscription par code e-mail · connexion / récupération de compte · profils · abonnements ·
amis · messagerie (texte, photos, vidéos, vocaux, documents, réponses par glissement,
emojis, autocollants personnels, groupes, accusés de lecture, en ligne / vu à) ·
paramètres de discussion (sourdine, blocage, signalement) · vidéos plein écran
(publier avec compression automatique avant envoi, likes, commentaires, partage, hashtags, couverture) · signalement et blocage ·
écran des notifications (cloche dans l'onglet Messages, badge en direct) · appels audio / vidéo (privés) · thème clair / sombre.

## Vidéos : taille et stockage
- Les vidéos sont **compressées sur le téléphone** (qualité moyenne, H.264) avant l'envoi ; si la compression échoue, la vidéo d'origine est envoyée.
- Vidéo d'origine : 300 Mo maximum. Après compression : 50 Mo maximum (limite de l'offre gratuite Supabase).
- Stockage actuel : Supabase (bucket `videos`). Cloudflare R2 est prévu mais désactivé (il demande une carte bancaire).

## Pas encore fait
Sonnerie des appels quand l'application est fermée · appels de groupe ·
clé de publication Play Store.

## Dépannage
- **La compilation échoue** : ouvrez l'étape en rouge, copiez les lignes `error •` ou « What went wrong ».
- **« Action non autorisée »** : un droit manque côté Supabase ; il se corrige par une ligne SQL `grant`.
- **L'e-mail de vérification n'arrive pas** : regardez les spams ; vérifiez Brevo → Transactionnel → Logs.
