# Videos sur Cloudflare R2 (desactive pour l'instant)

Etat actuel : les videos sont stockees sur **Supabase** (`AppConfig.mediaBaseUrl` est vide).
Le code Cloudflare est pret mais en veille : `media-worker/worker.js` et `lib/core/media_storage.dart`.

Pour l'activer plus tard (il faut un moyen de paiement chez Cloudflare) :
1. Cloudflare -> R2 -> activer le plan (offre gratuite ~10 Go, paiement a l'usage au-dela).
2. Creer le bucket `lumio-videos`.
3. Deployer `media-worker/worker.js` en Worker nomme `lumio-media`, avec :
   - liaison R2 : variable `BUCKET` -> bucket `lumio-videos`
   - variables : `SUPABASE_URL` et `SUPABASE_KEY` (cle publique "publishable", comme dans `lib/core/config.dart`)
4. Renseigner `mediaBaseUrl` dans `lib/core/config.dart` avec l'adresse du Worker
   (ex. `https://lumio-media.lumio-app.workers.dev`), puis recompiler.

Les anciennes videos restent sur Supabase et continuent de se lire normalement.
